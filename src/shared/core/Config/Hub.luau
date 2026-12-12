-- Lobby, Party & Private Run Server tunables (`plans/gdd/systems.md`, docs/hub-and-party.md).
--
-- The Hub room itself — its geometry, its spawn, its lighting — is not here: it is authored in
-- Studio in the Lobby place and pulled into `places/lobby/` (docs/places.md).
local Config = {}

-- Maximum concurrent players in a single public Lobby server (each sees an isolated empty Hub).
Config.HUB_MAX_PLAYERS = 24

-- Co-op party capacity (1-4 players) and private-party invitation timeout.
Config.PARTY_MAX_PLAYERS = 4
Config.PARTY_INVITE_SECONDS = 20

-- Minimum wait between retry attempts after a failed live TeleportService call.
Config.TELEPORT_RETRY_COOLDOWN = 2

-- How long a Run waits for the rest of an arriving party before starting without them, and the
-- floor under that wait so the first frames of a run are never spent with the world half loaded.
Config.RUN_ARRIVAL_MIN_SECONDS = 1.0
Config.RUN_ARRIVAL_MAX_SECONDS = 6.0

return Config
