local Config = require(script.Parent.Parent.Config)
local Validate = require(script.Parent.Validate)

--[[
	One declaration per client->server remote: how often it may fire, in which phases it means
	anything, and what shape its arguments take. **The Dispatcher refuses to connect a remote that
	has no entry here**, which is what makes forgetting a rate limit impossible rather than merely
	unlikely.

	  rate    calls per second, or "custom" when the handler meters itself
	  phase   one name from PHASES, or a list of them; every one must hold
	  admin   Studio, or a user id in Config.ADMIN_USER_IDS
	  args    positional shape guards from Validate

	`args` is a shape check and nothing more — what a value *means* is the handler's, because the
	handler is the only thing that knows. See docs/net-contract.md.
]]

local Contract = {}

-- Every phase an entry may name. The bootstrap injects one predicate per name, from the feature
-- that owns the answer, and the Dispatcher refuses to start when the two sets differ — so a phase
-- renamed here and not there, or wired there and not declared here, fails on the first frame.
Contract.PHASES = {
	hub = "this server is the Hub (HubService.isHub)",
	run = "this server is a Run, whatever state the run is in (not HubService.isHub)",
	fighting = "a run is live and not paused: not Hub, preparing, victory, defeat or a wipe offer"
		.. " (not RunDirector.isPaused)",
	standing = "the sender is not Downed (not ReviveService.isDowned)",
}

local FIELDS = { rate = true, phase = true, admin = true, args = true }

Contract.remotes = {
	-- The player's kit. Metered at the shared action rate, which no human pressing a button can
	-- beat; the *game* cooldowns (attack interval, dash, spin) are the handlers' — the contract
	-- only stops a script flooding the channel. The aim is shape-checked here and normalised in
	-- CombatService, because only the handler knows what a direction means. Grabbed, Blocking,
	-- stun and charge state are game rules, not phases, so they stay in the handler too.
	Attack = { rate = Config.ACTION_RATE, phase = { "fighting", "standing" }, args = { Validate.vector3 } },
	-- Hold-to-charge heavy attack: `HeavyCharge(true/false)` opens/cancels the server's heavy charge
	-- clock, and `HeavyAttack(aim)` unleashes the cleave once the server confirms full charge.
	--
	-- These and `Block` are `standing` but not `fighting`: each carries a *release*, and nothing
	-- cancels a guard or a charge when the run pauses (a victory, a wipe offer), so refusing the
	-- release would leave the player guarding or charging behind the result screen. Their press
	-- half is refused while paused by CombatService instead. Downed already clears both.
	HeavyCharge = { rate = Config.ACTION_RATE, phase = "standing", args = { Validate.boolean } },
	HeavyAttack = { rate = Config.ACTION_RATE, phase = "standing", args = { Validate.vector3 } },
	Dash = { rate = Config.ACTION_RATE, phase = { "fighting", "standing" } },
	Spin = { rate = Config.ACTION_RATE, phase = { "fighting", "standing" } },
	-- Sobrecarga (CD-08): spend a full meter. Whether the player owns it and the meter is full is the
	-- handler's to decide.
	Overcharge = { rate = 2, phase = { "fighting", "standing" } },
	Stinger = { rate = Config.ACTION_RATE, phase = { "fighting", "standing" }, args = { Validate.vector3 } },
	OverDrive = { rate = Config.ACTION_RATE, phase = { "fighting", "standing" }, args = { Validate.vector3 } },
	-- Boolean press/release for guard & parry (`true` raises guard, `false` lowers it).
	Block = { rate = Config.ACTION_RATE, phase = "standing", args = { Validate.boolean } },
	-- Rapid attack presses while trapped by a grabber; metered separately so 10 quick presses
	-- feel responsive without opening an unbounded channel. No phase: being the grab's target is
	-- the gate, and a grab held through a pause still counts presses.
	GrabEscape = { rate = Config.GRAB_ESCAPE_RATE },
	-- Difficulty and StartRun mean something in both places — the Hub forwards them to the party,
	-- a Run's start screen acts on them — so they carry no phase; RunDirector branches on it.
	ChooseDifficulty = { rate = 4, args = { Validate.string } },
	StartRun = { rate = 2 },
	RetryRun = { rate = 2, phase = "run" },
	ReturnToHub = { rate = 2, phase = "run" },
	-- Gated by ReviveService's own wipe offer, which only a run can open.
	SurrenderWipe = { rate = 4 },
	-- Hub & Co-op Party actions (docs/hub-and-party.md).
	CreateParty = { rate = 4, phase = "hub", args = { Validate.string } },
	SetPartyPrivacy = { rate = 4, phase = "hub", args = { Validate.string } },
	JoinParty = { rate = 4, phase = "hub", args = { Validate.string } },
	InvitePlayer = { rate = 4, phase = "hub", args = { Validate.number } },
	RespondInvite = { rate = 4, phase = "hub", args = { Validate.string, Validate.boolean } },
	LeaveParty = { rate = 4, phase = "hub" },
	KickMember = { rate = 4, phase = "hub", args = { Validate.number } },
	-- Zero-pause 1-of-3 upgrade picks (offerId, cardIndex [, slotIndex]). No phase: an open offer
	-- is the gate, and UpgradeService is what knows whether one is open.
	PickUpgrade = { rate = 6, args = { Validate.number, Validate.number } },
	ReplaceAbility = { rate = 6, args = { Validate.number, Validate.number, Validate.number } },
	-- Every active ability added to the 9-ability upgrade pool.
	UseAbility = {
		rate = Config.ACTION_RATE,
		phase = { "fighting", "standing" },
		args = { Validate.string, Validate.vector3 },
	},

	-- Player control-scheme preferences (docs/controls.md). No phase: editable in Hub, StartScreen,
	-- mid-Run, or RunResult; applied field by field by `ControlSchemes.merge` in `ControlSettingsService`.
	SetControlSettings = { rate = 4, args = { Validate.table } },

	-- A client saying what broke on it. Metered hard and shape-checked twice — once here as a
	-- table, once field by field in LogSink — because unlike every other remote in this file it
	-- ends up in persistent storage, and a channel a client can write to a DataStore through is
	-- one an exploiter will try to fill.
	Diagnostic = { rate = Config.DIAG_CLIENT_RATE, args = { Validate.table } },

	-- In-game admin dev/debug commands (action, payload). `admin = true` makes Dispatcher reject
	-- non-admins silently before DebugService ever sees the call; DebugService additionally blocks
	-- production unless `Config.DEBUG_ALLOW_IN_PRODUCTION` is explicitly enabled.
	AdminCommand = { rate = Config.DEBUG_ADMIN_RATE, admin = true, args = { Validate.string, Validate.table } },
}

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
		assert(entry.phase == nil or type(entry.phase) == "string" or type(entry.phase) == "table", `{remote} phase`)
		local phases = Contract.phasesOf(entry)
		assert(entry.phase == nil or #phases > 0, `{remote} declares an empty phase list`)
		local seen = {}
		for _, phase in phases do
			assert(Contract.PHASES[phase], `{remote} names unknown phase "{phase}"`)
			assert(not seen[phase], `{remote} names phase "{phase}" twice`)
			seen[phase] = true
		end
		-- A remote that needs both is one nothing can ever send.
		assert(not (seen.hub and (seen.run or seen.fighting)), `{remote} can never be in the Hub and a run at once`)
		if entry.args then
			for index, check in entry.args do
				assert(type(check) == "function", `{remote} arg {index} is not a Validate guard`)
			end
		end
	end

	local single = Contract.phasesOf({ phase = "hub" })
	assert(#single == 1 and single[1] == "hub", "a single phase name reads as a one-item list")
	assert(#Contract.phasesOf({}) == 0, "no phase reads as an empty list")
end

return Contract
