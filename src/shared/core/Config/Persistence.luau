--!strict
-- Saved player profiles (roadmap RP-04).

local Config = {}

-- The data store. Renaming it abandons every saved profile.
Config.PROFILE_STORE = "Profiles_v1"
-- How long a load may take before the player goes on without their profile.
Config.PROFILE_LOAD_SECONDS = 60
-- How long to wait for a save to be confirmed before calling it failed.
Config.PROFILE_SAVE_CONFIRM_SECONDS = 30
-- How often a save that is not confirmed yet is tried again, inside that limit.
Config.PROFILE_SAVE_RETRY_SECONDS = 3
-- A load quicker than this shows no "loading" notice.
Config.PROFILE_NOTICE_DELAY = 4
-- How long the "nothing will be saved" notice stays up.
Config.PROFILE_NOTICE_SECONDS = 10

return Config
