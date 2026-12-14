# Making kit assets fit together

A guide to the fixes that make a kit asset look like one built object rather than boxes stacked
on each other. It covers what to look for in an asset, how to fix each fault, and how to check
the result. It applies to any model in a `.blend` under `blender/kits/`: the `Cathedral` kit,
which was converted from Parts, and any asset modelled from scratch. How a kit gets from Blender
into the game is in [kits.md](kits.md).

Each fault below was found in the `Cathedral` kit and fixed there. Two ways to apply a fix:

- **By hand in Blender.** For an asset you model yourself, or a one-off.
- **As a rule in `blender/kits/part_passes.py`.** For props converted from Parts
  ([kits.md, "Converting part-built props"](kits.md#converting-part-built-props)). A rule is keyed
  on part names, so it fixes every asset with those parts, including ones converted later.
  Rebuilding the kit reapplies it, so a fix made this way is never lost when the kit is rebuilt.

**A hand edit to `Cathedral.blend` is lost the next time the kit is rebuilt from parts**, because
`build_from_parts.py` writes the whole file afresh. For that kit, prefer a rule. An asset that has
to be modelled by hand belongs in a kit of its own.

## Why these faults matter

The arena camera orbits and looks down from above, so players see the tops of things: where a
post ends in its cap, where glass meets its frame, where two beams meet at a peak. A fault there
reads as a modelling mistake, and because a kit asset is placed many times, it is repeated across
every map.

## The rules

### 1. No two faces in one plane

Two faces in the same plane facing the same way flicker (z-fighting). Two faces closer than about
0.05 studs shimmer from across an arena.

- **By hand:** either make the faces one surface (join and merge), or move one at least
  **0.06 studs** proud of the other. A trim proud by 0.01 is the worst case: it flickers and
  reads as flush anyway.
- **What the pipeline does:** a lip proud by under 0.015 becomes flush, and one proud by under
  0.05 is pushed to a clear 0.06. A deliberate recess is left alone. The mesh passes then carve
  overlaps so no faces are left sharing a plane.
- **Check:** `make kits-lint KIT=<Kit>` fails on any coplanar overlap.

### 2. Nothing floats

A finial 0.03 studs above its cap, a sword hovering over its plinth, or a bell hanging in the air
looks unfinished.

- **By hand:** sink the part **0.02 studs** into what holds it. If nothing is there to hold it,
  add the thing that would: a bell gets a stem up to the roof.
- **What the pipeline does:** gaps under 0.06 studs are closed by growing the thinner part into
  its neighbour. `plant` drives a `SwordBlade` into whatever is under it, and `hang_bells` adds a
  stem from each `Bell` to the roof over it.
- **Exceptions:** flames float above their wicks on purpose.

### 3. Nothing pokes through or past what it meets

A post that ends in a cap should end *inside* the cap. An inlay laid on a slab should stop at the
slab's edge. An arm holding a shaft should end inside the shaft.

- **By hand:** grow the cap, neck, band or step so it covers the post's face by **0.06 studs**. Clip an
  inlay to the outline of the slab it sits in. End a bracket on the centre line of what it
  holds.
- **What the pipeline does:**
  - `wrap_posts` grows a cap, neck, band or step that a post pokes out of by up to 0.13 studs.
    A rail ending in a post is left alone, because the rail is meant to meet the post's side.
  - `flatten_floor` clips every inlay to the largest slab under it. This is how the turned
    squares on the daises became real octagons.
  - `end_brackets` cuts a bracket back to the shaft's centre line.
- **Fixed by these:** CathedralPillar (shafts through the capital neck, bands and base step),
  CoverBunker (pilasters through the coping), StagingDais, CenterDais and QuadInlay, WallTorch.

### 4. Glass edges never show

Glass is translucent, so its edge shows as a light line wherever it is not buried in its frame,
and from above you can see it sticking out of a roof line.

- **By hand:** end every glass pane *inside* its frame, sill, lintel or rim. A round window gets
  a stone rim (an annulus) that the spokes end in and the glass edge sits behind.
- **What the pipeline does:**
  - `seat_panes` grows a pane up to 0.6 studs short of its frame into the frame.
  - `shape_roses` adds a rim to every translucent disc that has spokes, and shrinks the glass so
    its edge is buried 0.1 studs inside the rim.
  - `shape_lancet` cuts the pane, lead and recess to the gable, so no glass shows above the
    roof line.
- **Fixed by these:** Lancet, ApseBay and ApseBayHub (rose windows and panes).

![Rose window before and after, then the end of the apse bay's pane before and after](images/kits/apse.png)

### 5. Bars meet in a mitre, not a cross

Two bars laid across each other to make a peak leave a stub sticking out above the apex and a
crossed lump at the joint. Real joinery cuts both ends at half the angle so they meet in one
line.

- **By hand:** model a peak as one chevron: one solid whose outline is the peak, extruded to the
  bar's depth. Stop the jambs (the uprights) inside it rather than letting them run up past it.
  Bevel the front edge so it catches light.
- **What the pipeline does:** `mitre` turns two mirrored crossed bars into one chevron prism and
  removes the second bar. It is used for the lancet crown (ending flush on the outer jambs) and
  the gate gable (`GABLES`). Add a name to `GABLES` for any new gable built from two bars.

![Lancet window before (left) and after (right), from the front, two angles and the side](images/kits/lancet.png)

### 6. A roof lines up with what holds it up

A roof turned 45 degrees over square-set posts leaves the posts' corners sticking out from under
the eaves. A spire standing on four posts and narrower than them floats between them.

- **By hand:** turn the roof square to its posts. Make the eaves overhang the posts' outer faces
  by **0.06 studs**, and seat the roof's underside into the post tops by 0.02.
- **What the pipeline does:** `square_roofs` finds a roof or spire on four or more posts, turns
  it (and the spires above it) square, and widens it to cover the posts when it is too narrow.
- **Fixed by this:** Belfry, Belfry_2 and HubColumn.

![Gate gable before and after, then the belfry and the hub column after](images/kits/tops.png)

### 7. Cloth drapes over, it doesn't come through

A table cloth made as a box crossing the slab comes out of the slab's sides like two coloured
blocks.

- **By hand:** lay the cloth just over the slab's top, and let it hang just clear of each edge
  it covers.
- **What the pipeline does:** `drape_cloths` lays a `Cloth` 0.075 studs over the slab it crosses,
  and hangs each overhanging side 0.075 clear of the slab's edge.
- **Fixed by this:** CandleAltar and CandleAltarHub.

### 8. Use the real shape

A box standing in for something round or sloped reads as a box from every angle.

- **By hand:** model the real shape. Bevel the top edges of caps, lids, copings, sills and slabs
  by about 0.06 studs so they catch light.
- **What the pipeline does:** `choose_shapes` turns a spire into a pyramid, a roof into a
  frustum, a flame into a teardrop, a cage into an open basket, and a brazier into a ring round a
  cup. It chamfers parts named in `CHAMFERED`. `build_from_parts.py` can build an `annulus` (a
  ring with a hole) as well as boxes, cylinders and prisms.

## The numbers

| | Studs | Where it is set |
|---|---|---|
| Proud: how far a face must stand clear to read as separate | 0.06 | `PROUD` |
| Sink: how far a part goes into what holds it | 0.02 | `SINK` |
| Flush: proud by less than this becomes flush | 0.015 | `FLUSH_BELOW` |
| Gap closed by growing the thinner part | under 0.06 | `GAP_ZONE` |
| Post poking out of a cap that the cap grows to cover | up to 0.13 | `WRAP_ZONE` |
| Pane short of its frame that grows into the frame | up to 0.6 | `PANE_GAP` |
| Cloth over a slab, and clear of its edges | 0.075 | `DRAPE` |
| Chamfer on top edges | 0.06 | `CHAMFER` |

All are constants at the top of `blender/kits/part_passes.py`. Use the same numbers by hand, so
an asset modelled from scratch matches the converted ones.

## Adding a rule for converted props

1. Find the parts by name. Add a constant beside the others at the top of `part_passes.py`
   (`BELLS = ("Bell",)`), so the next prop with those parts gets the fix too.
2. Write the pass as a function on the part list. A pass edits sizes, positions or `_shape`. It
   does not build meshes.
3. Put it in `refine` at the right point. Order matters: cloths are draped before posts are
   wrapped, so a cloth is never mistaken for a post. Shape swaps run last, after every part has
   its final size.
4. Add an assertion to `integration_test` with the numbers you expect, and run
   `python3 blender/kits/part_passes.py`.
5. Rebuild only the assets it touches to try it:
   `KITIFY_ONLY=Belfry,HubColumn blender -b --factory-startup --python blender/kits/build_from_parts.py -- temp/kitify/assets.json temp/try.blend`.
   Look at them from four angles, including from above. The arena camera looks down.
6. Rebuild the whole kit, lint it, then `make kits KIT=Cathedral`.

A rule that matches too much is the usual failure. The first version of `wrap_posts` also grew
the lancet's transom, a carved panel and two altar slabs. Narrow the rule (how much of the post
the cap must cover, which materials count as posts) until it changes only what it should, and
compare the rebuilt assets with the ones before to check that nothing else moved.

## Checking an asset

- **`make kits-lint KIT=<Kit>`.** Fails on coplanar faces. Also reports stacked faces (close
  enough to shimmer) and triangle counts. Run it before every `make kits`.
- **The `blender-asset-qa` skill's `qa_check`**, if the `blender-*` skills are installed in your
  checkout's `.claude/skills/`. Run it with `--profile game`. It reports z-fighting and floating
  parts. Its "floating" list includes flames (intended) and freestanding props like candles and
  bollards. Those are false positives, because it measures every asset against one shared ground.
- **Look at it from above.** Most of these faults were found by rendering each asset from four
  angles, one of them from above. A front view hides a glass edge or a post poking up through a
  cap.
- **Then look in Roblox,** under the arena lighting and with a theme applied. Blender's renders do
  not show Roblox materials or the theme recolouring.

## Known faults left

- ApseBayHub_2's end columns stick out 0.4 studs past the end of the sill. That is more than
  `WRAP_ZONE`, so `wrap_posts` does not touch it.
- The weapon rack's sword tips sit 0.06 studs above the base.
