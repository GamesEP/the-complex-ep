--!strict
--[[
	What the protocols panel says and what a press on it asks for (plans/gdd/ui.md, Protocolos).

	What the group will use is the server's, read from `Attr.Player.PartyProtocols`. The only state kept
	here is `waiting`, the choices sent and not yet answered: every press sends the whole choice, so a
	second one made before the answer has to start from the first and not from the old attribute.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Charm = require(ReplicatedStorage:WaitForChild("Packages").charm)
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)
local Progression = require(Shared.features.progression.Progression)
local ProtocolNotice = require(Shared.features.party.ProtocolNotice)
local Protocols = require(Shared.features.run.Protocols)

local ProtocolChoice = {}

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
	-- The local player's.
	mine: ProtocolNotice.Standing,
	members: { ProtocolNotice.Member },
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

-- The choices sent and not yet answered, oldest first. The panel shows the last one.
ProtocolChoice.waiting = Charm.atom({} :: { string })

function ProtocolChoice.send(text: string)
	local waiting = table.clone(ProtocolChoice.waiting())
	table.insert(waiting, text)
	ProtocolChoice.waiting(waiting)
end

-- `Attr.Player.PartyProtocols` has just changed to `text`: the answer to the first choice that says so,
-- and to those before it. Only for a change: a choice equal to the attribute as it already was, as in
-- on and off again, has not been answered. Two answers may arrive as one change, and then what is left
-- waits for the time limit, showing the same.
function ProtocolChoice.answered(text: any)
	local waiting = ProtocolChoice.waiting()
	local index = table.find(waiting, text)
	if index then
		ProtocolChoice.waiting(table.move(waiting, index + 1, #waiting, 1, {}))
	end
end

-- The end of the wait that began with `waiting`. Does nothing if something was sent or answered since.
function ProtocolChoice.giveUp(waiting: { string })
	if ProtocolChoice.waiting() == waiting then
		ProtocolChoice.waiting({})
	end
end

-- The ids a press starts from. `published` is `Attr.Player.PartyProtocols` as it is now.
function ProtocolChoice.current(published: any): { string }
	local waiting = ProtocolChoice.waiting()
	return Protocols.parse(waiting[#waiting] or published)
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
	local standing, names = ProtocolNotice.blocking(situation.members)
	if not standing then
		-- The attributes of the members and the group's own do not arrive together.
		return Text.t("protocols.lock.checking")
	end
	local onlyMe = #names == 1 and situation.mine == standing
	return if onlyMe
		then Text.t(`protocols.lock.{standing}.me`)
		else Text.t(`protocols.lock.{standing}`, { names = Protocols.nameList(names) })
end

local function trialOf(situation: Situation): Trial?
	local week = situation.week
	if not week then
		return nil
	end
	local pair = Protocols.weeklyPair(week)
	local counts = Protocols.trialCounts(situation.difficulty)
	local detail = Text.t("protocols.trial.prize", {
		amount = Config.WEEKLY_TRIAL_PAYOUT,
		currency = Text.msg("currency.name"),
		floor = Config.WEEKLY_TRIAL_FLOOR,
	})
	if not counts then
		detail = Text.t("protocols.trial.from", {
			amount = Config.WEEKLY_TRIAL_PAYOUT,
			currency = Text.msg("currency.name"),
			difficulty = Text.msg(`difficulty.{Config.WEEKLY_TRIAL_MIN_DIFFICULTY}.short`),
		})
	elseif situation.paidWeek and Progression.weeklyOwed(Config.WEEKLY_TRIAL_FLOOR, week, situation.paidWeek) == 0 then
		detail = Text.t("protocols.trial.paid")
	end
	return {
		title = Text.t("protocols.trial", {
			first = Text.msg(`protocol.{pair[1]}.title`),
			second = Text.msg(`protocol.{pair[2]}.title`),
		}),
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
			title = Text.t(`protocol.{id}.title`),
			effect = Text.t(`protocol.{id}.effect`, { v = def.shown }),
			bonus = ProtocolChoice.percent(def.bonus),
			on = table.find(situation.ids, id) ~= nil,
			enabled = situation.canChoose and situation.unlocked,
		})
	end
	local status = Text.t("protocols.status.open")
	if not situation.unlocked then
		status = lockText(situation)
	elseif not situation.isLeader then
		status = Text.t("protocols.status.leader")
	end
	local bonus = ProtocolChoice.percent(Protocols.bonus(situation.ids))
	return {
		toggles = toggles,
		trial = trialOf(situation),
		status = status,
		locked = not situation.unlocked,
		bonus = bonus,
		total = Text.t("protocols.total", { bonus = bonus }),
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
		mine = "unlocked",
		members = { { name = "Ana", standing = "unlocked" } },
	}
	for key, value in pairs(changes) do
		situation[key] = value
	end
	return situation :: any
end

type Tap = { at: number, id: string }
type Answers = { refused: boolean?, merged: boolean? }

-- Taps on toggles against a server that answers each one `delay` ms later, and what the panel shows
-- after everything that happens. `refused` is a server that takes none of them; `merged` is one
-- whose answers reach the client as a single change, with only the last value.
local function play(taps: { Tap }, delay: number, how: Answers?): { string }
	ProtocolChoice.waiting({})
	local mode: Answers = how or {}
	local published = ""
	local shown: { string } = {}
	local answers: { { at: number, text: string } } = {}
	local function publish(text: string)
		if text ~= published then
			published = text
			ProtocolChoice.answered(text)
		end
	end
	local function show()
		table.insert(shown, Protocols.encode(ProtocolChoice.current(published)))
	end
	local function answerUntil(at: number)
		while answers[1] and answers[1].at <= at do
			publish((table.remove(answers, 1) :: any).text)
			show()
		end
	end
	for _, tap in ipairs(taps) do
		answerUntil(tap.at)
		local ids = ProtocolChoice.current(published)
		local text = ProtocolChoice.with(ids, { tap.id }, table.find(ids, tap.id) == nil)
		ProtocolChoice.send(text)
		if not mode.refused then
			table.insert(answers, { at = tap.at + delay, text = text })
		end
		show()
	end
	if mode.merged and #answers > 0 then
		answers = { answers[#answers] }
	end
	answerUntil(math.huge)
	-- The time limit.
	ProtocolChoice.giveUp(ProtocolChoice.waiting())
	show()
	return shown
end

local function testQuickTaps()
	local function check(what: string, taps: { Tap }, delay: number, how: any, wanted: { string })
		local shown = table.concat(play(taps, delay, how), " | ")
		assert(shown == table.concat(wanted, " | "), `{what} showed "{shown}"`)
	end
	local onOff: { Tap } = { { at = 0, id = "horde" }, { at = 100, id = "horde" } }
	check("on and off", onOff, 150, nil, { "horde", "", "", "", "" })
	check("on and off, answered at once", onOff, 150, { merged = true }, { "horde", "", "", "" })
	local other: { Tap } = { onOff[1], onOff[2], { at = 200, id = "steel" } }
	check("on, off and another", other, 150, nil, { "horde", "", "", "steel", "steel", "steel", "steel" })
	check("on, off and another, slowly", other, 500, nil, { "horde", "", "steel", "steel", "steel", "steel", "steel" })
	local back: { Tap } = { { at = 0, id = "horde" }, { at = 50, id = "steel" }, { at = 100, id = "steel" } }
	local kept = { "horde", "horde,steel", "horde", "horde", "horde", "horde", "horde" }
	check("A, A and B, A", back, 150, nil, kept)
	check(
		"A, A and B, A, answered at once",
		back,
		150,
		{ merged = true },
		{ kept[1], kept[2], kept[3], kept[3], kept[3] }
	)
	check("a refusal", onOff, 150, { refused = true }, { "horde", "", "" })
	check("a refusal of one", { onOff[1] }, 150, { refused = true }, { "horde", "" })
end

local function testDraft()
	ProtocolChoice.waiting({})
	ProtocolChoice.send("horde")
	local first = ProtocolChoice.waiting()
	ProtocolChoice.answered("blood")
	assert(#ProtocolChoice.waiting() == 1, "a change nobody asked for here answers nothing")
	ProtocolChoice.send("horde,steel")
	ProtocolChoice.giveUp(first)
	assert(#ProtocolChoice.waiting() == 2, "the limit of an older wait does not end a newer one")
	ProtocolChoice.answered("horde,steel")
	assert(#ProtocolChoice.waiting() == 0, "the answer to the last one covers those before it")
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
	-- Ana is the local player.
	local function status(mine: ProtocolNotice.Standing, beto: ProtocolNotice.Standing?): string
		local members: { ProtocolNotice.Member } = { { name = "Ana", standing = mine } }
		if beto then
			table.insert(members, { name = "Beto", standing = beto })
		end
		local view = ProtocolChoice.view(testSituation({ unlocked = false, mine = mine, members = members }))
		assert(view.locked and not view.toggles[1].enabled, "locked toggles cannot be pressed")
		assert(view.trial and view.trial.enabled, "the trial can")
		return view.status
	end
	assert(status("locked") == "COMPLETA UNA RUN PARA DESBLOQUEAR", "alone")
	assert(status("locked", "unlocked") == "COMPLETA UNA RUN PARA DESBLOQUEAR", "the only one in the group")
	assert(status("unlocked", "locked") == "FALTA LA PRIMERA VICTORIA DE Beto", "somebody else")
	assert(status("locked", "locked") == "FALTA LA PRIMERA VICTORIA DE Ana y Beto", "both")
	assert(status("loading") == "CARGANDO TU PROGRESO…", "not known yet")
	assert(status("unlocked", "loading") == "CARGANDO EL PROGRESO DE Beto…", "nor somebody else's")
	assert(status("unsaved") == "NO PUDIMOS CARGAR TU PROGRESO", "nor today")
	assert(status("unlocked", "unsaved") == "NO PUDIMOS CARGAR EL PROGRESO DE Beto", "nor theirs")
	assert(status("unlocked", "unlocked") == "COMPROBANDO EL PROGRESO…", "never a line that ends without a name")
end

local function testTrial()
	local function trial(changes: { [string]: any }): Trial
		local view = ProtocolChoice.view(testSituation(changes))
		assert(view.trial, "there is a trial every week")
		return view.trial
	end
	local pair = Protocols.weeklyPair(WEEK)
	local first, second = Text.t(`protocol.{pair[1]}.title`), Text.t(`protocol.{pair[2]}.title`)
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
	testQuickTaps()
	testDraft()
	testToggles()
	testLocks()
	testTrial()
end

return ProtocolChoice
