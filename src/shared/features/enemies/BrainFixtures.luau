--!strict
--[[
	Enemy specs the `Brain*` selfTests share, built through the same `EnemySpecs.resolveRaw` the
	server uses. One definition per spec, so a scenario asserted in `BrainMachine` and the hitstun
	rules asserted in `BrainHitstun` cannot drift onto two different enemies. Test-only: nothing
	outside a selfTest requires this.
]]

local EnemySpecs = require(script.Parent.EnemySpecs)

local BrainFixtures = {}

export type Specs = {
	meleeBase: { [string]: any },
	melee: EnemySpecs.ResolvedEnemySpec,
	axe: EnemySpecs.ResolvedEnemySpec,
	evade: EnemySpecs.ResolvedEnemySpec,
	exploder: EnemySpecs.ResolvedEnemySpec,
	rusher: EnemySpecs.ResolvedEnemySpec,
	frostKnight: EnemySpecs.ResolvedEnemySpec,
}

function BrainFixtures.make(
	kind: string,
	raw: { [string]: any },
	variant: { [string]: any }?
): EnemySpecs.ResolvedEnemySpec
	return EnemySpecs.resolveRaw(kind, raw, variant)
end

-- Built on call rather than at require time, so loading the module in a live game costs nothing.
function BrainFixtures.specs(): Specs
	local make = BrainFixtures.make
	local meleeBase = {
		recover = 0.8,
		locomotion = { mode = "chase", noTokenMove = "flank" },
		attacks = { { ref = "meleeStrike" } },
	}
	return {
		meleeBase = meleeBase,
		melee = make("melee", meleeBase),
		axe = make("melee", meleeBase, {
			attacks = { { ref = "axeThrow", priority = 1 } },
		}),
		evade = make("ranged", {
			locomotion = { mode = "keepAway", keepAway = 28, tooClose = 0.7, chaseBeyond = 1.0 },
			attacks = { { ref = "evade" }, { ref = "rangedFire" } },
		}),
		exploder = make("exploder", {
			locomotion = { mode = "chase" },
			attacks = { { ref = "explode" } },
		}),
		rusher = make("grabber", {
			recover = 1.6,
			locomotion = { mode = "chase" },
			attacks = { { ref = "grab" }, { ref = "rush" } },
		}),
		frostKnight = make("frostKnight", {
			locomotion = { mode = "keepAway", keepAway = 18, tooClose = 0.52, chaseBeyond = 1.08 },
			attacks = { { ref = "frostNova" } },
		}),
	}
end

return BrainFixtures
