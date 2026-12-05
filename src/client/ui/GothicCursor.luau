--!strict
--[[
	Procedural Dark Fantasy medieval iron dagger pointer (`docs/ui-design-system.md`).

	Deliberately a plain RenderStepped module (not React — CLAUDE.md: per-frame cursor motion never
	wakes up the reconciler). Mounts directly into a `ScreenGui` with `ResetOnSpawn = false` and
	`IgnoreGuiInset = true` so `GetMouseLocation()` aligns 1:1 with screen coordinates. Hides
	automatically on touch or gamepad input.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent.theme.Palette)

local GothicCursor = {}

local CURSOR_ANGLE_DEG = -42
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
	local rig = Instance.new("Frame")
	rig.Name = "DaggerRig"
	rig.AnchorPoint = Vector2.new(0.5, 0)
	rig.Position = UDim2.fromOffset(0, 0)
	rig.Size = UDim2.fromOffset(22, 34)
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
	return inputType ~= Enum.UserInputType.Touch
		and inputType ~= Enum.UserInputType.Gamepad1
		and inputType ~= Enum.UserInputType.Gamepad2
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
	local enabled = isMouseMode(UserInputService:GetLastInputType())
	local pressed = false

	local function syncVisibility()
		anchor.Visible = enabled
		UserInputService.MouseIconEnabled = not enabled
	end
	syncVisibility()

	UserInputService.LastInputTypeChanged:Connect(function(inputType: Enum.UserInputType)
		local nextEnabled = isMouseMode(inputType)
		if nextEnabled ~= enabled then
			enabled = nextEnabled
			syncVisibility()
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			pressed = true
			ember.BackgroundTransparency = 0.25
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			pressed = false
			ember.BackgroundTransparency = 1
		end
	end)

	RunService:BindToRenderStep("GothicCursor", Enum.RenderPriority.Last.Value, function()
		if not enabled then
			return
		end
		local pos = UserInputService:GetMouseLocation()
		local kick = if pressed then PRESS_RECOIL_PX else 0
		anchor.Position = UDim2.fromOffset(pos.X + kick, pos.Y + kick)
	end)
end

return GothicCursor
