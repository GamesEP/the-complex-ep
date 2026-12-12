--!strict
--[[
	Takes the Gothic loading curtain down once the room behind it is ready: the active map is
	mounted in `workspace.World`, the pre-baked `Lighting` effects (`BloomEffect` + `Atmosphere`)
	are live, and a few frames have settled — so players never see first-frame shader or glow
	pop-in.

	The curtain itself was put up by `ReplicatedFirst.First.Loader` on the first frame of the join
	(or carried across a teleport), and is built by `First.Curtain`; this only finds it and fades
	it. See docs/places.md.
]]

local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Curtain = require(ReplicatedFirst:WaitForChild("First"):WaitForChild("Curtain"))

local LoadingCurtain = {}

local MAX_WAIT_SECONDS = 3.0
local FADE_SECONDS = 0.45

local function hasMountedRoom(world: Instance?): Model?
	if not world then
		return nil
	end
	for _, child in ipairs(world:GetChildren()) do
		if child:IsA("Model") and child:FindFirstChild("Floor") then
			return child
		end
	end
	return nil
end

function LoadingCurtain.start()
	local player = Players.LocalPlayer
	if not player then
		return
	end
	local playerGui = player:WaitForChild("PlayerGui", 5)
	if not playerGui then
		return
	end

	-- Normally the Loader's. Built here only if something removed it first, so the fade below
	-- always has a curtain to act on.
	local existing = playerGui:FindFirstChild(Curtain.NAME)
	local gui: ScreenGui = if existing and existing:IsA("ScreenGui") then existing else Curtain.build(Curtain.JOINING)
	gui.Parent = playerGui
	local backdrop = gui:FindFirstChild("Backdrop") :: Frame?
	if not backdrop then
		gui:Destroy()
		return
	end
	local accentLine = backdrop:FindFirstChild("AccentLine") :: Frame?
	local title = backdrop:FindFirstChild("Title") :: TextLabel?
	local subtitle = backdrop:FindFirstChild("Subtitle") :: TextLabel?

	task.spawn(function()
		local deadline = os.clock() + MAX_WAIT_SECONDS

		-- Wait until `workspace.World` has a mounted room model and post-processing is live.
		local room: Model? = nil
		while os.clock() < deadline do
			local world = workspace:FindFirstChild("World")
			room = hasMountedRoom(world)
			local bloom = Lighting:FindFirstChild("ComplexTonemapBloom")
			local atmo = Lighting:FindFirstChild("ComplexAtmosphere")
			if room and bloom and atmo then
				break
			end
			RunService.RenderStepped:Wait()
		end

		-- Warm up any textures/particle assets on the initial room while hidden behind the curtain
		-- (bounded by a short timeout so slow networks never stall boot).
		if room and os.clock() < deadline - 0.25 then
			local preloadDone = false
			task.spawn(function()
				pcall(function()
					ContentProvider:PreloadAsync({ room })
				end)
				preloadDone = true
			end)
			local preloadDeadline = math.min(os.clock() + 0.85, deadline)
			while not preloadDone and os.clock() < preloadDeadline do
				RunService.RenderStepped:Wait()
			end
		end

		-- Let 3 rendered frames settle so ShadowMap, Bloom, and PointLights finish warming up.
		for _ = 1, 3 do
			RunService.RenderStepped:Wait()
		end

		local info = TweenInfo.new(FADE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(backdrop, info, { BackgroundTransparency = 1 }):Play()
		if accentLine then
			TweenService:Create(accentLine, info, { BackgroundTransparency = 1 }):Play()
		end
		if title then
			TweenService:Create(title, info, { TextTransparency = 1 }):Play()
		end
		if subtitle then
			TweenService:Create(subtitle, info, { TextTransparency = 1 }):Play()
		end
		task.delay(FADE_SECONDS + 0.05, function()
			if gui.Parent then
				gui:Destroy()
			end
		end)
	end)
end

return LoadingCurtain
