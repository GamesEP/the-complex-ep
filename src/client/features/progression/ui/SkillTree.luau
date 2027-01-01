--!strict
--[[
	Where Cenizas are spent: the skill tree, the abilities for the run's pool and the run perks
	(plans/gdd/unlocks.md, roadmap RP-08), and the Hazañas, which are only read (RP-32). Built from
	ui-mockups/design/skill-tree.html with the `ui/kit` components (docs/ui-design-system.md,
	"Designing a screen"): what there is and its detail on a wide screen, one at a time on a compact one.

	Pressing an item only selects it; the window's primary button buys it, or is disabled beside the
	reason.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Flags = require(Shared.core.Flags)
local Remotes = require(Shared.core.Net.Remotes)
local Text = require(Shared.core.Text)
local Feats = require(Shared.features.progression.Feats)
local Progression = require(Shared.features.progression.Progression)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local Kit = require(Client.ui.kit)

local ProgressionStore = require(script.Parent.Parent.stores.ProgressionStore)
local BranchRail = require(script.Parent.BranchRail)
local CardPane = require(script.Parent.CardPane)
local DetailPane = require(script.Parent.DetailPane)
local Items = require(script.Parent.Items)
local Offer = require(script.Parent.Offer)
local TreePane = require(script.Parent.TreePane)

local Theme = Kit.Theme

local SETTLE_SECONDS = 0.2
-- Of a two-pane body, the share of what is for sale.
local GOODS_SHARE = 0.6
local PORTRAIT_BRANCH_COLUMNS = 3

local TABS: { Kit.Tab } = {}
for _, tab in ProgressionStore.TABS do
	table.insert(TABS, { id = tab, label = Text.t(`tree.tab.{tab}`) })
end
-- A phone held upright has no room for the longest name beside the shoulders' glyphs, which only a gamepad shows.
local PORTRAIT_TABS = table.clone(TABS)
for index, tab in TABS do
	if tab.id == "ability" then
		PORTRAIT_TABS[index] = { id = tab.id, label = Text.t("tree.tab.ability.short") }
	end
end

local PURCHASES_FLAG = Flags.attribute("PROGRESSION_PURCHASES")

local PLAYER_ATTRIBUTES = {
	PURCHASES_FLAG,
	Attr.Player.ProfileStatus,
	Attr.Player.Currency,
	Attr.Player.OwnedNodes,
	Attr.Player.OwnedAbilities,
	Attr.Player.OwnedPerks,
	Attr.Player.Feats,
	Attr.Player.FeatRevives,
}

-- nil until the profile is ready: an absent balance means "not known", never 0.
local function profileOf(values: { [string]: any }): Progression.Profile?
	local currency = values[Attr.Player.Currency]
	if values[Attr.Player.ProfileStatus] ~= "ready" or type(currency) ~= "number" then
		return nil
	end
	return Progression.profileFrom(
		currency,
		values[Attr.Player.OwnedNodes],
		values[Attr.Player.OwnedAbilities],
		values[Attr.Player.OwnedPerks]
	)
end

-- nil until the profile is ready, too.
local function featsOf(values: { [string]: any }): Feats.Saved?
	local revives = values[Attr.Player.FeatRevives]
	if values[Attr.Player.ProfileStatus] ~= "ready" or type(revives) ~= "number" then
		return nil
	end
	return { feats = Progression.decodeIds(values[Attr.Player.Feats]), featRevives = revives }
end

-- Read from the player and not from the last render, which may be older than the answer.
local function ownsNow(kind: Progression.PurchaseKind, id: string): boolean
	local values: { [string]: any } = {}
	for _, name in ipairs(PLAYER_ATTRIBUTES) do
		values[name] = Players.LocalPlayer:GetAttribute(name)
	end
	local profile = profileOf(values)
	return profile ~= nil and Progression.refusal(profile, kind, id) == "owned"
end

local function buy(item: Items.Item)
	if not ProgressionStore.beginPurchase(item.kind, item.id, os.clock()) then
		return
	end
	if item.kind == "node" then
		Remotes.BuyTreeNode:FireServer(item.id)
	elseif item.kind == "ability" then
		Remotes.BuyUnlockable:FireServer(item.id)
	else
		Remotes.BuyPerk:FireServer(item.id)
	end
end

-- Closes the screen when the body it was opened with dies or is replaced. The zone cannot see that:
-- it only knows where the character stands.
local function closeOnDeath(): () -> ()
	local player = Players.LocalPlayer
	local function close()
		ProgressionStore.setOpen(false)
	end
	local connections = { player.CharacterRemoving:Connect(close) }
	local humanoid = if player.Character then player.Character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid then
		table.insert(connections, humanoid.Died:Connect(close))
	end
	return function()
		for _, connection in ipairs(connections) do
			connection:Disconnect()
		end
	end
end

-- A window on its way out is still there to be pressed.
local function select(id: string, scroll: number)
	if ProgressionStore.open() then
		ProgressionStore.select(id, scroll)
	end
end

local function itemsOf(tab: ProgressionStore.Tab, branchId: string, profile: Progression.Profile?): { Items.Item }
	if tab == "tree" then
		return Items.ofBranch(branchId, profile)
	elseif tab == "ability" then
		return Items.ofAbilities(profile)
	elseif tab == "perk" then
		return Items.ofPerks(profile)
	end
	return {}
end

local function findItem(items: { Items.Item }, id: string?): Items.Item?
	for _, item in ipairs(items) do
		if item.id == id then
			return item
		end
	end
	return nil
end

-- What to say about a profile that is not there, and nil when it is.
local function notLoadedText(values: { [string]: any }, isLoaded: boolean, unsaved: string): string?
	if isLoaded then
		return nil
	end
	return Text.t(if values[Attr.Player.ProfileStatus] == "unsaved" then unsaved else "tree.loading")
end

local function branchOptions(profile: Progression.Profile?): { Kit.Tab }
	local options: { Kit.Tab } = {}
	for _, id in ProgressionStore.branchIds() do
		table.insert(options, {
			id = id,
			label = Text.t(`branch.{id}.name`),
			detail = Items.branchCount(id, profile),
		})
	end
	return options
end

local function isPortrait(metrics: Layout.Metrics): boolean
	return metrics.compact and metrics.room.X < metrics.room.Y
end

-- The tree's pane in design units, which its nodes are placed by: the window less all that is around it.
local function treeRoom(metrics: Layout.Metrics, beside: number, above: number): Vector2
	local plan = Kit.windowPlan(metrics, Layout.inset())
	local gap = Theme.SPACE.S
	local header = plan.header + gap + Theme.HAIRLINE + gap
	local tabs = plan.control + gap
	local width, height = plan.size.X - 2 * plan.pad, plan.size.Y - 2 * plan.pad - header - tabs - above
	if plan.isCompact then
		return Vector2.new(width - beside, height)
	end
	return Vector2.new((width - Theme.SPACE.L) * GOODS_SHARE, height - plan.control - gap)
end

type Body = {
	tab: ProgressionStore.Tab,
	branchId: string,
	profile: Progression.Profile?,
	items: { Items.Item },
	item: Items.Item?,
	-- Where the focus starts: what is selected, or was before going back.
	focusId: string?,
	focusRef: any,
	startAt: number,
	showsGoods: boolean,
	showsDetail: boolean,
}

-- What is for sale and its detail, under the branches on the tree's tab.
local function sellingBody(metrics: Layout.Metrics, body: Body): { [string]: any }
	local isCompact = metrics.compact
	local children: { [string]: any } = {}
	-- What the branches take from the tree: a rail at its left on a phone held sideways, lines over it on
	-- every other screen.
	local beside, above = 0, 0
	if body.tab == "tree" and body.showsGoods then
		local options = branchOptions(body.profile)
		if isCompact and not isPortrait(metrics) then
			beside = BranchRail.WIDTH + Theme.SPACE.S
			children.Branches = React.createElement(BranchRail.Rail, {
				branches = options,
				selected = body.branchId,
				height = treeRoom(metrics, beside, above).Y,
				onSelect = ProgressionStore.selectBranch,
			})
		else
			local columns = if isCompact then PORTRAIT_BRANCH_COLUMNS else #options
			above = math.ceil(#options / columns) * (Kit.buttonHeight(metrics.touch) + Theme.SPACE.S)
			children.Branches = React.createElement(Kit.Choices, {
				name = "Branches",
				options = options,
				selected = body.branchId,
				onSelect = ProgressionStore.selectBranch,
				columns = columns,
			})
		end
	end

	local gap = Theme.SPACE.L
	local position = UDim2.fromOffset(beside, above)
	local size = if isCompact
		then UDim2.new(1, -beside, 1, -above)
		else UDim2.new(GOODS_SHARE, -gap * GOODS_SHARE, 1, -above)
	if body.showsGoods and body.tab == "tree" then
		children.Tree = React.createElement(TreePane, {
			branchId = body.branchId,
			items = body.items,
			selected = if body.item then body.item.id else nil,
			focusId = body.focusId,
			focusRef = body.focusRef,
			position = position,
			size = size,
			startAt = body.startAt,
			room = treeRoom(metrics, beside, above),
			onSelect = select,
		})
	elseif body.showsGoods then
		-- One per tab, so each starts from its top.
		children[`Goods_{body.tab}`] = React.createElement(CardPane.Goods, {
			items = body.items,
			selected = if body.item then body.item.id else nil,
			focusId = body.focusId,
			focusRef = body.focusRef,
			startAt = body.startAt,
			size = size,
			onSelect = select,
		})
	end
	if body.showsDetail then
		local share = 1 - GOODS_SHARE
		children.Detail = React.createElement(DetailPane, {
			item = body.item,
			invite = Text.t(`tree.invite.{body.tab}`),
			balance = if body.profile then body.profile.currency else nil,
			position = if isCompact then nil else UDim2.new(GOODS_SHARE, gap * share, 0, above),
			size = if isCompact then UDim2.fromScale(1, 1) else UDim2.new(share, -gap * share, 1, -above),
		})
	end
	return children
end

-- Mounted only while the tree is open (`Kit.Station`).
local function TreeWindow(props: Kit.ScreenProps): any
	local metrics = Scaled.useLayout()
	local isGamepad = Scaled.useInput().mode == "gamepad"
	local tab: ProgressionStore.Tab = hooks.useAtom(ProgressionStore.tab) :: any
	local branchId = hooks.useAtom(ProgressionStore.branch)
	local selected = hooks.useAtom(ProgressionStore.selected)
	local pending = hooks.useAtom(ProgressionStore.pending)
	local failed = hooks.useAtom(ProgressionStore.failed)
	local bought = hooks.useAtom(ProgressionStore.bought)
	local values = hooks.useAttributes(Players.LocalPlayer, PLAYER_ATTRIBUTES)

	React.useEffect(closeOnDeath, {})

	-- Again on every change of what is owned, so a purchase that went through settles at once.
	React.useEffect(function(): (() -> ())?
		if not pending then
			return nil
		end
		local active = true
		task.spawn(function()
			while active and ProgressionStore.pending() == pending do
				ProgressionStore.settle(ownsNow, os.clock())
				task.wait(SETTLE_SECONDS)
			end
		end)
		return function()
			active = false
		end
	end, { pending :: any, values })

	local isCompact = metrics.compact
	local sells = tab ~= "feat"
	local profile = profileOf(values)
	local items = itemsOf(tab, branchId, profile)
	local item = findItem(items, selected)
	-- A compact screen shows one pane: what there is, then the detail of what was pressed.
	local isStep = isCompact and item ~= nil
	local showsDetail = sells and (not isCompact or isStep)
	local listRef = if isStep then nil else props.focusRef

	local children: { [string]: any }
	local isLoaded = profile ~= nil
	if sells then
		children = sellingBody(metrics, {
			tab = tab,
			branchId = branchId,
			profile = profile,
			items = items,
			item = item,
			focusId = selected or ProgressionStore.last(),
			focusRef = listRef,
			startAt = ProgressionStore.lastScroll(),
			showsGoods = not isStep,
			showsDetail = showsDetail,
		})
	else
		local saved = featsOf(values)
		isLoaded = saved ~= nil
		children = {
			Feats = React.createElement(CardPane.Feats, { items = Items.ofFeats(saved), focusRef = listRef }),
		}
	end

	local status = notLoadedText(values, isLoaded, "tree.unsaved")
	-- The first step of a compact screen has nothing to buy yet, so it keeps the room.
	local footer: Kit.Footer? = if showsDetail
		then Offer({
			item = item,
			standing = if item then ProgressionStore.standing(pending, failed, bought, item.kind, item.id) else "none",
			balance = if profile then profile.currency else 0,
			notLoaded = notLoadedText(values, profile ~= nil, "tree.unsavedBuy"),
			-- Not known yet is not switched off: the server decides either way.
			paused = values[PURCHASES_FLAG] == false,
			onBuy = buy,
		})
		else nil

	return React.createElement(Scaled.Frame, nil, {
		Window = React.createElement(Kit.Window, {
			name = "SkillTreePanel",
			title = Text.t("tree.title"),
			-- Said once: beside the button when that is why it is disabled.
			subtitle = if footer and footer.reason == status then nil else status,
			onClose = props.onClose,
			onBack = if isStep then ProgressionStore.deselect else nil,
			isCovered = props.isCovered,
			focusRef = props.focusRef,
			currency = React.createElement(Kit.Currency, {
				name = "Balance",
				amount = if profile then Text.number(profile.currency) else Items.WORDS.unknown,
				isOff = profile == nil,
			}),
			tabs = if isStep
				then nil
				else React.createElement(Kit.Tabs, {
					name = "SkillTree",
					tabs = if isGamepad and isPortrait(metrics) then PORTRAIT_TABS else TABS,
					selected = tab :: string,
					onSelect = ProgressionStore.selectTab :: any,
					isActive = not props.isCovered,
				}),
			footer = footer,
		}, children),
	})
end

local screen = {}

-- `onDismiss` is the close button and the gamepad's B. It has to end in
-- `ProgressionStore.setOpen(false)`. `isCovered` says whether the settings window is open over this
-- screen: the focus and the keys are then that window's.
function screen.start(deps: { onDismiss: () -> (), isCovered: () -> boolean }): UI.Screen
	return UI.mount("SkillTree", function()
		return React.createElement(Kit.Station, {
			name = "SkillTree",
			open = ProgressionStore.open,
			onClose = deps.onDismiss,
			isCovered = deps.isCovered,
			screen = TreeWindow,
		})
	end, { layer = "STATION" })
end

return screen
