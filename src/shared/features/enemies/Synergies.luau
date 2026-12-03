--!strict
--[[
	Pure rules for the 9 coordinated Enemy Combo Synergies across three tactical families:
	  1. Displacement & Punish:
	       - `suicideHook`      Carcelero de Cadenas + Portador de Pólvora ("El Gancho Suicida")
	       - `thePincer`        Carcelero de Cadenas + Coloso ("La Pinza")
	       - `freezeAndShatter` Caballero de la Ventisca + Centinela de Maza ("Congelar y Romper")
	  2. Area Denial & Containment:
	       - `lavaAndLaser`        Alquimista de la Peste + Mago de Vitral ("Suelo Lava y Láser")
	       - `electricSuffocation` Flagelante de Tormenta + Manada de Sabuesos ("Asfixia Eléctrica")
	       - `verticalCrossfire`   Centinela Gárgola + Artillero de Órgano ("Fuego Cruzado Vertical")
	  3. Mental Pressure & Parry Overload:
	       - `doubleBackstab` Centinela de Espada + Inquisidor Sombrío ("Doble Espalda")
	       - `armoredTop`     Predicador de Reliquias + Centinela de Doble Hoja ("El Trompo Blindado")
	       - `wallOfFlesh`    Nigromante del Osario + Cazador de Brujas ("Muralla de Carne")

	Pure (no Roblox services) so `make test` verifies every combo rule, partner match, pull bias,
	Ice Wall box-in geometry, skeleton shield line, and wave variant guarantee offline.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)

local Synergies = {}

export type SynergyFamily = "displacement" | "containment" | "overload"

export type SynergyId =
	"suicideHook"
	| "thePincer"
	| "freezeAndShatter"
	| "lavaAndLaser"
	| "electricSuffocation"
	| "verticalCrossfire"
	| "doubleBackstab"
	| "armoredTop"
	| "wallOfFlesh"

export type SynergyDef = {
	id: SynergyId,
	title: string,
	family: SynergyFamily,
	leadKind: string,
	leadWeapon: string?,
	partnerKind: string,
	partnerWeapon: string?,
	maxRange: number,
	cooldown: number,
	color: Color3,
}

export type Candidate = {
	kind: string,
	weapon: string?,
	position: Vector3,
	busy: boolean,
	stunned: boolean,
}

local DEFS: { [SynergyId]: SynergyDef } = {
	suicideHook = {
		id = "suicideHook",
		title = "El Gancho Suicida",
		family = "displacement",
		leadKind = "jailer",
		partnerKind = "exploder",
		maxRange = Config.SYNERGY_HOOK_EXPLODER_RANGE,
		cooldown = Config.SYNERGY_PAIR_COOLDOWN,
		color = Color3.fromRGB(255, 118, 36),
	},
	thePincer = {
		id = "thePincer",
		title = "La Pinza",
		family = "displacement",
		leadKind = "jailer",
		partnerKind = "grabber",
		maxRange = Config.SYNERGY_HOOK_COLOSSUS_RANGE,
		cooldown = Config.SYNERGY_PAIR_COOLDOWN,
		color = Color3.fromRGB(196, 72, 235),
	},
	freezeAndShatter = {
		id = "freezeAndShatter",
		title = "Congelar y Romper",
		family = "displacement",
		leadKind = "frostKnight",
		partnerKind = "melee",
		partnerWeapon = "mace",
		maxRange = Config.SYNERGY_FROST_MACE_RANGE,
		cooldown = Config.SYNERGY_PAIR_COOLDOWN,
		color = Color3.fromRGB(122, 224, 255),
	},
	lavaAndLaser = {
		id = "lavaAndLaser",
		title = "Suelo Lava y Láser",
		family = "containment",
		leadKind = "area",
		partnerKind = "ranged",
		partnerWeapon = "plasma",
		maxRange = Config.SYNERGY_LAVA_LASER_RANGE,
		cooldown = Config.SYNERGY_PAIR_COOLDOWN,
		color = Color3.fromRGB(142, 245, 86),
	},
	electricSuffocation = {
		id = "electricSuffocation",
		title = "Asfixia Eléctrica",
		family = "containment",
		leadKind = "hound",
		partnerKind = "contact",
		maxRange = Config.SYNERGY_HOUND_CONTACT_RANGE,
		cooldown = Config.SYNERGY_PAIR_COOLDOWN,
		color = Color3.fromRGB(64, 232, 255),
	},
	verticalCrossfire = {
		id = "verticalCrossfire",
		title = "Fuego Cruzado Vertical",
		family = "containment",
		leadKind = "ranged",
		leadWeapon = "minigun",
		partnerKind = "gargoyle",
		maxRange = Config.SYNERGY_MINIGUN_GARGOYLE_RANGE,
		cooldown = Config.SYNERGY_PAIR_COOLDOWN,
		color = Color3.fromRGB(235, 92, 96),
	},
	doubleBackstab = {
		id = "doubleBackstab",
		title = "Doble Espalda",
		family = "overload",
		leadKind = "melee",
		leadWeapon = "sword",
		partnerKind = "inquisitor",
		maxRange = Config.SYNERGY_BACKSTAB_RANGE,
		cooldown = Config.SYNERGY_PAIR_COOLDOWN,
		color = Color3.fromRGB(178, 86, 255),
	},
	armoredTop = {
		id = "armoredTop",
		title = "El Trompo Blindado",
		family = "overload",
		leadKind = "preacher",
		partnerKind = "melee",
		partnerWeapon = "dual",
		maxRange = Config.SYNERGY_MAX_RANGE,
		cooldown = Config.SYNERGY_PAIR_COOLDOWN,
		color = Color3.fromRGB(255, 220, 112),
	},
	wallOfFlesh = {
		id = "wallOfFlesh",
		title = "Muralla de Carne",
		family = "overload",
		leadKind = "necromancer",
		partnerKind = "ranged",
		partnerWeapon = "rifle",
		maxRange = Config.SYNERGY_NECRO_RIFLE_RANGE,
		cooldown = Config.SYNERGY_PAIR_COOLDOWN,
		color = Color3.fromRGB(108, 255, 148),
	},
}

Synergies.DEFS = DEFS

local function flatDist(a: Vector3, b: Vector3): number
	local dx = a.X - b.X
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function flatUnit(from: Vector3, to: Vector3, fallback: Vector3): Vector3
	local d = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	if d.Magnitude > 1e-3 then
		return d.Unit
	end
	return fallback
end

function Synergies.matchesRole(kind: string, weapon: string?, expectedKind: string, expectedWeapon: string?): boolean
	if kind ~= expectedKind then
		return false
	end
	if expectedWeapon ~= nil and weapon ~= expectedWeapon then
		return false
	end
	return true
end

function Synergies.canTrigger(
	id: SynergyId,
	now: number,
	lastGlobalAt: number,
	lastPairAt: number?,
	globalCooldown: number?
): boolean
	local def = DEFS[id]
	if not def then
		return false
	end
	local globalCd = globalCooldown or Config.SYNERGY_GLOBAL_COOLDOWN
	if now - lastGlobalAt < globalCd then
		return false
	end
	if lastPairAt and now - lastPairAt < def.cooldown then
		return false
	end
	return true
end

-- Picks the closest non-stunned, matching partner within `maxRange` of `anchorPos`.
-- When `allowBusy` is false, skips enemies currently mid-attack/windup/recover.
function Synergies.pickPartnerIndex(
	candidates: { Candidate },
	expectedKind: string,
	expectedWeapon: string?,
	anchorPos: Vector3,
	maxRange: number,
	allowBusy: boolean?
): number?
	local bestIdx: number? = nil
	local bestDist = maxRange
	for i, c in ipairs(candidates) do
		if
			not c.stunned
			and (allowBusy == true or not c.busy)
			and Synergies.matchesRole(c.kind, c.weapon, expectedKind, expectedWeapon)
		then
			local d = flatDist(c.position, anchorPos)
			if d <= bestDist then
				bestDist = d
				bestIdx = i
			end
		end
	end
	return bestIdx
end

-- "El Gancho Suicida" / "La Pinza": biases the Carcelero hook destination toward a nearby
-- Exploder or Colossus so the yanked player lands directly in blast or grab reach.
function Synergies.jailerPullAnchor(jailerPos: Vector3, partnerPos: Vector3, weight: number): Vector3
	local w = math.clamp(weight, 0, 1)
	local p = jailerPos:Lerp(partnerPos, w)
	return Vector3.new(p.X, jailerPos.Y, p.Z)
end

-- "Congelar y Romper": places the Caballero de la Ventisca Ice Wall *behind* the player relative
-- to the Mace Sentinel (cutting off retreat while the Mace winds up its 15.5-stud Slam).
function Synergies.iceWallBehindPlayer(macePos: Vector3, playerPos: Vector3, behindDist: number?): (Vector3, Vector3)
	local awayFromMace = flatUnit(macePos, playerPos, Vector3.new(0, 0, 1))
	local dist = behindDist or Config.SYNERGY_ICE_WALL_BEHIND_DIST
	local center = Vector3.new(playerPos.X + awayFromMace.X * dist, 0, playerPos.Z + awayFromMace.Z * dist)
	-- Wall faces back toward the Mace/player so its 3 segments form a clean perpendicular barrier.
	return center, -awayFromMace
end

-- "Muralla de Carne": spawns the Nigromante's skeletons in a tight screening arc between the
-- player and the backline Cazador de Brujas (`ranged:rifle`) so they physically body-block the lane.
function Synergies.skeletonWallPositions(
	riflePos: Vector3,
	playerPos: Vector3,
	count: number,
	spacing: number?,
	offsetFromPlayer: number?
): { Vector3 }
	local out: { Vector3 } = {}
	if count <= 0 then
		return out
	end
	local toRifle = flatUnit(playerPos, riflePos, Vector3.new(0, 0, -1))
	local right = Vector3.new(-toRifle.Z, 0, toRifle.X)
	local dist = math.min(offsetFromPlayer or Config.SYNERGY_SKELETON_WALL_OFFSET, flatDist(playerPos, riflePos) * 0.5)
	dist = math.max(dist, 4.5)
	local center = Vector3.new(playerPos.X + toRifle.X * dist, 0, playerPos.Z + toRifle.Z * dist)
	local gap = spacing or Config.SYNERGY_SKELETON_WALL_SPACING
	local half = (count - 1) * 0.5
	for i = 0, count - 1 do
		local lateral = (i - half) * gap
		table.insert(out, Vector3.new(center.X + right.X * lateral, 0, center.Z + right.Z * lateral))
	end
	return out
end

-- "El Trompo Blindado": priority bonus for Centinela de Doble Hoja inside `preacherBuff`.
function Synergies.preacherPriorityBonus(kind: string, weapon: string?): number
	if kind == "melee" and weapon == "dual" then
		return Config.SYNERGY_PREACHER_DUAL_PRIORITY
	end
	return 0
end

-- Guarantees weapon-variant synergy partners appear when their lead kind is present in a wave
-- without altering the `Config.FLOORS` wave schema. Returns `{ [kind] = { weapon1, ... } }`.
function Synergies.preferredWeaponsForWave(waveSpec: { [string]: number }): { [string]: { string } }
	local out: { [string]: { string } } = {}
	local function want(kind: string, weapon: string)
		if (waveSpec[kind] or 0) <= 0 then
			return
		end
		local list = out[kind]
		if not list then
			list = {}
			out[kind] = list
		end
		if not table.find(list, weapon) then
			table.insert(list, weapon)
		end
	end

	if (waveSpec.frostKnight or 0) > 0 then
		want("melee", "mace")
	end
	if (waveSpec.preacher or 0) > 0 then
		want("melee", "dual")
	end
	if (waveSpec.inquisitor or 0) > 0 then
		want("melee", "sword")
	end
	if (waveSpec.area or 0) > 0 then
		want("ranged", "plasma")
	end
	if (waveSpec.gargoyle or 0) > 0 then
		want("ranged", "minigun")
	end
	if (waveSpec.necromancer or 0) > 0 then
		want("ranged", "rifle")
	end

	return out
end

--=============================================================================
-- Self test
--=============================================================================

function Synergies.selfTest()
	local count = 0
	for id, def in pairs(DEFS) do
		count += 1
		assert(def.id == id, `synergy def id mismatch for {id}`)
		assert(Config.ENEMY_KINDS[def.leadKind] ~= nil, `unknown leadKind {def.leadKind} in {id}`)
		assert(Config.ENEMY_KINDS[def.partnerKind] ~= nil, `unknown partnerKind {def.partnerKind} in {id}`)
		assert(def.maxRange > 0 and def.cooldown > 0, `invalid range/cooldown in {id}`)
	end
	assert(count == 9, `expected 9 synergy defs, got {count}`)

	-- Cooldown gating: global cooldown & per-pair cooldown.
	assert(Synergies.canTrigger("suicideHook", 10, 0, nil), "synergy triggers when off cooldown")
	assert(not Synergies.canTrigger("suicideHook", 10, 8, nil), "global cooldown blocks rapid back-to-back combos")
	assert(not Synergies.canTrigger("suicideHook", 10, 0, 5), "per-pair cooldown blocks repeat of same combo")
	assert(Synergies.canTrigger("thePincer", 10, 0, 1), "expired pair cooldown allows trigger")

	-- Partner selection skips stunned/busy candidates and prefers closest matching weapon.
	local cands: { Candidate } = {
		{ kind = "melee", weapon = "sword", position = Vector3.new(2, 0, 0), busy = false, stunned = false },
		{ kind = "melee", weapon = "mace", position = Vector3.new(10, 0, 0), busy = false, stunned = true },
		{ kind = "melee", weapon = "mace", position = Vector3.new(18, 0, 0), busy = false, stunned = false },
		{ kind = "melee", weapon = "mace", position = Vector3.new(14, 0, 0), busy = true, stunned = false },
	}
	assert(
		Synergies.pickPartnerIndex(cands, "melee", "mace", Vector3.zero, 25, false) == 3,
		"picks closest non-busy, non-stunned mace sentinel"
	)
	assert(
		Synergies.pickPartnerIndex(cands, "melee", "mace", Vector3.zero, 25, true) == 4,
		"allowBusy lets closer busy mace match when priming cooldown"
	)

	-- Ice wall behind player relative to Mace Sentinel.
	local wallCenter, wallDir = Synergies.iceWallBehindPlayer(Vector3.new(0, 0, 10), Vector3.new(0, 0, 0), 6)
	assert(math.abs(wallCenter.Z - -6) < 1e-4, "ice wall spawns 6 studs behind player away from mace")
	assert(wallDir.Z > 0.99, "ice wall faces back toward mace/player")

	-- Skeleton shield wall places 3 skeletons perpendicular to the player->rifle line.
	local line = Synergies.skeletonWallPositions(Vector3.new(0, 0, -24), Vector3.new(0, 0, 0), 3, 4, 8)
	assert(#line == 3, "spawns 3 screening skeletons")
	assert(math.abs(line[2].Z - -8) < 1e-4 and math.abs(line[2].X) < 1e-4, "center skeleton blocks direct rifle lane")
	assert(math.abs(line[1].X + line[3].X) < 1e-4 and math.abs(line[1].X - line[3].X) > 7, "flank skeletons span width")

	-- Preacher prioritizes Dual-Blade for Armored Top.
	assert(Synergies.preacherPriorityBonus("melee", "dual") > 0, "preacher prioritizes dual-blade")
	assert(Synergies.preacherPriorityBonus("melee", "sword") == 0, "other weapons get no dual-blade bonus")

	-- Wave weapon guarantees match all 6 variant-dependent synergies.
	local prefs = Synergies.preferredWeaponsForWave({
		melee = 3,
		ranged = 3,
		frostKnight = 1,
		preacher = 1,
		inquisitor = 1,
		area = 1,
		gargoyle = 1,
		necromancer = 1,
	})
	assert(table.find(prefs.melee, "mace") ~= nil, "frostKnight wave guarantees mace")
	assert(table.find(prefs.melee, "dual") ~= nil, "preacher wave guarantees dual")
	assert(table.find(prefs.melee, "sword") ~= nil, "inquisitor wave guarantees sword")
	assert(table.find(prefs.ranged, "plasma") ~= nil, "area wave guarantees plasma")
	assert(table.find(prefs.ranged, "minigun") ~= nil, "gargoyle wave guarantees minigun")
	assert(table.find(prefs.ranged, "rifle") ~= nil, "necromancer wave guarantees rifle")
end

return Synergies
