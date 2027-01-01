--!strict
--[[
	The bar (docs/ui-design-system.md, "Bars"): `.k-bar` in ui-mockups/shared/kit.css. An INK track
	and a fill of the colour of what it counts. Its value, colour and words each take a binding, so
	a HUD never renders to move one.

	What was just lost stays paler for a moment. It follows the fill itself and not the value, which
	is how it works for a binding too; it connects to a frame signal only while it drains.

	Instances: 4, +1 with a label, +1 with `showsLost`, +1 per notch.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Theme = require(script.Parent.Parent.theme.Palette)
local Layer = require(script.Parent.Layer)
local Marks = require(script.Parent.Marks)
local Shapes = require(script.Parent.Shapes)
local Type = require(script.Parent.Type)
local memo = require(script.Parent.Memo)

local create = React.createElement

-- `own`: the player's health. `ally`: a teammate's. `boss`. `meter`: any other progress.
export type Kind = "own" | "ally" | "boss" | "meter"

local HEIGHTS: { [Kind]: number } = {
	own = Theme.BAR.OWN,
	ally = Theme.BAR.ALLY,
	boss = Theme.BAR.BOSS,
	meter = Theme.BAR.METER,
}

export type Props = Marks.Place & {
	-- 0..1, or a binding of it.
	value: any,
	kind: Kind?,
	-- A colour, or a binding of one.
	tone: any?,
	-- Under this it turns DANGER.
	dangerBelow: number?,
	-- In the bar, for the two tall enough: a string, or a binding of one.
	label: any?,
	-- Where it is marked, 0..1: a boss's phases, the quarters of a health bar.
	notches: { number }?,
	showsLost: boolean?,
	size: UDim2?,
}

local function useLost(isOn: boolean): (any, any)
	local fillRef = React.useRef(nil :: Frame?)
	local lost, setLost = React.useBinding(0)
	React.useEffect(function(): (() -> ())?
		local fill = fillRef.current
		if not isOn or not fill then
			return nil
		end
		local shown = fill.Size.X.Scale
		setLost(shown)
		local draining: RBXScriptConnection? = nil
		local function stop()
			if draining then
				draining:Disconnect()
				draining = nil
			end
		end
		local function onSize()
			local target = fill.Size.X.Scale
			stop()
			if target >= shown then
				shown = target
				setLost(shown)
				return
			end
			local from, startedAt = shown, os.clock()
			draining = RunService.RenderStepped:Connect(function()
				local alpha = math.min((os.clock() - startedAt) / Theme.MOTION.DRAIN, 1)
				shown = from
					+ (target - from) * TweenService:GetValue(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				setLost(shown)
				if alpha >= 1 then
					stop()
				end
			end)
		end
		local changed = fill:GetPropertyChangedSignal("Size"):Connect(onSize)
		return function()
			changed:Disconnect()
			stop()
		end
	end, { isOn })
	return fillRef, lost
end

local function width(value: number): UDim2
	return UDim2.fromScale(math.clamp(value, 0, 1), 1)
end

local function colorOf(props: Props): any
	local tone = props.tone or Theme.VITAL
	local floor = props.dangerBelow
	if not floor then
		return tone
	end
	-- Its own colour must then be a plain one: two bindings cannot be read as one here.
	assert(type(tone) ~= "table", "Kit.Bar: with `dangerBelow`, `tone` is a colour and not a binding")
	return Shapes.map(props.value, function(value: number): Color3
		return if value < floor then Theme.DANGER else tone
	end)
end

local function Bar(props: Props)
	local kind: Kind = props.kind or "meter"
	local zIndex = Layer.use(props.zIndex)
	local showsLost = props.showsLost == true
	local fillRef, lost = useLost(showsLost)

	local notches: { [string]: any } = {}
	local places: { number } = props.notches or {}
	for index, at in places do
		notches[`Notch{index}`] = create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(at, 0),
			Size = UDim2.new(0, Theme.SPACE.XXS, 1, 0),
			BackgroundColor3 = Theme.INK,
			BorderSizePixel = 0,
			ZIndex = zIndex + 2,
		})
	end

	return create(
		"Frame",
		{
			Name = props.name or "Bar",
			Position = props.position,
			AnchorPoint = props.anchorPoint,
			Size = props.size or UDim2.new(1, 0, 0, HEIGHTS[kind]),
			BackgroundColor3 = Theme.INK,
			BorderSizePixel = 0,
			LayoutOrder = props.layoutOrder,
			ZIndex = zIndex,
		},
		Layer.at(zIndex, {

			Corner = Shapes.corner(Theme.CORNER_TIGHT),
			Edge = Shapes.edge(Theme.IRON_DARK, Theme.HAIRLINE),
			Lost = if showsLost
				then create("Frame", {
					Size = Shapes.map(lost, width),
					BackgroundColor3 = Theme.PARCHMENT,
					BackgroundTransparency = 1 - Theme.OPACITY.LOST,
					BorderSizePixel = 0,
					ZIndex = zIndex,
				})
				else nil,
			Fill = create("Frame", {
				ref = fillRef,
				Size = Shapes.map(props.value, width),
				BackgroundColor3 = colorOf(props),
				BorderSizePixel = 0,
				ZIndex = zIndex + 1,
			}),
			Notches = create(React.Fragment, nil, notches),
			Label = if props.label ~= nil
				then create(Type.Label, {
					role = "DATA",
					text = props.label,
					alignment = Enum.TextXAlignment.Center,
					isOutlined = true,
					isTruncated = true,
					-- As tall as its line, which is more than the bar.
					anchorPoint = Vector2.new(0, 0.5),
					position = UDim2.fromScale(0, 0.5),
					zIndex = 3,
				})
				else nil,
		})
	)
end

return memo(Bar)
