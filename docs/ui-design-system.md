# UI Design System — Reliquia Gótica

The visual, layout and interaction grammar for every screen in **The Complex**. Anything new —
a panel, a HUD chip, a whole screen — is built from what is in this file. If something you need
is not here, add it here first, then build it.

[ui-architecture.md](ui-architecture.md) covers *how* a screen is mounted, scaled and fed state.
This file covers *what it looks like, where it goes and how it behaves*.

> **Status: v2, in the game.** Every screen is built from a design in `ui-mockups/design/`, from these tokens and
> from `src/client/ui/kit/`. [Adoption](#adoption) lists what the code still does not follow.

---

## Principles

Eight rules. When two tokens or two layouts both seem to fit, these decide.

1. **The fight owns the centre.** The game never pauses, so every screen is an overlay on live
   combat. The HUD lives on the edges; the middle of the screen is for the world.
2. **Shape says what a thing is.** A circle is something you press in a fight. A rectangle is
   information or a menu. A small seal is an input hint. Nothing borrows another's shape.
3. **One colour, one meaning.** A colour that means "danger" never decorates. A colour that
   identifies an ability follows that ability everywhere.
4. **Ornament is earned.** Stone, iron and bronze are the material of everything. Crests, spikes,
   chains and glows are for moments that deserve ceremony, not for a health bar.
5. **Glance, don't read.** In a fight a player gets a quarter of a second. Icons and numbers
   first, at most two words, and never a sentence on the HUD.
6. **One screen, three inputs.** Every screen works with mouse and keyboard, with a gamepad and
   with a thumb. Nothing is hover-only, nothing is keyboard-only, and the screen shows the hints
   for the input being used right now.
7. **A phone is not a small desktop.** Below the compact threshold a screen *restructures*: one
   column instead of two, icons instead of labels, a sheet instead of a window.
8. **A menu owns all of its actions inside its panel.** Every control that operates on an open
   menu — close (`✕`), back, tabs, filters, and primary or secondary actions — lives inside that
   menu's panel bounds, never floating outside it, detached over the scrim, or overflowing past
   its frame on narrow viewports.

---

## Foundations

### Units, scale and size classes

Everything is written in **design units** against the `1280×720` reference
(`Config.UI_REFERENCE`); one `UIScale` per screen converts them to pixels. Offsets inside a
`Scaled.Frame` are never multiplied by `Layout.scale()` again.

| | Today | Target |
|---|---|---|
| Scale on a phone | floored at `0.70` | unchanged |
| Scale at `1920×1080` | capped at `1.00` | `1.50` |
| Scale at `3840×2160` | capped at `1.00` | `3.00` (`Config.UI_MAX_SCALE`) |

The cap at `1` is the one foundation this system changes. With it, 11-unit text is 11 pixels on
a 1080p monitor and on a 4K one. The scale should follow the screen upward the same way it
follows it downward, so the HUD covers the same share of any display.

A screen picks its structure from two facts, both already in `Layout.state`:

| Class | When | Typical device | What changes |
|---|---|---|---|
| **Wide** | not `compact` | PC, console, tablet | Two-pane layouts, labels beside icons |
| **Compact** | `compact` (viewport under `900` wide or `500` tall) | Phone, landscape | One pane, icons over labels, sheets instead of windows |
| **Compact portrait** | `compact` and `room.X < room.Y` | Phone held upright | Same as compact, stacked; the HUD keeps working but is not tuned for it |

The game is designed for landscape. Portrait must not break (nothing off-screen, nothing
unreachable), but no layout is optimised for it.

A phone at the `0.70` floor has about `953×536` units of room — *less* than the reference. Every
screen must fit that box.

### Input modes

Layout class and input mode are separate questions. A tablet is wide and touch; a small window
on a PC is compact and mouse.

| Mode | Source | The screen shows |
|---|---|---|
| **Keyboard and mouse** | `UserInputService.PreferredInput` | Keycap seals, hover states, the dagger cursor |
| **Gamepad** | same | Button glyphs, a focus ring, no cursor |
| **Touch** | same | No input hints at all (the button is the hint), larger hit areas |

`PreferredInput` is the only source. Do not branch on `TouchEnabled`, `KeyboardEnabled` or the
last input type; they misfire on hybrid devices. `Scaled.useInput().mode` is the three-way mode
(`client/ui/InputMode`); `Layout.state.touch` is only the layout, and a tablet with a gamepad is laid
out for touch and shows the gamepad's buttons.

### Hit areas

| | Design units | Why |
|---|---|---|
| Pointer target (mouse) | `36` minimum | Comfortable at any scale |
| Touch target | `60` minimum | 42 real pixels at the `0.70` floor |
| Combat actuator on touch | `64` (secondary), `80` (attack) | Pressed blind, mid-fight |
| Gap between two touch targets | `8` minimum | |

The *visual* may be smaller than the hit area; pad it with a transparent `GuiButton`. A `Frame`
does not sink input, so anything pressable is a `GuiButton`.

### Safe areas and reserved zones

- Every `ScreenGui` runs `IgnoreGuiInset = true`. Anything pinned to the top adds
  `Layout.inset()` to clear Roblox's own bar.
- On touch, the bottom-left belongs to the thumbstick and the bottom-right corner to Roblox's
  jump button. Panels stay out of `Layout.band()`; the action arc wraps the jump button using
  `Layout.jumpClearance()`. `client/ui/TouchArc.rects` says where each actuator is, and what opens over a
  fight keeps off those boxes.
- **Over a compact touch screen a sheet, and on any touch device a modal and a moment, put the thumbstick
  and the jump button away** (`GuiService.TouchControlsEnabled`, in `ui/kit/TouchControls.luau`) and give them back when the
  last of them closes: they cover them, and a thumb on the primary would otherwise also walk. A window on
  a tablet leaves them on and stays above `Layout.band()`. The HUD and a banner never touch them, and the HUD takes
  its own action arc away while they are (`Kit.isTouchHidden`). In a
  design, `data-touch-controls="off"` on the `<section>` says it of a sheet; a modal or a moment in it is enough.
- Nothing interactive sits closer than `MARGIN` to a screen edge.
- `Esc` and the gamepad Menu button belong to Roblox. Never bind them, never show them as hints.

### Spacing

One scale, multiples of four. No other gap values.

| Token | Units | Use |
|---|---|---|
| `SPACE.XXS` | `2` | Between a bar and its tick, icon and its pip |
| `SPACE.XS` | `4` | Inside a chip; label to its value |
| `SPACE.S` | `8` | Between rows, between a button's icon and text |
| `SPACE.M` | `12` | Panel padding on compact; between cards |
| `SPACE.L` | `16` | Panel padding on wide; between panes |
| `SPACE.XL` | `24` | Between sections of a window |
| `SPACE.XXL` | `32` | Around a ceremonial headline |
| `MARGIN` | `20` wide, `12` compact | Screen edge to the nearest element |

### Colour

All UI colours come from `src/client/ui/theme/Palette.luau`. **No `Color3` literal appears in a
feature's `ui/` folder.** Each colour has one name; the aliases (`BORDER`,
`HAZARD`) go.

**Surfaces**, darkest to lightest:

| Token | Hex | Use |
|---|---|---|
| `INK` | `#0D0D0F` | Bar tracks, text stroke, scrim, text on a bright fill |
| `OBSIDIAN` | `#111014` | Recessed wells, the backing behind a window's panes |
| `PANEL` | `#161419` | Default surface: plates, windows, cards |
| `STONE_SLOT` | `#1E1B20` | Rows and slots inside a panel (top stop `STONE_SLOT_TOP` `#2E2A30`) |
| `STEEL` | `#221F26` | Raised controls: buttons, actuator cores (top stop `STEEL_TOP` `#36313A`) |

**Lines:**

| Token | Hex | Use |
|---|---|---|
| `IRON_DARK` | `#2E2B2F` | Dividers, the border of a resting HUD plate |
| `IRON_LIGHT` | `#746E72` | Specular rims, spikes, disabled borders |
| `BRONZE` | `#8C6239` | The border of windows, cards and buttons. Never text under 16 units (contrast is too low) |
| `BRONZE_DARK` | `#4E341E` | Bronze fills, pressed borders |

**Text:**

| Token | Hex | Use |
|---|---|---|
| `TEXT` | `#EEE5D2` | Primary copy and numbers |
| `PARCHMENT` | `#D4C8B2` | Descriptions and body copy |
| `MUTED` | `#9A9086` | Secondary labels, hints, disabled text |
| `GOLD_OLD` | `#C5A059` | Titles and headings only |

**State.** Each has exactly one meaning, and that meaning is the same on the HUD, in a menu and
(where the GDD reserves it) in the world.

| Token | Hex | Means | Examples |
|---|---|---|---|
| `FOCUS` (today `HAZARD`) | `#E0AE4C` | Selected, the action to take | Selected slot, primary button, parry flash. The gamepad's focus ring is `TEXT`, so it reads over both |
| `DANGER` | `#DA2C34` | Harm, and things that cannot be undone | Low health, boss health, kick, leave, surrender |
| `VITAL` | `#52C67E` | Your own health; success | Health bar, heal, "room cleared", purchase confirmed |
| `KINETIC` | `#74C6E8` | Movement | Dash, speed, perfect dodge |
| `EMBER` | `#F28426` | Charging, in progress | Heavy-attack charge, a hold-to-confirm filling (`EMBER_CORE` `#FFCE5E` is its hot highlight) |
| `ALLY` | `#4C98F5` | Teammates | Squad rows, revive ring, ally markers |
| `GUARD` | `#D6CCBC` | Block, idle | Block actuator at rest |
| `GRAB` | `#CC3068` | Held by an enemy | Escape prompt and counter |
| `OVERCHARGE` (today a literal) | `#5ABEFF` | The Sobrecarga meter | Meter, its actuator |
| `DEV_PANEL`, `DEV_CHIP`, `DEV_LINE`, `DEV_TEXT`, `DEV_MUTED`, `DEV_ACCENT` | `#0C141D`, `#1C2A3A`, `#42586F`, `#DDE7F0`, `#93A6BA`, `#B9F227` | The staff's dev tools | Only `client/features/debug/`: cold and lime, so nobody takes them for the game |

`BLOOD` (`#800C0C`) and `BLOOD_BRIGHT` (`#C42426`) are **decoration** — wax seals, ceremonial
trim — and never signal a state. `BLOOD_STEEL` (`#43181D`) is the surface of a danger button.

`DANGER`, `GRAB` and `ARCANE_PURPLE` are too dark to read as small text, so each has a lighter twin for it:
`DANGER_TEXT` `#F4686E`, `GRAB_TEXT` `#EC6698` and `ARCANE_PURPLE_TEXT` `#C080F8`. They are at least 4.5 : 1 on `INK`,
`PANEL`, `STONE_SLOT` and `STONE_SLOT_TOP`. Text at `LABEL`, `DATA` and `BODY` size takes them; bars, borders, glows and
large numbers keep the original. The kit does it by itself from a `tone` (`Theme.textTone`; `--text-tone` in `kit.css`).

**Identity colours live with the thing they identify, not in the palette.** An ability's colour
is `Config.ABILITIES[id].color`; a rarity's is `Config.UPGRADE_RARITIES[id].color`; an infusion
family, a style rank and a buff each get one colour defined once beside their rules. The UI
reads it from there and uses it for that thing's card frame, actuator ring, chip and VFX alike.

- Rarity (grey Común, blue Rara, violet Épica, gold Legendaria) appears only as a **frame and a
  label** on a card or item. It never fills a HUD element.
- In the world, the parry gold and the dodge red (`Config.TELEGRAPH_*`, GDD `CD-03`) are reserved for
  telegraphs on the floor. Over an enemy, `DANGER` is the enemy's: its health, and the mark of the one that is after you.
  No other world-space marker is gold or red; the one exception is under [Known exceptions](#known-exceptions).
- Colour is never the only signal. Every coloured state also has an icon, a label or a shape.
- A bright colour is either a fill with `INK` text on it, or text at 14 units and up with an
  `INK` stroke. Smaller coloured text needs 4.5 : 1 on the surface under it: pass its tone through
  `Theme.textTone`.

### Typography

Four fonts, one job each.

| Token | Font | Job |
|---|---|---|
| `DISPLAY_FONT` | `Antique` | Headlines. Upper case, 20 units and up, 28 characters at most. Never body text, never numbers |
| `TITLE_FONT` | `Merriweather` | Names: a card, a row, a button, a panel section |
| `BODY_FONT` | `Merriweather` | Sentences: descriptions and notices |
| `DATA_FONT` (today `MONO_FONT`) | `GothamBold` | Everything functional: numbers, timers, tags, keycaps, HUD labels |

Screens pick a **role**, never a number:

| Role | Font | Wide | Compact | Line, wide / compact | Use |
|---|---|---|---|---|---|
| `HERO` | Display | `44` | `36` | `51` / `42` | Victory or defeat, the style-rank letter |
| `SCREEN_TITLE` | Display | `28` | `24` | `33` / `28` | The title of a window or a moment |
| `PANEL_TITLE` | Display | `20` | `20` | `23` / `23` | A pane or section heading |
| `TITLE` | Title | `16` | `16` | `19` / `19` | Card name, row name, button label |
| `BODY` | Body | `14` | `14` | `17` / `17` | Descriptions |
| `LABEL` | Data | `12` | `14` | `14` / `17` | Tags, section labels, column heads (upper case) |
| `DATA_L` | Data | `22` | `22` | `26` / `26` | Health number, cooldown seconds on an actuator |
| `DATA` | Data | `14` | `14` | `17` / `17` | Counters, timers, prices |
| `KEY` | Data | `12` | `14` | `14` / `17` | The number of a counter badge |
| `CURTAIN` | Display | `36` | `36` | `42` / `42` | The game's name on the loading curtain, in real pixels on every screen |

**A line of text has a height of its own**, in whole units, because a Roblox offset has no fractions: `wideLine`
and `compactLine` in `tokens.json`, `--leading-*` in a design, `Kit.textLine` in the game. `Kit.Text` sets it as
the label's height for one line and as `LineHeight` for text that wraps. Roblox adds `LineHeight` between lines
only, so a label as tall as its words also has the first line's share as padding (`Type.leading`): `n` lines are
`n` times the height, within half a unit.

**Floors: no text under 12 units; no text under 14 on compact or touch.** Fourteen units is ten
real pixels on the smallest phone. If a label does not fit at the floor, shorten the label.

Text over the 3D world always sits on a plate or carries an `INK` stroke.

### Shape and stroke

| Token | Value | Use |
|---|---|---|
| `CORNER` | `3` | Every rectangular surface: plates, windows, cards, buttons, slots |
| `CORNER_TIGHT` | `1` | Bars, chips and seals under 20 units tall |
| `CORNER_ROUND` | `999` | Actuators, medallions, wax seals, tree nodes |
| `STROKE` | `1.5` | Borders |
| `ACTUATOR_STROKE` | `2.5` | The identity ring of an actuator or node |
| `FOCUS_STROKE`, `FOCUS_GAP` | `2`, `1.5` | The focus ring: a `FOCUS_RING` (`TEXT`) line, held off the border by an `INK` gap |

No other radius or stroke value appears in a screen.

### Surfaces and ornament

Three tiers. A screen's template (below) fixes its tier.

| Tier | Where | Surface | Ornament allowed |
|---|---|---|---|
| **HUD** | Everything visible during a fight | `PANEL` at 20% transparency, `IRON_DARK` stroke | None. Material only |
| **Station** | Windows and sheets: party, shops, tree, settings | `Gothic.StoneSurface`, `BRONZE` stroke | `CornerSpikes` on the window; a divider under the header |
| **Moment** | Start, run result, wipe, boss intro, a Legendary card | `StoneSurface`, `GOLD_OLD` trim | One crest, chains or a glow aura. **One crest per screen** |

Ornament never enlarges a touch layout and never sits inside a hit area. On compact, a moment
keeps its crest and drops the rest.

The ornament primitives are in `src/client/ui/theme/GothicOrnaments.luau`: `StoneSurface`,
`GlowAura`, `CornerSpikes`, `SkullCrest`. All art is procedural or an already-uploaded project texture resolved through
`Attr.vfxImage(...)`; no external image URL.

### Icons

- An icon is a procedural emblem (`src/client/ui/theme/CardEmblems/`). **One thing, one emblem**:
  an ability shows the same emblem on its card, its actuator and its tree node.
- Sizes: `24` (chips, rows), `32` (buttons), `48` (actuators), `56` (cards).
- One colour plus an `INK` rim. Ready is `TEXT`; unavailable is `MUTED`.
- Two kinds of source, both drawn from boxes: the sculpted ones of `CardEmblems`, for abilities and
  upgrades, and flat ones, a `PARTS` table in `ui/kit/EmblemParts.luau` (signs: close, lock, menu) or in
  a feature's own `*Emblems.luau`. [Emblems in a design](#emblems-in-a-design) says how a page gets them.
- Core actions have emblems too. `ATK`, `DSH` and `BLK` as text are not icons.

### Motion

| Token | Seconds | Use |
|---|---|---|
| `MOTION.PRESS` | `0.06` | Press-down |
| `MOTION.FAST` | `0.12` | Hover, focus, a chip appearing |
| `MOTION.BASE` | `0.20` | A window or sheet opening or closing |
| `MOTION.SLOW` | `0.35` | A moment's headline, a reward reveal |

- Enter with `Quad Out`; leave with `Quad In` at two-thirds the duration.
- `Back Out` is for rewards only: picking a card, a rank going up, a purchase.
- A health bar drops at once and leaves a paler segment that drains over `0.4 s`.
- Motion never delays input. A button is pressable on the frame it appears.
- Anything that moves every frame is a binding (`hooks.useAtomBinding`), never React state.
- Camera shake and pulsing glows are off when the reduced-motion setting is on. The kit reads Roblox's
  own (`GuiService.ReducedMotionEnabled`): movement and pulses stop, colours still fade.

### Sound

| Event | Cue |
|---|---|
| Press any button, or close a window with `B` | `uiClick` |
| An offer or sheet opens | `uiOfferOpen` |
| Entering a replace or confirm sub-step | `uiReplaceMode` |
| An invite arrives | `uiInvite` |
| Purchase or confirm succeeds, an action is refused, a window closes | not uploaded yet (roadmap `RP-09`) |

No sound on hover. One sound per press.

### Layers

`DisplayOrder` values are named constants in one place, never a literal in a screen.

| Layer | Order | Holds |
|---|---|---|
| `HURT` | `-1` | `HurtOverlay`: under the numbers, which are read at that very moment |
| `HUD` | `10` | `CombatHud` |
| `BANNER` | `20` | `UpgradeChoice`, the Lobby's title |
| `STATION` | `40` | Party, shops, skill tree |
| `NEWS` | `45` | The Lobby's invitations and notices: read and answered over any station |
| `MOMENT` | `50` | `StartScreen`, `RunResult` |
| `MODAL` | `60` | Wipe-revive, confirm dialogs |
| `NOTICE` | `65` | The run's toasts (`RunNotice`) and the saved progress's (`ProfileNotice`): read over any screen but the settings |
| `SETTINGS` | `70` | The settings window alone: it opens over any screen, a modal included |
| `DEV` | `90` | `BuildStamp`, `DevPanel` (never in production) |
| `CURSOR` | `250` | `GothicCursor`. Nothing clickable |
| `CURTAIN` | `950` | The loading and travel curtain (`src/first/Curtain.luau`) |

---

## Components

Shared components live in `src/client/ui/kit/` and are used through `Kit.*`; `ui-mockups/design/kit.html`
shows every one in every state. A screen does not rebuild one from frames.

| Design class | Kit export | Its states and variants |
|---|---|---|
| `.t-*` with `.c-*`, `.upper`, `.truncate`, `.clipped` | `Kit.Text` | One per type role; text and colour take a binding |
| `.k-btn` | `Kit.Button` | `primary`, secondary, `danger`, `quiet`; `block`, `inline`; an emblem, an input glyph; every state |
| `.k-btn.icon` | `Kit.IconButton` | Every state but busy; selected while what it opens is open; an input glyph |
| `.k-tabs`, `.k-tab` | `Kit.Tabs` | Selected, disabled; `L1` / `R1` at its ends on a gamepad |
| `.k-choices` | `Kit.Choices` | The same, for two to four values of a setting, with an optional detail line; all on one line unless `columns` says otherwise |
| `.k-row` | `Kit.Row` | Selected, disabled, static (nothing to press) |
| `.k-row` with `.k-switch` | `Kit.ToggleRow`, `Kit.Switch` | On, off, disabled |
| `.k-row` with `.k-check` | `Kit.CheckRow`, `Kit.Check` | On, off, disabled |
| `.k-slider` | `Kit.Slider` | Hover, focus, disabled; the value is a binding |
| `.k-card` | `Kit.Card` | Selected, disabled, static, glowing (`.is-glowing`); a corner (`cornerWidth`), a footer; its own `sound`, or `false` for none |
| `.k-grid` | `Kit.Grid` | Cards in lines of `columns`, as tall as they need |
| `.k-window`, `.k-scrim` | `Kit.Window` | Window or sheet; `aside`, over a live run; a back step; busy; covered |
| | `Kit.Station` | Opening, closing, focus and `B` of a hub screen around its `Kit.Window` |
| `.k-modal`, `.k-scrim.modal` | `Kit.Modal` | With or without a way to close; `Kit.isDialogOpen` is whether one is; `armSeconds`; `Kit.useArmed` is the same wait for a key the screen binds |
| `.k-moment` | `Kit.Moment` | A tone, a crest; `armSeconds`; `cornerRoom`, what a button in its corner takes from its first lines on a compact screen (`.has-corner`); `Kit.momentRoom` is what it leaves its children |
| `.k-pane` | `Kit.Pane`, `Kit.List` | `list` scrolls and shows empty, loading or failed; `detail` clips |
| `.k-stack`, `.k-divider`, `.k-section`, `.k-steps` | `Kit.Stack`, `Kit.Divider`, `Kit.Section`, `Kit.Steps` | A line that wraps takes a `width`. A step is past, here or next, and the kit numbers it |
| `.k-fact` in `.k-facts` | `Kit.Fact` in a `Kit.Stack` | Short of money, a tone; the label is cut where the value starts |
| `.k-empty` | `Kit.Empty` | Empty, loading, failed with a retry |
| `.k-tag`, `.k-badge`, `.k-pips`, `.k-stat`, `.k-currency` | `Kit.Tag`, `Kit.Badge`, `Kit.Pips`, `Kit.Stat`, `Kit.Currency` | A tone; `is-off`; `short` |
| `.k-emblem`, `.k-medallion` | `Kit.Emblem`, `Kit.Medallion` | A tone; `is-off` |
| `.k-bar` | `Kit.Bar` | `own`, `ally`, `boss`, `meter`; danger, notches, the part just lost |
| `.k-panel`, `.k-pill`, `.k-prompt`, `.k-toast`, `.k-marker`, `.k-buff` | `Kit.Panel`, `Kit.Pill`, `Kit.Prompt`, `Kit.Toast`, `Kit.Marker`, `Kit.Buff` | HUD tier, no ornament; a tone |
| `.k-glyph`, `.k-hint` | `Kit.Glyph`, `Kit.Hint` | By action and input; nothing on touch |
| `.k-actuator` | `Kit.Actuator` | Ready, pressed, cooling (`isCooling`), held, selected, unavailable; pips |
| `.k-node`, `.k-connector` | `Kit.Node`, `Kit.Connector` | Locked, short, affordable, owned; selected, pressed, disabled; a cost or a level under it |

Every one takes `name` (the instance's, for `make` tools and tests), `position`, `anchorPoint`,
`layoutOrder` and an optional `zIndex`, which is an offset: the layer itself comes from the parent through
React context (`ui/kit/Layer.luau`), so a screen writes no number. What a HUD changes every frame (a
text, a value, a tone) also takes a binding. The leaves are memoized, so a screen gives them stable
handlers: `onActivated` is called with the component's `id`. Each module's header says how many
instances it costs.

### States every interactive component has

| State | Look | Applies to |
|---|---|---|
| Rest | As specified | all |
| Hover | Border one step brighter (`BRONZE` → `GOLD_OLD`), surface 8% lighter. A selected one keeps its border | mouse only |
| Focus | A `TEXT` ring around an `INK` gap, outside the border | gamepad only |
| Pressed | Surface 12% darker; a button's label goes down 1 unit in `MOTION.PRESS` (an icon button only darkens). A quiet button's words darken and are underlined; an actuator and a node are lit from below | all |
| Selected | `FOCUS` border and a `FOCUS` bar: under a button or a tab, at the left of a row or a card | toggles, tabs, slots |
| Disabled | A flat surface, `IRON_DARK` border, `MUTED` text and emblem, no hover. It keeps the gamepad's focus, so the reason beside it can be reached, and is never shown as selected. Never a transparency: the label stays readable | all |
| Busy | Looks disabled; its label is a verb with an ellipsis (`INICIANDO…`) | buttons |

Focus, selected and primary can meet on one control and are told apart without colour: a ring, a bar, a fill.

Hover is never the only way to learn something: whatever a hover reveals, focus and a tap
reveal too.

### Button

Height `40` (wide), `60` (touch). Label is `TITLE`, upper case, two words at most. An optional
24-unit icon sits left of the label; an input glyph sits right of it.

| Variant | Look | Rule |
|---|---|---|
| **Primary** | `FOCUS` fill, `INK` text | **One per screen.** The thing the screen is for |
| **Secondary** | `STEEL` fill, `BRONZE` border, `TEXT` | Everything else |
| **Danger** | `BLOOD_STEEL` fill, `DANGER` border, `TEXT` | Leave, kick, surrender. Needs a confirm |
| **Quiet** | No fill, `MUTED` text in every state, underline on hover | Tertiary links |
| **Icon** | `36` square visual, hit area padded to the floor | Close, settings, back |

Use `Activated`, never `MouseButton1Click`.

### Input glyph

One component shows the binding for an action in the current input mode: a keycap seal for a
key, a mouse emblem for a mouse button, the platform's button image for a gamepad
(`UserInputService:GetImageForKeyCode`), and **nothing** on touch. It is `ui.InputGlyph`, by action:
`{ action = "reroll", size = 16 }`. Which input each action shows is
[`Prompts`](controls.md#prompts).

**A key name is never written into a string.** `CERRAR [T]` is a label `CERRAR` plus a glyph for
the close action. Rebinding a key, or picking up a gamepad, then updates every hint in the game.

### Window (wide) and sheet (compact)

The container for every station screen.

```
Wide: centred window, at most 1040×600        Compact: sheet filling the safe area
┌─────────────────────────────────────┐       ┌──────────────────────────────┐
│ TITLE                  ◈ 1 240   ✕  │ 56    │ ‹  TITLE         ◈ 1 240  ✕  │ 48
├───────────────┬─────────────────────┤       ├──────────────────────────────┤
│ list / tabs   │ detail              │       │ one pane, scrolls            │
│ (40%)         │ (60%)               │       │                              │
├───────────────┴─────────────────────┤       ├──────────────────────────────┤
│                  SECONDARY  PRIMARY │ 64    │ PRIMARY (full width)         │ 60 + margin
└─────────────────────────────────────┘       └──────────────────────────────┘
```

- **Header:** title on the left (`SCREEN_TITLE`), currency if the screen spends it, close on the
  far right — always inside the panel.
- **Tabs (when present):** sit inside the panel directly below the header and divide the inner
  width evenly so they never spill past the border on phones.
- **Body:** two panes inside the panel on wide. On compact, one pane with tabs or a back arrow
  inside the panel so the player never scrolls past detached controls.
- **Footer:** actions inside the panel, right-aligned on wide with the primary rightmost; on
  compact the primary is full width and stuck to the bottom of the panel, the secondary and what
  leaves or destroys share one line above it, and the reason goes over them.
- **Two steps on compact.** A list whose detail does not fit beside it is two sheets: pressing a row
  opens the second, with a back arrow in its header (`onBack`). The window then puts the gamepad's focus
  on the primary, or on Back while the primary is disabled; `B` goes back, and closes from the first step.
  `Enter` is the primary of the window on top, and with a keyboard an enabled primary shows it. One that must be
  pressed on purpose, such as a purchase in Robux, says `isEnterBound = false` (`data-enter="off"` in a design).
- **On a compact sheet the list step has no footer.** Three rows are all a phone shows of the list, and a
  stacked footer leaves one. The actions are in the second step.
- **Busy.** While the window waits on the server its tabs and its footer are disabled; it can be closed.
- **Touch controls.** The sheet puts them away; a tablet's window ends above them
  ([Safe areas](#safe-areas-and-reserved-zones)). `Kit.windowPlan` answers both.
- The panel sets `Active = true` so clicks inside it never rotate the camera, and its content
  container clips to the panel bounds. The world stays visible around a window through a scrim
  (`INK`, 45%) where the menu blocks world input.
- A scrolling body sets `Active = true` and shows a 4-unit scrollbar.

### Modal

A small centred window (at most `560` wide) for one decision. Scrim at 60%. It has a title, at
most three lines of body, and at most two buttons, all inside the panel. Closing: the close
button inside the panel's header, the gamepad back button, a tap on the scrim, or the key that
opened it. A modal that must be answered (wipe revive) has no scrim-close and no close button.

Its title is one line, cut with an ellipsis. A modal and a moment put the touch controls away on every
touch device, tablets included.

**Their scrim keeps every press**, so nothing reaches the HUD or the camera. Like a window's, the primary of
either may say `isEnterBound = false`: `Enter` then does nothing, and a `confirm` glyph on it is not drawn. One
that the game opens takes `armSeconds` (`Config.UI_ARM_SECONDS`): until they pass nothing in it can be pressed,
by any input and without a sound. It counts again when its `name` changes. A screen's own `Keys.use` is the
screen's to hold back.

### Tabs

A row of `Secondary` buttons joined into one bar inside the menu's panel; the current tab is
`Selected`. Gamepad shoulders (`L1` / `R1`) move between tabs and the glyphs sit at the bar's two
ends. At most four tabs; on compact the bar spans the full inner width without overflowing. Where a tab
is too narrow for its count, the count goes and the text keeps its size.

### Check box

`Kit.Check`, `14` square, at the left of a row or button that is on or off: an `INK` box with a
`GOLD_OLD` border, filled with `EMBER_CORE` when on. The fill says it without relying on the colour. Disabled,
an empty one has an `IRON_LIGHT` border and one that is on stays as it is. The row around it is the button.

### Buy button

A `Secondary` button beside the row of its product: `COMPRAR` over the price Roblox gives, never one from
the code. While there is nothing to press it is dimmed, its label says why (`CARGANDO…`, `SIN PRECIO`,
`COMPRANDO…`, `CONFIRMANDO…`) and it keeps the gamepad's focus.

### Row

Height `44` (wide), `60` (touch). `STONE_SLOT` surface. Left to right: a 24-unit icon or
avatar, a `TITLE` name with an optional `LABEL` line under it, then one trailing action or
status. A row with a single action is pressable as a whole. One that is only read, such as a key in the
settings window, may be `ROW_READ` (`32`) tall on every device.

### Card

For anything chosen or bought: upgrades, shop items, weapons.

```
┌──────────────────────────────────┐
│ ◉       ÉPICA · HABILIDAD     Ⓠ  │   emblem 56 · rarity tag (LABEL) · input glyph
│ emblem  Torbellino               │   name (TITLE)
│         +20% daño en área        │   one effect line (BODY), number first
└──────────────────────────────────┘
```

- The frame is the rarity colour; Común keeps `BRONZE`, which is for the frame alone: its eyebrow is `MUTED`
  and its emblem `GOLD_OLD`.
- A footer (a meter, pips) runs along the bottom as wide as the words, which stop above it. A card with one
  keeps its full height on compact.
- One effect line. No paragraphs. A longer description belongs in a detail pane.
- The price, when there is one, replaces the input glyph: a `DATA` number with the currency
  emblem, `DANGER` when unaffordable.
- Owned or equipped is a `LABEL` tag in the corner, and the card is `Selected`.
- Epic and Legendary cards may carry a `GlowAura`, `4` units out on each side, so two side by side never touch.
  Nothing else is ornamented.

### Chip, tag and badge

- **Tag:** `LABEL` text on a `CORNER_TIGHT` plate, 20 units tall. States a category or status.
- **Buff chip:** a `36` square with the buff's emblem, its seconds as `DATA` beneath the emblem,
  and a draining border in the buff's colour. No name; the emblem is the name. What is
  against the player comes first and has a `DANGER` diamond on its corner (`isHarmful`): its own colour can be a
  buff's too.
- **Counter badge:** a round `INK` seal in a `DANGER` ring with a `KEY` number (`+2` pending choices).
- **Pips:** 6-unit dots along an element's edge for small counts: ability level, dash charges.

### Bars

Track is `INK`; fill is the state colour; `CORNER_TIGHT`.

| Bar | Height | Notes |
|---|---|---|
| Own health | `14` | Number inside (`DATA`). Fill turns `DANGER` under 25%. Ticks at the first and third quarters: a middle one would run through the number |
| Squad health | `6` | Under the teammate's name |
| Boss health | `16` | The same ticks, and its number inside. Name above in `PANEL_TITLE` |
| Progress and meters | `8` | Style rank, Sobrecarga, revive, channel |

### Actuator

The circular combat control (`Kit.Actuator`).

- **Ring:** the identity colour of what it does. Thicker and `TEXT`-coloured when selected, with a diamond of
  that colour under it (`isSelected`): `FOCUS` and pale rings are also some abilities' own.
- **Core:** the action's emblem. Never an abbreviation.
- **Fill:** sweeps bottom to top as the cooldown recovers (see
  [below](#circular-cooldown-clipping-no-canvasgroup)). While cooling, the remaining seconds
  show as `DATA_L` over a dimmed emblem.
- **Pips:** the ability level sits on the ring as pips, not on touch. How many dashes are left (`x2`) is a
  `DATA` number in the same place, or just inside the ring on touch, which a binding writes.
- **Glyph:** the casting input at the lower right. Hidden on touch.
- **States:** ready (full ring), cooling (dim emblem, seconds), unavailable (45% and no ring),
  active or held (ring in `FOCUS`), selected (see Ring; only for a gamepad), empty slot (no actuator at all).

| | Wide (read-only telemetry) | Touch (the controls) |
|---|---|---|
| Attack | `64` | `80` |
| Dash, Block, abilities | `48` | `64` |

On desktop and gamepad the arc is a readout, drawn as a `Frame` so it never steals a click. On
touch each actuator is a `GuiButton`.

### Toast

One line, top-centre, under the sector pill. A 3-unit left bar carries the tone: `KINETIC` for
information, `EMBER` for a warning, `DANGER` for an error. Four seconds, then gone. One at a
time; later ones queue. A toast with a choice (an invite) carries two buttons and a countdown
and stays until answered or expired. It is at most `TOAST_WIDTH` (`560`) wide, which on a phone held sideways
clears the vitals; `maxWidth` (`--most`) makes it narrower. What does not fit one line wraps, centred.

`Kit.Toast` draws every one (`ui-mockups/design/notices.html`). Exceptions to the four seconds: a trip to the Lobby that goes on or fails
during the next run (`RunNotice`), the news of a run (`Config.RUN_NEWS_SECONDS`, 8 s), and the warning that
saved progress could not be loaded (`Config.PROFILE_NOTICE_SECONDS`, 10 s): nothing else says them.

`RunNotice` and `ProfileNotice` go over every screen but the settings, so `client/ui/Toasts.luau` (`.at-fight`,
`.at-cards` and `.at-dialog` in `kit.css`) decides where for both, and neither ever covers a card, the vitals, the sector's plate or a dialog's title:

| Over | Wide | Phone held sideways | Phone held upright |
|---|---|---|---|
| A fight | Under the sector's plate | The same, as wide as the vitals leave at both sides | Under the style rank, right of the vitals |
| A fight with cards to pick | Under the cards | In the strip of Roblox's bar | Under the cards, right of the vitals |
| A Lobby station | The same line as the cards' end | In the strip | The same line, from side to side |
| A dialog, the start or the result | At the top margin | In the strip | Under a moment's headline |

In the strip a toast is only as wide as Roblox's buttons and the `DevPanel`'s leave (`TopStrip.toastWidth`), and the build stamp
and the quick bar are away meanwhile. Both toasts wait while the wipe offer is open, as its last chance is what has to be read then.
A dialog is open while `Kit.isDialogOpen` says so.

### Build stamp

Which environment and which commit this is, in two `LABEL` lines on a HUD plate, in every build but production
(`BuildStamp`, layer `DEV`). The commit goes before the branch, and the plate is never narrower than `84`, so a narrow strip cuts the branch and never the
commit. It is in the strip Roblox's own bar takes, right after Roblox's buttons
(`GuiService.TopbarInset`): every screen of ours starts under that strip, so it covers no HUD, station or dialog
on any device. `client/ui/TopStrip.luau` divides the strip between it, the `DevPanel`'s buttons at the right and a toast, for which the stamp goes away.

### Curtain

What covers a join and a trip between places: `INK`, the game's name in `CURTAIN` and `GOLD_OLD`, a `BLOOD_BRIGHT`
line, and what is happening in `DATA` and `PARCHMENT` (`ui-mockups/design/curtains.html`). It is in real pixels,
because it goes up before the size of the screen is known. It also goes up before `Palette` has replicated, so
`make ui-tokens` writes the tokens it reads to `src/first/Tokens.luau` too.

### Settings controls

- **Toggle:** a row whose trailing element is a two-state switch; the whole row is pressable.
- **Slider** (`Kit.Slider`): the track is a `GuiButton` so a drag never turns the camera. Value
  shown as `DATA`. It takes a binding, follows the pointer outside itself until it is let go, and with
  the focus takes the D-pad's left and right. The caller decides the step and when to save.
- **Choice:** two to four options as tabs; more than four as a list of rows. One exception: the skill
  tree's six branches are `Kit.Choices`, because the tree under them needs the width a list would take.
  On a phone held sideways it needs the height more, and there they are a list of rows.

### Tree node

For the permanent skill tree: a `48` round node (`60` hit area on touch) with the stat's emblem.

| State | Look |
|---|---|
| Locked | `IRON_DARK` ring, `MUTED` emblem |
| Available, cannot afford | `BRONZE` ring, cost in `DANGER` |
| Affordable | `FOCUS` ring with a slow pulse |
| Owned | `VITAL` ring, `TEXT` emblem, lit connector behind it |

Under the node are its name and a mark that says the same without colour: a check when owned, a lock
when locked, and otherwise its price. The name takes two lines, or one on a phone.

Connectors run at right angles: `IRON_DARK` when locked, `BRONZE` when owned. Selecting a node
opens its detail in the window's second pane (wide) or as its second step (compact); the buy button
is the window's primary.

### World-space markers

Overhead and ground markers follow the same colour law as the HUD. An overhead marker is at
least `28` units; it shows a shape first (`!`, `▼`, a ring) and text never. Two signs do carry words, on
a plate, because they name somewhere to go: the open door and a fallen teammate. What gold and red
may say is under [Colour](#colour).

| Marker | Look |
|---|---|
| Enemy health | A bar, `DANGER`, as the boss's. An elite's armour over it, in its affix's own colour |
| A big attack is coming | `!` on a `48` disc, `EMBER` |
| This enemy is after you | A bare `▼`, `DANGER`: a disc would cover the health bar |
| The way on | A sign, its chevron and the floor's arrows, `VITAL` |
| A fallen teammate | The ring and the sign's stripe `ALLY`; `VITAL` while somebody revives them |

They are built by `client/ui/WorldMarker.luau`, plain instances from the kit's tokens and emblems, because
their owners move them every frame. A `BillboardGui` is outside the `UIScale`: one unit is one real pixel on
every screen, so a marker uses only the type roles with a single size (`TITLE`, `BODY`, `DATA`). A
phone has half the pixels per stud, so a marker sized in pixels stands on its point, or hangs from it,
where being centred would cover the health bar.

The server builds the bars over an enemy, with their colours from `src/shared/core/BarColors.luau` (generated from the same
tokens), and the client's `EnemyMarkers` outlines them: a bar the client never reaches still reads right.

### Empty, loading and error

Every list and every pane has all three: an empty state (one `BODY` line saying what would be
here and how to get it), a loading state (the surface with a `MUTED` label, never a blank), and
an error state (a `DANGER` tag and a retry button). A silent failure also reports through
`Diagnostics.fault`.

### Circular cooldown clipping (no `CanvasGroup`)

`Frame.ClipsDescendants` clips to a rectangle, not to a `UICorner`. To fill a circle from bottom
to top at 60 fps without a `CanvasGroup`, `Kit.Actuator` places a circular child with a `-90°`
`UIGradient` whose `Transparency` steps at the current charge binding. React never re-renders
while a cooldown animates. `Kit.Actuator` dims its emblem only with `isCooling`, a value or a binding of it:
a heavy attack that is charging is not waiting for anything, and the level of a meter has to read while it fills.

---

## Screen templates

Every screen is one of five templates. The template fixes its layer, its ornament tier and how
it closes.

| Template | Layer | Tier | Blocks the fight? | Examples |
|---|---|---|---|---|
| **HUD** | `HUD` | HUD | No | `CombatHud` |
| **Banner** | `BANNER` (the Lobby's news: `NEWS`) | HUD | No | `UpgradeChoice`, toasts, invites |
| **Station** | `STATION` (settings: `SETTINGS`) | Station | No (hub only, or over a live run) | Party, shops, skill tree, settings |
| **Moment** | `MOMENT` | Moment | The run is not in progress | `StartScreen`, `RunResult` |
| **Modal** | `MODAL` | Station or Moment | No | Wipe-revive, confirm |

### HUD zones

Each zone has one owner. A new HUD element goes into the zone that already holds its kind of
information, or it does not go on the HUD.

```
Wide
┌────────────────────────────────────────────────────────────────────┐
│ [Roblox]                   ┌─ SECTOR ─┐                 RANK   [≡] │
│ VITALS                     └──────────┘                 ▓▓▓░       │
│ squad                   [card] [card] [card] +2         SOBRECARGA │
│ buffs                                                              │
│                                                                    │
│                         ·  KEEP CLEAR  ·                           │
│                                                                    │
│                          [ urgent prompt ]                (2) (3)  │
│                     BOSS ▓▓▓▓▓▓▓▓▓▓▓░░░░░            (1) (BLK)     │
│                                                        (DSH) (ATK) │
└────────────────────────────────────────────────────────────────────┘

Compact, touch
┌──────────────────────────────────────────────────┐
│ [Rbx] VITALS    ┌ SECTOR ┐             RANK  [≡] │
│ buffs         [card][card][card] +2              │
│                                             (3)  │
│               · KEEP CLEAR ·            (2)      │
│   ◯           [ urgent prompt ]      (1)   (ATK) │
│ thumbstick    BOSS ▓▓▓▓▓░░░        (BLK)(DSH) [J]│
└──────────────────────────────────────────────────┘
```

| Zone | Owns | Wide | Compact |
|---|---|---|---|
| **Top-left** | You, then your squad, then timed buffs | Vitals plate `214` wide; one plate with the squad, a name, a status and a bar each; passives as tags; buff chips in a line that wraps | `176` wide; the blessings go under the buffs, and away when there is no room |
| **Top-centre** | Where you are in the run; choices waiting | Sector pill `32` tall, a second line with the run's Protocols; up to four cards, `240`–`288` wide and about `100` tall | Pill `28` tall, with the counters alone; on a phone held upright, a plate in what is left between its neighbours; the cards sharing the width between the vitals and the touch arc, `88` tall, with two lines of effect; four have no emblem |
| **Top-right** | How well you are fighting; the system button | Rank letter, its bar and the squad's letter; one `≡` icon button | The same |
| **Centre** | Nothing persistent | Moments under `1.5 s` (rank up, perfect dodge) and world markers | same |
| **Bottom-centre** | The boss; things you must react to now | Boss plate `520` wide; prompts of `360` stacked over it | Both `320` wide, between the thumbstick and the arc; over the arc on a phone held upright |
| **Bottom-right** | Your actions | Readout arc | Touch arc around the jump button |
| **Bottom-left** | The thumbstick on touch | Empty | Nothing of ours |

Rules:

- **The upper banner stays in the upper half of a phone** and above 40% of a wide screen (it ends at 286 of 720),
  never over a touch button, the vitals or the style rank. Nothing else of the HUD enters the middle half of the
  screen.
- **State about your own character shows on your character first**: a ring at your feet for a
  charge or a channel. A HUD prompt appears only when the player must be told *what to press*
  (escaping a grab), and then it carries the input glyph. Priority when several apply, from the top of the
  stack down: downed, grabbed, stunned, charging.
- **The top-left column makes room for the thumbstick, `Layout.band()`.** When it is full the blessings' credits go
  first and then the passives; health, the squad and the buffs never do. So on the shortest phones (`640x360`) three
  teammates and two lines of buffs still end 14 units inside the band.
- **The HUD teaches nothing.** `HOLD 2.0s`, `PARRY` and `GUARD` under an actuator are a manual;
  that belongs in the Controls screen and in first-run hints.
- **A HUD element never takes over an input that is doing something else in a fight.**
- One `≡` button opens controls and settings on every input mode.

### Station

A window on wide, a sheet on compact, as drawn under [Window](#window-wide-and-sheet-compact).
In the hub the world stays visible behind the scrim. A station screen opened during a run does
not pause it, so it never covers the top-left vitals nor the touch controls. The settings window is the only
one that opens there: `800` wide, which clears the HUD's column at `1280`, and on a compact screen no sheet but a narrow
window (`isAside` of `Kit.Window`, `.k-window.aside`), between that column and the action arc. On a phone held
upright it goes under your own health plate, over what is below it in the column, and above `Layout.band()`.
The stations of the hub have no HUD behind them.

### Moment

Full screen, ceremonial, between fights, framed inside a single centred panel over the scrim. A
`HERO` headline with one crest, at most four facts as label-and-number pairs, then one primary
button and at most one secondary — all contained inside the panel rather than floating over the
backdrop. On compact the facts drop to three and the buttons stack full width. The primary is
focused on open, so `Enter`, the gamepad confirm or a single tap moves on.

### Banner

Non-blocking, top-centre, HUD tier. It never takes focus from the fight and never dims the
world.

---

## Interaction

| Intent | Keyboard and mouse | Gamepad | Touch |
|---|---|---|---|
| Confirm the primary action | `Enter`, or click it | `A` | Tap it |
| Close or go back | Click `✕`, click the scrim, or press the key that opened it | `B` | Tap `✕` or the scrim |
| Move between controls | Mouse | D-pad or left stick | — |
| Switch tab | Click | `L1` / `R1` | Tap |
| See more about an item | Hover, or click to select | Focus it | Tap to select |
| Scroll | Wheel | Right stick | Drag |

- **Every screen that opens sets gamepad focus** to its primary action (or its first row), and
  gives focus back when it closes. A screen that holds focus owns `A`, `B` and the D-pad while
  it is open and shows those glyphs. `Kit.Window`, `Kit.Modal` and `Kit.Moment` keep the D-pad inside
  their panel. `Kit.Station`'s `focusRef` may go on a row that mounts late, after a loading state.
- **A modal takes the focus itself** and returns it to what had it. It starts on the primary, or on the
  secondary when the primary is a danger or cannot be pressed (`startRef` puts it elsewhere). While it is
  uncovered it keeps `Enter` and `B`, which do nothing when it has no answer for them.
- **What is closing takes no input.** With a `presence` from `Motion.usePresence`, a window or a modal on
  its way out cannot be pressed and lets go of its keys.
- **Every menu action lives inside its panel.** Close (`✕`) is always top-right inside the panel
  header; tabs sit inside the panel below the header; the primary is always bottom-right inside
  the panel (bottom, full width, on compact). Nothing that closes, switches or confirms an open
  menu floats outside its frame. A player who has used one window knows them all.
- **Select, then act.** On touch and gamepad the first press on an item selects it and shows its
  detail; the primary button acts on the selection. Buying is never a single tap on a card.
- **Spending and destroying ask once.** A purchase shows cost and balance on the primary itself
  (`COMPRAR · 120`). Leave, kick and surrender open a confirm modal.
- **A refusal says why.** A disabled primary carries a `LABEL` line with the reason
  (`Solo el líder puede iniciar`). A press the server refuses raises an error toast.
- **Every press answers within a frame**: the pressed state and `uiClick`, before the server
  replies. Slow actions go `Busy`.

---

## Voice and copy

- **Spanish and English**, one language at a time ([localization.md](localization.md)). The examples here are
  the Spanish. No English on a Spanish screen (`ATK`, `DSH`, `BLK`, `GUARD`,
  `HOLD` go; core actions are emblems).
- **Upper case** for headlines, labels, tags and buttons. **Sentence case** for body text.
- **Numbers first, and as digits:** `+20% daño`, not `Aumenta tu daño un veinte por ciento`.
- **Two words on a button, six on a HUD line, one sentence in a toast.**
- **Verbs on buttons** (`INICIAR`, `COMPRAR`, `SALIR`), never `OK` or `SÍ`.
- **One name per thing.** What a card calls an ability is what the actuator, the tree and the
  result screen call it; the name is looked up by its id, never typed into a screen.
- **One world.** The interface is carved stone and old gold, so the words are too. The screens
  still mix a sci-fi vocabulary (`UNIT //`, `SECTOR 01`, `AGENTES`, `HUB`) with a gothic one
  (`SANTUARIO`, `CABALLERO`, `CÁMARAS`, `COMPAÑÍA`). The gothic one is the direction; the
  glossary itself belongs in `plans/gdd/` and is listed under [Adoption](#adoption).

---

## Accessibility

- Body text contrast against its surface is at least 4.5 : 1. `TEXT`, `PARCHMENT` and `MUTED` on
  `PANEL` pass, and so do the `_TEXT` twins; `BRONZE` does not, which is why it is a line colour.
- No state is told by colour alone.
- Nothing flashes more than three times a second.
- Three settings shape the UI, and every component honours them: interface size (a multiplier
  on the scale, 80%–120%), reduced motion, and screen shake.

---

## Designing a screen

A screen is designed in HTML first and built in Luau from that page. The page is the design: it is
quick to change, it shows every state side by side at every screen size, and it is built from the
same tokens and the same components as the game, so what it shows can be built as drawn.

| Piece | HTML | Luau |
|---|---|---|
| Tokens | `ui-mockups/shared/tokens.css` | the `<ui-tokens>` block of `src/client/ui/theme/Palette.luau` |
| Components | `ui-mockups/shared/kit.css`, one `k-*` class each | `src/client/ui/kit/`, one module each |
| A screen | `ui-mockups/design/<screen>.html` | `src/client/features/<feature>/ui/` |

- **One token source.** `ui-mockups/tokens.json` holds every colour, font, size, spacing step,
  type role, control height, icon size, motion time and layer. `make ui-tokens` writes both
  outputs, the curtain's few in `src/first/Tokens.luau` and the enemy bars' in `src/shared/core/BarColors.luau`; none is edited by hand, and `make check` fails when one has drifted.
- **One component, two renderers.** [Components](#components) pairs every `k-*` class with its module.
  A component a screen needs and the kit lacks is added to both sides in
  the same change, and shown in `ui-mockups/design/kit.html`.
- **The kit writes the upper case.** Where a class has `text-transform: uppercase`, the module calls
  `Text.upper`; the string stays as it is written in `Strings/`.
- **Only what Roblox can draw.** A design page uses boxes, solid strokes (`box-shadow: 0 0 0 w c`),
  straight gradients, flex and grid. No colour literal, no text size, font or radius that is not a
  token, no gap, padding or margin off the spacing scale, no blur, soft shadow, mask, media query,
  SVG or image, no opacity or motion of its own (the kit classes have theirs, in `Theme.MOTION` times).
  A page sets a kit class's knobs (`--tone`, `--v`, `--w`) and never a token. `make ui-lint` enforces it ([What the checks count](#what-the-checks-count)), and it is part of `make check`. The Gothic ornaments
  (`.stone`, `<i class="spikes">`) come from `shared/reliquia.css`, the counterpart of
  `ui/Gothic.luau`.
- **A state is a section.** Every state the screen can be in is a `<section data-state>`: nothing
  selected, selected, cannot afford, owned, empty, gamepad focus. The page has no behaviour of its
  own beyond assembling those sections from sample data taken from `Config`.

### Emblems in a design

The Luau is the authority for an emblem, and a page never copies its numbers:

```html
<span class="k-emblem" data-emblem="whirlwind" data-size="card" style="--tone: var(--ember)"></span>
<span class="k-glyph" data-action="confirm"></span>
```

`make ui-tokens` runs `scripts/build-ui-kit-data.luau`, which writes `shared/kit-data.js` from
`CardEmblems`, `EmblemParts.luau`, every `features/*/ui/*Emblems.luau` (which returns its boxes as
`PARTS`, or the command fails), the infusions and duos of `Config`, and the
input of each action in `Prompts`; `shared/kit.js` draws them. `make ui-tokens-check`, part of
`make check`, fails when one changed and the file did not. A new emblem is therefore added to the Luau
first. An id that is nobody's draws a `?` on both sides, and in the game reports `ui/emblem-unknown`. The uploaded textures behind some sculpted emblems are not drawn.

### The order of work

1. Write or change `ui-mockups/design/<screen>.html`. Look at it with the device and input
   switches, or render it: `ui-mockups/tools/shot.sh design/<screen>.html phone <state> out.png touch`.
2. `make ui-lint` (with files, it lists everything in those: `lune run scripts/lint-ui-designs.luau <page>`).
3. Build the Luau from the page, component for component. Page-only CSS (which pane a compact
   screen shows, a pane's own layout) becomes the screen's own module; numbers in it are tokens.
4. Compare: capture the screen in Studio at the same viewport and state, beside the render of
   step 1. A difference is fixed on the side that is wrong, and a difference in a component is
   fixed in the kit, not in the screen.
5. `make ui-audit`: the screen adds no literal.

What the kit decided, where this file left room:

- **The scrim is a frame, not a button.** In the hub the player closes a station by walking away
  or with the close button; a full-screen button would also take the thumbstick on touch.
- **A sheet fills the room under Roblox's bar, a compact margin in.** It does not leave the touch
  band free: a station covers the controls it replaces.
- **Footer buttons have fixed widths** (primary `240`, secondary `160`), so the reason beside a
  disabled primary has a known room. On a wide screen the reason's box is as tall as the buttons.
- **Surfaces snap and edges fade.** A hover changes the gradient at once, and its border, a switch's
  knob and a press move in `MOTION` time. A station, a modal and a moment enter from `SPACE.L` below with
  their scrim, and close at once.
- **There is no tooltip.** What a hover would say, the detail pane or the reason line says.

Built this way so far: the Sanctuary Merchant (`design/hub-shop.html` → `HubShopUi.luau`), the settings window
(`design/settings.html` → `controls/ui/`) and the
Sanctuary Armory (`design/weapon-shop.html` → `HubWeaponShopUi.luau`) and the skill tree
(`design/skill-tree.html` → `progression/ui/`), and the party window with the Lobby's header
(`design/hub-party.html`, `design/hub-header.html` → `HubPartyUi/`), and the wipe offer
(`design/wipe-revive.html` → `revive/ui/`), and the upgrade choice
(`design/upgrade-choice.html` → `upgrades/ui/`), and the start, the result and the toasts of a run
(`design/start-screen.html`, `design/run-result.html` → `run/ui/`), and the combat HUD with the hurt overlay
(`design/combat-hud.html` → `combat/ui/`), and the saved progress's notice, the build stamp and the cursor
(`design/notices.html`), and the curtains (`design/curtains.html` → `src/first/Curtain.luau`), and what floats
over the world (`design/world-markers.html` → `client/ui/WorldMarker.luau` and the three that use it), and the
staff's dev tools (`design/dev-panel.html` → `debug/ui/`).

### What the checks count

Two scripts hold both sides to the tokens, and both are in `make check`. `make ui-audit` lists what the
screens' Luau writes by hand; `make ui-lint` reads the designs and `kit.css`. Each has a baseline that only
goes down (`scripts/ui-literal-baseline.json`, `scripts/ui-lint-baseline.json`): a file over its number
fails, and so does one under it until `make ui-audit-update` or `make ui-lint-update` lowers it. When a new
*rule* finds what was already there, run the script itself with `--rebaseline`, in the change that adds the
rule and never to let a literal in. `make ui-selftest` runs every rule against code it must flag and code it
must not; a new rule brings both.

**The audit** reads every file in a `ui/` folder, `client/ui/`, `src/first/`, and any other client file that
makes interface itself.

| Counted | Where | Not counted |
|---|---|---|
| Colour | `Color3`, `BrickColor`, a hex or `rgb()` in rich text, a raw share in `:Lerp` between colours | A `Color3` type; a `Lerp` of anything else |
| Font | `Enum.Font*`, `Font.new` and the like, a font by its name | |
| Text size | `TextSize`, `TextScaled`, `LineHeight`, a number as `size` (an icon token belongs there) | A `size` that is a `UDim2` or a `Vector2` |
| Radius, stroke | `CornerRadius`, `radius`, `Thickness`, `BorderSizePixel` | `BorderSizePixel = 0` |
| Layer | `DisplayOrder`, `ZIndex` | `ZIndex = 0`, an offset (`zIndex + 1`), a `zIndex` prop under 100, which is an offset already |
| Opacity | Any `*Transparency` but `0` and `1` | The shape of a gradient (`NumberSequence`); a part in the world |
| Spacing | `gap`, `Padding*` | `0`; a token doubled or halved |
| Motion | The seconds of a `TweenInfo` | |

A value is followed through the lines, constants, tables and functions of its own file, and through the
arguments of a helper that hands them on to one of those properties. Positions and sizes are geometry and are never
counted. What the audit cannot follow is a number that comes from another module, or a field read through a
loop variable: those are for the reviewer.

A literal that is right ends its line with `-- ui-audit: ok <why>`. The report and the check print every
waiver; one without a reason, or that waives nothing, fails. Two files are pictures made of frames, and the
rules that count their drawing are off for them: `PICTURES` in `scripts/audit-ui-literals.luau` says which and why.

**The lint** fails on what Roblox cannot draw, on a look that is no token, and on a name that is nobody's:

- a colour, text size, font, weight, line height, radius or stroke width that is not a token, also when a
  variable of the page or its script carries it; spacing off the scale; `em`, `vw` and other units that are not the stage's;
- a stylesheet or a script that is not one of the shared ones, a second `<style>`, CSS put together by a script;
- a `k-*` class that is not in `kit.css`, a class with no rule anywhere, a `var(--…)` nobody defines;
- a page that gives a kit class its colour, font, border or background: a page lays it out, and the kit says how it looks;
- a `data-m` that names no instance of the Luau, or two in one written-out section.

It does not ask for a `data-m` on everything the Luau names, as only what is worth measuring has one. Raw
widths, heights and offsets are a page's own layout, and so is its `z-index`.

---

## Adding a screen

1. Find it in `plans/gdd/ui.md`. If it is not there, it is not designed yet.
2. Pick its template. That gives the layer, the tier and how it closes.
3. Design it in HTML ([Designing a screen](#designing-a-screen)), at `667×375` (phone) first,
   then at `1280×720`. If it does not fit the phone, cut content rather than shrinking text.
4. Build it from `Kit.*` components and tokens: no colour, font, radius, text size or
   `DisplayOrder` literal.
5. Name its one primary action and where gamepad focus starts.
6. Give every list its empty, loading and error states.
7. Verify in Studio and report the numbers: `1280×720` and `1920×1080` with a mouse, `667×375`
   and `1024×768` on touch, and a gamepad. Zero overlap with the reserved zones, no text under
   the floor, no hit area under the minimum.

---

## Adoption

What the code does not follow yet. Closing a row means changing the code and deleting the row.

| # | Gap | Where |
|---|---|---|
| 1 | Scale is capped at `1`; there is no `Config.UI_MAX_SCALE` | `Config/Screen.luau`, `ScreenMetrics.metrics` and its `selfTest` |
| 2 | The layout's `touch` reads last-input alongside `PreferredInput` | `src/client/ui/ScreenMetrics.luau` |
| 8 | The new names exist (`FOCUS`, `DANGER`, `ALLY`, `DATA_FONT`); `HAZARD`, `BORDER` and `MONO_FONT` are still aliases with readers | `colorAlias` / `fontAlias` in `ui-mockups/tokens.json`; `upgrades/Cards.luau`, `theme/InputGlyph.luau` |
| 18 | Heavy charge and stun are HUD plates rather than marks on the character | `CombatHud/UrgentOverlays.luau` |
| 20 | Mixed sci-fi and gothic vocabulary; English abbreviations | most screens; needs a glossary in `plans/gdd/` |
| 21 | "Hazard Arc" still names the system | The name of `HazardArc.luau`, `plans/roadmap.md` |

### Known exceptions

Both are colours of gameplay configuration, which the interface only reads. Changing them is an open decision of the game's owner:

- **An armoured elite's armour bar** is `Config.ELITE_AFFIXES.armored.color`, close to the gold of a parry. It is a bar over a head and
  not a shape on the floor, and the health bar is under it.
- **The ability colour `#FF4182`** (`Config/Abilities.luau`) is 4.25 : 1 as small text in the view that replaces an ability with an upgrade, under the 4.5 : 1
  of [Colour](#colour). The ability's emblem and name are beside it, so the colour is never the only signal.

### Open decision

One rule above collides with behaviour the GDD currently specifies, and needs a design decision
there before the code changes:

- **Casting on keyboard is two steps**: `1` / `2` / `3` selects a slot, then `E` casts it. A
  gamepad needs that; a keyboard does not, and the direct-cast scheme already exists as an
  option rather than the default.
