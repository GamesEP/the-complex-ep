--!strict
--[[
	The two steps of the wipe screen, without hooks: the offer, and the question before giving up
	(`ui-mockups/design/wipe-revive.html`).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Kit = require(Client.ui.kit)

local RevivePurchase = require(script.Parent.Parent.stores.RevivePurchase)
local SurrenderVote = require(script.Parent.Parent.stores.SurrenderVote)

local create = React.createElement
local Theme = Kit.Theme

local Parts = {}

export type Step = {
	isSolo: boolean,
	isCovered: boolean,
	isPaused: boolean,
	isFailed: boolean,
	-- Keys have a prompt with a keyboard only: a gamepad presses what has the focus.
	showsKeys: boolean,
	presence: any,
	-- Bindings: the seconds left as text, and the share of the countdown.
	seconds: any,
	fraction: any,
}

-- How long is left and why it stands still, for both steps.
local function countdown(step: Step): { [string]: any }
	local status = "revive.wipe.rule"
	if step.isPaused then
		status = "revive.wipe.paused"
	elseif step.isFailed then
		status = "revive.wipe.failed"
	end
	return {
		-- Not a `Kit.Stat`: this number is the most urgent thing on the screen, and has the largest role.
		Countdown = create(Kit.Stack, {
			name = "Countdown",
			gap = Theme.SPACE.XXS,
			layoutOrder = 2,
		}, {
			Seconds = create(Kit.Text, {
				name = "Seconds",
				role = "HERO",
				text = step.seconds,
				alignment = Enum.TextXAlignment.Center,
				isTruncated = true,
				layoutOrder = 1,
			}),
			Unit = create(Kit.Text, {
				name = "Unit",
				role = "LABEL",
				text = Text.t("revive.wipe.seconds"),
				color = Theme.MUTED,
				alignment = Enum.TextXAlignment.Center,
				isUpper = true,
				isTruncated = true,
				layoutOrder = 2,
			}),
		}),
		TimeLeft = create(Kit.Bar, {
			name = "TimeLeft",
			value = step.fraction,
			tone = if step.isPaused then Theme.EMBER else Theme.DANGER,
			layoutOrder = 3,
		}),
		Status = create(Kit.Text, {
			name = "Status",
			role = "BODY",
			text = Text.t(status),
			color = if step.isPaused or step.isFailed then Theme.TEXT else Theme.PARCHMENT,
			alignment = Enum.TextXAlignment.Center,
			size = UDim2.fromScale(1, 0),
			automaticSize = Enum.AutomaticSize.Y,
			layoutOrder = 4,
		}),
	}
end

local function column(children: { [string]: any }): any
	return create(Kit.Stack, {
		name = "Offer",
		gap = Theme.SPACE.M,
		horizontal = Enum.HorizontalAlignment.Center,
	}, children)
end

export type OfferProps = {
	step: Step,
	-- Nil draws no button.
	slot: RevivePurchase.Slot?,
	-- A teammate who can revive the group for free.
	teammateText: string?,
	surrender: SurrenderVote.Button,
	surrenderRef: any,
	-- Whether the gamepad's focus starts on the revive. Otherwise on giving up, which only asks.
	startsOnRevive: boolean,
	onRevive: () -> (),
	onAsk: () -> (),
}

-- Enter does nothing here: the revive has a key of its own, which the screen binds, and giving up is
-- pressed on purpose.
function Parts.offer(props: OfferProps): any
	local step, slot, surrender = props.step, props.slot, props.surrender
	local children = countdown(step)
	children.SquadTag = create(Kit.Tag, {
		name = "SquadTag",
		text = Text.t(if step.isSolo then "revive.wipe.badge.solo" else "revive.wipe.badge"),
		tone = Theme.DANGER,
		layoutOrder = 1,
	})
	if props.teammateText then
		children.Teammate = create(Kit.Text, {
			name = "Teammate",
			role = "BODY",
			text = props.teammateText,
			alignment = Enum.TextXAlignment.Center,
			size = UDim2.fromScale(1, 0),
			automaticSize = Enum.AutomaticSize.Y,
			layoutOrder = 5,
		})
	end
	local ask: Kit.ButtonProps = {
		name = "SurrenderButton",
		text = surrender.label,
		isEnterBound = false,
		isDisabled = not surrender.canPress,
		buttonRef = props.surrenderRef,
		onActivated = props.onAsk,
	}
	ask.variant = "danger"
	local revive: Kit.ButtonProps? = nil
	if slot then
		local given: Kit.ButtonProps = {
			name = "ReviveButton",
			text = slot.label,
			isEnterBound = false,
			isBusy = slot.action == "none",
			onActivated = props.onRevive,
		}
		if step.showsKeys then
			given.glyph = "revive"
		end
		revive = given
	end
	return create(Kit.Modal, {
		name = "WipeRevivePlate",
		title = Text.t("revive.wipe.heading"),
		primary = revive or ask,
		secondary = if revive then ask else nil,
		reason = surrender.reason,
		isCovered = step.isCovered,
		armSeconds = Config.UI_ARM_SECONDS,
		presence = step.presence,
		startRef = if props.startsOnRevive then nil else props.surrenderRef,
	}, column(children))
end

export type QuestionProps = {
	step: Step,
	-- What giving up does now.
	consequence: string,
	onKeep: () -> (),
	onConfirm: () -> (),
}

-- Waiting is the primary: what Enter and the gamepad's focus are on must not end the run.
function Parts.question(props: QuestionProps): any
	local step = props.step
	local keep: Kit.ButtonProps = {
		name = "KeepWaitingButton",
		text = Text.t("revive.wipe.ask.keep"),
		onActivated = props.onKeep,
	}
	if step.showsKeys then
		keep.glyph = "confirm"
	end
	local confirm: Kit.ButtonProps = {
		name = "ConfirmSurrenderButton",
		text = Text.t("revive.wipe.ask.confirm"),
		onActivated = props.onConfirm,
	}
	confirm.variant = "danger"
	return create(Kit.Modal, {
		name = "SurrenderQuestion",
		title = Text.t("revive.wipe.ask"),
		body = props.consequence,
		secondary = confirm,
		primary = keep,
		onClose = props.onKeep,
		isCovered = step.isCovered,
		armSeconds = Config.UI_ARM_SECONDS,
		presence = step.presence,
	}, column(countdown(step)))
end

return Parts
