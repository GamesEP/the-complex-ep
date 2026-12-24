--!strict
--[[
	Zero-pause top-center 1-of-3 UpgradeChoice banner (plans/gdd/ui.md, plans/roadmap.md VS-21),
	styled in Dark Fantasy Gothic: recessed antique-bronze sub-plaque underneath `SectorBar` and
	3 carved stone/iron reliquary cards (`UpgradeCard.luau`) with Q/E/F wax/rune/iron seals.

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

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local ui = require(Client.ui.theme.Widgets)

local UpgradeStore = require(script.Parent.Parent.stores.UpgradeStore)
local UpgradeCard = require(script.Parent.UpgradeCard)

local HOTKEY_PRIORITY = Enum.ContextActionPriority.High.Value + 50
local CARD_KEYS = { "Q", "E", "F" }
-- Brief grace delay when a brand-new offer opens so a mid-combat reflex press of E (Ability) or
-- F (Block) never picks card 2 or 3 accidentally. Clicking or tapping a card works immediately.
local OFFER_INPUT_GRACE_SECONDS = 0.35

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

local function buildReplaceCards(
	offer: UpgradeStore.OfferData,
	replacingIndex: number,
	ownedSlots: { string },
	slotLevels: { any },
	cardWidth: number,
	compact: boolean,
	touch: boolean,
	hoveredKey: string?,
	onHover: (string?) -> (),
	cards: { [string]: any }
): (string, Color3)
	local chosen = offer.cards[replacingIndex]
	local chosenAbility = if chosen and chosen.abilityId then Config.ABILITIES[chosen.abilityId] else nil
	local chosenName = if chosenAbility then chosenAbility.name elseif chosen then chosen.title else "Habilidad"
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
			touch = touch,
			accent = if ability and ability.color then ability.color else ui.STRIKE,
			kind = "replaceAbility",
			abilityId = abilityId,
			category = `RANURA {s}  ·  NV.{lv}`,
			keycap = CARD_KEYS[s] or tostring(s),
			title = if ability then ability.name else abilityId,
			effect = "Reemplazar esta habilidad",
			hovered = hoveredKey == name,
			onHover = onHover,
			onActivate = function()
				triggerCard(s)
			end,
		})
	end
	return `3/3 LLENAS — REEMPLAZAR PARA {string.upper(chosenName)}`, ui.BLOOD_BRIGHT
end

local function buildOfferCards(
	offer: UpgradeStore.OfferData,
	ownedSlots: { string },
	cardWidth: number,
	compact: boolean,
	touch: boolean,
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
			touch = touch,
			accent = accent,
			frame = UpgradeStore.rarityColor(card),
			rarity = card.rarity,
			kind = card.kind :: string?,
			abilityId = card.abilityId,
			cardId = card.id,
			category = UpgradeStore.categoryLabel(card, willReplace),
			keycap = CARD_KEYS[idx] or tostring(idx),
			title = card.title,
			effect = card.effect,
			hovered = hoveredKey == name,
			onHover = onHover,
			onActivate = function()
				triggerCard(idx)
			end,
		})
	end
	local title = if offer.isStarter then "ELIGE TU HABILIDAD INICIAL" else "MEJORA DE SALA — ELIGE 1"
	local accent = if offer.isStarter then ui.ARCANE_CYAN else ui.EMBER_CORE
	return title, accent
end

local function UpgradeHeaderRow(props: {
	title: string,
	accent: Color3,
	compact: boolean,
	touch: boolean,
	pending: number,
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
					TextSize = if props.compact then 12 else 14,
					TextColor3 = props.accent,
					TextStrokeColor3 = ui.INK,
					TextStrokeTransparency = 0.2,
					Text = if not props.touch then `{props.title}  [Q / E / F]` else props.title,
				}),
				QueueChip = if props.pending > 0
					then React.createElement("Frame", {
						LayoutOrder = 2,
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
							Font = ui.DISPLAY_FONT,
							TextSize = 11,
							TextColor3 = ui.GOLD_OLD,
							Text = `+{props.pending}`,
						}),
					})
					else nil,
				CancelReplace = if props.replacing
					then React.createElement("TextButton", {
						LayoutOrder = 3,
						Size = UDim2.fromOffset(66, 20),
						BackgroundColor3 = ui.STEEL,
						BorderSizePixel = 0,
						Font = ui.DISPLAY_FONT,
						TextSize = 11,
						TextColor3 = ui.TEXT,
						Text = "VOLVER",
						[React.Event.Activated] = function()
							UpgradeStore.cancelReplace()
						end,
					}, {
						Corner = React.createElement(ui.Round, { radius = 2 }),
						Stroke = React.createElement(ui.Outline, { color = ui.BRONZE, thickness = 1.2 }),
					})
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
	local maxRowWidth = math.min(if metrics.compact then 430 else 756, metrics.room.X - 2 * ui.MARGIN)
	local cardCount = if replacingIndex then Config.ABILITY_SLOTS else #offer.cards
	local cardWidth =
		math.max(math.floor((maxRowWidth - gap * math.max(cardCount - 1, 0)) / math.max(cardCount, 1)), 104)

	local cards: { [string]: any } = {
		List = React.createElement("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, gap),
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
			metrics.touch,
			activeHover,
			onHover,
			cards
		)
	else
		headerTitle, headerAccent =
			buildOfferCards(offer, ownedSlots, cardWidth, metrics.compact, metrics.touch, activeHover, onHover, cards)
	end

	return React.createElement(Scaled.Frame, nil, {
		Banner = React.createElement("Frame", {
			Name = "UpgradeBanner",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, stack.top),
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
				replacing = replacingIndex ~= nil,
			}),
			CardsRow = React.createElement("Frame", {
				LayoutOrder = 2,
				Size = UDim2.fromOffset(0, 0),
				AutomaticSize = Enum.AutomaticSize.XY,
				BackgroundTransparency = 1,
			}, cards),
		}),
	})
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
		if nextId ~= lastOfferId then
			lastOfferId = nextId
			if nextId ~= nil then
				offerOpenedAt = os.clock()
				SoundPlayer.play("uiOfferOpen")
			end
		end
		UpgradeStore.setServerState(nextOffer, if type(payload.pending) == "number" then payload.pending else 0)
	end)

	-- Bind PC Q / E / F and Gamepad DPad Left / Up / Right above CombatInput while an offer is
	-- open during an active run; passes through during the initial 0.35 s grace window so a
	-- mid-combat reflex press of E or F never picks a card accidentally.
	local function bindHotkey(actionName: string, index: number, ...: Enum.KeyCode)
		ContextActionService:BindActionAtPriority(actionName, function(_, state: Enum.UserInputState)
			if not isRunActive(world) or not UpgradeStore.hasOffer() then
				return Enum.ContextActionResult.Pass
			end
			if os.clock() - offerOpenedAt < OFFER_INPUT_GRACE_SECONDS then
				return Enum.ContextActionResult.Pass
			end
			if state ~= Enum.UserInputState.Begin then
				return Enum.ContextActionResult.Pass
			end
			triggerCard(index)
			return Enum.ContextActionResult.Sink
		end, false, HOTKEY_PRIORITY, ...)
	end

	bindHotkey("UpgradePick1", 1, Enum.KeyCode.Q, Enum.KeyCode.DPadLeft)
	bindHotkey("UpgradePick2", 2, Enum.KeyCode.E, Enum.KeyCode.DPadUp)
	bindHotkey("UpgradePick3", 3, Enum.KeyCode.F, Enum.KeyCode.DPadRight)

	ContextActionService:BindActionAtPriority("UpgradeCancelReplace", function(_, state: Enum.UserInputState)
		if not isRunActive(world) or not UpgradeStore.replacingCardIndex() then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			SoundPlayer.play("uiClick")
			UpgradeStore.cancelReplace()
		end
		return Enum.ContextActionResult.Sink
	end, false, HOTKEY_PRIORITY, Enum.KeyCode.Escape, Enum.KeyCode.ButtonB, Enum.KeyCode.DPadDown)

	return UI.mount("UpgradeChoice", function()
		return React.createElement(UpgradeChoice, { world = world })
	end, { displayOrder = 30 })
end

return screen
