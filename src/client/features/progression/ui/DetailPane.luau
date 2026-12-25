--!strict
-- The selected item and the one button that buys it, with the reason beside it when it cannot.
-- Hook-free: the root owns every hook.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Progression = require(Shared.features.progression.Progression)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local ui = require(Client.ui.theme.Widgets)

local ProgressionStore = require(script.Parent.Parent.stores.ProgressionStore)
local Items = require(script.Parent.Items)
local Parts = require(script.Parent.Parts)

local DetailPane = {}

local PAD = 12
local REASON_HEIGHT = 36
local EMBLEM = 48
-- Below this the emblem would push the price out of view; the list or the tree already shows it.
local EMBLEM_FROM_HEIGHT = 240

local INVITES = {
	tree = "Elige un nodo para ver qué hace y cuánto cuesta.",
	ability = "Elige una habilidad para ver qué hace y cuánto cuesta.",
	perk = "Elige una ventaja para ver qué hace y cuánto cuesta.",
} :: { [ProgressionStore.Tab]: string }

type Offer = { label: string, reason: string?, failed: boolean?, enabled: boolean }

-- What the button says and does. Owned comes first: an answer that arrives after the purchase was
-- given up still counts.
local function offerOf(
	item: Items.Item,
	standing: ProgressionStore.Standing,
	balance: number,
	notLoaded: string,
	paused: boolean
): Offer
	local buy = `COMPRAR · {Progression.formatAmount(item.cost)}`
	if item.state == "owned" then
		return { label = "ADQUIRIDO", enabled = false }
	elseif item.state == "free" then
		return { label = "LIBRE", reason = "Todos empiezan con esta habilidad.", enabled = false }
	elseif item.state == "unknown" then
		return { label = buy, reason = notLoaded, enabled = false }
	elseif standing == "busy" then
		return { label = "COMPRANDO…", enabled = false }
	elseif paused then
		return { label = buy, reason = "Las compras están en pausa por mantenimiento.", enabled = false }
	elseif item.state == "locked" then
		return {
			label = "BLOQUEADO",
			reason = `Requiere {table.concat(item.requires, " o ")}`,
			enabled = false,
		}
	elseif item.state == "poor" then
		local short = Progression.formatAmount(item.cost - balance)
		return { label = buy, reason = `Te faltan {short} {Config.CURRENCY_NAME}`, enabled = false }
	elseif standing == "waiting" then
		return { label = buy, reason = "Espera a que termine la otra compra.", enabled = false }
	elseif standing == "failed" then
		return {
			label = buy,
			reason = "La compra no se completó. Inténtalo de nuevo.",
			failed = true,
			enabled = true,
		}
	end
	return { label = buy, enabled = true }
end

local function buyButton(offer: Offer, height: number, owned: boolean, onBuy: () -> ())
	return React.createElement("TextButton", {
		Name = "BuyButton",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, height),
		BackgroundColor3 = if offer.enabled then ui.HAZARD else ui.STEEL,
		BorderSizePixel = 0,
		AutoButtonColor = offer.enabled,
		Font = ui.TITLE_FONT,
		TextSize = 16,
		TextColor3 = if offer.enabled then ui.INK elseif owned then ui.TEXT else ui.MUTED,
		Text = offer.label,
		ZIndex = 7,
		-- Always connected and always selectable: a gamepad that just bought keeps its focus here.
		[React.Event.Activated] = function()
			if offer.enabled then
				onBuy()
			end
		end,
	}, {
		Corner = React.createElement(ui.Round),
		Edge = React.createElement(ui.Outline, {
			color = if offer.enabled then ui.HAZARD elseif owned then ui.VITAL else ui.IRON_LIGHT,
		}),
	})
end

local function itemText(item: Items.Item, balance: number, showsEmblem: boolean, footer: number)
	local priced = item.state == "affordable" or item.state == "poor"
	return React.createElement("ScrollingFrame", {
		Size = UDim2.new(1, 0, 1, -footer),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Active = true,
		Selectable = false,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = ui.BRONZE,
		CanvasSize = UDim2.fromOffset(0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ZIndex = 6,
	}, {
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 4),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Emblem = if showsEmblem
			then React.createElement("Frame", {
				LayoutOrder = 1,
				Size = UDim2.new(1, 0, 0, EMBLEM + 4),
				BackgroundTransparency = 1,
				ZIndex = 6,
			}, {
				Seal = Parts.emblem({
					item = item,
					diameter = EMBLEM,
					-- Its rim is drawn outside its edge, where this pane would clip it.
					position = UDim2.new(0, EMBLEM / 2 + 2, 0.5, 0),
				}),
			})
			else nil,
		Title = Parts.label({
			text = item.title,
			font = ui.TITLE_FONT,
			textSize = 16,
			color = ui.GOLD_OLD,
			order = 2,
			grows = true,
		}),
		Effect = Parts.label({ text = item.effect, color = ui.PARCHMENT, order = 3, grows = true }),
		Price = if priced
			then Parts.label({
				text = `Cuesta {Progression.formatAmount(item.cost)} · Tienes {Progression.formatAmount(balance)}`,
				font = ui.MONO_FONT,
				color = ui.TEXT,
				order = 4,
				grows = true,
			})
			else nil,
	})
end

function DetailPane.Detail(
	props: {
		rect: Parts.Rect,
		sizes: Parts.Sizes,
		tab: ProgressionStore.Tab,
		item: Items.Item?,
		standing: ProgressionStore.Standing,
		balance: number,
		-- What to say while there is no profile to buy with; nil once there is one.
		notLoaded: string?,
		paused: boolean,
		onBuy: (Items.Item) -> (),
	}
)
	local item = props.item
	local children: { [string]: any } = {
		Corner = React.createElement(ui.Round),
		Edge = React.createElement(ui.Outline, { color = ui.IRON_DARK }),
		Pad = React.createElement(ui.Pad, { amount = PAD }),
	}
	if item then
		local offer = offerOf(item, props.standing, props.balance, props.notLoaded or "", props.paused)
		local button = props.sizes.button
		local footer = button + PAD + (if offer.reason then REASON_HEIGHT else 0)
		children.Text = itemText(item, props.balance, props.rect.height >= EMBLEM_FROM_HEIGHT, footer)
		children.Reason = if offer.reason
			then Parts.label({
				text = offer.reason,
				color = if offer.failed then ui.STRIKE else ui.PARCHMENT,
				outlined = offer.failed,
				anchorPoint = Vector2.new(0, 1),
				position = UDim2.new(0, 0, 1, -(button + 4)),
				size = UDim2.new(1, 0, 0, REASON_HEIGHT),
				alignY = Enum.TextYAlignment.Bottom,
				wrapped = true,
			})
			else nil
		children.Buy = buyButton(offer, button, item.state == "owned", function()
			props.onBuy(item)
		end)
	else
		children.Invite = Parts.label({
			text = props.notLoaded or INVITES[props.tab],
			color = ui.PARCHMENT,
			size = UDim2.fromScale(1, 1),
			alignX = Enum.TextXAlignment.Center,
			wrapped = true,
		})
	end
	return React.createElement("Frame", {
		Position = Parts.position(props.rect),
		Size = Parts.size(props.rect),
		BackgroundColor3 = ui.OBSIDIAN,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		ZIndex = 5,
	}, children)
end

return DetailPane
