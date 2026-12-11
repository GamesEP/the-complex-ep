--[[
	Wiring only: build the world, wire every remote through the Dispatcher's contract, start
	the services, connect the player lifecycle. Everything with behaviour lives in a feature.

	Two rules keep this file readable as the game grows:

	  1. **No behaviour here.** If a line does something other than name a module, call its
	     `start`, or connect a lifecycle event, it belongs in a feature. This file is the one
	     place a reader can see the whole game's shape at once, and that is only true while
	     nothing is hiding in it.
	  2. **Order is only load-bearing where a comment says so.** Anywhere a `start` has to
	     come before another, say why on the line. Silent ordering is the failure that
	     reproduces once a month on a slow client.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Environment = require(Shared.core.Environment)
local SelfTests = require(Shared.core.SelfTests)
local CombatAudio = require(Shared.features.combat.CombatAudio)
local Melee = require(Shared.features.combat.Melee)
local Waves = require(Shared.features.enemies.Waves)

local Server = script.Parent

local Dispatcher = require(Server.core.Net.Dispatcher)
local VfxAssetResolver = require(Server.core.VfxAssetResolver)

local CombatService = require(Server.features.combat.CombatService)
local ControlSettingsService = require(Server.features.controls.ControlSettingsService)
local DebugService = require(Server.features.debug.DebugService)
local DropService = require(Server.features.drops.DropService)
local EnemyService = require(Server.features.enemies.EnemyService)
local FlagService = require(Server.features.flags.FlagService)
local HubService = require(Server.features.hub.HubService)
local LogSink = require(Server.features.telemetry.LogSink)
local PartyService = require(Server.features.party.PartyService)
local ReviveService = require(Server.features.revive.ReviveService)
local RunDirector = require(Server.features.run.RunDirector)
local RunTeleport = require(Server.features.hub.RunTeleport)
local StyleService = require(Server.features.style.StyleService)
local UpgradeService = require(Server.features.upgrades.UpgradeService)
local WaveDirector = require(Server.features.enemies.WaveDirector)
local ArenaDressing = require(Server.features.world.ArenaDressing)
local WorldBuilder = require(Server.features.world.WorldBuilder)

-- First, so everything below is inside the recording: a warning raised while the world is
-- still being built is exactly the one nobody is in the game to see. It announces the
-- environment and the build on the way up, which is the line every other line is read against.
LogSink.start()

-- Resolve uploaded greyscale VFX Decal IDs into full-res Image URIs on `ReplicatedStorage` once.
VfxAssetResolver.start()

-- Pure self tests, on the way up, in Studio only. They cost microseconds and they run at the
-- moment somebody is about to find out they broke something. The same assertions run offline
-- under `make test`, which is where they are cheap enough to run on every save. Discovered by
-- walking, by the offline runner's rules, so the two lists cannot drift apart.
if RunService:IsStudio() then
	SelfTests.run(Shared)
end

-- Anything the project file sets on Lighting is worth re-asserting here if the game depends on
-- it. Rojo patches Lighting when the plugin connects, and a Play pressed before that patch
-- lands clones the *old* values — so a setting that only exists in default.project.json can be
-- silently wrong for a whole Studio session. The server's Lighting replicates, so a line here
-- is self-healing where the project file alone is not.
Lighting.GlobalShadows = true
Lighting.Ambient = Config.LIGHTING_AMBIENT
Lighting.OutdoorAmbient = Config.LIGHTING_OUTDOOR_AMBIENT
Lighting.Brightness = Config.LIGHTING_BRIGHTNESS
Lighting.ClockTime = Config.LIGHTING_CLOCK_TIME

local initialMode = RunTeleport.currentServerMode()
local world = WorldBuilder.build(initialMode)
HubService.start({
	world = world,
	worldBuilder = WorldBuilder,
	initialMode = initialMode,
})
RunTeleport.start({
	record = LogSink.record,
	onTeleportFailed = function(player: Player, _result: string, errMsg: string)
		PartyService.unlockPlayerParty(player, `Teletransporte fallido: {errMsg}`)
	end,
})
PartyService.start({
	isHubMode = HubService.isHub,
	onLaunchRequest = function(payload)
		return RunTeleport.launchParty(payload, function(localPayload)
			HubService.enterLocalRun()
			RunDirector.launchFromHub(localPayload.difficulty)
		end)
	end,
})

-- Pillar 1 (VS-01): everyone starts equal with the base sword and builds their kit from 1-of-3
-- run upgrades. `RunDirector` owns the 5-room floor loop, Difficulty, StartRun/RetryRun, and pause.
StyleService.start({ isInRun = RunDirector.isInRun, isPaused = RunDirector.isPaused })
UpgradeService.start({
	onUpgradesChanged = CombatService.applyUpgrades,
	getFloor = RunDirector.getFloor,
})
-- Each takes the other through its `start` rather than by path (CLAUDE.md): enemies hurt players
-- only through CombatService.hurt, so the dash's invulnerability and Co-op Downed cover every source.
CombatService.start({
	enemies = EnemyService,
	isPaused = RunDirector.isPaused,
	onLethalDamage = ReviveService.onLethalDamage,
	onStyle = StyleService.award,
	onStyleHurt = StyleService.onHurt,
	consumeOvercharge = StyleService.consumeOvercharge,
	onBreakProps = function(player, origin, volume)
		return ArenaDressing.tryBreakInVolume(world, player, origin, volume)
	end,
})
CombatService.startCombatTick()
ReviveService.start({
	world = world,
	isInRun = RunDirector.isInRun,
	onSquadWipe = RunDirector.triggerWipe,
	onPlayerDowned = CombatService.onPlayerDowned,
	onPlayerRevived = CombatService.onPlayerRevived,
})
DropService.start({ world = world, onPickup = CombatService.applyDrop, isPaused = RunDirector.isPaused })
EnemyService.start({
	hurt = CombatService.hurt,
	world = world,
	onKill = function(pos: Vector3)
		DropService.maybeSpawn(pos, StyleService.dropBonus(CombatService.currentAttacker()))
		RunDirector.onEnemyKilled()
		CombatService.onEnemyKilled()
	end,
	canGrab = CombatService.canGrab,
	setGrabbed = CombatService.setGrabbed,
	warnGrab = CombatService.warnGrab,
	warnParry = CombatService.warnParry,
	stun = CombatService.stun,
	applyFrost = CombatService.applyFrost,
	applySlow = CombatService.applySlow,
	applyArmorShred = CombatService.applyArmorShred,
	applyIceSlip = CombatService.applyIceSlip,
	applySmokeBlind = CombatService.applySmokeBlind,
	isPaused = RunDirector.isPaused,
	inArc = Melee.inArc,
	rangedFireCue = CombatAudio.rangedFireCue,
})
WaveDirector.start({
	world = world,
	getDifficulty = RunDirector.getDifficulty,
	isPaused = RunDirector.isPaused,
})
RunDirector.start({
	world = world,
	worldBuilder = WorldBuilder,
	waveDirector = WaveDirector,
	combatService = CombatService,
	dropService = DropService,
	enemyService = EnemyService,
	upgradeService = UpgradeService,
	isHubMode = HubService.isHub,
	onHubDifficulty = PartyService.setDifficulty,
	onHubStartRequest = PartyService.requestLaunch,
	onReturnHubRequest = function(player: Player)
		RunTeleport.returnToHub(player, function()
			RunDirector.resetToPreparing()
			PartyService.unlockAll()
			HubService.enterHub()
		end)
	end,
	getTeleportDifficulty = RunTeleport.extractTeleportDifficulty,
	isAnyoneStanding = ReviveService.isAnyoneStanding,
	isWipeOfferActive = ReviveService.isWipeOfferActive,
	onPlayerDied = ReviveService.onCharacterDied,
	resetReviveAll = ReviveService.resetAll,
	resetStyleAll = StyleService.resetAll,
	reviveDownedAll = ReviveService.reviveDownedAll,
	bossEntryCue = CombatAudio.bossEntryCue,
})

-- Staff, in one place, so the flags and the admin-only remotes cannot disagree about who counts.
--
-- `Environment.isStudio()` rather than `RunService:IsStudio()`: they are the same test today, and
-- they stop being the same the moment somebody wants a universe where the team has admin. The
-- guard is written against the environment so that change is one row in Config rather than a
-- grep for IsStudio.
local function isAdmin(player: Player): boolean
	return Environment.isStudio() or table.find(Config.ADMIN_USER_IDS, player.UserId) ~= nil
end

-- Before anybody joins, so a player never spends their first frames with no flags resolved.
FlagService.start({
	isStaff = isAdmin,
	record = LogSink.record,
})
ControlSettingsService.start({
	record = LogSink.record,
})

DebugService.start({
	world = world,
	runDirector = RunDirector,
	waveDirector = WaveDirector,
	enemyService = EnemyService,
	combatService = CombatService,
	upgradeService = UpgradeService,
	dropService = DropService,
	spawnPoint = Waves.spawnPoint,
	isAdmin = isAdmin,
	record = LogSink.record,
})

-- Every client->server remote, through the contract. The Dispatcher refuses a remote with no
-- contract entry, so this list cannot quietly grow an unmetered channel.
--
-- `phases` answers the contract's `phase` field, one predicate per name in `Contract.PHASES`,
-- each from the feature that owns the answer. `init` errors when this set and the contract's
-- disagree.
Dispatcher.init({
	phases = {
		hub = HubService.isHub,
		run = function(): boolean
			return not HubService.isHub()
		end,
		fighting = function(): boolean
			return not RunDirector.isPaused()
		end,
		standing = function(player: Player): boolean
			return not ReviveService.isDowned(player)
		end,
	},
	isAdmin = isAdmin,
})

Dispatcher.connect("Attack", CombatService.attack)
Dispatcher.connect("HeavyCharge", CombatService.heavyCharge)
Dispatcher.connect("HeavyAttack", CombatService.heavyAttack)
Dispatcher.connect("Dash", CombatService.dash)
Dispatcher.connect("Spin", CombatService.spin)
Dispatcher.connect("Stinger", CombatService.stinger)
Dispatcher.connect("OverDrive", CombatService.overDrive)
Dispatcher.connect("Block", CombatService.block)
Dispatcher.connect("GrabEscape", EnemyService.onGrabEscape)
Dispatcher.connect("ChooseDifficulty", RunDirector.chooseDifficulty)
Dispatcher.connect("StartRun", RunDirector.startRun)
Dispatcher.connect("RetryRun", RunDirector.retryRun)
Dispatcher.connect("ReturnToHub", RunDirector.returnToHub)
Dispatcher.connect("SurrenderWipe", ReviveService.surrenderWipe)
Dispatcher.connect("CreateParty", PartyService.createParty)
Dispatcher.connect("SetPartyPrivacy", PartyService.setPartyPrivacy)
Dispatcher.connect("JoinParty", PartyService.joinParty)
Dispatcher.connect("InvitePlayer", PartyService.invitePlayer)
Dispatcher.connect("RespondInvite", PartyService.respondInvite)
Dispatcher.connect("LeaveParty", PartyService.leaveParty)
Dispatcher.connect("KickMember", PartyService.kickMember)
Dispatcher.connect("PickUpgrade", UpgradeService.onPickUpgrade)
Dispatcher.connect("ReplaceAbility", UpgradeService.onReplaceAbility)
Dispatcher.connect("UseAbility", CombatService.useAbility)
Dispatcher.connect("Overcharge", CombatService.overcharge)
Dispatcher.connect("SetControlSettings", ControlSettingsService.setSettings)
Dispatcher.connect("Diagnostic", LogSink.onClientReport)
Dispatcher.connect("AdminCommand", DebugService.onCommand)

local function onPlayerRemoving(player: Player)
	-- Every feature holding per-player state forgets it here. One line per feature, in the
	-- same file as the joins, so "what leaks when somebody leaves" is answerable by reading
	-- rather than by grepping for PlayerRemoving.
	CombatService.forget(player)
	ControlSettingsService.forget(player)
	DebugService.forget(player)
	EnemyService.forget(player)
	PartyService.forget(player)
	ReviveService.forget(player)
	RunTeleport.forget(player)
	UpgradeService.forget(player)
end

Players.PlayerRemoving:Connect(onPlayerRemoving)

print(`world ready: {world:GetFullName()}`)
