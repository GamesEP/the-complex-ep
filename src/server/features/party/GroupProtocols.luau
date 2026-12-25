--!strict
--[[
	Which Containment Protocols each group in the Lobby will play with, published on every member, and
	the word to the group when some go off by themselves (docs/hub-and-party.md). `ProtocolNotice`
	decides both, `PartyService` keeps what each leader chose, and the Run decides again, from the saved
	profiles, when it starts.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Text = require(Shared.core.Text)
local ProtocolNotice = require(Shared.features.party.ProtocolNotice)
local Protocols = require(Shared.features.run.Protocols)

local GroupProtocols = {}

-- `ProtocolNotice.Group`, with the players themselves.
export type Group = {
	key: string,
	leaderId: number,
	members: { Player },
	difficulty: string,
	-- What its leader chose.
	asked: { string },
}

type Tell = (player: Player, text: Text.Message) -> ()

local hasProtocols: (Player) -> boolean
-- What each group got at the last `sync`.
local results: ProtocolNotice.Results = {}

-- Works out and publishes what every group will use. A group missing from `groups` is forgotten.
function GroupProtocols.sync(world: Instance, groups: { Group }, tell: Tell)
	local week = Protocols.weekOf(os.time())
	world:SetAttribute(Attr.World.TrialWeek, week)

	local now: ProtocolNotice.Results = {}
	for _, group in ipairs(groups) do
		local members: { ProtocolNotice.Member } = {}
		for _, player in ipairs(group.members) do
			-- From the profile and not from `HasProtocols`, which is written a moment after the status: in
			-- between, somebody who has won would be told they have not.
			local standing =
				ProtocolNotice.standing(hasProtocols(player), player:GetAttribute(Attr.Player.ProfileStatus))
			table.insert(members, { name = player.DisplayName, standing = standing :: ProtocolNotice.Standing })
		end
		local result = ProtocolNotice.resolve(results, {
			key = group.key,
			leaderId = group.leaderId,
			members = members,
			difficulty = group.difficulty,
			asked = group.asked,
		}, week)
		now[group.key] = result

		for _, player in ipairs(group.members) do
			player:SetAttribute(Attr.Player.PartyProtocols, Protocols.encode(result.ids))
			player:SetAttribute(Attr.Player.PartyHasProtocols, result.allUnlocked)
			if result.notice then
				tell(player, result.notice)
			end
		end
	end
	results = now
end

-- Whether the week has turned since `world` was last told.
function GroupProtocols.isStale(world: Instance): boolean
	return world:GetAttribute(Attr.World.TrialWeek) ~= Protocols.weekOf(os.time())
end

-- What the group with `key` will play with, as it travels to the Run; nil for none.
function GroupProtocols.launchText(key: string): string?
	local group = results[key]
	return if group and #group.ids > 0 then Protocols.encode(group.ids) else nil
end

-- What the group with `key` has to hear if it leaves now: some are off only because a profile is still
-- loading, and the word on that waits for it to settle.
function GroupProtocols.heldNotice(key: string): Text.Message?
	local group = results[key]
	return if group then group.held else nil
end

function GroupProtocols.start(deps: { hasProtocols: (Player) -> boolean })
	hasProtocols = deps.hasProtocols
end

return GroupProtocols
