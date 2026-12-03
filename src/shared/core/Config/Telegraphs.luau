--!strict
-- The reserved enemy telegraph palette (plans/gdd/systems.md "Legibilidad en cooperativo", roadmap
-- CD-03): gold only on attacks a parry answers, red on hits that must be dodged. Elemental colours
-- (frost, plague, arcane, the bosses' own) stay on their attacks; gold appears nowhere else, which
-- `EnemySpecs.selfTest` enforces. Both attack catalogues require this part directly.
local Config = {}

Config.TELEGRAPH_PARRY_COLOR = Color3.fromRGB(255, 200, 60)
Config.TELEGRAPH_DODGE_COLOR = Color3.fromRGB(255, 64, 52)

return Config
