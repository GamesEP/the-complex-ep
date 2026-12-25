--!strict
--[[
	Medieval Armory UI (`HubWeaponShopUi`) opened by interacting with `NorthWeaponRackW`.
	Styled with the shared Gothic obsidian, antique-bronze, and gold-leaf palette.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local MenuFocus = require(Client.ui.MenuFocus)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local ui = require(Client.ui.theme.Widgets)

local WeaponShopStore = require(script.Parent.Parent.stores.WeaponShopStore)

local Gothic = ui.Gothic

local function WeaponItemCard(props: {
	item: Config.WeaponItemDef,
	owned: boolean,
	equipped: boolean,
	canAfford: boolean,
	compact: boolean,
	layoutOrder: number,
})
	local labelSize = Scaled.useLabelSize()
	local isTouch = Scaled.useLayout().touch
	local item = props.item
	local owned = props.owned
	local equipped = props.equipped
	local canBuy = not owned and props.canAfford

	local actionLabel = if equipped
		then Text.t("armory.equipped")
		elseif owned then Text.t("armory.equip")
		else Text.t("armory.forge")
	local subLabel = if equipped
		then Text.t("armory.inUse")
		elseif owned then Text.t("armory.stored")
		else Text.t("store.coins", { n = item.price })

	return React.createElement("Frame", {
		Name = `WeaponItem_{item.id}`,
		LayoutOrder = props.layoutOrder,
		Size = UDim2.new(1, 0, 0, if props.compact then 92 else 98),
		BackgroundColor3 = ui.OBSIDIAN,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		ZIndex = 6,
	}, {
		Corner = React.createElement(ui.Round, { radius = 2 }),
		Edge = React.createElement(ui.Outline, {
			color = if equipped then ui.GOLD_OLD elseif owned then ui.BRONZE else ui.IRON_LIGHT,
			thickness = 1.3,
		}),
		Pad = React.createElement(ui.Pad, { left = 12, right = 12, top = 8, bottom = 8 }),
		Info = React.createElement("Frame", {
			Size = UDim2.new(1, if props.compact then -116 else -134, 1, 0),
			BackgroundTransparency = 1,
			ZIndex = 7,
		}, {
			Stack = React.createElement("UIListLayout", {
				Padding = UDim.new(0, 3),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			HeaderRow = React.createElement("Frame", {
				LayoutOrder = 1,
				Size = UDim2.new(1, 0, 0, 20),
				BackgroundTransparency = 1,
				ZIndex = 7,
			}, {
				Row = React.createElement("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 8),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				Name = React.createElement("TextLabel", {
					LayoutOrder = 1,
					Size = UDim2.fromOffset(0, 20),
					AutomaticSize = Enum.AutomaticSize.X,
					BackgroundTransparency = 1,
					Font = ui.TITLE_FONT,
					TextSize = if props.compact then 14 else 15,
					TextColor3 = ui.GOLD_OLD,
					TextXAlignment = Enum.TextXAlignment.Left,
					Text = Text.t(`weapon.{item.id}.name`),
					ZIndex = 8,
				}),
				Badge = React.createElement("TextLabel", {
					LayoutOrder = 2,
					Size = UDim2.fromOffset(0, 18),
					AutomaticSize = Enum.AutomaticSize.X,
					BackgroundColor3 = ui.INK,
					BackgroundTransparency = 0.2,
					BorderSizePixel = 0,
					Font = ui.MONO_FONT,
					TextSize = labelSize,
					TextColor3 = ui.BRONZE,
					Text = ` {Text.t(`weapon.{item.id}.badge`)} `,
					ZIndex = 8,
				}, {
					Corner = React.createElement(ui.Round, { radius = 2 }),
					Edge = React.createElement(ui.Outline, { color = ui.BRONZE, thickness = 1 }),
				}),
			}),
			Stats = React.createElement("TextLabel", {
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 0, 16),
				BackgroundTransparency = 1,
				Font = ui.MONO_FONT,
				TextSize = labelSize,
				TextColor3 = ui.EMBER,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = Text.t(`weapon.{item.id}.damage`),
				ZIndex = 8,
			}),
			Desc = React.createElement("TextLabel", {
				LayoutOrder = 3,
				Size = UDim2.new(1, 0, 0, if props.compact then 34 else 36),
				BackgroundTransparency = 1,
				Font = ui.BODY_FONT,
				TextSize = labelSize,
				TextColor3 = ui.TEXT,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Top,
				Text = Text.t(`weapon.{item.id}.description`),
				ZIndex = 8,
			}),
		}),
		Action = React.createElement("Frame", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, 0, 0.5, 0),
			Size = UDim2.fromOffset(if props.compact then 106 else 122, if isTouch then 66 else 56),
			BackgroundTransparency = 1,
			ZIndex = 7,
		}, {
			Stack = React.createElement("UIListLayout", {
				Padding = UDim.new(0, 5),
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Price = React.createElement("TextLabel", {
				LayoutOrder = 1,
				Size = UDim2.new(1, 0, 0, 16),
				BackgroundTransparency = 1,
				Font = ui.MONO_FONT,
				TextSize = labelSize,
				TextColor3 = if equipped
					then ui.GOLD_OLD
					elseif owned then ui.BRONZE
					elseif canBuy then ui.GOLD_OLD
					else ui.BLOOD_BRIGHT,
				Text = subLabel,
				ZIndex = 8,
			}),
			BuyButton = React.createElement("TextButton", {
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 0, if isTouch then 44 else 30),
				BackgroundColor3 = if equipped
					then ui.INK
					elseif owned or canBuy then Color3.fromRGB(58, 44, 24)
					else ui.BLOOD,
				BackgroundTransparency = if equipped then 0.35 else 0.05,
				BorderSizePixel = 0,
				AutoButtonColor = false,
				Font = ui.TITLE_FONT,
				TextSize = 14,
				TextColor3 = if equipped then ui.BRONZE else ui.TEXT,
				Text = actionLabel,
				ZIndex = 8,
				[React.Event.Activated] = function()
					SoundPlayer.play("uiClick")
					WeaponShopStore.purchaseOrEquip(item)
				end,
			}, {
				Corner = React.createElement(ui.Round, { radius = 2 }),
				Edge = React.createElement(ui.Outline, {
					color = if equipped or canBuy then ui.GOLD_OLD else ui.BRONZE,
					thickness = 1.2,
				}),
			}),
		}),
	})
end

type Props = {
	-- Whether the settings window is open over this one.
	isCovered: (() -> boolean)?,
}

local function closeMenu()
	SoundPlayer.play("uiClick")
	WeaponShopStore.setOpen(false)
end

local function HubWeaponShopUi(props: Props): any
	local isOpen = hooks.useAtom(WeaponShopStore.open)
	local selectedCategory = hooks.useAtom(WeaponShopStore.category)
	local coins = hooks.useAtom(WeaponShopStore.coins)
	local owned = hooks.useAtom(WeaponShopStore.owned)
	local equipped = hooks.useAtom(WeaponShopStore.equipped)
	local notice = hooks.useAtom(WeaponShopStore.notice)
	local metrics = Scaled.useLayout()
	local firstTab = MenuFocus.use({
		name = "HubWeaponShop",
		open = WeaponShopStore.open,
		onClose = closeMenu,
		isCovered = props.isCovered,
	})

	if not isOpen then
		return nil
	end

	local compact = metrics.compact
	local panelW = math.min(metrics.room.X - 2 * ui.MARGIN, if compact then 520 else 680)
	local panelH = math.min(metrics.room.Y - Layout.inset() - 2 * ui.MARGIN, if compact then 430 else 500)
	local tabCount = math.max(#Config.WEAPON_SHOP_CATEGORIES, 1)
	local tabGap = 6
	local tabH = if metrics.touch then ui.BUTTON_HEIGHT else 28
	local labelSize = ui.labelSize(compact or metrics.touch)
	local catalogTop = tabH + (if notice then 86 else 66)

	local tabChildren: { [string]: any } = {
		Row = React.createElement("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, tabGap),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	for idx, cat in ipairs(Config.WEAPON_SHOP_CATEGORIES) do
		local active = selectedCategory == cat.id
		tabChildren[`Tab_{cat.id}`] = React.createElement("TextButton", {
			ref = if idx == 1 then firstTab else nil,
			LayoutOrder = idx,
			Size = UDim2.new(1 / tabCount, -math.ceil(tabGap * (tabCount - 1) / tabCount), 1, 0),
			BackgroundColor3 = if active then Color3.fromRGB(58, 44, 24) else ui.INK,
			BackgroundTransparency = 0.08,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Font = ui.MONO_FONT,
			TextSize = labelSize,
			TextColor3 = if active then ui.GOLD_OLD else ui.TEXT,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = Text.t(`weapon.category.{cat.id}`),
			ZIndex = 7,
			[React.Event.Activated] = function()
				SoundPlayer.play("uiClick")
				WeaponShopStore.selectCategory(cat.id)
			end,
		}, {
			Corner = React.createElement(ui.Round, { radius = 2 }),
			Edge = React.createElement(ui.Outline, {
				color = if active then ui.GOLD_OLD else ui.BRONZE,
				thickness = 1.2,
			}),
		})
	end

	local listChildren: { [string]: any } = {
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	local order = 0
	for _, item in ipairs(Config.WEAPON_SHOP_ITEMS) do
		if selectedCategory == "todas" or item.category == selectedCategory then
			order += 1
			listChildren[`Item_{item.id}`] = React.createElement(WeaponItemCard, {
				item = item,
				owned = owned[item.id] == true,
				equipped = equipped == item.id,
				canAfford = coins >= item.price,
				compact = compact,
				layoutOrder = order,
			})
		end
	end

	return React.createElement(Scaled.Frame, nil, {
		Panel = React.createElement("Frame", {
			Name = "HubWeaponShopPanel",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, math.floor(Layout.inset() * 0.5)),
			Size = UDim2.fromOffset(panelW, panelH),
			BackgroundTransparency = 1,
			Active = true,
		}, {
			Glow = React.createElement(Gothic.GlowAura, { color = ui.EMBER, transparency = 0.65, zIndex = 0 }),
			Surface = React.createElement(Gothic.StoneSurface, { innerRimColor = ui.GOLD_OLD, zIndex = 1 }),
			Edge = React.createElement(ui.Outline, { color = ui.GOLD_OLD, thickness = 2 }),
			Corners = React.createElement(Gothic.CornerSpikes, { size = 9, zIndex = 10 }),
			Content = React.createElement("Frame", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				ClipsDescendants = true,
				ZIndex = 5,
			}, {
				Pad = React.createElement(ui.Pad, { amount = 16 }),
				Header = React.createElement("Frame", {
					Size = UDim2.new(1, 0, 0, 34),
					BackgroundTransparency = 1,
					ZIndex = 6,
				}, {
					Title = React.createElement("TextLabel", {
						Size = UDim2.new(1, -186, 1, 0),
						BackgroundTransparency = 1,
						Font = ui.DISPLAY_FONT,
						TextSize = if compact then 15 else 18,
						TextColor3 = ui.GOLD_OLD,
						TextXAlignment = Enum.TextXAlignment.Left,
						TextTruncate = Enum.TextTruncate.AtEnd,
						Text = Text.t("armory.title"),
						ZIndex = 7,
					}),
					Purse = React.createElement("TextLabel", {
						AnchorPoint = Vector2.new(1, 0.5),
						Position = UDim2.new(1, if metrics.touch then -60 else -44, 0.5, 0),
						Size = UDim2.fromOffset(118, 28),
						BackgroundColor3 = ui.INK,
						BackgroundTransparency = 0.15,
						BorderSizePixel = 0,
						Font = ui.MONO_FONT,
						TextSize = labelSize,
						TextColor3 = ui.GOLD_OLD,
						Text = Text.t("store.coins", { n = coins }),
						ZIndex = 7,
					}, {
						Corner = React.createElement(ui.Round, { radius = 2 }),
						Edge = React.createElement(ui.Outline, { color = ui.BRONZE, thickness = 1.2 }),
					}),
					CloseButton = React.createElement("TextButton", {
						AnchorPoint = Vector2.new(1, 0.5),
						Position = UDim2.new(1, 0, 0.5, 0),
						Size = if metrics.touch then UDim2.fromOffset(52, 40) else UDim2.fromOffset(36, 30),
						BackgroundColor3 = ui.BLOOD,
						BackgroundTransparency = 0.08,
						BorderSizePixel = 0,
						AutoButtonColor = false,
						Font = ui.MONO_FONT,
						TextSize = 14,
						TextColor3 = ui.TEXT,
						Text = "X",
						ZIndex = 8,
						[React.Event.Activated] = closeMenu,
					}, {
						Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
						Edge = React.createElement(ui.Outline, { color = ui.BRONZE, thickness = 1.2 }),
					}),
				}),
				Subtitle = React.createElement("TextLabel", {
					Position = UDim2.fromOffset(0, 34),
					Size = UDim2.new(1, 0, 0, 18),
					BackgroundTransparency = 1,
					Font = ui.BODY_FONT,
					TextSize = labelSize,
					TextColor3 = ui.BRONZE,
					TextXAlignment = Enum.TextXAlignment.Left,
					Text = Text.t("armory.intro"),
					ZIndex = 7,
				}),
				Tabs = React.createElement("Frame", {
					Position = UDim2.fromOffset(0, 58),
					Size = UDim2.new(1, 0, 0, tabH),
					BackgroundTransparency = 1,
					ZIndex = 6,
				}, tabChildren),
				Notice = if notice
					then React.createElement("TextLabel", {
						Position = UDim2.fromOffset(0, 62 + tabH),
						Size = UDim2.new(1, 0, 0, 20),
						BackgroundTransparency = 1,
						Font = ui.BODY_FONT,
						TextSize = labelSize,
						TextColor3 = if notice.tone == "error"
							then ui.BLOOD_BRIGHT
							elseif notice.tone == "warn" then ui.EMBER
							else ui.GOLD_OLD,
						TextXAlignment = Enum.TextXAlignment.Left,
						Text = notice.text,
						ZIndex = 7,
					})
					else nil,
				Catalog = React.createElement("ScrollingFrame", {
					Position = UDim2.fromOffset(0, catalogTop),
					Size = UDim2.new(1, 0, 1, -catalogTop),
					BackgroundTransparency = 1,
					BorderSizePixel = 0,
					Active = true,
					ScrollBarThickness = 4,
					CanvasSize = UDim2.fromScale(0, 0),
					AutomaticCanvasSize = Enum.AutomaticSize.Y,
					ZIndex = 6,
				}, listChildren),
			}),
		}),
	})
end

local screen = {}

function screen.start(deps: Props?)
	workspace:WaitForChild("World")
	local props: Props = deps or {}
	return UI.mount("HubWeaponShopUi", function()
		return React.createElement(HubWeaponShopUi, props)
	end, { displayOrder = 49 })
end

return screen
