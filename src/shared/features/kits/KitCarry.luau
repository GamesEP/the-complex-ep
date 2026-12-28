--!strict
--[[
	What somebody added to a placed kit copy in Studio, and where each thing goes when
	`server/features/kits/KitResolver` swaps the copy for the current asset (docs/kits.md).

	An addition is found at any depth, because a light only works inside a part. It moves to the part
	or socket of the same name. The parts, the surfaces and whatever `scripts/build-kit.luau` stamped
	`KitOwned` (the asset's own sockets, lights and particles) are the asset's: they change with it.
]]

local Attr = require(script.Parent.Parent.Parent.core.Attr)

local KitCarry = {}

export type Move = { instance: Instance, target: Instance }

local function isOfTheAsset(instance: Instance): boolean
	return instance:IsA("BasePart")
		or instance:IsA("SurfaceAppearance")
		or instance:GetAttribute(Attr.Kit.Owned) == true
end

local function findSame(parent: Instance, child: Instance): Instance?
	for _, candidate in parent:GetChildren() do
		if candidate.Name == child.Name and candidate.ClassName == child.ClassName then
			return candidate
		end
	end
	return nil
end

local function holdsAdditions(instance: Instance): boolean
	for _, descendant in instance:GetDescendants() do
		if not isOfTheAsset(descendant) then
			return true
		end
	end
	return false
end

-- The additions in `placed` with their new parent in `fresh`, and the names of the parts and sockets
-- that hold some and that the asset no longer has. Changes nothing.
function KitCarry.plan(placed: Instance, fresh: Instance): ({ Move }, { string })
	local moves: { Move } = {}
	local homeless: { string } = {}
	local function visit(old: Instance, new: Instance)
		for _, child in old:GetChildren() do
			local same = findSame(new, child)
			if same then
				visit(child, same)
			elseif not isOfTheAsset(child) then
				table.insert(moves, { instance = child, target = new })
			elseif holdsAdditions(child) then
				table.insert(homeless, child.Name)
			end
		end
	end
	visit(placed, fresh)
	table.sort(homeless)
	return moves, homeless
end

local function add(className: string, name: string, parent: Instance?, isOwned: boolean?): Instance
	local instance = Instance.new(className :: any) :: Instance
	instance.Name = name
	if isOwned then
		instance:SetAttribute(Attr.Kit.Owned, true)
	end
	instance.Parent = parent
	return instance
end

function KitCarry.selfTest()
	local placed, fresh = add("Model", "Brazier"), add("Model", "Brazier")
	local bowl, newBowl = add("Part", "Bowl", placed), add("Part", "Bowl", fresh)
	add("Attachment", "Flame", bowl, true)
	local newFlame = add("Attachment", "Flame", newBowl, true)
	add("PointLight", "Glow", bowl, true)
	add("Part", "OldFoot", placed)
	local expected = {
		[add("PointLight", "MyLight", bowl)] = newBowl,
		[add("Sound", "Crackle", (bowl :: any).Flame)] = newFlame,
		-- Named like a part, and not one.
		[add("ProximityPrompt", "Bowl", placed)] = fresh,
	}

	local moves, homeless = KitCarry.plan(placed, fresh)
	assert(#moves == 3 and #homeless == 0, "every addition moves, and nothing the asset dropped comes back")
	for _, move in moves do
		assert(expected[move.instance] == move.target, `{move.instance.Name} goes where it was`)
	end

	add("PointLight", "Lamp", placed:FindFirstChild("OldFoot"))
	local _, lost = KitCarry.plan(placed, fresh)
	assert(#lost == 1 and lost[1] == "OldFoot", "an addition in a part that is gone is reported")
end

return KitCarry
