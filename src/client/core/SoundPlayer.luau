--!strict
--[[
	Client-side sound playback: preloads every cue on join, plays 3D spatial sounds on
	short-lived Terrain Attachments (and 2D UI/global cues on SoundService), and listens to the
	server's `CombatSfx` broadcast.

	Lives in `client/core/` because combat, UI screens, revive visuals, and run/hub flows all play
	cues through it without cross-feature requires.

	Playing 3D sounds on Terrain Attachments instead of on an enemy's Body is deliberate: an
	exploder destroys its Model on the same frame it detonates, which would cut off the blast
	tail immediately if the Sound lived inside the Model. See docs/combat.md.
]]

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Assets = require(Shared.core.Assets)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local CombatAudio = require(Shared.features.combat.CombatAudio)

local SoundPlayer = {}

local BGM_FADE_IN_SECONDS = 2.0
local BGM_FADE_OUT_SECONDS = 2.5

local bgmSound: Sound? = nil
local bgmLoopConn: RBXScriptConnection? = nil
local bgmBaseVolume = 0.28
local bgmVolumeScale = 1.0
local templateFolder: Folder? = nil
local sfxTemplates: { [string]: Sound } = {}
-- Every sound but the music plays through this group, so one number turns them all down, the ones
-- already playing included.
local sfxGroup: SoundGroup? = nil

-- Private uploaded audio is rejected or stalled in unpublished local Studio sessions (`GameId == 0`);
-- jump straight to the public Creator Store fallback locally while published staging/prod universes
-- use the uploaded `Assets.id` (falling back automatically if an asset fails moderation/load).
local function resolveAssetId(spec: CombatAudio.SfxSpec): number
	if game.GameId == 0 and spec.fallbackId and spec.fallbackId > 0 then
		return spec.fallbackId
	end
	return CombatAudio.resolveId(spec, Assets.id(spec.file))
end

local function ensureTemplateFolder(): Folder
	local existing = templateFolder
	if existing and existing.Parent then
		return existing
	end
	local folder = SoundService:FindFirstChild("ComplexSfxTemplates")
	if folder and folder:IsA("Folder") then
		templateFolder = folder
		return folder
	end
	local created = Instance.new("Folder")
	created.Name = "ComplexSfxTemplates"
	created.Parent = SoundService
	templateFolder = created
	return created
end

local function ensureSfxGroup(): SoundGroup
	local existing = sfxGroup
	if existing then
		return existing
	end
	local created = Instance.new("SoundGroup")
	created.Name = "ComplexSfx"
	created.Volume = 1
	created.Parent = SoundService
	sfxGroup = created
	return created
end

local function getOrCreateTemplate(cue: string, spec: CombatAudio.SfxSpec): Sound?
	local existing = sfxTemplates[cue]
	if existing and existing.Parent then
		return existing
	end
	local assetId = resolveAssetId(spec)
	if assetId == 0 then
		return nil
	end
	local tmpl = Instance.new("Sound")
	tmpl.Name = cue
	tmpl.SoundId = `rbxassetid://{assetId}`
	tmpl.Volume = spec.volume
	tmpl.SoundGroup = ensureSfxGroup()
	tmpl.Parent = ensureTemplateFolder()
	sfxTemplates[cue] = tmpl
	return tmpl
end

local function computeBgmFade(sound: Sound): number
	local len = sound.TimeLength
	if len <= 0 then
		return 1
	end
	local pos = sound.TimePosition
	local fadeIn = math.clamp(pos / BGM_FADE_IN_SECONDS, 0, 1)
	local fadeOut = math.clamp((len - pos) / BGM_FADE_OUT_SECONDS, 0, 1)
	return math.min(fadeIn, fadeOut)
end

local function applyBgmVolume()
	if bgmSound and bgmSound.Parent then
		bgmSound.Volume = bgmBaseVolume * bgmVolumeScale * computeBgmFade(bgmSound)
	end
end

function SoundPlayer.setBgmVolumeScale(scale: number)
	bgmVolumeScale = math.clamp(scale, 0, 1)
	applyBgmVolume()
end

function SoundPlayer.setSfxVolumeScale(scale: number)
	ensureSfxGroup().Volume = math.clamp(scale, 0, 1)
end

local function startBgm()
	local spec = Config.BGM
	if not spec then
		return
	end
	local assetId = CombatAudio.resolveId(spec, Assets.id(spec.file))
	if assetId == 0 and spec.fallbackId and spec.fallbackId > 0 then
		assetId = spec.fallbackId
	end
	if assetId == 0 then
		return
	end
	if bgmLoopConn then
		bgmLoopConn:Disconnect()
		bgmLoopConn = nil
	end
	if bgmSound and bgmSound.Parent then
		bgmSound:Destroy()
	end
	bgmBaseVolume = spec.volume
	local sound = Instance.new("Sound")
	sound.Name = "ComplexBgm"
	sound.SoundId = `rbxassetid://{assetId}`
	sound.Volume = 0
	sound.PlaybackSpeed = spec.pitch or 1
	-- Looped is handled manually so every loop gets a smooth fade-out and fade-in.
	sound.Looped = false
	sound.Parent = SoundService
	bgmSound = sound
	ContentProvider:PreloadAsync({ sound })
	if not sound.Parent then
		return
	end
	if
		(not sound.IsLoaded or sound.TimeLength <= 0)
		and spec.fallbackId
		and spec.fallbackId > 0
		and spec.fallbackId ~= assetId
	then
		sound.SoundId = `rbxassetid://{spec.fallbackId}`
		ContentProvider:PreloadAsync({ sound })
	end
	if not sound.Parent then
		return
	end
	sound:Play()
	bgmLoopConn = RunService.Heartbeat:Connect(function()
		if not sound.Parent then
			if bgmLoopConn then
				bgmLoopConn:Disconnect()
				bgmLoopConn = nil
			end
			return
		end
		local len = sound.TimeLength
		if len > 0 and (sound.TimePosition >= len - 0.05 or not sound.IsPlaying) then
			sound.TimePosition = 0
			sound:Play()
		end
		applyBgmVolume()
	end)
end

local function preloadAll()
	local toPreload: { Sound } = {}
	local cuesBySound: { [Sound]: string } = {}
	for cue, spec in pairs(Config.SFX) do
		local tmpl = getOrCreateTemplate(cue, spec)
		if tmpl then
			table.insert(toPreload, tmpl)
			cuesBySound[tmpl] = cue
		end
	end
	if #toPreload == 0 then
		return
	end
	-- Keep templates alive inside `SoundService.ComplexSfxTemplates` so every future `:Clone()`
	-- reuses the already-decoded audio buffer with zero cold-start delay.
	ContentProvider:PreloadAsync(toPreload)

	local fallbacks: { Sound } = {}
	for _, tmpl in ipairs(toPreload) do
		local cue = cuesBySound[tmpl]
		local spec = if cue then Config.SFX[cue] else nil
		if spec and (not tmpl.IsLoaded or tmpl.TimeLength <= 0) and spec.fallbackId and spec.fallbackId > 0 then
			local fallbackUri = `rbxassetid://{spec.fallbackId}`
			if tmpl.SoundId ~= fallbackUri then
				tmpl.SoundId = fallbackUri
				table.insert(fallbacks, tmpl)
			end
		end
	end
	if #fallbacks > 0 then
		ContentProvider:PreloadAsync(fallbacks)
	end
end

function SoundPlayer.play(cue: string, position: Vector3?, step: number?): (() -> ())?
	if type(cue) ~= "string" then
		return nil
	end
	local spec = Config.SFX[cue]
	if not spec then
		return nil
	end
	local tmpl = getOrCreateTemplate(cue, spec)
	if not tmpl then
		return nil
	end

	local sound = tmpl:Clone()
	sound.Name = cue
	sound.Volume = spec.volume
	sound.PlaybackSpeed = CombatAudio.playbackSpeed(spec, step, math.random())

	local container: Instance
	local terrain = workspace.Terrain
	if typeof(position) == "Vector3" and terrain then
		local anchor = Instance.new("Attachment")
		anchor.Name = `Sfx_{cue}`
		anchor.WorldPosition = position
		anchor.Parent = terrain

		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = 14
		sound.RollOffMaxDistance = spec.maxDistance or 80
		sound.Parent = anchor
		container = anchor
	else
		sound.Parent = SoundService
		container = sound
	end

	local cleaned = false
	local function cleanup()
		if cleaned then
			return
		end
		cleaned = true
		container:Destroy()
	end

	sound.Ended:Once(cleanup)
	sound:Play()

	if spec.maxDuration and spec.maxDuration > 0 then
		local fade = Config.SFX_FADE_OUT_SECONDS
		local fadeAt = math.max(spec.maxDuration - fade, 0)
		task.delay(fadeAt, function()
			if cleaned then
				return
			end
			TweenService:Create(sound, TweenInfo.new(fade), { Volume = 0 }):Play()
			task.delay(fade + 0.02, cleanup)
		end)
	end

	-- Safety net: if an asset fails to load, `Ended` never fires and the anchor would stay on
	-- Terrain forever without a bounded lifetime.
	task.delay(Config.SFX_MAX_CLEANUP_SECONDS, cleanup)
	return cleanup
end

-- Isometric camera sits ~70 studs away from the character (`Config.CAMERA_DISTANCE`). Measuring
-- 3D distance from the character root while keeping the camera's stereo orientation keeps nearby
-- enemies and hits loud and clear instead of fading out under the camera's height.
local function bindListener()
	local player = Players.LocalPlayer
	if not player then
		return
	end
	local function attach(character: Model)
		local root = character:WaitForChild("HumanoidRootPart", 5)
		if root and root:IsA("BasePart") then
			SoundService:SetListener(Enum.ListenerType.ObjectPosition, root)
		end
	end
	player.CharacterAdded:Connect(attach)
	player.CharacterRemoving:Connect(function()
		SoundService:SetListener(Enum.ListenerType.Camera)
	end)
	if player.Character then
		task.spawn(attach, player.Character)
	end
end

function SoundPlayer.start()
	bindListener()
	task.spawn(preloadAll)
	task.spawn(startBgm)
	Remotes.CombatSfx.OnClientEvent:Connect(function(cue: string, position: Vector3?, step: number?)
		SoundPlayer.play(cue, position, step)
	end)
end

return SoundPlayer
