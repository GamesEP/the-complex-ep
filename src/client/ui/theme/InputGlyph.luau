--!strict
--[[
	The prompt for an action on the device in hand: a keycap, a mouse with the button to press, the
	platform's own image of a gamepad's button, or nothing on touch. It changes by itself with the
	device and the control scheme (docs/ui-design-system.md, "Input glyph").

	Always `size` high, and as wide unless the key has a longer name.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Prompts = require(ReplicatedStorage:WaitForChild("Shared").features.controls.Prompts)
local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Scaled = require(script.Parent.Parent.DesignScale)
local Theme = require(script.Parent.Palette)

export type Props = {
	name: string?,
	size: number,
	-- What it is the prompt for. Or the prompt itself, for what is not an action with one input.
	action: Prompts.Action?,
	prompt: Prompts.Prompt?,
	-- Of the letter and its border, or of the mouse. The platform's images keep their own.
	color: Color3?,
	zIndex: number?,
	-- Without a plate of its own, for something that already is one.
	isPlain: boolean?,
	-- Where only a gamepad has a button for this: with a keyboard it is clicked.
	isGamepadOnly: boolean?,
	anchorPoint: Vector2?,
	position: UDim2?,
	layoutOrder: number?,
}

local TEXT_SHARE = 0.62
local MIN_TEXT = 12
local PLAIN_IMAGE_SHARE = 0.8

local function keycap(props: Props, text: string): any
	local color = props.color or Theme.TEXT
	-- UTF-8: an arrow is one letter and three bytes.
	local isLong = (utf8.len(text) or #text) > 1
	return React.createElement("TextLabel", {
		Name = props.name or "InputGlyph",
		AnchorPoint = props.anchorPoint,
		Position = props.position,
		LayoutOrder = props.layoutOrder,
		Size = UDim2.fromOffset(props.size, props.size),
		AutomaticSize = if isLong then Enum.AutomaticSize.X else Enum.AutomaticSize.None,
		BackgroundColor3 = Theme.INK,
		BackgroundTransparency = if props.isPlain then 1 else 0.05,
		BorderSizePixel = 0,
		Font = Theme.MONO_FONT,
		TextSize = math.max(math.floor(props.size * TEXT_SHARE + 0.5), MIN_TEXT),
		TextColor3 = color,
		Text = text,
		ZIndex = props.zIndex,
	}, {
		Corner = React.createElement("UICorner", { CornerRadius = UDim.new(0, Theme.CORNER) }),
		Edge = if props.isPlain
			then nil
			else React.createElement("UIStroke", {
				Color = props.color or Theme.BORDER,
				Thickness = 1,
				Transparency = 0.1,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
		Pad = if isLong
			then React.createElement("UIPadding", {
				PaddingLeft = UDim.new(0, 4),
				PaddingRight = UDim.new(0, 4),
			})
			else nil,
	})
end

local function mouse(props: Props, isLeft: boolean): any
	local color = props.color or Theme.TEXT
	local width = math.floor(props.size * 0.72)
	local zIndex = props.zIndex or 1
	return React.createElement("Frame", {
		Name = props.name or "InputGlyph",
		AnchorPoint = props.anchorPoint,
		Position = props.position,
		LayoutOrder = props.layoutOrder,
		Size = UDim2.fromOffset(props.size, props.size),
		BackgroundTransparency = 1,
		ZIndex = zIndex,
	}, {
		Body = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(0, width, 1, 0),
			BackgroundColor3 = Theme.INK,
			BackgroundTransparency = 0.05,
			BorderSizePixel = 0,
			ZIndex = zIndex,
		}, {
			Corner = React.createElement("UICorner", { CornerRadius = UDim.new(0.45, 0) }),
			Edge = React.createElement("UIStroke", { Color = color, Thickness = 1, Transparency = 0.1 }),
			Pressed = React.createElement("Frame", {
				Position = if isLeft then UDim2.fromOffset(2, 2) else UDim2.new(0.5, 1, 0, 2),
				Size = UDim2.new(0.5, -3, 0.45, -2),
				BackgroundColor3 = color,
				BorderSizePixel = 0,
				ZIndex = zIndex + 1,
			}, {
				Corner = React.createElement("UICorner", { CornerRadius = UDim.new(0, 2) }),
			}),
			Split = React.createElement("Frame", {
				Position = UDim2.fromScale(0, 0.45),
				Size = UDim2.new(1, 0, 0, 1),
				BackgroundColor3 = color,
				BackgroundTransparency = 0.4,
				BorderSizePixel = 0,
				ZIndex = zIndex + 1,
			}),
		}),
	})
end

local function gamepadButton(props: Props, button: string): any
	local keyCode: Enum.KeyCode = (Enum.KeyCode :: any)[button]
	local image = UserInputService:GetImageForKeyCode(keyCode)
	if image == "" then
		-- Not every platform has them. The name is the connected gamepad's own: X on one is □ on another.
		local name = UserInputService:GetStringForKeyCode(keyCode)
		return keycap(props, Prompts.buttonLabel(if name ~= "" then name else button))
	end
	local share = if props.isPlain then PLAIN_IMAGE_SHARE else 1
	return React.createElement("Frame", {
		Name = props.name or "InputGlyph",
		AnchorPoint = props.anchorPoint,
		Position = props.position,
		LayoutOrder = props.layoutOrder,
		Size = UDim2.fromOffset(props.size, props.size),
		BackgroundColor3 = Theme.INK,
		BackgroundTransparency = if props.isPlain then 1 else 0.25,
		BorderSizePixel = 0,
		ZIndex = props.zIndex,
	}, {
		Corner = React.createElement("UICorner", { CornerRadius = UDim.new(0, Theme.CORNER) }),
		Image = React.createElement("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(share, share),
			BackgroundTransparency = 1,
			Image = image,
			ScaleType = Enum.ScaleType.Fit,
			ZIndex = props.zIndex,
		}),
	})
end

local function InputGlyph(props: Props): any
	local input = Scaled.useInput()
	if input.mode == "touch" or (props.isGamepadOnly and input.mode ~= "gamepad") then
		return nil
	end
	local prompt: Prompts.Prompt = {}
	if props.prompt then
		prompt = props.prompt
	elseif props.action then
		prompt = Prompts.prompt(props.action, input.mode, input.scheme)
	end
	if prompt.button then
		return gamepadButton(props, prompt.button)
	elseif prompt.text == Prompts.LEFT_MOUSE or prompt.text == Prompts.RIGHT_MOUSE then
		return mouse(props, prompt.text == Prompts.LEFT_MOUSE)
	elseif prompt.text then
		return keycap(props, prompt.text)
	end
	return nil
end

return InputGlyph
