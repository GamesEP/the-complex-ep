--!strict
--[[
	Procedural Dark Fantasy medieval iron dagger pointer (`docs/ui-design-system.md`).

	Deliberately a plain RenderStepped module (not React — CLAUDE.md: per-frame cursor motion never
	wakes up the reconciler). Mounts directly into a `ScreenGui` with `ResetOnSpawn = false` and
	`IgnoreGuiInset = true` so `GetMouseLocation()` aligns 1:1 with screen coordinates. Hides
	automatically on touch or gamepad input.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Attr = require(ReplicatedStorage:WaitForChild("Shared").core.Attr)
local Theme = require(script.Parent.theme.Palette)

local GothicCursor = {}

local CURSOR_ANGLE_DEG = -42
local RIG_WIDTH = 22
local RIG_HEIGHT = 34
-- Sharp tip of the 45°-rotated 7x7 `BladeTip` sits at local `(11, 0.5)` relative to the rig's
-- geometric center `(11, 17)`, i.e. `(0, -16.5)`. Rotating around center by `CURSOR_ANGLE_DEG`
-- lets us offset `DaggerRig` so the physical point lands pixel-accurately at `(0, 0)` of `anchor`.
local TIP_LOCAL_Y = -(RIG_HEIGHT * 0.5 - 0.5)
local PRESS_RECOIL_PX = 2

local function makePiece(parent: Instance, name: string, size: UDim2, pos: UDim2, color: Color3, z: number): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Size = size
	f.Position = pos
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.ZIndex = z
	f.Parent = parent
	return f
end

local function buildDaggerRig(parent: ScreenGui): (Frame, Frame)
	local anchor = Instance.new("Frame")
	anchor.Name = "GothicCursorAnchor"
	anchor.Size = UDim2.fromOffset(2, 2)
	anchor.BackgroundTransparency = 1
	anchor.Visible = false
	anchor.ZIndex = 10
	anchor.Parent = parent

	-- Rotated rig whose sharp steel point sits cleanly at `(0, 0)` of `anchor`.
	local rad = math.rad(CURSOR_ANGLE_DEG)
	local tipRotX = -TIP_LOCAL_Y * math.sin(rad)
	local tipRotY = TIP_LOCAL_Y * math.cos(rad)
	local rig = Instance.new("Frame")
	rig.Name = "DaggerRig"
	rig.AnchorPoint = Vector2.new(0.5, 0.5)
	rig.Position = UDim2.fromOffset(math.round(-tipRotX), math.round(-tipRotY))
	rig.Size = UDim2.fromOffset(RIG_WIDTH, RIG_HEIGHT)
	rig.Rotation = CURSOR_ANGLE_DEG
	rig.BackgroundTransparency = 1
	rig.ZIndex = 10
	rig.Parent = anchor

	-- Forged steel blade tip + bevel ridge + dark shadow backing.
	local tipShadow = makePiece(rig, "TipShadow", UDim2.fromOffset(7, 7), UDim2.fromOffset(12, 6), Theme.INK, 10)
	tipShadow.Rotation = 45
	local tip = makePiece(rig, "BladeTip", UDim2.fromOffset(7, 7), UDim2.fromOffset(11, 5), Theme.TEXT, 12)
	tip.Rotation = 45
	local bladeShadow = makePiece(rig, "BladeShadow", UDim2.fromOffset(8, 17), UDim2.fromOffset(12, 14), Theme.INK, 10)
	bladeShadow.BackgroundTransparency = 0.25
	local blade = makePiece(rig, "Blade", UDim2.fromOffset(6, 15), UDim2.fromOffset(11, 13), Theme.IRON_LIGHT, 12)
	Theme.outline(blade, 1, Theme.INK)
	makePiece(rig, "BladeRidge", UDim2.fromOffset(2, 14), UDim2.fromOffset(10, 12), Theme.TEXT, 13)

	-- Antique bronze crossguard + dark grip + brass pommel jewel.
	local guard = makePiece(rig, "Guard", UDim2.fromOffset(16, 4), UDim2.fromOffset(11, 21), Theme.GOLD_OLD, 14)
	Theme.outline(guard, 1, Theme.INK)
	local grip = makePiece(rig, "Grip", UDim2.fromOffset(4, 7), UDim2.fromOffset(11, 26), Theme.BRONZE_DARK, 13)
	Theme.outline(grip, 1, Theme.INK)
	local pommel = makePiece(rig, "Pommel", UDim2.fromOffset(6, 6), UDim2.fromOffset(11, 31), Theme.GOLD_OLD, 14)
	Theme.round(pommel, 99)
	Theme.outline(pommel, 1, Theme.INK)

	-- Ember flare on click.
	local ember = makePiece(rig, "ClickEmber", UDim2.fromOffset(10, 10), UDim2.fromOffset(11, 4), Theme.EMBER_CORE, 11)
	Theme.round(ember, 99)
	ember.BackgroundTransparency = 1

	return anchor, ember
end

local function isMouseMode(inputType: Enum.UserInputType): boolean
	if not UserInputService.MouseEnabled then
		return false
	end
	if inputType == Enum.UserInputType.Touch then
		return false
	end
	return string.sub(inputType.Name, 1, 7) ~= "Gamepad"
end

function GothicCursor.start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "GothicCursor"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 250
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local anchor, ember = buildDaggerRig(gui)
	local mouseActive = isMouseMode(UserInputService:GetLastInputType())
	local menuOpen = GuiService.MenuIsOpen
	local keyboardCombatHidden = false
	local customShown = false
	local osIconEnabled = true
	local pressed = false

	local function isInActiveCombat(): boolean
		local world = workspace:FindFirstChild("World")
		if not world or world:GetAttribute(Attr.World.ServerMode) == "hub" then
			return false
		end
		if world:GetAttribute(Attr.World.WipeReviveActive) == true then
			return false
		end
		local rs = world:GetAttribute(Attr.World.RunState)
		return rs == "fighting" or rs == "transition"
	end

	local function shouldHideForKeyboardOnly(): boolean
		return keyboardCombatHidden
			and not menuOpen
			and player:GetAttribute(Attr.Player.ControlScheme) == "keyboardOnly"
			and isInActiveCombat()
	end

	local function shouldShowCustom(): boolean
		return mouseActive
			and not menuOpen
			and not shouldHideForKeyboardOnly()
			and UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter
	end

	local function syncVisibility()
		local hideKb = shouldHideForKeyboardOnly()
		local show = shouldShowCustom()
		local wantOsIcon = not show and not hideKb
		customShown = show
		osIconEnabled = wantOsIcon
		anchor.Visible = show
		UserInputService.MouseIconEnabled = wantOsIcon
		if not show then
			pressed = false
			ember.BackgroundTransparency = 1
		end
	end
	syncVisibility()

	UserInputService.LastInputTypeChanged:Connect(function(inputType: Enum.UserInputType)
		mouseActive = isMouseMode(inputType)
		if
			inputType == Enum.UserInputType.MouseMovement
			or inputType == Enum.UserInputType.MouseButton1
			or inputType == Enum.UserInputType.MouseButton2
		then
			keyboardCombatHidden = false
		elseif inputType == Enum.UserInputType.Keyboard then
			if player:GetAttribute(Attr.Player.ControlScheme) == "keyboardOnly" and isInActiveCombat() then
				keyboardCombatHidden = true
			end
		end
		syncVisibility()
	end)

	player:GetAttributeChangedSignal(Attr.Player.ControlScheme):Connect(function()
		if player:GetAttribute(Attr.Player.ControlScheme) ~= "keyboardOnly" then
			keyboardCombatHidden = false
		end
		syncVisibility()
	end)

	GuiService.MenuOpened:Connect(function()
		menuOpen = true
		syncVisibility()
	end)

	GuiService.MenuClosed:Connect(function()
		menuOpen = false
		syncVisibility()
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Keyboard then
			if player:GetAttribute(Attr.Player.ControlScheme) == "keyboardOnly" and isInActiveCombat() then
				keyboardCombatHidden = true
			end
		elseif customShown and input.UserInputType == Enum.UserInputType.MouseButton1 then
			pressed = true
			ember.BackgroundTransparency = 0.25
		end
	end)

	UserInputService.InputChanged:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseMovement and keyboardCombatHidden then
			keyboardCombatHidden = false
			syncVisibility()
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			pressed = false
			ember.BackgroundTransparency = 1
		end
	end)

	RunService:BindToRenderStep("GothicCursor", Enum.RenderPriority.Last.Value, function()
		local hideKb = shouldHideForKeyboardOnly()
		local show = shouldShowCustom()
		local wantOsIcon = not show and not hideKb
		if show ~= customShown or wantOsIcon ~= osIconEnabled then
			syncVisibility()
		end
		if not customShown then
			return
		end
		local pos = UserInputService:GetMouseLocation()
		local kick = if pressed then PRESS_RECOIL_PX else 0
		anchor.Position = UDim2.fromOffset(pos.X + kick, pos.Y + kick)
	end)
end

return GothicCursor
