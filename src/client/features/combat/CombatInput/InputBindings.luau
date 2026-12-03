--!strict
--[[
	Where input and server state reach CombatInput: the ContextActionService bindings (one binding
	per action covers keyboard, mouse and gamepad; touch is CombatHud's, calling the public API),
	the attribute listeners that interrupt combat on a grab, stun or downing, and the Double Jump
	passive. See docs/combat.md.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local DropBuffs = require(Shared.features.combat.DropBuffs)

local Context = require(script.Parent.Context)
local Status = require(script.Parent.Status)
local ActionState = require(script.Parent.ActionState)
local MeleeInput = require(script.Parent.MeleeInput)
local DefensiveInput = require(script.Parent.DefensiveInput)
local AbilityInput = require(script.Parent.AbilityInput)

local Effects = require(script.Parent.Parent.Effects)
local AbilityStore = require(script.Parent.Parent.stores.AbilityStore)

local InputBindings = {}

-- A jump request this soon after the ground jump is the same press, not an air jump.
local AIR_JUMP_MIN_DELAY = 0.14

local player = Players.LocalPlayer
local ctx: Context.Context = nil :: any

local body = Status.body
local isStunned = Status.isStunned
local isDowned = Status.isDowned
local isInputGated = Status.isInputGated
local cancelHeavyCharge = ActionState.cancelHeavyCharge
local interruptCombatState = ActionState.interruptCombatState

function InputBindings.init(context: Context.Context)
	ctx = context
end

local ACTIONS = {
	Dash = {
		run = DefensiveInput.dash,
		title = "Dash",
		inputs = { Enum.KeyCode.LeftShift, Enum.KeyCode.Q, Enum.KeyCode.ButtonB, Enum.KeyCode.ButtonL2 },
	},
	Ability = {
		run = AbilityInput.useActiveAbility,
		title = "Habilidad",
		inputs = { Enum.KeyCode.E, Enum.KeyCode.ButtonY, Enum.KeyCode.ButtonR1 },
	},
	-- CD-08: R on keyboard, L3 on a gamepad; touch gets a button that appears when the meter is full.
	Overcharge = {
		run = AbilityInput.overcharge,
		title = "Sobrecarga",
		inputs = { Enum.KeyCode.R, Enum.KeyCode.ButtonL3 },
	},
}

local ABILITY_SLOT_BINDINGS: { { name: string, key: Enum.KeyCode, run: () -> () } } = {
	{
		name = "AbilitySlot1",
		key = Enum.KeyCode.One,
		run = function()
			AbilityInput.selectAbilitySlot(1)
		end,
	},
	{
		name = "AbilitySlot2",
		key = Enum.KeyCode.Two,
		run = function()
			AbilityInput.selectAbilitySlot(2)
		end,
	},
	{
		name = "AbilitySlot3",
		key = Enum.KeyCode.Three,
		run = function()
			AbilityInput.selectAbilitySlot(3)
		end,
	},
	{
		name = "AbilityCyclePrev",
		key = Enum.KeyCode.DPadLeft,
		run = function()
			AbilityStore.cycle(-1)
		end,
	},
	{
		name = "AbilityCycleNext",
		key = Enum.KeyCode.DPadRight,
		run = function()
			AbilityStore.cycle(1)
		end,
	},
}

local ATTACK_INPUTS: { Enum.UserInputType | Enum.KeyCode } =
	{ Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonX, Enum.KeyCode.ButtonR2 }
local BLOCK_INPUTS: { Enum.UserInputType | Enum.KeyCode } =
	{ Enum.UserInputType.MouseButton2, Enum.KeyCode.F, Enum.KeyCode.ButtonL1 }

function InputBindings.bindInputs()
	for name, action in pairs(ACTIONS) do
		-- `createTouchButton = false`: mobile touch buttons are rendered by CombatHud's machined
		-- radial Hazard Arc (docs/ui-design-system.md) and call the public hooks directly.
		ContextActionService:BindActionAtPriority(name, function(_, state: Enum.UserInputState)
			if state ~= Enum.UserInputState.Begin then
				return Enum.ContextActionResult.Pass
			end
			action.run()
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value, table.unpack(action.inputs))
	end

	-- Switch active swordsman ability with keys 1, 2, 3 (and gamepad D-pad left/right).
	for _, binding in ipairs(ABILITY_SLOT_BINDINGS) do
		ContextActionService:BindActionAtPriority(binding.name, function(_, state: Enum.UserInputState)
			if state ~= Enum.UserInputState.Begin then
				return Enum.ContextActionResult.Pass
			end
			binding.run()
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value, binding.key)
	end

	-- Attack: tap fires the basic combo immediately; holding continuously for HEAVY_CHARGE_SECONDS
	-- (2 s) charges and unleashes the Heavy Attack. Releasing early cancels the charge cleanly.
	ContextActionService:BindActionAtPriority("Attack", function(_, state: Enum.UserInputState, input: InputObject)
		if state == Enum.UserInputState.Begin then
			if Status.pointerOverGuiButton(input) then
				return Enum.ContextActionResult.Pass
			end
			MeleeInput.beginAttackHold()
			return Enum.ContextActionResult.Sink
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			cancelHeavyCharge(true)
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.ContextActionPriority.High.Value, table.unpack(ATTACK_INPUTS))

	-- Hold-to-block action: Begin raises guard (and opens the Parry window), End/Cancel lowers it.
	ContextActionService:BindActionAtPriority("Block", function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			DefensiveInput.setBlock(true)
			return Enum.ContextActionResult.Sink
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			DefensiveInput.setBlock(false)
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.ContextActionPriority.High.Value, table.unpack(BLOCK_INPUTS))
end

function InputBindings.bindStatusListeners()
	-- Clear local charge visuals and ALL active motion immediately on Grab, Stun, or heavy-hit
	-- server charge cancellation.
	player:GetAttributeChangedSignal(Attr.Player.ChargingHeavy):Connect(function()
		if player:GetAttribute(Attr.Player.ChargingHeavy) ~= true and ctx.chargingHeavy then
			cancelHeavyCharge(false)
		end
	end)
	player:GetAttributeChangedSignal(Attr.Player.Grabbed):Connect(function()
		if player:GetAttribute(Attr.Player.Grabbed) == true then
			interruptCombatState()
		end
	end)
	player:GetAttributeChangedSignal(Attr.Player.StunnedUntil):Connect(function()
		if isStunned() then
			interruptCombatState()
		end
	end)
	player:GetAttributeChangedSignal(Attr.Player.Downed):Connect(function()
		if isDowned() then
			interruptCombatState()
			local _, humanoid = body()
			if humanoid then
				Status.syncMovementPolicy(humanoid, os.clock(), false)
			end
		end
	end)

	-- Grant bonus dash charges immediately when picking up a Speed Buff drop or Double Dash passive,
	-- and clamp downward cleanly when a temporary buff expires or a fresh run resets passives.
	local function syncBonusDashCharges()
		local t = Status.now()
		local maxCharges =
			DropBuffs.maxDashCharges(player:GetAttribute(Attr.Player.SpeedBuffUntil), t, Status.hasDoubleDash())
		if maxCharges >= 2 and ctx.dashCharges < maxCharges then
			ctx.dashCharges = maxCharges
			ctx.dashRechargeAt = 0
		elseif ctx.dashCharges > maxCharges then
			ctx.dashCharges = maxCharges
		end
	end
	player:GetAttributeChangedSignal(Attr.Player.SpeedBuffUntil):Connect(syncBonusDashCharges)
	player:GetAttributeChangedSignal(Attr.Player.HasDoubleDash):Connect(syncBonusDashCharges)

	-- Auto-focus a newly drafted ability slot whenever the currently selected slot is empty, and
	-- clear any stale local cooldown for a freshly equipped/replaced ability.
	local function onAbilitySlotChanged(slot: number)
		local id = player:GetAttribute(Attr.abilitySlot(slot))
		if type(id) == "string" and id ~= "" then
			if id == "spin" then
				ctx.spinReadyAt = 0
			elseif id == "stinger" then
				ctx.stingerReadyAt = 0
			elseif id == "overdrive" then
				ctx.overDriveReadyAt = 0
			else
				ctx.sharedAbilityReadyAt[id] = nil
			end
			if Status.abilitySlotInfo(AbilityStore.current()) == nil then
				AbilityStore.select(slot)
			end
		end
	end
	for slot = 1, Config.ABILITY_SLOTS do
		player:GetAttributeChangedSignal(Attr.abilitySlot(slot)):Connect(function()
			onAbilitySlotChanged(slot)
		end)
	end
end

-- Double Jump passive (plans/roadmap.md VS-19): one crisp mid-air jump per ground touch on
-- Space, mobile Jump button, and gamepad ButtonA via UserInputService.JumpRequest. Returns the
-- per-character hook `start` connects to CharacterAdded.
function InputBindings.setupDoubleJump(): (Model) -> ()
	local airJumpUsed = false
	local lastGroundJumpAt = -math.huge
	local jumpStateConn: RBXScriptConnection? = nil

	local function trackCharacterJump(character: Model)
		if jumpStateConn then
			jumpStateConn:Disconnect()
			jumpStateConn = nil
		end
		airJumpUsed = false
		lastGroundJumpAt = -math.huge
		local humanoid = character:WaitForChild("Humanoid", 5)
		if not humanoid or not humanoid:IsA("Humanoid") then
			return
		end
		jumpStateConn = humanoid.StateChanged:Connect(function(_old, newState)
			if newState == Enum.HumanoidStateType.Jumping then
				if not airJumpUsed then
					lastGroundJumpAt = os.clock()
				end
			elseif
				newState == Enum.HumanoidStateType.Landed
				or newState == Enum.HumanoidStateType.Running
				or newState == Enum.HumanoidStateType.RunningNoPhysics
				or newState == Enum.HumanoidStateType.Climbing
				or newState == Enum.HumanoidStateType.Swimming
				or newState == Enum.HumanoidStateType.Seated
			then
				airJumpUsed = false
			end
		end)
	end

	if player.Character then
		task.spawn(trackCharacterJump, player.Character)
	end

	UserInputService.JumpRequest:Connect(function()
		if
			player:GetAttribute(Attr.Player.HasDoubleJump) ~= true
			or airJumpUsed
			or isInputGated()
			or player:GetAttribute(Attr.Player.Grabbed) == true
			or isStunned()
		then
			return
		end
		local root, humanoid = body()
		if not root or not humanoid then
			return
		end
		local state = humanoid:GetState()
		local airborne = state == Enum.HumanoidStateType.Freefall or state == Enum.HumanoidStateType.Jumping
		if not airborne or os.clock() - lastGroundJumpAt < AIR_JUMP_MIN_DELAY then
			return
		end
		airJumpUsed = true
		local vel = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(vel.X, Config.DOUBLE_JUMP_POWER, vel.Z)
		humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
		Effects.doubleJump(root)
	end)

	return trackCharacterJump
end

return InputBindings
