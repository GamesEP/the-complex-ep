--!strict
-- Control scheme options, mouse cursor aiming tunables, and persistence constants
-- (plans/gdd/systems.md, docs/controls.md).
local Config = {}

Config.SETTINGS_STORE = "ControlSettings_v1"
-- Debounce before flushing a player's changed control settings to DataStore.
Config.SETTINGS_SAVE_DEBOUNCE = 1.5
--- How often the saved settings are read before giving up, and the seconds between two tries.
Config.SETTINGS_LOAD_ATTEMPTS = 3
Config.SETTINGS_LOAD_RETRY_DELAY = 2

-- Desktop defaults. Mobile and gamepad always use movement-directed aiming regardless of these.
Config.DEFAULT_CONTROL_SCHEME = "movement"
Config.DEFAULT_MOUSE_AIM_ASSIST = true
Config.DEFAULT_MOUSE_DASH_TO_CURSOR = false
Config.DEFAULT_CURSOR_RETICLE = true

-- Sound and picture, 0..1. They apply on every device.
Config.DEFAULT_MUSIC_VOLUME = 1
Config.DEFAULT_SFX_VOLUME = 1
Config.DEFAULT_SCREEN_SHAKE = 1
Config.DEFAULT_REDUCED_VFX = false
Config.DEFAULT_SCENE_SHADOWS = true
Config.DEFAULT_ENEMY_SHADOWS = true
Config.DEFAULT_REDUCED_GROUND = false
-- What one press of a slider moves, and the grid every value lands on.
Config.PREFERENCE_STEP = 0.05
-- How long a slider moved with a gamepad waits for another press before it saves. It is also the
-- least time between two patches, which keeps them under the rate of `SetControlSettings`.
Config.PREFERENCE_SEND_DELAY = 0.3
-- Share of the sparks, smoke and debris that is left with lighter effects.
Config.REDUCED_VFX_COUNT_MULT = 0.35

-- Mouse Aim target selection: direct cursor hover within `enemyRadius + MOUSE_AIM_HOVER_PAD`
-- wins first; otherwise a tighter cone around the cursor ray snaps & lunges cleanly without
-- hijacking swings toward off-cursor enemies.
Config.MOUSE_AIM_ASSIST_CONE = 70
Config.MOUSE_AIM_LOCK_CONE = 80
Config.MOUSE_AIM_HOVER_PAD = 2.5
-- Horizontal deadzone around the character root so clicking on top of your feet falls back cleanly.
Config.MOUSE_AIM_MIN_DISTANCE = 0.5

return Config
