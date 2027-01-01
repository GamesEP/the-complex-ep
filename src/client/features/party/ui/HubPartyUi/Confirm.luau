--!strict
--[[
	The question before kicking a teammate or leaving the group, also to join another (docs/ui-design-system.md, "Modal").
	`Kit.Modal` takes the gamepad's focus, which starts on Cancel, and gives it back.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.core.Net.Remotes)
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Kit = require(Client.ui.kit)

local PartyMenu = require(script.Parent.Parent.Parent.stores.PartyMenu)
local HubRosterPanel = require(script.Parent.HubRosterPanel)
local HubState = require(script.Parent.HubState)

local Confirm = {}

export type Asked = { title: string, body: string, text: string, onConfirm: () -> () }

-- What the question says, or nil when it is about a member or a party that is no longer there. `agent` is
-- the selected one: another party is joined through somebody in it.
function Confirm.of(
	question: PartyMenu.Question?,
	kickable: HubState.PlayerSnapshot?,
	agent: HubState.PlayerSnapshot?,
	view: HubState.HubViewState
): Asked?
	if not question or view.isLocked then
		return nil
	elseif question.kind == "kick" then
		if not kickable or kickable.userId ~= question.id then
			return nil
		end
		return {
			title = Text.t("hub.confirm.kick", { name = kickable.name }),
			body = Text.t("hub.confirm.kick.body"),
			text = Text.t("hub.squad.kick"),
			onConfirm = function()
				Remotes.KickMember:FireServer(kickable.userId)
			end,
		}
	elseif not view.inParty then
		return nil
	end
	local other = if question.kind == "join" then agent else nil
	if question.kind == "join" then
		if not other or other.partyId ~= question.id or not HubRosterPanel.offer(other, view).canJoin then
			return nil
		end
	elseif view.myPartyId ~= question.id then
		return nil
	end
	local body = "hub.confirm.leave.member"
	if #view.squadMembers == 1 then
		body = "hub.confirm.leave.alone"
	elseif view.isLeader then
		body = "hub.confirm.leave.leader"
	end
	return {
		title = Text.t("hub.confirm.leave"),
		body = Text.t(body),
		text = Text.t(if other then "hub.roster.join" else "hub.squad.leave"),
		onConfirm = function()
			if other then
				-- The server takes them out of theirs.
				Remotes.JoinParty:FireServer(other.partyId)
			else
				Remotes.LeaveParty:FireServer()
			end
		end,
	}
end

function Confirm.Modal(props: { asked: Asked, isCovered: boolean })
	local asked = props.asked
	local confirm: Kit.ButtonProps = {
		name = "ModalConfirm",
		text = asked.text,
		onActivated = function()
			PartyMenu.answer()
			asked.onConfirm()
		end,
	}
	confirm.variant = "danger"
	local cancel: Kit.ButtonProps = {
		name = "ModalCancel",
		text = Text.t("hub.confirm.cancel"),
		onActivated = PartyMenu.answer,
	}
	return React.createElement(Kit.Modal, {
		name = "HubPartyConfirm",
		title = asked.title,
		body = asked.body,
		isCovered = props.isCovered,
		onClose = PartyMenu.answer,
		secondary = cancel,
		primary = confirm,
	})
end

return Confirm
