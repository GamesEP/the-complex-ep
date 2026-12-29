# Blender kits

A **kit** is a `.blend` file of props, map pieces or other static objects. One command turns
it into game assets: `make kits`. Blender owns what a kit asset looks like. Studio owns where
its copies stand in a map. This page is the long form; the rules an agent needs are in
`CLAUDE.md`.

| | |
|---|---|
| Source an artist edits | `blender/kits/<Kit>.blend` (tracked in git) |
| What the game clones | `assets/kits/<Kit>/<Asset>.rbxmx`, mounted at `ReplicatedStorage.Kits.<Kit>.<Asset>` in **both** places |
| Record of what reached Roblox | `assets/kits/<Kit>.lock.json` |
| Roblox material and colour per Blender material | `blender/kits/materials.json` |
| Lights and particles, which Blender cannot hold | `blender/kits/<Kit>.effects.rbxmx` (optional) |
| The pipeline | `scripts/kits.py` → `blender/kits/export_kit.py` → Open Cloud → `scripts/build-kit.luau` |
| Stale copies in maps | `server/features/kits/KitResolver` (on boot) and `make kit-refresh` (in Studio) |

## The workflow

Save the `.blend` in Blender, then do one of these:

- **Run `make kits`.** It exports every kit, uploads only the assets whose geometry changed, and
  rewrites their `.rbxmx`. `make kits KIT=Crypt` does one kit.
- **Leave `make kits-watch` running.** Every save rebuilds that kit on its own; nothing else to
  type. About 30 s per changed asset, mostly Roblox importing the upload.
- **Ask an agent:** "I saved the Crypt kit, import it." The agent runs `make kits KIT=Crypt`,
  checks the result, and reviews the diff.

Then commit the `.blend`, `assets/kits/` and `src/shared/core/Assets/RunContent.json` together.
With `make serve` connected, Studio picks up the new `.rbxmx` live.

Once per machine:

- **Blender** on `PATH`, or `BLENDER=/path/to/blender`. On Windows the default install folder
  is found automatically.
- **`ROBLOX_API_KEY`** in the environment or `.env` (or the file `ENV_FILE` names), owned by or granted to the group that owns
  the experiences. Scopes: `assets:read` and `assets:write` (upload), plus
  **`legacy-asset:manage`** (download what Roblox built). Without the last one, every download
  goes through Roblox Studio instead (see below), so Studio has to be running with a place open.

## Authoring a kit

One file per kit, named after it: `blender/kits/Crypt.blend` is the kit `Crypt`. Kit, asset,
part and socket names are letters, digits and `_` only, because they become file and instance
names.

- **An asset is a root object**, meaning an object with no parent. It is either a mesh or an
  empty. Its name is the asset's name. Everything parented under it belongs to it.
- **The root's origin and rotation are the asset's pivot.** Put the origin where the asset
  touches the floor. Code and Studio place a copy by that pivot.
- **Units: 1 Blender unit = 1 stud.** Blender's front (−Y, the Front view) becomes the asset's
  front (−Z, `LookVector`). The conversion is (x, y, z) → (−x, z, y), measured by uploading.
- **Each mesh object is one `MeshPart`**, named after the object (or its `rbx_name`). A part
  gets **one** Roblox material and colour, from the object's active material. For two colours,
  use two objects. Everything that shares a material and colour belongs in one object: a banner
  is a cloth, a rod and a trim, not seven parts.
- **Give a mesh UVs.** A MeshPart draws its Roblox material through the mesh's UVs, where a
  Part projects it per face. Without UVs the slate or planks smear into one colour.
- **Each empty under an asset is a socket**: an `Attachment` on the asset's `PrimaryPart`, at
  the empty's position. The empty's −Y axis is the attachment's front. Use sockets for spawn
  points, torch flames and VFX anchors.
- **Anything named `_…` is skipped**, including its children. Use that for reference planes,
  scale dummies and hidden work.
- **Modifiers are applied** on export. The `.blend` itself is never changed by the pipeline.

Custom properties (Object Properties → Custom Properties):

| On | Property | Effect |
|---|---|---|
| root | any name, not starting with `rbx_` | An attribute on the asset's Model, e.g. `Breakable = true`. If game code reads one, register it in `shared/core/Attr` |
| root or part | `rbx_collide` (bool) | `CanCollide`. Default true. A part's own value wins over the root's. Rugs and decals want `false` |
| root or part | `rbx_touch` (bool) | `CanTouch`. Default: the same as `rbx_collide` |
| root or part | `rbx_query` (bool) | `CanQuery`. Default true |
| root or part | `rbx_shadow` (bool) | `CastShadow`. Default true |
| root or part | `rbx_material` (string) | A Roblox material name, overriding `materials.json` |
| root or part | `rbx_color` (string) | `"#rrggbb"`, overriding `materials.json` |
| root or part | `rbx_transparency`, `rbx_reflectance` (float) | `Transparency`, `Reflectance`. Default 0. An invisible collision hull is `rbx_transparency = 1` |
| part or socket | `rbx_name` (string) | The Roblox name, when the Blender name cannot be it. Blender names are unique per file, so two assets that each have a `Hull` name their objects `Chest_Hull` and `Tomb_Hull` with `rbx_name = "Hull"` |
| part | `rbx_box` (bool) | Keep the object's own box as the MeshPart's `Size` and turn. Roblox's importer bakes an object's rotation into its vertices, so a turned box arrives axis-aligned and larger. Only for invisible parts: the mesh is stretched to fit. Effect hosts use it |

**Lights and particles** cannot be made in Blender. They live in `blender/kits/<Kit>.effects.rbxmx`:
a Folder per asset, holding a Folder per part or socket, holding the `PointLight`s and
`ParticleEmitter`s to copy onto it. Edit it in Studio (insert the file, change it, save it back
with *Save to File*) and run `make kits`. Changing it reassembles the kit without uploading, and
moves `KitVersion`, so placed copies refresh too. Hang a particle emitter on an **effect host**
(an invisible part with `rbx_box`, the size of the volume it emits from) rather than a socket: on
an `Attachment` an emitter shrinks to a point, which turned a brazier's sparks into a thin column.

**Materials.** `blender/kits/materials.json` maps a Blender material name to a Roblox material
and colour. It carries the arena pack's ten slots (`Mat_DarkStone`, `Mat_WornWood`, …), so props
from different kits match. A material not listed there becomes `Plastic` in its Base Color.

`blender/kits/Examples.blend` is the worked example. It has a crate with an attribute, and an
arch with a non-colliding rug and a `TorchSocket`.

## What `make kits` does

1. **Export.** Blender runs headless on the `.blend` (`export_kit.py`). For each asset it writes
   an FBX with the pivot at the origin, and a JSON file with everything the FBX cannot carry:
   part settings, sockets, attributes, and two hashes.
2. **Decide what to upload.** `geometry` hashes the vertices, faces, UVs and embedded textures.
   `hash` covers that plus everything else. An asset whose `geometry` matches its lock entry is
   **not uploaded**: a material, attribute or socket change only reassembles it. The FBX bytes
   cannot serve as a hash, because they embed the export time.
3. **Upload.** The FBX goes to the Open Cloud Assets API as a `Model`. Uploading a changed asset
   **updates the same Roblox asset** (a new version), so its id in the lock never changes. Open
   Cloud allows that only for FBX, which is why kits export FBX. A first upload creates the asset,
   owned by the group (`ROBLOX_CREATOR_ID`, default the experiences' group).
4. **Download what Roblox built.** Roblox turns the FBX into a Model of MeshParts. Only that
   model has the **collision geometry** (`PhysicalConfigData`), which no offline tool can
   compute: a MeshPart written from scratch would collide as whatever the engine guesses. With
   `legacy-asset:manage` the download goes through Open Cloud. Without it, it goes through a
   running Studio: `scripts/kit-studio.mjs fetch` loads the asset there and serializes it.
   `FETCH=studio` forces that path and `FETCH=cloud` forbids it.
5. **Assemble.** `scripts/build-kit.luau` keeps Roblox's MeshParts and stamps the rest from the
   export. It flattens the parts under one Model, then sets names, `Anchored`, collision, shadow,
   material, colour, sockets, effects and attributes, plus `KitAsset = "<Kit>/<Asset>"` and
   `KitVersion` (the first 12 characters of `hash`, mixed with the asset's effects if it has any). It sets the `PrimaryPart` and a pivot at the origin. The
   importer leaves its own pivot offset on the part, and a Model with a `PrimaryPart` takes its
   pivot from that part, not from `WorldPivot`. That is why the first assembled arch pivoted at
   (0, 0, 6) until both were stamped.
6. **Record.** The id is saved as soon as the upload is through: when the download or the assembly
   fails, the next run goes on from there instead of making a second asset, and `make kits-check`
   fails until it has. The asset id, version, both hashes and the `.rbxmx` file's own hash go in
   `assets/kits/<Kit>.lock.json`, saved after each asset. Then `make kits-check` and
   `make run-content` run, so the Lobby preloads the new meshes.

Deleting an asset in Blender deletes its `.rbxmx` and lock entry. Its Roblox asset remains,
because Open Cloud cannot delete one and an older place version may still use it.

`make kits FORCE=1` re-uploads everything. `make kits REASSEMBLE=1` rewrites every `.rbxmx`
without uploading, which is needed after a change to `build-kit.luau`. It uses the download
cached under `temp/kits/`, or downloads again.

## Converting part-built props

The arenas and the Lobby were generated from plain Parts, so one banner was seven parts and a
hundred and seventy merlons were three hundred and forty. They are now the **`Cathedral` kit**:
every prop that repeats is one asset, and every copy in a map is a clone of it, so an edit in
`blender/kits/Cathedral.blend` reaches every copy. The conversion is four scripts, run in order,
and can be run again for props added the same way:

1. **`lune run scripts/kitify-maps.luau`** reads the pulled maps (read-only) and writes
   `temp/kitify/`: `assets.json` (each distinct prop's parts, relative to its pivot),
   `placements.json` (every copy: map, folder, name, asset, pivot, the parts it replaces) and
   `effects.rbxmx`. A prop is found by name: the generator named parts `NorthBanner_3_Cloth`, so
   `RULES` at the top of the script groups by `NorthBanner_3`, and `FOLDER_RULES` takes whole
   folders (`CathedralPillar_*`, `CoverBunker_*`). Two copies are one asset when every part
   coincides, within 0.05 studs, under one of four quarter turns. A part is compared by its
   corners, not its CFrame and Size: a 5.4 × 2.8 block and a 2.8 × 5.4 block turned 90° are the
   same box.
2. **`blender -b --factory-startup --python blender/kits/build_from_parts.py -- temp/kitify/assets.json blender/kits/Cathedral.blend`**
   builds the kit: per asset, one mesh per material, colour, transparency and collision, with
   planar UVs at `STUDS_PER_UV`, plus an effect host for each part that had lights or
   particles. Copy `temp/kitify/effects.rbxmx` to `blender/kits/Cathedral.effects.rbxmx`.
   `KITIFY_ONLY=Brazier_2,Lancet` builds only those assets, to try a change quickly.
3. **`make kits KIT=Cathedral`.**
4. **`lune run scripts/kitify-apply.luau <lobby|run> Cathedral`** writes a Studio script per map.
   Build the place with the new kit (`make place`), open it, run each with
   `node scripts/studio.mjs execute_luau @temp/kitify/apply-<Map>.json`, save, and
   `make pull PLACE=<place>`. A copy whose parts are not all where the analysis saw them is
   skipped and reported, so a map edited in between is never half converted, and running it
   twice converts nothing twice.

**Parts are fitted together before they become meshes**, because a generator that stacks boxes
leaves faults a mesh makes visible: two faces in one plane (z-fighting), a trim proud of its base
by 0.01 studs, a finial floating 0.03 studs above its cap. Two stages:

- **`blender/kits/part_passes.py`**, pure Python on the part list (`python3
  blender/kits/part_passes.py` runs its self-test). It runs in this order:
  1. Transparencies within 0.03 of each other become one.
  2. Stacked floor slabs are made flush. The one that was on top wins, and a grate bar stays
     proud. An inlay is clipped to the edge of the slab it lies in, so a diamond laid on a
     square dais no longer sticks its points out past the edge.
  3. Spokes are cut back to the disc they sit on.
  4. Gaps under 0.06 studs are closed by growing the thinner part into its neighbour.
  5. A lip proud by under 0.015 becomes flush, one proud by under 0.05 is pushed to a clear
     0.06, and a deliberate recess is left alone.
  6. Ends are seated:
     - A cloth crossing a table slab lies 0.075 over it and hangs 0.075 clear of each edge.
     - A cap, neck, band or step that a post pokes out of by up to 0.13 grows to cover it. A
       rail ending in a post is left alone.
     - A glass pane short of its frame by up to 0.6 grows into the frame.
     - A torch bracket ends on the shaft's centre line.
     - The memorial sword is driven into its plinth.
  7. Shapes are swapped where a box was only standing in for one. A spire becomes a pyramid, a
     roof a frustum, a flame a teardrop, a cage an open basket, and a brazier a ring around a
     cup with an ember dome inside. Caps, lids, copings, sills and slabs get a chamfered top
     edge. Then the junctions that read wrong are rebuilt:
     - Two bars crossed at a peak become one mitred chevron (`mitre`): the lancet crown, which
       ends flush on the outer jambs, and the gate gable. On the lancet the jambs stop inside the
       crown, and the pane, lead and recess are cut to the gable, so no glass shows above the
       roof line.
     - A rose window gets a stone rim the spokes end in and the glass edge is buried in.
     - A roof turned 45 degrees over square-set posts is turned square to them. A spire standing
       straight on posts widens to cover them.
     - A bell hangs from the roof over it on a stem.
  What each rule fixes, how to fix the same faults by hand, and how to add a rule:
  [kit-fit.md](kit-fit.md).
- **Mesh passes** in `build_from_parts.py`, all exact booleans:
  1. Each look (material, colour, transparency, collision) is unioned with itself.
  2. Where two looks of the same kind overlap, the thinner, finer one keeps the overlap and the
     other is carved, so no two faces share a plane. Opaque never cuts translucent: glass keeps
     its frame behind it.
  3. The opaque visible looks are unioned together and split back per look, which deletes every
     face buried inside or pressed against another.
  4. Faces on the floor plane of a prop that stands on the floor are dropped, and coplanar faces
     are merged.

  Effect hosts keep the part's box from before the passes, so a light or a fire fills what it
  did.

What stays as parts, and why:

- **`BlastDoor`**: `RunDirector/BlastDoor` finds `DoorLeft`, `DoorRight` and `PortcullisTooth_*` by name
  and animates them. **`Bounds`**: invisible walls. **`GothicDressing`**: already one mesh per
  prop.
- **Pieces of the building**: walls, slabs, cornices, carpets and beams. Each is one part used
  once, with nothing to share.
- A part with a `Decal` (the Lobby emblem).

Two engine facts the conversion depends on, both measured in Studio:

- **A `Ball` with an uneven `Size` is drawn as a sphere of its smallest axis**, though Studio
  keeps the uneven `Size` (the maps have 234). A `Cylinder` is round at the smaller of Y and Z.
- **A `ParticleEmitter` fills its part's box**, and on an `Attachment` emits from a point. That
  is why effects hang on effect hosts the size of the original part.

## Kits in the game

Code clones a kit asset like any model:
`ReplicatedStorage.Kits.Examples.Crate:Clone()`, then `PivotTo`. Unlike `ReplicatedStorage.Models`,
`Kits` is mounted in the Lobby too.

**Placing copies in Studio.** Copy an asset from `ReplicatedStorage.Kits` into the map, in
`Workspace.Maps` in the Run or `Workspace.World` in the Lobby. Then move, rotate and scale it
freely. The copy carries `KitAsset` and `KitVersion`. Save and `make pull` as for any map edit
([places.md](places.md)).

**When Blender changes the asset, the copies in maps are out of date**, because a map file holds
a snapshot. Two things handle that:

- **On boot**, `KitResolver.start` runs first in both places' server wiring, before the Run's
  `WorldBuilder` clones arenas from `Workspace.Maps`. Every copy whose `KitVersion` differs from
  its template's is replaced by a fresh clone. The clone keeps the old copy's pivot, scale, name
  and CollectionService tags, any attribute set in Studio that the template does not define, and
  anything but a part that was added in Studio (a light, a prompt, a script), at any depth: an
  addition inside a part or socket moves to the one with the same name. Players therefore always
  see the current asset. A copy naming an asset that no longer exists is left alone and reported to
  `make logs` as `kits/missing-template`.
- **A copy is left out of date when its asset lost a part that holds an addition**, rather than lose
  the addition. It is reported as `kits/additions-homeless` with the part's name, and
  `make kit-refresh` lists it. Move the addition in Studio and refresh again.
- **`make kit-refresh`** does the same swap in the place open in Studio (Edit mode, `make serve`
  connected), so the people editing the map see the current asset too. Save and `make pull`
  afterwards.

`make kits` stamps the sockets, lights and particles that come with an asset `KitOwned`, which is how
they are told from additions. Copies placed before the asset was last built lack the stamp: if such
an effect is renamed or dropped, the refreshed copy keeps the old one too, to be deleted by hand.

The pure rules behind that (`parse`, `needsRefresh`, `mergeAttributes`) are in
`shared/features/kits/KitRef`, and what moves where is in `KitCarry`, each with a `selfTest`.

## Checks

`make kits-check` runs in `make check`. It needs no Blender and no network. Every lock entry must
have its `.rbxmx`, whose hash must match. Every `.rbxmx` must be listed, be a single Model with a
`PrimaryPart` and its pivot at the origin, carry the right `KitAsset` and a `KitVersion`, and
reference uploaded meshes only. A hand edit to a kit `.rbxmx` fails the check, the same way
`make models-check` catches a hand-edited generator model.

**`make kits-lint`** (`KIT=` for one) opens each `.blend` in Blender and measures every asset's
visible faces. It fails on a **coplanar** overlap, two faces in one plane facing the same way,
which flicker. It also reports **stacked** faces (0.002 to 0.05 studs apart, close enough to
shimmer from across an arena), **touching** faces (two solids pressed together, never seen but
paid for) and triangles. For a JSON report, run
`blender -b blender/kits/<Kit>.blend --python blender/kits/lint_kit.py -- --json out.json`. It
needs Blender, so it is not part of `make check`. Run it before `make kits` after a change to a
`.blend`.

CI does not run `make kits`: it has no Blender and would need upload credentials on every
branch. The committed `.rbxmx` and lock are what CI checks and builds.

## What has been verified, and what has not

Verified on 2026-12-12 (Linux, Blender 5.3, Studio through Vinegar):

- Export, upload, the Studio download, assembly and the lock, for the Examples kit. A second run
  uploads nothing. A geometry change updates the same asset id. An attribute-only change
  reassembles without uploading. `make kits-watch` rebuilt the kit on a Blender save.
- Scale, axes and pivot: every part's world extents and position, and a socket's position and
  facing, match the `.blend`, measured on the assembled files. The collision data survives
  assembly.
- `make kit-refresh` in Studio, and `KitResolver` on a Run server in Play. A stale, scaled and
  rotated copy came back current, at the same pivot, yaw and scale, keeping its Studio attribute,
  tag and added light. A current copy was left alone, and a copy naming a missing asset was
  counted.

- The `Cathedral` conversion: 60 assets uploaded, 777 copies placed (722 in the five arenas, 55
  in the Lobby), replacing 4,612 parts with none skipped, then pulled. Re-running the analysis
  finds nothing left to convert in the Run. Six assets were checked against the parts they
  replaced: every part lands within 0.001 studs, effect hosts match the original part's size and
  turn exactly, and before/after screenshots of a wall, a brazier and the Lobby match. Both
  places boot in Play on the converted maps.

- The `Cathedral` rework (2026-12-13, in Blender only). `make kits-lint` on the original kit
  found coplanar overlaps in 37 of 60 assets, 4,544 st² in all, and 4,255 st² of stacked faces.
  The rebuilt `.blend` has no coplanar overlaps. Its one stacked pair, 4.4 st², is ApseBayHub's
  glass 0.045 studs in front of the hub boss. Triangles placed across all copies rose from 126k
  to 127k, mostly from the chamfers, the brazier cups and the rose rims (the gabled lancets and
  the cut-back inlays have fewer than before), and MeshParts placed fell from 2,953 to 2,911.
  Workbench renders of all 60 assets before and after, from four angles each, show no missing
  piece and no hole. The vendored `blender-asset-qa` skill's `qa_check --profile game` on all
  336 visible meshes finds no z-fighting. Every floating part it reports is either a flame,
  which floats by design, or a freestanding candle or bollard, because the check measures every
  asset against one shared ground.

Not verified:

- **The reworked `Cathedral` in Roblox.** Uploading it needs `make kits KIT=Cathedral` with
  Studio in Edit mode and a place open. After that: `make kit-refresh` in each place, a save, a
  pull, and a look in Play, at the themed braziers especially.

- **The converted maps in a published game**, and the arena colour themes (`ArenaTheme`) on
  MeshParts in a real round. They recolour Neon parts and lights by class and colour, which the
  copies keep, but nobody has watched a themed round since.
- **Texture scale on every material.** `STUDS_PER_UV = 8` was judged by eye on slate, fabric,
  planks and metal. Another material may tile visibly finer or coarser than it did on a Part.

- **The Open Cloud download** (`legacy-asset:manage`). The key used had no such scope, so every
  download went through Studio. The code follows the documented endpoint.
- **Textures.** The FBX embeds image textures and the assembler keeps a `SurfaceAppearance` if
  the importer makes one, but no textured asset has been through the pipeline. When one does,
  **a Neon part stays geometry and flat colour, never a texture**: `ArenaTheme` recolours Neon
  parts through `Color`, which a `SurfaceAppearance` ignores.
- **Skinned or animated meshes.** Out of scope. The enemy rigs keep their own path
  ([combat.md](combat.md), "Gothic skinned rigs").
- **Windows** (`.\make.ps1 kits`) and assets near Roblox's per-mesh triangle limit.
- The 46 existing `GothicProps` were imported by hand, before kits existed, and are not a kit.
  Moving them into one means building their `.blend` from `blender/arena_pack/build_set*.py` and
  pointing `ArenaDressing` at `ReplicatedStorage.Kits`.

## When it fails

| Message | Meaning |
|---|---|
| `Blender not found` | Put Blender on `PATH` or set `BLENDER=` |
| `key cannot download … using Studio instead`, then `Place is not open` | Open any place in Studio, or add `legacy-asset:manage` to the key |
| `upload … refused (401/403)` | The key lacks `assets:write`, or is not allowed for the group |
| `part X is not in what Roblox imported` | A name changed between the export and the download, or the download is stale. Run again with `FORCE=1` |
| `kits-check: … differs from what make kits wrote` | A kit `.rbxmx` was edited by hand. Change the `.blend` and run `make kits`, or `REASSEMBLE=1` |
