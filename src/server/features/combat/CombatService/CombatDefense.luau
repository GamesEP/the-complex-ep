--!strict
--[[
	The player's defensive side: `hurt` (the one way anything damages a player), the grab gate and
	the grab lock, stuns, the HUD warnings, and the Block remote that raises guard and opens the
	Parry window. See docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Abilities = require(Shared.features.combat.Abilities)
local CombatState = require(Shared.features.combat.CombatState)
local Defense = require(Shared.features.combat.Defense)
local Overcharge = require(Shared.features.style.Overcharge)
local Melee = require(Shared.features.combat.Melee)
local PermanentStats = require(Shared.features.progression.PermanentStats)

local CombatCommon = require(script.Parent.CombatCommon)
local CombatDebug = require(script.Parent.CombatDebug)
local CombatHits = require(script.Parent.CombatHits)
local CombatDodge = require(script.Parent.CombatDodge)
local CombatInfusions = require(script.Parent.CombatInfusions)
local CombatModifiers = require(script.Parent.CombatModifiers)
local Types = require(script.Parent.Types)

-- Movement comes back this long after a stun ends, so `isStunned` has certainly turned false by
-- the time the restore runs.
local STUN_RESTORE_GRACE = 0.05

local now = CombatCommon.now
local rootOf = CombatCommon.rootOf
local isStunned = CombatCommon.isStunned
local canPerform = CombatCommon.canPerform
local refreshWalkSpeed = CombatCommon.refreshWalkSpeed
local cancelCharge = CombatCommon.cancelCharge
local cancelOverDrive = CombatCommon.cancelOverDrive
local cancelActiveHitboxes = CombatHits.cancelActiveHitboxes
local hitEnemy = CombatHits.hitEnemy
local emitDebugLog = CombatDebug.emit

local CombatDefense = {}

local ctx: Types.Context = nil :: any
local heavyCharges: { [Player]: number } = nil :: any
local overDriveTokens: { [Player]: number } = nil :: any
local lastHurtSfxAt: { [Player]: number } = {}

function CombatDefense.init(context: Types.Context)
	ctx = context
	heavyCharges = context.heavyCharges
	overDriveTokens = context.overDriveTokens
end

function CombatDefense.forget(player: Player)
	lastHurtSfxAt[player] = nil
end

-- Contragolpe (`UpgradeParryBonus`): unleashes a radial counter-shockwave on Parry!
local function parryCounter(player: Player, pos: Vector3)
	local parryBonus = CombatModifiers.upgradeParryBonus(player)
	if parryBonus > 0 then
		local counterDmg = (Config.PARRY_COUNTER_BASE_DAMAGE or 24) * (1 + parryBonus)
		local counterRadius = Config.PARRY_COUNTER_RADIUS or 12
		local stunSeconds = Config.PARRY_STUN_SECONDS * (1 + parryBonus * Config.PARRY_COUNTER_STUN_SCALE)
			+ PermanentStats.of(player).parryStunSeconds
		for _, enemy in ipairs(ctx.enemies.list()) do
			if not enemy.dead and Melee.inRadius(pos, enemy.body.Position, counterRadius + enemy.radius) then
				hitEnemy(player, enemy, counterDmg, pos, "medium")
				ctx.enemies.stun(enemy, stunSeconds)
			end
		end
		Remotes.CombatVfx:FireAllClients("shockwave", pos, counterRadius)
	end
end

-- The one way anything hurts a player. Returns `(hitLanded, outcome)` so projectiles pass
-- through a dashing player ("invulnerable") and reflect back on a perfect "parry".
function CombatDefense.hurt(
	player: Player,
	amount: number,
	options: {
		canDodge: boolean?,
		canBlock: boolean?,
		canParry: boolean?,
		heavy: boolean?,
		origin: Vector3?,
		guardBreakMultiplier: number?,
	}?
): (boolean, Defense.HitOutcome)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 or player:GetAttribute(Attr.Player.Downed) == true then
		return false, "invulnerable"
	end

	local t = now()
	local invulnerableUntil = character:GetAttribute(Attr.Character.InvulnerableUntil)
	local reviveImmuneUntil = character:GetAttribute(Attr.Character.ReviveImmuneUntil)
	local immunity =
		Defense.immunity(t, invulnerableUntil, reviveImmuneUntil, if options then options.canDodge else nil)
	if immunity then
		if immunity == "dodge" then
			CombatDodge.onDodged(player, t, if options then options.origin else nil)
		end
		return false, "invulnerable"
	end

	-- Intact Barrera makes the player 100% invulnerable to damage while absorbing the hit into
	-- its own destructible HP pool (firing progressive fracture / shatter visuals to clients).
	if
		Abilities.isBarrierActive(
			player:GetAttribute(Attr.Player.ProtectBuffUntil),
			player:GetAttribute(Attr.Player.ProtectShieldHP),
			t
		)
	then
		local shieldHp = player:GetAttribute(Attr.Player.ProtectShieldHP) :: number
		local rawMax = player:GetAttribute(Attr.Player.ProtectShieldMaxHP)
		local maxShieldHp = if type(rawMax) == "number" and rawMax > 0 then rawMax else Config.PROTECT_BARRIER_HP
		local remaining, broke = Abilities.absorbBarrierHit(shieldHp, amount)
		player:SetAttribute(Attr.Player.ProtectShieldHP, remaining)

		local root = character:FindFirstChild("HumanoidRootPart")
		local pos = if root and root:IsA("BasePart") then root.Position else Vector3.zero
		if broke then
			player:SetAttribute(Attr.Player.ProtectBuffUntil, 0)
			Remotes.CombatSfx:FireAllClients("abilityBarrierBreak", pos)
			Remotes.CombatVfx:FireAllClients("protectBreak", player, pos)
			emitDebugLog("SHIELD", `Barrier shattered absorbing {math.floor(amount + 0.5)} dmg`, "info", player)
		else
			Remotes.CombatSfx:FireAllClients("abilityBarrierHit", pos)
			Remotes.CombatVfx:FireAllClients(
				"protectHit",
				player,
				remaining,
				maxShieldHp,
				if options then options.origin else nil
			)
			emitDebugLog(
				"SHIELD",
				`Barrier absorbed {math.floor(amount + 0.5)} dmg ({math.floor(remaining + 0.5)}/{math.floor(
					maxShieldHp + 0.5
				)})`,
				"info",
				player
			)
		end
		return true, "block"
	end

	amount *= CombatModifiers.buffReduction(player, t)
	local finalDamage, resolvedOutcome = Defense.resolveHit(amount, {
		now = t,
		invulnerableUntil = invulnerableUntil,
		reviveImmuneUntil = reviveImmuneUntil,
		blocking = player:GetAttribute(Attr.Player.Blocking) == true,
		parryUntil = player:GetAttribute(Attr.Player.ParryUntil),
		defenseBuffUntil = player:GetAttribute(Attr.Player.DefenseBuffUntil),
		armorShredUntil = player:GetAttribute(Attr.Player.ArmorShredUntil),
		armorShredFactor = player:GetAttribute(Attr.Player.ArmorShredFactor) :: number?,
		guardBreakMultiplier = if options then options.guardBreakMultiplier else nil,
		canDodge = if options then options.canDodge else true,
		canBlock = if options then options.canBlock else true,
		canParry = if options then options.canParry else true,
		blockReduction = Config.BLOCK_DAMAGE_REDUCTION + PermanentStats.of(player).blockReduction,
		defenseReduction = Config.BUFF_DEFENSE_REDUCTION,
	})
	local outcome = resolvedOutcome :: Defense.HitOutcome

	if outcome == "invulnerable" then
		return false, "invulnerable"
	end

	local root = character:FindFirstChild("HumanoidRootPart")
	local pos = if root and root:IsA("BasePart") then root.Position else nil
	if outcome == "parry" then
		if pos then
			Remotes.CombatSfx:FireAllClients("playerParry", pos)
			parryCounter(player, pos)
			CombatInfusions.onParry(player, pos)
			Remotes.CombatVfx:FireClient(player, "parryConfirm", pos)
		end
		Remotes.CombatAnim:FireAllClients(player, "parry")
		local onStyle = ctx.onStyle
		if onStyle then
			onStyle(player, "parry")
		end
		local tally = ctx.tally
		if tally then
			tally(player, "parries", 1)
		end
		emitDebugLog("PARRY", `Parried {math.floor(amount + 0.5)} incoming dmg`, "parry", player)
		return false, "parry"
	end

	if outcome == "block" and pos then
		Remotes.CombatSfx:FireAllClients("playerBlock", pos)
	end

	local godMode = player:GetAttribute(Attr.Player.DebugGodMode) == true
	if godMode and finalDamage > 0 then
		emitDebugLog("GOD", `Negated {math.floor(finalDamage + 0.5)} dmg ({outcome})`, "info", player)
		finalDamage = 0
	end

	-- Only heavy enemy attacks (and CC/lethal hits) cancel HeavyCharge; light hits deal damage
	-- while preserving the player's charge poise (shared/features/combat/CombatState.luau).
	local lethal = finalDamage > 0 and humanoid.Health - finalDamage <= 0
	if
		CombatState.shouldCancelHeavyCharge({
			heavy = options ~= nil and options.heavy == true,
			lethal = lethal,
			outcome = outcome,
		})
	then
		cancelCharge(player)
	end

	-- Unparried Paso Fantasma ambush interrupts active lunges/startups on the client.
	if options and options.canDodge == false and options.canBlock == false and options.canParry == true then
		Remotes.CombatVfx:FireClient(player, "parryOnlyHit", pos or Vector3.zero)
	end

	local resolvedOutcome: Defense.HitOutcome = if outcome == "block" then "block" else "hit"
	if finalDamage > 0 then
		-- Only the one who is hurt sees where it came from (client/features/combat/ui/HurtOverlay).
		local share = finalDamage / math.max(humanoid.MaxHealth, 1)
		Remotes.CombatVfx:FireClient(player, "hurt", share, if options then options.origin else nil)
		local onLethalDamage = ctx.onLethalDamage
		if humanoid.Health - finalDamage <= 0 and onLethalDamage then
			if onLethalDamage(player) then
				humanoid.Health = 1
				local onStyleHurt = ctx.onStyleHurt
				if resolvedOutcome == "hit" and onStyleHurt then
					onStyleHurt(player)
				end
				return true, resolvedOutcome
			end
		end
		humanoid:TakeDamage(finalDamage)
		-- Only a hit that landed costs style: a blocked one was the right answer.
		local onStyleHurt = ctx.onStyleHurt
		if resolvedOutcome == "hit" and onStyleHurt then
			onStyleHurt(player)
		end
		if resolvedOutcome == "hit" and pos and t - (lastHurtSfxAt[player] or 0) >= Config.PLAYER_HURT_SFX_COOLDOWN then
			lastHurtSfxAt[player] = t
			Remotes.CombatSfx:FireAllClients("playerHurt", pos)
		end
		emitDebugLog("HURT", `Took {math.floor(finalDamage + 0.5)} dmg ({resolvedOutcome})`, "hurt", player)
	end
	return true, resolvedOutcome
end

-- Returns whether a grabber may latch onto `player` right now. Respects Dash invulnerability
-- (`InvulnerableUntil`), the immunity after a revive, active Barrera, existing grabs, and post-escape immunity.
function CombatDefense.canGrab(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return false
	end
	if player:GetAttribute(Attr.Player.Grabbed) == true or player:GetAttribute(Attr.Player.Downed) == true then
		return false
	end
	local t = now()
	if
		Defense.immunity(
			t,
			character:GetAttribute(Attr.Character.InvulnerableUntil),
			character:GetAttribute(Attr.Character.ReviveImmuneUntil)
		)
	then
		return false
	end
	if
		Abilities.isBarrierActive(
			player:GetAttribute(Attr.Player.ProtectBuffUntil),
			player:GetAttribute(Attr.Player.ProtectShieldHP),
			t
		)
	then
		return false
	end
	local immuneUntil = player:GetAttribute(Attr.Player.GrabImmuneUntil)
	if type(immuneUntil) == "number" and t < immuneUntil then
		return false
	end
	return true
end

-- Signals an incoming grabber windup so the HUD displays the Dash warning for `player`.
function CombatDefense.warnGrab(player: Player, untilAt: number)
	local current = player:GetAttribute(Attr.Player.GrabWarningUntil)
	if type(current) ~= "number" or untilAt > current then
		player:SetAttribute(Attr.Player.GrabWarningUntil, untilAt)
	end
end

-- Signals an unavoidable Paso Fantasma ambush slash for `player`.
function CombatDefense.warnParry(player: Player, untilAt: number)
	local current = player:GetAttribute(Attr.Player.ParryWarningUntil)
	if type(current) ~= "number" or untilAt > current then
		player:SetAttribute(Attr.Player.ParryWarningUntil, untilAt)
	end
end

-- Staggers and stuns `player` (e.g. hit by a Mace enemy's seismic ground slam): cancels active
-- channels/guard, locks movement and jumping for `duration` seconds, then restores cleanly.
function CombatDefense.stun(player: Player, duration: number)
	if duration <= 0 or player:GetAttribute(Attr.Player.Downed) == true then
		return
	end
	-- A live Sobrecarga cannot be stunned (CD-08).
	if Overcharge.isActive(player:GetAttribute(Attr.Player.OverchargeUntil), now()) then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return
	end
	local t = now()
	if
		Abilities.isBarrierActive(
			player:GetAttribute(Attr.Player.ProtectBuffUntil),
			player:GetAttribute(Attr.Player.ProtectShieldHP),
			t
		)
	then
		return
	end
	local untilAt = t + duration
	local current = player:GetAttribute(Attr.Player.StunnedUntil)
	if type(current) ~= "number" or untilAt > current then
		player:SetAttribute(Attr.Player.StunnedUntil, untilAt)
	end
	cancelActiveHitboxes(player)
	cancelCharge(player)
	cancelOverDrive(player)
	local stunRoot = character:FindFirstChild("HumanoidRootPart")
	if stunRoot and stunRoot:IsA("BasePart") then
		Remotes.CombatSfx:FireAllClients("playerStunned", stunRoot.Position)
	end
	if player:GetAttribute(Attr.Player.Blocking) == true then
		player:SetAttribute(Attr.Player.Blocking, false)
		player:SetAttribute(Attr.Player.ParryUntil, 0)
	end
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	task.delay(duration + STUN_RESTORE_GRACE, function()
		if not player.Parent or not humanoid.Parent or humanoid.Health <= 0 then
			return
		end
		if player:GetAttribute(Attr.Player.Downed) == true then
			humanoid.WalkSpeed = 0
			humanoid.JumpPower = 0
			return
		end
		if not isStunned(player) and player:GetAttribute(Attr.Player.Grabbed) ~= true then
			refreshWalkSpeed(player, humanoid)
			humanoid.JumpPower = Config.JUMP_POWER
		end
	end)
end

-- Locks or restores player movement when grabbed/released by a grabber. Restores speed buff if
-- active so escaping a grab never strips a running speed pickup.
function CombatDefense.setGrabbed(player: Player, grabbed: boolean, progress: number?, goal: number?)
	local t = now()
	player:SetAttribute(Attr.Player.Grabbed, grabbed)
	player:SetAttribute(Attr.Player.GrabProgress, progress or 0)
	player:SetAttribute(Attr.Player.GrabGoal, goal or Config.GRAB_ESCAPE_PRESSES)
	if grabbed then
		cancelActiveHitboxes(player)
		player:SetAttribute(Attr.Player.GrabWarningUntil, 0)
		player:SetAttribute(Attr.Player.Blocking, false)
		player:SetAttribute(Attr.Player.ParryUntil, 0)
		heavyCharges[player] = nil
		player:SetAttribute(Attr.Player.ChargingHeavy, false)
		player:SetAttribute(Attr.Player.HeavyChargeStart, 0)
		overDriveTokens[player] = (overDriveTokens[player] or 0) + 1
		player:SetAttribute(Attr.Player.OverDriveCharging, false)
		player:SetAttribute(Attr.Player.OverDriveChargeStart, 0)
	else
		player:SetAttribute(Attr.Player.GrabImmuneUntil, t + Config.GRAB_IMMUNITY_SECONDS)
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	if grabbed then
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
	else
		refreshWalkSpeed(player, humanoid)
		if player:GetAttribute(Attr.Player.Downed) ~= true and not isStunned(player) then
			humanoid.JumpPower = Config.JUMP_POWER
		end
	end
end

-- Remote "Block": raises or lowers guard. Raising guard opens a short Parry window (`PARRY_WINDOW`);
-- lowering it starts `BLOCK_COOLDOWN` so players cannot spam guard for permanent Parry.
function CombatDefense.block(player: Player, active: boolean)
	local t = now()
	if not active then
		if player:GetAttribute(Attr.Player.Blocking) == true then
			player:SetAttribute(Attr.Player.Blocking, false)
			player:SetAttribute(Attr.Player.ParryUntil, 0)
			local blockCd = CombatState.blockCooldown(
				Config.BLOCK_COOLDOWN,
				PermanentStats.of(player).blockCooldown,
				player:GetAttribute(Attr.Player.DebugNoCooldowns) == true
			)
			player:SetAttribute(Attr.Player.BlockReadyAt, t + blockCd)
			refreshWalkSpeed(player)
		end
		return
	end

	-- `standing` is the contract's; `paused()` stays here because the release above must get
	-- through a pause, and a phase in the contract would refuse both halves (docs/net-contract.md).
	if not canPerform(player, "blockStart", true, t) then
		return
	end
	if not rootOf(player) then
		return
	end
	local readyAt = player:GetAttribute(Attr.Player.BlockReadyAt) or 0
	if t < readyAt - Config.COOLDOWN_SLACK then
		return
	end
	cancelActiveHitboxes(player)
	cancelCharge(player)
	player:SetAttribute(Attr.Player.Blocking, true)
	player:SetAttribute(Attr.Player.ParryUntil, t + Config.PARRY_WINDOW + PermanentStats.of(player).parryWindow)
	refreshWalkSpeed(player)
end

local function debuffBlocked(player: Player, t: number): boolean
	if player:GetAttribute(Attr.Player.Downed) == true then
		return true
	end
	return Abilities.isBarrierActive(
		player:GetAttribute(Attr.Player.ProtectBuffUntil),
		player:GetAttribute(Attr.Player.ProtectShieldHP),
		t
	)
end

-- Stacking Escarcha (Frost) debuff from Caballero de la Ventisca: slows movement and attack speed.
function CombatDefense.applyFrost(player: Player, stacksDelta: number, duration: number)
	local t = now()
	if stacksDelta <= 0 or duration <= 0 or debuffBlocked(player, t) then
		return
	end
	local curUntil = player:GetAttribute(Attr.Player.FrostUntil)
	local curStacks = if type(curUntil) == "number" and t < curUntil
		then (player:GetAttribute(Attr.Player.FrostStacks) :: number? or 0)
		else 0
	local nextStacks = math.clamp(curStacks + stacksDelta, 0, Config.FROST_MAX_STACKS)
	local untilAt = t + duration
	player:SetAttribute(Attr.Player.FrostStacks, nextStacks)
	player:SetAttribute(Attr.Player.FrostUntil, untilAt)
	refreshWalkSpeed(player)
	task.delay(duration + STUN_RESTORE_GRACE, function()
		if not player.Parent then
			return
		end
		local activeUntil = player:GetAttribute(Attr.Player.FrostUntil)
		if type(activeUntil) == "number" and now() >= activeUntil then
			player:SetAttribute(Attr.Player.FrostStacks, 0)
			refreshWalkSpeed(player)
		end
	end)
end

-- Movement slow debuff (Carcelero de Cadenas Grillete de Lastre).
function CombatDefense.applySlow(player: Player, slowFactor: number, duration: number)
	local t = now()
	if slowFactor <= 0 or duration <= 0 or debuffBlocked(player, t) then
		return
	end
	local curUntil = player:GetAttribute(Attr.Player.SlowUntil)
	local curFactor = if type(curUntil) == "number" and t < curUntil
		then (player:GetAttribute(Attr.Player.SlowFactor) :: number? or 0)
		else 0
	player:SetAttribute(Attr.Player.SlowFactor, math.max(curFactor, slowFactor))
	player:SetAttribute(
		Attr.Player.SlowUntil,
		math.max(if type(curUntil) == "number" then curUntil else 0, t + duration)
	)
	refreshWalkSpeed(player)
	task.delay(duration + STUN_RESTORE_GRACE, function()
		if not player.Parent then
			return
		end
		local activeUntil = player:GetAttribute(Attr.Player.SlowUntil)
		if type(activeUntil) == "number" and now() >= activeUntil then
			player:SetAttribute(Attr.Player.SlowFactor, 0)
			refreshWalkSpeed(player)
		end
	end)
end

-- Armor-shred debuff (Plague Alchemist corrosive pools & Witch Hunter Virote Marcador).
function CombatDefense.applyArmorShred(player: Player, shredFactor: number, duration: number)
	local t = now()
	if shredFactor <= 0 or duration <= 0 or debuffBlocked(player, t) then
		return
	end
	local curUntil = player:GetAttribute(Attr.Player.ArmorShredUntil)
	local curFactor = if type(curUntil) == "number" and t < curUntil
		then (player:GetAttribute(Attr.Player.ArmorShredFactor) :: number? or 0)
		else 0
	player:SetAttribute(Attr.Player.ArmorShredFactor, math.max(curFactor, shredFactor))
	player:SetAttribute(
		Attr.Player.ArmorShredUntil,
		math.max(if type(curUntil) == "number" then curUntil else 0, t + duration)
	)
	task.delay(duration + STUN_RESTORE_GRACE, function()
		if not player.Parent then
			return
		end
		local activeUntil = player:GetAttribute(Attr.Player.ArmorShredUntil)
		if type(activeUntil) == "number" and now() >= activeUntil then
			player:SetAttribute(Attr.Player.ArmorShredFactor, 0)
		end
	end)
end

-- Brief frozen-floor slip from Caballero de la Ventisca Novas del Relicario.
function CombatDefense.applyIceSlip(player: Player, duration: number)
	local t = now()
	if duration <= 0 or debuffBlocked(player, t) then
		return
	end
	local cur = player:GetAttribute(Attr.Player.IceSlipUntil)
	local untilAt = t + duration
	if type(cur) ~= "number" or untilAt > cur then
		player:SetAttribute(Attr.Player.IceSlipUntil, untilAt)
	end
end

-- Brief dark-smoke vision obscure from Nigromante Paso Espectral or Alquimista Niebla de Esporas.
function CombatDefense.applySmokeBlind(player: Player, duration: number)
	local t = now()
	if duration <= 0 or debuffBlocked(player, t) then
		return
	end
	local cur = player:GetAttribute(Attr.Player.SmokeBlindUntil)
	local untilAt = t + duration
	if type(cur) ~= "number" or untilAt > cur then
		player:SetAttribute(Attr.Player.SmokeBlindUntil, untilAt)
	end
end

return CombatDefense
