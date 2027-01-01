--!strict
--[[
	The blessings of the result (plans/gdd/ui.md, RunResult): the charges the player owns, to prepare for
	the next run. Nothing is sold here. Hook-free: `RunResult` reads the attributes and passes them in.
	What a charge does and when it is spent is in docs/monetization.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.core.Text)
local Blessings = require(Shared.features.monetization.Blessings)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Kit = require(Client.ui.kit)

local Theme = Kit.Theme
local create = React.createElement

-- The heading beside the options, on two lines: a phone held sideways has no height for one over them.
local HEAD_WIDTH = 128

export type Props = {
	options: { Blessings.Option },
	columns: number,
	isBeside: boolean,
	rowHeight: number,
	-- Called with the blessing's id.
	onToggle: (id: string) -> (),
	layoutOrder: number,
}

local NextBlessings = {}

function NextBlessings.Panel(props: Props): any
	local rows: { [string]: any } = {}
	for index, option in props.options do
		rows[option.id] = create(Kit.CheckRow, {
			name = `Bless_{option.id}`,
			id = option.id,
			title = `{Text.t(`blessing.{option.id}.name`)} ×{option.charges}`,
			isOn = option.isArmed,
			onActivated = props.onToggle,
			layoutOrder = index,
		})
	end
	local title = Text.t("result.nextBlessings")
	local isBeside = props.isBeside
	return create(Kit.Stack, {
		name = "NextBlessings",
		isHorizontal = isBeside,
		gap = if isBeside then Theme.SPACE.L else Theme.SPACE.S,
		width = UDim.new(1, 0),
		layoutOrder = props.layoutOrder,
	}, {
		Head = if isBeside
			then create(Kit.Text, {
				role = "LABEL",
				text = title,
				color = Theme.GOLD_OLD,
				isUpper = true,
				size = UDim2.fromOffset(HEAD_WIDTH, props.rowHeight),
				layoutOrder = 1,
			})
			else create(Kit.Section, { title = title, layoutOrder = 1 }),
		Options = create(Kit.Grid, {
			columns = props.columns,
			cellHeight = props.rowHeight,
			width = if isBeside then UDim.new(1, -(HEAD_WIDTH + Theme.SPACE.L)) else nil,
			layoutOrder = 2,
		}, rows),
	})
end

return NextBlessings
