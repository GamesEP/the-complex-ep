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
	    `WipeReviveEndsAt`), kept by `WipeOffer`. When the counter expires or all players click Surrender
	    (`SurrenderWipe`), triggers `onSquadWipe()` and kills each player's `Humanoid` (`Health = 0`) so
	    Roblox's real death animation plays cleanly without respawning.
	  - A saved group revive (`groupRevives` in the profile, where a purchase puts it) spent while that
	    countdown is open gets everybody up. See docs/revive.md.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Text = require(Shared.core.Text)
local PermanentStats = require(Shared.features.progression.PermanentStats)
local ProfileSchema = require(Shared.features.progression.ProfileSchema)
local ReviveRules = require(Shared.features.revive.ReviveRules)

local CharacterLoader = require(script.Parent.Parent.Parent.core.CharacterLoader)
local GroupReturn = require(script.Parent.GroupReturn)
local WipeOffer = require(script.Parent.WipeOffer)

local ReviveService = {}

type ProfileData = ProfileSchema.ProfileData
type Record = (string, string, string, { [string]: any }?) -> ()

local isInRun: (() -> boolean)? = nil
local onSquadWipe: (() -> ())? = nil
local onPlayerDowned: ((Player) -> ())? = nil
local onPlayerRevived: ((Player) -> ())? = nil
-- Somebody was downed, or died without being downed.
local onFall: (() -> ())? = nil
-- A teammate's proximity revive was completed, once per rescuer.
local onRescue: ((Player) -> ())? = nil
local tally: ((Player, "revives", number) -> ())? = nil
-- What the run's protocols add to the channel.
local getModifiers: (() -> { reviveExtraSeconds: number })? = nil
local readProfile: ((Player) -> ProfileData?)? = nil
local updateProfile: ((Player, (ProfileData) -> ()) -> boolean)? = nil
local saveProfileAsync: ((Player) -> boolean)? = nil
local releaseGrab: ((Player) -> ())? = nil
local record: Record? = nil

local SAVED_NOTICE = Text.msg("run.reviveSaved")

local downedProgress: { [Player]: number } = {}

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
	return CharacterLoader.livingHumanoid(player) ~= nil
end

-- Whoever is getting a new body from a group revive counts: otherwise the last enemy falling meanwhile
-- would find nobody alive to clear the room for, and a teammate going down would open another wipe.
local function countsAsStanding(player: Player): boolean
	return GroupReturn.isReturning(player) or isPlayerStanding(player)
end

local function isSquadWiped(leaving: Player?): boolean
	local statuses: { ReviveRules.MemberStatus } = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= leaving then
			table.insert(statuses, { standing = countsAsStanding(player) })
		end
	end
	return ReviveRules.isSquadWiped(statuses)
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

function ReviveService.isDowned(player: Player): boolean
	return player:GetAttribute(Attr.Player.Downed) == true
end

function ReviveService.isWipeOfferActive(): boolean
	return WipeOffer.isOpen()
end

function ReviveService.isAnyoneStanding(): boolean
	for _, player in ipairs(Players:GetPlayers()) do
		if countsAsStanding(player) then
			return true
		end
	end
	return false
end

local function finalizeWipeDefeat()
	WipeOffer.close()
	table.clear(downedProgress)
	for _, p in ipairs(Players:GetPlayers()) do
		p:SetAttribute(Attr.Player.Downed, false)
		resetChannel(p)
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

local function startWipeOffer()
	if WipeOffer.isOpen() or (isInRun and not isInRun()) then
		return
	end
	WipeOffer.open()
	for _, p in ipairs(Players:GetPlayers()) do
		resetChannel(p)
	end
end

local function letGo(player: Player)
	if releaseGrab then
		releaseGrab(player)
	end
end

-- On the ground at 1 HP; whoever calls sets the health.
local function layDown(player: Player)
	downedProgress[player] = 0
	player:SetAttribute(Attr.Player.Downed, true)
	resetChannel(player)
	letGo(player)
	if onFall then
		onFall()
	end
	if onPlayerDowned then
		onPlayerDowned(player)
	end
	local pos = rootPositionOf(player)
	if pos then
		Remotes.CombatSfx:FireAllClients("playerDowned", pos)
	end
end

-- Called by `CombatService.hurt` right when incoming damage would reduce `player` to <= 0 HP.
-- Always drops `player` into `Downed` at 1 HP during an active run; if nobody remains standing,
-- opens the 20 s wipe-revive countdown before killing the squad and showing `RunResult`.
function ReviveService.onLethalDamage(player: Player): boolean
	if isInRun and not isInRun() then
		return false
	end
	if player:GetAttribute(Attr.Player.Downed) == true or WipeOffer.isOpen() then
		return true
	end
	-- About to be got up. Going down now, alone, would open the countdown under the revive.
	if GroupReturn.isReturning(player) then
		return true
	end

	local standingOthers = 0
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= player and countsAsStanding(other) then
			standingOthers += 1
		end
	end

	layDown(player)
	if ReviveRules.shouldStartWipeCountdown(standingOthers) then
		startWipeOffer()
	end
	return true
end

-- Called by `RunDirector` if a character dies outside `CombatService.hurt` (e.g. void or Reset).
function ReviveService.onCharacterDied(player: Player)
	downedProgress[player] = nil
	-- Whoever holds them would hold their next body.
	letGo(player)
	if isInRun and not isInRun() then
		return
	end
	if onFall then
		onFall()
	end
	if isSquadWiped() then
		startWipeOffer()
	end
end

-- Remote "SurrenderWipe()": lets a player vote to skip the remaining wipe-revive countdown.
-- Solo ends the countdown immediately; co-op ends once every active squad member surrenders.
function ReviveService.surrenderWipe(player: Player)
	WipeOffer.surrender(player)
	if WipeOffer.isLost() then
		finalizeWipeDefeat()
	end
end

-- Remote "ReviveWindow(open)".
ReviveService.setWindow = WipeOffer.setWindow

-- Gets up a player whose body is alive, with `immunity` seconds in which nothing hits or grabs them.
local function standUp(player: Player, isFullHealth: boolean, immunity: number)
	downedProgress[player] = nil
	player:SetAttribute(Attr.Player.Downed, false)
	resetChannel(player)

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if character and humanoid and humanoid.Health > 0 then
		humanoid.Health = if isFullHealth
			then humanoid.MaxHealth
			else ReviveRules.reviveHealth(humanoid.MaxHealth, PermanentStats.of(player).reviveHealth)
		character:SetAttribute(Attr.Character.ReviveImmuneUntil, now() + immunity)
	end
	if onPlayerRevived then
		onPlayerRevived(player)
	end
	local pos = rootPositionOf(player)
	if pos then
		Remotes.CombatSfx:FireAllClients("playerRevived", pos)
	end
end

-- `immunityBonus` is what the rescuers' skill trees add; none when a cleared room gets them up.
local function completeRevive(player: Player, immunityBonus: number?)
	standUp(player, false, Config.ALLY_REVIVE_IMMUNITY_SECONDS + (immunityBonus or 0))
end

local function standUpWithGroup(player: Player)
	standUp(player, true, Config.WIPE_REVIVE_IMMUNITY_SECONDS)
end

-- Absent without a ready profile.
local function publishSavedRevives(player: Player)
	local profile = if readProfile then readProfile(player) else nil
	player:SetAttribute(Attr.Player.GroupRevives, if profile then profile.groupRevives else nil)
end

-- `payer` spent the revive.
local function reviveSquad(payer: Player)
	WipeOffer.close()
	table.clear(downedProgress)
	local dead: { Player } = {}
	local hasSomeoneUp = false
	for _, player in ipairs(Players:GetPlayers()) do
		if CharacterLoader.livingHumanoid(player) then
			hasSomeoneUp = true
			standUpWithGroup(player)
		else
			player:SetAttribute(Attr.Player.Downed, false)
			table.insert(dead, player)
		end
	end
	GroupReturn.begin(payer, dead, hasSomeoneUp)
end

-- Nobody got up. Does not yield: `leaving` has their profile only until this frame ends.
local function giveBackRevive(payer: Player, leaving: Player?)
	local isBack = updateProfile ~= nil and updateProfile(payer, function(data)
		data.groupRevives += 1
	end)
	publishSavedRevives(payer)
	if record then
		record("monetization", "revive-returned", "a group revive got nobody up", {
			userId = payer.UserId,
			isBack = isBack,
		})
	end
	-- What was spent may be saved already. Leaving saves by itself.
	if isBack and saveProfileAsync and payer ~= leaving then
		task.spawn(saveProfileAsync, payer)
	end
end

-- Remote "UseGroupRevive()", and every group revive just bought: the purchase is in the profile first,
-- so one that arrives with no wipe open, or second for the same one, simply stays there. Nothing here
-- yields: a wipe cannot close between taking the revive and using it. True when it was spent.
function ReviveService.onSavedRevive(player: Player): boolean
	local profile = if readProfile then readProfile(player) else nil
	local isUsed = false
	if
		updateProfile
		and profile
		and profile.groupRevives > 0
		and WipeOffer.isOpen()
		and (isInRun == nil or isInRun())
	then
		isUsed = updateProfile(player, function(data)
			data.groupRevives -= 1
		end)
	end
	publishSavedRevives(player)
	if isUsed then
		reviveSquad(player)
		if record then
			record("monetization", "revive-used", "a saved group revive was spent", { userId = player.UserId })
		end
	end
	return isUsed
end

-- A group revive was just bought. Whoever paid for one that nothing used would see no sign of it.
function ReviveService.onRevivePurchased(player: Player)
	if not ReviveService.onSavedRevive(player) then
		Remotes.RunNotice:FireClient(player, SAVED_NOTICE)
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
	GroupReturn.cancel()
	WipeOffer.close()
	for _, player in ipairs(Players:GetPlayers()) do
		player:SetAttribute(Attr.Player.Downed, false)
		resetChannel(player)
	end
end

-- Before a teleport home. Safe to repeat.
ReviveService.settleLeaver = GroupReturn.settleLeaver

function ReviveService.forget(player: Player)
	downedProgress[player] = nil
	GroupReturn.forget(player)
	if WipeOffer.isOpen() then
		WipeOffer.forget(player)
		if WipeOffer.isLost(player) then
			finalizeWipeDefeat()
		end
		return
	end
	-- If the last standing teammate disconnects mid-run while others remain downed, open wipe countdown.
	if isInRun and isInRun() and isSquadWiped(player) then
		startWipeOffer()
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
		if WipeOffer.isOpen() then
			WipeOffer.close()
		end
		return
	end

	if WipeOffer.isOpen() then
		-- Nobody stands during the countdown: a body that comes too late lies down with the rest, and
		-- shares what happens to them.
		for _, player in ipairs(Players:GetPlayers()) do
			local humanoid = CharacterLoader.livingHumanoid(player)
			if humanoid and isPlayerStanding(player) then
				humanoid.Health = 1
				layDown(player)
			end
		end
		WipeOffer.step()
		if WipeOffer.isLost() then
			finalizeWipeDefeat()
		end
		return
	end

	if next(downedProgress) == nil then
		return
	end
	if isSquadWiped() then
		startWipeOffer()
		return
	end

	local t = now()
	local players = Players:GetPlayers()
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
			for _, rescuer in ipairs(rescuers) do
				if tally then
					tally(rescuer, "revives", 1)
				end
				if onRescue then
					onRescue(rescuer)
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

function ReviveService.start(
	deps: {
		world: Instance?,
		isInRun: (() -> boolean)?,
		onSquadWipe: (() -> ())?,
		onPlayerDowned: ((Player) -> ())?,
		onPlayerRevived: ((Player) -> ())?,
		onFall: (() -> ())?,
		onRescue: ((Player) -> ())?,
		tally: ((Player, "revives", number) -> ())?,
		getModifiers: (() -> { reviveExtraSeconds: number })?,
		-- Nil when the player has no profile that can be saved.
		readProfile: ((Player) -> ProfileData?)?,
		updateProfile: ((Player, (ProfileData) -> ()) -> boolean)?,
		-- True once the profile is confirmed saved. Yields.
		saveProfileAsync: ((Player) -> boolean)?,
		-- A new body for a player who died, in the room. Yields.
		respawnAsync: (Player) -> (),
		-- Whoever holds the player lets go.
		releaseGrab: ((Player) -> ())?,
		record: Record?,
	}
)
	isInRun = deps.isInRun
	onSquadWipe = deps.onSquadWipe
	onPlayerDowned = deps.onPlayerDowned
	onPlayerRevived = deps.onPlayerRevived
	onFall = deps.onFall
	onRescue = deps.onRescue
	tally = deps.tally
	getModifiers = deps.getModifiers
	readProfile = deps.readProfile
	updateProfile = deps.updateProfile
	saveProfileAsync = deps.saveProfileAsync
	releaseGrab = deps.releaseGrab
	record = deps.record

	WipeOffer.start(deps.world)
	GroupReturn.start({
		respawnAsync = deps.respawnAsync,
		standUp = standUpWithGroup,
		arrive = function(player: Player)
			standUp(player, false, 0)
		end,
		onFailed = ReviveService.onCharacterDied,
		canStandLate = function(): boolean
			return not WipeOffer.isOpen() and (isInRun == nil or isInRun())
		end,
		giveBack = giveBackRevive,
	})

	local function onPlayer(player: Player)
		player:SetAttribute(Attr.Player.Downed, false)
		resetChannel(player)
		player:SetAttribute(Attr.Player.WipeSurrendered, false)
		player:GetAttributeChangedSignal(Attr.Player.ProfileStatus):Connect(function()
			publishSavedRevives(player)
		end)
		-- It may have turned `ready` before we were watching.
		publishSavedRevives(player)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		onPlayer(player)
	end

	RunService.Heartbeat:Connect(step)
end

return ReviveService
