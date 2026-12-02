--!strict
--[[
	The two helpers more than one effect family needs: finding a player's root from a broadcast
	argument, and the neon afterimage the dash and the Stinger both leave behind. Stateless.
]]

local Client = script:FindFirstAncestor("Client")
local Vfx = require(Client.core.Vfx)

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
	Vfx.silhouette({
		model = character,
		name = "AbilityEcho",
		color = tint,
		transparency = startTransparency,
		duration = fadeSeconds,
		skipName = "HumanoidRootPart",
		skipTransparency = ECHO_SKIP_TRANSPARENCY,
		lifetime = fadeSeconds + ECHO_DEBRIS_GRACE,
	})
end

return Common
