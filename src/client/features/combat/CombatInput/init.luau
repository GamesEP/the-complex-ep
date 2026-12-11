--!strict
--[[
	The player's kit on every input: attack, dash and spin, on mouse and keyboard, touch and
	gamepad (plans/gdd/technical.md: no control may exist on only one of them).

	ContextActionService rather than raw input events, because one binding covers all three:
	`createTouchButton` draws the on-screen button on a phone, and the same action fires from a
	key, a mouse button and a gamepad button. Moving and jumping are Roblox's own controls.

	Each action is predicted here and confirmed by the server: the swing is drawn and the dash
	moves the character the moment the button goes down, and the server decides what it hit and
	whether the cooldown allowed it. See docs/combat.md.

	This file owns the shared state (`Context`) and the public API; the parts beside it hold the
	behaviour:
	  Status          gates, the combat phase, the WalkSpeed/AutoRotate policy
	  TargetLock      enemy bodies and the soft lock (the rule is shared/features/combat/Targeting)
	  CombatMotion    lunge, cleave step, dash velocity, the wall guard
	  ActionState     the action in flight, the input buffer, interrupts, server confirmations
	  MeleeInput      the combo and the Heavy Attack
	  DefensiveInput  dash and guard
	  AbilityInput    slot selection and every ability cast
	  CombatFrame     the per-frame loop
	  InputBindings   ContextActionService, attribute listeners, Double Jump
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Environment = require(Shared.core.Environment)
local Remotes = require(Shared.core.Net.Remotes)
local DropBuffs = require(Shared.features.combat.DropBuffs)

local Context = require(script.Context)
local Status = require(script.Status)
local TargetLock = require(script.TargetLock)
local AimResolver = require(script.AimResolver)
local CombatMotion = require(script.CombatMotion)
local ActionState = require(script.ActionState)
local MeleeInput = require(script.MeleeInput)
local DefensiveInput = require(script.DefensiveInput)
local AbilityInput = require(script.AbilityInput)
local CombatFrame = require(script.CombatFrame)
local InputBindings = require(script.InputBindings)
local StudioDriver = require(script.StudioDriver)

local AbilityStore = require(script.Parent.stores.AbilityStore)

local CombatInput = {}

local player = Players.LocalPlayer

-- One table, handed to every part: the generation tokens and the single-velocity-owner rule only
-- hold while every part reads and bumps the same fields.
local ctx = Context.new()
Status.init(ctx)
TargetLock.init(ctx)
AimResolver.init(ctx)
CombatMotion.init(ctx)
ActionState.init(ctx)
MeleeInput.init(ctx)
DefensiveInput.init(ctx)
AbilityInput.init(ctx)
CombatFrame.init(ctx)
InputBindings.init(ctx)

local interruptCombatState = ActionState.interruptCombatState
local castAbilitySlot = AbilityInput.castAbilitySlot

local function resetLocalCombatState(resetSlot: boolean)
	interruptCombatState({ hardStop = false })
	ctx.dashEndsAt = 0
	ctx.knockbackEndsAt = 0
	ctx.parryCounterCancelAt = 0
	ctx.lastEngageAt = -math.huge
	ctx.comboStep = 0
	ctx.lastSwingAt = -math.huge
	ctx.dashCharges = DropBuffs.maxDashCharges(nil, Status.now(), Status.hasDoubleDash())
	ctx.dashRechargeAt = 0
	ctx.lastDashAt = -math.huge
	ctx.spinReadyAt = 0
	ctx.stingerReadyAt = 0
	ctx.overDriveReadyAt = 0
	table.clear(ctx.sharedAbilityReadyAt)
	ctx.blockReadyAt = 0
	ctx.heavyReadyAt = 0
	if resetSlot then
		AbilityStore.reset()
	end
end

function CombatInput.beginAttack()
	MeleeInput.beginAttackHold()
end

function CombatInput.endAttack()
	ActionState.cancelHeavyCharge(true)
end

function CombatInput.dash()
	DefensiveInput.dash()
end

-- Fires the drafted ability in `slot` (1..3).
function CombatInput.castSlot(slot: number)
	castAbilitySlot(slot)
end

-- Slots 1, 2 and 3 under the names they had when every player had Giro, Stinger and Over Drive
-- there. They fire *the slot*, whatever the player drafted into it.
function CombatInput.spin()
	castAbilitySlot(1)
end

function CombatInput.stinger()
	castAbilitySlot(2)
end

function CombatInput.overDrive()
	castAbilitySlot(3)
end

function CombatInput.useAbility()
	AbilityInput.useActiveAbility()
end

function CombatInput.overcharge()
	AbilityInput.overcharge()
end

function CombatInput.beginBlock()
	DefensiveInput.setBlock(true)
end

function CombatInput.endBlock()
	DefensiveInput.setBlock(false)
end

-- Called by `Knockback.luau` right before applying a fling so no active lunge, dash, step,
-- startup, charge, or buffer competes with Knockback's LinearVelocity.
function CombatInput.beginKnockback(duration: number)
	interruptCombatState({ hardStop = false })
	ctx.knockbackEndsAt = os.clock() + math.max(duration, 0)
end

function CombatInput.endKnockback()
	ctx.knockbackEndsAt = 0
end

-- Zero-allocation per-frame telemetry snapshot for `CombatRecorder` and offline 60 Hz simulation.
function CombatInput.writeTelemetry(out: {
	phase: string,
	comboStep: number,
	velMask: number,
	buffered: string,
	hasActiveAction: boolean,
})
	local clock = os.clock()
	out.phase = Status.currentPhase(clock)
	out.comboStep = ctx.comboStep
	local mask = (if ctx.activeLunge ~= nil then 1 else 0)
		+ (if ctx.activeStep ~= nil then 2 else 0)
		+ (if ctx.activeDash ~= nil then 4 else 0)
		+ (if clock < ctx.knockbackEndsAt then 8 else 0)
	out.velMask = mask
	out.buffered = if ctx.bufferedAction then ctx.bufferedAction.kind else "-"
	out.hasActiveAction = ctx.activeAction ~= nil
end

export type StartDependencies = {
	shake: ((number, number) -> ())?,
	onRecorderCommand: ((string) -> ())?,
}

function CombatInput.start(dependencies: StartDependencies?)
	ctx.shakeCamera = if dependencies then dependencies.shake else nil

	InputBindings.bindInputs()
	InputBindings.bindStatusListeners()
	Remotes.CombatVfx.OnClientEvent:Connect(ActionState.onCombatVfx)
	local trackCharacterJump = InputBindings.setupDoubleJump()
	RunService.Heartbeat:Connect(CombatMotion.stepWallGuard)
	RunService.RenderStepped:Connect(CombatFrame.step)

	if Environment.isStudio() then
		StudioDriver.mount({
			beginAttack = CombatInput.beginAttack,
			endAttack = CombatInput.endAttack,
			dash = CombatInput.dash,
			beginBlock = CombatInput.beginBlock,
			endBlock = CombatInput.endBlock,
			castSlot = CombatInput.castSlot,
			onRecorderCommand = if dependencies then dependencies.onRecorderCommand else nil,
		})
	end

	-- A fresh run or retry resets local predicted cooldowns & active slot even when the character
	-- stays alive (e.g. RetryRun after Victory in Room 5 does not trigger CharacterAdded).
	task.spawn(function()
		local world = workspace:WaitForChild("World")
		world:GetAttributeChangedSignal(Attr.World.RunStartedAt):Connect(function()
			local startedAt = world:GetAttribute(Attr.World.RunStartedAt)
			if type(startedAt) == "number" and startedAt > 0 then
				resetLocalCombatState(true)
			end
		end)
	end)

	-- A respawn is a fresh start: no combo carried over, nothing predicted from the last life.
	player.CharacterAdded:Connect(function(character)
		task.spawn(trackCharacterJump, character)
		resetLocalCombatState(false)
	end)
end

return CombatInput
