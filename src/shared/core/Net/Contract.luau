local Config = require(script.Parent.Parent.Config)
local Validate = require(script.Parent.Validate)

--[[
	One declaration per client->server remote: how often it may fire, who may fire it, in which
	phase, and what shape its arguments take. **The Dispatcher refuses to connect a remote that
	has no entry here**, which is what makes forgetting a rate limit impossible rather than merely
	unlikely.

	  rate    calls per second, or "custom" when the handler meters itself
	  role    the only role the remote means anything from
	  phase   "playing" or "inRound"
	  admin   Studio, or a user id in Config.ADMIN_USER_IDS
	  args    positional shape guards from Validate

	`args` is a shape check and nothing more — what a value *means* is the handler's, because the
	handler is the only thing that knows. See docs/net-contract.md.
]]

return {
	-- The player's kit. Metered at the shared action rate, which no human pressing a button can
	-- beat; the *game* cooldowns (attack interval, dash, spin) are the handlers' — the contract
	-- only stops a script flooding the channel. The aim is shape-checked here and normalised in
	-- CombatService, because only the handler knows what a direction means.
	Attack = { rate = Config.ACTION_RATE, args = { Validate.vector3 } },
	-- Hold-to-charge heavy attack: `HeavyCharge(true/false)` opens/cancels the server's heavy charge
	-- clock, and `HeavyAttack(aim)` unleashes the cleave once the server confirms full charge.
	HeavyCharge = { rate = Config.ACTION_RATE, args = { Validate.boolean } },
	HeavyAttack = { rate = Config.ACTION_RATE, args = { Validate.vector3 } },
	Dash = { rate = Config.ACTION_RATE },
	Spin = { rate = Config.ACTION_RATE },
	Stinger = { rate = Config.ACTION_RATE, args = { Validate.vector3 } },
	OverDrive = { rate = Config.ACTION_RATE, args = { Validate.vector3 } },
	-- Boolean press/release for guard & parry (`true` raises guard, `false` lowers it).
	Block = { rate = Config.ACTION_RATE, args = { Validate.boolean } },
	-- Rapid attack presses while trapped by a grabber; metered separately so 10 quick presses
	-- feel responsive without opening an unbounded channel.
	GrabEscape = { rate = Config.GRAB_ESCAPE_RATE },
	-- Start screen / Hub difficulty, run start/retry, wipe surrender, and return-to-hub.
	ChooseDifficulty = { rate = 4, args = { Validate.string } },
	StartRun = { rate = 2 },
	RetryRun = { rate = 2 },
	ReturnToHub = { rate = 2 },
	SurrenderWipe = { rate = 4 },
	-- Hub & Co-op Party actions (docs/hub-and-party.md).
	CreateParty = { rate = 4, args = { Validate.string } },
	SetPartyPrivacy = { rate = 4, args = { Validate.string } },
	JoinParty = { rate = 4, args = { Validate.string } },
	InvitePlayer = { rate = 4, args = { Validate.number } },
	RespondInvite = { rate = 4, args = { Validate.string, Validate.boolean } },
	LeaveParty = { rate = 4 },
	KickMember = { rate = 4, args = { Validate.number } },
	-- Zero-pause 1-of-3 upgrade picks (offerId, cardIndex [, slotIndex]).
	PickUpgrade = { rate = 6, args = { Validate.number, Validate.number } },
	ReplaceAbility = { rate = 6, args = { Validate.number, Validate.number, Validate.number } },
	-- Every active ability added to the 9-ability upgrade pool.
	UseAbility = { rate = Config.ACTION_RATE, args = { Validate.string, Validate.vector3 } },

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
