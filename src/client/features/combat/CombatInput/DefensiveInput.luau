--!strict
--[[
	The two inputs that interrupt an attack rather than start one: the dash (charges, cooldown and
	its bounded LinearVelocity) and the hold-to-block guard. Both cancel whatever the combat state
	machine had in flight before they act. See docs/combat.md.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local DropBuffs = require(Shared.features.combat.DropBuffs)
local PermanentStats = require(Shared.features.progression.PermanentStats)

local Context = require(script.Parent.Context)
local Status = require(script.Parent.Status)
local AimResolver = require(script.Parent.AimResolver)
local CombatMotion = require(script.Parent.CombatMotion)
local ActionState = require(script.Parent.ActionState)

local Effects = require(script.Parent.Parent.Effects)

local DefensiveInput = {}

local player = Players.LocalPlayer
local ctx: Context.Context = nil :: any

local body = Status.body
local now = Status.now
local ready = Status.ready
local isInputGated = Status.isInputGated
local canPerform = Status.canPerform
local blockCooldown = Status.blockCooldown
local syncMovementPolicy = Status.syncMovementPolicy
local recordAction = ActionState.recordAction
local interruptCombatState = ActionState.interruptCombatState

function DefensiveInput.init(context: Context.Context)
	ctx = context
end

function DefensiveInput.dash()
	if isInputGated() or not canPerform("dash") then
		return
	end
	local root, humanoid = body()
	if not root or not humanoid then
		return
	end
	local clock = os.clock()
	-- Small guard so a rapid double-tap chains smoothly instead of overlapping two dashes on the same frame.
	if clock - ctx.lastDashAt < Config.DASH_DURATION * 0.72 then
		return
	end
	local t = now()
	local maxCharges =
		DropBuffs.maxDashCharges(player:GetAttribute(Attr.Player.SpeedBuffUntil), t, Status.hasDoubleDash())
	local dashCooldown = Status.dashCooldown()
	local allowed, nextCharges, nextRechargeAt =
		DropBuffs.consumeDash(ctx.dashCharges, ctx.dashRechargeAt, maxCharges, t, dashCooldown, 0)
	if not allowed then
		return
	end
	local direction = AimResolver.resolveDashDirection(root, humanoid)
	if not direction then
		return
	end
	interruptCombatState({ notifyServerCharge = true, clearLock = false })
	ctx.dashCharges = nextCharges
	ctx.dashRechargeAt = nextRechargeAt
	ctx.lastDashAt = clock
	ctx.dashEndsAt = clock + Config.DASH_DURATION
	recordAction({
		actionName = "dash",
		startedAt = clock,
		startupSeconds = 0,
		useWhiffPenalty = false,
	})

	-- Bounded-force horizontal dash monitored every Heartbeat: cancels cleanly on wall/pillar
	-- contact so slamming into an obstacle never flings the player upward or out of the room.
	ctx.dashToken += 1
	local myDashToken = ctx.dashToken
	local boostMult = if player:GetAttribute(Attr.Player.HasDashBoost) == true
		then (Config.DASH_BOOST_DISTANCE_MULT or 1.25)
		else 1
	local dashDist = Config.DASH_DISTANCE * (boostMult + PermanentStats.of(player).dashDistance)
	ctx.activeDash = CombatMotion.startSafeVelocity(root, direction, dashDist / Config.DASH_DURATION)
	task.delay(Config.DASH_DURATION, function()
		if ctx.dashToken == myDashToken then
			CombatMotion.clearDash(false)
		end
	end)

	root.CFrame = CFrame.lookAt(root.Position, root.Position + direction)
	syncMovementPolicy(humanoid, clock)
	Effects.dash(root)
	Remotes.Dash:FireServer()
end

function DefensiveInput.setBlock(active: boolean)
	if active then
		if isInputGated() or not canPerform("blockStart") then
			return
		end
		local root, humanoid = body()
		if not root or not humanoid or not ready(ctx.blockReadyAt, Attr.Player.BlockReadyAt) then
			return
		end
		interruptCombatState({ notifyServerCharge = true, clearBlocking = false, clearLock = false })
		ctx.blocking = true
		syncMovementPolicy(humanoid, os.clock())
		Remotes.Block:FireServer(true)
	else
		if ctx.blocking or player:GetAttribute(Attr.Player.Blocking) == true then
			ctx.blocking = false
			ctx.blockReadyAt = now() + blockCooldown()
		end
		-- Sent even when the guard looks down here: a hit can clear `blocking` before the server's
		-- `Blocking` arrives, and a release kept back then leaves the guard up with no key held.
		Remotes.Block:FireServer(false)
	end
end

return DefensiveInput
