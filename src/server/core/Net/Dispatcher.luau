local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contract = require(Shared.core.Net.Contract)
local Remotes = require(Shared.core.Net.Remotes)

local Telemetry = require(script.Parent.Telemetry)

local RateLimiter = require(script.Parent.RateLimiter)

--[[
	The one place a client->server remote is connected. Rate, phase and argument shapes are
	enforced from the contract before the handler runs, and **a remote with no contract entry
	refuses to connect at all** — a new remote cannot forget its rate limit, because this will not
	wire one without it.

	Each place wires only the remotes the contract says it serves, and `seal` fails when it wired
	too few: the Lobby cannot connect a combat remote, and neither place can forget one of its own.

	Refusals are silent to the sender and recorded by Telemetry. See docs/net-contract.md.
]]

local Dispatcher = {}

type Phase = (Player) -> boolean

-- The features own the phases (is the run live, is this player Downed), and the admin list is
-- the admin feature's. Injected, so the core does not require features.
local deps = nil :: any
local connected: { [string]: boolean } = {}

-- The phases some remote served by `place` names. The Lobby's set is empty: it has no run.
local function phasesNeeded(place: string): { [string]: boolean }
	local needed: { [string]: boolean } = {}
	for _, entry in Contract.remotes do
		if Contract.servedBy(entry, place) then
			for _, phase in Contract.phasesOf(entry) do
				needed[phase] = true
			end
		end
	end
	return needed
end

function Dispatcher.init(dependencies: {
	place: string,
	phases: { [string]: Phase },
	isAdmin: (Player) -> boolean,
})
	-- The same assertions `make test` runs, here too: a misspelt field or phase on an entry that
	-- is never connected would otherwise sit in the contract looking enforced.
	Contract.selfTest()
	-- Both directions, so this cannot start half-wired: a phase this place's remotes name and
	-- nobody answers would refuse every one of them, and an injected one no remote here names is
	-- a predicate that some entry was probably meant to carry and does not.
	local needed = phasesNeeded(dependencies.place)
	for name in needed do
		if type(dependencies.phases[name]) ~= "function" then
			error(`phase {name} is named by a {dependencies.place} remote but Dispatcher.init was not given it`)
		end
	end
	for name in dependencies.phases do
		if not needed[name] then
			error(`Dispatcher.init was given phase {name}, which no {dependencies.place} remote names`)
		end
	end
	deps = dependencies
end

function Dispatcher.connect(name: string, handler: (Player, ...any) -> ())
	local contract = Contract.remotes[name]
	if not contract then
		error(`remote {name} has no entry in the net contract — add one before connecting it`)
	end
	local remote = Remotes[name]
	if not remote then
		error(`remote {name} does not exist in Remotes`)
	end
	assert(deps, "Dispatcher.init must run before anything connects")
	if not Contract.servedBy(contract, deps.place) then
		error(`remote {name} is declared for the {contract.place} place and cannot be connected in {deps.place}`)
	end
	connected[name] = true

	-- Resolved once here rather than per event, and a name with no predicate is an error now
	-- rather than a remote that silently refuses everything in play.
	local phaseNames = Contract.phasesOf(contract)
	local phaseChecks: { Phase } = {}
	for index, phase in phaseNames do
		local check = deps.phases[phase]
		if type(check) ~= "function" then
			error(`remote {name} needs phase {phase}, which Dispatcher.init was not given`)
		end
		phaseChecks[index] = check
	end

	remote.OnServerEvent:Connect(function(player: Player, ...)
		if contract.admin and not deps.isAdmin(player) then
			Telemetry.reject(player, name, "not admin")
			return
		end
		if type(contract.rate) == "number" and not RateLimiter.allow(player, name, contract.rate) then
			Telemetry.reject(player, name, "rate")
			return
		end
		for index, check in phaseChecks do
			if not check(player) then
				Telemetry.reject(player, name, `phase:{phaseNames[index]}`)
				return
			end
		end
		if contract.args then
			-- `select` reads the varargs in place. Packing them into a table just to index
			-- positionally would allocate once per event on the channels that fire hardest,
			-- which are exactly the ones a rate limit is protecting.
			for index, check in ipairs(contract.args) do
				if not check((select(index, ...))) then
					Telemetry.reject(player, name, `arg {index}`)
					return
				end
			end
		end
		handler(player, ...)
	end)
end

-- Call once, after the last `connect`. A remote this place serves and never wired would otherwise
-- be a button that does nothing, on one of the two places only, with no error anywhere.
function Dispatcher.seal()
	assert(deps, "Dispatcher.init must run before seal")
	for name, entry in Contract.remotes do
		if Contract.servedBy(entry, deps.place) and not connected[name] then
			error(`remote {name} is served by the {deps.place} place but was never connected`)
		end
	end
end

return Dispatcher
