--!strict
--[[
	Resolves combat aim, target selection, and dash direction according to the player's active
	desktop control scheme (`Attr.Player.ControlScheme` et al.) and current input device.

	Mobile touch and gamepad always resolve via movement direction + 120° soft lock regardless of
	the saved PC scheme, so a stale mouse cursor never interferes with controller or touch play.
	Pure plane intersection and cursor-target scoring live in `shared/features/controls/ControlSchemes`
	and `shared/features/combat/Targeting`. See docs/controls.md.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local ControlSchemes = require(Shared.features.controls.ControlSchemes)
local Melee = require(Shared.features.combat.Melee)

local Context = require(script.Parent.Context)
local TargetLock = require(script.Parent.TargetLock)

local AimResolver = {}

local player = Players.LocalPlayer

local lastInputIsDesktop = true
-- Cached and refreshed on attribute change: `settings()` is read several times per frame from
-- CombatFrame, and rebuilding the table each read would allocate every frame.
local cachedSettings: ControlSchemes.Settings = ControlSchemes.defaults()

local SETTING_ATTRIBUTES = {
	Attr.Player.ControlScheme,
	Attr.Player.MouseAimAssist,
	Attr.Player.MouseDashToCursor,
	Attr.Player.CursorReticle,
}

local function refreshSettings()
	cachedSettings = ControlSchemes.fromAttributes(
		player:GetAttribute(Attr.Player.ControlScheme),
		player:GetAttribute(Attr.Player.MouseAimAssist),
		player:GetAttribute(Attr.Player.MouseDashToCursor),
		player:GetAttribute(Attr.Player.CursorReticle)
	)
end

local function isDesktopInputType(inputType: Enum.UserInputType?): boolean
	if not inputType then
		return true
	end
	if inputType == Enum.UserInputType.Touch then
		return false
	end
	return string.sub(inputType.Name, 1, 7) ~= "Gamepad"
end

function AimResolver.init(_context: Context.Context)
	local uis: any = UserInputService
	if type(uis.GetLastInputType) == "function" then
		lastInputIsDesktop = isDesktopInputType(UserInputService:GetLastInputType())
	end
	refreshSettings()
	for _, name in SETTING_ATTRIBUTES do
		player:GetAttributeChangedSignal(name):Connect(refreshSettings)
	end
	if uis.LastInputTypeChanged then
		UserInputService.LastInputTypeChanged:Connect(function(inputType: Enum.UserInputType)
			lastInputIsDesktop = isDesktopInputType(inputType)
		end)
	end
end

function AimResolver.settings(): ControlSchemes.Settings
	return cachedSettings
end

function AimResolver.scheme(): ControlSchemes.SchemeId
	return AimResolver.settings().scheme
end

function AimResolver.isDesktopActive(): boolean
	if player:GetAttribute(Attr.Player.LayoutTouch) == true then
		return false
	end
	local uis: any = UserInputService
	if uis.TouchEnabled == true and uis.MouseEnabled ~= true then
		return false
	end
	return lastInputIsDesktop
end

function AimResolver.isMouseAimActive(): boolean
	return AimResolver.isDesktopActive() and AimResolver.scheme() == "mouseAim"
end

-- Projects the desktop mouse cursor onto the horizontal plane `Y = root.Position.Y` and returns
-- `(worldPoint, flatAimDir)`. Uses `ViewportPointToRay` paired with `GetMouseLocation()` because
-- both share Roblox's top-left viewport space including the topbar GUI inset.
function AimResolver.cursorWorldAndDir(root: BasePart): (Vector3?, Vector3?)
	local camera = workspace.CurrentCamera
	local uis: any = UserInputService
	if not camera or type(uis.GetMouseLocation) ~= "function" then
		return nil, nil
	end
	local loc = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(loc.X, loc.Y)
	local hit = ControlSchemes.intersectPlane(ray.Origin, ray.Direction, root.Position.Y)
	if not hit then
		return nil, nil
	end
	local dir = ControlSchemes.aimFromPoint(root.Position, hit, Config.MOUSE_AIM_MIN_DISTANCE)
	return hit, dir
end

-- Live directional steering vector for untargeted startup micro-pivot and soft-lock maintenance:
-- cursor direction in Mouse Aim, or `Humanoid.MoveDirection` in Movement / Keyboard-Only / Touch /
-- Gamepad modes.
function AimResolver.steeringDir(root: BasePart, humanoid: Humanoid): Vector3?
	if AimResolver.isMouseAimActive() then
		local _, cursorDir = AimResolver.cursorWorldAndDir(root)
		return cursorDir
	end
	return Melee.flat(humanoid.MoveDirection)
end

-- Resolves target pick, locked body, and final unit aim for basic attacks, heavy attacks, and
-- directional abilities.
function AimResolver.resolveOffensiveAim(
	root: BasePart,
	humanoid: Humanoid,
	clock: number
): (Melee.TargetPick?, BasePart?, Vector3?)
	local fallbackFacing = Melee.flat(root.CFrame.LookVector)
	if AimResolver.isMouseAimActive() then
		local settings = AimResolver.settings()
		local cursorPoint, cursorDir = AimResolver.cursorWorldAndDir(root)
		local facing = cursorDir or fallbackFacing
		if not facing then
			return nil, nil, nil
		end
		local pick, targetBody =
			TargetLock.selectCursorTarget(root, facing, cursorPoint, clock, settings.mouseAimAssist)
		local aim = if pick then pick.direction else facing
		return pick, targetBody, aim
	end

	local moveDir = Melee.flat(humanoid.MoveDirection)
	local facing = moveDir or fallbackFacing
	if not facing or not fallbackFacing then
		return nil, nil, nil
	end
	local pick, targetBody = TargetLock.selectTarget(root, moveDir, fallbackFacing, clock)
	local aim = if pick then pick.direction else facing
	return pick, targetBody, aim
end

-- Resolves dash direction: in Mouse Aim defaults to `WASD` movement (falling back to cursor when
-- standing still) so kiting stays effortless, or dashes directly toward the cursor when the player
-- enables `MouseDashToCursor`.
function AimResolver.resolveDashDirection(root: BasePart, humanoid: Humanoid): Vector3?
	local moveDir = Melee.flat(humanoid.MoveDirection)
	local fallbackFacing = Melee.flat(root.CFrame.LookVector)
	if AimResolver.isMouseAimActive() then
		local _, cursorDir = AimResolver.cursorWorldAndDir(root)
		if AimResolver.settings().mouseDashToCursor then
			return cursorDir or moveDir or fallbackFacing
		end
		return moveDir or cursorDir or fallbackFacing
	end
	return moveDir or fallbackFacing
end

return AimResolver
