--!strict
--[[
	The server half of the Style Rank (plans/gdd/systems.md "Rango de Estilo", roadmap CD-04): one
	`StyleRank` state per player, fed by the combat events CombatService reports, decayed on a
	short tick while a run is live, and published as player attributes for the HUD and RunResult.

	No remote: every event that earns style is something the server already decided.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local PermanentStats = require(Shared.features.progression.PermanentStats)
local Overcharge = require(Shared.features.style.Overcharge)
local StyleRank = require(Shared.features.style.StyleRank)

local StyleService = {}

local states: { [Player]: StyleRank.State } = {}
local isInRun: (() -> boolean)? = nil
local isPaused: (() -> boolean)? = nil
local tally: ((Player, "style", number) -> ())? = nil

-- Style only moves while a run is being fought: not in the Hub, not between runs, not paused.
local function isLive(): boolean
	return (isInRun == nil or isInRun()) and not (isPaused and isPaused())
end

local function now(): number
	return workspace:GetServerTimeNow()
end

-- The level of the Sobrecarga in the player's slots, nil when no slot holds it. The slots are the
-- whole record of who owns an ability (docs/abilities.md).
local function overchargeLevel(player: Player): number?
	for slot = 1, Config.ABILITY_SLOTS do
		if player:GetAttribute(Attr.abilitySlot(slot)) == "overcharge" then
			local level = player:GetAttribute(Attr.abilityLevel(slot))
			return if type(level) == "number" then math.clamp(math.floor(level), 1, Config.ABILITY_MAX_LEVEL) else 1
		end
	end
	return nil
end

local function stateOf(player: Player): StyleRank.State
	local state = states[player]
	if not state then
		state = StyleRank.initial(now())
		states[player] = state
	end
	return state
end

-- Writes only what changed: the meter moves every tick while decaying, the rest rarely.
local function publish(player: Player, state: StyleRank.State)
	local rank = StyleRank.rankOf(state.points)
	local previous = player:GetAttribute(Attr.Player.StyleRank)
	if previous ~= rank then
		player:SetAttribute(Attr.Player.StyleRank, rank)
		if type(previous) == "number" and rank > previous then
			-- Only the player who climbed hears it: four players' rank-ups at once is noise.
			Remotes.CombatSfx:FireClient(
				player,
				if rank >= #Config.STYLE_LETTERS then "styleRankTop" else "styleRankUp"
			)
		end
	end
	local meter = math.round(StyleRank.meter(state.points) * 100) / 100
	if player:GetAttribute(Attr.Player.StyleMeter) ~= meter then
		player:SetAttribute(Attr.Player.StyleMeter, meter)
	end
	if player:GetAttribute(Attr.Player.StyleBest) ~= state.best then
		player:SetAttribute(Attr.Player.StyleBest, state.best)
	end
	local average = math.round(StyleRank.average(state) * 10) / 10
	if player:GetAttribute(Attr.Player.StyleAverage) ~= average then
		player:SetAttribute(Attr.Player.StyleAverage, average)
	end
end

-- `event` is a `Config.STYLE_POINTS` key; `key` names the action for the repeat penalty.
function StyleService.award(player: Player, event: string, key: string?)
	if not isLive() then
		return
	end
	local state = stateOf(player)
	local t = now()
	local previousBest = state.best
	local gained = StyleRank.award(state, event, t, key, 1 + PermanentStats.of(player).styleGain)
	-- Only the letters a new best climbs, so they add up to the run's best above D, and a player who
	-- never left D has nothing. Told as it happens: a wipe resets the style before the run ends.
	if tally and state.best > previousBest then
		tally(player, "style", state.best - previousBest)
	end
	-- Sobrecarga (CD-08): the ability's meter fills from the same points, faster at higher letters
	-- and levels, and not while a burst is already running.
	local level = if gained > 0 then overchargeLevel(player) else nil
	if level and not Overcharge.isActive(player:GetAttribute(Attr.Player.OverchargeUntil), t) then
		local meter = player:GetAttribute(Attr.Player.OverchargeMeter)
		local current = if type(meter) == "number" then meter else 0
		local nextMeter = math.min(current + Overcharge.gain(gained, StyleRank.rankOf(state.points), level), 1)
		player:SetAttribute(Attr.Player.OverchargeMeter, math.round(nextMeter * 100) / 100)
	end
	publish(player, state)
end

-- Spends a full Sobrecarga meter. The level the player owns the ability at when they do and the
-- meter was full, nil otherwise; CombatService starts the burst only then.
function StyleService.consumeOvercharge(player: Player): number?
	local level = overchargeLevel(player)
	local meter = player:GetAttribute(Attr.Player.OverchargeMeter)
	if not level or type(meter) ~= "number" or meter < 1 then
		return nil
	end
	player:SetAttribute(Attr.Player.OverchargeMeter, 0)
	return level
end

-- The player took damage that landed (not blocked, parried or dodged).
function StyleService.onHurt(player: Player)
	if not isLive() then
		return
	end
	local state = stateOf(player)
	StyleRank.hurt(state, now())
	publish(player, state)
end

-- Extra drop chance for a kill by `killer` (0 when there is none or it is below S).
function StyleService.dropBonus(killer: Player?): number
	if not killer then
		return 0
	end
	local state = states[killer]
	return StyleRank.dropBonus(if state then StyleRank.rankOf(state.points) else nil)
end

-- A new run starts every player at D with an empty average.
function StyleService.resetAll()
	local t = now()
	for _, player in ipairs(Players:GetPlayers()) do
		local state = StyleRank.initial(t)
		states[player] = state
		player:SetAttribute(Attr.Player.StyleRank, 1)
		player:SetAttribute(Attr.Player.OverchargeMeter, 0)
		player:SetAttribute(Attr.Player.OverchargeUntil, 0)
		player:SetAttribute(Attr.Player.OverchargeBonus, 0)
		publish(player, state)
	end
end

local function tick()
	local live = isLive()
	local t = now()
	for player, state in pairs(states) do
		if not player.Parent then
			states[player] = nil
		elseif live then
			StyleRank.tick(state, t)
			publish(player, state)
		else
			-- Paused or between runs: time does not count toward the average or the decay.
			state.lastTickAt = t
			state.lastGainAt = math.max(state.lastGainAt, t - Config.STYLE_DECAY_DELAY)
		end
	end
end

function StyleService.start(dependencies: {
	isInRun: (() -> boolean)?,
	isPaused: (() -> boolean)?,
	tally: ((Player, "style", number) -> ())?,
})
	isInRun = dependencies.isInRun
	isPaused = dependencies.isPaused
	tally = dependencies.tally
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= Config.STYLE_TICK_SECONDS then
			acc = 0
			tick()
		end
	end)
end

return StyleService
