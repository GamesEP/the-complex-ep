--!strict
-- Control scheme options, mouse cursor aiming tunables, and persistence constants
-- (plans/gdd/systems.md, docs/controls.md).
local Config = {}

Config.SETTINGS_STORE = "ControlSettings_v1"
-- Debounce before flushing a player's changed control settings to DataStore.
Config.SETTINGS_SAVE_DEBOUNCE = 1.5

-- Desktop defaults. Mobile and gamepad always use movement-directed aiming regardless of these.
Config.DEFAULT_CONTROL_SCHEME = "movement"
Config.DEFAULT_MOUSE_AIM_ASSIST = true
Config.DEFAULT_MOUSE_DASH_TO_CURSOR = false
Config.DEFAULT_CURSOR_RETICLE = true

-- Mouse Aim target selection: direct cursor hover within `enemyRadius + MOUSE_AIM_HOVER_PAD`
-- wins first; otherwise a tighter cone around the cursor ray snaps & lunges cleanly without
-- hijacking swings toward off-cursor enemies.
Config.MOUSE_AIM_ASSIST_CONE = 70
Config.MOUSE_AIM_LOCK_CONE = 80
Config.MOUSE_AIM_HOVER_PAD = 2.5
-- Horizontal deadzone around the character root so clicking on top of your feet falls back cleanly.
Config.MOUSE_AIM_MIN_DISTANCE = 0.5

return Config
