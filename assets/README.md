# assets/

Game media and 3D models: audio (`.ogg` / `.mp3`), images (`.png` / `.jpg`), `.rbxmx` models
mounted by `run.project.json`, and (only when explicitly requested for highly complex meshes)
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

## Blender kits (`assets/kits/`)

Props, map pieces and other static objects authored in Blender are **kits**, and do not live in
`assets/models/`. `make kits` exports `blender/kits/<Kit>.blend`, uploads what changed, and writes
`assets/kits/<Kit>/<Asset>.rbxmx` plus `assets/kits/<Kit>.lock.json`. Both places mount the folder
at `ReplicatedStorage.Kits`. The files are pipeline output: change the `.blend` and rerun, never
edit them (`make kits-check` fails on a hand edit). See [docs/kits.md](../docs/kits.md).

`Cathedral` is the props of the arenas and the Lobby (banners, torches, windows, merlons, pillars,
braziers…), converted from the generated parts so every copy in a map is a clone of one asset.

## 3D models (`.rbxmx`)

New 3D models belong here as `.rbxmx` files, which `run.project.json` mounts at
`ReplicatedStorage.Models` and game code clones with `:Clone()` — never constructed
part-by-part at runtime. **Only the Run place mounts this folder**; the Lobby does not.

**The hub room and the arena maps are not here any more.** They are Studio-owned files under
`places/` (`places/lobby/Workspace/World/ComplexHub.rbxm`,
`places/run/Workspace/Maps/ComplexArena*.rbxm`): edit them in Studio and bring the save back with
`make pull`, never regenerate them. See [docs/places.md](../docs/places.md).

- Generate `.rbxmx` models programmatically with Lune (`@lune/roblox`, `roblox.serializeModel`) —
  **never hand-edit raw XML**. Everything in `assets/models/` has a declared owner, a generator or Blender (below).
- Always set an explicit `PrimaryPart` and pivot so spawns and placement stay stable across loads
  (see `CLAUDE.md`).
- Only use `.fbx` for highly complex objects when the developer explicitly requests `.fbx`.
- Do not hand-edit anything in Studio that server code currently rebuilds on boot (such as the
  `Workspace.World` copy `WorldBuilder` clones from a map, or its fallback room) — Studio edits
  to code-built geometry are wiped on the next Play. Edit the map it clones instead.

### `assets/models/` ownership (Lune generators vs Blender skinned rigs)

Every `.rbxmx` in `assets/models/` has a single declared source of truth — either a Lune
generator or a Blender rig script under `blender/`:

| Source | Models |
|---|---|
| `scripts/generate-models.luau` | weapons (`TestSword`, `WeaponGreatsword`), drops (`Drop*`), thrown/tactical props (`EnemyBattleAxe`, `IceWallSegment`, `SmokeDecoy`), bosses (`Boss*`) — one family per file under `scripts/models/`, sharing the part, weld and rig-joint helpers in `scripts/lib/model-parts.luau` |
| `scripts/generate-projectiles.luau` | The `Projectile*` models |
| `scripts/generate-vfx-prefabs.luau` | The `Vfx*` prefabs |
| `blender/animations/build_gothic_*.py` | The 20 Blender-owned Gothic skinned enemy rigs (`EnemyMelee*`, `EnemyRanged*`, `EnemyExploder`, `EnemyGrabber`, `EnemyArea`, `EnemyContact`, `EnemyPreacher`, `EnemyGargoyle`, `EnemyJailer`, `EnemyInquisitor`, `EnemyHound`, `EnemyFrostKnight`, `EnemyNecromancer`, `EnemySkeleton`) — exported as `.glb` and assembled in Studio (`docs/combat.md`, "Gothic skinned rigs") |
| `blender/arena_pack/build_set*.py` | The 46 Blender-owned modular Medieval Gothic arena environment props under `assets/models/GothicProps/*.rbxmx` (mounted at `ReplicatedStorage.Models.GothicProps`) — Set 1 structures/cover, Set 2 perimeter/verticality, Set 3 ground details, Set 4 dynamic braziers, hinged chests, and destructible barrels/crates/amphorae, Set 5 landmarks (Runic Obelisk, Mourner, Ruined Confessional, Wave Elevator) (`src/server/features/world/ArenaDressing.luau`) |

Today that is 24 Lune generator-owned models and 20 Blender-authored rigs (plus the 46
`GothicProps`); `make models-check` prints the current counts.

- **Change a Lune-generated model by changing its generator, then run `make models`.** An edit made
  in Studio, or to the XML, is overwritten by the next `make models` — the same rule `CLAUDE.md`
  states for anything `WorldBuilder` rebuilds. `make pull` does not pull `ReplicatedStorage.Models`
  back (it is in each project's `syncbackRules.ignoreTrees`), so there is no route for a Studio
  edit back into this folder.
- **`make models-check` fails on drift**, and runs in `make check` and CI. It regenerates into a
  scratch directory under `temp/` and fails on: a Lune-generated model that differs from its
  tracked file (a generator edited without `make models`, or a file edited by hand), a model
  generated but not committed, a Lune generator attempting to overwrite one of the 20
  Blender-authored rigs, a missing Blender-authored rig, or an unlisted `.rbxmx` file.
- The Lune generators are deterministic: the same source writes the same bytes, which is what
  makes a byte-for-byte comparison a usable gate. Keep them that way — no `os.time`, no unseeded
  `math.random`, no iteration over a table with non-integer keys where order reaches the output.
- To run one generator on its own: `lune run scripts/generate-<name>.luau [--out <dir>]` from the
  repo root. `--out` defaults to `assets/models`.
