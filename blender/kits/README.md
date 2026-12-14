# Blender kits (`blender/kits/`)

Each `.blend` here is a **kit**: props, map pieces and other static objects. Save it, then run
**`make kits`** (or leave **`make kits-watch`** running and only save). The kit's assets appear in
the game as `ReplicatedStorage.Kits.<Kit>.<Asset>`, in both places.

- One root object (no parent) = one asset. Its origin and rotation are the pivot; put the origin
  on the floor. Its children are the parts.
- 1 Blender unit = 1 stud. The Front view (−Y) is the asset's front.
- One mesh object = one part with one material. Material names map to Roblox materials in
  `materials.json`.
- Empties under an asset become sockets (`Attachment`s). Anything named `_…` is not exported.
- Names: letters, digits and `_` only.
- Custom properties: `rbx_collide`, `rbx_shadow`, `rbx_material`, `rbx_color`; any other property
  on the root becomes an attribute.

`Examples.blend` shows all of it. The full guide, setup and troubleshooting are in
[docs/kits.md](../../docs/kits.md). `export_kit.py` is run by the pipeline, not by hand.
