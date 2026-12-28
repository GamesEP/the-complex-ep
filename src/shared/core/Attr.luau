--!strict
--[[
	Every attribute name in the game, grouped by the instance that holds it.

	Replicated state is this game's preferred server→client channel, and an attribute is addressed
	by nothing but its name: a server writing `"Downed"` and a client reading `"Dowend"` agree in
	every test and the client sees `nil` forever. A constant here turns that into an error — offline
	in the `attributes` suite, which also refuses a string literal in any attribute call, and at
	first use, because an unknown key on a group throws instead of answering `nil`.

	Each value is the attribute's real name, so renaming a constant never renames an attribute.
	Known keys are plain fields: only a miss reaches the metatable, so a hot loop pays nothing.
	See docs/net-contract.md.
]]

local Attr = {}

-- A miss on a group is a typo, and a typo that answers nil is a silent desync. Only `__index` is
-- set, and only on the group: every registered name is a raw field and never reaches it.
local function group<T>(groupName: string, names: T): T
	return setmetatable(names :: any, {
		__index = function(_: any, key: any)
			error(`Attr.{groupName}.{tostring(key)} is not a registered attribute`, 2)
		end,
		__newindex = function(_: any, key: any)
			error(`Attr.{groupName}.{tostring(key)} cannot be added at runtime — register it in Attr`, 2)
		end,
	}) :: any
end

-- `ReplicatedStorage`: what the place file says about itself. Stamped by the place's project
-- (`lobby.project.json`, `run.project.json`), never written at runtime. See docs/places.md.
Attr.Game = group("Game", {
	Place = "Place",
})

-- `workspace.World`: the room and the run, read by every client's HUD.
Attr.World = group("World", {
	ArenaModel = "ArenaModel",
	-- The group blessing in each slot of this run and its owner's display name; "" with none
	-- (BlessingService).
	BlessingCombat = "BlessingCombat",
	BlessingCombatBy = "BlessingCombatBy",
	BlessingFortune = "BlessingFortune",
	BlessingFortuneBy = "BlessingFortuneBy",
	BossHealth = "BossHealth",
	BossMaxHealth = "BossMaxHealth",
	BossName = "BossName",
	BossPhase = "BossPhase",
	DebugAiMode = "DebugAiMode",
	DebugSandbox = "DebugSandbox",
	Difficulty = "Difficulty",
	DoorOpen = "DoorOpen",
	EnemiesLeft = "EnemiesLeft",
	Floor = "Floor",
	FloorCount = "FloorCount",
	IsBossRoom = "IsBossRoom",
	-- The Containment Protocols of the run (`Protocols.encode` text), what they add to the payout as a
	-- fraction, and whether it is the weekly trial (RunDirector/ActiveProtocols).
	ProtocolBonus = "ProtocolBonus",
	-- Why the run is not played with the protocols that were asked for, to be read once, as the JSON of a
	-- `Text.Message`; "" when it is.
	ProtocolNotice = "ProtocolNotice",
	Protocols = "Protocols",
	-- Server time at which the vote to play again closes; 0 with no vote or no deadline (ReplayBoard).
	ReplayEndsAt = "ReplayEndsAt",
	Room = "Room",
	RoomCount = "RoomCount",
	RoomName = "RoomName",
	RoomState = "RoomState",
	RoomsCleared = "RoomsCleared",
	RunElapsed = "RunElapsed",
	RunKills = "RunKills",
	RunStartedAt = "RunStartedAt",
	RunState = "RunState",
	TotalRoomCount = "TotalRoomCount",
	-- Lobby only: the week whose trial is on, as `Protocols.weekOf` counts them (GroupProtocols).
	TrialWeek = "TrialWeek",
	Wave = "Wave",
	WaveCount = "WaveCount",
	WeeklyTrial = "WeeklyTrial",
	-- Server time until which an open purchase window can keep the wipe countdown stopped; 0 when it is
	-- running. `WipeReviveEndsAt` already counts that pause (WipeOffer).
	WipePausedUntil = "WipePausedUntil",
	WipeReviveActive = "WipeReviveActive",
	WipeReviveEndsAt = "WipeReviveEndsAt",
	WipeSquadCount = "WipeSquadCount",
	WipeSurrenderCount = "WipeSurrenderCount",
})

-- The `Player` object. Survives respawn, so anything about the person rather than the body.
-- Feature flags are here too but not listed: their names are built by `Flags.attribute`.
Attr.Player = group("Player", {
	AbilityLevel1 = "AbilityLevel1",
	AbilityLevel2 = "AbilityLevel2",
	AbilityLevel3 = "AbilityLevel3",
	AbilitySlot1 = "AbilitySlot1",
	AbilitySlot2 = "AbilitySlot2",
	AbilitySlot3 = "AbilitySlot3",
	ArmorShredFactor = "ArmorShredFactor",
	ArmorShredUntil = "ArmorShredUntil",
	-- The combat blessing acting on this player in the run, as an id; read by `PermanentStats.of`.
	Blessing = "Blessing",
	-- What the saved profile has, as `Blessings.encode` text: "edge:2,wind:1" and "combat:edge".
	BlessingCharges = "BlessingCharges",
	BlessingsArmed = "BlessingsArmed",
	BlockReadyAt = "BlockReadyAt",
	Blocking = "Blocking",
	-- When the saved Cenizas boost ends, in Unix time; 0 with none. Absent without a ready profile.
	BoostEndsAt = "BoostEndsAt",
	BulwarkReadyAt = "BulwarkReadyAt",
	BulwarkUntil = "BulwarkUntil",
	ChargingHeavy = "ChargingHeavy",
	-- Desktop control scheme preferences persisted by ControlSettingsService (docs/controls.md).
	ControlScheme = "ControlScheme",
	-- The saved Cenizas balance; absent without a ready profile (docs/progression.md).
	Currency = "Currency",
	CursorReticle = "CursorReticle",
	DamageBuffUntil = "DamageBuffUntil",
	DashCharges = "DashCharges",
	DashReadyAt = "DashReadyAt",
	DebugDamageMult = "DebugDamageMult",
	DebugFrameDump = "DebugFrameDump",
	DebugGodMode = "DebugGodMode",
	DebugNoCooldowns = "DebugNoCooldowns",
	DefenseBuffUntil = "DefenseBuffUntil",
	Downed = "Downed",
	-- Whether enemies, and the scene, cast shadows on this player's screen (docs/controls.md).
	EnemyShadows = "EnemyShadows",
	ExecuteReadyAt = "ExecuteReadyAt",
	-- The Hazañas done, as `Progression.encodeIds` text, and the teammates rescued so far, counted up to
	-- what the Hazaña asks for; both absent without a ready profile (docs/progression.md).
	FeatRevives = "FeatRevives",
	Feats = "Feats",
	FrostSealReadyAt = "FrostSealReadyAt",
	FrostStacks = "FrostStacks",
	FrostUntil = "FrostUntil",
	GrabGoal = "GrabGoal",
	GrabImmuneUntil = "GrabImmuneUntil",
	GrabProgress = "GrabProgress",
	GrabWarningUntil = "GrabWarningUntil",
	Grabbed = "Grabbed",
	-- Group revives bought and not spent; absent without a ready profile (docs/revive.md).
	GroupRevives = "GroupRevives",
	HasDashBoost = "HasDashBoost",
	HasDoubleDash = "HasDoubleDash",
	HasDoubleJump = "HasDoubleJump",
	HasOvercharge = "HasOvercharge",
	-- Has won a run, which unlocks the Containment Protocols; false without a ready profile.
	HasProtocols = "HasProtocols",
	HasSwiftDash = "HasSwiftDash",
	HealPulseReadyAt = "HealPulseReadyAt",
	Health = "Health",
	HeavyChargeStart = "HeavyChargeStart",
	HeavyReadyAt = "HeavyReadyAt",
	IceSlipUntil = "IceSlipUntil",
	-- Infusiones y Dúos (CD-09): the infusion id in each action slot, and the owned Dúo ids (csv).
	InfusionAttack = "InfusionAttack",
	InfusionDash = "InfusionDash",
	InfusionDuos = "InfusionDuos",
	InfusionParry = "InfusionParry",
	IsAdmin = "IsAdmin",
	-- Client-local: set from the Studio command bar to emulate a phone (ScreenMetrics).
	LayoutTouch = "LayoutTouch",
	LayoutViewport = "LayoutViewport",
	LightLanceReadyAt = "LightLanceReadyAt",
	MaxHealth = "MaxHealth",
	MouseAimAssist = "MouseAimAssist",
	MouseDashToCursor = "MouseDashToCursor",
	-- The person's sound settings, 0..1 (docs/controls.md).
	MusicVolume = "MusicVolume",
	OverDriveChargeStart = "OverDriveChargeStart",
	OverDriveCharging = "OverDriveCharging",
	OverDriveReadyAt = "OverDriveReadyAt",
	-- Sobrecarga (CD-08): the meter (0..1), when the active burst ends, and its sync bonus.
	OverchargeBonus = "OverchargeBonus",
	OverchargeMeter = "OverchargeMeter",
	OverchargeUntil = "OverchargeUntil",
	-- What the saved profile owns, as `Progression.encodeIds` text; read by the unlock screen (RP-08).
	OwnedAbilities = "OwnedAbilities",
	OwnedNodes = "OwnedNodes",
	OwnedPerks = "OwnedPerks",
	ParryUntil = "ParryUntil",
	ParryWarningUntil = "ParryWarningUntil",
	PartyDifficulty = "PartyDifficulty",
	-- Every member of the group has the protocols unlocked (GroupProtocols).
	PartyHasProtocols = "PartyHasProtocols",
	PartyId = "PartyId",
	PartyLocked = "PartyLocked",
	PartyOrder = "PartyOrder",
	PartyPrivacy = "PartyPrivacy",
	-- The protocols the group will play with, as `Protocols.encode` text (GroupProtocols).
	PartyProtocols = "PartyProtocols",
	PartyRole = "PartyRole",
	PlagueScytheReadyAt = "PlagueScytheReadyAt",
	-- The saved profile: "loading", "ready" or "unsaved" (docs/persistence.md).
	ProfileStatus = "ProfileStatus",
	ProtectBuffUntil = "ProtectBuffUntil",
	ProtectFieldReadyAt = "ProtectFieldReadyAt",
	ProtectShieldHP = "ProtectShieldHP",
	ProtectShieldMaxHP = "ProtectShieldMaxHP",
	-- Ground zones without their halo, smoke and light; their edge stays (docs/controls.md).
	ReducedGround = "ReducedGround",
	-- Fewer sparks, lights and ambience; never a warning (docs/controls.md).
	ReducedVfx = "ReducedVfx",
	-- This player's answer once the run is over: "" (or absent), "again" or "leave" (ReplayBoard).
	ReplayChoice = "ReplayChoice",
	-- The trip back to the Lobby: "" (or absent), "going" while it is being tried, "failed" once it
	-- is over for good and the player can ask again (Travel).
	ReturnTrip = "ReturnTrip",
	ReviveProgress = "ReviveProgress",
	-- How long the revive channel on this player takes with the rescuers it has now; 0 with none.
	ReviveSeconds = "ReviveSeconds",
	-- What this run has paid, for RunResult; absent until it has paid (docs/progression.md).
	RunEarnedBlessing = "RunEarnedBlessing",
	RunEarnedBoost = "RunEarnedBoost",
	RunEarnedBosses = "RunEarnedBosses",
	RunEarnedEnemies = "RunEarnedEnemies",
	RunEarnedFloors = "RunEarnedFloors",
	RunEarnedProtocols = "RunEarnedProtocols",
	RunEarnedRooms = "RunEarnedRooms",
	RunEarnedTotal = "RunEarnedTotal",
	-- The weekly trial's payment, only in the run that won it.
	RunEarnedTrial = "RunEarnedTrial",
	-- What this player did best, as a `RunTitles` id; absent until the run ends (RunTally).
	RunTitle = "RunTitle",
	SceneShadows = "SceneShadows",
	ScreenShake = "ScreenShake",
	SfxVolume = "SfxVolume",
	ShockwaveReadyAt = "ShockwaveReadyAt",
	SlowFactor = "SlowFactor",
	SlowUntil = "SlowUntil",
	SmokeBlindUntil = "SmokeBlindUntil",
	SpeedBuffUntil = "SpeedBuffUntil",
	SpinReadyAt = "SpinReadyAt",
	StingerReadyAt = "StingerReadyAt",
	StunnedUntil = "StunnedUntil",
	-- Style Rank (CD-04): letter index 1..7, progress to the next letter, and the run's best and
	-- time-weighted average letter for RunResult.
	StyleAverage = "StyleAverage",
	StyleBest = "StyleBest",
	StyleMeter = "StyleMeter",
	StyleRank = "StyleRank",
	TauntReadyAt = "TauntReadyAt",
	-- The last week whose trial paid this player, 0 for none; absent without a ready profile. Paid this
	-- week if it is not below `World.TrialWeek`, so a new week needs no write (docs/progression.md).
	TrialPaidWeek = "TrialPaidWeek",
	UpgradeCooldownMult = "UpgradeCooldownMult",
	UpgradeCritChance = "UpgradeCritChance",
	UpgradeDamageMult = "UpgradeDamageMult",
	UpgradeHeavyChargeMult = "UpgradeHeavyChargeMult",
	UpgradeLifeOnKill = "UpgradeLifeOnKill",
	UpgradeMaxHealthBonus = "UpgradeMaxHealthBonus",
	UpgradeParryBonus = "UpgradeParryBonus",
	UpgradeSpeedMult = "UpgradeSpeedMult",
	WipeSurrendered = "WipeSurrendered",
})

-- The player's character model. Gone with the body, which is the point for i-frames.
Attr.Character = group("Character", {
	InvulnerableUntil = "InvulnerableUntil",
	-- After a revive. Apart from the i-frames because it also stops what cannot be dodged, and because
	-- a Dash writes over those.
	ReviveImmuneUntil = "ReviveImmuneUntil",
})

-- An enemy model under `World.Enemies`. `Phase` and its siblings drive every client's animator.
Attr.Enemy = group("Enemy", {
	AlertIcon = "AlertIcon",
	AttackPose = "AttackPose",
	AxeThrown = "AxeThrown",
	BeamDir = "BeamDir",
	BeamLocked = "BeamLocked",
	BeamRange = "BeamRange",
	BoneScale = "BoneScale",
	BoneShield = "BoneShield",
	BossConeArc = "BossConeArc",
	BossConeDir = "BossConeDir",
	BossConeRange = "BossConeRange",
	BossLeapRadius = "BossLeapRadius",
	BossLeapTarget = "BossLeapTarget",
	ContactRadius = "ContactRadius",
	DazeStacks = "DazeStacks",
	DebugDummy = "DebugDummy",
	-- Golpe de Gracia (CD-07): the server says this enemy can be finished; the client glows it.
	Finishable = "Finishable",
	Health = "Health",
	HitCount = "HitCount",
	Kind = "Kind",
	MaxHealth = "MaxHealth",
	MyDashDir = "MyDashDir",
	Overheating = "Overheating",
	ParryTelegraph = "ParryTelegraph",
	Petrified = "Petrified",
	Phase = "Phase",
	PhaseDuration = "PhaseDuration",
	PhaseStartedAt = "PhaseStartedAt",
	RelicHasteUntil = "RelicHasteUntil",
	RelicShield = "RelicShield",
	ReliquaryBroken = "ReliquaryBroken",
	SkinnedRig = "SkinnedRig",
	SlamRadius = "SlamRadius",
	SmokeCloaked = "SmokeCloaked",
	StunnedUntil = "StunnedUntil",
	SweepActive = "SweepActive",
	SweepDir = "SweepDir",
	SweepRange = "SweepRange",
	-- CD-03: the UserId of the player this enemy is after (0: nobody); that client marks it.
	TargetUserId = "TargetUserId",
	Weapon = "Weapon",
})

-- A Motor6D in an enemy rig asset, stamped by `scripts/lib/model-parts.luau`.
Attr.Joint = group("Joint", {
	Group = "Group",
})

-- The outer part of an area hazard, which the client dresses as VFX.
Attr.Hazard = group("Hazard", {
	HazardActive = "HazardActive",
	HazardFade = "HazardFade",
	HazardLaunchedAt = "HazardLaunchedAt",
	HazardPreset = "HazardPreset",
	HazardRadius = "HazardRadius",
	HazardTelegraph = "HazardTelegraph",
	HazardZone = "HazardZone",
})

-- `ReplicatedStorage`: server-resolved full-res image URIs for greyscale VFX textures
-- (`VfxAssetResolver`), read by pooled client VFX players (`GroundAoE`, `SlashVfx`, `ImpactVfx`, `BeamVfx`).
Attr.Vfx = group("Vfx", {
	beamEnergy = "VfxImage_beamEnergy",
	causticNoise = "VfxImage_causticNoise",
	chainLinks = "VfxImage_chainLinks",
	electricRing = "VfxImage_electricRing",
	groundCracks = "VfxImage_groundCracks",
	impactStar = "VfxImage_impactStar",
	necroSigil = "VfxImage_necroSigil",
	runeCircle = "VfxImage_runeCircle",
	sanctuaryRose = "VfxImage_sanctuaryRose",
	shadowVortex = "VfxImage_shadowVortex",
	shockRing = "VfxImage_shockRing",
	slashArc = "VfxImage_slashArc",
	slashCore = "VfxImage_slashCore",
	smokeFlipbook = "VfxImage_smokeFlipbook",
	softGlow = "VfxImage_softGlow",
	splatMask = "VfxImage_splatMask",
	whirlwindSwirl = "VfxImage_whirlwindSwirl",
})

-- A pickup model under `World.Drops`.
Attr.Drop = group("Drop", {
	BaseY = "BaseY",
})

-- A weapon model: the grip angles are authored on the asset (`scripts/models/weapons.luau`),
-- `EquippedWeapon` marks the clone welded to a character.
Attr.Weapon = group("Weapon", {
	EquippedWeapon = "EquippedWeapon",
	GripPitch = "GripPitch",
	GripRoll = "GripRoll",
	GripYaw = "GripYaw",
})

-- The arena model under `workspace.World`, telling it apart from everything else there,
-- plus interactive Gothic prop tags mounted by `ArenaDressing`.
Attr.Map = group("Map", {
	ChestOpened = "ChestOpened",
	Destructible = "Destructible",
	DestructibleKind = "DestructibleKind",
	IsArenaModel = "IsArenaModel",
})

-- A Blender kit asset (`assets/kits/`, docs/kits.md): which one a Model is, and which export of
-- it. Stamped by `scripts/build-kit.luau`, carried by every copy placed in Studio, and read by
-- `server/features/kits/KitResolver` to swap a stale copy for the current one. `Owned` marks the
-- sockets, lights and particles that came with the asset (`shared/features/kits/KitCarry`).
Attr.Kit = group("Kit", {
	Asset = "KitAsset",
	Version = "KitVersion",
	Owned = "KitOwned",
})

-- Per-slot names, indexed by slot. A slot outside the list is a bug, so it throws like a typo.
local ABILITY_SLOT = { Attr.Player.AbilitySlot1, Attr.Player.AbilitySlot2, Attr.Player.AbilitySlot3 }
local ABILITY_LEVEL = { Attr.Player.AbilityLevel1, Attr.Player.AbilityLevel2, Attr.Player.AbilityLevel3 }

function Attr.abilitySlot(slot: number): string
	return ABILITY_SLOT[slot] or error(`no ability slot {slot}`, 2)
end

function Attr.abilityLevel(slot: number): string
	return ABILITY_LEVEL[slot] or error(`no ability slot {slot}`, 2)
end

-- Per-texture resolved-URI attribute on `ReplicatedStorage` (`VfxAssetResolver`).
function Attr.vfxImage(key: string): string
	local attrName = rawget(Attr.Vfx :: any, key)
	return attrName or error(`no VFX texture key '{key}' registered in Attr.Vfx`, 2)
end

-- Every registered name, as a set per group. The `attributes` suite asks this rather than
-- walking the groups itself, so it cannot drift from what `group` built.
function Attr.groups(): { [string]: { [string]: string } }
	local out = {}
	for groupName, names in pairs(Attr :: any) do
		if type(names) == "table" then
			local copy = {}
			for key, value in pairs(names) do
				copy[key] = value
			end
			out[groupName] = copy
		end
	end
	return out
end

-- Whether `name` is a real attribute name in any group — for names held as data, like each
-- ability's `readyAttribute` in Config.
function Attr.isRegistered(name: string): boolean
	for _, names in Attr.groups() do
		for _, value in names do
			if value == name then
				return true
			end
		end
	end
	return false
end

function Attr.selfTest()
	local groups = Attr.groups()
	local count = 0
	for groupName, names in groups do
		local seen: { [string]: string } = {}
		for key, value in names do
			assert(type(value) == "string" and value ~= "", `Attr.{groupName}.{key} is not a name`)
			assert(seen[value] == nil, `Attr.{groupName}.{key} and .{seen[value]} are both "{value}"`)
			seen[value] = key
			count += 1
		end
	end
	assert(count > 0, "the registry is empty")

	assert(Attr.World.RunState == "RunState", "a known key reads back its own name")
	assert(Attr.Vfx.beamEnergy == "VfxImage_beamEnergy", "a constant's name is the attribute's, not the key")
	assert(Attr.abilitySlot(2) == "AbilitySlot2" and Attr.abilityLevel(3) == "AbilityLevel3", "slot names")

	local ok, err = pcall(function()
		return (Attr.Player :: any).Dwoned
	end)
	assert(not ok, "an unknown key errors instead of answering nil")
	assert(
		string.find(tostring(err), "Attr.Player.Dwoned is not a registered attribute", 1, true) ~= nil,
		`the error names the key: {err}`
	)
	assert(not pcall(Attr.abilitySlot, 4), "a slot past the last errors")
	-- Required here rather than at the top: the registry itself depends on nothing.
	local Config = require(script.Parent.Config) :: any
	assert(
		#ABILITY_SLOT == Config.ABILITY_SLOTS and #ABILITY_LEVEL == Config.ABILITY_SLOTS,
		`Config.ABILITY_SLOTS is {Config.ABILITY_SLOTS} but Attr names {#ABILITY_SLOT} slots`
	)
	assert(not pcall(function()
		(Attr.World :: any).Invented = "Invented"
	end), "a group cannot grow at runtime")

	assert(Attr.isRegistered("SpinReadyAt") and not Attr.isRegistered("Dwoned"), "isRegistered")
	assert(rawget(Attr.Enemy :: any, "Phase") == "Phase", "a known key is a raw field, never the metamethod")
end

return Attr
