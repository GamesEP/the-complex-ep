--!strict
--[[
	Whether a server is the Hub or a Run, from nothing but the ids that decide it.

	`RunTeleport.currentServerMode` reads the live values (`game.PlaceId`, `game.PrivateServerId`,
	the universe's registered place ids, Studio, `Config.STUDIO_START_IN_HUB`) and asks this. Kept
	apart so the rule is asserted offline: getting it wrong sends a whole party into a lobby, or a
	lobby into combat, and only on a published server. See docs/hub-and-party.md.
]]

local ServerMode = {}

export type Mode = "hub" | "run"

function ServerMode.resolve(
	placeId: number,
	privateServerId: string,
	hubPlaceId: number,
	runPlaceId: number,
	isStudio: boolean,
	studioStartInHub: boolean
): Mode
	if runPlaceId > 0 and placeId == runPlaceId then
		return "run"
	end
	-- A reserved server is how a party arrives in a Run. On the Hub place it is still the Hub: a
	-- private server of the lobby is a lobby.
	if privateServerId ~= "" and (hubPlaceId == 0 or placeId ~= hubPlaceId) then
		return "run"
	end
	if hubPlaceId > 0 and placeId == hubPlaceId then
		return "hub"
	end
	if isStudio then
		return if studioStartInHub then "hub" else "run"
	end
	-- A published universe with no ids registered falls back to the Hub, which is the mode that
	-- starts no combat on its own.
	return "hub"
end

function ServerMode.selfTest()
	local HUB, RUN = 1001, 2002
	local OTHER = 3003

	-- The Run place is a Run, whatever else is true of it.
	assert(ServerMode.resolve(RUN, "", HUB, RUN, false, true) == "run", "the Run place is a Run")
	assert(ServerMode.resolve(RUN, "abc", HUB, RUN, false, true) == "run", "a reserved Run place is a Run")
	assert(ServerMode.resolve(RUN, "", HUB, RUN, true, true) == "run", "the Run place in Studio is a Run")

	-- A reserved server in a universe that registered no ids is a Run: that is how a single-place
	-- universe still gets its party out of the lobby.
	assert(ServerMode.resolve(OTHER, "abc", 0, 0, false, true) == "run", "reserved server, no ids registered")
	assert(ServerMode.resolve(OTHER, "abc", HUB, 0, false, true) == "run", "reserved server off the Hub place")

	-- The Hub place is the Hub, public or private, published or in Studio.
	assert(ServerMode.resolve(HUB, "", HUB, RUN, false, false) == "hub", "the Hub place is the Hub")
	assert(ServerMode.resolve(HUB, "abc", HUB, RUN, false, false) == "hub", "a private server on the Hub place")
	assert(ServerMode.resolve(HUB, "", HUB, RUN, true, false) == "hub", "the Hub place in Studio ignores the flag")

	-- Studio with nothing registered follows STUDIO_START_IN_HUB both ways.
	assert(ServerMode.resolve(0, "", 0, 0, true, true) == "hub", "Studio, STUDIO_START_IN_HUB = true")
	assert(ServerMode.resolve(0, "", 0, 0, true, false) == "run", "Studio, STUDIO_START_IN_HUB = false")

	-- A published universe nobody registered is the Hub, and the Studio flag does not reach it.
	assert(ServerMode.resolve(OTHER, "", 0, 0, false, false) == "hub", "unregistered universe")
	assert(ServerMode.resolve(OTHER, "", 0, 0, false, true) == "hub", "unregistered universe, flag set")
end

return ServerMode
