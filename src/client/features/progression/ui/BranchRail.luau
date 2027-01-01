--!strict
--[[
	The six branches down the left of a phone held sideways, where a line of them over the tree would
	leave it no room for its two lanes. Everywhere else they are a `Kit.Choices`.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Scaled = require(Client.ui.DesignScale)
local Kit = require(Client.ui.kit)

local useKeptScroll = require(script.Parent.useKeptScroll)

local Theme = Kit.Theme

local BranchRail = {}

BranchRail.WIDTH = 200

-- What leaves a row cut at the fold of the shortest phone, which says that there are more.
local function gapOf(isTouch: boolean): number
	return if isTouch then Theme.SPACE.M else Theme.SPACE.S
end

type Props = {
	branches: { Kit.Tab },
	selected: string,
	-- The rail's, in design units.
	height: number,
	onSelect: (id: string) -> (),
}

-- How far down it starts, so that the chosen branch is in sight.
local function startOf(props: Props, rowHeight: number, gap: number): number
	for index, branch in props.branches do
		if branch.id == props.selected then
			return math.max(index * (rowHeight + gap) - gap + 2 * Theme.SPACE.M - props.height, 0)
		end
	end
	return 0
end

function BranchRail.Rail(props: Props)
	local metrics = Scaled.useLayout()
	local gap = gapOf(metrics.touch)
	local scrollRef = useKeptScroll(startOf(props, Kit.rowHeight(metrics.touch), gap))
	local rows: { [string]: any } = {}
	for index, branch in props.branches do
		rows[branch.id] = React.createElement(Kit.Row, {
			name = `Tab_{branch.id}`,
			id = branch.id,
			title = branch.label,
			trailing = React.createElement(Kit.Text, {
				name = "Count",
				role = "LABEL",
				text = branch.detail,
				color = Theme.MUTED,
				isFitted = true,
			}),
			trailingWidth = Theme.ICON.BUTTON,
			isSelected = branch.id == props.selected,
			onActivated = props.onSelect,
			layoutOrder = index,
		})
	end
	return React.createElement(Kit.List, {
		name = "Branches",
		size = UDim2.new(0, BranchRail.WIDTH, 1, 0),
		gap = gap,
		scrollRef = scrollRef,
	}, rows)
end

return BranchRail
