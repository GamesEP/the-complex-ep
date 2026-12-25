--!strict
--[[
	Which Containment Protocols each group in the Lobby will play with, published on every member, and
	the word to the group when some go off by themselves (docs/hub-and-party.md). `PartyService` keeps
	what each leader chose; the Run decides again, from the saved profiles, when it starts.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Protocols = require(Shared.features.run.Protocols)

local GroupProtocols = {}

-- A party, or a player alone.
export type Group = {
	key: string,
	members: { Player },
	difficulty: string,
	-- What its leader chose.
	asked: { string },
}

type Tell = (player: Player, text: string) -> ()

-- What each group was using at the last `sync`, by `Group.key`.
local using: { [string]: Protocols.Using } = {}

-- Written by the server, false until the profile is ready.
local function hasProtocols(player: Player): boolean
	return player:GetAttribute(Attr.Player.HasProtocols) == true
end

local function offText(why: Protocols.OffReason, group: Group, left: { string }): string
	if why == "difficulty" then
		local least = Config.DIFFICULTIES[Config.WEEKLY_TRIAL_MIN_DIFFICULTY]
		return `Reto semanal desactivado: cuenta desde {least.shortName}.`
	elseif why == "week" then
		return "Empieza otra semana: el Reto semanal ha cambiado."
	end
	-- Alone, the only way to lose the unlock is to lose the profile.
	if #group.members == 1 then
		return "Protocolos desactivados: tu progreso no está disponible."
	end
	local missing: { string } = {}
	for _, member in ipairs(group.members) do
		if not hasProtocols(member) then
			table.insert(missing, member.DisplayName)
		end
	end
	local outcome = if #left > 0 then "Solo queda el Reto semanal" else "Protocolos desactivados"
	return `{outcome}: falta la primera victoria de {Protocols.nameList(missing)}.`
end

-- Works out and publishes what every group will use. A group missing from `groups` is forgotten.
function GroupProtocols.sync(world: Instance, groups: { Group }, tell: Tell)
	local week = Protocols.weekOf(os.time())
	world:SetAttribute(Attr.World.TrialWeek, week)

	local now: { [string]: Protocols.Using } = {}
	for _, group in ipairs(groups) do
		local allUnlocked = true
		for _, member in ipairs(group.members) do
			allUnlocked = allUnlocked and hasProtocols(member)
		end
		local context = { week = week, difficulty = group.difficulty, allUnlocked = allUnlocked }
		local ids = Protocols.allowed(group.asked, context)
		now[group.key] = { ids = ids, allUnlocked = allUnlocked }

		local before = using[group.key]
		local why: Protocols.OffReason? = if before then Protocols.whyOff(before, group.asked, context) else nil
		for _, member in ipairs(group.members) do
			member:SetAttribute(Attr.Player.PartyProtocols, Protocols.encode(ids))
			member:SetAttribute(Attr.Player.PartyHasProtocols, allUnlocked)
			if why then
				tell(member, offText(why, group, ids))
			end
		end
	end
	using = now
end

-- Whether the week has turned since `world` was last told.
function GroupProtocols.isStale(world: Instance): boolean
	return world:GetAttribute(Attr.World.TrialWeek) ~= Protocols.weekOf(os.time())
end

-- What the group with `key` will play with, as it travels to the Run; nil for none.
function GroupProtocols.launchText(key: string): string?
	local group = using[key]
	return if group and #group.ids > 0 then Protocols.encode(group.ids) else nil
end

return GroupProtocols
