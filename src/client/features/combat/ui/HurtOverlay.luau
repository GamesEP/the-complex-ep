--!strict
--[[
	Red at the edges of the screen when the local player is hurt, strongest on the side the hit came
	from, and an arc round the character that points at it (plans/gdd/ui.md, "HurtOverlay").

	It is information, not decoration: "efectos ligeros" does not touch it.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local HurtStore = require(Client.features.combat.stores.HurtStore)
local UI = require(Client.ui.Mount)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local Theme = require(Client.ui.theme.Palette)

-- Under the HUD, whose numbers have to be readable at that very moment.
local DISPLAY_ORDER = -1
-- Shares of the height and of the width: about the same on a 16:9 screen.
local EDGE_DEPTH = 0.24
local SIDE_DEPTH = 0.14
local EDGE_OPACITY = 0.8
local ARC_DIAMETER = 250
local ARC_THICKNESS = 13
-- A pale line inside the red one, which alone is lost on a floor lit by fire.
local ARC_CORE_THICKNESS = 4

local FADE_IN = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.45, 0.7),
	NumberSequenceKeypoint.new(1, 1),
})
-- Along the direction of the hit: only the last fifth of the ring is seen, which is an arc.
local ARC_FADE = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.78, 1),
	NumberSequenceKeypoint.new(0.86, 0),
	NumberSequenceKeypoint.new(1, 0),
})

type Edge = { key: string, rotation: number, anchor: Vector2, size: UDim2 }

-- `rotation` runs the gradient from the edge towards the middle.
local EDGES: { Edge } = {
	{ key = "top", rotation = 90, anchor = Vector2.new(0, 0), size = UDim2.fromScale(1, EDGE_DEPTH) },
	{ key = "bottom", rotation = 270, anchor = Vector2.new(0, 1), size = UDim2.fromScale(1, EDGE_DEPTH) },
	{ key = "left", rotation = 0, anchor = Vector2.new(0, 0), size = UDim2.fromScale(SIDE_DEPTH, 1) },
	{ key = "right", rotation = 180, anchor = Vector2.new(1, 0), size = UDim2.fromScale(SIDE_DEPTH, 1) },
}

local function edge(view: any, spec: Edge): any
	return React.createElement("Frame", {
		Name = `Edge_{spec.key}`,
		AnchorPoint = spec.anchor,
		Position = UDim2.fromScale(spec.anchor.X, spec.anchor.Y),
		Size = spec.size,
		BackgroundColor3 = Theme.STRIKE,
		BorderSizePixel = 0,
		BackgroundTransparency = view:map(function(value: HurtStore.View)
			return 1 - EDGE_OPACITY * (value.edges :: any)[spec.key]
		end),
	}, {
		Fade = React.createElement("UIGradient", { Rotation = spec.rotation, Transparency = FADE_IN }),
	})
end

local function ring(view: any, index: number, color: Color3, thickness: number, inner: any?): any
	return React.createElement("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		-- A stroke grows outwards from its frame: this keeps both rings centred on the same line.
		Size = UDim2.fromOffset(ARC_DIAMETER - thickness, ARC_DIAMETER - thickness),
		BackgroundTransparency = 1,
	}, {
		Round = React.createElement("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Ring = React.createElement("UIStroke", {
			Color = color,
			Thickness = thickness,
			Transparency = view:map(function(value: HurtStore.View)
				local mark = value.marks[index]
				return if mark then 1 - mark.alpha else 1
			end),
		}, {
			Fade = React.createElement("UIGradient", {
				Transparency = ARC_FADE,
				-- A gradient's 0 is to the right; a mark's is up.
				Rotation = view:map(function(value: HurtStore.View)
					local mark = value.marks[index]
					return if mark then mark.angle - 90 else 0
				end),
			}),
		}),
		Inner = inner,
	})
end

local function arc(view: any, index: number): any
	return ring(view, index, Theme.STRIKE, ARC_THICKNESS, ring(view, index, Theme.TEXT, ARC_CORE_THICKNESS))
end

local function HurtOverlay()
	local view = hooks.useAtomBinding(HurtStore.view)
	local children: { [string]: any } = {}
	for _, spec in ipairs(EDGES) do
		children[`Edge_{spec.key}`] = edge(view, spec)
	end
	local arcs: { [string]: any } = {}
	for index = 1, Config.HURT_MARKS do
		arcs[`Arc_{index}`] = arc(view, index)
	end
	children.Arcs = React.createElement(Scaled.Frame, nil, arcs)
	return React.createElement(React.Fragment, nil, children)
end

local screen = {}

function screen.start()
	local player = Players.LocalPlayer
	local connection: RBXScriptConnection? = nil

	Remotes.CombatVfx.OnClientEvent:Connect(function(kind: string, share: any, origin: any)
		if kind ~= "hurt" or type(share) ~= "number" then
			return
		end
		local camera = workspace.CurrentCamera
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local angle: number? = nil
		if typeof(origin) == "Vector3" and camera and root and root:IsA("BasePart") then
			angle = HurtStore.screenAngle(origin - root.Position, camera.CFrame.LookVector)
		end
		HurtStore.add(share, angle, os.clock())
		if not connection then
			connection = RunService.RenderStepped:Connect(function()
				if not HurtStore.step(os.clock()) and connection then
					connection:Disconnect()
					connection = nil
				end
			end)
		end
	end)
	-- Downed, the screen belongs to the revive.
	player:GetAttributeChangedSignal(Attr.Player.Downed):Connect(function()
		if player:GetAttribute(Attr.Player.Downed) == true then
			HurtStore.clear()
		end
	end)

	return UI.mount("HurtOverlay", HurtOverlay, { displayOrder = DISPLAY_ORDER })
end

return screen
