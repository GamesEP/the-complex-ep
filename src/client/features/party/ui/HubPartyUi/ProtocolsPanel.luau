--!strict
--[[
	The Containment Protocols of the group (plans/gdd/ui.md, Protocolos): the weekly trial as one
	check box, the six toggles and what they add. The leader chooses; everyone else sees the same
	without being able to change it. Hook-free but for the layout: `ProtocolChoice` decides what each
	part says.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Remotes = require(Shared.core.Net.Remotes)
local Text = require(Shared.core.Text)
local Protocols = require(Shared.features.run.Protocols)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Scaled = require(Client.ui.DesignScale)
local Kit = require(Client.ui.kit)

local ProtocolChoice = require(script.Parent.Parent.Parent.stores.ProtocolChoice)
local Layout = require(script.Parent.Layout)

local Theme = Kit.Theme

local TRIAL_SHARE = 0.4
local BONUS_WIDTH = 48

export type Props = {
	view: ProtocolChoice.View,
	-- `Attr.World.TrialWeek`; nil until it arrives.
	week: number?,
	-- On a compact screen: an invitation over the list.
	top: any?,
}

-- Sends the choice with `ids` turned on, or off if all of them already are.
local function press(ids: { string })
	local current = ProtocolChoice.current(Players.LocalPlayer:GetAttribute(Attr.Player.PartyProtocols))
	local allOn = true
	for _, id in ids do
		allOn = allOn and table.find(current, id) ~= nil
	end
	local text = ProtocolChoice.with(current, ids, not allOn)
	ProtocolChoice.send(text)
	Remotes.SetProtocols:FireServer(text)
end

local function toggle(id: string)
	press({ id })
end

local function toggleRows(view: ProtocolChoice.View): { any }
	local rows = {}
	for index, entry in view.toggles do
		rows[index] = React.createElement(Kit.CheckRow, {
			key = entry.id,
			name = `Protocol_{entry.id}`,
			id = entry.id,
			title = entry.title,
			label = entry.effect,
			isOn = entry.on,
			isDisabled = not entry.enabled,
			trailing = React.createElement(Kit.Text, {
				role = "DATA",
				text = entry.bonus,
				color = if entry.on then Theme.FOCUS else Theme.TEXT,
				isFitted = true,
			}),
			trailingWidth = BONUS_WIDTH,
			onActivated = toggle,
			layoutOrder = 10 + index,
		})
	end
	return rows
end

-- The trial over what it pays.
local function trialPart(props: Props, order: number): any
	local trial, week = props.view.trial, props.week
	if not trial or not week then
		return nil
	end
	return React.createElement(React.Fragment, nil, {
		Trial = React.createElement(Kit.CheckRow, {
			name = "Protocol_trial",
			title = trial.title,
			isOn = trial.on,
			isDisabled = not trial.enabled,
			onActivated = function()
				press(Protocols.weeklyPair(week))
			end,
			layoutOrder = order,
		}),
		Prize = Layout.words("TrialPrize", trial.detail, order + 1),
	})
end

-- What they add, and why they cannot be touched or what they are.
local function totalPart(view: ProtocolChoice.View, order: number): any
	return React.createElement(React.Fragment, nil, {
		Total = React.createElement(Kit.Fact, {
			name = "Total",
			label = Text.t("protocols.total"),
			value = view.bonus,
			tone = if view.count > 0 then Theme.FOCUS else nil,
			layoutOrder = order,
		}),
		Status = Layout.words("Status", view.status, order + 1, if view.locked then Theme.FOCUS else Theme.MUTED),
	})
end

local function ProtocolsPanel(props: Props)
	local metrics = Scaled.useLayout()
	local rows = toggleRows(props.view)
	if metrics.compact then
		return React.createElement(Kit.Pane, { name = "TogglesPane", isScrolling = true }, {
			Top = props.top,
			Total = totalPart(props.view, 1),
			Trial = trialPart(props, 3),
			Rows = React.createElement(React.Fragment, nil, rows),
		})
	end
	local left, right = Layout.split(TRIAL_SHARE)
	return React.createElement(React.Fragment, nil, {
		Trial = React.createElement(Kit.Pane, {
			name = "TrialPane",
			isScrolling = true,
			position = left.position,
			size = left.size,
		}, {
			Trial = trialPart(props, 1),
			Divider = React.createElement(Kit.Divider, { layoutOrder = 3 }),
			Total = totalPart(props.view, 4),
		}),
		Toggles = React.createElement(Kit.Pane, {
			name = "TogglesPane",
			isScrolling = true,
			position = right.position,
			size = right.size,
		}, rows),
	})
end

return ProtocolsPanel
