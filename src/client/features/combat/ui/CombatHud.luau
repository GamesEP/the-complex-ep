--[[
	The fight's HUD under the Hazard Arc design system (docs/ui-design-system.md):
	- Top-left: sharp architectural Vitals plate + active timed drop buff chips with live countdowns.
	- Top-center: Sector Hazard wave/hostiles pill (enemy Grabber / Paso Fantasma telegraphs appear
	  diegetically as overhead `!` triangles rather than invasive text banners).
	- Bottom-center: urgent Heavy Charge, Stun, and Grab Escape progress plates (same zone reserved
	  for future Boss HP bars so nothing collides with top-center UpgradeChoice banners).
	- Bottom-right: machined circular Hazard Arc actuators for Attack, Dash, Block and the 3
	  switchable ability slots of the player's class (docs/classes.md) — read-only +
	  click-to-select on PC/console, one-tap interactive touch buttons wrapping Roblox's jump
	  corner on mobile. No class chosen yet means no ability actuators.

	Everything it shows is replicated state the server owns — health and cooldowns as attributes
	on the player, the wave as attributes on the World folder — plus client-owned active slot
	selection from `AbilityStore`. Values that move every frame are bindings, never state
	(docs/ui-architecture.md).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Drops = require(Shared.features.drops.Drops)
local Melee = require(Shared.features.combat.Melee)
local Difficulty = require(Shared.features.enemies.Difficulty)
local UpgradePool = require(Shared.features.upgrades.UpgradePool)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local ui = require(Client.ui.theme.Widgets)

local AbilityStore = require(script.Parent.Parent.stores.AbilityStore)
local CombatInput = require(script.Parent.Parent.CombatInput)
local AbilityEmblems = require(script.Parent.AbilityEmblems)

type TimerBinding = {
	charge: any,
	setCharge: (number) -> (),
	remain: any,
	setRemain: (number) -> (),
}

type BuffSpec = {
	key: string,
	attribute: string,
	duration: number,
	order: number,
	color: Color3,
	text: string,
}

type AbilitySlotSpec = {
	slot: number,
	name: string,
	defaultKind: string,
	fallbackColor: Color3,
	touchAction: () -> (),
	desktopPos: UDim2,
	touchPos: (number) -> UDim2,
}

local ROOM_ATTRIBUTES = {
	"Floor",
	"Room",
	"RoomCount",
	"RoomName",
	"RunState",
	"DoorOpen",
	"Wave",
	"WaveCount",
	"EnemiesLeft",
	"RoomState",
	"Difficulty",
	"BossName",
	"BossHealth",
	"BossMaxHealth",
	"BossPhase",
	"ServerMode",
	"WipeReviveActive",
}

local BUFF_SPECS: { BuffSpec } = {
	{
		key = "DamageBuff",
		attribute = "DamageBuffUntil",
		duration = Config.BUFF_DAMAGE_DURATION,
		order = 3,
		color = ui.BUFF_DAMAGE,
		text = `DAÑO +{math.round((Config.BUFF_DAMAGE_MULTIPLIER - 1) * 100)}%`,
	},
	{
		key = "SpeedBuff",
		attribute = "SpeedBuffUntil",
		duration = Config.BUFF_SPEED_DURATION,
		order = 3,
		color = ui.BUFF_SPEED,
		text = `VEL +{math.round((Config.BUFF_SPEED_MULTIPLIER - 1) * 100)}% · 2x`,
	},
	{
		key = "DefenseBuff",
		attribute = "DefenseBuffUntil",
		duration = Config.BUFF_DEFENSE_DURATION,
		order = 4,
		color = ui.BUFF_DEFENSE,
		text = `DEF +{math.round(Config.BUFF_DEFENSE_REDUCTION * 100)}%`,
	},
	{
		key = "BulwarkBuff",
		attribute = "BulwarkUntil",
		duration = Config.BULWARK_DURATION,
		order = 5,
		color = Color3.fromRGB(115, 190, 255),
		text = `CORAZA -{math.round(Config.BULWARK_REDUCTION * 100)}%`,
	},
	{
		key = "ProtectBuff",
		attribute = "ProtectBuffUntil",
		duration = Config.PROTECT_BUFF_DURATION,
		order = 6,
		color = Color3.fromRGB(90, 205, 255),
		text = `BARRERA +{math.round(Config.PROTECT_BUFF_REDUCTION * 100)}%`,
	},
}

local ABILITY_SLOT_SPECS: { AbilitySlotSpec } = {
	{
		slot = 1,
		name = "SpinAbility",
		defaultKind = "spin",
		fallbackColor = ui.ABILITY_1,
		touchAction = CombatInput.spin,
		desktopPos = UDim2.new(1, -124, 1, -76),
		touchPos = function(clear: number)
			return UDim2.new(1, -(clear + 26), 1, -74)
		end,
	},
	{
		slot = 2,
		name = "StingerAbility",
		defaultKind = "stinger",
		fallbackColor = ui.BUFF_DAMAGE,
		touchAction = CombatInput.stinger,
		desktopPos = UDim2.new(1, -72, 1, -116),
		touchPos = function(clear: number)
			return UDim2.new(1, -(clear - 30), 1, -(clear + 14))
		end,
	},
	{
		slot = 3,
		name = "OverDriveAbility",
		defaultKind = "overdrive",
		fallbackColor = ui.ABILITY_3,
		touchAction = CombatInput.overDrive,
		desktopPos = UDim2.new(1, -10, 1, -92),
		touchPos = function(clear: number)
			return UDim2.new(1, -10, 1, -(clear + 90))
		end,
	},
}

-- 0 just used, 1 ready, from a ready-at time in server seconds and the cooldown's length.
local function charge(readyAt: any, cooldown: number, now: number): number
	if type(readyAt) ~= "number" or cooldown <= 0 then
		return 1
	end
	return math.clamp(1 - (readyAt - now) / cooldown, 0, 1)
end

local function remainingSeconds(readyAt: any, now: number): number
	if type(readyAt) ~= "number" then
		return 0
	end
	return math.max(readyAt - now, 0)
end

local function healthColor(ratio: number): Color3
	if ratio <= 0.25 then
		return ui.STRIKE
	end
	if ratio <= 0.5 then
		return ui.HAZARD
	end
	return ui.VITAL
end

local function roomLabel(room: { [string]: any }, compact: boolean): (string, Color3)
	local diff = Difficulty.get(room.Difficulty)
	local floorIdx = if type(room.Floor) == "number" then math.floor(room.Floor) else 1
	local roomIdx = if type(room.Room) == "number" then math.floor(room.Room) else 1
	local roomCount = if type(room.RoomCount) == "number" then math.floor(room.RoomCount) else Config.ROOMS_PER_FLOOR
	local runState = room.RunState

	if runState == "victory" then
		return if compact then "SECTOR DESPEJADO" else `P{floorIdx}  //  {diff.shortName}  //  SECTOR DESPEJADO`,
			ui.VITAL
	end
	if runState == "defeat" then
		return if compact then "DERROTA" else `P{floorIdx}  //  {diff.shortName}  //  CAÍDA EN COMBATE`, ui.STRIKE
	end
	if runState == "transition" or room.DoorOpen == true then
		local nextRoom = math.min(roomIdx + 1, roomCount)
		if compact then
			return `PUERTA NORTE  ·  SALA {nextRoom}/{roomCount}`, ui.VITAL
		end
		return `SALA {roomIdx}/{roomCount} LIMPIA  //  CRUZA LA PUERTA NORTE → SALA {nextRoom}/{roomCount}`, ui.VITAL
	end
	if runState ~= "fighting" and room.RoomState ~= "fighting" then
		return if compact
			then "PREPARANDO..."
			else `P{floorIdx} · SALA {roomIdx}/{roomCount}  //  {diff.shortName}  //  PREPARANDO`,
			ui.MUTED
	end
	local wave = room.Wave or 1
	local waveCount = room.WaveCount or 1
	local left = room.EnemiesLeft or 0
	if compact then
		return `S{roomIdx}/{roomCount} | O{wave}/{waveCount} | {left}`, diff.color
	end
	return `P{floorIdx} · SALA {roomIdx}/{roomCount}  //  {diff.shortName}  //  OLEADA {wave}/{waveCount}  |  {left} HOSTILES`,
		diff.color
end

local function fillOf(binding)
	return binding:map(function(value: number)
		return UDim2.fromScale(math.clamp(value, 0, 1), 1)
	end)
end

local function activeOf(binding)
	return binding:map(function(value: number)
		return value > 0
	end)
end

local function abilityTimer(binding)
	return binding:map(function(secs: number)
		if secs <= 0.05 then
			return ""
		end
		if secs >= 10 then
			return string.format("%.0f", math.ceil(secs))
		end
		return string.format("%.1f", secs)
	end)
end

local function buffTimer(binding)
	return binding:map(function(secs: number)
		if secs <= 0.05 then
			return ""
		end
		return string.format("%.1fs", secs)
	end)
end

local function abilityEmblemColor(chargeBinding)
	return chargeBinding:map(function(v: number)
		return if v >= 0.995 then AbilityEmblems.ICON_READY else AbilityEmblems.ICON_COOLDOWN
	end)
end

local function useTimerBinding(initialCharge: number): TimerBinding
	local chargeValue, setCharge = React.useBinding(initialCharge)
	local remain, setRemain = React.useBinding(0)
	return {
		charge = chargeValue,
		setCharge = setCharge,
		remain = remain,
		setRemain = setRemain,
	}
end

local function useSquadVitals(localPlayer: Player)
	local function snapshot()
		local mates = {}
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= localPlayer then
				local hp = p:GetAttribute("Health")
				local maxHp = p:GetAttribute("MaxHealth")
				local downed = p:GetAttribute("Downed") == true
				local prog = p:GetAttribute("ReviveProgress")
				local grabbed = p:GetAttribute("Grabbed") == true
				table.insert(mates, {
					userId = p.UserId,
					name = p.DisplayName,
					health = if type(hp) == "number" then hp else 0,
					maxHealth = if type(maxHp) == "number" and maxHp > 0 then maxHp else Config.PLAYER_MAX_HEALTH,
					downed = downed,
					reviveProgress = if type(prog) == "number" then math.clamp(prog, 0, 1) else 0,
					grabbed = grabbed,
				})
			end
		end
		table.sort(mates, function(a, b)
			return a.userId < b.userId
		end)
		return mates
	end

	local mates, setMates = React.useState(snapshot)

	React.useEffect(function()
		local conns: { RBXScriptConnection } = {}
		local pConns: { [Player]: { RBXScriptConnection } } = {}

		local function refresh()
			setMates(snapshot())
		end

		local function watch(p: Player)
			if p == localPlayer then
				return
			end
			local list: { RBXScriptConnection } = {}
			pConns[p] = list
			for _, attr in ipairs({ "Health", "MaxHealth", "Downed", "ReviveProgress", "Grabbed" }) do
				table.insert(list, p:GetAttributeChangedSignal(attr):Connect(refresh))
			end
		end

		for _, p in ipairs(Players:GetPlayers()) do
			watch(p)
		end
		table.insert(
			conns,
			Players.PlayerAdded:Connect(function(p)
				watch(p)
				refresh()
			end)
		)
		table.insert(
			conns,
			Players.PlayerRemoving:Connect(function(p)
				local list = pConns[p]
				if list then
					for _, c in ipairs(list) do
						c:Disconnect()
					end
					pConns[p] = nil
				end
				task.defer(refresh)
			end)
		)
		refresh()

		return function()
			for _, c in ipairs(conns) do
				c:Disconnect()
			end
			for _, list in pairs(pConns) do
				for _, c in ipairs(list) do
					c:Disconnect()
				end
			end
		end
	end, {})

	return mates
end

local function ProgressTrack(props)
	local height = props.height or 10
	local children: { [string]: any } = {
		Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
		Fill = React.createElement("Frame", {
			Size = props.fill,
			BackgroundColor3 = props.color,
			BorderSizePixel = 0,
			ZIndex = 2,
		}, {
			Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
		}),
	}

	if props.ticks then
		for index = 1, props.ticks do
			local frac = index / (props.ticks + 1)
			children[`Tick{index}`] = React.createElement("Frame", {
				Position = UDim2.fromScale(frac, 0),
				Size = UDim2.new(0, 1, 1, 0),
				BackgroundColor3 = ui.INK,
				BackgroundTransparency = 0.25,
				BorderSizePixel = 0,
				ZIndex = 3,
			})
		end
	end

	return React.createElement("Frame", {
		Name = props.name or "Track",
		Size = UDim2.new(1, 0, 0, height),
		BackgroundColor3 = ui.INK,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		LayoutOrder = props.order,
	}, children)
end

local function BuffChip(props)
	return React.createElement("Frame", {
		Name = props.name,
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundColor3 = ui.PANEL,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		LayoutOrder = props.order,
		Visible = props.visible,
	}, {
		Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
		Edge = React.createElement(ui.Outline, { color = ui.BORDER, thickness = 1 }),
		Stripe = React.createElement("Frame", {
			Size = UDim2.new(0, ui.ACCENT_WIDTH, 1, 0),
			BackgroundColor3 = props.color,
			BorderSizePixel = 0,
			ZIndex = 2,
		}),
		Label = React.createElement("TextLabel", {
			Position = UDim2.fromOffset(ui.ACCENT_WIDTH + 6, 0),
			Size = UDim2.new(0.68, -(ui.ACCENT_WIDTH + 6), 1, -5),
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = 11,
			TextColor3 = ui.TEXT,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = props.text,
			ZIndex = 2,
		}),
		Timer = React.createElement("TextLabel", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -6, 0, 0),
			Size = UDim2.new(0.36, 0, 1, -5),
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = 12,
			TextColor3 = props.color,
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = props.remaining,
			ZIndex = 2,
		}),
		BarTrack = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, ui.ACCENT_WIDTH, 1, 0),
			Size = UDim2.new(1, -ui.ACCENT_WIDTH, 0, 5),
			BackgroundColor3 = ui.INK,
			BorderSizePixel = 0,
			ZIndex = 2,
		}, {
			Fill = React.createElement("Frame", {
				Size = props.fill,
				BackgroundColor3 = props.color,
				BorderSizePixel = 0,
			}),
		}),
	})
end

local function BuffStrip(props)
	local chips: { [string]: any } = {}
	for index, spec in ipairs(BUFF_SPECS) do
		local timer = props.timers[index]
		chips[spec.key] = React.createElement(BuffChip, {
			name = spec.key,
			order = spec.order,
			color = spec.color,
			fill = fillOf(timer.charge),
			remaining = buffTimer(timer.remain),
			visible = activeOf(timer.charge),
			text = spec.text,
		})
	end
	-- Fragment keeps each BuffChip a direct child of VitalsColumn's UIListLayout.
	return React.createElement(React.Fragment, nil, chips)
end

local function PassiveBadge(props)
	return React.createElement("Frame", {
		LayoutOrder = props.order,
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = ui.PANEL,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
	}, {
		Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
		Stroke = React.createElement(ui.Outline, { color = props.color, thickness = 1 }),
		Pad = React.createElement("UIPadding", {
			PaddingLeft = UDim.new(0, 6),
			PaddingRight = UDim.new(0, 6),
		}),
		Label = React.createElement("TextLabel", {
			Size = UDim2.fromOffset(0, 20),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = 10,
			TextColor3 = props.color,
			Text = props.text,
		}),
	})
end

local function VitalsPanel(props)
	local squadStripChildren: { [string]: any }? = nil
	if #props.squadMates > 0 then
		local strip: { [string]: any } = {
			Stack = React.createElement("UIListLayout", {
				Padding = UDim.new(0, 4),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		}
		for idx, mate in ipairs(props.squadMates) do
			local ratio = if mate.downed
				then mate.reviveProgress
				else math.clamp(mate.health / math.max(mate.maxHealth, 1), 0, 1)
			local tone = if mate.downed
				then (if mate.reviveProgress > 0.01 then ui.VITAL else ui.STRIKE)
				elseif mate.grabbed then ui.GRAB
				else healthColor(ratio)
			local statusTag = if mate.downed
				then (if mate.reviveProgress > 0.01 then `REAN. {math.floor(mate.reviveProgress * 100)}%` else "CAÍDO")
				elseif mate.grabbed then "ATRAPADO"
				else `{math.ceil(mate.health)}/{math.ceil(mate.maxHealth)}`
			strip[`Mate_{mate.userId}`] = React.createElement(ui.Panel, {
				name = `SquadMate_{mate.userId}`,
				order = idx,
				size = UDim2.new(1, 0, 0, 0),
				padding = 6,
				accentColor = tone,
				accent = "left",
				accentWidth = 3,
				strokeColor = if mate.downed then ui.STRIKE else ui.BORDER,
			}, {
				Stack = React.createElement("UIListLayout", {
					Padding = UDim.new(0, 3),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				Row = React.createElement("Frame", {
					LayoutOrder = 1,
					Size = UDim2.new(1, 0, 0, 13),
					BackgroundTransparency = 1,
				}, {
					Name = React.createElement("TextLabel", {
						Size = UDim2.fromScale(0.58, 1),
						BackgroundTransparency = 1,
						Font = ui.MONO_FONT,
						TextSize = 10,
						TextColor3 = ui.TEXT,
						TextXAlignment = Enum.TextXAlignment.Left,
						TextTruncate = Enum.TextTruncate.AtEnd,
						Text = mate.name,
					}),
					Status = React.createElement("TextLabel", {
						AnchorPoint = Vector2.new(1, 0),
						Position = UDim2.fromScale(1, 0),
						Size = UDim2.fromScale(0.45, 1),
						BackgroundTransparency = 1,
						Font = ui.MONO_FONT,
						TextSize = 10,
						TextColor3 = tone,
						TextXAlignment = Enum.TextXAlignment.Right,
						Text = statusTag,
					}),
				}),
				Bar = React.createElement(ProgressTrack, {
					name = "MateHealthBar",
					order = 2,
					height = 6,
					color = tone,
					fill = UDim2.fromScale(ratio, 1),
					ticks = 0,
				}),
			})
		end
		squadStripChildren = strip
	end

	-- Top-left: sharp Sector Hazard vitals plate + timed drop buffs stacked underneath so
	-- both bottom-left BuildStamp (dev) and the mobile thumbstick stay 100% clear.
	return React.createElement("Frame", {
		Name = "VitalsColumn",
		Position = UDim2.fromOffset(ui.MARGIN, props.topOffset),
		Size = UDim2.fromOffset(props.width, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, {
		List = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Vitals = React.createElement(ui.Panel, {
			name = "Vitals",
			order = 1,
			size = UDim2.new(1, 0, 0, 0),
			padding = 8,
			accentColor = props.hpTone,
			accent = "left",
			strokeColor = if props.hpRatio <= 0.25 then ui.STRIKE else ui.BORDER,
		}, {
			Stack = React.createElement("UIListLayout", {
				Padding = UDim.new(0, 5),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Header = React.createElement("Frame", {
				Size = UDim2.new(1, 0, 0, 14),
				BackgroundTransparency = 1,
				LayoutOrder = 1,
			}, {
				Unit = React.createElement("TextLabel", {
					Size = UDim2.fromScale(0.5, 1),
					BackgroundTransparency = 1,
					Font = ui.MONO_FONT,
					TextSize = 11,
					TextColor3 = ui.MUTED,
					TextXAlignment = Enum.TextXAlignment.Left,
					Text = "UNIT 01",
				}),
				Value = React.createElement("TextLabel", {
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.fromScale(1, 0),
					Size = UDim2.fromScale(0.55, 1),
					BackgroundTransparency = 1,
					Font = ui.MONO_FONT,
					TextSize = 12,
					TextColor3 = ui.TEXT,
					TextXAlignment = Enum.TextXAlignment.Right,
					Text = `{math.ceil(props.displayHealth)} / {props.maxHealth}`,
				}),
			}),
			HealthBar = React.createElement(ProgressTrack, {
				name = "HealthBar",
				order = 2,
				height = 10,
				color = props.hpTone,
				fill = UDim2.fromScale(props.hpRatio, 1),
				ticks = 3,
			}),
		}),
		SquadVitals = if squadStripChildren
			then React.createElement("Frame", {
				Name = "SquadVitals",
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
			}, squadStripChildren)
			else nil,
		PassivesRow = if props.hasDoubleJump or props.hasDoubleDash
			then React.createElement("Frame", {
				Name = "PassivesRow",
				LayoutOrder = 3,
				Size = UDim2.new(1, 0, 0, 20),
				BackgroundTransparency = 1,
			}, {
				Row = React.createElement("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					Padding = UDim.new(0, 6),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				DoubleJumpBadge = if props.hasDoubleJump
					then React.createElement(PassiveBadge, { order = 1, color = ui.KINETIC, text = "2× SALTO" })
					else nil,
				DoubleDashBadge = if props.hasDoubleDash
					then React.createElement(PassiveBadge, { order = 2, color = ui.BUFF_SPEED, text = "2× DASH" })
					else nil,
			})
			else nil,
		Buffs = React.createElement(BuffStrip, { timers = props.buffTimers }),
	})
end

local function SectorHeader(props)
	return React.createElement("Frame", {
		Name = "TopCenter",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, props.topOffset),
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, {
		List = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 6),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		SectorBar = React.createElement(ui.Panel, {
			name = "SectorBar",
			order = 1,
			size = UDim2.fromOffset(0, 0),
			automaticSize = Enum.AutomaticSize.XY,
			padding = 7,
			accentColor = props.accent,
			accent = "left",
			accentWidth = 4,
		}, {
			Label = React.createElement("TextLabel", {
				Size = UDim2.fromOffset(0, 18),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = 1,
				Font = ui.MONO_FONT,
				TextSize = if props.compact then 13 else 14,
				TextColor3 = ui.TEXT,
				Text = props.text,
			}),
		}),
	})
end

local function BossHealthBar(props)
	local ratio = math.clamp(props.health / props.maxHealth, 0, 1)
	local label = if props.phase >= 2 then `UNIT // {props.name}  ·  FASE {props.phase}` else `UNIT // {props.name}`

	return React.createElement(ui.Panel, {
		name = "BossBar",
		width = props.width,
		padding = 9,
		accentColor = ui.STRIKE,
		accent = "left",
		accentWidth = 4,
		strokeColor = ui.STRIKE,
		strokeThickness = 2,
		anchorPoint = Vector2.new(0.5, 1),
		position = UDim2.new(0.5, 0, 1, props.bottomOffset),
	}, {
		List = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 5),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Header = React.createElement("Frame", {
			Size = UDim2.new(1, 0, 0, 16),
			BackgroundTransparency = 1,
			LayoutOrder = 1,
		}, {
			Title = React.createElement("TextLabel", {
				Size = UDim2.fromScale(0.7, 1),
				BackgroundTransparency = 1,
				Font = ui.DISPLAY_FONT,
				TextSize = if props.compact then 12 else 14,
				TextColor3 = if props.phase >= 2 then ui.HAZARD else ui.STRIKE,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = label,
			}),
			Hp = React.createElement("TextLabel", {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.fromScale(0.35, 1),
				BackgroundTransparency = 1,
				Font = ui.MONO_FONT,
				TextSize = 12,
				TextColor3 = ui.TEXT,
				TextXAlignment = Enum.TextXAlignment.Right,
				Text = `{math.ceil(props.health)} / {math.ceil(props.maxHealth)}`,
			}),
		}),
		Track = React.createElement(ProgressTrack, {
			name = "BossHealthBar",
			order = 2,
			height = 12,
			color = ui.STRIKE,
			fill = UDim2.fromScale(ratio, 1),
			ticks = 3,
		}),
	})
end

local function UrgentOverlays(props)
	local reviving = props.reviveProgress > 0.01
	local reviveTone = if reviving then ui.VITAL else ui.STRIKE
	local clampedRevive = math.clamp(props.reviveProgress, 0, 1)

	-- Fragment mounts every overlay directly onto Scaled.Frame so bottom-center anchors stay exact.
	return React.createElement(React.Fragment, nil, {
		DownedBanner = if props.downed
			then React.createElement(ui.Panel, {
				name = "DownedBanner",
				width = props.width,
				padding = 10,
				accentColor = reviveTone,
				accent = "left",
				strokeColor = reviveTone,
				strokeThickness = 2,
				anchorPoint = Vector2.new(0.5, 1),
				position = UDim2.new(0.5, 0, 1, props.bottomOffset),
			}, {
				List = React.createElement("UIListLayout", {
					Padding = UDim.new(0, 5),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				Header = React.createElement("Frame", {
					Size = UDim2.new(1, 0, 0, 16),
					BackgroundTransparency = 1,
					LayoutOrder = 1,
				}, {
					Title = React.createElement("TextLabel", {
						Size = UDim2.fromScale(0.72, 1),
						BackgroundTransparency = 1,
						Font = ui.DISPLAY_FONT,
						TextSize = 13,
						TextColor3 = reviveTone,
						TextXAlignment = Enum.TextXAlignment.Left,
						Text = if reviving then "REANIMACIÓN EN CURSO" else "CAÍDO — ESPERANDO ALIADO",
					}),
					Pct = React.createElement("TextLabel", {
						AnchorPoint = Vector2.new(1, 0),
						Position = UDim2.fromScale(1, 0),
						Size = UDim2.fromScale(0.3, 1),
						BackgroundTransparency = 1,
						Font = ui.MONO_FONT,
						TextSize = 12,
						TextColor3 = ui.TEXT,
						TextXAlignment = Enum.TextXAlignment.Right,
						Text = `{math.floor(clampedRevive * 100)}%`,
					}),
				}),
				Track = React.createElement(ProgressTrack, {
					name = "ReviveTrack",
					order = 2,
					height = 10,
					color = reviveTone,
					fill = UDim2.fromScale(clampedRevive, 1),
					ticks = 4,
				}),
			})
			else nil,

		HeavyCharge = if props.chargingHeavy
				and not props.grabbed
				and not props.downed
			then React.createElement(ui.Panel, {
				name = "HeavyCharge",
				width = props.width,
				padding = 9,
				accentColor = ui.HEAVY,
				accent = "left",
				strokeColor = ui.HEAVY,
				anchorPoint = Vector2.new(0.5, 1),
				position = UDim2.new(0.5, 0, 1, props.bottomOffset),
			}, {
				List = React.createElement("UIListLayout", {
					Padding = UDim.new(0, 5),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				Header = React.createElement("Frame", {
					Size = UDim2.new(1, 0, 0, 15),
					BackgroundTransparency = 1,
					LayoutOrder = 1,
				}, {
					Title = React.createElement("TextLabel", {
						Size = UDim2.fromScale(0.6, 1),
						BackgroundTransparency = 1,
						Font = ui.DISPLAY_FONT,
						TextSize = 12,
						TextColor3 = ui.HEAVY,
						TextXAlignment = Enum.TextXAlignment.Left,
						Text = "ATAQUE PESADO",
					}),
					Timer = React.createElement("TextLabel", {
						AnchorPoint = Vector2.new(1, 0),
						Position = UDim2.fromScale(1, 0),
						Size = UDim2.fromScale(0.45, 1),
						BackgroundTransparency = 1,
						Font = ui.MONO_FONT,
						TextSize = 12,
						TextColor3 = ui.TEXT,
						TextXAlignment = Enum.TextXAlignment.Right,
						Text = props.heavyCharge:map(function(value: number)
							local secs = math.min(value * Config.HEAVY_CHARGE_SECONDS, Config.HEAVY_CHARGE_SECONDS)
							return string.format("%.1fs / %.1fs", secs, Config.HEAVY_CHARGE_SECONDS)
						end),
					}),
				}),
				Track = React.createElement(ProgressTrack, {
					name = "ChargeProgress",
					order = 2,
					height = 10,
					color = ui.HEAVY,
					fill = fillOf(props.heavyCharge),
					ticks = 2,
				}),
			})
			else nil,

		StunBanner = React.createElement(ui.Panel, {
			name = "StunBanner",
			size = UDim2.fromOffset(0, 0),
			automaticSize = Enum.AutomaticSize.XY,
			padding = 8,
			color = ui.INK,
			transparency = 0.06,
			accentColor = ui.HEAVY,
			accent = "left",
			accentWidth = 4,
			strokeColor = ui.HEAVY,
			strokeThickness = 2,
			anchorPoint = Vector2.new(0.5, 1),
			position = UDim2.new(0.5, 0, 1, props.bottomOffset),
			visible = activeOf(props.stunRemaining),
		}, {
			Label = React.createElement("TextLabel", {
				Size = UDim2.fromOffset(0, 20),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = 1,
				Font = ui.DISPLAY_FONT,
				TextSize = if props.compact then 14 else 16,
				TextColor3 = ui.HEAVY,
				Text = props.stunRemaining:map(function(secs: number)
					return string.format("¡ATURDIDO!  //  %.1fs", math.max(secs, 0))
				end),
			}),
		}),

		GrabEscape = if props.grabbed
			then React.createElement(ui.Panel, {
				name = "GrabEscape",
				width = props.width,
				padding = 10,
				accentColor = ui.GRAB,
				accent = "left",
				strokeColor = ui.GRAB,
				strokeThickness = 2,
				anchorPoint = Vector2.new(0.5, 1),
				position = UDim2.new(0.5, 0, 1, props.bottomOffset),
			}, {
				List = React.createElement("UIListLayout", {
					Padding = UDim.new(0, 5),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				Header = React.createElement("Frame", {
					Size = UDim2.new(1, 0, 0, 16),
					BackgroundTransparency = 1,
					LayoutOrder = 1,
				}, {
					Title = React.createElement("TextLabel", {
						Size = UDim2.fromScale(0.75, 1),
						BackgroundTransparency = 1,
						Font = ui.DISPLAY_FONT,
						TextSize = 13,
						TextColor3 = ui.GRAB,
						TextXAlignment = Enum.TextXAlignment.Left,
						Text = "¡ATRAPADO! PULSA ATACAR",
					}),
					Count = React.createElement("TextLabel", {
						AnchorPoint = Vector2.new(1, 0),
						Position = UDim2.fromScale(1, 0),
						Size = UDim2.fromScale(0.28, 1),
						BackgroundTransparency = 1,
						Font = ui.MONO_FONT,
						TextSize = 13,
						TextColor3 = ui.TEXT,
						TextXAlignment = Enum.TextXAlignment.Right,
						Text = `{props.grabProgress}/{props.grabGoal}`,
					}),
				}),
				Track = React.createElement(ProgressTrack, {
					name = "EscapeProgress",
					order = 2,
					height = 12,
					color = ui.GRAB,
					fill = UDim2.fromScale(math.clamp(props.grabProgress / math.max(props.grabGoal, 1), 0, 1), 1),
				}),
			})
			else nil,
	})
end

local function HazardArc(props)
	-- Bottom-right radial arc geometry: on touch devices the 6 actuators wrap cleanly around
	-- Roblox's built-in bottom-right jump button using real-pixel-compensated `Layout.jumpClearance()`
	-- so jump is never obscured at any UIScale; on PC/console they fan tightly in the corner.
	local touch = props.touch
	local arcMargin = if touch then 12 else ui.MARGIN
	local clear = if touch then math.max(props.jumpClear - arcMargin, 90) else 0
	local atkSize = if touch then 74 else 64
	local moveSize = if touch then 60 else 46
	local skillSize = if touch then 60 else 52

	local atkPos = if touch then UDim2.new(1, 0, 1, -(clear + 6)) else UDim2.new(1, -4, 1, -4)
	local dashPos = if touch then UDim2.new(1, -(clear + 6), 1, -4) else UDim2.new(1, -82, 1, -6)
	local blockPos = if touch then UDim2.new(1, -(clear + 74), 1, -12) else UDim2.new(1, -138, 1, -20)

	local children: { [string]: any } = {
		Attack = React.createElement(ui.Actuator, {
			name = "Attack",
			size = atkSize,
			position = atkPos,
			ringColor = if props.grabbed then ui.GRAB elseif props.chargingHeavy then ui.HEAVY else ui.STRIKE,
			fillColor = if props.grabbed then ui.GRAB else ui.HEAVY,
			fill = if props.chargingHeavy then props.heavyCharge else nil,
			fillTransparency = 0.55,
			label = if props.grabbed then "SOLTAR" else "ATK",
			subLabel = if props.grabbed
				then `{props.grabProgress}/{props.grabGoal}`
				elseif props.chargingHeavy then "CARGA"
				elseif not touch then string.format("HOLD %.1fs", Config.HEAVY_CHARGE_SECONDS)
				else nil,
			subColor = if props.grabbed then ui.GRAB elseif props.chargingHeavy then ui.HEAVY else ui.MUTED,
			keycap = "LMB",
			hideKeycap = touch,
			interactive = touch,
			onPress = CombatInput.beginAttack,
			onRelease = CombatInput.endAttack,
		}),
		Dash = React.createElement(ui.Actuator, {
			name = "Dash",
			size = moveSize,
			position = dashPos,
			ringColor = ui.KINETIC,
			fill = props.dashCharge,
			label = "DSH",
			subLabel = props.dashSubLabel,
			keycap = "SH",
			hideKeycap = touch,
			interactive = touch,
			onPress = CombatInput.dash,
		}),
		Block = React.createElement(ui.Actuator, {
			name = "Block",
			size = moveSize,
			position = blockPos,
			ringColor = if props.blocking then ui.HAZARD else ui.GUARD,
			fill = props.blockCharge,
			fillColor = if props.blocking then ui.HAZARD else ui.GUARD,
			fillTransparency = if props.blocking then 0.52 else 0.78,
			label = "BLK",
			subLabel = if props.blocking then "GUARD" else "PARRY",
			subColor = if props.blocking then ui.HAZARD else ui.MUTED,
			keycap = "RMB",
			hideKeycap = touch,
			interactive = touch,
			onPress = CombatInput.beginBlock,
			onRelease = CombatInput.endBlock,
		}),
	}

	-- 3 switchable active ability actuators driven by the player's drafted run slots.
	for _, spec in ipairs(ABILITY_SLOT_SPECS) do
		local slot = spec.slot
		local abilityId = props.slotAbility[slot]
		if abilityId then
			local ability = Config.ABILITIES[abilityId]
			local color = if ability and ability.color then ability.color else spec.fallbackColor
			local timer = props.slotTimers[slot]
			local selected = props.activeSlot == slot
			local level = props.slotLevel[slot]
			local keycap = if level >= 2
				then (if selected then `{slot}·E·N{level}` else `{slot}·N{level}`)
				else (if selected then `{slot}·E` else `{slot}`)

			children[spec.name] = React.createElement(ui.Actuator, {
				name = spec.name,
				size = skillSize,
				position = if touch then spec.touchPos(clear) else spec.desktopPos,
				ringColor = color,
				fillColor = color,
				fill = timer.charge,
				selected = selected,
				emblem = AbilityEmblems.build(
					abilityId or spec.defaultKind,
					skillSize,
					abilityEmblemColor(timer.charge)
				),
				subLabel = abilityTimer(timer.remain),
				subTextSize = if touch then 17 else 16,
				subColor = ui.TEXT,
				keycap = keycap,
				hideKeycap = touch,
				interactive = true,
				onPress = if touch
					then spec.touchAction
					else function()
						AbilityStore.select(slot)
					end,
			})
		end
	end

	return React.createElement("Frame", {
		Name = "ActionArc",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -arcMargin, 1, -arcMargin),
		Size = UDim2.fromOffset(if touch then clear + 145 else 220, if touch then clear + 165 else 188),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, children)
end

local function CombatHud(props)
	local player = Players.LocalPlayer
	local metrics = Scaled.useLayout()

	local health = hooks.useAttribute(player, "Health") or 0
	local maxHealth = hooks.useAttribute(player, "MaxHealth") or Config.PLAYER_MAX_HEALTH
	local blocking = hooks.useAttribute(player, "Blocking") == true
	local chargingHeavy = hooks.useAttribute(player, "ChargingHeavy") == true
	local grabbed = hooks.useAttribute(player, "Grabbed") == true
	local grabProgress = hooks.useAttribute(player, "GrabProgress") or 0
	local grabGoal = hooks.useAttribute(player, "GrabGoal") or Config.GRAB_ESCAPE_PRESSES
	local downed = hooks.useAttribute(player, "Downed") == true
	local reviveProgress = hooks.useAttribute(player, "ReviveProgress") or 0
	local room = hooks.useAttributes(props.world, ROOM_ATTRIBUTES)
	local squadMates = useSquadVitals(player)
	local activeSlot = hooks.useAtom(AbilityStore.slot)
	local hasDoubleJump = hooks.useAttribute(player, "HasDoubleJump") == true
	local hasDoubleDash = hooks.useAttribute(player, "HasDoubleDash") == true

	-- Active ability slots and levels come from drafted run upgrades (`AbilitySlot1..3`).
	local rawSlot1 = hooks.useAttribute(player, "AbilitySlot1")
	local rawSlot2 = hooks.useAttribute(player, "AbilitySlot2")
	local rawSlot3 = hooks.useAttribute(player, "AbilitySlot3")
	local rawLv1 = hooks.useAttribute(player, "AbilityLevel1")
	local rawLv2 = hooks.useAttribute(player, "AbilityLevel2")
	local rawLv3 = hooks.useAttribute(player, "AbilityLevel3")
	local slotAbility = {
		if type(rawSlot1) == "string" and rawSlot1 ~= "" then rawSlot1 else nil,
		if type(rawSlot2) == "string" and rawSlot2 ~= "" then rawSlot2 else nil,
		if type(rawSlot3) == "string" and rawSlot3 ~= "" then rawSlot3 else nil,
	}
	local slotLevel = {
		if type(rawLv1) == "number" then math.floor(rawLv1) else 0,
		if type(rawLv2) == "number" then math.floor(rawLv2) else 0,
		if type(rawLv3) == "number" then math.floor(rawLv3) else 0,
	}

	-- Per frame, so bindings: React writes progress fills and countdown strings without
	-- re-rendering the screen (docs/ui-architecture.md). Every call is fixed and unconditional.
	local dashCharge, setDashCharge = React.useBinding(1)
	local dashSubLabel, setDashSubLabel = React.useBinding("RDY")
	local blockCharge, setBlockCharge = React.useBinding(1)
	local slotTimers = {
		useTimerBinding(1),
		useTimerBinding(1),
		useTimerBinding(1),
	}
	local buffTimers = {
		useTimerBinding(0),
		useTimerBinding(0),
		useTimerBinding(0),
		useTimerBinding(0),
		useTimerBinding(0),
	}
	local heavyCharge, setHeavyCharge = React.useBinding(0)
	local stunRemaining, setStunRemaining = React.useBinding(0)

	hooks.useSignal(RunService.Heartbeat, function()
		local now = workspace:GetServerTimeNow()
		local dashReadyAt = player:GetAttribute("DashReadyAt")
		local blockReadyAt = player:GetAttribute("BlockReadyAt")
		local cdMultAttr = player:GetAttribute("UpgradeCooldownMult")
		local cdMult = if type(cdMultAttr) == "number" and cdMultAttr > 0
			then math.max(cdMultAttr, Config.MIN_COOLDOWN_MULTIPLIER)
			else 1

		local function slotTimes(slot: number): (number?, number)
			local abilityId = player:GetAttribute(`AbilitySlot{slot}`)
			local ability = if type(abilityId) == "string" and abilityId ~= "" then Config.ABILITIES[abilityId] else nil
			if not ability then
				return nil, 1
			end
			local lvAttr = player:GetAttribute(`AbilityLevel{slot}`)
			local lv = if type(lvAttr) == "number" and lvAttr >= 1 then math.floor(lvAttr) else 1
			local _, lvCdMult = UpgradePool.levelMultipliers(lv)
			return player:GetAttribute(ability.readyAttribute), math.max(ability.cooldown * lvCdMult * cdMult, 0.35)
		end

		local speedBuffUntil = player:GetAttribute("SpeedBuffUntil")
		local dashChargesAttr = player:GetAttribute("DashCharges")
		local doubleDash = player:GetAttribute("HasDoubleDash") == true
		local maxDash = Drops.maxDashCharges(speedBuffUntil, now, doubleDash)
		local dashCooldown = math.max(Config.DASH_COOLDOWN * cdMult, 0.35)
		local dashSecs = remainingSeconds(dashReadyAt, now)
		local availableDash = if dashSecs <= 0.05
			then maxDash
			elseif type(dashChargesAttr) == "number" then math.clamp(dashChargesAttr, 0, maxDash)
			else 0
		if availableDash > 0 then
			setDashCharge(1)
			setDashSubLabel(if maxDash >= 2 then `x{availableDash}` else "RDY")
		else
			setDashCharge(charge(dashReadyAt, dashCooldown, now))
			setDashSubLabel(string.format("%.1fs", dashSecs))
		end
		setBlockCharge(charge(blockReadyAt, Config.BLOCK_COOLDOWN, now))

		for slot = 1, 3 do
			local readyAt, cooldown = slotTimes(slot)
			slotTimers[slot].setCharge(charge(readyAt, cooldown, now))
			slotTimers[slot].setRemain(remainingSeconds(readyAt, now))
		end

		for index, spec in ipairs(BUFF_SPECS) do
			local untilTime = player:GetAttribute(spec.attribute)
			buffTimers[index].setCharge(Drops.buffRemaining(untilTime, spec.duration, now))
			buffTimers[index].setRemain(remainingSeconds(untilTime, now))
		end

		if player:GetAttribute("ChargingHeavy") == true then
			local heavyMult = player:GetAttribute("UpgradeHeavyChargeMult")
			local chargeSeconds = Config.HEAVY_CHARGE_SECONDS
				* (if type(heavyMult) == "number" and heavyMult > 0 then heavyMult else 1)
			setHeavyCharge(Melee.chargeProgress(player:GetAttribute("HeavyChargeStart"), now, chargeSeconds))
		else
			setHeavyCharge(0)
		end

		local stunnedUntil = player:GetAttribute("StunnedUntil")
		if
			player:GetAttribute("Downed") ~= true
			and player:GetAttribute("Grabbed") ~= true
			and type(stunnedUntil) == "number"
			and now < stunnedUntil
		then
			setStunRemaining(stunnedUntil - now)
		else
			setStunRemaining(0)
		end
	end)

	if room.ServerMode == "hub" then
		return nil
	end

	local topOffset = ui.MARGIN + Layout.inset()
	local displayHealth = if downed then 0 else health
	local hpRatio = math.clamp(displayHealth / math.max(maxHealth, 1), 0, 1)
	local hpTone = healthColor(hpRatio)
	local sectorText, sectorAccent = roomLabel(room, metrics.compact)

	local vitalsWidth = math.min(if metrics.compact then 176 else 214, math.floor(metrics.room.X * 0.34))
	local urgentWidth = math.min(if metrics.touch then 250 else 340, metrics.room.X - 2 * ui.MARGIN)
	local urgentBottom = if metrics.touch then -(ui.MARGIN + 12) else -(ui.MARGIN + 10)

	local bossName = if type(room.BossName) == "string" and room.BossName ~= "" then room.BossName else nil
	local bossHealth = if type(room.BossHealth) == "number" then room.BossHealth else 0
	local bossMaxHealth = if type(room.BossMaxHealth) == "number" and room.BossMaxHealth > 0
		then room.BossMaxHealth
		else 0
	local bossPhase = if type(room.BossPhase) == "number" then math.floor(room.BossPhase) else 1
	local showBossBar = bossName ~= nil and bossMaxHealth > 0 and bossHealth > 0
	local bossWidth = math.min(
		if metrics.compact then (if metrics.touch then 240 else 280) else 440,
		metrics.room.X - 2 * ui.MARGIN
	)
	local urgentOffset = if showBossBar then urgentBottom - 62 else urgentBottom
	local jumpClear = if metrics.touch then Layout.jumpClearance() else 0

	return React.createElement(Scaled.Frame, nil, {
		Vitals = React.createElement(VitalsPanel, {
			topOffset = topOffset,
			width = vitalsWidth,
			displayHealth = displayHealth,
			maxHealth = maxHealth,
			hpRatio = hpRatio,
			hpTone = hpTone,
			squadMates = squadMates,
			hasDoubleJump = hasDoubleJump,
			hasDoubleDash = hasDoubleDash,
			buffTimers = buffTimers,
		}),
		Sector = React.createElement(SectorHeader, {
			topOffset = topOffset,
			compact = metrics.compact,
			text = sectorText,
			accent = sectorAccent,
		}),
		BossBar = if showBossBar
			then React.createElement(BossHealthBar, {
				name = bossName,
				health = bossHealth,
				maxHealth = bossMaxHealth,
				phase = bossPhase,
				compact = metrics.compact,
				width = bossWidth,
				bottomOffset = urgentBottom,
			})
			else nil,
		Urgent = React.createElement(UrgentOverlays, {
			width = urgentWidth,
			bottomOffset = urgentOffset,
			compact = metrics.compact,
			downed = downed and room.WipeReviveActive ~= true,
			reviveProgress = reviveProgress,
			chargingHeavy = chargingHeavy,
			heavyCharge = heavyCharge,
			grabbed = grabbed,
			grabProgress = grabProgress,
			grabGoal = grabGoal,
			stunRemaining = stunRemaining,
		}),
		ActionArc = React.createElement(HazardArc, {
			touch = metrics.touch,
			jumpClear = jumpClear,
			grabbed = grabbed,
			grabProgress = grabProgress,
			grabGoal = grabGoal,
			chargingHeavy = chargingHeavy,
			blocking = blocking,
			heavyCharge = heavyCharge,
			dashCharge = dashCharge,
			dashSubLabel = dashSubLabel,
			blockCharge = blockCharge,
			activeSlot = activeSlot,
			slotAbility = slotAbility,
			slotLevel = slotLevel,
			slotTimers = slotTimers,
		}),
	})
end

local screen = {}

function screen.start()
	-- Yields until the server has built the room; the HUD has nothing to show before that.
	local world = workspace:WaitForChild("World")
	local mounted = UI.mount("CombatHud", function()
		return React.createElement(CombatHud, { world = world })
	end)
	return mounted
end

return screen
