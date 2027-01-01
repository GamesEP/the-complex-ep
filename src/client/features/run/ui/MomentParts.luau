--!strict
--[[
	What the two moments of a run, its start and its result, add to `Kit.Moment`: the part that scrolls
	where a screen is too low for it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Kit = require(Client.ui.kit)

local Theme = Kit.Theme
local create = React.createElement

-- Roblox would draw its own box over the kit's ring.
local NO_SELECTION_IMAGE = Instance.new("Frame")
NO_SELECTION_IMAGE.BackgroundTransparency = 1

local MomentParts = {}

-- What the bar takes at the right of what scrolls, with its gap.
MomentParts.BAR_ROOM = Theme.SPACE.XS + Theme.SPACE.S

export type ScrollProps = {
	name: string,
	width: UDim?,
	height: number,
	layoutOrder: number?,
	-- Room at its sides, for the borders and the focus ring of what is pressed inside it.
	sidePad: number?,
	-- It is known not to fit: what it holds leaves the bar its room.
	isScrolling: boolean?,
	-- A gamepad can stop on it, to scroll it with the right stick: for one with nothing to press inside.
	isSelectable: boolean?,
	children: any?,
}

function MomentParts.Scroll(props: ScrollProps)
	local zIndex = Kit.useLayer()
	local isFocused, setFocused = React.useState(false)
	local sidePad = props.sidePad or 0
	return create("Frame", {
		Name = props.name,
		Size = UDim2.new(props.width or UDim.new(1, 0), UDim.new(0, props.height)),
		BackgroundTransparency = 1,
		LayoutOrder = props.layoutOrder,
		ZIndex = zIndex,
	}, {
		Area = create("ScrollingFrame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			-- A drag on it never turns the camera.
			Active = true,
			Selectable = props.isSelectable == true,
			SelectionImageObject = NO_SELECTION_IMAGE,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ScrollBarThickness = Theme.SPACE.XS,
			ScrollBarImageColor3 = Theme.BRONZE,
			VerticalScrollBarInset = Enum.ScrollBarInset.None,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ZIndex = zIndex,
			[React.Event.SelectionGained] = function()
				setFocused(true)
			end,
			[React.Event.SelectionLost] = function()
				setFocused(false)
			end,
		}, {
			Pad = create("UIPadding", {
				PaddingLeft = UDim.new(0, sidePad),
				PaddingRight = UDim.new(0, if props.isScrolling then MomentParts.BAR_ROOM else sidePad),
			}),
			Inside = create(Kit.Raise, { above = 1 }, props.children),
		}),
		Focus = if isFocused and props.isSelectable then create(Kit.FocusRing, { zIndex = 2 }) else nil,
	})
end

return MomentParts
