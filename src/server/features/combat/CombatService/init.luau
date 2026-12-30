--!strict
--[[
	The player's side of a fight: their stats, their swings, their dash and spin, and the one
	function anything uses to hurt them.

	The client moves its own character (Roblox gives it network ownership), so the dash *motion*
	is the client's. What the server owns is everything that decides an outcome: which swing hit
	what, whether a dash is off cooldown, and the invulnerability window a dash buys. Cooldowns the
	HUD shows are written as attributes in server time (`GetServerTimeNow`), which both realms read
	the same. See docs/combat.md.

	This file is the character lifecycle, the melee remotes (attack, heavy, dash) and the combat
	Heartbeat; the rest lives beside it — CombatModifiers (upgrade reads), CombatCommon (shared
	helpers), CombatHits (hitboxes and `hitEnemy`), CombatDefense (`hurt`, grabs, stun, block),
	CombatAbilities (the ability kit) and CombatDebug (admin hooks).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local CombatAudio = require(Shared.features.combat.CombatAudio)
local CombatState = require(Shared.features.combat.CombatState)
local Defense = require(Shared.features.combat.Defense)
local DropBuffs = require(Shared.features.combat.DropBuffs)
local Melee = require(Shared.features.combat.Melee)
local PermanentStats = require(Shared.features.progression.PermanentStats)

local CharacterLoader = require(script.Parent.Parent.Parent.core.CharacterLoader)
local Types = require(script.Types)
local CombatModifiers = require(script.CombatModifiers)
local CombatCommon = require(script.CombatCommon)
local CombatDebug = require(script.CombatDebug)
local CombatHits = require(script.CombatHits)
local CombatDefense = require(script.CombatDefense)
local CombatAbilities = require(script.CombatAbilities)
local CombatCoup = require(script.CombatCoup)
local CombatDodge = require(script.CombatDodge)
local CombatOvercharge = require(script.CombatOvercharge)
local CombatInfusions = require(script.CombatInfusions)

local CombatService = {}

type Enemies = Types.Enemies

-- The state more than one submodule touches (see `Types.Context`). Built once, here, before any
-- `start`; its tables are never replaced, so every submodule may cache them at `init`.
local ctx: Types.Context = {
	enemies = nil :: any,
	isPaused = nil,
	onLethalDamage = nil,
	onStyle = nil,
	onStyleHurt = nil,
	tally = nil,
	consumeOvercharge = nil,
	onBreakProps = nil,
	getModifiers = nil,
	onComboHit = nil,
	onComboConnect = nil,
	currentAttacker = nil,
	lastHitBy = setmetatable({}, { __mode = "k" }) :: any,
	dashStartedAt = {},
	perfectDodged = {},
	heavyCharges = {},
	overDriveTokens = {},
	dashStates = {},
	activeHitboxes = {},
	boomerangs = {},
	healZones = {},
	frostSeals = {},
}
CombatCommon.init(ctx)
CombatDebug.init(ctx)
CombatHits.init(ctx)
CombatDefense.init(ctx)
CombatAbilities.init(ctx)
CombatCoup.init(ctx)
CombatDodge.init(ctx)
CombatOvercharge.init(ctx)
CombatInfusions.init(ctx)
ctx.onComboHit = CombatInfusions.onAttackHit
ctx.onComboConnect = CombatInfusions.onAttackConnect

-- Per player, server-only: the combo clock is judged on the server's own `os.clock()`, which a
-- client cannot move. Only this file reads it. Forgotten in `forget`, from PlayerRemoving.
local swings: { [Player]: { step: number, lastAt: number } } = {}
local charConns: { [Player]: { RBXScriptConnection } } = {}
local equipTokens: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local heavyCharges = ctx.heavyCharges
local overDriveTokens = ctx.overDriveTokens
local dashStates = ctx.dashStates
local activeHitboxes = ctx.activeHitboxes
local boomerangs = ctx.boomerangs
local healZones = ctx.healZones
local frostSeals = ctx.frostSeals

local now = CombatCommon.now
local paused = CombatCommon.paused
local rootOf = CombatCommon.rootOf
local canPerform = CombatCommon.canPerform
local broadcastOthers = CombatCommon.broadcastOthers
local broadcastAnimOthers = CombatCommon.broadcastAnimOthers
local refreshWalkSpeed = CombatCommon.refreshWalkSpeed
local heal = CombatCommon.heal
local cancelCharge = CombatCommon.cancelCharge
local cancelOverDrive = CombatCommon.cancelOverDrive
local cancelActiveHitboxes = CombatHits.cancelActiveHitboxes
local spawnActiveHitbox = CombatHits.spawnActiveHitbox
local upgradeMaxHealthBonus = CombatModifiers.upgradeMaxHealthBonus
local upgradeHeavyChargeMult = CombatModifiers.upgradeHeavyChargeMult
local hasDoubleDash = CombatModifiers.hasDoubleDash
local dashCooldownFor = CombatModifiers.dashCooldownFor

-- Strips Roblox's default passive Health regeneration script so healing comes exclusively from
-- combat drops, healing abilities (Santuario), and Max HP upgrade cards (plans/roadmap.md VS-05).
local function stripDefaultHealthRegen(character: Model)
	local healthScript = character:FindFirstChild("Health")
	if healthScript and healthScript:IsA("BaseScript") then
		healthScript.Disabled = true
		healthScript:Destroy()
	end
end

-- Clones one tracked `.rbxmx` weapon and welds its `Grip` to a hand. Falls back to finding `Grip`
-- by name because Rojo 7 live-sync can drop `Model.PrimaryPart` on `.rbxmx` imports.
--
-- The grip attachment's -Z runs down the forearm, so the weapon is pitched forward by its own
-- `GripPitch` attribute (written by scripts/generate-models.luau), or by SWORD_GRIP_PITCH, to be
-- held out in front instead of hanging into the floor.
local function equipWeapon(character: Model, modelName: string, handName: string, attachmentName: string, token: number)
	local models = ReplicatedStorage:FindFirstChild("Models")
	local template = models and models:FindFirstChild(modelName)
	if not template or not template:IsA("Model") then
		warn(`no weapon model "{modelName}" under ReplicatedStorage.Models`)
		return
	end
	-- Roblox fires `CharacterAdded` (and cached `CharacterAppearanceLoaded` on respawns/new runs)
	-- before `character.Parent` is assigned to `workspace`. Wait briefly for it to mount instead
	-- of aborting early and leaving the player unarmed.
	local mountDeadline = os.clock() + 5
	while not character.Parent and os.clock() < mountDeadline do
		if equipTokens[character] ~= token then
			return
		end
		task.wait()
	end
	if equipTokens[character] ~= token or not character.Parent then
		return
	end

	local hand = character:WaitForChild(handName, 5)
	if equipTokens[character] ~= token or not character.Parent then
		return
	end
	if not hand or not hand:IsA("BasePart") or not hand:IsDescendantOf(character) then
		return
	end

	local gripAttachment = hand:FindFirstChild(attachmentName) or hand:WaitForChild(attachmentName, 1)
	if equipTokens[character] ~= token or not character.Parent or not hand:IsDescendantOf(character) then
		return
	end

	local weapon = template:Clone()
	local grip = weapon.PrimaryPart or weapon:FindFirstChild("Grip")
	if not grip or not grip:IsA("BasePart") then
		weapon:Destroy()
		return
	end
	weapon.PrimaryPart = grip
	weapon.WorldPivot = grip.CFrame
	weapon:SetAttribute(Attr.Weapon.EquippedWeapon, true)

	-- Self-heal internal weapon welds and non-colliding flags in case Rojo live-sync dropped Refs.
	for _, desc in ipairs(weapon:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.Anchored = false
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
			desc.Massless = true
		elseif desc:IsA("WeldConstraint") then
			if not desc.Part0 then
				desc.Part0 = grip
			end
			if not desc.Part1 and desc.Name:sub(1, 5) == "Weld_" then
				local part = weapon:FindFirstChild(desc.Name:sub(6))
				if part and part:IsA("BasePart") then
					desc.Part1 = part
				end
			end
		end
	end

	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Model") and child:GetAttribute(Attr.Weapon.EquippedWeapon) == true then
			child:Destroy()
		end
	end

	local function angle(attribute: string, default: number): number
		local value = template:GetAttribute(attribute)
		return math.rad(if type(value) == "number" then value else default)
	end
	local turn = CFrame.Angles(
		angle(Attr.Weapon.GripPitch, Config.SWORD_GRIP_PITCH),
		angle(Attr.Weapon.GripYaw, 0),
		angle(Attr.Weapon.GripRoll, 0)
	)
	-- Use an explicit local-space `Weld` (`C0` = attachment offset in hand space) rather than a
	-- world-space `WeldConstraint`, so equipping on the same frame as an arena/hub teleport never
	-- locks the sword at a stale pre-teleport WorldCFrame offset.
	local localOffset = if gripAttachment and gripAttachment:IsA("Attachment")
		then gripAttachment.CFrame * turn
		else CFrame.new(0, -1, 0) * turn
	weapon:PivotTo(hand.CFrame * localOffset)
	weapon.Parent = character

	local weld = Instance.new("Weld")
	weld.Name = "WeaponGripWeld"
	weld.Part0 = hand
	weld.Part1 = grip
	weld.C0 = localOffset
	weld.C1 = CFrame.identity
	weld.Parent = grip
end

-- Arms the character with the test sword in the right hand: everyone starts with the same weapon
-- (Pillar 1). Also called on `CharacterAppearanceLoaded`, because Roblox replaces R15 body parts
-- after `CharacterAdded`.
local function equipWeapons(_player: Player, character: Model)
	local token = (equipTokens[character] or 0) + 1
	equipTokens[character] = token
	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Model") and child:GetAttribute(Attr.Weapon.EquippedWeapon) == true then
			child:Destroy()
		end
	end
	equipWeapon(character, Config.TEST_SWORD_MODEL, "RightHand", "RightGripAttachment", token)
end

local function clearPlayerDebuffs(player: Player)
	player:SetAttribute(Attr.Player.FrostStacks, 0)
	player:SetAttribute(Attr.Player.FrostUntil, 0)
	player:SetAttribute(Attr.Player.SlowFactor, 0)
	player:SetAttribute(Attr.Player.SlowUntil, 0)
	player:SetAttribute(Attr.Player.ArmorShredFactor, 0)
	player:SetAttribute(Attr.Player.ArmorShredUntil, 0)
	player:SetAttribute(Attr.Player.IceSlipUntil, 0)
	player:SetAttribute(Attr.Player.SmokeBlindUntil, 0)
end

local function disconnectCharConns(player: Player)
	local list = charConns[player]
	if list then
		for _, conn in ipairs(list) do
			conn:Disconnect()
		end
		charConns[player] = nil
	end
end

local function onCharacter(player: Player, character: Model)
	disconnectCharConns(player)
	local conns: { RBXScriptConnection } = {}
	charConns[player] = conns

	stripDefaultHealthRegen(character)
	table.insert(
		conns,
		character.ChildAdded:Connect(function(child)
			if child.Name == "Health" and child:IsA("BaseScript") then
				child.Disabled = true
				child:Destroy()
			end
		end)
	)

	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	if player.Character ~= character then
		return
	end
	local maxHealth = Config.PLAYER_MAX_HEALTH + upgradeMaxHealthBonus(player)
	humanoid.MaxHealth = maxHealth
	humanoid.Health = maxHealth
	humanoid.UseJumpPower = true
	humanoid.JumpPower = Config.JUMP_POWER
	refreshWalkSpeed(player, humanoid)

	-- Mirrored onto the player rather than read off the Humanoid by the HUD: the player outlives
	-- every character, so the HUD subscribes once instead of re-finding a Humanoid per respawn.
	local function mirror()
		player:SetAttribute(Attr.Player.Health, math.max(humanoid.Health, 0))
		player:SetAttribute(Attr.Player.MaxHealth, humanoid.MaxHealth)
	end
	mirror()
	table.insert(conns, humanoid.HealthChanged:Connect(mirror))

	local initialDashCharges = DropBuffs.maxDashCharges(nil, now(), hasDoubleDash(player))
	swings[player] = nil
	cancelActiveHitboxes(player)
	heavyCharges[player] = nil
	overDriveTokens[player] = (overDriveTokens[player] or 0) + 1
	dashStates[player] = { charges = initialDashCharges, rechargeAt = 0 }
	player:SetAttribute(Attr.Player.DashReadyAt, 0)
	player:SetAttribute(Attr.Player.DashCharges, initialDashCharges)
	player:SetAttribute(Attr.Player.SpinReadyAt, 0)
	player:SetAttribute(Attr.Player.StingerReadyAt, 0)
	player:SetAttribute(Attr.Player.OverDriveReadyAt, 0)
	player:SetAttribute(Attr.Player.OverDriveCharging, false)
	player:SetAttribute(Attr.Player.OverDriveChargeStart, 0)
	player:SetAttribute(Attr.Player.BlockReadyAt, 0)
	player:SetAttribute(Attr.Player.Blocking, false)
	player:SetAttribute(Attr.Player.ParryUntil, 0)
	player:SetAttribute(Attr.Player.ChargingHeavy, false)
	player:SetAttribute(Attr.Player.HeavyChargeStart, 0)
	player:SetAttribute(Attr.Player.HeavyReadyAt, 0)
	if player:GetAttribute(Attr.Player.DebugGodMode) == nil then
		player:SetAttribute(Attr.Player.DebugGodMode, false)
	end
	if player:GetAttribute(Attr.Player.DebugNoCooldowns) == nil then
		player:SetAttribute(Attr.Player.DebugNoCooldowns, false)
	end
	if player:GetAttribute(Attr.Player.DebugDamageMult) == nil then
		player:SetAttribute(Attr.Player.DebugDamageMult, 1)
	end
	player:SetAttribute(Attr.Player.DamageBuffUntil, 0)
	player:SetAttribute(Attr.Player.SpeedBuffUntil, 0)
	player:SetAttribute(Attr.Player.DefenseBuffUntil, 0)
	player:SetAttribute(Attr.Player.Grabbed, false)
	player:SetAttribute(Attr.Player.Downed, false)
	player:SetAttribute(Attr.Player.ReviveProgress, 0)
	player:SetAttribute(Attr.Player.ReviveSeconds, 0)
	player:SetAttribute(Attr.Player.WipeSurrendered, false)
	player:SetAttribute(Attr.Player.GrabProgress, 0)
	player:SetAttribute(Attr.Player.GrabGoal, Config.GRAB_ESCAPE_PRESSES)
	player:SetAttribute(Attr.Player.GrabWarningUntil, 0)
	player:SetAttribute(Attr.Player.ParryWarningUntil, 0)
	player:SetAttribute(Attr.Player.StunnedUntil, 0)
	player:SetAttribute(Attr.Player.GrabImmuneUntil, 0)
	player:SetAttribute(Attr.Player.BulwarkUntil, 0)
	player:SetAttribute(Attr.Player.ProtectBuffUntil, 0)
	player:SetAttribute(Attr.Player.ProtectShieldHP, 0)
	player:SetAttribute(Attr.Player.ProtectShieldMaxHP, 0)
	CombatOvercharge.clear(player)
	clearPlayerDebuffs(player)
	for _, ability in pairs(Config.ABILITIES) do
		if ability.readyAttribute then
			player:SetAttribute(ability.readyAttribute, 0)
		end
	end
	task.spawn(equipWeapons, player, character)
end

local function onPlayer(player: Player)
	-- Shift lock toggles on LeftShift, which is the dash. The isometric camera has no use for it.
	player.DevEnableMouseLock = false
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	-- Roblox replaces R15 limbs when avatar appearance finishes loading, which breaks a weld
	-- attached during CharacterAdded; re-equip once the final RightHand is in place.
	player.CharacterAppearanceLoaded:Connect(function(character)
		task.spawn(equipWeapons, player, character)
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	else
		-- `Players.CharacterAutoLoads` is disabled so fallen players stay dead on the defeat screen;
		-- load their initial avatar explicitly on join.
		task.spawn(function()
			if player.Parent and not player.Character then
				CharacterLoader.loadAsync(player)
			end
		end)
	end
end

-- `any` in: EnemyService carries more than this module uses, and a sealed table type would
-- refuse it for that. What is read from it is the `Enemies` shape above.
function CombatService.start(dependencies: {
	enemies: any,
	isPaused: (() -> boolean)?,
	onLethalDamage: ((Player) -> boolean)?,
	onStyle: ((Player, string, string?) -> ())?,
	onStyleHurt: ((Player) -> ())?,
	tally: ((Player, "parries", number) -> ())?,
	consumeOvercharge: ((Player) -> number?)?,
	onBreakProps: ((Player, Vector3, Melee.HitboxVolume) -> number)?,
	getModifiers: (() -> { healDropMult: number })?,
})
	ctx.enemies = dependencies.enemies :: Enemies
	ctx.isPaused = dependencies.isPaused
	ctx.onLethalDamage = dependencies.onLethalDamage
	ctx.onStyle = dependencies.onStyle
	ctx.onStyleHurt = dependencies.onStyleHurt
	ctx.tally = dependencies.tally
	ctx.consumeOvercharge = dependencies.consumeOvercharge
	ctx.onBreakProps = dependencies.onBreakProps
	ctx.getModifiers = dependencies.getModifiers
	-- Disable Roblox auto-respawn so dead players never respawn mid-run or behind the defeat screen;
	-- whoever needs a new body asks `CharacterLoader` for it.
	Players.CharacterAutoLoads = false
	Players.RespawnTime = Config.RESPAWN_SECONDS
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		onPlayer(player)
	end
end

-- Called by ReviveService when a player drops into Co-op Downed state (`HS-29`).
function CombatService.onPlayerDowned(player: Player)
	cancelActiveHitboxes(player)
	cancelCharge(player)
	cancelOverDrive(player)
	CombatOvercharge.clear(player)
	player:SetAttribute(Attr.Player.Blocking, false)
	player:SetAttribute(Attr.Player.ParryUntil, 0)
	player:SetAttribute(Attr.Player.StunnedUntil, 0)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
	end
end

-- Called by ReviveService when a teammate finishes the 5 s revive channel (`HS-29`).
function CombatService.onPlayerRevived(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if character and humanoid and humanoid.Health > 0 then
		humanoid.JumpPower = Config.JUMP_POWER
		refreshWalkSpeed(player, humanoid)
		task.spawn(equipWeapons, player, character)
	end
end

-- Clears in-flight boomerang daggers, lingering melee hitboxes, healing zones and frost seals on
-- room reset.
function CombatService.clear()
	Remotes.CombatVfx:FireAllClients("clearZones")
	for _, hb in ipairs(activeHitboxes) do
		Remotes.CombatVfx:FireAllClients("hitboxEnd", hb.owner)
	end
	table.clear(boomerangs)
	table.clear(activeHitboxes)
	table.clear(healZones)
	table.clear(frostSeals)
end

-- Called by UpgradeService whenever a player drafts a run upgrade or resets their run build:
-- applies MaxHealth bonus (+ optional heal delta), movement speed multiplier, and Double Dash
-- charges immediately without respawning.
function CombatService.applyUpgrades(player: Player, healDelta: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return
	end
	local targetMax = Config.PLAYER_MAX_HEALTH + upgradeMaxHealthBonus(player)
	humanoid.MaxHealth = targetMax
	if healDelta > 0 then
		humanoid.Health = math.min(humanoid.Health + healDelta, targetMax)
	elseif humanoid.Health > targetMax then
		humanoid.Health = targetMax
	end
	player:SetAttribute(Attr.Player.Health, math.max(humanoid.Health, 0))
	player:SetAttribute(Attr.Player.MaxHealth, humanoid.MaxHealth)
	refreshWalkSpeed(player, humanoid)

	local t = now()
	local maxDash = DropBuffs.maxDashCharges(player:GetAttribute(Attr.Player.SpeedBuffUntil), t, hasDoubleDash(player))
	local state: { charges: number, rechargeAt: number } = dashStates[player] or { charges = maxDash, rechargeAt = 0 }
	if state.charges < maxDash and (state.rechargeAt == 0 or t >= state.rechargeAt) then
		state.charges = maxDash
		state.rechargeAt = 0
		dashStates[player] = state
		player:SetAttribute(Attr.Player.DashCharges, maxDash)
		player:SetAttribute(Attr.Player.DashReadyAt, 0)
	end
end

-- Resets a player's health, buffs, debuffs, and cooldowns at the start or retry of a run.
function CombatService.resetPlayerForRun(player: Player)
	swings[player] = nil
	cancelActiveHitboxes(player)
	cancelCharge(player)
	cancelOverDrive(player)
	local t = now()
	local maxDash = DropBuffs.maxDashCharges(nil, t, hasDoubleDash(player))
	dashStates[player] = { charges = maxDash, rechargeAt = 0 }
	player:SetAttribute(Attr.Player.DashReadyAt, 0)
	player:SetAttribute(Attr.Player.DashCharges, maxDash)
	player:SetAttribute(Attr.Player.BlockReadyAt, 0)
	player:SetAttribute(Attr.Player.Blocking, false)
	player:SetAttribute(Attr.Player.ParryUntil, 0)
	player:SetAttribute(Attr.Player.HeavyReadyAt, 0)
	if player:GetAttribute(Attr.Player.DebugGodMode) == nil then
		player:SetAttribute(Attr.Player.DebugGodMode, false)
	end
	if player:GetAttribute(Attr.Player.DebugNoCooldowns) == nil then
		player:SetAttribute(Attr.Player.DebugNoCooldowns, false)
	end
	if player:GetAttribute(Attr.Player.DebugDamageMult) == nil then
		player:SetAttribute(Attr.Player.DebugDamageMult, 1)
	end
	player:SetAttribute(Attr.Player.DamageBuffUntil, 0)
	player:SetAttribute(Attr.Player.SpeedBuffUntil, 0)
	player:SetAttribute(Attr.Player.DefenseBuffUntil, 0)
	player:SetAttribute(Attr.Player.Grabbed, false)
	player:SetAttribute(Attr.Player.Downed, false)
	player:SetAttribute(Attr.Player.ReviveProgress, 0)
	player:SetAttribute(Attr.Player.ReviveSeconds, 0)
	player:SetAttribute(Attr.Player.WipeSurrendered, false)
	player:SetAttribute(Attr.Player.GrabProgress, 0)
	player:SetAttribute(Attr.Player.GrabWarningUntil, 0)
	player:SetAttribute(Attr.Player.ParryWarningUntil, 0)
	player:SetAttribute(Attr.Player.StunnedUntil, 0)
	player:SetAttribute(Attr.Player.GrabImmuneUntil, 0)
	player:SetAttribute(Attr.Player.BulwarkUntil, 0)
	player:SetAttribute(Attr.Player.ProtectBuffUntil, 0)
	player:SetAttribute(Attr.Player.ProtectShieldHP, 0)
	player:SetAttribute(Attr.Player.ProtectShieldMaxHP, 0)
	CombatOvercharge.clear(player)
	clearPlayerDebuffs(player)
	for _, ability in pairs(Config.ABILITIES) do
		if ability.readyAttribute then
			player:SetAttribute(ability.readyAttribute, 0)
		end
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		task.spawn(function()
			if player.Parent then
				CharacterLoader.loadAsync(player)
			end
		end)
		return
	end
	stripDefaultHealthRegen(character)
	character:SetAttribute(Attr.Character.ReviveImmuneUntil, 0)
	local maxHealth = Config.PLAYER_MAX_HEALTH + upgradeMaxHealthBonus(player)
	humanoid.MaxHealth = maxHealth
	humanoid.Health = maxHealth
	humanoid.JumpPower = Config.JUMP_POWER
	player:SetAttribute(Attr.Player.Health, maxHealth)
	player:SetAttribute(Attr.Player.MaxHealth, maxHealth)
	refreshWalkSpeed(player, humanoid)
	task.spawn(equipWeapons, player, character)
end

function CombatService.forget(player: Player)
	disconnectCharConns(player)
	swings[player] = nil
	cancelActiveHitboxes(player)
	heavyCharges[player] = nil
	overDriveTokens[player] = nil
	dashStates[player] = nil
	CombatDefense.forget(player)
	CombatDodge.forget(player)
	CombatOvercharge.forget(player)
	CombatInfusions.forget(player)
end

-- The player whose hit is landing right now, if any: `EnemyService` reports a kill from inside
-- the damage call, so this names the killer for the Style drop bonus.
function CombatService.currentAttacker(): Player?
	return ctx.currentAttacker
end

-- Applies Sifón Vital (`UpgradeLifeOnKill`) healing whenever an enemy falls in the room.
function CombatService.onEnemyKilled()
	for _, player in ipairs(Players:GetPlayers()) do
		local lifeOnKill = player:GetAttribute(Attr.Player.UpgradeLifeOnKill)
		if type(lifeOnKill) == "number" and lifeOnKill > 0 then
			heal(player, lifeOnKill, player)
		end
	end
end

-- Applies a combat drop collected from DropService. Returns whether the drop was consumed so a
-- full-health player leaves heal pickups on the floor for later or for teammates.
function CombatService.applyDrop(player: Player, kind: Config.DropKind): boolean
	if player:GetAttribute(Attr.Player.Downed) == true then
		return false
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return false
	end

	local t = now()
	local durationMult = 1 + PermanentStats.of(player).buffDuration
	if kind == "heal" then
		local getModifiers = ctx.getModifiers
		return heal(player, Config.DROP_HEAL_AMOUNT * (if getModifiers then getModifiers().healDropMult else 1))
	elseif kind == "damage" then
		player:SetAttribute(Attr.Player.DamageBuffUntil, t + Config.BUFF_DAMAGE_DURATION * durationMult)
		return true
	elseif kind == "defense" then
		player:SetAttribute(Attr.Player.DefenseBuffUntil, t + Config.BUFF_DEFENSE_DURATION * durationMult)
		return true
	elseif kind == "speed" then
		local seconds = Config.BUFF_SPEED_DURATION * durationMult
		local untilAt = t + seconds
		player:SetAttribute(Attr.Player.SpeedBuffUntil, untilAt)
		-- Picking up a Speed Buff immediately unlocks a bonus dash charge (stacks with Double Dash).
		local maxCharges = DropBuffs.maxDashCharges(untilAt, t, hasDoubleDash(player))
		dashStates[player] = { charges = maxCharges, rechargeAt = 0 }
		player:SetAttribute(Attr.Player.DashCharges, maxCharges)
		player:SetAttribute(Attr.Player.DashReadyAt, 0)
		refreshWalkSpeed(player, humanoid)
		-- Re-check the attribute when the timer fires so picking up a second speed buff refreshes
		-- the timer instead of being reset early by the first timer.
		task.delay(seconds + 0.05, function()
			if player.Parent and humanoid.Parent and humanoid.Health > 0 then
				refreshWalkSpeed(player, humanoid)
			end
		end)
		return true
	end
	return false
end

-- Remote "HeavyCharge": starts or cancels the server-authoritative heavy-attack charge (HEAVY_CHARGE_SECONDS).
function CombatService.heavyCharge(player: Player, active: boolean)
	if not active then
		cancelCharge(player)
		return
	end
	-- Paused here rather than in the contract for the same reason as `block`: the release above.
	if not canPerform(player, "heavyCharge", true) then
		return
	end
	if player:GetAttribute(Attr.Player.ChargingHeavy) == true then
		return
	end
	local root = rootOf(player)
	if not root then
		return
	end
	local t = now()
	local readyAt = player:GetAttribute(Attr.Player.HeavyReadyAt) or 0
	if t < readyAt - Config.COOLDOWN_SLACK then
		return
	end
	heavyCharges[player] = os.clock()
	player:SetAttribute(Attr.Player.ChargingHeavy, true)
	-- Backdate by HEAVY_CHARGE_DELAY so the replicated HUD bar reflects the full button hold.
	player:SetAttribute(Attr.Player.HeavyChargeStart, t - Config.HEAVY_CHARGE_DELAY)
	refreshWalkSpeed(player)
	broadcastOthers(player, "playerHeavyCharge", root.Position)
end

-- Remote "HeavyAttack": unleashes the heavy strike once the server confirms the full
-- HEAVY_CHARGE_SECONDS hold completed.
function CombatService.heavyAttack(player: Player, aim: Vector3)
	-- Paused cancels the charge rather than refusing in the contract, which would leave it running
	-- behind a result screen. A Downed player never gets here (contract) and has no charge anyway:
	-- `onPlayerDowned` cancelled it and `heavyCharge` will not open one.
	if not canPerform(player, "heavyAttack", true) then
		cancelCharge(player)
		return
	end
	local startedAt = heavyCharges[player]
	local targetChargeSeconds = Config.HEAVY_CHARGE_SECONDS * upgradeHeavyChargeMult(player)
	local requiredServerCharge = math.max(targetChargeSeconds - Config.HEAVY_CHARGE_DELAY, 0)
	if not Melee.isChargeReady(startedAt, os.clock(), requiredServerCharge, Config.HEAVY_CHARGE_SLACK) then
		cancelCharge(player)
		return
	end
	cancelCharge(player)
	local root = rootOf(player)
	if not root then
		return
	end
	local facing = Melee.flat(aim) or Melee.flat(root.CFrame.LookVector)
	if not facing then
		return
	end

	local t = now()
	local dmgMult =
		DropBuffs.damageMultiplier(player:GetAttribute(Attr.Player.DamageBuffUntil), t, Config.BUFF_DAMAGE_MULTIPLIER)
	local heavyCd = if player:GetAttribute(Attr.Player.DebugNoCooldowns) == true
		then 0
		else Config.HEAVY_ATTACK_COOLDOWN
	player:SetAttribute(Attr.Player.HeavyReadyAt, t + heavyCd)
	swings[player] = { step = 0, lastAt = os.clock() }

	broadcastOthers(player, "playerHeavyAttack", root.Position)
	broadcastAnimOthers(player, "heavyAttack")

	-- A finishable enemy in the arc takes the Golpe de Gracia (CD-07); the cleave still runs for
	-- the rest, and its style award is the cleave's own.
	CombatCoup.tryFinish(player, root, facing, t)

	-- A lingering wide horizontal crescent cleave with the test sword.
	local damage = Config.HEAVY_ATTACK_DAMAGE * dmgMult * (1 + PermanentStats.of(player).heavyFinisherDamage)
	Remotes.CombatVfx:FireAllClients("heavyAttack", player, root.Position, facing)
	spawnActiveHitbox({
		owner = player,
		shape = "arc",
		facing = facing,
		range = Config.HEAVY_ATTACK_RANGE,
		arc = Config.HEAVY_ATTACK_ARC,
		damage = damage,
		tier = "heavy",
		startedAt = t,
		duration = CombatState.activeHitboxDuration("heavyAttack"),
		styleEvent = "heavy",
		move = "heavy",
	})
end

-- Remote "Attack". `aim` is shape-checked by the contract; what it *means* is decided here. The
-- client sends its aim rather than the server reading the character's facing, because the facing
-- the server has is a physics update behind the remote that announced the swing. Paused and
-- Downed are refused by the contract (`fighting`, `standing`) before this runs; the rest is ours.
function CombatService.attack(player: Player, aim: Vector3)
	if not canPerform(player, "attack") then
		return
	end
	local root = rootOf(player)
	if not root then
		return
	end

	local clock = os.clock()
	local swing = swings[player] or { step = 0, lastAt = -math.huge }
	local atkSpeedMult = Defense.attackSpeedMultiplier(
		player:GetAttribute(Attr.Player.FrostStacks),
		player:GetAttribute(Attr.Player.FrostUntil),
		now()
	)
	local requiredInterval = Melee.attackInterval(
		swing.step,
		Config.COMBO_HITS,
		Config.ATTACK_INTERVAL,
		Config.ATTACK_FINISHER_INTERVAL
	) / atkSpeedMult
	if clock - swing.lastAt < requiredInterval * Config.ATTACK_TOLERANCE then
		return
	end
	local step = Melee.nextStep(swing.step, swing.lastAt, clock, Config.COMBO_HITS, Config.COMBO_WINDOW)
	swings[player] = { step = step, lastAt = clock }

	local facing = Melee.flat(aim) or Melee.flat(root.CFrame.LookVector)
	if not facing then
		return
	end
	local baseDamage = Config.COMBO_DAMAGE[step] or Config.COMBO_DAMAGE[1]
	local damage = baseDamage
		* DropBuffs.damageMultiplier(
			player:GetAttribute(Attr.Player.DamageBuffUntil),
			now(),
			Config.BUFF_DAMAGE_MULTIPLIER
		)
	local isFinisher = step >= Config.COMBO_HITS
	if isFinisher then
		damage *= 1 + PermanentStats.of(player).heavyFinisherDamage
	end
	local hitTier: "light" | "medium" = if isFinisher then "medium" else "light"
	broadcastOthers(player, CombatAudio.attackCue(step, Config.COMBO_HITS), root.Position, step)
	broadcastAnimOthers(player, "attack", step)

	local t = now()
	spawnActiveHitbox({
		owner = player,
		shape = "arc",
		facing = facing,
		range = Config.ATTACK_RANGE,
		arc = Config.ATTACK_ARC,
		damage = damage,
		tier = hitTier,
		startedAt = t,
		duration = CombatState.activeHitboxDuration("attack", step),
		styleEvent = if isFinisher then "finisher" else "hit",
		move = `combo{step}`,
	})
end

-- Remote "Dash". The motion already happened on the client; this grants the invulnerability and
-- meters the cooldown (1 charge normally, 2 charges back-to-back while Speed Buff is active).
function CombatService.dash(player: Player)
	if not canPerform(player, "dash") then
		return
	end
	local character = player.Character
	local root = rootOf(player)
	if not character or not root then
		return
	end
	local t = now()
	local maxCharges =
		DropBuffs.maxDashCharges(player:GetAttribute(Attr.Player.SpeedBuffUntil), t, hasDoubleDash(player))
	local state = dashStates[player] or { charges = maxCharges, rechargeAt = 0 }
	local dashCooldown = if player:GetAttribute(Attr.Player.DebugNoCooldowns) == true
		then 0.05
		else dashCooldownFor(player)
	local allowed, nextCharges, nextRechargeAt =
		DropBuffs.consumeDash(state.charges, state.rechargeAt, maxCharges, t, dashCooldown, Config.COOLDOWN_SLACK)
	if not allowed then
		return
	end
	dashStates[player] = { charges = nextCharges, rechargeAt = nextRechargeAt }
	if player:GetAttribute(Attr.Player.Blocking) == true then
		player:SetAttribute(Attr.Player.Blocking, false)
		player:SetAttribute(Attr.Player.ParryUntil, 0)
		refreshWalkSpeed(player)
	end
	-- `swings[player]` is deliberately left alone: the Dash cancels the swing, not the combo, so
	-- the next press inside `Config.COMBO_WINDOW` continues the chain (dodge offset, plans/gdd/
	-- systems.md). The client's `interruptCombatState` keeps `comboStep` for the same reason.
	cancelActiveHitboxes(player)
	cancelCharge(player)
	player:SetAttribute(Attr.Player.DashCharges, nextCharges)
	player:SetAttribute(Attr.Player.DashReadyAt, nextRechargeAt)
	-- Never earlier than what a Golpe de Gracia just gave.
	local invulnerableUntil = character:GetAttribute(Attr.Character.InvulnerableUntil)
	character:SetAttribute(
		Attr.Character.InvulnerableUntil,
		math.max(if type(invulnerableUntil) == "number" then invulnerableUntil else 0, t + Config.DASH_IFRAMES)
	)
	CombatDodge.onDash(player, t)
	CombatInfusions.onDash(player, root.Position)
	broadcastOthers(player, "playerDash", root.Position)
	broadcastAnimOthers(player, "dash")
end

-- Steps lingering melee hitboxes, Vórtice boomerang daggers, Santuario healing zones and Sello de
-- Escarcha seals every Heartbeat, in that order. Each step loops over its own module's local list.
local stepActiveHitboxes = CombatHits.stepActiveHitboxes
local stepBoomerangs = CombatAbilities.stepBoomerangs
local stepHealZones = CombatAbilities.stepHealZones
local stepFrostSeals = CombatAbilities.stepFrostSeals

local function stepCombat(dt: number)
	if paused() then
		return
	end
	local t = now()
	local enemyList = ctx.enemies.list()
	stepActiveHitboxes(t, enemyList)
	stepBoomerangs(t, enemyList)
	stepHealZones(t)
	stepFrostSeals(t, enemyList)
	CombatOvercharge.step(t, dt)
end

-- The whole server-side player combat tick: lingering hitboxes, boomerangs, healing zones and frost
-- seals all advance here. Started from the server bootstrap after `start`; without it no swing lands.
function CombatService.startCombatTick()
	RunService.Heartbeat:Connect(stepCombat)
end

--=============================================================================
-- The rest of the public API, implemented beside this file
--=============================================================================

-- Defense (CombatDefense). The Block remote is connected to `block`.
CombatService.hurt = CombatDefense.hurt
CombatService.canGrab = CombatDefense.canGrab
CombatService.warnGrab = CombatDefense.warnGrab
CombatService.warnParry = CombatDefense.warnParry
CombatService.stun = CombatDefense.stun
CombatService.setGrabbed = CombatDefense.setGrabbed
CombatService.block = CombatDefense.block
CombatService.applyFrost = CombatDefense.applyFrost
CombatService.applySlow = CombatDefense.applySlow
CombatService.applyArmorShred = CombatDefense.applyArmorShred
CombatService.applyIceSlip = CombatDefense.applyIceSlip
CombatService.applySmokeBlind = CombatDefense.applySmokeBlind

-- Abilities (CombatAbilities): the Spin, Stinger, OverDrive and UseAbility remotes.
CombatService.spin = CombatAbilities.spin
CombatService.stinger = CombatAbilities.stinger
CombatService.overDrive = CombatAbilities.overDrive
-- Remote "UseAbility". The Sobrecarga has no hit and no cooldown, so it is not one of the handlers.
function CombatService.useAbility(player: Player, abilityId: string, aim: Vector3)
	if abilityId == "overcharge" then
		CombatOvercharge.activate(player)
	else
		CombatAbilities.useAbility(player, abilityId, aim)
	end
end

-- Admin debug hooks (CombatDebug), called only through DebugService.
CombatService.setDebugLogHook = CombatDebug.setDebugLogHook
CombatService.debugSetGodMode = CombatDebug.debugSetGodMode
CombatService.debugSetNoCooldowns = CombatDebug.debugSetNoCooldowns
CombatService.debugSetDamageMult = CombatDebug.debugSetDamageMult
CombatService.debugAdjustHealth = CombatDebug.debugAdjustHealth

return CombatService
