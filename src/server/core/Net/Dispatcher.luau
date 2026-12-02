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

	Refusals are silent to the sender and recorded by Telemetry. See docs/net-contract.md.
]]

local Dispatcher = {}

type Phase = (Player) -> boolean

-- The features own the phases (is this the Hub, is the run live, is this player Downed), and the
-- admin list is the admin feature's. Injected, so the core does not require features.
local deps = nil :: any

function Dispatcher.init(dependencies: { phases: { [string]: Phase }, isAdmin: (Player) -> boolean })
	-- The same assertions `make test` runs, here too: a misspelt field or phase on an entry that
	-- is never connected would otherwise sit in the contract looking enforced.
	Contract.selfTest()
	-- Both directions, so this cannot start half-wired: a declared phase nobody answers would
	-- refuse every remote naming it, and an injected one nobody declared is a predicate that
	-- some entry was probably meant to name and does not.
	for name in Contract.PHASES do
		if type(dependencies.phases[name]) ~= "function" then
			error(`phase {name} is declared in the net contract but Dispatcher.init was not given it`)
		end
	end
	for name in dependencies.phases do
		if not Contract.PHASES[name] then
			error(`Dispatcher.init was given phase {name}, which the net contract does not declare`)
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

return Dispatcher
