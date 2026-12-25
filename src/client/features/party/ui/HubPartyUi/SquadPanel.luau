--!strict
--[[
	Left/Top Hub squad panel redesigned in Dark Fantasy Gothic style (`docs/ui-design-system.md`):
	  - Wrought-iron thorny frame with top sculpted skull crest & winged corner finials
	  - Carved stone/weathered-oak squad slot rows with diamond end-caps
	  - Quenched-iron difficulty plates vs incandescent molten-bronze selected difficulty with fire glow
	  - Chained aged-bronze & iron Launch CTA with Gothic runes and fiery hover/click flare
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Difficulty = require(Shared.core.Difficulty)
local Remotes = require(Shared.core.Net.Remotes)
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local Scaled = require(Client.ui.DesignScale)
local ui = require(Client.ui.theme.Widgets)

local PartyStore = require(script.Parent.Parent.Parent.stores.PartyStore)
local ProtocolChoice = require(script.Parent.Parent.Parent.stores.ProtocolChoice)
local HubState = require(script.Parent.HubState)
local Iron = require(script.Parent.Iron)

local Gothic = ui.Gothic

type PlayerSnapshot = HubState.PlayerSnapshot
type HubViewState = HubState.HubViewState

local SLOT_GRADIENT = ColorSequence.new({
	ColorSequenceKeypoint.new(0, ui.STONE_SLOT_TOP),
	ColorSequenceKeypoint.new(0.5, ui.STONE_SLOT),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(20, 18, 22)),
})

local CTA_IDLE_GRADIENT = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(76, 52, 34)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(48, 34, 26)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(28, 20, 18)),
})

local CTA_HOT_GRADIENT = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(154, 82, 28)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(102, 46, 18)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(54, 22, 12)),
})

local LAUNCH_HEIGHT = 50
local LAUNCH_HEIGHT_COMPACT = 44
-- From this width of the panel on, a short window shows the squad two by two and not in a column.
local SLOT_GRID_WIDTH = 500
local PROTOCOLS_BUTTON_WIDTH = 150
local BLESSINGS_BUTTON_HEIGHT = 32
local SLOT_GRID_GAP = 12

type DiffButtonProps = {
	order: number,
	diffId: string,
	shortName: string,
	width: number,
	height: number,
	selected: boolean,
	isLeader: boolean,
	isLocked: boolean,
	compact: boolean,
	hovered: boolean,
	onHover: (string?) -> (),
}

local function DifficultyPlate(props: DiffButtonProps)
	local hoverId = `diff_{props.diffId}`
	local hot = props.selected or (props.hovered and props.isLeader and not props.isLocked)

	return React.createElement("Frame", {
		Name = `DiffWrap_{props.diffId}`,
		LayoutOrder = props.order,
		Size = UDim2.fromOffset(props.width, props.height),
		BackgroundTransparency = 1,
		ZIndex = if props.selected then 6 else 4,
	}, {
		FireAura = if props.selected
			then React.createElement(Gothic.GlowAura, {
				color = ui.EMBER,
				transparency = 0.18,
				spreadX = 24,
				spreadY = 20,
				zIndex = 3,
			})
			else nil,
		Btn = React.createElement("TextButton", {
			Name = `Diff_{props.diffId}`,
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			ZIndex = 5,
			[React.Event.MouseEnter] = function()
				props.onHover(hoverId)
			end,
			[React.Event.MouseLeave] = function()
				if props.hovered then
					props.onHover(nil)
				end
			end,
			[React.Event.Activated] = function()
				if props.isLeader and not props.isLocked then
					SoundPlayer.play("uiClick")
					Remotes.ChooseDifficulty:FireServer(props.diffId)
				end
			end,
		}, {
			Bg = React.createElement("Frame", {
				Size = UDim2.fromScale(1, 1),
				BackgroundColor3 = Color3.fromRGB(255, 255, 255),
				BackgroundTransparency = if not props.isLeader and not props.selected then 0.32 else 0.04,
				BorderSizePixel = 0,
				ZIndex = 4,
			}, {
				Corner = React.createElement(ui.Round, { radius = 2 }),
				Grad = React.createElement("UIGradient", {
					Rotation = 90,
					Color = if props.selected then Iron.MOLTEN else Iron.COLD,
				}),
			}),
			Edge = React.createElement(ui.Outline, {
				color = if props.selected then ui.EMBER_CORE elseif hot then ui.GOLD_OLD else ui.BRONZE_DARK,
				thickness = if props.selected then 2.4 else 1.4,
				transparency = if props.selected then 0 else 0.15,
			}),
			InnerRim = React.createElement("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.new(1, -5, 1, -5),
				BackgroundTransparency = 1,
				ZIndex = 6,
			}, {
				Stroke = React.createElement(ui.Outline, {
					color = if props.selected then ui.EMBER else ui.IRON_LIGHT,
					thickness = 1,
					transparency = if props.selected then 0.25 else 0.72,
				}),
			}),
			Label = React.createElement("TextLabel", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Font = ui.DISPLAY_FONT,
				TextSize = if props.compact then 14 else 15,
				TextColor3 = if props.selected then ui.EMBER_CORE elseif hot then ui.TEXT else ui.PARCHMENT,
				TextStrokeColor3 = ui.INK,
				TextStrokeTransparency = 0.2,
				Text = props.shortName,
				ZIndex = 7,
			}),
		}),
	})
end

type DifficultySelectorProps = {
	layoutOrder: number,
	panelWidth: number,
	touch: boolean,
	selectedDifficulty: string,
	isLeader: boolean,
	isLocked: boolean,
	compact: boolean,
	hoveredKey: string?,
	onHover: (string?) -> (),
}

local function DifficultySelector(props: DifficultySelectorProps)
	local buttons: { [string]: any } = {
		List = React.createElement("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, 7),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	local diffCount = math.max(#Config.DIFFICULTY_ORDER, 1)
	local padH = if props.compact then 28 else 36
	local diffBtnW = math.max(math.floor((props.panelWidth - padH - 7 * (diffCount - 1) - 6) / diffCount), 56)
	local diffBtnH = if props.touch then ui.BUTTON_HEIGHT elseif props.compact then 38 else 36
	for idx, diffId in ipairs(Config.DIFFICULTY_ORDER) do
		local d = Config.DIFFICULTIES[diffId]
		if d then
			buttons[diffId] = React.createElement(DifficultyPlate, {
				order = idx,
				diffId = diffId,
				shortName = Text.t(`difficulty.{diffId}.short`),
				width = diffBtnW,
				height = diffBtnH,
				selected = diffId == props.selectedDifficulty,
				isLeader = props.isLeader,
				isLocked = props.isLocked,
				compact = props.compact,
				hovered = props.hoveredKey == `diff_{diffId}`,
				onHover = props.onHover,
			})
		end
	end

	return React.createElement("Frame", {
		LayoutOrder = props.layoutOrder,
		Size = UDim2.new(1, 0, 0, diffBtnH + 4),
		BackgroundTransparency = 1,
		ZIndex = 5,
	}, buttons)
end

local function SquadSlotRow(props: {
	slotIdx: number,
	member: PlayerSnapshot?,
	localUserId: number,
	inParty: boolean,
	canKick: boolean,
	rowH: number,
})
	local labelSize = Scaled.useLabelSize()
	local member = props.member
	local isLeaderSlot = member ~= nil and (member.partyRole == "leader" or not props.inParty)

	return React.createElement("Frame", {
		LayoutOrder = props.slotIdx,
		Size = UDim2.new(1, 0, 0, props.rowH),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = if member then 0.04 else 0.18,
		BorderSizePixel = 0,
		ZIndex = 4,
	}, {
		Corner = React.createElement(ui.Round, { radius = 2 }),
		Grad = React.createElement("UIGradient", { Rotation = 90, Color = SLOT_GRADIENT }),
		Stroke = React.createElement(ui.Outline, {
			color = if isLeaderSlot then ui.BRONZE else ui.IRON_DARK,
			thickness = if member then 1.5 else 1.2,
			transparency = if member then 0.1 else 0.25,
		}),
		CapL = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, -14, 0.5, 0),
			Size = UDim2.fromOffset(5, 5),
			Rotation = 45,
			BackgroundColor3 = if isLeaderSlot then ui.GOLD_OLD else ui.IRON_LIGHT,
			BorderSizePixel = 0,
			ZIndex = 6,
		}),
		CapR = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, 12, 0.5, 0),
			Size = UDim2.fromOffset(5, 5),
			Rotation = 45,
			BackgroundColor3 = if isLeaderSlot then ui.GOLD_OLD else ui.IRON_LIGHT,
			BorderSizePixel = 0,
			ZIndex = 6,
		}),
		Pad = React.createElement(ui.Pad, { left = 20, right = 18 }),
		NameLabel = React.createElement("TextLabel", {
			Size = UDim2.new(1, -96, 1, 0),
			BackgroundTransparency = 1,
			Font = ui.BODY_FONT,
			TextSize = 14,
			TextColor3 = if member then ui.TEXT else ui.MUTED,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = if member
				then (if member.userId == props.localUserId
					then Text.t("hub.squad.you", { name = member.name })
					else member.name)
				else Text.t("hub.squad.free", { slot = props.slotIdx }),
			ZIndex = 5,
		}),
		RoleBadge = if member and not props.canKick
			then React.createElement("TextLabel", {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, 0, 0.5, 0),
				Size = UDim2.fromOffset(84, 20),
				BackgroundTransparency = 1,
				Font = ui.DISPLAY_FONT,
				TextSize = 14,
				TextColor3 = if isLeaderSlot then ui.GOLD_OLD else ui.ARCANE_CYAN,
				TextXAlignment = Enum.TextXAlignment.Right,
				Text = Text.t(
					if not props.inParty
						then "hub.squad.role.solo"
						elseif member.partyRole == "leader" then "hub.squad.role.leader"
						else "hub.squad.role.member"
				),
				ZIndex = 5,
			})
			else nil,
		KickBtn = if props.canKick and member
			then React.createElement("TextButton", {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, 0, 0.5, 0),
				Size = UDim2.fromOffset(88, if labelSize > 12 then 28 else 22),
				BackgroundColor3 = ui.BLOOD,
				BorderSizePixel = 0,
				Font = ui.TITLE_FONT,
				TextSize = labelSize,
				TextColor3 = ui.TEXT,
				Text = Text.t("hub.squad.kick"),
				ZIndex = 6,
				[React.Event.Activated] = function()
					SoundPlayer.play("uiClick")
					Remotes.KickMember:FireServer(member.userId)
				end,
			}, {
				Corner = React.createElement(ui.Round, { radius = 2 }),
				Edge = React.createElement(ui.Outline, { color = ui.GOLD_OLD, thickness = 1 }),
			})
			else nil,
	})
end

local function SquadSlotList(props: {
	layoutOrder: number,
	squadMembers: { PlayerSnapshot },
	localUserId: number,
	inParty: boolean,
	isLeader: boolean,
	isLocked: boolean,
	compact: boolean,
	isGrid: boolean,
})
	local rowH = if props.compact then 30 else 34
	local gap = if props.compact then 5 else 6
	local slots: { [string]: any } = {
		Stack = if props.isGrid
			then React.createElement("UIGridLayout", {
				-- The caps of each slot stick out of its sides.
				CellSize = UDim2.new(0.5, -SLOT_GRID_GAP / 2, 0, rowH),
				CellPadding = UDim2.fromOffset(SLOT_GRID_GAP, gap),
				FillDirectionMaxCells = 2,
				SortOrder = Enum.SortOrder.LayoutOrder,
			})
			else React.createElement("UIListLayout", {
				Padding = UDim.new(0, gap),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
	}
	for slotIdx = 1, Config.PARTY_MAX_PLAYERS do
		local member = props.squadMembers[slotIdx]
		local canKick = props.inParty
			and props.isLeader
			and not props.isLocked
			and member ~= nil
			and member.userId ~= props.localUserId
		slots[`Slot{slotIdx}`] = React.createElement(SquadSlotRow, {
			slotIdx = slotIdx,
			member = member,
			localUserId = props.localUserId,
			inParty = props.inParty,
			canKick = canKick,
			rowH = rowH,
		})
	end

	return React.createElement("Frame", {
		LayoutOrder = props.layoutOrder,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		ZIndex = 4,
	}, slots)
end

local function SquadHeaderRow(props: {
	layoutOrder: number,
	buttonHeight: number,
	view: HubViewState,
	hoveredKey: string?,
	onHover: (string?) -> (),
})
	local view = props.view
	local headerBtnH = props.buttonHeight

	return React.createElement("Frame", {
		LayoutOrder = props.layoutOrder,
		Size = UDim2.new(1, 0, 0, headerBtnH + 2),
		BackgroundTransparency = 1,
		ZIndex = 5,
	}, {
		Title = React.createElement("TextLabel", {
			Size = UDim2.new(0.6, 0, 1, 0),
			BackgroundTransparency = 1,
			Font = ui.DISPLAY_FONT,
			TextSize = 19,
			TextColor3 = ui.GOLD_OLD,
			TextStrokeColor3 = ui.INK,
			TextStrokeTransparency = 0.25,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = if view.inParty
				then Text.t("hub.squad.title", { n = #view.squadMembers, max = Config.PARTY_MAX_PLAYERS })
				else Text.t("hub.squad.title.solo"),
			ZIndex = 5,
		}),
		Controls = React.createElement("Frame", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, 0, 0.5, 0),
			Size = UDim2.new(0.4, 0, 1, 0),
			BackgroundTransparency = 1,
			ZIndex = 5,
		}, {
			Row = React.createElement("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 6),
			}),
			PrivacyBtn = if not view.inParty
				then React.createElement(Iron.SmallButton, {
					order = 1,
					hoverId = "hdr_create",
					width = 114,
					height = headerBtnH,
					text = Text.t("hub.squad.create"),
					rimColor = ui.BRONZE,
					textColor = ui.PARCHMENT,
					hovered = props.hoveredKey == "hdr_create",
					onHover = props.onHover,
					onActivated = function()
						if not view.isLocked then
							SoundPlayer.play("uiClick")
							Remotes.CreateParty:FireServer("open")
						end
					end,
				})
				elseif view.isLeader then React.createElement(Iron.SmallButton, {
					order = 1,
					hoverId = "hdr_privacy",
					width = 96,
					height = headerBtnH,
					text = Text.t(if view.myPrivacy == "open" then "hub.squad.open" else "hub.squad.private"),
					rimColor = if view.myPrivacy == "open" then ui.VITAL else ui.GOLD_OLD,
					textColor = if view.myPrivacy == "open" then ui.VITAL else ui.GOLD_OLD,
					hovered = props.hoveredKey == "hdr_privacy",
					onHover = props.onHover,
					onActivated = function()
						if not view.isLocked then
							SoundPlayer.play("uiClick")
							Remotes.SetPartyPrivacy:FireServer(if view.myPrivacy == "open" then "private" else "open")
						end
					end,
				})
				else nil,
			LeaveBtn = if view.inParty
				then React.createElement(Iron.SmallButton, {
					order = 2,
					hoverId = "hdr_leave",
					width = 72,
					height = headerBtnH,
					text = Text.t("hub.squad.leave"),
					rimColor = ui.BLOOD_BRIGHT,
					textColor = ui.BLOOD_BRIGHT,
					hovered = props.hoveredKey == "hdr_leave",
					onHover = props.onHover,
					onActivated = function()
						if not view.isLocked then
							SoundPlayer.play("uiClick")
							Remotes.LeaveParty:FireServer()
						end
					end,
				})
				else nil,
		}),
	})
end

-- Under the scroll and never in it: on a phone it was the last thing of a list nobody scrolls.
local function ChainedLaunchButton(props: {
	padX: number,
	padY: number,
	height: number,
	view: HubViewState,
	hovered: boolean,
	buttonRef: any,
	onHover: (string?) -> (),
	onLaunchFeedback: (() -> ())?,
})
	local view = props.view
	local active = view.isLeader and not view.isLocked
	local hot = active and props.hovered

	return React.createElement("Frame", {
		Name = "LaunchButtonFrame",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -props.padY),
		Size = UDim2.new(1, -2 * props.padX, 0, props.height),
		BackgroundTransparency = 1,
		ZIndex = 6,
	}, {
		Aura = if active
			then React.createElement(Gothic.GlowAura, {
				color = if hot then ui.EMBER_CORE else ui.EMBER,
				transparency = if hot then 0.16 else 0.44,
				spreadX = 28,
				spreadY = 22,
				zIndex = 3,
			})
			else nil,
		Btn = React.createElement("TextButton", {
			ref = props.buttonRef,
			Name = "HubStartRunButton",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			ZIndex = 5,
			[React.Event.MouseEnter] = function()
				props.onHover("launch_cta")
			end,
			[React.Event.MouseLeave] = function()
				if props.hovered then
					props.onHover(nil)
				end
			end,
			[React.Event.Activated] = function()
				if active then
					SoundPlayer.play("uiClick")
					if props.onLaunchFeedback then
						props.onLaunchFeedback()
					end
					PartyStore.setLaunching(true)
					Remotes.StartRun:FireServer()
				end
			end,
		}, {
			Bg = React.createElement("Frame", {
				Size = UDim2.fromScale(1, 1),
				BackgroundColor3 = Color3.fromRGB(255, 255, 255),
				BorderSizePixel = 0,
				ZIndex = 4,
			}, {
				Corner = React.createElement(ui.Round, { radius = 3 }),
				Grad = React.createElement("UIGradient", {
					Rotation = 90,
					Color = if hot then CTA_HOT_GRADIENT else CTA_IDLE_GRADIENT,
				}),
			}),
			Edge = React.createElement(ui.Outline, {
				color = if hot then ui.EMBER_CORE elseif active then ui.GOLD_OLD else ui.IRON_DARK,
				thickness = if hot then 2.5 else 2,
			}),
			Chains = React.createElement(Gothic.ChainFlanks, { hot = hot, zIndex = 6 }),
			Label = React.createElement("TextLabel", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Font = ui.DISPLAY_FONT,
				TextSize = 19,
				TextColor3 = if not active then ui.MUTED elseif hot then ui.EMBER_CORE else ui.TEXT,
				TextStrokeColor3 = ui.INK,
				TextStrokeTransparency = 0.2,
				Text = if view.isLocked
					then Text.t("hub.squad.launching")
					elseif not view.isLeader then Text.t("hub.squad.waiting")
					elseif view.inParty then Text.t("hub.squad.start", { n = #view.squadMembers })
					else Text.t("hub.squad.start.solo"),
				ZIndex = 8,
			}),
			Prompt = if active
				then React.createElement(ui.InputGlyph, {
					action = "confirm",
					size = 20,
					-- On the corner: between the label and the chain there is no room in a narrow window.
					anchorPoint = Vector2.new(1, 1),
					position = UDim2.new(1, 4, 1, 4),
					zIndex = 8,
				})
				else nil,
		}),
	})
end

-- `onProtocols` opens the protocols beside the squad; without it they are a tab of their own.
local function DifficultyHeader(props: {
	layoutOrder: number,
	protocols: ProtocolChoice.View,
	touch: boolean,
	hoveredKey: string?,
	onHover: (string?) -> (),
	onProtocols: (() -> ())?,
})
	local labelSize = Scaled.useLabelSize()
	local onProtocols = props.onProtocols
	local inUse = props.protocols.count > 0
	local buttonHeight = if props.touch then 40 else 28
	return React.createElement("Frame", {
		LayoutOrder = props.layoutOrder,
		Size = UDim2.new(1, 0, 0, if onProtocols then buttonHeight else 18),
		BackgroundTransparency = 1,
		ZIndex = 5,
	}, {
		Text = React.createElement("TextLabel", {
			Size = UDim2.new(1, if onProtocols then -(PROTOCOLS_BUTTON_WIDTH + 8) else 0, 1, 0),
			BackgroundTransparency = 1,
			Font = ui.TITLE_FONT,
			TextSize = labelSize,
			TextColor3 = ui.MUTED,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = Text.t("hub.squad.difficulty", {
				floors = Config.FLOORS_PER_RUN,
				rooms = Config.FLOORS_PER_RUN * Config.ROOMS_PER_FLOOR,
			}),
			ZIndex = 5,
		}),
		Protocols = if onProtocols
			then React.createElement("Frame", {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.new(0, PROTOCOLS_BUTTON_WIDTH, 1, 0),
				BackgroundTransparency = 1,
				ZIndex = 5,
			}, {
				Button = React.createElement(Iron.SmallButton, {
					order = 1,
					hoverId = "squad_protocols",
					width = PROTOCOLS_BUTTON_WIDTH,
					height = buttonHeight,
					text = if inUse
						then Text.t("hub.squad.protocols", { bonus = props.protocols.bonus })
						else Text.t("hub.tab.protocols"),
					rimColor = if inUse then ui.EMBER_CORE else ui.BRONZE,
					textColor = if inUse then ui.EMBER_CORE else ui.PARCHMENT,
					hovered = props.hoveredKey == "squad_protocols",
					onHover = props.onHover,
					onActivated = onProtocols,
				}),
			})
			else nil,
	})
end

-- Opens the blessings beside the squad, and says which ones the run would have.
local function blessingsButton(props: SquadPanelProps, padX: number, onBlessings: () -> ())
	local inUse = props.blessings ~= ""
	local height = if props.touch then 40 else BLESSINGS_BUTTON_HEIGHT
	return React.createElement("Frame", {
		LayoutOrder = 6,
		Size = UDim2.new(1, 0, 0, height),
		BackgroundTransparency = 1,
		ZIndex = 5,
	}, {
		Button = React.createElement(Iron.SmallButton, {
			order = 1,
			hoverId = "squad_blessings",
			width = props.width - 2 * padX,
			height = height,
			text = if inUse
				then Text.t("hub.squad.blessings", { names = props.blessings })
				else Text.t("hub.tab.blessings"),
			rimColor = if inUse then ui.EMBER_CORE else ui.BRONZE,
			textColor = if inUse then ui.EMBER_CORE else ui.PARCHMENT,
			hovered = props.hoveredKey == "squad_blessings",
			onHover = props.onHover,
			onActivated = onBlessings,
		}),
	})
end

local function difficultySummary(layoutOrder: number, difficulty: string, labelSize: number)
	return React.createElement("TextLabel", {
		LayoutOrder = layoutOrder,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Font = ui.BODY_FONT,
		TextSize = labelSize,
		TextColor3 = ui.PARCHMENT,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Text = Difficulty.summary(difficulty),
		ZIndex = 5,
	})
end

export type SquadPanelProps = {
	width: number,
	compact: boolean,
	touch: boolean,
	localUserId: number,
	view: HubViewState,
	protocols: ProtocolChoice.View,
	launchRef: any,
	hoveredKey: string?,
	onHover: (string?) -> (),
	onProtocols: (() -> ())?,
	-- The blessings of the next run, "" with none, and what opens them where they are not a tab.
	blessings: string,
	onBlessings: (() -> ())?,
	onLaunchFeedback: (() -> ())?,
}

local function SquadPanel(props: SquadPanelProps)
	local labelSize = Scaled.useLabelSize()
	local view = props.view
	local padX = if props.compact then 12 else 14
	local padY = if props.compact then 8 else 12
	local launchHeight = if props.compact then LAUNCH_HEIGHT_COMPACT else LAUNCH_HEIGHT

	return React.createElement("Frame", {
		Name = "SquadPanel",
		LayoutOrder = 1,
		Size = UDim2.new(0, props.width, 1, 0),
		BackgroundColor3 = ui.OBSIDIAN,
		BackgroundTransparency = 0.42,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = 3,
	}, {
		Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
		Edge = React.createElement(ui.Outline, { color = ui.IRON_DARK, thickness = 1.4 }),
		Body = React.createElement("ScrollingFrame", {
			Size = UDim2.new(1, 0, 1, -(launchHeight + padY)),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Active = true,
			-- Otherwise a gamepad stops on it on the way to its buttons.
			Selectable = false,
			ScrollBarThickness = 4,
			ScrollBarImageColor3 = ui.BRONZE,
			CanvasSize = UDim2.fromScale(0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ZIndex = 4,
		}, {
			Pad = React.createElement(ui.Pad, {
				top = padY,
				bottom = padY,
				left = padX,
				right = padX,
			}),
			Stack = React.createElement("UIListLayout", {
				Padding = UDim.new(0, if props.compact then 6 else 10),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			HeaderRow = React.createElement(SquadHeaderRow, {
				layoutOrder = 1,
				buttonHeight = if props.touch then 40 elseif props.compact then 30 else 28,
				view = view,
				hoveredKey = props.hoveredKey,
				onHover = props.onHover,
			}),
			SquadList = React.createElement(SquadSlotList, {
				layoutOrder = 2,
				squadMembers = view.squadMembers,
				localUserId = props.localUserId,
				inParty = view.inParty,
				isLeader = view.isLeader,
				isLocked = view.isLocked,
				compact = props.compact,
				isGrid = props.compact and props.width >= SLOT_GRID_WIDTH,
			}),
			DiffHeader = React.createElement(DifficultyHeader, {
				layoutOrder = 3,
				protocols = props.protocols,
				touch = props.touch,
				hoveredKey = props.hoveredKey,
				onHover = props.onHover,
				onProtocols = props.onProtocols,
			}),
			DiffRow = React.createElement(DifficultySelector, {
				layoutOrder = 4,
				panelWidth = props.width,
				touch = props.touch,
				selectedDifficulty = view.myDifficulty,
				isLeader = view.isLeader,
				isLocked = view.isLocked,
				compact = props.compact,
				hoveredKey = props.hoveredKey,
				onHover = props.onHover,
			}),
			DiffDesc = difficultySummary(5, view.myDifficulty, labelSize),
			Blessings = if props.onBlessings then blessingsButton(props, padX, props.onBlessings) else nil,
		}),
		LaunchButton = React.createElement(ChainedLaunchButton, {
			padX = padX,
			padY = padY,
			height = launchHeight,
			view = view,
			hovered = props.hoveredKey == "launch_cta",
			buttonRef = props.launchRef,
			onHover = props.onHover,
			onLaunchFeedback = props.onLaunchFeedback,
		}),
	})
end

return SquadPanel
