local Config = require(script.Parent.Parent.Config)
local Place = require(script.Parent.Parent.Place)
local Validate = require(script.Parent.Validate)

--[[
	One declaration per client->server remote: how often it may fire, which place serves it, in
	which phases it means anything, and what shape its arguments take. **The Dispatcher refuses to connect a remote that
	has no entry here**, which is what makes forgetting a rate limit impossible rather than merely
	unlikely.

	  rate    calls per second, or "custom" when the handler meters itself
	  place   "lobby" or "run" when only that place serves it; absent when both do
	  phase   one name from PHASES, or a list of them; every one must hold
	  admin   Studio, or a user id in Config.ADMIN_USER_IDS
	  args    positional shape guards from Validate

	`args` is a shape check and nothing more — what a value *means* is the handler's, because the
	handler is the only thing that knows. See docs/net-contract.md.
]]

local Contract = {}

-- Every phase an entry may name. A phase is a question about a run in progress, so every one
-- belongs to the Run place: its wiring injects one predicate per name, from the feature that owns
-- the answer, and the Dispatcher refuses to start when the two sets differ — so a phase renamed
-- here and not there, or wired there and not declared here, fails on the first frame.
--
-- "Is this the Lobby?" is not a phase. That is `place`, answered by which place file is running.
Contract.PHASES = {
	fighting = "a run is live and not paused: not preparing, victory, defeat or a wipe offer"
		.. " (not RunDirector.isPaused)",
	standing = "the sender is not Downed (not ReviveService.isDowned)",
}

local FIELDS = { rate = true, place = true, phase = true, admin = true, args = true }

local RUN = Place.RUN
local LOBBY = Place.LOBBY

Contract.remotes = {
	-- The player's kit. Metered at the shared action rate, which no human pressing a button can
	-- beat; the *game* cooldowns (attack interval, dash, spin) are the handlers' — the contract
	-- only stops a script flooding the channel. The aim is shape-checked here and normalised in
	-- CombatService, because only the handler knows what a direction means. Grabbed, Blocking,
	-- stun and charge state are game rules, not phases, so they stay in the handler too.
	Attack = { place = RUN, rate = Config.ACTION_RATE, phase = { "fighting", "standing" }, args = { Validate.vector3 } },
	-- Hold-to-charge heavy attack: `HeavyCharge(true/false)` opens/cancels the server's heavy charge
	-- clock, and `HeavyAttack(aim)` unleashes the cleave once the server confirms full charge.
	--
	-- These and `Block` are `standing` but not `fighting`: each carries a *release*, and nothing
	-- cancels a guard or a charge when the run pauses (a victory, a wipe offer), so refusing the
	-- release would leave the player guarding or charging behind the result screen. Their press
	-- half is refused while paused by CombatService instead. Downed already clears both.
	HeavyCharge = { place = RUN, rate = Config.ACTION_RATE, phase = "standing", args = { Validate.boolean } },
	HeavyAttack = { place = RUN, rate = Config.ACTION_RATE, phase = "standing", args = { Validate.vector3 } },
	Dash = { place = RUN, rate = Config.ACTION_RATE, phase = { "fighting", "standing" } },
	Spin = { place = RUN, rate = Config.ACTION_RATE, phase = { "fighting", "standing" } },
	-- Sobrecarga (CD-08): spend a full meter. Whether the player owns it and the meter is full is the
	-- handler's to decide.
	Overcharge = { place = RUN, rate = 2, phase = { "fighting", "standing" } },
	Stinger = {
		place = RUN,
		rate = Config.ACTION_RATE,
		phase = { "fighting", "standing" },
		args = { Validate.vector3 },
	},
	OverDrive = {
		place = RUN,
		rate = Config.ACTION_RATE,
		phase = { "fighting", "standing" },
		args = { Validate.vector3 },
	},
	-- Boolean press/release for guard & parry (`true` raises guard, `false` lowers it).
	Block = { place = RUN, rate = Config.ACTION_RATE, phase = "standing", args = { Validate.boolean } },
	-- Rapid attack presses while trapped by a grabber; metered separately so 10 quick presses
	-- feel responsive without opening an unbounded channel. No phase: being the grab's target is
	-- the gate, and a grab held through a pause still counts presses.
	GrabEscape = { place = RUN, rate = Config.GRAB_ESCAPE_RATE },
	-- Difficulty and StartRun mean something in both places, so they name neither: the Lobby wires
	-- them to the party (PartyService), a Run wires them to its start screen (RunDirector).
	ChooseDifficulty = { rate = 4, args = { Validate.string } },
	StartRun = { rate = 2 },
	RetryRun = { place = RUN, rate = 2 },
	ReturnToHub = { place = RUN, rate = 2 },
	-- Gated by ReviveService's own wipe offer, which only a run can open.
	SurrenderWipe = { place = RUN, rate = 4 },
	-- "My purchase window opened / closed". It only stops the wipe countdown, and never for longer than
	-- WIPE_REVIVE_PAUSE_MAX_SECONDS: what was bought arrives as a receipt.
	ReviveWindow = { place = RUN, rate = 4, args = { Validate.boolean } },
	-- Whether there is one saved is read from the profile.
	UseGroupRevive = { place = RUN, rate = 4 },
	-- Hub & Co-op Party actions (docs/hub-and-party.md).
	CreateParty = { place = LOBBY, rate = 4, args = { Validate.string } },
	SetPartyPrivacy = { place = LOBBY, rate = 4, args = { Validate.string } },
	JoinParty = { place = LOBBY, rate = 4, args = { Validate.string } },
	InvitePlayer = { place = LOBBY, rate = 4, args = { Validate.number } },
	RespondInvite = { place = LOBBY, rate = 4, args = { Validate.string, Validate.boolean } },
	LeaveParty = { place = LOBBY, rate = 4 },
	KickMember = { place = LOBBY, rate = 4, args = { Validate.number } },
	-- The whole choice at once, comma-separated. Above the others: six toggles can be tapped in a second.
	SetProtocols = { place = LOBBY, rate = 8, args = { Validate.string } },
	-- Permanent unlocks by catalogue id (docs/progression.md). Whether the id exists, is open and can be
	-- afforded is ProgressionService's.
	BuyTreeNode = { place = LOBBY, rate = 4, args = { Validate.string } },
	BuyUnlockable = { place = LOBBY, rate = 4, args = { Validate.string } },
	BuyPerk = { place = LOBBY, rate = 4, args = { Validate.string } },
	-- (slot, blessing id or ""). No phase: it means something in the Lobby and on the result screen, and
	-- BlessingService refuses it during a run.
	ArmBlessing = { rate = 4, args = { Validate.string, Validate.string } },
	-- Zero-pause 1-of-3 upgrade picks (offerId, cardIndex [, slotIndex]). No phase: an open offer
	-- is the gate, and UpgradeService is what knows whether one is open.
	PickUpgrade = { place = RUN, rate = 6, args = { Validate.number, Validate.number } },
	ReplaceAbility = { place = RUN, rate = 6, args = { Validate.number, Validate.number, Validate.number } },
	-- The offer to swap (offerId). Whether it can be, and whether a reroll is left, is the pool's.
	RerollUpgrade = { place = RUN, rate = 4, args = { Validate.number } },
	-- Every active ability added to the 9-ability upgrade pool.
	UseAbility = {
		place = RUN,
		rate = Config.ACTION_RATE,
		phase = { "fighting", "standing" },
		args = { Validate.string, Validate.vector3 },
	},

	-- What the settings window saves (docs/controls.md). Both places, no phase: editable in the Lobby,
	-- StartScreen, mid-Run, or RunResult; applied field by field by `ControlSettingsService`. Twice what
	-- the sliders send at most (`PREFERENCE_SEND_DELAY`), because the scheme buttons share it and a
	-- dropped patch is not sent again.
	SetControlSettings = { rate = 8, args = { Validate.table } },

	-- A client saying what broke on it. Metered hard and shape-checked twice — once here as a
	-- table, once field by field in LogSink — because unlike every other remote in this file it
	-- ends up in persistent storage, and a channel a client can write to a DataStore through is
	-- one an exploiter will try to fill.
	Diagnostic = { rate = Config.DIAG_CLIENT_RATE, args = { Validate.table } },

	-- In-game admin dev/debug commands (action, payload). `admin = true` makes Dispatcher reject
	-- non-admins silently before DebugService ever sees the call; DebugService additionally blocks
	-- production unless `Config.DEBUG_ALLOW_IN_PRODUCTION` is explicitly enabled.
	AdminCommand = {
		place = RUN,
		rate = Config.DEBUG_ADMIN_RATE,
		admin = true,
		args = { Validate.string, Validate.table },
	},
}

-- Whether `place` serves this entry: its own remotes plus the ones both places share.
function Contract.servedBy(entry: { place: string? }, place: string): boolean
	return entry.place == nil or entry.place == place
end

-- An entry's phases as a list, whichever of the two spellings it used.
function Contract.phasesOf(entry: { phase: (string | { string })? }): { string }
	local phase = entry.phase
	if phase == nil then
		return {}
	end
	if type(phase) == "string" then
		return { phase }
	end
	return phase
end

function Contract.selfTest()
	for name, description in Contract.PHASES do
		assert(type(name) == "string" and type(description) == "string", "PHASES maps a name to what it means")
	end

	for remote, entry in Contract.remotes do
		for field in entry do
			-- `role` lived here once and nothing used it; an unknown field is either that coming
			-- back or a typo (`phases`) that the Dispatcher would otherwise silently ignore.
			assert(FIELDS[field], `{remote} has unknown contract field "{field}"`)
		end
		assert(
			entry.rate == "custom" or (type(entry.rate) == "number" and entry.rate > 0),
			`{remote} needs a positive rate or "custom"`
		)
		assert(entry.place == nil or Place.isKnown(entry.place), `{remote} names unknown place "{entry.place}"`)
		assert(entry.phase == nil or type(entry.phase) == "string" or type(entry.phase) == "table", `{remote} phase`)
		local phases = Contract.phasesOf(entry)
		assert(entry.phase == nil or #phases > 0, `{remote} declares an empty phase list`)
		local seen = {}
		for _, phase in phases do
			assert(Contract.PHASES[phase], `{remote} names unknown phase "{phase}"`)
			assert(not seen[phase], `{remote} names phase "{phase}" twice`)
			seen[phase] = true
		end
		-- Phases are answered by the Run's features, so the Lobby has no predicate to give one.
		assert(#phases == 0 or entry.place == RUN, `{remote} names a phase, so it must be place = "run"`)
		if entry.args then
			for index, check in entry.args do
				assert(type(check) == "function", `{remote} arg {index} is not a Validate guard`)
			end
		end
	end

	local single = Contract.phasesOf({ phase = "standing" })
	assert(#single == 1 and single[1] == "standing", "a single phase name reads as a one-item list")
	assert(#Contract.phasesOf({}) == 0, "no phase reads as an empty list")

	assert(Contract.servedBy({ place = RUN }, RUN), "a place serves its own remotes")
	assert(not Contract.servedBy({ place = RUN }, LOBBY), "and not the other place's")
	assert(Contract.servedBy({}, RUN) and Contract.servedBy({}, LOBBY), "a remote with no place is served by both")
end

return Contract
