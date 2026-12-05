--[[
	Dynamic per-wave arena atmosphere controller.

	Watches `workspace.World`'s `Wave` and `RoomState` attributes (replicated by WaveDirector)
	and smoothly tweens ComplexArena's neon accents, PointLights, and Lighting ambient tint to
	the matching palette in `Config.WAVE_THEMES` / `Config.CLEARED_THEME`.
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)

local ArenaTheme = {}

type Accents = {
	primaryParts: { BasePart },
	secondaryParts: { BasePart },
	primaryLights: { PointLight },
	secondaryLights: { PointLight },
}

local activeTweens: { Tween } = {}
local currentKey: string? = nil
local debugOverrideKey: string? = nil
local activeWorld: Instance? = nil
local activeAccents: Accents? = nil
local baseLightBrightness: { [PointLight]: number } = setmetatable({}, { __mode = "k" }) :: any

local function cancelTweens()
	for _, tw in ipairs(activeTweens) do
		tw:Cancel()
	end
	table.clear(activeTweens)
end

local function isFixedAccent(inst: Instance): boolean
	if
		inst.Name == "DoorStatusBar"
		or inst.Name == "DoorPortalGlow"
		or inst.Name == "DoorPortalFloor"
		or inst.Name == "Obelisk_Runic_Glow"
		or inst.Name == "ObeliskRedGlow"
	then
		return true
	end
	local parent = inst.Parent
	return parent ~= nil
		and (
			parent.Name == "DoorStatusBar"
			or parent.Name == "DoorPortalGlow"
			or parent.Name == "DoorPortalFloor"
			or parent.Name == "Obelisk_Runic"
			or parent.Name == "Obelisk_Runic_Glow"
		)
end

local function collectAccents(arena: Instance): Accents
	local out: Accents = {
		primaryParts = {},
		secondaryParts = {},
		primaryLights = {},
		secondaryLights = {},
	}
	for _, desc in ipairs(arena:GetDescendants()) do
		if isFixedAccent(desc) then
			continue
		end
		if desc:IsA("BasePart") and desc.Material == Enum.Material.Neon and desc.Transparency < 1 then
			-- Preserve medieval two-tone split: stained-glass & gate seal parts (`B >= R`) track
			-- `primary`; fire cores, torches, candles & rose hearth (`R > B`) track `secondary`.
			if desc.Color.B >= desc.Color.R then
				table.insert(out.primaryParts, desc)
			else
				table.insert(out.secondaryParts, desc)
			end
		elseif desc:IsA("PointLight") then
			if desc.Color.B >= desc.Color.R then
				table.insert(out.primaryLights, desc)
			else
				table.insert(out.secondaryLights, desc)
			end
		end
	end
	return out
end

-- Deeper, warmer candlelit cathedral atmosphere for the Hub waiting sanctum.
local HUB_THEME: Config.WaveTheme = {
	primary = Color3.fromRGB(142, 158, 178),
	secondary = Color3.fromRGB(252, 146, 48),
	ambient = Color3.fromRGB(46, 38, 34),
	outdoorAmbient = Color3.fromRGB(64, 52, 44),
	shiftTop = Color3.fromRGB(238, 194, 150),
	hazeColor = Color3.fromRGB(54, 44, 38),
	hazeDecay = Color3.fromRGB(24, 16, 14),
}

local function resolveTheme(world: Instance): (string, Config.WaveTheme)
	if debugOverrideKey then
		if debugOverrideKey == "cleared" then
			return "debug_cleared", Config.CLEARED_THEME
		end
		local num = tonumber(debugOverrideKey)
		if num and Config.WAVE_THEMES[num] then
			return `debug_{num}`, Config.WAVE_THEMES[num]
		end
	end
	if world:GetAttribute(Attr.World.ServerMode) == "hub" then
		return "hub", HUB_THEME
	end
	local runState = world:GetAttribute(Attr.World.RunState)
	local roomState = world:GetAttribute(Attr.World.RoomState)
	if runState == "victory" or runState == "transition" or roomState == "cleared" then
		return "cleared", Config.CLEARED_THEME
	end
	local rawFloor = world:GetAttribute(Attr.World.Floor)
	local floor = if type(rawFloor) == "number" and rawFloor >= 1 then math.floor(rawFloor) else 1
	local rawRoom = world:GetAttribute(Attr.World.Room)
	local roomCount = world:GetAttribute(Attr.World.RoomCount)
	local isBossRoom = world:GetAttribute(Attr.World.IsBossRoom) == true
		or (floor >= 2 and type(rawRoom) == "number" and type(roomCount) == "number" and rawRoom >= roomCount)

	local floorThemes = Config.FLOOR_THEMES
	local floorSpec = floorThemes and (floorThemes[floor] or floorThemes[1])
	if floorSpec then
		if isBossRoom then
			return `floor_{floor}_boss`, floorSpec.boss
		end
		-- Gently modulate intensity across rooms 1..4 within the floor's signature palette.
		local room = if type(rawRoom) == "number" and rawRoom >= 1 then math.floor(rawRoom) else 1
		return `floor_{floor}_room_{room}`, floorSpec.normal
	end

	local themes = Config.WAVE_THEMES
	local count = #themes
	local rawWave = world:GetAttribute(Attr.World.Wave)
	local wave = if type(rawWave) == "number" and rawWave >= 1 then math.floor(rawWave) else 1
	local idx = ((wave - 1) % math.max(count, 1)) + 1
	return `wave_{idx}`, themes[idx] or themes[1]
end

local function applyTheme(world: Instance, accents: Accents, instant: boolean)
	local key, theme = resolveTheme(world)
	if key == currentKey and not instant then
		return
	end
	currentKey = key
	cancelTweens()

	local dur = if instant then 0 else (Config.WAVE_THEME_TRANSITION_SECONDS or 1.0)
	if dur <= 0 then
		for _, p in ipairs(accents.primaryParts) do
			if p.Parent then
				p.Color = theme.primary
			end
		end
		for _, p in ipairs(accents.secondaryParts) do
			if p.Parent then
				p.Color = theme.secondary
			end
		end
		for _, l in ipairs(accents.primaryLights) do
			if l.Parent then
				l.Color = theme.primary
			end
		end
		for _, l in ipairs(accents.secondaryLights) do
			if l.Parent then
				l.Color = theme.secondary
			end
		end
		Lighting.Ambient = theme.ambient
		Lighting.OutdoorAmbient = theme.outdoorAmbient
		Lighting.ColorShift_Top = theme.shiftTop
		local atmo = Lighting:FindFirstChild("ComplexAtmosphere")
		if atmo and atmo:IsA("Atmosphere") then
			if theme.hazeColor then
				atmo.Color = theme.hazeColor
			end
			if theme.hazeDecay then
				atmo.Decay = theme.hazeDecay
			end
		end
		return
	end

	local info = TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local function play(inst: Instance, props: { [string]: any })
		local tw = TweenService:Create(inst, info, props)
		table.insert(activeTweens, tw)
		tw:Play()
	end

	for _, p in ipairs(accents.primaryParts) do
		if p.Parent then
			play(p, { Color = theme.primary })
		end
	end
	for _, p in ipairs(accents.secondaryParts) do
		if p.Parent then
			play(p, { Color = theme.secondary })
		end
	end
	for _, l in ipairs(accents.primaryLights) do
		if l.Parent then
			play(l, { Color = theme.primary })
		end
	end
	for _, l in ipairs(accents.secondaryLights) do
		if l.Parent then
			play(l, { Color = theme.secondary })
		end
	end
	play(Lighting, {
		Ambient = theme.ambient,
		OutdoorAmbient = theme.outdoorAmbient,
		ColorShift_Top = theme.shiftTop,
	})
	local atmo = Lighting:FindFirstChild("ComplexAtmosphere")
	if atmo and atmo:IsA("Atmosphere") and (theme.hazeColor or theme.hazeDecay) then
		local atmoProps: { [string]: any } = {}
		if theme.hazeColor then
			atmoProps.Color = theme.hazeColor
		end
		if theme.hazeDecay then
			atmoProps.Decay = theme.hazeDecay
		end
		play(atmo, atmoProps)
	end
end

local function findArenaModel(world: Instance): Model?
	local activeName = world:GetAttribute(Attr.World.ArenaModel)
	if type(activeName) == "string" and activeName ~= "" then
		local named = world:FindFirstChild(activeName)
		if named and named:IsA("Model") then
			return named
		end
	end
	for _, child in ipairs(world:GetChildren()) do
		if child:IsA("Model") and child:FindFirstChild("Floor") then
			return child
		end
	end
	local defaultArena = world:FindFirstChild(Config.ARENA_MODEL)
	return if defaultArena and defaultArena:IsA("Model") then defaultArena else nil
end

local function watchWorld(world: Instance)
	local accents: Accents = { primaryParts = {}, secondaryParts = {}, primaryLights = {}, secondaryLights = {} }
	local currentArena: Model? = nil
	local arenaDescConn: RBXScriptConnection? = nil

	local function bindArena(arena: Model, instant: boolean)
		if currentArena == arena then
			return
		end
		if arenaDescConn then
			arenaDescConn:Disconnect()
			arenaDescConn = nil
		end
		currentArena = arena
		table.clear(baseLightBrightness)
		accents = collectAccents(arena)
		activeWorld = world
		activeAccents = accents
		currentKey = nil
		applyTheme(world, accents, instant)

		-- Catch any late-replicating neon parts or PointLights immediately without waiting 150ms.
		arenaDescConn = arena.DescendantAdded:Connect(function(desc)
			if currentArena ~= arena or not arena.Parent or not world.Parent then
				return
			end
			if isFixedAccent(desc) then
				return
			end
			local _, theme = resolveTheme(world)
			if desc:IsA("BasePart") and desc.Material == Enum.Material.Neon and desc.Transparency < 1 then
				if desc.Color.B >= desc.Color.R then
					table.insert(accents.primaryParts, desc)
					desc.Color = theme.primary
				else
					table.insert(accents.secondaryParts, desc)
					desc.Color = theme.secondary
				end
			elseif desc:IsA("PointLight") then
				if desc.Color.B >= desc.Color.R then
					table.insert(accents.primaryLights, desc)
					desc.Color = theme.primary
				else
					table.insert(accents.secondaryLights, desc)
					desc.Color = theme.secondary
				end
			end
		end)
	end

	local function refresh()
		if not world.Parent then
			return
		end
		local found = findArenaModel(world)
		if found and found ~= currentArena then
			bindArena(found, true)
			return
		end
		if currentArena and currentArena.Parent then
			applyTheme(world, accents, false)
		end
	end

	local initial = findArenaModel(world)
	if initial then
		bindArena(initial, true)
	end

	world.ChildAdded:Connect(function(child)
		if child:IsA("Model") and (child.Name:sub(1, 12) == "ComplexArena" or child:FindFirstChild("Floor")) then
			bindArena(child, true)
		end
	end)
	world:GetAttributeChangedSignal(Attr.World.ArenaModel):Connect(refresh)
	world:GetAttributeChangedSignal(Attr.World.ServerMode):Connect(refresh)
	world:GetAttributeChangedSignal(Attr.World.Floor):Connect(refresh)
	world:GetAttributeChangedSignal(Attr.World.IsBossRoom):Connect(refresh)
	world:GetAttributeChangedSignal(Attr.World.Wave):Connect(refresh)
	world:GetAttributeChangedSignal(Attr.World.Room):Connect(refresh)
	world:GetAttributeChangedSignal(Attr.World.RoomState):Connect(refresh)
	world:GetAttributeChangedSignal(Attr.World.RunState):Connect(refresh)
end

-- Admin debug preview hook: override active palette (`"1".."6"`, `"cleared"`, or `nil` for auto).
function ArenaTheme.setDebugOverride(themeKey: string?)
	if themeKey == "" or themeKey == "auto" then
		debugOverrideKey = nil
	else
		debugOverrideKey = themeKey
	end
	if activeWorld and activeWorld.Parent and activeAccents then
		currentKey = nil
		applyTheme(activeWorld, activeAccents, false)
	end
end

-- Gentle multi-frequency firelight flicker on Hub torches & candelabras so the 3D sanctum
-- backdrop feels alive behind the dark-iron Hub UI.
local function stepHubTorchFlicker()
	local world = activeWorld
	local accents = activeAccents
	if not world or not accents or world:GetAttribute(Attr.World.ServerMode) ~= "hub" then
		return
	end
	local t = os.clock()
	for idx, light in ipairs(accents.secondaryLights) do
		if light.Parent then
			local base = baseLightBrightness[light]
			if base == nil then
				base = light.Brightness
				baseLightBrightness[light] = base
			end
			local phase = idx * 1.37
			local wave = math.sin(t * 7.2 + phase) * 0.1 + math.sin(t * 15.8 + phase * 1.7) * 0.05
			light.Brightness = math.max(base * (1 + wave), 0.25)
		end
	end
end

function ArenaTheme.start()
	RunService.Heartbeat:Connect(stepHubTorchFlicker)
	task.spawn(function()
		local world = workspace:WaitForChild("World")
		watchWorld(world)
		workspace.ChildAdded:Connect(function(child)
			if child.Name == "World" then
				watchWorld(child)
			end
		end)
	end)
end

return ArenaTheme
