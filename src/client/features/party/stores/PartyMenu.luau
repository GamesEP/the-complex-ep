--!strict
--[[
	What the party window has open: its tab, what is selected in each one, and the question it is
	asking. Pressing something only selects it; the window's buttons act on the selection
	(docs/ui-design-system.md, "Interaction"). Pure atoms, and the rules of what can be done with
	another player in the Lobby. The party itself is the server's, in the attributes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Charm = require(ReplicatedStorage:WaitForChild("Packages").charm)
local Config = require(ReplicatedStorage:WaitForChild("Shared").core.Config)

local PartyMenu = {}

export type Tab = "squad" | "roster" | "protocols" | "blessings"

-- `id` is the member to kick, the party to leave, or the one to join by leaving this one.
export type Kind = "kick" | "leave" | "join"
export type Question = { kind: Kind, id: number | string }

PartyMenu.tab = Charm.atom("squad" :: Tab)
-- User ids.
PartyMenu.member = Charm.atom(nil :: number?)
PartyMenu.agent = Charm.atom(nil :: number?)
PartyMenu.product = Charm.atom(nil :: string?)
PartyMenu.question = Charm.atom(nil :: Question?)

function PartyMenu.selectTab(tab: string)
	PartyMenu.tab(tab :: Tab)
end

-- A second press lets go of them, which takes the kick button away.
function PartyMenu.selectMember(userId: number)
	PartyMenu.member(if PartyMenu.member() == userId then nil else userId)
end

function PartyMenu.selectAgent(userId: number)
	PartyMenu.agent(userId)
end

function PartyMenu.selectProduct(id: string?)
	PartyMenu.product(id)
end

-- From the detail of a compact screen back to its list.
function PartyMenu.deselectProduct()
	PartyMenu.product(nil)
end

function PartyMenu.ask(kind: Kind, id: number | string)
	PartyMenu.question({ kind = kind, id = id })
end

function PartyMenu.answer()
	PartyMenu.question(nil)
end

-- What the window has selected and can no longer draw.
export type Gone = { question: Question?, member: number?, agent: number?, product: string?, tab: string? }

-- Forgets it, or it would come back by itself: whoever left and returns would find the question to kick
-- them open again. Something else chosen since it was drawn stays.
function PartyMenu.forget(gone: Gone)
	local function clear(atom: any, value: any, rest: any)
		if value ~= nil and atom() == value then
			atom(rest)
		end
	end
	clear(PartyMenu.question, gone.question, nil)
	clear(PartyMenu.member, gone.member, nil)
	clear(PartyMenu.agent, gone.agent, nil)
	clear(PartyMenu.product, gone.product, nil)
	clear(PartyMenu.tab, gone.tab, "squad")
end

-- The window starts from its first tab every time it opens.
function PartyMenu.reset()
	PartyMenu.tab("squad" :: Tab)
	PartyMenu.member(nil)
	PartyMenu.agent(nil)
	PartyMenu.product(nil)
	PartyMenu.question(nil)
end

-- The part of a player in the Lobby this reads. `count` is how many are in their party.
export type Agent = { partyId: string, privacy: string, isLocked: boolean, count: number }
-- The local player's. Alone is a leader with no party.
export type Mine = { partyId: string, isLeader: boolean, isLocked: boolean, count: number }

export type Offer = {
	canJoin: boolean,
	canInvite: boolean,
	-- Why neither: the end of a `hub.roster.reason.*` key.
	reason: string?,
}

local function refusal(agent: Agent, mine: Mine): string
	if agent.partyId ~= "" and agent.partyId == mine.partyId then
		return "yours"
	elseif mine.isLocked then
		return "deploying"
	elseif agent.isLocked then
		return "launching"
	elseif agent.partyId ~= "" and agent.privacy ~= "open" then
		return "private"
	elseif agent.partyId ~= "" then
		return "full"
	elseif not mine.isLeader then
		return "leader"
	end
	return "squadFull"
end

function PartyMenu.offer(agent: Agent, mine: Mine): Offer
	local isSame = agent.partyId ~= "" and agent.partyId == mine.partyId
	local isFree = not isSame and not agent.isLocked and not mine.isLocked
	local canJoin = isFree
		and agent.partyId ~= ""
		and agent.privacy == "open"
		and agent.count < Config.PARTY_MAX_PLAYERS
	local canInvite = isFree and mine.isLeader and mine.count < Config.PARTY_MAX_PLAYERS
	return {
		canJoin = canJoin,
		canInvite = canInvite,
		reason = if canJoin or canInvite then nil else refusal(agent, mine),
	}
end

local function testSelection()
	PartyMenu.reset()
	PartyMenu.selectTab("roster")
	PartyMenu.selectMember(7)
	PartyMenu.selectAgent(8)
	PartyMenu.selectProduct("edge")
	PartyMenu.ask("kick", 7)
	local question = PartyMenu.question()
	assert(question and question.kind == "kick" and question.id == 7, "a question names whom it is about")
	PartyMenu.answer()
	assert(PartyMenu.question() == nil and PartyMenu.member() == 7, "answering it keeps the selection")
	PartyMenu.selectMember(7)
	assert(PartyMenu.member() == nil, "a second press lets go")
	PartyMenu.reset()
	assert(PartyMenu.tab() == "squad" and PartyMenu.agent() == nil and PartyMenu.product() == nil, "it starts over")
end

local function testForget()
	PartyMenu.reset()
	PartyMenu.selectTab("blessings")
	PartyMenu.selectMember(7)
	PartyMenu.ask("kick", 7)
	local asked = PartyMenu.question()
	PartyMenu.forget({})
	assert(PartyMenu.question() == asked and PartyMenu.member() == 7, "what is still there stays")
	PartyMenu.forget({ question = asked, member = 7, tab = "blessings" })
	assert(PartyMenu.question() == nil and PartyMenu.member() == nil, "a member who comes back is not asked about")
	assert(PartyMenu.tab() == "squad", "a tab that went away is not open when it returns")
	PartyMenu.ask("leave", "a")
	PartyMenu.forget({ question = asked, member = 7 })
	assert(PartyMenu.question() ~= nil, "nor does an old answer take a new question away")
end

local function testOffer()
	local full = Config.PARTY_MAX_PLAYERS
	local function offer(agent: { [string]: any }, given: { [string]: any }?): string
		local mine: { [string]: any } = given or {}
		local them: { [string]: any } = { partyId = "", privacy = "", isLocked = false, count = 0 }
		local me: { [string]: any } = { partyId = "", isLeader = true, isLocked = false, count = 1 }
		for key, value in agent do
			them[key] = value
		end
		for key, value in mine do
			me[key] = value
		end
		local found = PartyMenu.offer(them :: any, me :: any)
		return found.reason or `{if found.canJoin then "join" else ""}{if found.canInvite then "invite" else ""}`
	end
	local open = { partyId = "b", privacy = "open", count = 2 }
	local private = { partyId = "b", privacy = "private", count = 2 }
	local member = { partyId = "a", isLeader = false, count = 2 }
	assert(offer({}) == "invite", "somebody alone is invited")
	assert(offer(open) == "joininvite", "an open group is joined, or its member invited away")
	assert(offer(private) == "invite", "a private one is not joined")
	assert(offer(open, member) == "join", "a member can move to an open group")
	assert(offer(private, member) == "private" and offer({}, member) == "leader", "and is told why not")
	assert(offer({ partyId = "b", privacy = "open", count = full }, member) == "full", "a full one")
	assert(offer({}, { partyId = "a", count = full }) == "squadFull", "nobody else fits in mine")
	assert(offer({ partyId = "a", privacy = "open", count = 2 }, { partyId = "a", count = 2 }) == "yours", "my own")
	assert(offer({ partyId = "b", privacy = "open", count = 2, isLocked = true }) == "launching", "one that leaves")
	assert(offer(open, { isLocked = true }) == "deploying", "nor while mine does")
end

function PartyMenu.selfTest()
	testSelection()
	testForget()
	testOffer()
	PartyMenu.reset()
end

return PartyMenu
