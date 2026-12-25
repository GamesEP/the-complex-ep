--[[
	One flat table, assembled from the parts in this folder. Every part owns one subject and
	returns plain `Config.KEY = value` assignments; this merges them and refuses a key defined
	twice, so `Config.MOVE_SPEED` reads the same however many files the tunables are spread
	across while each file stays small enough to find things in.

	Adding a subject is a new file next to these and a new line in PARTS. Nothing else in the
	codebase changes, because nothing else knows the folder exists.

	The rule that makes this worth doing: **a number that decides how the game feels lives
	here, not in the module that reads it.** A feature module should be behaviour; the values
	it is tuned with should be findable without knowing which feature owns them.
]]

local PARTS = {
	"Abilities",
	"Analytics",
	"Animations",
	"Audio",
	"Combat",
	"Controls",
	"Debug",
	"Diagnostics",
	"Difficulty",
	"Drops",
	"Elites",
	"Enemies",
	"EnemyAttacks",
	"Environments",
	"Feats",
	"Flags",
	"Floors",
	"Hub",
	"Infusions",
	"Monetization",
	"Net",
	"Persistence",
	"Progression",
	"Protocols",
	"Revive",
	"Run",
	"Screen",
	"Shop",
	"Style",
	"Telegraphs",
	"Tonemapping",
	"Upgrades",
	"Vfx",
	"WeaponShop",
	"World",
}

local Config = {}

for _, name in ipairs(PARTS) do
	for key, value in pairs(require(script[name])) do
		if Config[key] ~= nil then
			error(`Config.{key} is defined by two parts`)
		end
		Config[key] = value
	end
end

-- Types a feature names as `Config.X`. The merge above is dynamic, so the type checker cannot see
-- through it; without these lines each such annotation is an unknown type. Requiring a part here
-- again returns the same cached table, so this costs nothing at runtime.
local Difficulty = require(script.Difficulty)
local Drops = require(script.Drops)
local Feats = require(script.Feats)
local Floors = require(script.Floors)
local Infusions = require(script.Infusions)
local Progression = require(script.Progression)
local Protocols = require(script.Protocols)
local Shop = require(script.Shop)
local Upgrades = require(script.Upgrades)
local WeaponShop = require(script.WeaponShop)
local World = require(script.World)

export type DifficultyDef = Difficulty.DifficultyDef
export type DropKind = Drops.DropKind
export type FeatDef = Feats.FeatDef
export type RoomPoolEntry = Floors.RoomPoolEntry
export type FloorDef = Floors.FloorDef
export type StatUpgradeDef = Upgrades.StatUpgradeDef
export type PassiveUpgradeDef = Upgrades.PassiveUpgradeDef
export type RarityDef = Upgrades.RarityDef
export type InfusionDef = Infusions.InfusionDef
export type DuoDef = Infusions.DuoDef
export type MetaStat = Progression.MetaStat
export type TreeNodeDef = Progression.TreeNodeDef
export type TreeBranchDef = Progression.TreeBranchDef
export type AbilityUnlockDef = Progression.AbilityUnlockDef
export type RunPerkDef = Progression.RunPerkDef
export type ProtocolDef = Protocols.ProtocolDef
export type ShopCategory = Shop.ShopCategory
export type ShopItemDef = Shop.ShopItemDef
export type WeaponCategory = WeaponShop.WeaponCategory
export type WeaponItemDef = WeaponShop.WeaponItemDef
export type WaveTheme = World.WaveTheme

return Config
