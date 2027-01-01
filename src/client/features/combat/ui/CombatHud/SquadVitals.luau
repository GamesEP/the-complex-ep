--!strict
--[[
	Squadmates' health under the local vitals plate: `useSquadVitals` keeps a sorted snapshot of
	every other player's replicated health/downed/revive/grab attributes, and `panel` draws a row of
	each in one plate for `VitalsPanel` to mount.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local Kit = require(Client.ui.kit)

local Common = require(script.Parent.Common)

local Theme = Kit.Theme

-- A revive this far along is somebody's hand on them.
local REVIVING = 0.01

export type Mate = {
	userId: number,
	name: string,
	health: number,
	maxHealth: number,
	downed: boolean,
	reviveProgress: number,
	grabbed: boolean,
	styleRank: number,
}

local SquadVitals = {}

-- One state, one effect: the hook count is fixed however many players join or leave.
function SquadVitals.useSquadVitals(localPlayer: Player): { Mate }
	local function snapshot(): { Mate }
		local mates: { Mate } = {}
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

local function rowHeight(line: number): number
	return line + Theme.SPACE.XXS + Theme.BAR.ALLY
end

-- What the plate and the gap over it take of the column.
function SquadVitals.height(count: number, line: number): number
	if count == 0 then
		return 0
	end
	return count * (rowHeight(line) + Theme.SPACE.S) + 2 * Theme.SPACE.S
end

-- Plain element builders, not components: they add no layer to the tree and call no hook.
local function mateRow(mate: Mate, index: number, line: number): any
	local isReviving = mate.downed and mate.reviveProgress > REVIVING
	local share = if mate.downed
		then mate.reviveProgress
		else math.clamp(mate.health / math.max(mate.maxHealth, 1), 0, 1)
	local tone = if mate.downed
		then (if isReviving then Theme.VITAL else Theme.DANGER)
		elseif mate.grabbed then Theme.GRAB
		else Common.healthColor(share, Theme.ALLY)
	local status = if isReviving
		then Text.t("hud.squad.reviving", { v = math.floor(mate.reviveProgress * 100) })
		elseif mate.downed then Text.t("hud.squad.downed")
		elseif mate.grabbed then Text.t("hud.squad.grabbed")
		else `{math.ceil(mate.health)}/{math.ceil(mate.maxHealth)}`
	return React.createElement("Frame", {
		Name = `Mate_{index}`,
		LayoutOrder = index,
		Size = UDim2.new(1, 0, 0, rowHeight(line)),
		BackgroundTransparency = 1,
	}, {
		Who = React.createElement(Kit.Text, {
			name = "Who",
			role = "LABEL",
			text = mate.name,
			isTruncated = true,
			size = UDim2.new(0.5, 0, 0, line),
		}),
		Status = React.createElement(Kit.Text, {
			name = "Status",
			role = "LABEL",
			text = status,
			color = Theme.textTone(tone),
			isFitted = true,
			alignment = Enum.TextXAlignment.Right,
			anchorPoint = Vector2.xAxis,
			position = UDim2.fromScale(1, 0),
		}),
		Bar = React.createElement(Kit.Bar, {
			name = `MateBar_{index}`,
			kind = "ally",
			value = share,
			tone = tone,
			anchorPoint = Vector2.yAxis,
			position = UDim2.fromScale(0, 1),
		}),
	})
end

-- The squad's plate, or nil when playing alone. `line` is the height of a line of LABEL.
function SquadVitals.panel(mates: { Mate }, line: number, layoutOrder: number): any
	if #mates == 0 then
		return nil
	end
	local rows: { [string]: any } = {}
	for index, mate in mates do
		rows[`Mate_{mate.userId}`] = mateRow(mate, index, line)
	end
	return React.createElement(Kit.Panel, {
		name = "SquadVitals",
		layoutOrder = layoutOrder,
		width = UDim.new(1, 0),
	}, rows)
end

return SquadVitals
