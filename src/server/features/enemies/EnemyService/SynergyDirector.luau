--!strict
--[[
	Server-side tactical coordinator for the 9 Enemy Combo Synergies defined in
	`shared/features/enemies/Synergies.luau`.

	Observes combat events (Carcelero hook hit/miss, Frost Knight Ice Wall, Plague Alchemist vial
	launch, Hound pounce, Minigun burst start, Sword/Inquisitor backstab, Preacher buff, Necromancer
	summon) and primes/triggers the matching partner enemy while emitting a diegetic `synergyLink`
	tether and resonance cue so players can read and counter-play every combo.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Brain = require(Shared.features.enemies.Brain)
local Synergies = require(Shared.features.enemies.Synergies)

local Common = require(script.Parent.Common)
local Types = require(script.Parent.Types)

type Enemy = Types.Enemy
type TargetEntry = Types.TargetEntry
type SynergyId = Synergies.SynergyId

type PendingSynergy = {
	id: SynergyId,
	lead: Enemy,
	partner: Enemy,
	attackId: string,
	targetPlayer: Player,
	fireAt: number,
}

local SynergyDirector = {}

local board: Types.Context = nil :: any
local enemies: { Enemy } = nil :: any

local lastGlobalAt = -1000
local pairCooldowns: { [string]: number } = {}
local pending: { PendingSynergy } = {}

local flatDirTo = Common.flatDirTo

function SynergyDirector.init(context: Types.Context)
	board = context
	enemies = context.enemies
end

function SynergyDirector.clear()
	lastGlobalAt = -1000
	table.clear(pairCooldowns)
	table.clear(pending)
end

local function isPartnerEligible(enemy: Enemy, t: number, allowBusy: boolean?): boolean
	if enemy.dead or enemy.passive == true or enemy.grabTarget ~= nil then
		return false
	end
	if t < enemy.stunUntil or (enemy.petrifiedUntil > 0 and t < enemy.petrifiedUntil) then
		return false
	end
	if allowBusy ~= true and enemy.state.stage ~= "chase" then
		return false
	end
	return true
end

local function findPartner(
	lead: Enemy,
	expectedKind: string,
	expectedWeapon: string?,
	anchorPos: Vector3,
	maxRange: number,
	t: number,
	allowBusy: boolean?
): Enemy?
	local best: Enemy? = nil
	local bestDist = maxRange
	for _, other in ipairs(enemies) do
		if
			other ~= lead
			and isPartnerEligible(other, t, allowBusy)
			and Synergies.matchesRole(other.kind, other.weapon, expectedKind, expectedWeapon)
		then
			local dx = other.body.Position.X - anchorPos.X
			local dz = other.body.Position.Z - anchorPos.Z
			local d = math.sqrt(dx * dx + dz * dz)
			if d <= bestDist then
				bestDist = d
				best = other
			end
		end
	end
	return best
end

local function claimCombo(id: SynergyId, lead: Enemy, partner: Enemy, t: number): boolean
	if not Synergies.canTrigger(id, t, lastGlobalAt, pairCooldowns[id]) then
		return false
	end
	lastGlobalAt = t
	pairCooldowns[id] = t
	local def = Synergies.DEFS[id]
	Remotes.EnemyAnim:FireAllClients("synergyLink", lead.model, partner.model, def.color, id)
	Remotes.CombatSfx:FireAllClients("enemySynergyLink", lead.body.Position)
	return true
end

local function zeroCooldown(partner: Enemy, attackId: string)
	local cds = table.clone(partner.state.cooldowns)
	cds[attackId] = 0
	partner.state.cooldowns = cds
end

-- Transitions a free partner directly into `attackId`'s windup with full telegraph, alert,
-- beam/slam attributes, and windup SFX so every forced synergy attack reads identically to normal AI.
local function forcePartnerWindup(partner: Enemy, attackId: string, target: TargetEntry, t: number): boolean
	if not isPartnerEligible(partner, t, false) then
		return false
	end
	local atk = Common.activePhaseSpec(partner).attacksById[attackId]
	if not atk or atk.inline then
		return false
	end
	local cds = table.clone(partner.state.cooldowns)
	if atk.cooldownOn ~= "end" then
		cds[attackId] = t + atk.cooldown
	end
	partner.state = Brain.forceAttackWindup(partner.state, atk, cds, t)
	local pos = partner.body.Position
	local look = Vector3.new(target.root.Position.X, pos.Y, target.root.Position.Z)
	if (look - pos).Magnitude > 1e-3 then
		Common.moveEnemy(partner, CFrame.lookAt(pos, look))
	end
	Common.syncPhase(partner, t)
	Common.setTelegraph(partner, atk.windupColor ~= nil, atk.windupColor)
	partner.model:SetAttribute(Attr.Enemy.AlertIcon, atk.alertInWindup == true)

	if attackId == "slam" then
		partner.model:SetAttribute(Attr.Enemy.SlamRadius, atk.radius or 15.5)
	elseif attackId == "beam" then
		local dir = flatDirTo(pos, target.root.Position)
		partner.burstLeft = 0
		partner.beamDirection = dir
		partner.beamLocked = false
		partner.model:SetAttribute(Attr.Enemy.BeamDir, dir)
		partner.model:SetAttribute(Attr.Enemy.BeamLocked, false)
		partner.model:SetAttribute(Attr.Enemy.BeamRange, (atk.params and atk.params.range) or atk.maxRange or 50)
	end
	if atk.warnHud == "grab" and board.warnGrab then
		board.warnGrab(target.player, partner.state.endsAt + atk.activeDuration)
	end
	if atk.windupSfx then
		Remotes.CombatSfx:FireAllClients(atk.windupSfx, pos)
	end
	return true
end

--=============================================================================
-- 1. Displacement & Punish Combos
--=============================================================================

-- "El Gancho Suicida" (`jailer` + `exploder`) & "La Pinza" (`jailer` + `grabber`).
-- Returns an optional biased pull anchor toward the synergy partner.
function SynergyDirector.onJailerHookHit(jailer: Enemy?, target: TargetEntry, t: number): Vector3?
	if not jailer or jailer.dead or jailer.kind ~= "jailer" then
		return nil
	end
	local jailerPos = jailer.body.Position
	local exploder = findPartner(jailer, "exploder", nil, jailerPos, Config.SYNERGY_HOOK_EXPLODER_RANGE, t, true)
	if exploder and claimCombo("suicideHook", jailer, exploder, t) then
		if exploder.state.stage == "chase" then
			forcePartnerWindup(exploder, "explode", target, t)
		end
		return Synergies.jailerPullAnchor(jailerPos, exploder.body.Position, 0.72)
	end

	local colossus = findPartner(jailer, "grabber", nil, jailerPos, Config.SYNERGY_HOOK_COLOSSUS_RANGE, t, true)
	if colossus and claimCombo("thePincer", jailer, colossus, t) then
		zeroCooldown(colossus, "grab")
		local distToAnchor = (colossus.body.Position - jailerPos).Magnitude
		if distToAnchor <= 20 and colossus.state.stage == "chase" then
			forcePartnerWindup(colossus, "grab", target, t)
		end
		return Synergies.jailerPullAnchor(jailerPos, colossus.body.Position, 0.65)
	end
	return nil
end

-- "La Pinza" miss follow-up: if Carcelero's hook misses, a nearby Coloso punishes with `rush`.
function SynergyDirector.onJailerHookMiss(jailer: Enemy?, list: { TargetEntry }, t: number)
	if not jailer or jailer.dead or jailer.kind ~= "jailer" or #list == 0 then
		return
	end
	local closest: TargetEntry? = nil
	local bestDist = math.huge
	for _, entry in ipairs(list) do
		local d = (entry.root.Position - jailer.body.Position).Magnitude
		if d < bestDist then
			bestDist = d
			closest = entry
		end
	end
	if not closest then
		return
	end
	local colossus = findPartner(jailer, "grabber", nil, closest.root.Position, Config.SYNERGY_HOOK_COLOSSUS_RANGE, t)
	if colossus and claimCombo("thePincer", jailer, colossus, t) then
		forcePartnerWindup(colossus, "rush", closest, t)
	end
end

-- "Congelar y Romper" (`frostKnight` + `melee:mace`): places Ice Wall behind the player relative
-- to the Mace Sentinel and primes/triggers the Mace's 15.5-stud seismic Slam.
function SynergyDirector.resolveIceWallCombo(
	frostKnight: Enemy,
	target: TargetEntry,
	defaultCenter: Vector3,
	defaultDir: Vector3,
	t: number
): (Vector3, Vector3)
	if frostKnight.kind ~= "frostKnight" then
		return defaultCenter, defaultDir
	end
	local mace =
		findPartner(frostKnight, "melee", "mace", target.root.Position, Config.SYNERGY_FROST_MACE_RANGE, t, true)
	if not mace or not claimCombo("freezeAndShatter", frostKnight, mace, t) then
		return defaultCenter, defaultDir
	end
	zeroCooldown(mace, "slam")
	local maceDist = (mace.body.Position - target.root.Position).Magnitude
	if maceDist <= 16.5 and mace.state.stage == "chase" then
		forcePartnerWindup(mace, "slam", target, t)
	end
	return Synergies.iceWallBehindPlayer(mace.body.Position, target.root.Position)
end

--=============================================================================
-- 2. Area Denial & Containment Combos
--=============================================================================

-- "Suelo Lava y Láser" (`area` + `ranged:plasma`): Alchemist flushes cover with corrosive vials
-- while Mago de Vitral charges its unparriable 50-stud arcane beam.
function SynergyDirector.onAreaMortarLaunch(alchemist: Enemy, target: TargetEntry, t: number)
	if alchemist.kind ~= "area" then
		return
	end
	local mage = findPartner(alchemist, "ranged", "plasma", target.root.Position, Config.SYNERGY_LAVA_LASER_RANGE, t)
	if mage and claimCombo("lavaAndLaser", alchemist, mage, t) then
		forcePartnerWindup(mage, "beam", target, t)
	end
end

-- "Asfixia Eléctrica" (`hound` + `contact`): Hound pounce triggers nearby Flagelante de Tormenta
-- to surge in a tight spiral closing the circle.
function SynergyDirector.onHoundBite(hound: Enemy, target: TargetEntry, t: number)
	if hound.kind ~= "hound" then
		return
	end
	local flagellant = findPartner(hound, "contact", nil, target.root.Position, Config.SYNERGY_HOUND_CONTACT_RANGE, t)
	if flagellant and claimCombo("electricSuffocation", hound, flagellant, t) then
		forcePartnerWindup(flagellant, "contactSurge", target, t)
	end
end

-- "Fuego Cruzado Vertical" (`ranged:minigun` + `gargoyle`): Organ-gun 6-round suppression burst
-- signals a hovering Gargoyle to dive-bomb the player's cover.
function SynergyDirector.onMinigunBurstStart(gunner: Enemy, target: TargetEntry, t: number)
	if gunner.kind ~= "ranged" or gunner.weapon ~= "minigun" then
		return
	end
	local gargoyle =
		findPartner(gunner, "gargoyle", nil, target.root.Position, Config.SYNERGY_MINIGUN_GARGOYLE_RANGE, t)
	if gargoyle and claimCombo("verticalCrossfire", gunner, gargoyle, t) then
		forcePartnerWindup(gargoyle, "gargoyleDive", target, t)
	end
end

--=============================================================================
-- 3. Mental Pressure & Parry Overload Combos
--=============================================================================

-- "Doble Espalda" (`melee:sword` + `inquisitor`): staggers the partner's backstab by 0.55 s so
-- Paso Fantasma (3 rhythmic hops) and Inquisitor Vanish (instant blink) arrive out of phase.
function SynergyDirector.onBackstabStart(actor: Enemy, attackId: string, target: TargetEntry, t: number)
	local partnerKind: string
	local partnerWeapon: string?
	local partnerAttack: string
	if actor.kind == "melee" and actor.weapon == "sword" and attackId == "phantomStep" then
		partnerKind = "inquisitor"
		partnerWeapon = nil
		partnerAttack = "inquisitorVanish"
	elseif actor.kind == "inquisitor" and attackId == "inquisitorVanish" then
		partnerKind = "melee"
		partnerWeapon = "sword"
		partnerAttack = "phantomStep"
	else
		return
	end
	local partner =
		findPartner(actor, partnerKind, partnerWeapon, target.root.Position, Config.SYNERGY_BACKSTAB_RANGE, t)
	if not partner or not claimCombo("doubleBackstab", actor, partner, t) then
		return
	end
	table.insert(pending, {
		id = "doubleBackstab",
		lead = actor,
		partner = partner,
		attackId = partnerAttack,
		targetPlayer = target.player,
		fireAt = t + Config.SYNERGY_BACKSTAB_STAGGER_SECONDS,
	})
end

-- "El Trompo Blindado" (`preacher` + `melee:dual`): Preacher prioritizes Dual-Blade for shield +
-- haste, then the buffed Dual-Blade immediately revs up its hasted tornado spin.
function SynergyDirector.onPreacherBuffApplied(preacher: Enemy, buffedAllies: { Enemy }, target: TargetEntry, t: number)
	if preacher.kind ~= "preacher" then
		return
	end
	for _, ally in ipairs(buffedAllies) do
		if ally.kind == "melee" and ally.weapon == "dual" and isPartnerEligible(ally, t, true) then
			if claimCombo("armoredTop", preacher, ally, t) then
				zeroCooldown(ally, "spin")
				local dist = (ally.body.Position - target.root.Position).Magnitude
				if dist <= 12 and ally.state.stage == "chase" then
					forcePartnerWindup(ally, "spin", target, t)
				end
			end
			return
		end
	end
end

-- "Muralla de Carne" (`necromancer` + `ranged:rifle`): raises the Necromancer's skeletons in a
-- blocking line between the player and the backline Witch-Hunter, and readies an immediate bolt.
function SynergyDirector.resolveNecroSummonCombo(
	necromancer: Enemy,
	target: TargetEntry,
	count: number,
	t: number
): { Vector3 }?
	if necromancer.kind ~= "necromancer" or count <= 0 then
		return nil
	end
	local rifle =
		findPartner(necromancer, "ranged", "rifle", target.root.Position, Config.SYNERGY_NECRO_RIFLE_RANGE, t, true)
	if not rifle or not claimCombo("wallOfFlesh", necromancer, rifle, t) then
		return nil
	end
	zeroCooldown(rifle, "rangedFire")
	return Synergies.skeletonWallPositions(rifle.body.Position, target.root.Position, count)
end

--=============================================================================
-- Heartbeat step (dispatches staggered combo follow-ups like "Doble Espalda")
--=============================================================================

function SynergyDirector.step(list: { TargetEntry }, t: number)
	for i = #pending, 1, -1 do
		local item = pending[i]
		if t >= item.fireAt then
			table.remove(pending, i)
			if not item.lead.dead and isPartnerEligible(item.partner, t, false) then
				for _, entry in ipairs(list) do
					if entry.player == item.targetPlayer then
						forcePartnerWindup(item.partner, item.attackId, entry, t)
						break
					end
				end
			end
		end
	end
end

return SynergyDirector
