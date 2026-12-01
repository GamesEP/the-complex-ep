--[[
	The two helpers more than one effect family needs: finding a player's root from a broadcast
	argument, and the neon afterimage the dash and the Stinger both leave behind. Stateless.
]]

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local Common = {}

-- Parts this transparent or more are left out of an echo: they are already invisible on the body.
local ECHO_SKIP_TRANSPARENCY = 0.9
-- The echo outlives its fade by this much, so Debris never cuts the last frame of the tween.
local ECHO_DEBRIS_GRACE = 0.05

-- A broadcast's player argument is untyped; anything but a Player with a live root answers nil.
function Common.rootOfPlayer(target: any): BasePart?
	if typeof(target) ~= "Instance" or not target:IsA("Player") then
		return nil
	end
	local character = target.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Spawns a translucent neon silhouette echo of a character's current pose (clean afterimage wake).
function Common.spawnCharacterEcho(character: Model, tint: Color3, startTransparency: number, fadeSeconds: number)
	local folder = Instance.new("Model")
	folder.Name = "AbilityEcho"
	for _, desc in ipairs(character:GetDescendants()) do
		if desc:IsA("BasePart") and desc.Name ~= "HumanoidRootPart" and desc.Transparency < ECHO_SKIP_TRANSPARENCY then
			local copy = Instance.new("Part")
			if desc:IsA("Part") then
				copy.Shape = desc.Shape
			end
			copy.Anchored = true
			copy.CanCollide = false
			copy.CanQuery = false
			copy.CanTouch = false
			copy.CastShadow = false
			copy.Material = Enum.Material.Neon
			copy.Color = tint
			copy.Transparency = startTransparency
			copy.Size = desc.Size
			copy.CFrame = desc.CFrame
			copy.Parent = folder
			TweenService:Create(
				copy,
				TweenInfo.new(fadeSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Transparency = 1 }
			):Play()
		end
	end
	folder.Parent = workspace
	Debris:AddItem(folder, fadeSeconds + ECHO_DEBRIS_GRACE)
end

return Common
