--!strict
--[[
	The Sanctuary Merchant, opened from the Lobby's south shop zone. Built from
	ui-mockups/design/hub-shop.html with the `ui/kit` components (docs/ui-design-system.md, "Designing
	a screen"): a list and a detail pane on a wide screen, one pane at a time on a compact one.

	Pressing an item only selects it; the window's primary button buys the selection and carries the
	price, or is disabled beside the reason.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local UI = require(Client.ui.Mount)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local Kit = require(Client.ui.kit)

local ShopStore = require(script.Parent.Parent.stores.ShopStore)
local ShopDetail = require(script.Parent.ShopDetail)
local ShopEmblems = require(script.Parent.ShopEmblems)

local Theme = Kit.Theme

local WINDOW_WIDTH = 960
local WINDOW_HEIGHT = 540
-- Of a two-pane body, the list's share.
local LIST_SHARE = 0.45
-- Room for `ADQUIRIDO` at the label size of the screen.
local TRAILING_WIDTH = 96
local TRAILING_WIDTH_LARGE = 112

local function trailing(item: Config.ShopItemDef, offer: ShopStore.Offer): any
	if offer.state == "owned" then
		return React.createElement(Kit.Tag, { text = Text.t("store.owned"), tone = Theme.TEXT })
	end
	return React.createElement(Kit.Currency, {
		amount = Text.number(item.price),
		isShort = offer.state == "poor",
	})
end

local function footerOf(item: Config.ShopItemDef?, offer: ShopStore.Offer?, notice: string?): Kit.Footer
	if not item or not offer then
		return {
			primary = { text = Text.t("store.buy"), isDisabled = true },
			reason = Text.t("store.reason.none"),
		}
	end
	if offer.state == "owned" then
		return {
			primary = { text = Text.t("store.owned"), isDisabled = true },
			-- What the purchase that just happened did, or why there is nothing left to press.
			reason = notice or Text.t("store.reason.owned"),
			reasonTone = if notice then Theme.VITAL else nil,
		}
	end
	local label = Text.t("store.buy.price", { n = Text.number(item.price) })
	if offer.state == "poor" then
		return {
			primary = { text = label, isDisabled = true },
			reason = Text.t("store.reason.poor", { n = Text.number(offer.missing) }),
		}
	end
	return {
		primary = {
			text = label,
			onActivated = function()
				ShopStore.purchaseItem(item)
			end,
		},
	}
end

-- The rows of a category. The gamepad's focus starts on `focusId`, or else on the first.
local function itemRows(
	category: string,
	selectedId: string?,
	focusId: string?,
	coins: number,
	owned: any,
	focusRef: any,
	trailingWidth: number
): { any }
	local shown = {}
	local focused = 1
	for _, item in Config.SHOP_ITEMS do
		if category == "todas" or item.category == category then
			table.insert(shown, item)
			if item.id == focusId then
				focused = #shown
			end
		end
	end
	local rows = {}
	for order, item in shown do
		rows[order] = React.createElement(Kit.Row, {
			key = item.id,
			name = `ShopItem_{item.id}`,
			id = item.id,
			title = Text.t(`shop.{item.id}.name`),
			label = Text.t(`shop.{item.id}.badge`),
			icon = React.createElement(Kit.Emblem, {
				parts = ShopEmblems.parts(item.category),
				size = Theme.ICON.CHIP,
			}),
			trailing = trailing(item, ShopStore.offer(item, coins, owned)),
			trailingWidth = trailingWidth,
			isSelected = item.id == selectedId,
			onActivated = ShopStore.select,
			layoutOrder = order,
			buttonRef = if order == focused then focusRef else nil,
		})
	end
	return rows
end

local TABS: { Kit.Tab } = {}

-- Mounted only while the merchant is open (`Kit.Station`).
local function ShopWindow(props: Kit.ScreenProps): any
	local category = hooks.useAtom(ShopStore.category)
	local coins = hooks.useAtom(ShopStore.coins)
	local owned = hooks.useAtom(ShopStore.owned)
	local notice = hooks.useAtom(ShopStore.notice)
	local selectedId = hooks.useAtom(ShopStore.selected)
	local last = hooks.useAtom(ShopStore.last)
	local metrics = Scaled.useLayout()
	local isCompact = metrics.compact

	local selected = ShopStore.itemOf(selectedId)
	local offer = if selected then ShopStore.offer(selected, coins, owned) else nil
	-- A compact screen shows one pane: the list, then the detail of what was pressed.
	local isStep = isCompact and selected ~= nil
	local showsList = not isStep
	local showsDetail = not isCompact or isStep

	local rows = itemRows(
		category,
		selectedId,
		selectedId or last,
		coins,
		owned,
		if showsList then props.focusRef else nil,
		if isCompact or metrics.touch then TRAILING_WIDTH_LARGE else TRAILING_WIDTH
	)
	local gap = Theme.SPACE.L
	local listSize = if isCompact then UDim2.fromScale(1, 1) else UDim2.new(LIST_SHARE, -gap * LIST_SHARE, 1, 0)
	local detailSize = if isCompact
		then UDim2.fromScale(1, 1)
		else UDim2.new(1 - LIST_SHARE, -gap * (1 - LIST_SHARE), 1, 0)

	return React.createElement(Scaled.Frame, nil, {
		Window = React.createElement(Kit.Window, {
			name = "HubShopPanel",
			title = Text.t("store.title"),
			width = WINDOW_WIDTH,
			height = WINDOW_HEIGHT,
			onClose = props.onClose,
			onBack = if isStep then ShopStore.deselect else nil,
			isCovered = props.isCovered,
			focusRef = props.focusRef,
			currency = React.createElement(Kit.Currency, { name = "Balance", amount = Text.number(coins) }),
			tabs = if showsList
				then React.createElement(Kit.Tabs, {
					name = "HubShop",
					tabs = TABS,
					selected = category,
					onSelect = ShopStore.selectCategory,
					isActive = not props.isCovered,
				})
				else nil,
			-- The list step of a compact screen has nothing to buy yet, so it keeps the room.
			footer = if showsDetail then footerOf(selected, offer, notice) else nil,
		}, {
			List = if showsList
				then React.createElement(Kit.List, {
					name = "ListPane",
					size = listSize,
					status = if #rows == 0 then { text = Text.t("store.list.empty") } else nil,
				}, rows)
				else nil,
			Detail = if showsDetail
				then React.createElement(ShopDetail, {
					item = selected,
					isOwned = selected ~= nil and owned[selected.id] == true,
					coins = coins,
					position = if isCompact then nil else UDim2.fromScale(1, 0) - UDim2.new(detailSize.X, UDim.new()),
					size = detailSize,
				})
				else nil,
		}),
	})
end

type Props = {
	onDismiss: (() -> ())?,
	-- Whether the settings window is open over this one.
	isCovered: (() -> boolean)?,
}

local function close()
	ShopStore.setOpen(false)
end

local screen = {}

function screen.start(deps: Props?)
	workspace:WaitForChild("World")
	local props: Props = deps or {}
	table.clear(TABS)
	for _, entry in Config.SHOP_CATEGORIES do
		table.insert(TABS, { id = entry.id, label = Text.t(`shop.category.{entry.id}`) })
	end
	return UI.mount("HubShopUi", function()
		return React.createElement(Kit.Station, {
			name = "HubShop",
			open = ShopStore.open,
			onClose = props.onDismiss or close,
			isCovered = props.isCovered,
			screen = ShopWindow,
		})
	end, { layer = "STATION" })
end

return screen
