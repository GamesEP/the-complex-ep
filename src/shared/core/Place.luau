--!strict
--[[
	Which place of the experience this server (or client) is running: the Lobby or a Run.

	The game is two places in one universe, built from the same source. Nothing in the code decides
	which one it is — **the place file says so**, in the `Place` attribute its project stamps onto
	`ReplicatedStorage` (`lobby.project.json`, `run.project.json`). The bootstrap reads it once and
	requires the wiring module of that name, so a feature never asks "am I the lobby?": a feature
	that only one place needs is only started by that place.

	Not `game.PlaceId`. A place id is per universe and is 0 for a file opened in Studio, so keying
	on it makes an unpublished place nothing at all. See docs/places.md.
]]

local Attr = require(script.Parent.Attr)

local Place = {}

export type Name = "lobby" | "run"

Place.LOBBY = "lobby" :: Name
Place.RUN = "run" :: Name

local NAMES: { [string]: Name } = { lobby = Place.LOBBY, run = Place.RUN }

-- The stamped value as a place name, or nil for anything that is not one.
function Place.resolve(value: any): Name?
	if type(value) ~= "string" then
		return nil
	end
	return NAMES[value]
end

function Place.isKnown(name: string): boolean
	return NAMES[name] ~= nil
end

local cached: Name? = nil

function Place.current(): Name
	if cached then
		return cached
	end
	-- Resolved here rather than at require time: the pure half above is asserted offline, where
	-- there is no DataModel to ask.
	local stamped = game:GetService("ReplicatedStorage"):GetAttribute(Attr.Game.Place)
	local name: Name? = NAMES[stamped :: string]
	if name == nil then
		-- Loud, because the alternative is a server that starts neither place and says nothing:
		-- no world, no remotes, and every player standing in the void.
		error(
			`ReplicatedStorage has no valid Place attribute (got {tostring(stamped)}).`
				.. " Build the place from lobby.project.json or run.project.json; see docs/places.md."
		)
	end
	cached = name
	return name
end

function Place.selfTest()
	assert(Place.resolve("lobby") == "lobby", "lobby is a place")
	assert(Place.resolve("run") == "run", "run is a place")
	-- Anything else is no place, rather than a default: a default would boot the wrong wiring in
	-- a place file somebody built by hand.
	assert(Place.resolve(nil) == nil, "an unstamped place is not a place")
	assert(Place.resolve("") == nil, "an empty stamp is not a place")
	assert(Place.resolve("hub") == nil, "the old mode name is not a place")
	assert(Place.resolve(1) == nil, "a non-string stamp is not a place")
	assert(Place.isKnown("run") and not Place.isKnown("Run"), "names are case-sensitive")
end

return Place
