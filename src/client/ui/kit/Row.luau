--!strict
--[[
	The row (docs/ui-design-system.md, "Row"): `.k-row` in ui-mockups/shared/kit.css. An emblem, a name
	with an optional line under it, and one thing at the end. Pressable as a whole, or not at all when
	it has no `onActivated`: then what trails it can be a button.

	Instances: 5, +1 with a label, and the icon and the trailing element's own.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Scaled = require(script.Parent.Parent.DesignScale)
local Theme = require(script.Parent.Parent.theme.Palette)
local Interact = require(script.Parent.Interact)
local Layer = require(script.Parent.Layer)
local Type = require(script.Parent.Type)
local memo = require(script.Parent.Memo)

local create = React.createElement

local Row = {}

export type Props = Interact.Common & {
	title: string,
	-- In its natural case: the row puts it in capitals.
	label: string?,
	labelColor: Color3?,
	-- A `Kit.Emblem`, or another kit element as wide as `iconWidth`. It is given its place.
	icon: any?,
	iconWidth: number?,
	-- A `Kit.Tag`, `Kit.Currency`, `Kit.Button`, `Kit.Stack`… It is given its place, and the words stop
	-- `trailingWidth` short of it.
	trailing: any?,
	trailingWidth: number?,
	isSelected: boolean?,
}

local TRAILING_WIDTH = 96

function Row.height(isTouch: boolean): number
	return if isTouch then Theme.CONTROL.ROW.touch else Theme.CONTROL.ROW.pointer
end

local function RowView(props: Props)
	local metrics = Scaled.useLayout()
	local isOff = props.isDisabled == true
	local isStatic = props.onActivated == nil
	local press = Interact.use(not isOff and not isStatic, props.onActivated, props.id, isStatic)
	local pad = Theme.SPACE.M
	local left = pad + if props.icon then (props.iconWidth or Theme.ICON.CHIP) + Theme.SPACE.S else 0
	local right = pad + if props.trailing then (props.trailingWidth or TRAILING_WIDTH) + Theme.SPACE.S else 0
	local titleLine = Type.line("TITLE", metrics)
	local labelLine = Type.line("LABEL", metrics)
	local block = titleLine + if props.label then Theme.SPACE.XXS + labelLine else 0
	local top = -block / 2

	return Interact.surface(props, press, Layer.use(props.zIndex), {
		size = props.size or UDim2.new(1, 0, 0, Row.height(metrics.touch)),
		fill = if isOff then "slotOff" else "slot",
		edge = Theme.IRON_DARK,
		hoverEdge = Theme.BRONZE,
		isSelected = props.isSelected and not isOff,
		marker = "left",
		isStatic = isStatic,
	}, {
		Icon = if props.icon
			then React.cloneElement(props.icon, {
				anchorPoint = Vector2.new(0, 0.5),
				position = UDim2.new(0, pad, 0.5, 0),
			})
			else nil,
		Title = create(Type.Label, {
			name = "Title",
			role = "TITLE",
			text = props.title,
			color = if isOff then Theme.MUTED else nil,
			isTruncated = true,
			position = UDim2.new(0, left, 0.5, top),
			size = UDim2.new(1, -(left + right), 0, titleLine),
		}),
		Label = if props.label
			then create(Type.Label, {
				name = "Label",
				role = "LABEL",
				text = props.label,
				color = Theme.textTone(props.labelColor or Theme.MUTED),
				isUpper = true,
				isTruncated = true,
				position = UDim2.new(0, left, 0.5, top + titleLine + Theme.SPACE.XXS),
				size = UDim2.new(1, -(left + right), 0, labelLine),
			})
			else nil,
		Trailing = if props.trailing
			then React.cloneElement(props.trailing, {
				anchorPoint = Vector2.new(1, 0.5),
				position = UDim2.new(1, -pad, 0.5, 0),
			})
			else nil,
	})
end
Row.Row = memo(RowView)

return Row
