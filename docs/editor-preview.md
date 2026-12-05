# Studio Editor Preview (and Future Live-Workspace Option)

By default, [`default.project.json`](../default.project.json) mounts all 3D models under
`ReplicatedStorage.Models` and leaves `Workspace` empty so `WorldBuilder` can dynamically swap the
Hub and the 5 combat arena layouts at world origin `(0, 0, 0)`. That keeps runtime geometry clean,
but leaves the Roblox Studio Edit-mode viewport showing only an empty skybox until you press Play.

This document describes the active solution (**Option A: Studio-only `Workspace.EditorPreview`**)
and records the heavier alternative (**Option B: Permanent Side-by-Side Live `Workspace` Maps**) as
an option for later if the team ever wants the Studio viewport to be the live runtime world.

---

## Active Setup — Option A: `Workspace.EditorPreview`

When you run `make dev`, `make place`, `make serve`, or `make preview` (and their `.\make.ps1`
equivalents on Windows):

1. [`scripts/generate-editor-preview.luau`](../scripts/generate-editor-preview.luau) reads every
   `.rbxmx` model under `assets/models/` and `assets/models/GothicProps/` and lays them out side by
   side in a single `EditorPreview` folder serialized to gitignored `temp/EditorPreview.rbxmx`:
   - `01_Maps` — `ComplexHub` at `(0, 0, 0)` followed by all 5 `ComplexArena*` layouts along `+X`
     (`180`, `400`, `620`, `840`, `1060`), preserving their `Y = 0` floor alignment.
   - `02_Enemies` — all 20 Gothic skinned enemy rigs on a gallery plinth south of the Hub.
   - `03_Bosses` — all 4 boss rigs on a plinth beside the enemies.
   - `04_GothicProps` — all 46 modular Gothic environment props in a 10-column grid.
   - `05_WeaponsAndDrops` — swords, drops, thrown weapons, and tactical props.
   - `06_ProjectilesAndVfx` — projectile and VFX prefab models.
   - Section signposts with readable `SurfaceGui` titles mark each map and gallery block. Every
     `BasePart` is anchored so nothing shifts while inspecting.
2. The generator reads [`default.project.json`](../default.project.json), mounts
   `Workspace.EditorPreview` pointing at `temp/EditorPreview.rbxmx`, and writes gitignored
   `.dev.project.json`. `make place` and `make serve` use `.dev.project.json` so Edit mode always
   shows the full gallery without duplicating `default.project.json` in git.
3. On server boot, [`WorldBuilder.build()`](../src/server/features/world/WorldBuilder.luau)
   destroys `workspace:FindFirstChild("EditorPreview")` before creating `Workspace.World` and
   mounting the active Hub or Arena at `(0, 0, 0)`. Stopping Play restores the Edit DataModel and
   the preview reappears.

### Invariants

- **Zero production or CI bloat:** `make build`, `make upload`, `make sourcemap`, CI (`ci.yml`),
  and publishing (`publish.yml`) continue to use [`default.project.json`](../default.project.json).
  Neither `temp/EditorPreview.rbxmx` nor `.dev.project.json` is committed or shipped in `game.rbxl`.
- **Zero runtime cost:** `EditorPreview` is destroyed synchronously on server start before any
  player joins or physics steps run.
- **Opt-out when needed:** Pass `PREVIEW=0` (e.g. `make dev PREVIEW=0` or
  `.\make.ps1 serve PREVIEW=0`) to build or serve `default.project.json` directly with an empty
  `Workspace`.
- **Read-only preview:** Because `EditorPreview` is regenerated from `assets/models/`, do not make
  permanent edits directly inside `Workspace.EditorPreview`. Edit the Lune generator
  (`scripts/generate-*.luau` + `make models`) or Blender source (`blender/`), then re-run
  `make preview` (or `make dev`).

---

## Future Option — Option B: Permanent Side-by-Side Live `Workspace` Maps

An alternative design is to keep the Hub and all 5 Arenas permanently placed in `Workspace` at
non-overlapping world offsets (for example, spaced 600+ studs apart along `+X` or `+Z`) and
**teleport players** to the active room's origin instead of destroying and re-cloning maps at
`(0, 0, 0)`.

### When Option B makes sense

Consider migrating from Option A to Option B if:
- Level designers want to hand-place and fine-tune live arena layouts and props directly in
  `Workspace` (via `make syncback`) and immediately playtest those exact instances without a
  generator/preview step.
- Multiple independent rooms need to stay active in `Workspace` simultaneously (for example, split
  party instances or seamless physical corridors between rooms without swapping models).

### Required codebase changes for Option B

Because the current codebase assumes the active room is always centered at `(0, 0, 0)`, migrating
to Option B requires touching every world-space consumer:

1. **Room origin parameter in [`src/shared/core/Arena.luau`](../src/shared/core/Arena.luau):**
   - `Arena.clamp`, `Arena.avoidObstacles`, and obstacle queries currently clamp against
     `[-halfX, +halfX]` and `[-halfZ, +halfZ]` around `(0, 0, 0)`. Add an explicit
     `origin: Vector3` (or `CFrame`) parameter so all clamping and obstacle push-outs resolve
     relative to the active room's pivot.
2. **Active-room registry in [`WorldBuilder.luau`](../src/server/features/world/WorldBuilder.luau):**
   - Replace `swapHub` / `swapArena` clone-and-destroy logic with looking up pre-mounted models
     under `Workspace.Maps` (or mounting each once at a fixed `Config` slot offset), publishing the
     active room's origin/pivot on `Workspace.World` via `Attr.World.*`, and moving `SpawnLocation`
     to `pivot * offset`.
   - Teleport all living players cleanly on room transitions (`RunDirector` / `HubService`) with
     velocity zeroed and brief fall-guard protection.
3. **World-space callers across server & client:**
   - Update wave spawn points (`shared/features/enemies/Waves.luau`), enemy AI movement/leashing
     (`EnemyService`, `BossActions`, `Hazards`, `Projectiles`), drop spawning (`DropService`),
     combat targeting/dash clamping (`CombatService`, `CombatInput`), and isometric camera framing
     (`IsoCamera`) to offset from the active room origin rather than `Vector3.zero`.
4. **Per-visit destructible & prop reset in [`ArenaDressing.luau`](../src/server/features/world/ArenaDressing.luau):**
   - Re-dress or restore broken barrels, crates, amphorae, and opened chests whenever a room is
     re-entered on a later floor or retry.
5. **Rendering, lighting & replication budget:**
   - [`default.project.json`](../default.project.json) currently sets `StreamingEnabled = false`.
     With all 6 full maps permanently in `Workspace`, evaluate enabling `StreamingEnabled` (with
     atomic models on active combat props) or disabling off-screen `PointLight` / `ParticleEmitter`
     instances on inactive rooms so distant arenas do not eat client frame time or light budget.
6. **Rojo & `syncback.project.json`:**
   - Mount the permanent maps under `Workspace` in [`default.project.json`](../default.project.json)
     and decide per-map ownership (Studio-edited via [`syncback.project.json`](../syncback.project.json)
     vs Lune-generated via `make models`) so Studio edits and generators never overwrite each other.
