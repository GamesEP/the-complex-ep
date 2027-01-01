--!strict
--[[
	The Sanctuary Armory, opened by interacting with `NorthWeaponRackW`. Built from
	ui-mockups/design/weapon-shop.html with the `ui/kit` components (docs/ui-design-system.md, "Designing
	a screen"): a list and a detail pane on a wide screen, one pane at a time on a compact one.

	Pressing a weapon only selects it; the window's primary button forges or equips the selection, or is
	disabled beside the reason.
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

local WeaponShopStore = require(script.Parent.Parent.stores.WeaponShopStore)
local WeaponDetail = require(script.Parent.WeaponDetail)
local WeaponEmblems = require(script.Parent.WeaponEmblems)

local Theme = Kit.Theme

local WINDOW_WIDTH = 960
local WINDOW_HEIGHT = 540
-- Of a two-pane body, the list's share.
local LIST_SHARE = 0.45
-- Room for `EN ARMERÍA` at the label size of the screen.
local TRAILING_WIDTH = 96
local TRAILING_WIDTH_LARGE = 112

local function footerOf(item: Config.WeaponItemDef?, offer: WeaponShopStore.Offer?, notice: string?): Kit.Footer
	if not item or not offer then
		return {
			primary = { text = Text.t("armory.forge"), isDisabled = true },
			reason = Text.t("armory.reason.none"),
		}
	end
	if offer.state == "equipped" then
		return {
			primary = { text = Text.t("armory.equipped"), isDisabled = true },
			-- What the press that just happened did, or why there is nothing left to press.
			reason = notice or Text.t("armory.reason.equipped"),
			reasonTone = if notice then Theme.VITAL else nil,
		}
	end
	local label = if offer.state == "equip"
		then Text.t("armory.equip")
		else Text.t("armory.forge.price", { n = Text.number(item.price) })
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
				WeaponShopStore.purchaseOrEquip(item)
			end,
		},
	}
end

type Shelf = {
	category: string,
	selectedId: string?,
	focusId: string?,
	coins: number,
	owned: { [string]: boolean },
	equipped: string?,
	focusRef: any,
	trailingWidth: number,
}

-- The rows of a category. The gamepad's focus starts on `focusId`, or else on the first.
local function weaponRows(shelf: Shelf): { any }
	local shown = {}
	local focused = 1
	for _, item in Config.WEAPON_SHOP_ITEMS do
		if shelf.category == "todas" or item.category == shelf.category then
			table.insert(shown, item)
			if item.id == shelf.focusId then
				focused = #shown
			end
		end
	end
	local rows = {}
	for order, item in shown do
		local offer = WeaponShopStore.offer(item, shelf.coins, shelf.owned, shelf.equipped)
		rows[order] = React.createElement(Kit.Row, {
			key = item.id,
			name = `WeaponItem_{item.id}`,
			id = item.id,
			title = Text.t(`weapon.{item.id}.name`),
			label = Text.t(`weapon.{item.id}.damage`),
			icon = React.createElement(Kit.Emblem, {
				parts = WeaponEmblems.parts(item.id),
				size = Theme.ICON.CHIP,
			}),
			trailing = WeaponDetail.ownedTag(offer) or React.createElement(Kit.Currency, {
				amount = Text.number(item.price),
				isShort = offer.state == "poor",
			}),
			trailingWidth = shelf.trailingWidth,
			isSelected = item.id == shelf.selectedId,
			onActivated = WeaponShopStore.select,
			layoutOrder = order,
			buttonRef = if order == focused then shelf.focusRef else nil,
		})
	end
	return rows
end

local TABS: { Kit.Tab } = {}

-- Mounted only while the armory is open (`Kit.Station`).
local function ArmoryWindow(props: Kit.ScreenProps): any
	local category = hooks.useAtom(WeaponShopStore.category)
	local coins = hooks.useAtom(WeaponShopStore.coins)
	local owned = hooks.useAtom(WeaponShopStore.owned)
	local equipped = hooks.useAtom(WeaponShopStore.equipped)
	local notice = hooks.useAtom(WeaponShopStore.notice)
	local selectedId = hooks.useAtom(WeaponShopStore.selected)
	local last = hooks.useAtom(WeaponShopStore.last)
	local metrics = Scaled.useLayout()
	local isCompact = metrics.compact

	local selected = WeaponShopStore.itemOf(selectedId)
	local offer = if selected then WeaponShopStore.offer(selected, coins, owned, equipped) else nil
	-- A compact screen shows one pane: the list, then the detail of what was pressed.
	local isStep = isCompact and selected ~= nil
	local showsList = not isStep
	local showsDetail = not isCompact or isStep

	local rows = weaponRows({
		category = category,
		selectedId = selectedId,
		focusId = selectedId or last,
		coins = coins,
		owned = owned,
		equipped = equipped,
		focusRef = if showsList then props.focusRef else nil,
		trailingWidth = if isCompact or metrics.touch then TRAILING_WIDTH_LARGE else TRAILING_WIDTH,
	})
	local gap = Theme.SPACE.L
	local listSize = if isCompact then UDim2.fromScale(1, 1) else UDim2.new(LIST_SHARE, -gap * LIST_SHARE, 1, 0)
	local detailSize = if isCompact
		then UDim2.fromScale(1, 1)
		else UDim2.new(1 - LIST_SHARE, -gap * (1 - LIST_SHARE), 1, 0)

	return React.createElement(Scaled.Frame, nil, {
		Window = React.createElement(Kit.Window, {
			name = "HubWeaponShopPanel",
			title = Text.t("armory.title"),
			width = WINDOW_WIDTH,
			height = WINDOW_HEIGHT,
			onClose = props.onClose,
			onBack = if isStep then WeaponShopStore.deselect else nil,
			isCovered = props.isCovered,
			focusRef = props.focusRef,
			currency = React.createElement(Kit.Currency, { name = "Balance", amount = Text.number(coins) }),
			tabs = if showsList
				then React.createElement(Kit.Tabs, {
					name = "HubWeaponShop",
					tabs = TABS,
					selected = category,
					onSelect = WeaponShopStore.selectCategory,
					isActive = not props.isCovered,
				})
				else nil,
			-- The list step of a compact screen has nothing to forge yet, so it keeps the room.
			footer = if showsDetail then footerOf(selected, offer, notice) else nil,
		}, {
			List = if showsList
				then React.createElement(Kit.List, {
					name = "ListPane",
					size = listSize,
					status = if #rows == 0 then { text = Text.t("armory.list.empty") } else nil,
				}, rows)
				else nil,
			Detail = if showsDetail
				then React.createElement(WeaponDetail.Pane, {
					item = selected,
					offer = offer,
					coins = coins,
					position = if isCompact then nil else UDim2.fromScale(1, 0) - UDim2.new(detailSize.X, UDim.new()),
					size = detailSize,
				})
				else nil,
		}),
	})
end

type Props = {
	-- Whether the settings window is open over this one.
	isCovered: (() -> boolean)?,
}

local function close()
	WeaponShopStore.setOpen(false)
end

local screen = {}

function screen.start(deps: Props?)
	workspace:WaitForChild("World")
	local props: Props = deps or {}
	table.clear(TABS)
	for _, entry in Config.WEAPON_SHOP_CATEGORIES do
		table.insert(TABS, { id = entry.id, label = Text.t(`weapon.category.{entry.id}`) })
	end
	return UI.mount("HubWeaponShopUi", function()
		return React.createElement(Kit.Station, {
			name = "HubWeaponShop",
			open = WeaponShopStore.open,
			onClose = close,
			isCovered = props.isCovered,
			screen = ArmoryWindow,
		})
	end, { layer = "STATION" })
end

return screen
