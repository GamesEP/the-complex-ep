--!strict
--[[
	This player's vote to give up a wipe: the question before it, and what its button reads. The count
	and the end of the run are the server's. See docs/revive.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.core.Text)

local Charm = require(ReplicatedStorage:WaitForChild("Packages").charm)

local SurrenderVote = {}

-- "answered" is told from "unasked" for the gamepad: back from the question, its focus must not land
-- on a saved revive, where a second press of the same button would spend it.
export type Question = "unasked" | "open" | "answered"

export type Vote = {
	-- How many have given up, and of how many.
	count: number,
	squad: number,
	hasVoted: boolean,
	-- Their own purchase is on its way.
	isPaying: boolean,
}

export type Button = {
	label: string,
	canPress: boolean,
	-- Why it cannot be pressed, when the label does not say it.
	reason: string?,
}

SurrenderVote.question = Charm.atom("unasked" :: Question)
-- Sent, and not yet back as an attribute.
SurrenderVote.isSent = Charm.atom(false)

function SurrenderVote.ask()
	SurrenderVote.question("open")
end

function SurrenderVote.answer()
	SurrenderVote.question("answered")
end

function SurrenderVote.send()
	SurrenderVote.question("answered")
	SurrenderVote.isSent(true)
end

-- Paying takes the vote back, as the server does.
function SurrenderVote.withdraw()
	SurrenderVote.isSent(false)
end

-- The wipe is over.
function SurrenderVote.reset()
	SurrenderVote.question("unasked")
	SurrenderVote.isSent(false)
end

-- Whoever is paying cannot give up: alone, it would end the run under their own window.
function SurrenderVote.button(vote: Vote): Button
	local key = if vote.hasVoted then "revive.wipe.surrendered" else "revive.wipe.surrender"
	return {
		label = if vote.squad <= 1 then Text.t(`{key}.solo`) else Text.t(key, { n = vote.count, max = vote.squad }),
		canPress = not vote.hasVoted and not vote.isPaying,
		reason = if vote.isPaying and not vote.hasVoted then Text.t("revive.wipe.paying") else nil,
	}
end

-- What giving up does, for the question. The last one to do it ends the run, as somebody alone does.
function SurrenderVote.consequence(count: number, squad: number): string
	return if count >= squad - 1
		then Text.t("revive.wipe.ask.body.solo")
		else Text.t("revive.wipe.ask.body", { n = count, max = squad })
end

function SurrenderVote.selfTest()
	local button = SurrenderVote.button
	local alone = button({ count = 0, squad = 1, hasVoted = false, isPaying = false })
	assert(alone.canPress and alone.label == "Rendirse", "alone: no count")
	local group = button({ count = 1, squad = 4, hasVoted = false, isPaying = false })
	assert(group.canPress and group.label == "Rendirse (1/4)" and not group.reason, "a group counts votes")
	local voted = button({ count = 2, squad = 4, hasVoted = true, isPaying = false })
	assert(not voted.canPress and voted.label == "Esperando al escuadrón (2/4)", "one vote each")
	local paying = button({ count = 0, squad = 4, hasVoted = false, isPaying = true })
	assert(not paying.canPress and paying.reason ~= nil, "not while paying, and it says why")

	local now = "La run termina ahora."
	local consequence = SurrenderVote.consequence
	assert(consequence(0, 1) == now and consequence(3, 4) == now, "alone, or the last one: it ends the run")
	assert(consequence(2, 4) == "La run termina cuando se rinde todo el escuadrón (2/4).", "before that it does not")

	SurrenderVote.ask()
	SurrenderVote.send()
	assert(SurrenderVote.question() == "answered" and SurrenderVote.isSent(), "sending closes the question")
	SurrenderVote.withdraw()
	assert(not SurrenderVote.isSent(), "paying takes it back")
	SurrenderVote.ask()
	SurrenderVote.reset()
	assert(SurrenderVote.question() == "unasked", "the next wipe does not open on the question")
end

return SurrenderVote
