--!strict
--[[
	Squadmates' health under the local vitals plate: `useSquadVitals` keeps a sorted snapshot of
	every other player's replicated health/downed/revive/grab attributes, and `strip` turns it into
	one compact row per mate for `VitalsPanel` to mount.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local ui = require(Client.ui.theme.Widgets)

local Common = require(script.Parent.Common)
local ProgressTrack = require(script.Parent.ProgressTrack)

local ROW_GAP = 4
local MATE_PADDING = 6
local MATE_ACCENT_WIDTH = 3
local NAME_ROW_HEIGHT = 15
local MATE_BAR_HEIGHT = 6

local SquadVitals = {}

-- One state, one effect: the hook count is fixed however many players join or leave.
function SquadVitals.useSquadVitals(localPlayer: Player)
	local function snapshot()
		local mates = {}
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= localPlayer then
				local hp = p:GetAttribute(Attr.Player.Health)
				local maxHp = p:GetAttribute(Attr.Player.MaxHealth)
				local downed = p:GetAttribute(Attr.Player.Downed) == true
				local prog = p:GetAttribute(Attr.Player.ReviveProgress)
				local grabbed = p:GetAttribute(Attr.Player.Grabbed) == true
				local styleRank = p:GetAttribute(Attr.Player.StyleRank)
				table.insert(mates, {
					userId = p.UserId,
					name = p.DisplayName,
					health = if type(hp) == "number" then hp else 0,
					maxHealth = if type(maxHp) == "number" and maxHp > 0 then maxHp else Config.PLAYER_MAX_HEALTH,
					downed = downed,
					reviveProgress = if type(prog) == "number" then math.clamp(prog, 0, 1) else 0,
					grabbed = grabbed,
					styleRank = if type(styleRank) == "number" then styleRank else 1,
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
			for _, attr in ipairs({
				Attr.Player.Health,
				Attr.Player.MaxHealth,
				Attr.Player.Downed,
				Attr.Player.ReviveProgress,
				Attr.Player.Grabbed,
				Attr.Player.StyleRank,
			}) do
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

-- A plain element builder, not a component: it adds no layer to the tree and calls no hook.
local function mateRow(mate: any, idx: number, small: boolean)
	local ratio = if mate.downed
		then mate.reviveProgress
		else math.clamp(mate.health / math.max(mate.maxHealth, 1), 0, 1)
	local tone = if mate.downed
		then (if mate.reviveProgress > 0.01 then ui.VITAL else ui.STRIKE)
		elseif mate.grabbed then ui.GRAB
		else Common.healthColor(ratio)
	local statusTag = if mate.downed
		then (if mate.reviveProgress > 0.01
			then Text.t("hud.squad.reviving", { v = math.floor(mate.reviveProgress * 100) })
			else Text.t("hud.squad.downed"))
		elseif mate.grabbed then Text.t("hud.squad.grabbed")
		else `{math.ceil(mate.health)}/{math.ceil(mate.maxHealth)}`
	return React.createElement(ui.Panel, {
		name = `SquadMate_{mate.userId}`,
		order = idx,
		size = UDim2.new(1, 0, 0, 0),
		padding = MATE_PADDING,
		accentColor = tone,
		accent = "left",
		accentWidth = MATE_ACCENT_WIDTH,
		strokeColor = if mate.downed then ui.STRIKE else ui.BORDER,
	}, {
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 3),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Row = React.createElement("Frame", {
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, NAME_ROW_HEIGHT),
			BackgroundTransparency = 1,
		}, {
			Name = React.createElement("TextLabel", {
				Size = UDim2.fromScale(0.5, 1),
				BackgroundTransparency = 1,
				Font = ui.MONO_FONT,
				TextSize = ui.labelSize(small),
				TextColor3 = ui.TEXT,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Text = mate.name,
			}),
			Status = React.createElement("TextLabel", {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.fromScale(0.5, 1),
				BackgroundTransparency = 1,
				Font = ui.MONO_FONT,
				TextSize = ui.labelSize(small),
				TextColor3 = tone,
				TextXAlignment = Enum.TextXAlignment.Right,
				Text = statusTag,
			}),
		}),
		Bar = React.createElement(ProgressTrack, {
			name = "MateHealthBar",
			order = 2,
			height = MATE_BAR_HEIGHT,
			color = tone,
			fill = UDim2.fromScale(ratio, 1),
			ticks = 0,
		}),
	})
end

-- The children of the SquadVitals frame, or nil when playing alone so the frame is not mounted.
function SquadVitals.strip(squadMates, small: boolean): { [string]: any }?
	if #squadMates == 0 then
		return nil
	end
	local strip: { [string]: any } = {
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, ROW_GAP),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	for idx, mate in ipairs(squadMates) do
		strip[`Mate_{mate.userId}`] = mateRow(mate, idx, small)
	end
	return strip
end

return SquadVitals
