--!strict
--[[
	Generates the tracked character, weapon and pickup `.rbxmx` models under `assets/models/` using
	Lune (`@lune/roblox`). One module per model family under `scripts/models/`; the part, weld,
	rig-joint and light helpers they share are `scripts/lib/model-parts.luau`.

	Run `make models` after changing a model definition (all three generators), or this one alone:
		lune run scripts/generate-models.luau [--out <dir>]

	These models are generator-owned: an edit made in Studio is overwritten by the next run, and
	`make models-check` fails while a tracked file differs from what this produces. See
	assets/README.md.

	Models live as `.rbxmx` assets mounted by `default.project.json` and `:Clone()`d at runtime
	rather than constructed part-by-part with `Instance.new` (CLAUDE.md). Every model stamps an
	explicit `PrimaryPart` and `WorldPivot` so placement and attachment are deterministic.
]]

local ModelOutput = require("./lib/model-output")

local OUT_DIR = ModelOutput.outDir()

-- Built and written in this order, one model at a time, as before the split.
-- The Centinelas, Cazadores, Detonante, Coloso, Artillero and Voltaico are no longer written here:
-- they are Gothic skinned rigs assembled from Blender exports (docs/combat.md, "Gothic skinned
-- rigs"), and writing them would silently replace every one with the old part-built model.
local FAMILIES = {
	require("./models/weapons"),
	require("./models/drops"),
	require("./models/enemies-melee"),
	require("./models/enemies-new"),
	require("./models/bosses"),
}

for _, family in FAMILIES do
	for _, entry in family do
		ModelOutput.write(OUT_DIR, entry.file, entry.build())
	end
end
