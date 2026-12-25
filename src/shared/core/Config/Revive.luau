-- Co-op Downed & Ally Revive tunables (`plans/gdd/systems.md`, `plans/roadmap.md HS-04 / HS-28..HS-30`).
local Config = {}

-- Seconds a standing ally must stay inside the downed player's revive ring to revive them.
Config.ALLY_REVIVE_SECONDS = 5
-- Horizontal proximity radius (studs) around a downed ally to channel revive.
Config.ALLY_REVIVE_RADIUS = 8
-- Fraction of MaxHealth restored upon ally revive (50%).
Config.ALLY_REVIVE_HEALTH_FRACTION = 0.5
-- Brief invulnerability grace period immediately after standing back up.
Config.ALLY_REVIVE_IMMUNITY_SECONDS = 2.0
-- Bonus revive speed per additional standing helper inside the ring beyond the first (1 helper = 1.0x = exact 5 s).
Config.ALLY_REVIVE_EXTRA_HELPER_BONUS = 0.35

-- Countdown (seconds) shown when the whole squad (or solo player) goes Downed before ending the run
-- with the death screen (`plans/gdd/systems.md`: 20 s wipe-revive offer / surrender window).
Config.WIPE_REVIVE_SECONDS = 20
-- How long the countdown can stop, in total, while members have a purchase window open. Per wipe, so
-- opening more windows, or never closing one, holds the group no longer.
Config.WIPE_REVIVE_PAUSE_MAX_SECONDS = 30
-- Invulnerability after a group revive (a purchased one or a saved one).
Config.WIPE_REVIVE_IMMUNITY_SECONDS = 3
-- How long a group revive waits for the new body of a member who really died, and how often it asks again
-- after a failure. If nobody got up by then, the revive goes back to whoever spent it.
Config.WIPE_REVIVE_BODY_SECONDS = 10
Config.WIPE_REVIVE_BODY_RETRY_SECONDS = 1

return Config
