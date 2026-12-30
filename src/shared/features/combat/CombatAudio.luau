--!strict
--[[
	Pure rules for sound effects: combo/ability/boss/ranged cue selection, uploaded-vs-fallback
	asset id resolution, and pitch variation across combo steps and rapid horde combat.

	Kept pure so `make test` validates every cue in Config.SFX without needing Studio.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)

local CombatAudio = {}

export type SfxSpec = {
	file: string,
	fallbackId: number,
	volume: number,
	pitch: number,
	pitchSpread: number?,
	stepPitch: number?,
	maxDistance: number?,
	maxDuration: number?,
}

local MIN_PITCH = 0.25
local MAX_PITCH = 4

-- Single source of truth for the cast cue of every drafted ability so local client prediction
-- (`Effects/AbilityVfx`) and server `broadcastOthers` (`CombatService/CombatAbilities`) can never
-- disagree or double-trigger.
local ABILITY_CAST_CUES: { [string]: string } = {
	spin = "playerSpin",
	stinger = "abilityStinger",
	overdrive = "abilityOverdriveCharge",
	taunt = "abilityTaunt",
	bulwark = "abilityBulwark",
	execute = "abilityVortex",
	healPulse = "abilitySanctuary",
	protectField = "abilityBarrier",
	shockwave = "abilityShockwave",
	lightLance = "abilityLightLance",
	frostSeal = "abilityFrostSeal",
	plagueScythe = "abilityPlagueScythe",
	overcharge = "abilityOverdriveCharge",
}

local BOSS_ENTRY_CUES: { [string]: string } = {
	bossOh = "bossOhEntry",
	bossMy = "bossMyEntry",
	bossGon = "bossGonEntry",
	bossOhMyGon = "bossOhMyGonEntry",
}

-- Heavy finisher cue on the final hit of the combo; light slash on every earlier step.
function CombatAudio.attackCue(step: number, comboHits: number): string
	if comboHits >= 1 and step >= comboHits then
		return "playerAttackHeavy"
	end
	return "playerAttack"
end

-- Semantic cast cue for any ability in `Config.ABILITIES`.
function CombatAudio.abilityCastCue(abilityId: string): string?
	return ABILITY_CAST_CUES[abilityId]
end

-- Entrance stinger cue for a boss room's `bossKind`.
function CombatAudio.bossEntryCue(bossKind: string?): string
	if bossKind and BOSS_ENTRY_CUES[bossKind] then
		return BOSS_ENTRY_CUES[bossKind]
	end
	return "bossOhEntry"
end

-- Distinct ranged weapon fire cue by enemy kind and weapon variant.
function CombatAudio.rangedFireCue(kind: string?, weapon: string?): string
	if kind == "gargoyle" then
		return "enemyGargoyleFire"
	end
	if weapon == "shotgun" then
		return "enemyShotgunFire"
	elseif weapon == "plasma" then
		return "enemyArcaneFire"
	elseif weapon == "minigun" then
		return "enemyMinigunFire"
	end
	return "enemyRangedFire"
end

-- Uploaded `assets/` media always wins once synced; the public fallback keeps local Studio runs
-- audible before `make sync-assets` has run.
function CombatAudio.resolveId(spec: SfxSpec?, uploadedId: number?): number
	if not spec then
		return 0
	end
	if type(uploadedId) == "number" and uploadedId > 0 then
		return uploadedId
	end
	if type(spec.fallbackId) == "number" and spec.fallbackId > 0 then
		return spec.fallbackId
	end
	return 0
end

-- Deterministic given `unitRandom` in [0, 1], so the curve is testable offline.
function CombatAudio.playbackSpeed(spec: SfxSpec, step: number?, unitRandom: number): number
	local base = spec.pitch or 1
	local stepOffset = math.max((step or 1) - 1, 0) * (spec.stepPitch or 0)
	local spread = (math.clamp(unitRandom, 0, 1) * 2 - 1) * (spec.pitchSpread or 0)
	return math.clamp(base + stepOffset + spread, MIN_PITCH, MAX_PITCH)
end

--=============================================================================
-- Self test
--=============================================================================

local function testComboAndPitch()
	assert(CombatAudio.attackCue(1, 3) == "playerAttack", "hit 1 uses light attack cue")
	assert(CombatAudio.attackCue(2, 3) == "playerAttack", "hit 2 uses light attack cue")
	assert(CombatAudio.attackCue(3, 3) == "playerAttackHeavy", "final hit uses heavy attack cue")

	local sample: SfxSpec = {
		file = "sample.ogg",
		fallbackId = 12345,
		volume = 0.5,
		pitch = 1,
		pitchSpread = 0.1,
		stepPitch = 0.1,
	}
	assert(CombatAudio.resolveId(sample, 99999) == 99999, "uploaded asset id wins over fallback")
	assert(CombatAudio.resolveId(sample, 0) == 12345, "fallback id used when asset is not uploaded yet")
	assert(CombatAudio.resolveId(sample, nil) == 12345, "fallback id used when uploaded id is nil")
	assert(CombatAudio.resolveId(nil, 99999) == 0, "missing spec resolves to 0")

	assert(math.abs(CombatAudio.playbackSpeed(sample, 1, 0.5) - 1.0) < 1e-6, "center random keeps base pitch")
	assert(math.abs(CombatAudio.playbackSpeed(sample, 2, 0.5) - 1.1) < 1e-6, "step 2 applies stepPitch")
	assert(math.abs(CombatAudio.playbackSpeed(sample, 1, 0) - 0.9) < 1e-6, "low random subtracts pitchSpread")
	assert(math.abs(CombatAudio.playbackSpeed(sample, 1, 1) - 1.1) < 1e-6, "high random adds pitchSpread")
end

local function testSemanticSelectors()
	for abilityId in pairs(Config.ABILITIES) do
		local cue = CombatAudio.abilityCastCue(abilityId)
		assert(cue ~= nil and Config.SFX[cue] ~= nil, `ability "{abilityId}" missing semantic cast cue`)
	end
	assert(CombatAudio.abilityCastCue("unknownAbility") == nil, "unknown ability returns nil cue")

	for _, bossKind in ipairs({ "bossOh", "bossMy", "bossGon", "bossOhMyGon" }) do
		local cue = CombatAudio.bossEntryCue(bossKind)
		assert(Config.SFX[cue] ~= nil, `boss "{bossKind}" entry cue missing from Config.SFX`)
	end
	assert(CombatAudio.bossEntryCue(nil) == "bossOhEntry", "nil bossKind defaults to bossOhEntry")

	assert(CombatAudio.rangedFireCue("ranged", "rifle") == "enemyRangedFire", "rifle uses enemyRangedFire")
	assert(CombatAudio.rangedFireCue("ranged", "shotgun") == "enemyShotgunFire", "shotgun uses enemyShotgunFire")
	assert(CombatAudio.rangedFireCue("ranged", "plasma") == "enemyArcaneFire", "plasma uses enemyArcaneFire")
	assert(CombatAudio.rangedFireCue("ranged", "minigun") == "enemyMinigunFire", "minigun uses enemyMinigunFire")
	assert(CombatAudio.rangedFireCue("gargoyle", nil) == "enemyGargoyleFire", "gargoyle uses enemyGargoyleFire")
end

local function testAudioCatalog()
	local count = 0
	local seenFiles: { [string]: string } = {}
	for cue, spec in pairs(Config.SFX) do
		assert(spec.file:match("%.ogg$") ~= nil or spec.file:match("%.mp3$") ~= nil, `{cue} file must be .ogg or .mp3`)
		assert(
			seenFiles[spec.file] == nil,
			`duplicate SFX file "{spec.file}" shared by "{seenFiles[spec.file]}" and "{cue}"`
		)
		seenFiles[spec.file] = cue
		assert(spec.fallbackId > 0, `{cue} fallbackId must be positive`)
		assert(spec.volume > 0 and spec.volume <= 10, `{cue} volume must be positive`)
		assert(spec.pitch > 0, `{cue} pitch must be positive`)
		count += 1
	end
	assert(count >= 95, `expected full 1-to-1 Config.SFX catalog, got {count}`)

	local bgm = Config.BGM
	assert(bgm ~= nil, "missing Config.BGM")
	assert(bgm.file:match("%.ogg$") ~= nil or bgm.file:match("%.mp3$") ~= nil, "BGM file must be .ogg or .mp3")
	assert(bgm.volume > 0 and bgm.volume <= 10, "BGM volume must be positive")
	assert(bgm.pitch > 0, "BGM pitch must be positive")
end

function CombatAudio.selfTest()
	testComboAndPitch()
	testSemanticSelectors()
	testAudioCatalog()
end

return CombatAudio
