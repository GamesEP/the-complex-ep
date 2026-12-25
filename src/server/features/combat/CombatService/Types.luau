--!strict
--[[
	The shapes CombatService's submodules pass between them, and the context table `init.luau`
	owns and hands to each submodule's `init`. Types only; requiring this returns an empty table.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Melee = require(Shared.features.combat.Melee)

export type Enemy = {
	body: BasePart,
	model: Model?,
	radius: number,
	health: number,
	dead: boolean?,
	kind: string,
	weapon: string?,
	spec: any,
	state: any,
}
export type HitTier = "light" | "medium" | "heavy"
export type HitInfo = {
	tier: HitTier?,
	sourcePos: Vector3?,
	trueDamage: boolean?,
	-- The attacker's bonus against elite armour; health damage ignores it.
	armorMult: number?,
}
export type ShoveSpec = {
	direction: Vector3,
	distance: number,
	seconds: number,
	slowFactor: number?,
	slowUntil: number?,
}
export type Enemies = {
	list: () -> { Enemy },
	damage: (Enemy, number, HitInfo?) -> (),
	taunt: (Enemy, Player, number) -> (),
	shove: (Enemy, ShoveSpec) -> (),
	stun: (Enemy, number) -> (),
	-- An elite whose armour is still up (plans/gdd/systems.md "Élites").
	isArmored: (Enemy) -> boolean,
	-- Can take a Golpe de Gracia right now (CD-07).
	isFinishable: (Enemy) -> boolean,
	-- Runs an enemy's movement at `factor` of real time until `untilAt` (perfect dodge, CD-05).
	slow: (Enemy, number, number) -> (),
	-- The slow of a floor zone, refreshed while the enemy stays in it: a deeper one is left alone.
	holdSlow: (Enemy, number, number) -> (),
	-- CD-09: damage over time in the name of the player given, and whether an enemy is running
	-- slowed right now.
	poison: (Enemy, number, number, Player?) -> (),
	isSlowed: (Enemy) -> boolean,
}

-- Active Santuario healing zones and Vórtice boomerang daggers. A zone outlives its owner's leaving
-- and keeps healing with what their skill tree gives.
export type HealZone = {
	owner: Player,
	position: Vector3,
	radius: number,
	untilAt: number,
	nextTickAt: number,
	healScale: number?,
}
-- A Sello de Escarcha on the floor. It names no owner: it slows until it expires or the room goes,
-- whatever happens to its caster.
export type FrostSeal = {
	position: Vector3,
	radius: number,
	untilAt: number,
	nextTickAt: number,
}
export type Boomerang = {
	owner: Player,
	startPos: Vector3,
	apexPos: Vector3,
	startedAt: number,
	outSeconds: number,
	returnSeconds: number,
	outDamage: number,
	returnDamage: number,
	hitOut: { [Enemy]: boolean },
	hitBack: { [Enemy]: boolean },
}

export type ActiveHitbox = {
	owner: Player,
	shape: Melee.HitboxShape,
	facing: Vector3,
	fixedOrigin: Vector3?,
	range: number,
	arc: number,
	halfWidth: number,
	damage: number,
	tier: HitTier,
	startedAt: number,
	endsAt: number,
	hitSet: { [Enemy]: boolean },
	notifiedHit: boolean,
	stunDuration: number?,
	pushDistance: number?,
	-- Style Rank (CD-04): the event this action earns on its first connect, and its name for the
	-- repeat penalty ("combo2", "spin", ...).
	styleEvent: string?,
	move: string?,
}
export type HitboxSpec = {
	owner: Player,
	shape: Melee.HitboxShape,
	facing: Vector3,
	fixedOrigin: Vector3?,
	range: number,
	arc: number?,
	halfWidth: number?,
	damage: number,
	tier: HitTier,
	duration: number,
	startedAt: number?,
	pushDistance: number?,
	stunDuration: number?,
	styleEvent: string?,
	move: string?,
}

export type DebugLogKind = "info" | "hit" | "hurt" | "parry" | "warn"

-- The module-level state more than one submodule touches, gathered in one place. `init.luau`
-- builds it once at require time and never replaces a table in it (`clear` uses `table.clear`),
-- so a submodule may cache a table field in a local at `init` and read that local in its hot
-- loop. The three dependencies arrive later, in `start`, and are always read through the table.
export type Context = {
	-- Filled in by `CombatService.start`.
	enemies: Enemies,
	isPaused: (() -> boolean)?,
	onLethalDamage: ((Player) -> boolean)?,
	-- Style Rank (CD-04): an earned event, and a hit that landed on the player.
	onStyle: ((Player, string, string?) -> ())?,
	onStyleHurt: ((Player) -> ())?,
	-- Counts a parry toward the run's titles (`RunTally.add`).
	tally: ((Player, "parries", number) -> ())?,
	-- Sobrecarga (CD-08): spends a full meter, owned by the style feature.
	consumeOvercharge: ((Player) -> boolean)?,
	-- Destructible Gothic props (`ArenaDressing.tryBreakInVolume`), injected by Bootstrap.
	onBreakProps: ((Player, Vector3, Melee.HitboxVolume) -> number)?,
	-- What the run's protocols change in a healing drop.
	getModifiers: (() -> { healDropMult: number })?,
	-- Infusions (CD-09): a combo swing hit an enemy, and a combo swing first connected. Set by
	-- `CombatInfusions` at load, read by `CombatHits` (which cannot require it: it requires CombatHits).
	onComboHit: ((Player, Enemy) -> ())?,
	onComboConnect: ((Player, number, Enemy) -> ())?,
	-- The player whose hit is being applied right now, so a kill it causes can be credited
	-- (`EnemyService` reports kills synchronously from inside `damage`).
	currentAttacker: Player?,
	-- The last player to hit each enemy and when, for team combos.
	lastHitBy: { [Enemy]: { player: Player, at: number } },
	-- Perfect dodge (CD-05): when each player's current Dash started, and whether it already counted.
	dashStartedAt: { [Player]: number },
	perfectDodged: { [Player]: boolean },

	-- Per player, server-only. Forgotten in `forget`, from PlayerRemoving. The heavy-charge clock
	-- is the server's own `os.clock()`, which a client cannot move.
	heavyCharges: { [Player]: number },
	-- Bumped to cancel an Over Drive channel in flight: its task compares its token on wake.
	overDriveTokens: { [Player]: number },
	dashStates: { [Player]: { charges: number, rechargeAt: number } },

	-- What the combat Heartbeat steps.
	activeHitboxes: { ActiveHitbox },
	boomerangs: { Boomerang },
	healZones: { HealZone },
	frostSeals: { FrostSeal },
}

return {}
