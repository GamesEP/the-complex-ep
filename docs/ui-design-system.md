# UI Design System — Reliquia Gótica

The visual, layout and interaction grammar for every screen in **The Complex**. Anything new —
a panel, a HUD chip, a whole screen — is built from what is in this file. If something you need
is not here, add it here first, then build it.

[ui-architecture.md](ui-architecture.md) covers *how* a screen is mounted, scaled and fed state.
This file covers *what it looks like, where it goes and how it behaves*.

> **Status: target system (v2), written 2026-12-16.** The colours, fonts and ornaments are in
> code today. The size classes, type scale, spacing scale, layers, component states and several
> HUD layouts are **not** — the screens were built before them. [Adoption](#adoption) lists every
> gap; until a row there is closed, this file describes where that screen is going, not where it
> is.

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
  `Layout.jumpClearance()`.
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
feature's `ui/` folder.** Each colour has one name; the aliases (`PANEL_LIGHT`, `BORDER`,
`HIGHLIGHT`) go.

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
| `FOCUS` (today `HAZARD`) | `#E0AE4C` | Selected, focused, the action to take | Gamepad focus ring, selected slot, primary button, parry flash |
| `DANGER` (today `STRIKE`) | `#DA2C34` | Harm, and things that cannot be undone | Low health, boss health, kick, leave, surrender |
| `VITAL` | `#52C67E` | Your own health; success | Health bar, heal, "room cleared", purchase confirmed |
| `KINETIC` | `#74C6E8` | Movement | Dash, speed, perfect dodge |
| `EMBER` | `#F28426` | Charging, in progress | Heavy-attack charge, a hold-to-confirm filling (`EMBER_CORE` `#FFCE5E` is its hot highlight) |
| `ALLY` (today `ARCANE_BLUE`) | `#4C98F5` | Teammates | Squad rows, revive ring, ally markers |
| `GUARD` | `#D6CCBC` | Block, idle | Block actuator at rest |
| `GRAB` | `#CC3068` | Held by an enemy | Escape prompt and counter |
| `OVERCHARGE` (today a literal) | `#5ABEFF` | The Sobrecarga meter | Meter, its actuator |

`BLOOD` (`#800C0C`) and `BLOOD_BRIGHT` (`#C42426`) are **decoration** — wax seals, ceremonial
trim — and never signal a state.

**Identity colours live with the thing they identify, not in the palette.** An ability's colour
is `Config.ABILITIES[id].color`; a rarity's is `Config.UPGRADE_RARITIES[id].color`; an infusion
family, a style rank and a buff each get one colour defined once beside their rules. The UI
reads it from there and uses it for that thing's card frame, actuator ring, chip and VFX alike.

- Rarity (grey Común, blue Rara, violet Épica, gold Legendaria) appears only as a **frame and a
  label** on a card or item. It never fills a HUD element.
- In the world, gold is reserved for parryable attacks and red for attacks to dodge
  (`Config.TELEGRAPH_*`, GDD `CD-03`). No world-space UI marker may use gold or red for
  anything else.
- Colour is never the only signal. Every coloured state also has an icon, a label or a shape.
- A bright colour is either a fill with `INK` text on it, or text at 14 units and up with an
  `INK` stroke. Never small coloured text on stone.

### Typography

Four fonts, one job each.

| Token | Font | Job |
|---|---|---|
| `DISPLAY_FONT` | `Antique` | Headlines. Upper case, 20 units and up, 28 characters at most. Never body text, never numbers |
| `TITLE_FONT` | `Merriweather` | Names: a card, a row, a button, a panel section |
| `BODY_FONT` | `Merriweather` | Sentences: descriptions and notices |
| `DATA_FONT` (today `MONO_FONT`) | `GothamBold` | Everything functional: numbers, timers, tags, keycaps, HUD labels |

Screens pick a **role**, never a number:

| Role | Font | Wide | Compact | Use |
|---|---|---|---|---|
| `HERO` | Display | `44` | `36` | Victory or defeat, the style-rank letter |
| `SCREEN_TITLE` | Display | `28` | `24` | The title of a window or a moment |
| `PANEL_TITLE` | Display | `20` | `20` | A pane or section heading |
| `TITLE` | Title | `16` | `16` | Card name, row name, button label |
| `BODY` | Body | `14` | `14` | Descriptions |
| `LABEL` | Data | `12` | `14` | Tags, section labels, column heads (upper case) |
| `DATA_L` | Data | `22` | `22` | Health number, cooldown seconds on an actuator |
| `DATA` | Data | `14` | `14` | Counters, timers, prices |
| `KEY` | Data | `12` | — | Inside a keycap seal (never shown on touch) |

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
| `FOCUS_STROKE` | `2` | The focus ring, drawn 2 units outside the element |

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
`GlowAura`, `CornerSpikes`, `SkullCrest`, `SideMedallion`, `ChainFlanks`, `HeraldicWatermark`,
`KeycapSeal`. All art is procedural or an already-uploaded project texture resolved through
`Attr.vfxImage(...)`; no external image URL.

### Icons

- An icon is a procedural emblem (`src/client/ui/theme/CardEmblems/`). **One thing, one emblem**:
  an ability shows the same emblem on its card, its actuator and its tree node.
- Sizes: `24` (chips, rows), `32` (buttons), `48` (actuators), `56` (cards).
- One colour plus an `INK` rim. Ready is `TEXT`; unavailable is `MUTED`.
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
- Camera shake and pulsing glows are off when the reduced-motion setting is on.

### Sound

| Event | Cue |
|---|---|
| Press any button | `uiClick` |
| An offer or sheet opens | `uiOfferOpen` |
| Entering a replace or confirm sub-step | `uiReplaceMode` |
| An invite arrives | `uiInvite` |
| Purchase or confirm succeeds, an action is refused, a window closes | not uploaded yet (roadmap `RP-09`) |

No sound on hover. One sound per press.

### Layers

`DisplayOrder` values are named constants in one place, never a literal in a screen.

| Layer | Order | Holds |
|---|---|---|
| `HUD` | `10` | `CombatHud` |
| `BANNER` | `20` | `UpgradeChoice`, toasts, invites |
| `STATION` | `40` | Party, shops, skill tree |
| `MOMENT` | `50` | `StartScreen`, `RunResult` |
| `MODAL` | `60` | Controls, settings, wipe-revive, confirm dialogs |
| `DEV` | `90` | `BuildStamp`, `DevPanel` (never in production) |
| `CURSOR` | `250` | `GothicCursor`. Nothing clickable |
| `CURTAIN` | `950` | The loading and travel curtain (`src/first/Curtain.luau`) |

---

## Components

Shared components live in `src/client/ui/theme/Widgets.luau` and are used through `ui.*`. A
screen does not rebuild one from frames.

### States every interactive component has

| State | Look | Applies to |
|---|---|---|
| Rest | As specified | all |
| Hover | Border one step brighter (`BRONZE` → `GOLD_OLD`), surface 8% lighter | mouse only |
| Focus | `FOCUS` ring, `FOCUS_STROKE`, 2 units outside | gamepad only |
| Pressed | Surface 12% darker, content down 1 unit, `MOTION.PRESS` | all |
| Selected | `FOCUS` border and a `FOCUS` marker; stays after release | toggles, tabs, slots |
| Disabled | 45% transparency, `IRON_LIGHT` border, `MUTED` text, no hover | all |
| Busy | Label swaps to a verb with an ellipsis (`INICIANDO…`); not pressable | buttons |

Hover is never the only way to learn something: whatever a hover reveals, focus and a tap
reveal too.

### Button

Height `40` (wide), `60` (touch). Label is `TITLE`, upper case, two words at most. An optional
24-unit icon sits left of the label; an input glyph sits right of it.

| Variant | Look | Rule |
|---|---|---|
| **Primary** | `FOCUS` fill, `INK` text | **One per screen.** The thing the screen is for |
| **Secondary** | `STEEL` fill, `BRONZE` border, `TEXT` | Everything else |
| **Danger** | `STEEL` fill, `DANGER` border and text | Leave, kick, surrender. Needs a confirm |
| **Quiet** | No fill, `MUTED` text, underline on hover | Tertiary links |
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
  compact the primary is full width and stuck to the bottom of the panel, secondary actions above
  it.
- The panel sets `Active = true` so clicks inside it never rotate the camera, and its content
  container clips to the panel bounds. The world stays visible around a window through a scrim
  (`INK`, 45%) where the menu blocks world input.
- A scrolling body sets `Active = true` and shows a 4-unit scrollbar.

### Modal

A small centred window (at most `560` wide) for one decision. Scrim at 60%. It has a title, at
most three lines of body, and at most two buttons, all inside the panel. Closing: the close
button inside the panel's header, the gamepad back button, a tap on the scrim, or the key that
opened it. A modal that must be answered (wipe revive) has no scrim-close and no close button.

### Tabs

A row of `Secondary` buttons joined into one bar inside the menu's panel; the current tab is
`Selected`. Gamepad shoulders (`L1` / `R1`) move between tabs and the glyphs sit at the bar's two
ends. At most four tabs; on compact the bar spans the full inner width without overflowing. Where a tab
is too narrow for its count, the count goes and the text keeps its size.

### Check box

`ui.CheckBox`, `14` square, at the left of a row or button that is on or off: an `INK` box with a
`GOLD_OLD` border, filled with `EMBER_CORE` when on. The fill says it without relying on the colour. Disabled,
an empty one has an `IRON_LIGHT` border and one that is on stays as it is. The row around it is the button.

### Buy button

A `Secondary` button beside the row of its product: `COMPRAR` over the price Roblox gives, never one from
the code. While there is nothing to press it is dimmed, its label says why (`CARGANDO…`, `SIN PRECIO`,
`COMPRANDO…`, `CONFIRMANDO…`) and it keeps the gamepad's focus.

### Row

Height `44` (wide), `60` (touch). `STONE_SLOT` surface. Left to right: a 24-unit icon or
avatar, a `TITLE` name with an optional `LABEL` line under it, then one trailing action or
status. A row with a single action is pressable as a whole.

### Card

For anything chosen or bought: upgrades, shop items, weapons.

```
┌──────────────────────────────────┐
│ ◉       ÉPICA · HABILIDAD     Ⓠ  │   emblem 56 · rarity tag (LABEL) · input glyph
│ emblem  Torbellino               │   name (TITLE)
│         +20% daño en área        │   one effect line (BODY), number first
└──────────────────────────────────┘
```

- The frame is the rarity colour; Común keeps `BRONZE`.
- One effect line. No paragraphs. A longer description belongs in a detail pane.
- The price, when there is one, replaces the input glyph: a `DATA` number with the currency
  emblem, `DANGER` when unaffordable.
- Owned or equipped is a `LABEL` tag in the corner, and the card is `Selected`.
- Epic and Legendary cards may carry a `GlowAura`. Nothing else is ornamented.

### Chip, tag and badge

- **Tag:** `LABEL` text on a `CORNER_TIGHT` plate, 20 units tall. States a category or status.
- **Buff chip:** a `36` square with the buff's emblem, its seconds as `DATA` beneath the emblem,
  and a draining border in the buff's colour. No name; the emblem is the name.
- **Counter badge:** a round `DANGER` seal with a `DATA` number (`+2` pending choices).
- **Pips:** 6-unit dots along an element's edge for small counts: ability level, dash charges.

### Bars

Track is `INK`; fill is the state colour; `CORNER_TIGHT`.

| Bar | Height | Notes |
|---|---|---|
| Own health | `14` | Number inside (`DATA`). Fill turns `DANGER` under 25%. Quarter ticks |
| Squad health | `6` | Under the teammate's name |
| Boss health | `16` | Phase notches. Name above in `PANEL_TITLE` |
| Progress and meters | `8` | Style rank, Sobrecarga, revive, channel |

### Actuator

The circular combat control (`ui.Actuator`).

- **Ring:** the identity colour of what it does. Thicker and `TEXT`-coloured when selected.
- **Core:** the action's emblem. Never an abbreviation.
- **Fill:** sweeps bottom to top as the cooldown recovers (see
  [below](#circular-cooldown-clipping-no-canvasgroup)). While cooling, the remaining seconds
  show as `DATA_L` over a dimmed emblem.
- **Pips:** ability level and extra charges (double dash) sit on the ring as pips.
- **Glyph:** the casting input at the lower right. Hidden on touch.
- **States:** ready (full ring), cooling (dim emblem, seconds), unavailable (45% and no ring),
  active or held (ring in `FOCUS`), empty slot (no actuator at all).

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
and stays until answered or expired.

`client/ui/Toast` draws one. Exceptions to the four seconds: a trip to the Lobby that goes on or fails
during the next run (`RunNotice`), the news of a run (`Config.RUN_NEWS_SECONDS`, 8 s), and the warning that
saved progress could not be loaded (`Config.PROFILE_NOTICE_SECONDS`, 10 s): nothing else says them. It sits 8 units under
the upgrade cards; on a compact screen it takes the banner's header slot instead, covering the header
while it is up. It wraps only on a screen too narrow for one line, and then, on compact, it reaches
the cards (`Toast`, `Theme.upgradeBanner`).

### Settings controls

- **Toggle:** a row whose trailing element is a two-state switch; the whole row is pressable.
- **Slider** (`theme/Slider.luau`): the track is a `GuiButton` so a drag never turns the camera. Value
  shown as `DATA`. It takes a binding, follows the pointer outside itself until it is let go, and with
  the focus takes the D-pad's left and right. The caller decides the step and when to save.
- **Choice:** two to four options as tabs; more than four as a list of rows.

### Tree node

For the permanent skill tree: a `48` round node (`60` hit area on touch) with the stat's emblem.

| State | Look |
|---|---|
| Locked | `IRON_DARK` ring, `MUTED` emblem |
| Available, cannot afford | `BRONZE` ring, cost in `DANGER` |
| Affordable | `FOCUS` ring with a slow pulse |
| Owned | `VITAL` ring, `TEXT` emblem, lit connector behind it |

Connectors run at right angles: `IRON_DARK` when locked, `BRONZE` when owned. Selecting a node
opens its detail in the window's second pane (wide) or as a sheet (compact); the buy button is
that pane's primary.

### World-space markers

Overhead and ground markers follow the same colour law as the HUD. An overhead marker is at
least `28` units; it shows a shape first (`!`, `▼`, a ring) and text never. Gold and red are
reserved as described under [Colour](#colour).

### Empty, loading and error

Every list and every pane has all three: an empty state (one `BODY` line saying what would be
here and how to get it), a loading state (the surface with a `MUTED` label, never a blank), and
an error state (a `DANGER` tag and a retry button). A silent failure also reports through
`Diagnostics.fault`.

### Circular cooldown clipping (no `CanvasGroup`)

`Frame.ClipsDescendants` clips to a rectangle, not to a `UICorner`. To fill a circle from bottom
to top at 60 fps without a `CanvasGroup`, `ui.Actuator` places a circular child with a `-90°`
`UIGradient` whose `Transparency` steps at the current charge binding. React never re-renders
while a cooldown animates.

---

## Screen templates

Every screen is one of five templates. The template fixes its layer, its ornament tier and how
it closes.

| Template | Layer | Tier | Blocks the fight? | Examples |
|---|---|---|---|---|
| **HUD** | `HUD` | HUD | No | `CombatHud` |
| **Banner** | `BANNER` | HUD | No | `UpgradeChoice`, toasts, invites |
| **Station** | `STATION` | Station | No (hub only, or over a live run) | Party, shops, skill tree |
| **Moment** | `MOMENT` | Moment | The run is not in progress | `StartScreen`, `RunResult` |
| **Modal** | `MODAL` | Station or Moment | No | Controls, settings, wipe-revive, confirm |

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
| **Top-left** | You, then your squad, then timed buffs | Vitals plate `240×44`; squad rows `22` tall; buff chips in one row | Vitals `200×40`; squad rows show bar and downed badge only; buffs in one row |
| **Top-centre** | Where you are in the run; choices waiting | Sector pill `32` tall, at most `360` wide; three cards `208×88` | Pill `28` tall; three cards sharing the width, `72` tall, emblem + name + number |
| **Top-right** | How well you are fighting; the system button | Rank letter, its bar, the Sobrecarga meter; one `≡` icon button | Rank letter and bar only; `≡` button |
| **Centre** | Nothing persistent | Moments under `1.5 s` (rank up, perfect dodge) and world markers | same |
| **Bottom-centre** | The boss; things you must react to now | Boss bar `520` wide; at most two prompts above it | Boss bar between the thumbstick and the arc, `280`–`420` wide |
| **Bottom-right** | Your actions | Readout arc | Touch arc around the jump button |
| **Bottom-left** | The thumbstick on touch | Empty (dev pills in non-production) | Nothing of ours |

Rules:

- **The upper banner never passes 22% of the screen's height**, and nothing of the HUD enters
  the middle half of the screen.
- **State about your own character shows on your character first**: a ring at your feet for a
  charge or a channel. A HUD prompt appears only when the player must be told *what to press*
  (escaping a grab), and then it carries the input glyph. Priority when several apply: downed,
  grabbed, stunned, charging.
- **The HUD teaches nothing.** `HOLD 2.0s`, `PARRY` and `GUARD` under an actuator are a manual;
  that belongs in the Controls screen and in first-run hints.
- **A HUD element never takes over an input that is doing something else in a fight.**
- One `≡` button opens controls and settings on every input mode.

### Station

A window on wide, a sheet on compact, as drawn under [Window](#window-wide-and-sheet-compact).
In the hub the world stays visible behind the scrim. A station screen opened during a run does
not pause it, so it never covers the top-left vitals.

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
  it is open and shows those glyphs.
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
  `PANEL` pass; `BRONZE` does not, which is why it is a line colour.
- No state is told by colour alone.
- Nothing flashes more than three times a second.
- Three settings shape the UI, and every component honours them: interface size (a multiplier
  on the scale, 80%–120%), reduced motion, and screen shake.

---

## Adding a screen

1. Find it in `plans/gdd/ui.md`. If it is not there, it is not designed yet.
2. Pick its template. That gives the layer, the tier and how it closes.
3. Draw it at `953×536` (phone) first, then at `1280×720`. If it does not fit the phone, cut
   content rather than shrinking text.
4. Build it from `ui.*` components and tokens: no colour, font, radius, text size or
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
| 3 | No type roles; screens pass numbers. 48 of 105 literal text sizes are under 12 units | every `ui/` folder |
| 4 | No spacing scale, no named layers; ten screens pass a `displayOrder` literal | every `ui/` folder, `Mount.luau` |
| 5 | Colour literals in screens | `StyleBadge` (8), `Buffs` (7), `SquadPanel` (17), `UpgradeChoice` (4), `HazardArc`, both shops, `HubRosterPanel` |
| 6 | Font literals outside the palette (10) | several `ui/` files |
| 7 | 44 uses of `radius = 2`, plus `0`, `1`, `4`, `5`, `11`, against `CORNER = 3` | several `ui/` files |
| 8 | Token renames: `HAZARD`→`FOCUS`, `STRIKE`→`DANGER`, `ARCANE_BLUE`→`ALLY`, `MONO_FONT`→`DATA_FONT`; aliases `PANEL_LIGHT`, `BORDER`, `HIGHLIGHT` removed | `Palette.luau` and every reader |
| 9 | Hit areas under the floor on touch: menu close buttons (`36×30` / `36×32`), touch actuators `60` and `74` | `HubPartyUi/init`, both shops, `HazardArc` |
| 10 | Component states: hover and press exist in two files; no focus ring, no disabled or busy state on `ui.Button` | `Widgets.luau` |
| 11 | Gamepad focus is not set in these screens (they bind their own buttons) | `StartScreen`, `UpgradeChoice` |
| 13 | No shared window, sheet, modal, tabs, row or toast component; each screen builds its own | `Widgets.luau` |
| 14 | Actuators show `ATK` / `DSH` / `BLK` / `SOB` | `HazardArc.luau` |
| 15 | Two emblem sets for the same abilities | `features/combat/ui/AbilityEmblems.luau` and `ui/theme/CardEmblems/AbilityEmblems.luau` |
| 16 | Ornament on a HUD element (crest and medallions on the sector header) | `CombatHud/SectorHeader.luau` |
| 17 | Buffs are stacked text chips; passives are text badges in the vitals column | `CombatHud/Buffs.luau`, `VitalsPanel.luau` |
| 18 | Heavy charge and stun are HUD plates rather than marks on the character | `CombatHud/UrgentOverlays.luau` |
| 20 | Mixed sci-fi and gothic vocabulary; English abbreviations | most screens; needs a glossary in `plans/gdd/` |
| 21 | "Hazard Arc" still names the system | `Widgets.luau` and `HazardArc.luau` headers, `AbilityEmblems.luau`, `plans/roadmap.md` |
| 22 | Nothing enforces tokens. A `ui-tokens` suite in `make test` should fail on a colour, font, text-size, radius or `displayOrder` literal under `client/features/*/ui/` | `scripts/run-tests.luau` |

Two rules above collide with behaviour the GDD currently specifies, and need a design decision
there before the code changes:

- **`UpgradeChoice` takes `Q` / `E` / `F` away from Dash, Ability and Block while a choice is
  showing** (`plans/gdd/ui.md`). That breaks "a HUD element never takes over an input that is
  doing something else in a fight".
- **Casting on keyboard is two steps**: `1` / `2` / `3` selects a slot, then `E` casts it. A
  gamepad needs that; a keyboard does not, and the direct-cast scheme already exists as an
  option rather than the default.
