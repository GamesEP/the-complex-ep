# assets/

Game media and 3D models: audio (`.ogg` / `.mp3`), images (`.png` / `.jpg`), `.rbxmx` models
mounted by `default.project.json`, and (only when explicitly requested for highly complex meshes)
`.fbx` models.

## Media (audio, images, `.fbx`)

Nothing in here is referenced by a hardcoded Roblox id. `make sync-assets` uploads any file
Roblox does not already have and records the id it got back in
`src/shared/core/Assets/AssetIds.json`, keyed by filename and hashed so an edited file is
re-uploaded. Code asks `Assets.id("player-attack.ogg")`, and gets `0` for a file nobody has
uploaded yet — callers either stay silent or use a documented Studio fallback (like
`CombatAudio.resolveId`), so a fresh clone never breaks.

The publish workflow runs the same upload on `staging` and commits the ids back, so adding media
takes no manual step: drop the file here, commit, push, and the id arrives back on the branch.
Procedural mono 44.1 kHz combat, enemy, boss, run, revive, and UI SFX can be regenerated
deterministically with `python scripts/generate-sfx.py` (groups `player`, `enemies`, `bosses`,
`flow`, and `depth` — the last one staged for features not built yet; using `scripts/lib/audio_dsp.py` +
FFmpeg `libvorbis`).

## 3D models (`.rbxmx`)

New 3D models belong here as `.rbxmx` files mounted by `default.project.json` and cloned with
`:Clone()` in code — never constructed part-by-part at runtime.

- Generate `.rbxmx` models programmatically with Lune (`@lune/roblox`, `roblox.serializeModel`) —
  **never hand-edit raw XML**. Everything in `assets/models/` is generator-owned (below).
- Always set an explicit `PrimaryPart` and pivot so spawns and placement stay stable across loads
  (see `CLAUDE.md`).
- Only use `.fbx` for highly complex objects when the developer explicitly requests `.fbx`.
- Do not hand-edit anything in Studio that server code currently rebuilds on boot (such as the
  combat slice's temporary room in `features/world/WorldBuilder`) — Studio edits to code-built
  geometry are wiped on the next Play.

### `assets/models/` ownership (Lune generators vs Blender skinned rigs)

Every `.rbxmx` in `assets/models/` has a single declared source of truth — either a Lune
generator or a Blender rig script under `blender/`:

| Source | Models |
|---|---|
| `scripts/generate-models.luau` | weapons (`TestSword`, `WeaponGreatsword`), drops (`Drop*`), thrown/tactical props (`EnemyBattleAxe`, `IceWallSegment`, `SmokeDecoy`), bosses (`Boss*`) — one family per file under `scripts/models/`, sharing the part, weld and rig-joint helpers in `scripts/lib/model-parts.luau` |
| `scripts/generate-arena.luau` | `ComplexArena` and its layout variants |
| `scripts/generate-hub.luau` | `ComplexHub` |
| `blender/animations/build_gothic_*.py` | The 20 Blender-owned Gothic skinned enemy rigs (`EnemyMelee*`, `EnemyRanged*`, `EnemyExploder`, `EnemyGrabber`, `EnemyArea`, `EnemyContact`, `EnemyPreacher`, `EnemyGargoyle`, `EnemyJailer`, `EnemyInquisitor`, `EnemyHound`, `EnemyFrostKnight`, `EnemyNecromancer`, `EnemySkeleton`) — exported as `.glb` and assembled in Studio (`docs/combat.md`, "Gothic skinned rigs") |
| `blender/arena_pack/build_set*.py` | The 46 Blender-owned modular Medieval Gothic arena & hub environment props under `assets/models/GothicProps/*.rbxmx` (mounted at `ReplicatedStorage.Models.GothicProps`) — Set 1 structures/cover, Set 2 perimeter/verticality, Set 3 ground details, Set 4 dynamic braziers, hinged chests, and destructible barrels/crates/amphorae, Set 5 landmarks (Runic Obelisk, Mourner, Ruined Confessional, Wave Elevator) (`src/server/features/world/ArenaDressing.luau`) |

- **Change a Lune-generated model by changing its generator, then run `make models`.** An edit made
  in Studio, or to the XML, is overwritten by the next `make models` — the same rule `CLAUDE.md`
  states for anything `WorldBuilder` rebuilds. `syncback.project.json` does not map
  `ReplicatedStorage.Models`, so there is no route for a Studio edit back into this folder.
- **`make models-check` fails on drift**, and runs in `make check` and CI. It regenerates into a
  scratch directory under `temp/` and fails on: a Lune-generated model that differs from its
  tracked file (a generator edited without `make models`, or a file edited by hand), a model
  generated but not committed, a Lune generator attempting to overwrite one of the 12
  Blender-authored rigs, a missing Blender-authored rig, or an unlisted `.rbxmx` file.
- The Lune generators are deterministic: the same source writes the same bytes, which is what
  makes a byte-for-byte comparison a usable gate. Keep them that way — no `os.time`, no unseeded
  `math.random`, no iteration over a table with non-integer keys where order reaches the output.
- To run one generator on its own: `lune run scripts/generate-<name>.luau [--out <dir>]` from the
  repo root. `--out` defaults to `assets/models`.
