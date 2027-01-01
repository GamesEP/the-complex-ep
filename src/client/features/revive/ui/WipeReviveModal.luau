--!strict
--[[
	The offer that opens when nobody in the group is standing (`plans/gdd/ui.md`, docs/revive.md),
	built from `ui-mockups/design/wipe-revive.html`: the countdown, the group revive when there is a
	saved one or one to buy, and giving up, which asks first.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local ReviveRules = require(Shared.features.revive.ReviveRules)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Products = require(Client.core.Products)
local Scaled = require(Client.ui.DesignScale)
local UI = require(Client.ui.Mount)
local hooks = require(Client.ui.hooks)
local Kit = require(Client.ui.kit)
local Keys = require(Client.ui.kit.Keys)

local RevivePurchase = require(script.Parent.Parent.stores.RevivePurchase)
local SurrenderVote = require(script.Parent.Parent.stores.SurrenderVote)
local Parts = require(script.Parent.WipeReviveParts)

local WIPE_ATTRIBUTES = {
	Attr.World.WipeSurrenderCount,
	Attr.World.WipeSquadCount,
	Attr.World.WipePausedUntil,
}
local TEAMMATE_ATTRIBUTES = { Attr.Player.GroupRevives }
local PRODUCT = "groupRevive"

local function isActive(world: Instance): boolean
	return world:GetAttribute(Attr.World.WipeReviveActive) == true
end

local function numberOf(value: any): number
	return if type(value) == "number" then value else 0
end

-- Yields while the purchase window is open.
local function buyRevive()
	local purchase = RevivePurchase.begin()
	Remotes.ReviveWindow:FireServer(true)
	local isAccepted = Products.prompt(PRODUCT)
	if RevivePurchase.finish(purchase, isAccepted) then
		Remotes.ReviveWindow:FireServer(false)
	end
end

local function readTeammates(): { RevivePurchase.Teammate }
	local teammates: { RevivePurchase.Teammate } = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= Players.LocalPlayer then
			table.insert(teammates, {
				userId = player.UserId,
				name = player.DisplayName,
				saved = numberOf(player:GetAttribute(Attr.Player.GroupRevives)),
			})
		end
	end
	return teammates
end

local function readCountdown(world: Instance): (number, number)
	-- While it is stopped, the end already counts the whole pause: what is left is what there will be
	-- when the pause is over.
	local now = math.max(workspace:GetServerTimeNow(), numberOf(world:GetAttribute(Attr.World.WipePausedUntil)))
	local endsAt = numberOf(world:GetAttribute(Attr.World.WipeReviveEndsAt))
	return ReviveRules.wipeCountdownRemaining(endsAt, now, Config.WIPE_REVIVE_SECONDS)
end

local function secondsText(left: number): string
	return tostring(math.ceil(math.max(left, 0)))
end

-- Bindings, so the countdown never renders. Written only when they change: the text once a second, and
-- nothing at all while the countdown is stopped.
local function useCountdown(world: Instance): (any, any)
	local left, share = readCountdown(world)
	local seconds, setSeconds = React.useBinding(secondsText(left))
	local fraction, setFraction = React.useBinding(share)
	hooks.useSignal(RunService.Heartbeat, function()
		if not isActive(world) then
			return
		end
		local nowLeft, nowShare = readCountdown(world)
		local text = secondsText(nowLeft)
		if text ~= seconds:getValue() then
			setSeconds(text)
		end
		if nowShare ~= fraction:getValue() then
			setFraction(nowShare)
		end
	end)
	return seconds, fraction
end

type Props = { world: Instance, isCovered: () -> boolean }

-- Mounted only while the offer is open.
local function WipeScreen(props: Props & { offer: Products.Offer }): any
	local world = props.world
	local player = Players.LocalPlayer
	local input = Scaled.useInput()
	local state = hooks.useAttributes(world, WIPE_ATTRIBUTES)
	local isSurrendered = hooks.useAttribute(player, Attr.Player.WipeSurrendered) == true
	local saved = numberOf(hooks.useAttribute(player, Attr.Player.GroupRevives))
	local teammates = hooks.usePlayers(TEAMMATE_ATTRIBUTES, readTeammates)
	local phase: RevivePurchase.Phase = hooks.useAtom(RevivePurchase.phase) :: any
	local isFailed = hooks.useAtom(RevivePurchase.isFailed)
	local question: SurrenderVote.Question = hooks.useAtom(SurrenderVote.question) :: any
	local isSent = hooks.useAtom(SurrenderVote.isSent)
	local isCovered = hooks.useAtom(props.isCovered)
	-- One for both steps: the second takes the place of the first without coming in again.
	local _, presence = Kit.Motion.usePresence(true)
	local seconds, fraction = useCountdown(world)
	local surrenderRef = React.useRef(nil :: GuiObject?)

	local squad = math.max(numberOf(state.WipeSquadCount), 1)
	local slot = RevivePurchase.slot(saved, props.offer, phase)
	local action = if slot then slot.action else nil
	local count = numberOf(state.WipeSurrenderCount)
	local surrender = SurrenderVote.button({
		count = count,
		squad = squad,
		hasVoted = isSurrendered or isSent,
		isPaying = phase ~= "idle",
	})
	local step: Parts.Step = {
		isSolo = squad <= 1,
		isCovered = isCovered,
		isPaused = numberOf(state.WipePausedUntil) > 0,
		isFailed = isFailed,
		showsKeys = input.mode == "keyboard",
		presence = presence,
		seconds = seconds,
		fraction = fraction,
	}

	local isAsking = question == "open" and surrender.canPress
	-- Each of these is a modal of its own. What a button does would otherwise change under the finger or
	-- the focus that is on it: a saved revive that is gone into a price, or giving up into one.
	local shown = if isAsking
		then "Question"
		elseif not action then "NoRevive"
		elseif action == "use" then "SavedRevive"
		else "PaidRevive"
	-- `armSeconds` of the dialogs, for the key this screen binds itself.
	local isArmed = Kit.useArmed(shown, Config.UI_ARM_SECONDS, true)

	local onRevive = React.useCallback(function()
		if not isActive(world) then
			return
		end
		if action == "use" then
			Remotes.UseGroupRevive:FireServer()
		elseif action == "buy" and RevivePurchase.phase() == "idle" then
			SurrenderVote.withdraw()
			buyRevive()
		end
	end, { world :: any, action or false })
	local onConfirm = React.useCallback(function()
		if isActive(world) and RevivePurchase.phase() == "idle" then
			SurrenderVote.send()
			Remotes.SurrenderWipe:FireServer()
		end
	end, { world })

	local canRevive = not isAsking and not isCovered and (action == "use" or action == "buy")
	Keys.use("WipeRevive", Enum.KeyCode.V, Keys.MODAL, if canRevive and isArmed then onRevive else nil)

	local content = if isAsking
		then Parts.question({
			step = step,
			consequence = SurrenderVote.consequence(count, squad),
			onKeep = SurrenderVote.answer,
			onConfirm = onConfirm,
		})
		else Parts.offer({
			step = step,
			slot = slot,
			teammateText = RevivePurchase.teammateText(saved, teammates),
			surrender = surrender,
			surrenderRef = surrenderRef,
			-- Never on a price, which the player has to walk to.
			startsOnRevive = action == "use" and question == "unasked",
			onRevive = onRevive,
			onAsk = SurrenderVote.ask,
		})
	return React.createElement(Scaled.Frame, nil, { [shown] = content })
end

local function WipeReviveModal(props: Props): any
	local isOpen = hooks.useAttribute(props.world, Attr.World.WipeReviveActive) == true
	-- Out here so that the price is known before the 20 seconds start.
	local offer = Products.useOffer(PRODUCT)
	return if isOpen
		then React.createElement(WipeScreen, { world = props.world, isCovered = props.isCovered, offer = offer })
		else nil
end

local screen = {}

-- `isCovered` says whether the settings window is open over this screen: the keys are then that window's.
function screen.start(deps: { isCovered: () -> boolean }): UI.Screen
	local world = workspace:WaitForChild("World")

	world:GetAttributeChangedSignal(Attr.World.WipeReviveActive):Connect(function()
		if not isActive(world) then
			RevivePurchase.reset()
			SurrenderVote.reset()
		end
	end)

	return UI.mount("WipeReviveModal", function()
		return React.createElement(WipeReviveModal, { world = world, isCovered = deps.isCovered })
	end, { layer = "MODAL" })
end

return screen
