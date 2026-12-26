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

-- The trip home from a run: how many teleports are tried before the player is told it failed, and
-- how long after a returning party forms its original leader and order can still be restored.
Config.RETURN_ATTEMPTS = 4
Config.REUNION_SETTLE_SECONDS = 20
-- Failures of one group's trip this close together are retried in one teleport, and a teleport that
-- has neither moved the player nor failed after this long is given up on, so they can ask again.
Config.RETURN_BATCH_SECONDS = 1
Config.RETURN_SILENT_SECONDS = 30
-- How long the way to try again stays up when a trip fails with the next run already going.
Config.RETURN_NOTICE_SECONDS = 15

-- How often a Lobby server says it is still open, and how long that is believed. A Run asks before it
-- sends a group back to it. Three times the interval, so one lost write does not close it.
Config.OPEN_LOBBY_REFRESH_SECONDS = 60
Config.OPEN_LOBBY_EXPIRES_SECONDS = 180

-- How long a Run waits for the rest of an arriving party before starting without them, and the
-- floor under that wait so the first frames of a run are never spent with the world half loaded.
Config.RUN_ARRIVAL_MIN_SECONDS = 1.0
Config.RUN_ARRIVAL_MAX_SECONDS = 6.0

-- The dev-only teleport smoke test (docs/places.md#the-smoke-test). Seconds after a player joins
-- the Lobby with the smoke launch data before their party is launched, and seconds after they
-- arrive in the Run before it sends them back. The first is long enough for the client to load
-- in and the party state to settle; the second is long enough for the run to start and be seen
-- fighting, so the return leg is a return from a live run rather than from a loading screen.
Config.SMOKE_LAUNCH_DELAY = 12
Config.SMOKE_RETURN_DELAY = 20

return Config
