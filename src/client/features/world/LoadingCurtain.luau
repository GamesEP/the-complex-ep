--!strict
--[[
	Gothic loading curtain that covers the viewport on client boot until the active map (`ComplexHub`
	or `ComplexArena`), pre-baked `Lighting` effects (`BloomEffect` + `Atmosphere`), and initial
	theme settle — then smoothly fades out so players never see first-frame shader or glow pop-in.
]]

local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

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

	local gui = Instance.new("ScreenGui")
	gui.Name = "ComplexLoadingCurtain"
	gui.DisplayOrder = 950
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(10, 9, 14)
	backdrop.BorderSizePixel = 0
	backdrop.Parent = gui

	local accentLine = Instance.new("Frame")
	accentLine.Name = "AccentLine"
	accentLine.AnchorPoint = Vector2.new(0.5, 0.5)
	accentLine.Position = UDim2.new(0.5, 0, 0.5, 4)
	accentLine.Size = UDim2.fromOffset(220, 2)
	accentLine.BackgroundColor3 = Color3.fromRGB(185, 34, 46)
	accentLine.BorderSizePixel = 0
	accentLine.Parent = backdrop

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.AnchorPoint = Vector2.new(0.5, 1)
	title.Position = UDim2.new(0.5, 0, 0.5, -6)
	title.Size = UDim2.fromOffset(420, 42)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.Merriweather
	title.Text = "EL COMPLEJO"
	title.TextSize = 32
	title.TextColor3 = Color3.fromRGB(244, 238, 226)
	title.Parent = backdrop

	local subtitle = Instance.new("TextLabel")
	subtitle.Name = "Subtitle"
	subtitle.AnchorPoint = Vector2.new(0.5, 0)
	subtitle.Position = UDim2.new(0.5, 0, 0.5, 14)
	subtitle.Size = UDim2.fromOffset(360, 24)
	subtitle.BackgroundTransparency = 1
	subtitle.Font = Enum.Font.GothamBold
	subtitle.Text = "DESPERTANDO EL SANTUARIO..."
	subtitle.TextSize = 13
	subtitle.TextColor3 = Color3.fromRGB(218, 174, 72)
	subtitle.Parent = backdrop

	gui.Parent = playerGui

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
		TweenService:Create(accentLine, info, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(title, info, { TextTransparency = 1 }):Play()
		TweenService:Create(subtitle, info, { TextTransparency = 1 }):Play()
		task.delay(FADE_SECONDS + 0.05, function()
			if gui.Parent then
				gui:Destroy()
			end
		end)
	end)
end

return LoadingCurtain
