--!strict
--[[
	Server-authoritative Co-op Downed, 5 s Ally Revive & 20 s Wipe Revive Countdown service
	(`plans/gdd/systems.md`, `plans/roadmap.md HS-29`).

	Intercepts lethal damage via `CombatService`'s `onLethalDamage` callback:
	  - Solo or Co-op lethal hit -> drops the player into `Downed = true` at 1 HP, freezes movement,
	    replicates `Downed`, `ReviveProgress` (`0..1`) and `ReviveSeconds` attributes.
	  - While >= 1 teammate stands -> standing allies channel proximity revive on `Heartbeat`
	    (normal damage does NOT interrupt; leaving the 8-stud ring, getting stunned, grabbed, or
	    downed resets progress cleanly).
	  - When 0 teammates remain standing (solo or last standing teammate) -> opens the
	    `Config.WIPE_REVIVE_SECONDS` (20 s) wipe-revive countdown (`World.WipeReviveActive`,
	    `WipeReviveEndsAt`). When the counter expires or all players click Surrender (`SurrenderWipe`),
	    resolves via `ReviveRules.resolveWipe`, triggers `onSquadWipe()`, and kills each player's
	    `Humanoid` (`Health = 0`) so Roblox's real death animation plays cleanly without respawning.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local PermanentStats = require(Shared.features.progression.PermanentStats)
local ReviveRules = require(Shared.features.revive.ReviveRules)

local ReviveService = {}

local world: Instance? = nil
local isInRun: (() -> boolean)? = nil
local onSquadWipe: (() -> ())? = nil
local onPlayerDowned: ((Player) -> ())? = nil
local onPlayerRevived: ((Player) -> ())? = nil
local onWipeOffer: (() -> string)? = nil
local tally: ((Player, "revives", number) -> ())? = nil
-- What the run's protocols add to the channel.
local getModifiers: (() -> { reviveExtraSeconds: number })? = nil

local downedProgress: { [Player]: number } = {}
local wipeOfferActive = false
local wipeOfferEndsAt = 0
local surrenderedPlayers: { [Player]: boolean } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function isPlayerStanding(player: Player): boolean
	if not player.Parent then
		return false
	end
	if player:GetAttribute(Attr.Player.Downed) == true then
		return false
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local function rootPositionOf(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return nil
end

local function resetChannel(player: Player)
	player:SetAttribute(Attr.Player.ReviveProgress, 0)
	player:SetAttribute(Attr.Player.ReviveSeconds, 0)
end

local function countSurrenders(): (number, number)
	local players = Players:GetPlayers()
	local surrendered = 0
	for _, p in ipairs(players) do
		if surrenderedPlayers[p] then
			surrendered += 1
		end
	end
	return surrendered, #players
end

local function syncWipeWorldAttributes()
	if not world then
		return
	end
	local surrendered, squadCount = countSurrenders()
	world:SetAttribute(Attr.World.WipeReviveActive, wipeOfferActive)
	world:SetAttribute(Attr.World.WipeReviveEndsAt, if wipeOfferActive then wipeOfferEndsAt else 0)
	world:SetAttribute(Attr.World.WipeReviveDuration, Config.WIPE_REVIVE_SECONDS)
	world:SetAttribute(Attr.World.WipeSurrenderCount, if wipeOfferActive then surrendered else 0)
	world:SetAttribute(Attr.World.WipeSquadCount, if wipeOfferActive then squadCount else 0)
end

local function clearWipeOfferState()
	wipeOfferActive = false
	wipeOfferEndsAt = 0
	table.clear(surrenderedPlayers)
	for _, p in ipairs(Players:GetPlayers()) do
		p:SetAttribute(Attr.Player.WipeSurrendered, false)
	end
	syncWipeWorldAttributes()
end

function ReviveService.isDowned(player: Player): boolean
	return player:GetAttribute(Attr.Player.Downed) == true
end

function ReviveService.isWipeOfferActive(): boolean
	return wipeOfferActive
end

function ReviveService.isAnyoneStanding(): boolean
	for _, player in ipairs(Players:GetPlayers()) do
		if isPlayerStanding(player) then
			return true
		end
	end
	return false
end

local function finalizeWipeDefeat()
	clearWipeOfferState()
	local outcome = ReviveRules.resolveWipe(onWipeOffer)
	if outcome == "defeat" then
		table.clear(downedProgress)
		for _, p in ipairs(Players:GetPlayers()) do
			p:SetAttribute(Attr.Player.Downed, false)
			resetChannel(p)
			p:SetAttribute(Attr.Player.WipeSurrendered, false)
		end
		-- Transition RunState to `"defeat"` BEFORE killing Humanoids so `Humanoid.Died` listeners
		-- see the run is already over and never re-open a wipe offer or schedule a respawn.
		if onSquadWipe then
			onSquadWipe()
		end
		for _, p in ipairs(Players:GetPlayers()) do
			local character = p.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 then
				humanoid.Health = 0
			end
		end
	end
end

local function startWipeOffer()
	if wipeOfferActive then
		return
	end
	if isInRun and not isInRun() then
		return
	end
	wipeOfferActive = true
	wipeOfferEndsAt = now() + Config.WIPE_REVIVE_SECONDS
	table.clear(surrenderedPlayers)
	for _, p in ipairs(Players:GetPlayers()) do
		p:SetAttribute(Attr.Player.WipeSurrendered, false)
		resetChannel(p)
	end
	syncWipeWorldAttributes()
end

-- Called by `CombatService.hurt` right when incoming damage would reduce `player` to <= 0 HP.
-- Always drops `player` into `Downed` at 1 HP during an active run; if nobody remains standing,
-- opens the 20 s wipe-revive countdown before killing the squad and showing `RunResult`.
function ReviveService.onLethalDamage(player: Player): boolean
	if isInRun and not isInRun() then
		return false
	end
	if player:GetAttribute(Attr.Player.Downed) == true or wipeOfferActive then
		return true
	end

	local standingOthers = 0
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= player and isPlayerStanding(other) then
			standingOthers += 1
		end
	end

	downedProgress[player] = 0
	player:SetAttribute(Attr.Player.Downed, true)
	resetChannel(player)
	if onPlayerDowned then
		onPlayerDowned(player)
	end
	local pos = rootPositionOf(player)
	if pos then
		Remotes.CombatSfx:FireAllClients("playerDowned", pos)
	end

	if ReviveRules.shouldStartWipeCountdown(standingOthers) then
		startWipeOffer()
	end
	return true
end

-- Called by `RunDirector` if a character dies outside `CombatService.hurt` (e.g. void or Reset).
function ReviveService.onCharacterDied(player: Player)
	downedProgress[player] = nil
	if isInRun and not isInRun() then
		return
	end
	if wipeOfferActive then
		return
	end
	local statuses: { ReviveRules.MemberStatus } = {}
	for _, p in ipairs(Players:GetPlayers()) do
		table.insert(statuses, { standing = isPlayerStanding(p) })
	end
	if ReviveRules.isSquadWiped(statuses) then
		startWipeOffer()
	end
end

-- Remote "SurrenderWipe()": lets a player vote to skip the remaining wipe-revive countdown.
-- Solo ends the countdown immediately; co-op ends once every active squad member surrenders.
function ReviveService.surrenderWipe(player: Player)
	if not wipeOfferActive then
		return
	end
	surrenderedPlayers[player] = true
	player:SetAttribute(Attr.Player.WipeSurrendered, true)
	syncWipeWorldAttributes()
	local surrendered, squadCount = countSurrenders()
	if ReviveRules.allSurrendered(surrendered, squadCount) then
		finalizeWipeDefeat()
	end
end

-- `immunityBonus` is what the rescuers' skill trees add; none when a cleared room gets them up.
local function completeRevive(player: Player, immunityBonus: number?)
	downedProgress[player] = nil
	player:SetAttribute(Attr.Player.Downed, false)
	resetChannel(player)

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if character and humanoid and humanoid.Health > 0 then
		humanoid.Health = ReviveRules.reviveHealth(humanoid.MaxHealth, PermanentStats.of(player).reviveHealth)
		local immunity = Config.ALLY_REVIVE_IMMUNITY_SECONDS + (immunityBonus or 0)
		character:SetAttribute(Attr.Character.InvulnerableUntil, now() + immunity)
	end
	if onPlayerRevived then
		onPlayerRevived(player)
	end
	local pos = rootPositionOf(player)
	if pos then
		Remotes.CombatSfx:FireAllClients("playerRevived", pos)
	end
end

function ReviveService.reviveDownedAll()
	for _, player in ipairs(Players:GetPlayers()) do
		if player:GetAttribute(Attr.Player.Downed) == true then
			completeRevive(player)
		end
	end
end

function ReviveService.resetAll()
	table.clear(downedProgress)
	clearWipeOfferState()
	for _, player in ipairs(Players:GetPlayers()) do
		player:SetAttribute(Attr.Player.Downed, false)
		resetChannel(player)
		player:SetAttribute(Attr.Player.WipeSurrendered, false)
	end
end

function ReviveService.forget(player: Player)
	downedProgress[player] = nil
	surrenderedPlayers[player] = nil
	if wipeOfferActive then
		local remaining = 0
		local surrendered = 0
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= player then
				remaining += 1
				if surrenderedPlayers[other] then
					surrendered += 1
				end
			end
		end
		if remaining == 0 then
			clearWipeOfferState()
		elseif ReviveRules.allSurrendered(surrendered, remaining) then
			finalizeWipeDefeat()
		else
			syncWipeWorldAttributes()
		end
		return
	end
	-- If the last standing teammate disconnects mid-run while others remain downed, open wipe countdown.
	if isInRun and isInRun() then
		local statuses: { ReviveRules.MemberStatus } = {}
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= player then
				table.insert(statuses, { standing = isPlayerStanding(other) })
			end
		end
		if #statuses > 0 and ReviveRules.isSquadWiped(statuses) then
			startWipeOffer()
		end
	end
end

-- Which of `players` are reviving `player`, and what their perks give (`ReviveRules.bestPerks`).
local function rescuersOf(
	player: Player,
	downedPos: Vector3,
	players: { Player },
	t: number
): ({ Player }, number, number)
	local rescuers: { Player } = {}
	local perks: { ReviveRules.RescuerPerks } = {}
	for _, candidate in ipairs(players) do
		local pos = if candidate ~= player and isPlayerStanding(candidate) then rootPositionOf(candidate) else nil
		if pos then
			local stunnedUntil = candidate:GetAttribute(Attr.Player.StunnedUntil)
			local stunned = type(stunnedUntil) == "number" and t < stunnedUntil
			local grabbed = candidate:GetAttribute(Attr.Player.Grabbed) == true
			if ReviveRules.isValidRescuer(pos, downedPos, false, stunned, grabbed) then
				local stats = PermanentStats.of(candidate)
				table.insert(rescuers, candidate)
				table.insert(perks, {
					reviveSeconds = stats.reviveSeconds,
					reviveImmunitySeconds = stats.reviveImmunitySeconds,
				})
			end
		end
	end
	return rescuers, ReviveRules.bestPerks(perks)
end

local function step(dt: number)
	if isInRun and not isInRun() then
		if wipeOfferActive then
			clearWipeOfferState()
		end
		return
	end

	if wipeOfferActive then
		local _, _, expired = ReviveRules.wipeCountdownRemaining(wipeOfferEndsAt, now(), Config.WIPE_REVIVE_SECONDS)
		local surrendered, squadCount = countSurrenders()
		if expired or ReviveRules.allSurrendered(surrendered, squadCount) then
			finalizeWipeDefeat()
		end
		return
	end

	if next(downedProgress) == nil then
		return
	end

	local t = now()
	local players = Players:GetPlayers()
	local statuses: { ReviveRules.MemberStatus } = {}
	for _, p in ipairs(players) do
		table.insert(statuses, { standing = isPlayerStanding(p) })
	end
	if ReviveRules.isSquadWiped(statuses) then
		startWipeOffer()
		return
	end

	for player, curProg in pairs(downedProgress) do
		if not player.Parent or player:GetAttribute(Attr.Player.Downed) ~= true then
			downedProgress[player] = nil
			continue
		end
		local downedPos = rootPositionOf(player)
		if not downedPos then
			downedProgress[player] = 0
			resetChannel(player)
			continue
		end

		local rescuers, secondsOff, immunityBonus = rescuersOf(player, downedPos, players, t)
		local helpers = #rescuers
		local extraSeconds = if getModifiers then getModifiers().reviveExtraSeconds else 0
		local reviveSeconds = Config.ALLY_REVIVE_SECONDS - secondsOff + extraSeconds
		local nextProg, completed = ReviveRules.stepChannel(curProg, dt, helpers, reviveSeconds)
		if completed then
			completeRevive(player, immunityBonus)
			if tally then
				for _, rescuer in ipairs(rescuers) do
					tally(rescuer, "revives", 1)
				end
			end
		elseif helpers == 0 then
			downedProgress[player] = 0
			resetChannel(player)
		else
			downedProgress[player] = nextProg
			player:SetAttribute(Attr.Player.ReviveSeconds, ReviveRules.channelSeconds(helpers, reviveSeconds))
			player:SetAttribute(Attr.Player.ReviveProgress, nextProg)
		end
	end
end

function ReviveService.start(deps: {
	world: Instance?,
	isInRun: (() -> boolean)?,
	onSquadWipe: (() -> ())?,
	onPlayerDowned: ((Player) -> ())?,
	onPlayerRevived: ((Player) -> ())?,
	onWipeOffer: (() -> string)?,
	tally: ((Player, "revives", number) -> ())?,
	getModifiers: (() -> { reviveExtraSeconds: number })?,
})
	world = deps.world
	isInRun = deps.isInRun
	onSquadWipe = deps.onSquadWipe
	onPlayerDowned = deps.onPlayerDowned
	onPlayerRevived = deps.onPlayerRevived
	onWipeOffer = deps.onWipeOffer
	tally = deps.tally
	getModifiers = deps.getModifiers

	syncWipeWorldAttributes()

	Players.PlayerAdded:Connect(function(player: Player)
		player:SetAttribute(Attr.Player.Downed, false)
		resetChannel(player)
		player:SetAttribute(Attr.Player.WipeSurrendered, false)
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		player:SetAttribute(Attr.Player.Downed, false)
		resetChannel(player)
		player:SetAttribute(Attr.Player.WipeSurrendered, false)
	end

	RunService.Heartbeat:Connect(step)
end

return ReviveService
