--!strict
--[[
	The 1-of-3 upgrade choice (plans/gdd/ui.md, "UpgradeChoice"; docs/upgrades.md), built from
	ui-mockups/design/upgrade-choice.html: a banner under the sector's plate with a line that says what is
	being chosen and a card per option, or per ability slot while one is being replaced.

	It never pauses the fight: no scrim, no focus, and only the inputs it has something to do with.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Text = require(Shared.core.Text)
local Prompts = require(Shared.features.controls.Prompts)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local Kit = require(Client.ui.kit)
local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local MenuFocus = require(Client.ui.MenuFocus)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)

local UpgradeStore = require(script.Parent.Parent.stores.UpgradeStore)
local UpgradeHeader = require(script.Parent.UpgradeHeader)
local UpgradeLayout = require(script.Parent.UpgradeLayout)

local create = React.createElement
local Theme = Kit.Theme

local HOTKEY_PRIORITY = Enum.ContextActionPriority.High.Value + 50
local REPLACE_SOUND = "uiReplaceMode"
local CARD_ACTIONS: { Prompts.Action } = { "card1", "card2", "card3", "card4" }
-- Brief grace delay when new cards are shown so a mid-combat reflex press of the D-pad (which also steps
-- the ability slots) never picks one accidentally, and a second press does not replace the first slot for
-- good. Keys, clicks and taps work at once.
local OFFER_INPUT_GRACE_SECONDS = 0.35

-- When the cards on show took the place of others: a new offer, or the slots of the replace view.
local shownAt = 0
local lastOfferId: number? = nil
local onPickFeedback: (() -> ())? = nil

local function isRunActive(world: Instance?): boolean
	if not world then
		return false
	end
	if world:GetAttribute(Attr.World.WipeReviveActive) == true then
		return false
	end
	local rs = world:GetAttribute(Attr.World.RunState)
	return rs == "fighting" or rs == "transition"
end

local function readOwnedSlots(player: Player): { string }
	local slots: { string } = {}
	for i = 1, Config.ABILITY_SLOTS do
		local id = player:GetAttribute(Attr.abilitySlot(i))
		slots[i] = if type(id) == "string" then id else ""
	end
	return slots
end

local function needsSlotReplacement(player: Player, card: UpgradeStore.CardData): boolean
	return UpgradeStore.needsSlotReplacement(card, readOwnedSlots(player))
end

-- Every press makes one sound: a card that is clicked already made its own (`sound` of `offerCards`).
local function triggerCard(cardIndex: number, isClick: boolean)
	local offer = UpgradeStore.offer()
	if not offer then
		return
	end
	local player = Players.LocalPlayer
	local replacing = UpgradeStore.replacingCardIndex()

	if replacing then
		if cardIndex >= 1 and cardIndex <= Config.ABILITY_SLOTS then
			if onPickFeedback then
				onPickFeedback()
			end
			Remotes.ReplaceAbility:FireServer(offer.offerId, replacing, cardIndex)
			UpgradeStore.cancelReplace()
		end
		return
	end

	local card = offer.cards[cardIndex]
	if not card then
		return
	end
	if needsSlotReplacement(player, card) then
		if not isClick then
			SoundPlayer.play(REPLACE_SOUND)
		end
		shownAt = os.clock()
		UpgradeStore.beginReplace(cardIndex)
		return
	end
	if onPickFeedback then
		onPickFeedback()
	end
	Remotes.PickUpgrade:FireServer(offer.offerId, cardIndex)
end

local function triggerReroll()
	local offer = UpgradeStore.offer()
	if not offer or not UpgradeStore.canReroll() then
		return
	end
	Remotes.RerollUpgrade:FireServer(offer.offerId)
end

local function onCardActivated(index: number)
	triggerCard(index, true)
end

local function cancelReplace()
	UpgradeStore.cancelReplace()
end

-- An infusion's card, with the line inside its frame that no rarity has. Nothing here takes a press from the card.
local function Trimmed(props: { layoutOrder: number, trim: Color3, children: any })
	local zIndex = Kit.useLayer()
	return create("Frame", {
		Name = "InfusionCell",
		LayoutOrder = props.layoutOrder,
		BackgroundTransparency = 1,
		ZIndex = zIndex,
	}, {
		Card = create(React.Fragment, nil, props.children),
		Trim = create("Frame", {
			Name = "Trim",
			Position = UDim2.fromOffset(Theme.SPACE.XS, Theme.SPACE.XS),
			Size = UDim2.new(1, -2 * Theme.SPACE.XS, 1, -2 * Theme.SPACE.XS),
			BackgroundTransparency = 1,
			ZIndex = zIndex + 1,
		}, {
			Corner = create("UICorner", { CornerRadius = UDim.new(0, Theme.CORNER_TIGHT) }),
			Line = create("UIStroke", { Color = props.trim, Thickness = Theme.STROKE }),
		}),
	})
end

local function offerCards(
	offer: UpgradeStore.OfferData,
	ownedSlots: { string },
	place: UpgradeLayout.Cards
): { [string]: any }
	local cards: { [string]: any } = {}
	for index, card in ipairs(offer.cards) do
		local name = `UpgradeCard{index}`
		local replaces = UpgradeStore.needsSlotReplacement(card, ownedSlots)
		local trim = UpgradeStore.trim(card)
		local drawn = create(Kit.Card, {
			name = name,
			id = index,
			layoutOrder = index,
			size = if trim then UDim2.fromScale(1, 1) else nil,
			icon = if place.hasEmblem then card.abilityId or card.id else nil,
			eyebrow = UpgradeStore.categoryLabel(card, replaces, place.isBrief),
			title = if place.isBrief then card.briefTitle or card.title else card.title,
			body = if place.isEffectBrief then card.briefEffect or card.effect else card.effect,
			tone = UpgradeStore.tone(card),
			isGlowing = UpgradeStore.isGlowing(card),
			action = CARD_ACTIONS[index],
			sound = if replaces then REPLACE_SOUND else nil,
			onActivated = onCardActivated,
		})
		cards[name] = if trim then create(Trimmed, { layoutOrder = index, trim = trim }, { Card = drawn }) else drawn
	end
	return cards
end

-- One per ability slot, in the ability's own colour: the one its actuator has.
local function slotCards(ownedSlots: { string }, slotLevels: { any }, hasEmblem: boolean): { [string]: any }
	local cards: { [string]: any } = {}
	for index = 1, Config.ABILITY_SLOTS do
		local abilityId = ownedSlots[index]
		local ability = Config.ABILITIES[abilityId]
		local given = slotLevels[index]
		local level = if type(given) == "number" and given > 0 then math.floor(given) else 1
		local name = `ReplaceSlot{index}`
		cards[name] = create(Kit.Card, {
			name = name,
			id = index,
			layoutOrder = index,
			icon = if not hasEmblem then nil elseif ability then abilityId else "plus",
			eyebrow = Text.t("upgrades.slot", { slot = index, level = level }),
			title = if ability then Text.t(`ability.{abilityId}.name`) else abilityId,
			body = Text.t("upgrades.replaceThis"),
			tone = if ability then ability.color else nil,
			action = CARD_ACTIONS[index],
			onActivated = onCardActivated,
		})
	end
	return cards
end

-- `isBrief`: on a phone held upright, where the line is shared with its button.
local function titleOf(offer: UpgradeStore.OfferData, replacingIndex: number?, isBrief: boolean): string
	if replacingIndex then
		if isBrief then
			return Text.t("upgrades.replaceTitle.brief")
		end
		local chosen = offer.cards[replacingIndex]
		local name = if chosen and chosen.abilityId then Text.t(`ability.{chosen.abilityId}.name`) else ""
		return Text.t("upgrades.replaceTitle", { name = Text.upper(name) })
	end
	if offer.isStarter then
		return Text.t(if isBrief then "upgrades.starterTitle.brief" else "upgrades.starterTitle")
	end
	return Text.t(if isBrief then "upgrades.roomTitle.brief" else "upgrades.roomTitle")
end

local function Banner(props: { offer: UpgradeStore.OfferData }): any
	local offer = props.offer
	local player = Players.LocalPlayer
	local metrics = Scaled.useLayout()
	local pending = hooks.useAtom(UpgradeStore.pending)
	local rerolls = hooks.useAtom(UpgradeStore.rerolls)
	local canReroll = hooks.useAtom(UpgradeStore.canReroll)
	local replacingIndex = hooks.useAtom(UpgradeStore.replacingCardIndex)
	-- Subscribed, so the slots and what a card would replace follow the build.
	local slot1 = hooks.useAttribute(player, Attr.Player.AbilitySlot1)
	local slot2 = hooks.useAttribute(player, Attr.Player.AbilitySlot2)
	local slot3 = hooks.useAttribute(player, Attr.Player.AbilitySlot3)
	local level1 = hooks.useAttribute(player, Attr.Player.AbilityLevel1)
	local level2 = hooks.useAttribute(player, Attr.Player.AbilityLevel2)
	local level3 = hooks.useAttribute(player, Attr.Player.AbilityLevel3)
	local ownedSlots = {
		if type(slot1) == "string" then slot1 else "",
		if type(slot2) == "string" then slot2 else "",
		if type(slot3) == "string" then slot3 else "",
	}

	local isReplacing = replacingIndex ~= nil
	local count = if isReplacing then Config.ABILITY_SLOTS else #offer.cards
	local place = UpgradeLayout.place(count, metrics, Layout.inset(), Layout.jumpClearance())
	local cards = place.cards

	return create(Scaled.Frame, nil, {
		Header = create(UpgradeHeader, {
			title = titleOf(offer, replacingIndex, place.isColumn),
			place = place,
			isReplacing = isReplacing,
			pending = pending,
			rerolls = if canReroll then rerolls else 0,
			onReroll = triggerReroll,
			onBack = cancelReplace,
		}),
		Cards = create(
			Kit.Grid,
			{
				name = "CardsRow",
				position = UDim2.fromOffset(cards.x, cards.y),
				columns = cards.columns,
				cellHeight = cards.cellHeight,
				width = UDim.new(0, cards.width),
			},
			if isReplacing
				then slotCards(ownedSlots, { level1, level2, level3 }, cards.hasEmblem)
				else offerCards(offer, ownedSlots, cards)
		),
	})
end

-- Apart, so that nothing of the banner listens to anything between offers.
local function UpgradeChoice(props: { world: Instance }): any
	local runState = hooks.useAttribute(props.world, Attr.World.RunState)
	local wipeActive = hooks.useAttribute(props.world, Attr.World.WipeReviveActive) == true
	local offer = hooks.useAtom(UpgradeStore.offer)
	if wipeActive or (runState ~= "fighting" and runState ~= "transition") or not offer or #offer.cards == 0 then
		return nil
	end
	return create(Banner, { offer = offer })
end

-- Whether a press is for the banner. A key may be typing in the chat, and a gamepad moving through a menu.
local function mayTake(world: Instance, input: InputObject): boolean
	return isRunActive(world) and not MenuFocus.takes(input) and UserInputService:GetFocusedTextBox() == nil
end

-- Bound above CombatInput for the whole run. Each input passes through unless it has something to
-- do right now. The D-pad also steps the ability slots, so a gamepad waits out the 0.35 s grace window
-- and a mid-combat reflex press never picks a card; the number row is nothing else's.
local function bindHotkeys(world: Instance)
	local function bind(actionName: string, isAvailable: () -> boolean, act: () -> (), ...: Enum.KeyCode)
		ContextActionService:BindActionAtPriority(
			actionName,
			function(_, state: Enum.UserInputState, input: InputObject)
				if not isAvailable() or not mayTake(world, input) then
					return Enum.ContextActionResult.Pass
				end
				local isKey = input.UserInputType == Enum.UserInputType.Keyboard
				if not isKey and os.clock() - shownAt < OFFER_INPUT_GRACE_SECONDS then
					return Enum.ContextActionResult.Pass
				end
				if state ~= Enum.UserInputState.Begin then
					return Enum.ContextActionResult.Pass
				end
				act()
				return Enum.ContextActionResult.Sink
			end,
			false,
			HOTKEY_PRIORITY,
			...
		)
	end
	local function bindPick(index: number, ...: Enum.KeyCode)
		bind(`UpgradePick{index}`, function()
			return UpgradeStore.isCardShown(index)
		end, function()
			triggerCard(index, false)
		end, ...)
	end

	bindPick(1, Enum.KeyCode.One, Enum.KeyCode.DPadLeft)
	bindPick(2, Enum.KeyCode.Two, Enum.KeyCode.DPadUp)
	bindPick(3, Enum.KeyCode.Three, Enum.KeyCode.DPadRight)
	-- D-pad down is also "leave the replace view" below; `isCardShown(4)` is false in that view.
	bindPick(4, Enum.KeyCode.Four, Enum.KeyCode.DPadDown)
	bind("UpgradeReroll", UpgradeStore.canReroll, function()
		SoundPlayer.play("uiClick")
		triggerReroll()
	end, Enum.KeyCode.C, Enum.KeyCode.ButtonR3)

	ContextActionService:BindActionAtPriority(
		"UpgradeCancelReplace",
		function(_, state: Enum.UserInputState, input: InputObject)
			if not UpgradeStore.replacingCardIndex() or not mayTake(world, input) then
				return Enum.ContextActionResult.Pass
			end
			if state == Enum.UserInputState.Begin then
				SoundPlayer.play("uiClick")
				UpgradeStore.cancelReplace()
			end
			return Enum.ContextActionResult.Sink
		end,
		false,
		HOTKEY_PRIORITY,
		Enum.KeyCode.Backspace,
		Enum.KeyCode.ButtonB,
		Enum.KeyCode.DPadDown
	)
end

local screen = {}

function screen.start(deps: { onPickFeedback: (() -> ())? }?)
	local world = workspace:WaitForChild("World")
	onPickFeedback = if deps then deps.onPickFeedback else nil

	Remotes.UpgradeOffer.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			lastOfferId = nil
			UpgradeStore.reset()
			return
		end
		local nextOffer = payload.offer
		local nextId = if type(nextOffer) == "table" and type(nextOffer.offerId) == "number"
			then nextOffer.offerId
			else nil
		if nextId ~= nil then
			for _, card in nextOffer.cards do
				UpgradeStore.read(card)
			end
		end
		if nextId ~= lastOfferId then
			lastOfferId = nextId
			if nextId ~= nil then
				shownAt = os.clock()
				SoundPlayer.play("uiOfferOpen")
			end
		end
		UpgradeStore.setServerState(
			nextOffer,
			if type(payload.pending) == "number" then payload.pending else 0,
			if type(payload.rerolls) == "number" then payload.rerolls else 0
		)
	end)

	bindHotkeys(world)

	return UI.mount("UpgradeChoice", function()
		return React.createElement(UpgradeChoice, { world = world })
	end, { layer = "BANNER" })
end

return screen
