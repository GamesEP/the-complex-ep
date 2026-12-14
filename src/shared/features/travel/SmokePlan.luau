--!strict
--[[
	The rule behind the dev-only teleport smoke test: who is allowed to trigger it, and who is
	allowed to be sent back by it. No service in here, so the production refusal is asserted
	offline rather than discovered on a published server. See docs/places.md#the-smoke-test.

	The trigger is **launch data** on the join link — `roblox://…&launchData=smoke-teleport` — and
	both it and the flag that carries the test across the teleport are attacker-controlled: a
	deep link is editable by whoever holds it, and teleport data passes through the client. So the
	whole safety argument is the production refusal, which both halves ask for independently. In
	the develop universe a forged flag costs somebody a ride back to the Lobby; in production it
	must cost nothing at all.
]]

local SmokePlan = {}

-- What the join link carries. Exact match, nothing parsed out of it: launch data is capped at
-- 200 bytes and is free text, so the only safe reading of it is "is it this string".
SmokePlan.LAUNCH_DATA = "smoke-teleport"

-- "launch": arm the automatic party launch. "refused": the player asked for it in a universe
-- where it is not allowed. "ignore": an ordinary join.
export type LobbyDecision = "launch" | "refused" | "ignore"
-- "return": send this player back to the Lobby. "refused" / "ignore" as above.
export type RunDecision = "return" | "refused" | "ignore"

function SmokePlan.lobby(launchData: any, isProduction: boolean): LobbyDecision
	if launchData ~= SmokePlan.LAUNCH_DATA then
		return "ignore"
	end
	return if isProduction then "refused" else "launch"
end

-- `flag` is the arrival's `smoke` field, which `TravelPlan.parseArrival` only ever sets to true.
function SmokePlan.run(flag: boolean?, isProduction: boolean): RunDecision
	if flag ~= true then
		return "ignore"
	end
	return if isProduction then "refused" else "return"
end

function SmokePlan.selfTest()
	assert(SmokePlan.lobby(SmokePlan.LAUNCH_DATA, false) == "launch", "the smoke link arms a launch")
	assert(SmokePlan.lobby(SmokePlan.LAUNCH_DATA, true) == "refused", "production refuses the smoke link")
	assert(SmokePlan.lobby("", false) == "ignore", "an ordinary join has empty launch data")
	assert(SmokePlan.lobby(nil, false) == "ignore", "no launch data is an ordinary join")
	assert(SmokePlan.lobby("smoke-teleport-2", false) == "ignore", "launch data is matched exactly")
	assert(SmokePlan.lobby({ SmokePlan.LAUNCH_DATA }, false) == "ignore", "launch data is a string, nothing else")
	-- An ordinary join in production is not a refusal: only somebody asking for the test is.
	assert(SmokePlan.lobby("", true) == "ignore", "production ignores ordinary joins, it does not report them")

	assert(SmokePlan.run(true, false) == "return", "a flagged arrival is returned")
	assert(SmokePlan.run(true, true) == "refused", "production refuses a forged flag")
	assert(SmokePlan.run(nil, false) == "ignore", "an unflagged arrival is left alone")
	assert(SmokePlan.run(false, false) == "ignore", "only true arms the return")
	assert(SmokePlan.run(nil, true) == "ignore", "production ignores unflagged arrivals")
end

return SmokePlan
