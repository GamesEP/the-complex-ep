--!strict
--[[
	What the protocols panel says and what a press on it asks for (plans/gdd/ui.md, Protocolos).

	What the group will use is the server's, read from `Attr.Player.PartyProtocols`. The only state kept
	here is `draft`, the choice sent and not yet answered: every press sends the whole choice, so a
	second one made before the answer has to start from the first and not from the old attribute.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Charm = require(ReplicatedStorage:WaitForChild("Packages").charm)
local Config = require(Shared.core.Config)
local Progression = require(Shared.features.progression.Progression)
local Protocols = require(Shared.features.run.Protocols)

local ProtocolChoice = {}

export type Member = { name: string, isLocal: boolean, hasProtocols: boolean }

-- What the panel is drawn from.
export type Situation = {
	-- What the group will use, or the choice on its way.
	ids: { string },
	difficulty: string,
	-- `Attr.World.TrialWeek`; nil until it arrives.
	week: number?,
	-- `Attr.Player.TrialPaidWeek`; nil when it is not known.
	paidWeek: number?,
	-- The leader or a player alone, with nothing launching.
	canChoose: boolean,
	isLeader: boolean,
	-- Everyone has them.
	unlocked: boolean,
	-- `Attr.Player.ProfileStatus` of the local player.
	profileStatus: string?,
	members: { Member },
}

export type Toggle = { id: string, title: string, effect: string, bonus: string, on: boolean, enabled: boolean }

export type Trial = { title: string, detail: string, on: boolean, enabled: boolean }

export type View = {
	toggles: { Toggle },
	-- nil until the week is known.
	trial: Trial?,
	-- Why the toggles cannot be touched, or what they are when they can.
	status: string,
	-- The status is a lock, not a remark.
	locked: boolean,
	bonus: string,
	total: string,
	count: number,
}

-- How long an unanswered choice stands: it may have been refused.
ProtocolChoice.UNANSWERED_SECONDS = 2

ProtocolChoice.draft = Charm.atom(nil :: string?)

function ProtocolChoice.send(text: string)
	ProtocolChoice.draft(text)
end

-- The server's answer, or the end of the wait for it. Does nothing to a newer choice.
function ProtocolChoice.settle(text: string)
	if ProtocolChoice.draft() == text then
		ProtocolChoice.draft(nil)
	end
end

-- The ids a press starts from. `published` is `Attr.Player.PartyProtocols` as it is now.
function ProtocolChoice.current(published: any): { string }
	return Protocols.parse(ProtocolChoice.draft() or published)
end

-- `ids` with those of `changed` turned on or off, as the text to send.
function ProtocolChoice.with(ids: { string }, changed: { string }, on: boolean): string
	local chosen: { string } = {}
	for _, id in ipairs(Config.PROTOCOL_ORDER) do
		local wanted = table.find(ids, id) ~= nil
		if table.find(changed, id) then
			wanted = on
		end
		if wanted then
			table.insert(chosen, id)
		end
	end
	return Protocols.encode(chosen)
end

-- "+20%".
function ProtocolChoice.percent(fraction: number): string
	return `+{math.round(fraction * 100)}%`
end

local function lockText(situation: Situation): string
	local missing: { string } = {}
	local isMe = false
	for _, member in ipairs(situation.members) do
		if not member.hasProtocols then
			table.insert(missing, member.name)
			isMe = isMe or member.isLocal
		end
	end
	if isMe and #missing == 1 then
		-- Somebody who has won runs is locked too while their profile is not there.
		if situation.profileStatus == "unsaved" then
			return "NO PUDIMOS CARGAR TU PROGRESO"
		elseif situation.profileStatus ~= "ready" then
			return "CARGANDO TU PROGRESO…"
		end
		return "COMPLETA UNA RUN PARA DESBLOQUEAR"
	end
	return `FALTA LA PRIMERA VICTORIA DE {Protocols.nameList(missing)}`
end

local function trialOf(situation: Situation): Trial?
	local week = situation.week
	if not week then
		return nil
	end
	local names: { string } = {}
	for _, id in ipairs(Protocols.weeklyPair(week)) do
		table.insert(names, Config.PROTOCOLS[id].title)
	end
	local counts = Protocols.trialCounts(situation.difficulty)
	local amount = `+{Config.WEEKLY_TRIAL_PAYOUT} {Config.CURRENCY_NAME}`
	local detail = `{amount} al superar la planta {Config.WEEKLY_TRIAL_FLOOR}`
	if not counts then
		detail = `{amount} · Cuenta desde {Config.DIFFICULTIES[Config.WEEKLY_TRIAL_MIN_DIFFICULTY].shortName}`
	elseif situation.paidWeek and Progression.weeklyOwed(Config.WEEKLY_TRIAL_FLOOR, week, situation.paidWeek) == 0 then
		detail = "Premio de esta semana ya cobrado"
	end
	return {
		title = `RETO SEMANAL · {table.concat(names, " + ")}`,
		detail = detail,
		on = Protocols.isWeeklyTrial(situation.ids, week, situation.difficulty),
		enabled = situation.canChoose and counts,
	}
end

function ProtocolChoice.view(situation: Situation): View
	local toggles: { Toggle } = {}
	for _, id in ipairs(Config.PROTOCOL_ORDER) do
		local def = Config.PROTOCOLS[id]
		table.insert(toggles, {
			id = id,
			title = def.title,
			effect = def.effect,
			bonus = ProtocolChoice.percent(def.bonus),
			on = table.find(situation.ids, id) ~= nil,
			enabled = situation.canChoose and situation.unlocked,
		})
	end
	local status = "SE SUMAN A LA DIFICULTAD"
	if not situation.unlocked then
		status = lockText(situation)
	elseif not situation.isLeader then
		status = "LOS ELIGE EL LÍDER"
	end
	local bonus = ProtocolChoice.percent(Protocols.bonus(situation.ids))
	return {
		toggles = toggles,
		trial = trialOf(situation),
		status = status,
		locked = not situation.unlocked,
		bonus = bonus,
		total = `{bonus} CENIZAS`,
		count = #situation.ids,
	}
end

--=============================================================================
-- Self test
--=============================================================================

local WEEK = 2920

local function testSituation(changes: { [string]: any }): Situation
	local situation: { [string]: any } = {
		ids = {},
		difficulty = "normal",
		week = WEEK,
		paidWeek = 0,
		canChoose = true,
		isLeader = true,
		unlocked = true,
		profileStatus = "ready",
		members = { { name = "Ana", isLocal = true, hasProtocols = true } },
	}
	for key, value in pairs(changes) do
		situation[key] = value
	end
	return situation :: any
end

local function testDraft()
	ProtocolChoice.draft(nil)
	local function press(id: string)
		local ids = ProtocolChoice.current("steel")
		ProtocolChoice.send(ProtocolChoice.with(ids, { id }, table.find(ids, id) == nil))
	end
	press("horde")
	press("blood")
	assert(ProtocolChoice.draft() == "horde,steel,blood", "a quick second press keeps the first")
	ProtocolChoice.settle("horde,steel")
	assert(ProtocolChoice.draft() ~= nil, "the answer to the first does not undo the second")
	press("steel")
	assert(ProtocolChoice.draft() == "horde,blood", "a press on one that is on turns it off")
	ProtocolChoice.settle("horde,blood")
	assert(ProtocolChoice.draft() == nil, "its own answer settles it")
	assert(
		ProtocolChoice.with({ "horde" }, { "steel", "haste" }, true) == "horde,steel,haste",
		"a pair goes on at once"
	)
	assert(ProtocolChoice.with({ "horde", "steel" }, { "steel", "haste" }, false) == "horde", "and off")
end

local function testToggles()
	local view = ProtocolChoice.view(testSituation({ ids = { "horde", "drought" } }))
	assert(#view.toggles == 6 and view.toggles[1].on and not view.toggles[2].on, "one per protocol")
	assert(view.toggles[1].enabled and not view.locked, "the leader can press them")
	assert(view.toggles[1].bonus == "+10%" and view.toggles[5].bonus == "+5%", "with what each one adds")
	assert(view.total == "+15% CENIZAS" and view.count == 2, "and the total")

	local member = ProtocolChoice.view(testSituation({ canChoose = false, isLeader = false }))
	assert(not member.toggles[1].enabled and member.trial and not member.trial.enabled, "a member only looks")
	assert(member.status == "LOS ELIGE EL LÍDER", "and is told why")
end

local function testLocks()
	local function status(changes: { [string]: any }): string
		changes.unlocked = false
		local view = ProtocolChoice.view(testSituation(changes))
		assert(view.locked and not view.toggles[1].enabled, "locked toggles cannot be pressed")
		assert(view.trial and view.trial.enabled, "the trial can")
		return view.status
	end
	local me = { name = "Ana", isLocal = true, hasProtocols = false }
	local friend = { name = "Beto", isLocal = false, hasProtocols = false }
	local veteran = { name = "Caro", isLocal = false, hasProtocols = true }
	assert(status({ members = { me } }) == "COMPLETA UNA RUN PARA DESBLOQUEAR", "alone")
	assert(status({ members = { me, veteran } }) == "COMPLETA UNA RUN PARA DESBLOQUEAR", "the only one in the group")
	assert(status({ members = { veteran, friend } }) == "FALTA LA PRIMERA VICTORIA DE Beto", "somebody else")
	assert(status({ members = { me, friend } }) == "FALTA LA PRIMERA VICTORIA DE Ana y Beto", "both")
	assert(status({ members = { me }, profileStatus = "loading" }) == "CARGANDO TU PROGRESO…", "not known yet")
	assert(status({ members = { me }, profileStatus = "unsaved" }) == "NO PUDIMOS CARGAR TU PROGRESO", "nor today")
end

local function testTrial()
	local function trial(changes: { [string]: any }): Trial
		local view = ProtocolChoice.view(testSituation(changes))
		assert(view.trial, "there is a trial every week")
		return view.trial
	end
	local pair = Protocols.weeklyPair(WEEK)
	local first, second = Config.PROTOCOLS[pair[1]].title, Config.PROTOCOLS[pair[2]].title
	local idle = trial({})
	assert(idle.title == `RETO SEMANAL · {first} + {second}` and not idle.on, "it names its two protocols")
	assert(idle.detail == "+300 Cenizas al superar la planta 3", "and the prize still to be won")
	assert(trial({ paidWeek = WEEK - 1 }).detail == idle.detail, "last week's payment is not this one's")
	assert(trial({ paidWeek = WEEK }).detail == "Premio de esta semana ya cobrado", "already won")
	assert(trial({ ids = pair }).on, "on with its pair")
	assert(not trial({ ids = { pair[1] } }).on, "but not with half of it")
	local easy = trial({ ids = pair, difficulty = "easy" })
	assert(not easy.on and not easy.enabled, "nor on an easy run")
	assert(easy.detail == "+300 Cenizas · Cuenta desde NORMAL", "which it says")
	assert(ProtocolChoice.view(testSituation({ week = false })).trial == nil, "nothing to draw without the week")
end

function ProtocolChoice.selfTest()
	testDraft()
	testToggles()
	testLocks()
	testTrial()
end

return ProtocolChoice
