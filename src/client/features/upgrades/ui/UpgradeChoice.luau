--!strict
--[[
	Zero-pause top-center UpgradeChoice banner (plans/gdd/ui.md, plans/roadmap.md VS-21),
	styled in Dark Fantasy Gothic: recessed antique-bronze sub-plaque underneath `SectorBar` and
	3 carved stone/iron reliquary cards (`UpgradeCard.luau`) with wax/rune/iron seals that carry their
	prompt, or 4 with the fourth-card bonus. The header holds the queue chip and the reroll button.

	Never dims the arena or blocks movement, camera, or attacks. Selecting a card by hotkey or
	click triggers a crisp tactile camera kick (`onPickFeedback`).
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Text = require(Shared.core.Text)
local Prompts = require(Shared.features.controls.Prompts)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local MenuFocus = require(Client.ui.MenuFocus)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local ui = require(Client.ui.theme.Widgets)

local UpgradeStore = require(script.Parent.Parent.stores.UpgradeStore)
local RerollButton = require(script.Parent.RerollButton)
local UpgradeCard = require(script.Parent.UpgradeCard)

local HOTKEY_PRIORITY = Enum.ContextActionPriority.High.Value + 50
local CARD_ACTIONS: { Prompts.Action } = { "card1", "card2", "card3", "card4" }
local MIN_CARD_WIDTH = 104
-- The row of three on a compact screen: as wide as the vitals leave it, between these two.
local COMPACT_ROW = NumberRange.new(430, 530)
-- What three cards get on a phone: a fourth never makes them narrower than that.
local MIN_FOUR_CARD_WIDTH = 136
-- Brief grace delay when a brand-new offer opens so a mid-combat reflex press of the D-pad (which
-- also steps the ability slots) never picks a card accidentally. Keys, clicks and taps work at once.
local OFFER_INPUT_GRACE_SECONDS = 0.35

-- Its prompt goes to the left of the word, so that the word does not move with the device.
local BACK_CHIP_SIZE = Vector2.new(92, 20)

local BRONZE_BAR_GRADIENT = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(58, 28, 22)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(36, 18, 16)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(22, 12, 12)),
})

local offerOpenedAt = 0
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

local function triggerCard(cardIndex: number)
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
		SoundPlayer.play("uiReplaceMode")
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
	SoundPlayer.play("uiClick")
	Remotes.RerollUpgrade:FireServer(offer.offerId)
end

type CardLayout = { width: number, columns: number, shift: number }

-- Three cards or fewer keep the centred row they were designed with. A fourth needs a wider one,
-- which moves right as far as the vitals column asks; a portrait phone stacks them two by two.
local function cardLayout(cardCount: number, gap: number, compact: boolean, roomWidth: number): CardLayout
	local available = roomWidth - 2 * ui.MARGIN
	local left = ui.MARGIN + ui.vitalsWidth(compact, roomWidth) + gap
	local wanted = if compact then math.clamp(roomWidth - 2 * left, COMPACT_ROW.Min, COMPACT_ROW.Max) else 756
	local narrowRow = math.min(wanted, available)
	if cardCount > Config.UPGRADE_CHOICES then
		local row = math.min(if compact then 760 else 1000, roomWidth - ui.MARGIN - left)
		local width = math.floor((row - gap * (cardCount - 1)) / cardCount)
		if width >= MIN_FOUR_CARD_WIDTH then
			return { width = width, columns = cardCount, shift = math.max(0, left - (roomWidth - row) / 2) }
		end
		return { width = math.floor((narrowRow - gap) / 2), columns = 2, shift = 0 }
	end
	local count = math.max(cardCount, 1)
	return {
		width = math.max(math.floor((narrowRow - gap * (count - 1)) / count), MIN_CARD_WIDTH),
		columns = count,
		shift = 0,
	}
end

local function buildReplaceCards(
	offer: UpgradeStore.OfferData,
	replacingIndex: number,
	ownedSlots: { string },
	slotLevels: { any },
	cardWidth: number,
	compact: boolean,
	hoveredKey: string?,
	onHover: (string?) -> (),
	cards: { [string]: any }
): (string, Color3)
	local chosen = offer.cards[replacingIndex]
	local chosenName = if chosen and chosen.abilityId then Text.t(`ability.{chosen.abilityId}.name`) else ""
	for s = 1, Config.ABILITY_SLOTS do
		local abilityId = ownedSlots[s]
		local ability = Config.ABILITIES[abilityId]
		local rawLv = slotLevels[s]
		local lv = if type(rawLv) == "number" and rawLv > 0 then math.floor(rawLv) else 1
		local name = `ReplaceSlot{s}`
		cards[`Slot_{s}`] = React.createElement(UpgradeCard, {
			name = name,
			order = s,
			width = cardWidth,
			compact = compact,
			accent = if ability and ability.color then ability.color else ui.STRIKE,
			kind = "replaceAbility",
			abilityId = abilityId,
			category = Text.t("upgrades.slot", { slot = s, level = lv }),
			action = CARD_ACTIONS[s],
			title = if ability then Text.t(`ability.{abilityId}.name`) else abilityId,
			effect = Text.t("upgrades.replaceThis"),
			hovered = hoveredKey == name,
			onHover = onHover,
			onActivate = function()
				triggerCard(s)
			end,
		})
	end
	return Text.t("upgrades.replaceTitle", { name = Text.upper(chosenName) }), ui.BLOOD_BRIGHT
end

local function buildOfferCards(
	offer: UpgradeStore.OfferData,
	ownedSlots: { string },
	cardWidth: number,
	compact: boolean,
	hoveredKey: string?,
	onHover: (string?) -> (),
	cards: { [string]: any }
): (string, Color3)
	for idx, card in ipairs(offer.cards) do
		local willReplace = UpgradeStore.needsSlotReplacement(card, ownedSlots)
		local accent = if typeof(card.color) == "Color3" then card.color else ui.GOLD_OLD
		local name = `UpgradeCard{idx}`
		cards[`Card_{idx}`] = React.createElement(UpgradeCard, {
			name = name,
			order = idx,
			width = cardWidth,
			compact = compact,
			accent = accent,
			frame = UpgradeStore.rarityColor(card),
			rarity = card.rarity,
			kind = card.kind :: string?,
			abilityId = card.abilityId,
			cardId = card.id,
			category = UpgradeStore.categoryLabel(card, willReplace),
			action = CARD_ACTIONS[idx],
			title = card.title,
			effect = card.effect,
			hovered = hoveredKey == name,
			onHover = onHover,
			onActivate = function()
				triggerCard(idx)
			end,
		})
	end
	local title = if offer.isStarter then Text.t("upgrades.starterTitle") else Text.t("upgrades.roomTitle")
	local accent = if offer.isStarter then ui.ARCANE_CYAN else ui.EMBER_CORE
	return title, accent
end

local function QueueChip(props: { order: number, pending: number })
	return React.createElement("Frame", {
		LayoutOrder = props.order,
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = ui.BLOOD,
		BorderSizePixel = 0,
	}, {
		Corner = React.createElement(ui.Round, { radius = 2 }),
		Edge = React.createElement(ui.Outline, { color = ui.GOLD_OLD, thickness = 1.2 }),
		Pad = React.createElement(ui.Pad, { left = 6, right = 6 }),
		Text = React.createElement("TextLabel", {
			Size = UDim2.fromOffset(0, 20),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = 14,
			TextColor3 = ui.TEXT,
			Text = `+{props.pending}`,
		}),
	})
end

-- The prompts of the cards on offer, beside the title.
local function CardKeys(props: { order: number, cardCount: number }): any
	if Scaled.useInput().mode == "touch" then
		return nil
	end
	local children: { [string]: any } = {
		Row = React.createElement("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, 3),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	for index = 1, math.min(props.cardCount, #CARD_ACTIONS) do
		children[`Card_{index}`] = React.createElement(ui.InputGlyph, {
			layoutOrder = index,
			action = CARD_ACTIONS[index],
			size = 16,
		})
	end
	return React.createElement("Frame", {
		LayoutOrder = props.order,
		Size = UDim2.fromOffset(0, 16),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
	}, children)
end

local function BackButton(props: { order: number, touch: boolean })
	return React.createElement("TextButton", {
		LayoutOrder = props.order,
		-- A finger gets a clear button taller than the header, as in `RerollButton`.
		Size = UDim2.fromOffset(BACK_CHIP_SIZE.X, if props.touch then ui.BUTTON_HEIGHT else BACK_CHIP_SIZE.Y),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = "",
		[React.Event.Activated] = UpgradeStore.cancelReplace,
	}, {
		Chip = React.createElement("TextLabel", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.fromOffset(BACK_CHIP_SIZE.X, BACK_CHIP_SIZE.Y),
			BackgroundColor3 = ui.STEEL,
			BorderSizePixel = 0,
			Font = ui.DISPLAY_FONT,
			TextSize = ui.labelSize(props.touch),
			TextColor3 = ui.TEXT,
			Text = Text.t("upgrades.back"),
		}, {
			Corner = React.createElement(ui.Round, { radius = 2 }),
			Stroke = React.createElement(ui.Outline, { color = ui.BRONZE, thickness = 1.2 }),
			Prompt = React.createElement(ui.InputGlyph, {
				action = "back",
				isGamepadOnly = true,
				size = 16,
				anchorPoint = Vector2.new(0, 0.5),
				position = UDim2.new(0, 4, 0.5, 0),
			}),
		}),
	})
end

local function UpgradeHeaderRow(props: {
	title: string,
	accent: Color3,
	compact: boolean,
	touch: boolean,
	pending: number,
	rerolls: number,
	canReroll: boolean,
	cardCount: number,
	replacing: boolean,
})
	local height = ui.upgradeBanner(props.compact, 0).header
	return React.createElement("Frame", {
		LayoutOrder = 1,
		Size = UDim2.fromOffset(0, height),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
	}, {
		TitlePlaque = React.createElement("Frame", {
			Size = UDim2.fromOffset(0, height),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = Color3.fromRGB(255, 255, 255),
			BackgroundTransparency = 0.04,
			BorderSizePixel = 0,
		}, {
			Corner = React.createElement(ui.Round, { radius = 2 }),
			Grad = React.createElement("UIGradient", { Rotation = 90, Color = BRONZE_BAR_GRADIENT }),
			Stroke = React.createElement(ui.Outline, { color = ui.BRONZE, thickness = 1.6 }),
			CapL = React.createElement("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0, -16, 0.5, 0),
				Size = UDim2.fromOffset(7, 7),
				Rotation = 45,
				BackgroundColor3 = ui.GOLD_OLD,
				BorderSizePixel = 0,
				ZIndex = 4,
			}),
			CapR = React.createElement("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(1, 16, 0.5, 0),
				Size = UDim2.fromOffset(7, 7),
				Rotation = 45,
				BackgroundColor3 = ui.GOLD_OLD,
				BorderSizePixel = 0,
				ZIndex = 4,
			}),
			Pad = React.createElement(ui.Pad, { left = 16, right = 16 }),
			Row = React.createElement("Frame", {
				Size = UDim2.fromOffset(0, height),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = 1,
			}, {
				RowLayout = React.createElement("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 8),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				Text = React.createElement("TextLabel", {
					LayoutOrder = 1,
					Size = UDim2.fromOffset(0, 26),
					AutomaticSize = Enum.AutomaticSize.X,
					BackgroundTransparency = 1,
					Font = ui.DISPLAY_FONT,
					TextSize = 14,
					TextColor3 = props.accent,
					TextStrokeColor3 = ui.INK,
					TextStrokeTransparency = 0.2,
					Text = props.title,
				}),
				Keys = React.createElement(CardKeys, { order = 2, cardCount = props.cardCount }),
				QueueChip = if props.pending > 0
					then React.createElement(QueueChip, { order = 3, pending = props.pending })
					else nil,
				Reroll = if props.canReroll
					then React.createElement(RerollButton, {
						order = 4,
						rerolls = props.rerolls,
						touch = props.touch,
						onActivate = triggerReroll,
					})
					else nil,
				CancelReplace = if props.replacing
					then React.createElement(BackButton, { order = 5, touch = props.touch })
					else nil,
			}),
		}),
	})
end

local function UpgradeChoice(props: { world: Instance }): any
	local player = Players.LocalPlayer
	local metrics = Scaled.useLayout()
	local runState = hooks.useAttribute(props.world, Attr.World.RunState)
	local wipeActive = hooks.useAttribute(props.world, Attr.World.WipeReviveActive) == true
	local offer = hooks.useAtom(UpgradeStore.offer)
	local pending = hooks.useAtom(UpgradeStore.pending)
	local rerolls = hooks.useAtom(UpgradeStore.rerolls)
	local canReroll = hooks.useAtom(UpgradeStore.canReroll)
	local replacingIndex = hooks.useAtom(UpgradeStore.replacingCardIndex)

	-- Subscribe to slot attributes so replace-mode labels always reflect the live build.
	local slot1 = hooks.useAttribute(player, Attr.Player.AbilitySlot1)
	local slot2 = hooks.useAttribute(player, Attr.Player.AbilitySlot2)
	local slot3 = hooks.useAttribute(player, Attr.Player.AbilitySlot3)
	local level1 = hooks.useAttribute(player, Attr.Player.AbilityLevel1)
	local level2 = hooks.useAttribute(player, Attr.Player.AbilityLevel2)
	local level3 = hooks.useAttribute(player, Attr.Player.AbilityLevel3)
	local hoveredKey, setHoveredKey = React.useState("")

	local activeOfferId = if offer then offer.offerId else nil
	React.useEffect(function()
		setHoveredKey("")
	end, { activeOfferId :: any, replacingIndex :: any })

	if wipeActive or (runState ~= "fighting" and runState ~= "transition") or not offer or #offer.cards == 0 then
		return nil
	end

	local stack = ui.upgradeBanner(metrics.compact, Layout.inset())
	local gap = if metrics.compact then 10 else 22
	local cardCount = if replacingIndex then Config.ABILITY_SLOTS else #offer.cards
	local layout = cardLayout(cardCount, gap, metrics.compact, metrics.room.X)
	local cardWidth = layout.width
	local rows = math.ceil(cardCount / layout.columns)

	local cards: { [string]: any } = {
		Grid = React.createElement("UIGridLayout", {
			CellSize = UDim2.fromOffset(cardWidth, stack.card),
			CellPadding = UDim2.fromOffset(gap, gap),
			FillDirectionMaxCells = layout.columns,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	local ownedSlots = {
		if type(slot1) == "string" then slot1 else "",
		if type(slot2) == "string" then slot2 else "",
		if type(slot3) == "string" then slot3 else "",
	}

	local function onHover(key: string?)
		setHoveredKey(key or "")
	end
	local activeHover: string? = if hoveredKey ~= "" then hoveredKey else nil

	local headerTitle, headerAccent
	if replacingIndex then
		headerTitle, headerAccent = buildReplaceCards(
			offer,
			replacingIndex,
			ownedSlots,
			{ level1, level2, level3 },
			cardWidth,
			metrics.compact,
			activeHover,
			onHover,
			cards
		)
	else
		headerTitle, headerAccent =
			buildOfferCards(offer, ownedSlots, cardWidth, metrics.compact, activeHover, onHover, cards)
	end

	return React.createElement(Scaled.Frame, nil, {
		Banner = React.createElement("Frame", {
			Name = "UpgradeBanner",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, layout.shift, 0, stack.top),
			Size = UDim2.fromOffset(0, 0),
			AutomaticSize = Enum.AutomaticSize.XY,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, {
			List = React.createElement("UIListLayout", {
				Padding = UDim.new(0, stack.gap),
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			HeaderRow = React.createElement(UpgradeHeaderRow, {
				title = headerTitle,
				accent = headerAccent,
				compact = metrics.compact,
				touch = metrics.touch,
				pending = pending,
				rerolls = rerolls,
				canReroll = canReroll,
				cardCount = cardCount,
				replacing = replacingIndex ~= nil,
			}),
			CardsRow = React.createElement("Frame", {
				LayoutOrder = 2,
				Size = UDim2.fromOffset(
					layout.columns * cardWidth + (layout.columns - 1) * gap,
					rows * stack.card + (rows - 1) * gap
				),
				BackgroundTransparency = 1,
			}, cards),
		}),
	})
end

-- Bound above CombatInput for the whole run. Each input passes through unless it has something to
-- do right now. The D-pad also steps the ability slots, so a gamepad waits out the initial 0.35 s
-- grace window and a mid-combat reflex press never picks a card; the number row is nothing else's.
local function bindHotkeys(world: Instance)
	local function bind(actionName: string, isAvailable: () -> boolean, act: () -> (), ...: Enum.KeyCode)
		ContextActionService:BindActionAtPriority(
			actionName,
			function(_, state: Enum.UserInputState, input: InputObject)
				if not isRunActive(world) or not isAvailable() or MenuFocus.takes(input) then
					return Enum.ContextActionResult.Pass
				end
				local isKey = input.UserInputType == Enum.UserInputType.Keyboard
				if not isKey and os.clock() - offerOpenedAt < OFFER_INPUT_GRACE_SECONDS then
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
			triggerCard(index)
		end, ...)
	end

	bindPick(1, Enum.KeyCode.One, Enum.KeyCode.DPadLeft)
	bindPick(2, Enum.KeyCode.Two, Enum.KeyCode.DPadUp)
	bindPick(3, Enum.KeyCode.Three, Enum.KeyCode.DPadRight)
	-- D-pad down is also "leave the replace view" below; `isCardShown(4)` is false in that view.
	bindPick(4, Enum.KeyCode.Four, Enum.KeyCode.DPadDown)
	bind("UpgradeReroll", UpgradeStore.canReroll, triggerReroll, Enum.KeyCode.C, Enum.KeyCode.ButtonR3)

	ContextActionService:BindActionAtPriority(
		"UpgradeCancelReplace",
		function(_, state: Enum.UserInputState, input: InputObject)
			if not isRunActive(world) or not UpgradeStore.replacingCardIndex() or MenuFocus.takes(input) then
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
		Enum.KeyCode.Escape,
		Enum.KeyCode.ButtonB,
		Enum.KeyCode.DPadDown
	)
end

-- The server says what each card does as messages; the store holds them as this player reads them.
local function readCards(cards: { any })
	for _, card in ipairs(cards) do
		card.title = Text.render(card.title)
		card.effect = Text.render(card.effect)
	end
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
			readCards(nextOffer.cards)
		end
		if nextId ~= lastOfferId then
			lastOfferId = nextId
			if nextId ~= nil then
				offerOpenedAt = os.clock()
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
	end, { displayOrder = 30 })
end

return screen
