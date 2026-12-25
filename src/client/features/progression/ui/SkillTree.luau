--!strict
--[[
	Where Cenizas are spent: the skill tree, the abilities for the run's pool and the run perks
	(plans/gdd/unlocks.md, roadmap RP-08), and the Hazañas, which are only read (RP-32). A press on an item selects it; only the button of the
	detail pane buys. Every hook of the screen is in `SkillTree`; the panes are plain functions.
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Flags = require(Shared.core.Flags)
local Remotes = require(Shared.core.Net.Remotes)
local Feats = require(Shared.features.progression.Feats)
local Progression = require(Shared.features.progression.Progression)

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Charm = require(Packages.charm)
local React = require(Packages.react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local ui = require(Client.ui.theme.Widgets)

local ProgressionStore = require(script.Parent.Parent.stores.ProgressionStore)
local DetailPane = require(script.Parent.DetailPane)
local FeatPane = require(script.Parent.FeatPane)
local Items = require(script.Parent.Items)
local ListPane = require(script.Parent.ListPane)
local Parts = require(script.Parent.Parts)
local TreePane = require(script.Parent.TreePane)

local Gothic = ui.Gothic

local DISPLAY_ORDER = 49
local ACTION_PRIORITY = Enum.ContextActionPriority.High.Value + 55
local PULSE_SECONDS = 2.4
local SETTLE_SECONDS = 0.2
local CLOSE_VISUAL = 36
-- "HABILIDADES" at 14 units, with room around it.
local EQUAL_TABS_FROM = 120
local preferredInputChanged = UserInputService:GetPropertyChangedSignal("PreferredInput")

local TAB_LABELS = {
	tree = "ÁRBOL",
	ability = "HABILIDADES",
	perk = "VENTAJAS",
	feat = "HAZAÑAS",
} :: { [ProgressionStore.Tab]: string }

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
	SoundPlayer.play("uiClick")
	if item.kind == "node" then
		Remotes.BuyTreeNode:FireServer(item.id)
	elseif item.kind == "ability" then
		Remotes.BuyUnlockable:FireServer(item.id)
	else
		Remotes.BuyPerk:FireServer(item.id)
	end
end

local function click<T>(act: (T) -> ()): (T) -> ()
	return function(value: T)
		SoundPlayer.play("uiClick")
		act(value)
	end
end

local function stepTab(delta: number)
	SoundPlayer.play("uiClick")
	ProgressionStore.stepTab(delta)
end

-- Bound for as long as the screen is open, and unbound with it.
local function bindGamepad(onClose: () -> (), isCovered: () -> boolean): () -> ()
	local function bind(name: string, key: Enum.KeyCode, act: () -> ())
		ContextActionService:BindActionAtPriority(name, function(_, state: Enum.UserInputState)
			-- The unbinding comes a render after the store closes.
			if not ProgressionStore.open() then
				return Enum.ContextActionResult.Pass
			end
			if state == Enum.UserInputState.Begin and not isCovered() then
				act()
			end
			return Enum.ContextActionResult.Sink
		end, false, ACTION_PRIORITY, key)
	end
	bind("SkillTreePreviousTab", Enum.KeyCode.ButtonL1, function()
		stepTab(-1)
	end)
	bind("SkillTreeNextTab", Enum.KeyCode.ButtonR1, function()
		stepTab(1)
	end)
	bind("SkillTreeClose", Enum.KeyCode.ButtonB, onClose)
	return function()
		ContextActionService:UnbindAction("SkillTreePreviousTab")
		ContextActionService:UnbindAction("SkillTreeNextTab")
		ContextActionService:UnbindAction("SkillTreeClose")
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

local function closeButton(sizes: Parts.Sizes, onClose: () -> ())
	-- On touch the target reaches into the window's padding, so that it is a full one in a short
	-- header.
	local target = if sizes.touch then 60 else CLOSE_VISUAL
	local overhang = if sizes.touch then sizes.pad else 0
	return React.createElement("TextButton", {
		Name = "CloseButton",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, overhang, 0, if sizes.touch then -overhang else (Parts.HEADER_HEIGHT - target) / 2),
		Size = UDim2.fromOffset(target, target),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 7,
		[React.Event.Activated] = onClose,
	}, {
		Visual = React.createElement("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(CLOSE_VISUAL, CLOSE_VISUAL),
			BackgroundColor3 = ui.STEEL,
			BorderSizePixel = 0,
			Font = ui.MONO_FONT,
			TextSize = 14,
			TextColor3 = ui.TEXT,
			Text = "X",
			ZIndex = 8,
		}, {
			Corner = React.createElement(ui.Round),
			Edge = React.createElement(ui.Outline),
			Prompt = React.createElement(ui.InputGlyph, {
				action = "back",
				isGamepadOnly = true,
				size = 16,
				anchorPoint = Vector2.new(1, 1),
				position = UDim2.new(1, 4, 1, 4),
				zIndex = 9,
			}),
		}),
	})
end

local function header(sizes: Parts.Sizes, profile: Progression.Profile?, onClose: () -> ())
	local amount = if profile then Progression.formatAmount(profile.currency) else "—"
	return React.createElement("Frame", {
		Size = UDim2.new(1, 0, 0, Parts.HEADER_HEIGHT),
		BackgroundTransparency = 1,
		ZIndex = 6,
	}, {
		Row = React.createElement("Frame", {
			Size = UDim2.new(1, -(60 + Parts.TOUCH_GAP), 1, 0),
			BackgroundTransparency = 1,
			ZIndex = 6,
		}, {
			Title = Parts.label({
				text = "ÁRBOL DE CENIZAS",
				font = ui.DISPLAY_FONT,
				textSize = if sizes.compact then 24 else 28,
				color = ui.GOLD_OLD,
				size = UDim2.new(1, -176, 1, 0),
			}),
			Balance = Parts.label({
				text = `{amount} {string.upper(Config.CURRENCY_NAME)}`,
				font = ui.MONO_FONT,
				anchorPoint = Vector2.new(1, 0),
				position = UDim2.fromScale(1, 0),
				size = UDim2.new(0, 172, 1, 0),
				alignX = Enum.TextXAlignment.Right,
			}),
		}),
		Close = closeButton(sizes, onClose),
	})
end

-- Equal, unless the longest name would not fit: then each takes the room its own needs.
local function tabWidths(width: number): { number }
	local count = #ProgressionStore.TABS
	local room = width - Parts.TOUCH_GAP * (count - 1)
	local letters: { number } = {}
	local total = 0
	for index, tab in ipairs(ProgressionStore.TABS) do
		letters[index] = (utf8.len(TAB_LABELS[tab :: any]) or 0) + 2
		total += letters[index]
	end
	local widths: { number } = {}
	for index in ipairs(letters) do
		local share = if room / count >= EQUAL_TABS_FROM then 1 / count else letters[index] / total
		widths[index] = math.floor(room * share)
	end
	return widths
end

local function tabBar(sizes: Parts.Sizes, rect: Parts.Rect, current: ProgressionStore.Tab)
	local tabs = ProgressionStore.TABS
	local widths = tabWidths(rect.width)
	local children: { [string]: any } = {
		Row = React.createElement("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, Parts.TOUCH_GAP),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	for index, value in ipairs(tabs) do
		local tab: ProgressionStore.Tab = value :: any
		local active = tab == current
		children[`Tab_{tab}`] = React.createElement("TextButton", {
			LayoutOrder = index,
			Size = UDim2.fromOffset(widths[index], rect.height),
			BackgroundColor3 = if active then ui.BRONZE_DARK else ui.STEEL,
			BorderSizePixel = 0,
			Font = ui.TITLE_FONT,
			TextSize = if sizes.compact then 14 else 16,
			TextColor3 = if active then ui.TEXT else ui.PARCHMENT,
			Text = TAB_LABELS[tab],
			ZIndex = 6,
			[React.Event.Activated] = function()
				SoundPlayer.play("uiClick")
				ProgressionStore.selectTab(tab)
			end,
		}, {
			Corner = React.createElement(ui.Round),
			Edge = React.createElement(ui.Outline, { color = if active then ui.HAZARD else ui.BRONZE }),
			Marker = if active
				then React.createElement("Frame", {
					AnchorPoint = Vector2.new(0.5, 1),
					Position = UDim2.new(0.5, 0, 1, -2),
					Size = UDim2.new(1, -8, 0, 3),
					BackgroundColor3 = ui.HAZARD,
					BorderSizePixel = 0,
					ZIndex = 7,
				})
				else nil,
			Previous = if index == 1
				then React.createElement(ui.InputGlyph, {
					action = "tabPrevious",
					isGamepadOnly = true,
					size = 16,
					position = UDim2.fromOffset(-4, -4),
					zIndex = 8,
				})
				else nil,
			Next = if index == #tabs
				then React.createElement(ui.InputGlyph, {
					action = "tabNext",
					isGamepadOnly = true,
					size = 16,
					anchorPoint = Vector2.new(1, 0),
					position = UDim2.new(1, 4, 0, -4),
					zIndex = 8,
				})
				else nil,
		})
	end
	return React.createElement("Frame", {
		Position = Parts.position(rect),
		Size = Parts.size(rect),
		BackgroundTransparency = 1,
		ZIndex = 5,
	}, children)
end

local function windowFrame(window: Parts.Window, pad: number, inset: number, content: { [string]: any })
	content.Pad = React.createElement(ui.Pad, { amount = pad })
	return React.createElement("Frame", {
		Name = "SkillTreePanel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, math.floor(inset / 2)),
		Size = UDim2.fromOffset(window.width, window.height),
		BackgroundTransparency = 1,
		Active = true,
	}, {
		Surface = React.createElement(Gothic.StoneSurface, { zIndex = 1 }),
		Edge = React.createElement(ui.Outline, { color = ui.BRONZE }),
		Corners = React.createElement(Gothic.CornerSpikes, { size = 9, zIndex = 4 }),
		Content = React.createElement("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			ZIndex = 3,
		}, content),
	})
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

local function SkillTree(props: { onDismiss: () -> (), isCovered: () -> boolean }): any
	local metrics = Scaled.useLayout()
	local isOpen = hooks.useAtom(ProgressionStore.open)
	local tab: ProgressionStore.Tab = hooks.useAtom(ProgressionStore.tab) :: any
	local branchId = hooks.useAtom(ProgressionStore.branch)
	local selected = hooks.useAtom(ProgressionStore.selected)
	local pending = hooks.useAtom(ProgressionStore.pending)
	local failed = hooks.useAtom(ProgressionStore.failed)
	local values = hooks.useAttributes(Players.LocalPlayer, PLAYER_ATTRIBUTES)
	local pulse, setPulse = React.useBinding(0)
	local scroll, setScroll = React.useBinding(0)
	local firstItemRef = React.useRef(nil :: GuiObject?)

	local onDismiss, isCovered = props.onDismiss, props.isCovered
	local covered = hooks.useAtom(isCovered)
	local close = React.useCallback(function()
		SoundPlayer.play("uiClick")
		onDismiss()
	end, { onDismiss })

	React.useEffect(function(): (() -> ())?
		return if isOpen then bindGamepad(close, isCovered) else nil
	end, { isOpen :: any, close, isCovered })

	React.useEffect(function(): (() -> ())?
		return if isOpen then closeOnDeath() else nil
	end, { isOpen })

	local focusFirst = React.useCallback(function()
		-- `start` releases it when the store closes.
		if
			ProgressionStore.open()
			and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
			and not isCovered()
		then
			GuiService.SelectedObject = firstItemRef.current
		end
	end, { isCovered })

	React.useEffect(function()
		setScroll(0)
		focusFirst()
	end, { isOpen :: any, tab })

	-- It opened under the settings window, which has just closed.
	React.useEffect(function()
		if not GuiService.SelectedObject then
			focusFirst()
		end
	end, { covered })

	-- A gamepad picked up with the screen already open.
	hooks.useSignal(preferredInputChanged, focusFirst)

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

	hooks.useSignal(RunService.Heartbeat, function()
		if ProgressionStore.open() then
			setPulse(0.5 + 0.4 * math.sin(os.clock() * 2 * math.pi / PULSE_SECONDS))
		end
	end)

	if not isOpen then
		return nil
	end

	local inset = Layout.inset()
	local sizes = Parts.sizes(metrics)
	local window = Parts.window(metrics, sizes, inset, tab == "tree")
	local profile = profileOf(values)
	local items = itemsOf(tab, branchId, profile)
	local item = findItem(items, selected)
	local notLoaded: string? = nil
	if not profile then
		notLoaded = if values[Attr.Player.ProfileStatus] == "unsaved"
			then "No pudimos cargar tu progreso: no puedes comprar en esta sesión."
			else "Tu progreso aún no ha cargado."
	end
	local function onScroll(frame: ScrollingFrame)
		-- `CanvasPosition` is in pixels and the rows are in design units.
		setScroll(frame.CanvasPosition.Y / metrics.scale)
	end

	local content: { [string]: any } = {
		Header = header(sizes, profile, close),
		Tabs = tabBar(sizes, window.tabs, tab),
	}
	if tab == "feat" then
		local isUnsaved = values[Attr.Player.ProfileStatus] == "unsaved"
		local saved = featsOf(values)
		content.Feats = FeatPane.List({
			rect = window.whole,
			sizes = sizes,
			items = Items.ofFeats(saved),
			notLoaded = if saved
				then nil
				elseif isUnsaved then "No pudimos cargar tu progreso en esta sesión."
				else "Tu progreso aún no ha cargado.",
			scroll = scroll,
			onScroll = onScroll,
			firstItemRef = firstItemRef,
		})
	else
		content.Detail = DetailPane.Detail({
			rect = window.detail,
			sizes = sizes,
			tab = tab,
			item = item,
			standing = if item then ProgressionStore.standing(pending, failed, item.kind, item.id) else "none",
			balance = if profile then profile.currency else 0,
			notLoaded = notLoaded,
			-- Not known yet is not switched off: the server decides either way.
			paused = values[PURCHASES_FLAG] == false,
			onBuy = buy,
		})
	end
	if window.branches then
		content.Branches = TreePane.Branches({
			rect = window.branches,
			columns = window.branchColumns,
			sizes = sizes,
			branchId = branchId,
			profile = profile,
			onSelect = click(ProgressionStore.selectBranch),
		})
		content.Tree = TreePane.Tree({
			rect = window.items,
			sizes = sizes,
			branchId = branchId,
			items = items,
			selected = selected,
			pulse = pulse,
			scroll = scroll,
			onScroll = onScroll,
			firstItemRef = firstItemRef,
			onSelect = click(ProgressionStore.select),
		})
	elseif tab ~= "feat" then
		-- One list per tab, so each starts from its top.
		content[`List_{tab}`] = ListPane.List({
			rect = window.items,
			sizes = sizes,
			items = items,
			selected = selected,
			scroll = scroll,
			onScroll = onScroll,
			firstItemRef = firstItemRef,
			onSelect = click(ProgressionStore.select),
		})
	end

	return React.createElement(Scaled.Frame, nil, {
		Panel = windowFrame(window, sizes.pad, inset, content),
	})
end

local screen = {}

-- `onDismiss` is the close button and the gamepad's B. It has to end in
-- `ProgressionStore.setOpen(false)`. `isCovered` says whether the settings window is open over this
-- screen: the focus and the keys are then that window's.
function screen.start(deps: { onDismiss: () -> (), isCovered: () -> boolean }): UI.Screen
	local mounted = UI.mount("SkillTree", function()
		return React.createElement(SkillTree, { onDismiss = deps.onDismiss, isCovered = deps.isCovered })
	end, { displayOrder = DISPLAY_ORDER })

	-- However it closes, and before React takes the focused button away.
	Charm.subscribe(ProgressionStore.open, function(isOpen: boolean)
		local focused = GuiService.SelectedObject
		if not isOpen and focused and focused:IsDescendantOf(mounted.gui) then
			GuiService.SelectedObject = nil
		end
	end)
	return mounted
end

return screen
