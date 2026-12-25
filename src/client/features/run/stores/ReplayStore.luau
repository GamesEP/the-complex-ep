--!strict
--[[
	What the result screen says about playing again or going back to the Lobby: each player's status,
	what the two buttons read and whether they can be pressed (plans/gdd/ui.md, RunResult).

	Every answer is the server's, read from the attributes. The only state kept here is how long the
	leave button ignores presses: a second "leave" sends the player home alone and at once, so a double
	click must not count as two.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Charm = require(ReplicatedStorage:WaitForChild("Packages").charm)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)

local ReplayStore = {}

-- `choice` and `trip` are `Attr.Player.ReplayChoice` and `Attr.Player.ReturnTrip`, "" when absent.
export type Situation = {
	-- More than one player in the server.
	isGroup: boolean,
	choice: string,
	trip: string,
	-- `Attr.World.ReplayEndsAt`.
	endsAt: number,
	-- Somebody else is on their way to the Lobby.
	othersGoing: boolean,
	leaveHeld: boolean,
}

export type Button = {
	label: string,
	enabled: boolean,
	-- The seconds left go after the label.
	countdown: boolean,
}

-- After the server has the first "leave", before a second one may be sent.
ReplayStore.LEAVE_HOLD_SECONDS = 1
-- After a press the server has not answered: it may still arrive, or have been refused.
ReplayStore.UNANSWERED_SECONDS = 3

-- When the leave button takes presses again, by `os.clock`; 0 when it does already.
ReplayStore.leaveHeldUntil = Charm.atom(0)

function ReplayStore.leavePressed(now: number)
	ReplayStore.leaveHeldUntil(now + ReplayStore.UNANSWERED_SECONDS)
end

function ReplayStore.leaveConfirmed(now: number)
	ReplayStore.leaveHeldUntil(now + ReplayStore.LEAVE_HOLD_SECONDS)
end

-- The pause that lasted until `heldUntil` is over. Does nothing if a later one has replaced it.
function ReplayStore.releaseLeave(heldUntil: number)
	if ReplayStore.leaveHeldUntil() == heldUntil then
		ReplayStore.leaveHeldUntil(0)
	end
end

function ReplayStore.isReady(choice: string, trip: string): boolean
	return choice == "again" and trip ~= "going"
end

function ReplayStore.status(choice: string, trip: string): string
	if trip == "going" or choice == "leave" then
		return Text.t("result.status.leaving")
	end
	return Text.t(if ReplayStore.isReady(choice, trip) then "result.status.ready" else "result.status.choosing")
end

-- "again" with no deadline is a vote that has its result: the next run is about to start.
local function isStarting(s: Situation): boolean
	return s.choice == "again" and s.endsAt == 0
end

function ReplayStore.again(s: Situation): Button
	if s.trip == "going" then
		return { label = Text.t("result.travelling"), enabled = false, countdown = false }
	elseif isStarting(s) then
		return { label = Text.t("result.loading"), enabled = false, countdown = false }
	end
	return {
		label = Text.t(if s.isGroup then "result.again" else "result.again.solo"),
		enabled = s.choice ~= "again",
		countdown = s.isGroup and s.endsAt > 0,
	}
end

function ReplayStore.leave(s: Situation): Button
	if s.trip == "going" then
		return { label = Text.t("result.travelling"), enabled = false, countdown = false }
	end
	local leavesNow = s.isGroup and s.choice == "leave" and not s.leaveHeld
	return {
		label = Text.t(if leavesNow then "result.leave.now" else "result.leave"),
		enabled = not s.leaveHeld,
		countdown = false,
	}
end

-- Whether Return or the gamepad's A means "again" with no button focused. Only alone: in a group it
-- would take back a "leave" the player had already given.
function ReplayStore.confirmsAgain(s: Situation): boolean
	return not s.isGroup and s.choice ~= "leave" and not s.leaveHeld and ReplayStore.again(s).enabled
end

-- The line above the buttons, when there is something they do not say.
function ReplayStore.note(s: Situation): string?
	-- A new answer clears the failure: the attribute keeps it until the next trip or run.
	if s.trip == "failed" and s.choice == "" then
		return Text.t("result.leaveFailed")
	elseif isStarting(s) and s.othersGoing then
		return Text.t("result.waiting")
	end
	return nil
end

function ReplayStore.secondsLeft(endsAt: number, now: number): number
	return math.clamp(math.ceil(endsAt - now), 0, Config.REPLAY_VOTE_SECONDS)
end

local function testScreen()
	-- For each state: the two buttons ("-" cannot be pressed, "#" shows the seconds) and the note.
	local function check(name: string, given: { [string]: any }, again: string, leave: string, note: string?)
		local s: any = { isGroup = true, choice = "", trip = "", endsAt = 100, othersGoing = false, leaveHeld = false }
		for key, value in pairs(given) do
			s[key] = value
		end
		local function describe(button: Button): string
			return `{if button.enabled then "" else "-"}{button.label}{if button.countdown then "#" else ""}`
		end
		local got = { describe(ReplayStore.again(s)), describe(ReplayStore.leave(s)), ReplayStore.note(s) or "" }
		local expected = { again, leave, note or "" }
		for i = 1, 3 do
			assert(got[i] == expected[i], `{name}: got "{got[i]}", expected "{expected[i]}"`)
		end
	end

	local RETRY, TOGETHER, LOBBY = "REINTENTAR RUN", "OTRA VEZ JUNTOS", "VOLVER AL LOBBY"
	local FAILED = "No se pudo volver al Lobby. Inténtalo de nuevo."
	local WAITING = "Esperando a que los demás vuelvan al Lobby…"

	check("solo", { isGroup = false, endsAt = 0 }, RETRY, LOBBY)
	check("solo, starting", { isGroup = false, endsAt = 0, choice = "again" }, "-CARGANDO…", LOBBY)
	check("solo, trip failed", { isGroup = false, endsAt = 0, trip = "failed" }, RETRY, LOBBY, FAILED)

	check("choosing", {}, `{TOGETHER}#`, LOBBY)
	check("chose again", { choice = "again" }, `-{TOGETHER}#`, LOBBY)
	check("chose leave, just now", { choice = "leave", leaveHeld = true }, `{TOGETHER}#`, `-{LOBBY}`)
	check("chose leave", { choice = "leave" }, `{TOGETHER}#`, "SALIR YA")
	check("pressed leave, no answer yet", { leaveHeld = true }, `{TOGETHER}#`, `-{LOBBY}`)
	check("everyone else is leaving", { endsAt = 0, othersGoing = true }, TOGETHER, LOBBY)
	check("going", { choice = "leave", trip = "going" }, "-VIAJANDO…", "-VIAJANDO…")
	check("trip failed", { trip = "failed" }, `{TOGETHER}#`, LOBBY, FAILED)
	check("trip failed, answered since", { trip = "failed", choice = "leave" }, `{TOGETHER}#`, "SALIR YA")
	check("waiting", { choice = "again", endsAt = 0, othersGoing = true }, "-CARGANDO…", LOBBY, WAITING)
	check("starting", { choice = "again", endsAt = 0 }, "-CARGANDO…", LOBBY)
	check("leavers go before the result", { choice = "again", othersGoing = true }, `-{TOGETHER}#`, LOBBY)
end

local function testLeaveHold()
	local held = ReplayStore.leaveHeldUntil
	ReplayStore.leavePressed(10)
	local unanswered = held()
	assert(unanswered == 10 + ReplayStore.UNANSWERED_SECONDS, "a slow answer does not let a second press through")
	ReplayStore.leaveConfirmed(10.2)
	assert(held() == 10.2 + ReplayStore.LEAVE_HOLD_SECONDS, "the pause counts from the answer")
	ReplayStore.releaseLeave(unanswered)
	assert(held() > 0, "the end of an older pause does not cut this one short")
	ReplayStore.releaseLeave(held())
	assert(held() == 0, "and then the button works again")
end

local function testShortcut()
	local function confirms(isGroup: boolean, choice: string, trip: string, leaveHeld: boolean): boolean
		return ReplayStore.confirmsAgain({
			isGroup = isGroup,
			choice = choice,
			trip = trip,
			endsAt = 0,
			othersGoing = false,
			leaveHeld = leaveHeld,
		})
	end
	assert(confirms(false, "", "", false), "alone, the key plays again")
	assert(confirms(false, "", "failed", false), "also after a trip that failed")
	assert(not confirms(false, "leave", "", false), "but not after answering leave")
	assert(not confirms(false, "", "", true), "nor while that answer is on its way")
	assert(not confirms(false, "leave", "going", false), "nor on the way home")
	assert(not confirms(true, "", "", false), "in a group only the focused button answers")
	assert(not confirms(true, "leave", "", false), "so it never takes back a leave")
end

function ReplayStore.selfTest()
	assert(ReplayStore.status("", "") == "ELIGIENDO…", "no answer yet")
	assert(ReplayStore.status("again", "") == "LISTO", "stays")
	assert(ReplayStore.status("leave", "") == "VUELVE AL LOBBY", "will leave")
	assert(ReplayStore.status("", "going") == "VUELVE AL LOBBY", "is leaving")
	assert(ReplayStore.status("", "failed") == "ELIGIENDO…", "could not leave, and is asked again")

	assert(ReplayStore.secondsLeft(100, 70.4) == 30, "a started second counts whole")
	assert(ReplayStore.secondsLeft(100, 101) == 0, "never below 0")
	assert(ReplayStore.secondsLeft(100, 60) == Config.REPLAY_VOTE_SECONDS, "nor above the whole vote")

	testScreen()
	testShortcut()
	testLeaveHold()
end

return ReplayStore
