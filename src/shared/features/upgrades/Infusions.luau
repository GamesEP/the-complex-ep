--!strict
--[[
	Pure rules for Infusiones y Dúos (plans/gdd/systems.md "Infusiones", roadmap CD-09): looking up
	an infusion or a Dúo, which families a loadout carries, which Dúos a player may be offered, and
	whether a Dúo is live for an equipped loadout. `UpgradePool` builds the cards from these, and
	`CombatInfusions` asks `isDuoLive` before applying a Dúo's twist.

	A loadout is `{ attack = id?, dash = id?, parry = id? }`: one infusion per action slot.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)

local Infusions = {}

export type Loadout = { [string]: string }

function Infusions.byId(id: string?): Config.InfusionDef?
	if not id then
		return nil
	end
	for _, def in ipairs(Config.INFUSIONS) do
		if def.id == id then
			return def
		end
	end
	return nil
end

function Infusions.duoById(id: string?): Config.DuoDef?
	if not id then
		return nil
	end
	for _, def in ipairs(Config.INFUSION_DUOS) do
		if def.id == id then
			return def
		end
	end
	return nil
end

-- The family of the infusion in `slot`, or nil.
function Infusions.familyIn(loadout: Loadout, slot: string): string?
	local def = Infusions.byId(loadout[slot])
	return if def then def.family else nil
end

function Infusions.families(loadout: Loadout): { [string]: boolean }
	local out: { [string]: boolean } = {}
	for _, slot in ipairs(Config.INFUSION_SLOTS) do
		local family = Infusions.familyIn(loadout, slot)
		if family then
			out[family] = true
		end
	end
	return out
end

-- A Dúo works only while both of its families are equipped: replacing an infusion can switch an
-- owned Dúo off until the family comes back.
function Infusions.isDuoLive(loadout: Loadout, duo: Config.DuoDef): boolean
	local have = Infusions.families(loadout)
	return have[duo.families[1]] == true and have[duo.families[2]] == true
end

-- Dúos the player could be offered: both families equipped, not owned yet.
function Infusions.offerableDuos(loadout: Loadout, owned: { [string]: boolean }): { Config.DuoDef }
	local out: { Config.DuoDef } = {}
	for _, duo in ipairs(Config.INFUSION_DUOS) do
		if not owned[duo.id] and Infusions.isDuoLive(loadout, duo) then
			table.insert(out, duo)
		end
	end
	return out
end

-- Infusions the player could be offered: anything not already in its slot.
function Infusions.offerableInfusions(loadout: Loadout): { Config.InfusionDef }
	local out: { Config.InfusionDef } = {}
	for _, def in ipairs(Config.INFUSIONS) do
		if loadout[def.slot] ~= def.id then
			table.insert(out, def)
		end
	end
	return out
end

-- Whether an owned Dúo with `id` is live for `loadout` (`ownedCsv` is the replicated list).
function Infusions.hasLiveDuo(loadout: Loadout, ownedCsv: string?, id: string): boolean
	if type(ownedCsv) ~= "string" or not string.find("," .. ownedCsv .. ",", "," .. id .. ",", 1, true) then
		return false
	end
	local duo = Infusions.duoById(id)
	return duo ~= nil and Infusions.isDuoLive(loadout, duo)
end

function Infusions.selfTest()
	assert(#Config.INFUSIONS == 12, "4 families x 3 slots")
	assert(#Config.INFUSION_DUOS == 6, "one Dúo per pair of families")
	local seen: { [string]: boolean } = {}
	for _, def in ipairs(Config.INFUSIONS) do
		local key = `{def.family}/{def.slot}`
		assert(not seen[key], `{key} is defined twice`)
		seen[key] = true
		assert(Config.INFUSION_FAMILIES[def.family] ~= nil, `{def.id} has a real family`)
	end
	local pairsSeen: { [string]: boolean } = {}
	for _, duo in ipairs(Config.INFUSION_DUOS) do
		local a, b = duo.families[1], duo.families[2]
		assert(a ~= b and Config.INFUSION_FAMILIES[a] and Config.INFUSION_FAMILIES[b], `{duo.id} pairs two families`)
		local key = if a < b then `{a}+{b}` else `{b}+{a}`
		assert(not pairsSeen[key], `{key} has two Dúos`)
		pairsSeen[key] = true
	end

	local loadout: Loadout = { attack = "inf_frost_attack", parry = "inf_storm_parry" }
	assert(
		Infusions.familyIn(loadout, "attack") == "frost" and Infusions.familyIn(loadout, "dash") == nil,
		"family per slot"
	)
	local duos = Infusions.offerableDuos(loadout, {})
	assert(#duos == 1 and duos[1].id == "duo_frost_storm", "frost + storm offers only their Dúo")
	assert(#Infusions.offerableDuos(loadout, { duo_frost_storm = true }) == 0, "an owned Dúo is not offered again")
	assert(#Infusions.offerableDuos({ attack = "inf_frost_attack" }, {}) == 0, "one family offers no Dúo")
	assert(#Infusions.offerableInfusions(loadout) == 10, "the two equipped infusions are not offered")
	assert(Infusions.hasLiveDuo(loadout, "duo_frost_storm", "duo_frost_storm"), "an owned, matching Dúo is live")
	assert(
		not Infusions.hasLiveDuo({ attack = "inf_frost_attack" }, "duo_frost_storm", "duo_frost_storm"),
		"a missing family switches it off"
	)
	assert(not Infusions.hasLiveDuo(loadout, "duo_frost_plague", "duo_frost_storm"), "an unowned Dúo is not live")
end

return Infusions
