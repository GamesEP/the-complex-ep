# UI architecture

Every screen is React (`react` + `react-roblox`, pinned to the same version), mounted through
`client/ui/Mount.luau`, laid out in design units under one `UIScale`, and fed from stores and
attributes rather than from whatever module happened to build it.

Several of the rules below are not style choices. They are each a bug that shipped.

---

## Mounting

**One React root per ScreenGui, and the root's container is the ScreenGui itself — never a
Folder holding one.**

`ResetOnSpawn` is a property of ScreenGui. A Folder has no such property, so Roblox's respawn
reset wipes the Folder and takes the ScreenGui inside it with it, however carefully that
ScreenGui was marked to persist. This cost every screen in the game this template came from, on
the first respawn, and said nothing about it: no error, no warning, just an empty `PlayerGui` and
a player with no UI for the rest of the round. **A test that never respawns will not find it.**

The price is that the few ScreenGui properties are set in `UI.mount` rather than declared in the
component. That is a fair trade for a UI that still exists after somebody dies.

One root per screen also means screens are independent: one can be unmounted, restarted, or
rewritten — or built imperatively with `Instance.new`, which is still the right answer for
anything that redraws every frame — without any of the others knowing.

**The layout provider sits above the ScreenGui, not inside the scaled frame.** `UI.mount` wraps
each screen in `Scaled.Provider`; the component consumes it with `Scaled.Frame`. Put the provider
inside the frame and the screen's own root component cannot read it, which is four screens
rendering nothing.

**`IgnoreGuiInset` is on for every screen.** It puts the whole UI in one coordinate space with
`GetMouseLocation` and any screen-to-world ray, which is what lets a click become a world
position without a per-screen correction. The price: anything pinned to the top of the screen
adds `Layout.inset()` back by hand, or it sits under Roblox's own bar on a phone.

**`UI.cursorLayer()`** is a ScreenGui at DisplayOrder 100 for things that *are* the pointer — a
crosshair, a drag ghost. `DisplayOrder` is the only thing that decides between two ScreenGuis, so
something that must never be covered needs its own. Nothing clickable goes in it: it is above
every button in the game and would swallow the press.

---

## Words

A component writes no text of its own: `Text.t("hub.squad.leave")`, and `Text.number` for an amount. See
[localization.md](localization.md).

---

## Scaling

Panels are written in pixels against one reference viewport (`Config.UI_REFERENCE`, 1280x720),
and a single `UIScale` shrinks them together. `client/ui/ScreenMetrics.luau` owns every number
about the screen and builds no instances; `DesignScale.luau` is the frame and the context.

**A `UIScale` scales the object it is parented to, not only its descendants.** A full-screen frame
at `fromScale(1, 1)` with a 0.70 scale on it is 70% of the screen pinned to the top left, and
every edge-anchored panel lands in the middle of the window. `Scaled.Frame` sizes the container
in *design units* — `room`, the viewport divided by the scale — and lets the scale multiply it
back. That is what keeps an edge an edge.

**Offsets inside an attached GUI are design units, not pixels.** They are already scaled;
multiplying by `Layout.scale()` again shrinks twice. What a panel measuring itself wants is
`useLayout().room` (or `.safe`, which takes the top bar and the control band out) — the screen
expressed in the units the panel is already written in. On a phone `room` is *larger* than the
viewport: 667 real pixels at 0.70 is 953 units of room.

The scale is floored at `UI_MIN_SCALE` (`0.70`) rather than shrinking forever — past that a button is
smaller than a fingertip — and quantised to `UI_SCALE_STEP` so dragging a window edge does not
re-lay-out on every frame it passes through. Below `UI_COMPACT_WIDTH`/`HEIGHT` the metrics report
`compact`, and the UI is expected to *restructure* rather than only shrink.

Both the viewport and the input mode are live: Studio's device emulator flips `TouchEnabled` /
`LastInputType` under a running session and a window drag changes the viewport. `Layout.isTouchInput`
treats hybrid/emulated touch devices as touch whenever the last or preferred input is touch, and
`Layout.jumpClearance()` converts Roblox's real-pixel `TouchJump` footprint into design units so
touch actuators never overlap Jump at any scale. Consumers read the `Layout.state` atom instead of
branching once at build time.

`UI.mount`'s provider also carries the device the prompts are for and the control scheme:
`Scaled.useInput()`, `{ mode, scheme }`. It is not the layout; see [controls.md](controls.md#prompts).

---

## State

Four sources and their hooks, in `client/ui/hooks.luau`.

| Source | Hook | Use for |
|---|---|---|
| A replicated attribute | `useAttribute` / `useAttributes` | Anything the server owns |
| A Charm atom (a store) | `useAtom` / `useAtomBinding` | Anything the client computes |
| An `RBXScriptSignal` | `useSignal` | Events, including server broadcasts |
| Attributes of every player here | `usePlayers` | A list of the group: read again as they come, go and change |

**A feature flag is an attribute too.** The server resolves it per player and writes it, so a
screen reads it with the same hook as everything else and no remote is involved:
`hooks.useAttribute(player, Flags.attribute("NEW_SHOP")) == true`. Compared against `true`
rather than coerced — it is nil until the server has answered, and "not yet known" must read as
off. See [environments.md](environments.md#feature-flags).

**Seeding and subscribing are two different moments.** The value is read during render and the
subscription is made later, when the effect runs. Anything that changes in between happens with
nobody listening and is never reported, because a signal only tells you what happens *after* you
connect. Every hook therefore re-reads inside its effect before trusting the subscription. Miss
that and a panel shows a value that was true a few milliseconds before it mounted — roughly never
in Studio, where nothing else is happening, and occasionally in a real session.

React Lua is React 17, so there is no `useSyncExternalStore` to do this for us. The exports are
`useBinding, useCallback, useContext, useDebugValue, useDeferredValue, useEffect,
useImperativeHandle, useLayoutEffect, useMemo, useMutableSource, useOpaqueIdentifier, useReducer,
useRef, useState, useTransition` — and nothing else.

**Anything that changes every frame is a binding, never state.** `useAtom` on a countdown clock
or a thumbstick knob reconciles a whole screen sixty times a second to move one number.
`useAtomBinding` writes the property and React never wakes up. The same applies to `useSignal` on
a frame signal: pair it with a binding, never with a state setter.

**A hook call inside a loop is a hook call waiting to be skipped.** `useAttributes(instance,
names)` exists for the panels that need one value per item in a list — one subscription call
however long the list is.

---

## A screen with zones: CombatHud

`client/features/combat/ui/CombatHud/` is the largest screen and the shape to copy for any screen
big enough to split. It is a folder module: `init.luau` holds `start`, the mount and the root
`CombatHud` component, and each zone of the screen is a child module that receives plain props and
bindings.

| Module | What it draws |
|---|---|
| `VitalsPanel` | Top-left column: the vitals plate, squadmates' rows (`SquadVitals`), passive badges, who brought the run's blessings and the timed buff chips (`Buffs`). |
| `SectorHeader` | Top-center: floor, room, difficulty, wave and hostiles, and the run's protocols. |
| `BossHealthBar` | Bottom-center boss plate, when `read` finds a boss worth a bar. |
| `UrgentOverlays` | Bottom-center: downed/revive, heavy charge, stun and grab escape, lifted above the boss bar when one is showing. |
| `HazardArc` | Bottom-right actuators for Attack, Dash, Block and the three ability slots. |

Beside them, `Clock` is the per-frame sample, `Common` the cooldown maths and binding maps more
than one zone uses, and `ProgressTrack` the bar every plate draws progress with.

**Hooks are called only in the root.** Every attribute, atom, binding and the Heartbeat
subscription is called from the `CombatHud` component in `init`, in one fixed order; the zone
components call none and are plain functions of their props. That keeps every subscription the
HUD holds in one place, in an order that cannot drift between files, and lets a zone be read,
moved or deleted without touching one. The two custom hooks defined beside the zones —
`Common.useTimerBinding` and `SquadVitals.useSquadVitals` — are called from the root too.

**The per-frame work is `Clock.tick`**, run by the root's `useSignal(RunService.Heartbeat, …)`
handler. It writes cooldown fills, countdowns, heavy charge and stun into the root's bindings and
never sets state, so the screen does not re-render per frame.

**To add a zone**, add a module under `CombatHud/` that takes props — bindings for anything that
moves every frame — read whatever it needs in the root, and mount it among the root's
`Scaled.Frame` children. Any hook it would need goes in the root and is passed down.

**To add a timed buff**, add one entry to `Buffs.SPECS` (attribute, duration, colour, text id) and one
more `Common.useTimerBinding(0)` to the root's `buffTimers`. `SPECS` drives both the chips and the
timers `Clock` feeds, so chip *i* and timer *i* are the same buff by construction. The timers are
written out rather than built in a loop because each is two hooks, and a hook count must never
change between renders. Miss the second step and both the buff strip and `Clock` index a timer that
does not exist, and the HUD errors.

---

## Stores

A store is the seam between the plain modules and React. It lives in
`client/features/<feature>/stores/`, and it is **plain Luau** — no instance, no signal object, no
service beyond the one lookup that finds Charm.

That constraint is what earns its keep: `make test ONLY=ui` loads every store in the game
offline, with no DataModel, and runs its `selfTest`. The runner discovers them by walking
`features/*/stores/`, so a new store is tested by existing. The moment a store reaches for a
service, it stops being checkable — and the suite fails with the member name that did it, rather
than quietly testing something else.

A Charm atom notifies only when the value **actually changes**, which is load-bearing the moment
anything writes one per frame.

**Do not put replicated state in a store.** That is a second source of truth that will eventually
disagree with the first. Attributes for what the server owns, stores for what the client
computes.

The rules a store encodes are usually *orderings* — "a later message overtook an earlier one",
"this timer must not clear a label that has since been replaced". Those need two clients and a
stopwatch to reproduce by hand and are three lines of assertion offline, which is the whole
argument for keeping the decision pure and the clock in the component.

---

## What is deliberately not React

Per-frame and per-input logic: a draw loop, an input arbiter, a camera rig, a character
controller. A reconciler has nothing to offer something that runs sixty times a second and would
only slow it down. Those are plain modules that write into a store; the store is what React
reads.

`ui/theme/Palette.luau` keeps the values and two imperative helpers for exactly those draw loops.
`ui/theme/Widgets.luau` is the component half, re-exporting the palette so a colour is defined
once however a thing is built. The visual tokens, shape grammar and HUD layout rules live in
[ui-design-system.md](ui-design-system.md).

Keep `Widgets.luau` small. It is for the three or four shapes every screen repeats. A widget only
one screen uses belongs in that screen's folder, where it can change without anybody auditing the
rest of the game.

---

## Verifying a screen

See [testing.md](testing.md) for the Studio MCP traps in general. Two are specific to UI:

**`require` in the MCP VM hands back a fresh copy of a store**, so writing one from there moves
nothing the running screen is subscribed to. Drive state from the **Server** datamodel
(attributes replicate) or click a real button by `instance_path`, which runs in the game's VM.

**Pretend the screen is a phone without owning one.** `ScreenMetrics` reads two attributes in
Studio, because `_force` over the MCP would land on that same fresh copy:

```lua
game.Players.LocalPlayer:SetAttribute("LayoutViewport", Vector2.new(667, 375))
game.Players.LocalPlayer:SetAttribute("LayoutTouch", true)
```

The UI re-lays-out inside a box that really is 667x375, so "does this column reach the jump
button" has a true answer. Clear both to go back. Measure overlap by walking `PlayerGui` and
comparing `AbsolutePosition`/`AbsoluteSize` — `AbsolutePosition` is inset-relative, so calibrate
with a probe frame rather than reasoning about the inset.

**What to look for at each size**: text whose `TextFits` is false, anything outside the viewport, texts of two
panels that cross, and on touch a button with a side under 28 real pixels. A header too short for a finger
keeps its look with a clear button around the chip (`RerollButton`). Whatever starts or closes something stays
out of the scroll.
