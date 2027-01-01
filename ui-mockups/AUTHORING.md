# Writing a mockup page

This file is the contract for the pages in this folder, which copy what a screen's Luau draws.
A page under `design/` shares the skeleton and the stage, and differs in four things: it is the
authority and the Luau is built from it; it links `../shared/kit.css` as well and is built from
`k-*` and `t-*` classes; its `<body>` carries `data-home="../index.html"`; and it stays inside
what `make ui-lint` allows (tokens only, nothing Roblox cannot draw). See
[docs/ui-design-system.md](../docs/ui-design-system.md#designing-a-screen).

The next section is for a page under `design/`; what follows it describes the copies, and the
[skeleton](#page-skeleton) and [the stage](#what-the-stage-gives-you) serve both.

## A design page

```html
<link rel="stylesheet" href="../shared/reliquia.css">
<link rel="stylesheet" href="../shared/kit.css">
<script src="../shared/stage.js" defer></script>
<script src="../shared/kit-data.js" defer></script>
<script src="../shared/kit.js" defer></script>
```

Copy a component's markup from `design/kit.html`, which shows each one in each state.

| Class | What it is | Kit module |
|---|---|---|
| `t-*`, `c-*`, `upper`, `truncate`, `clipped` | A type role, a colour, capitals, one line, a few lines | `Type` (`Kit.Text`) |
| `k-btn` + `primary`, `danger`, `quiet`, `block`, `inline` | A button | `Button` (`Kit.Button`) |
| `k-btn icon` with `face` | A square button with an emblem | `Button` (`Kit.IconButton`) |
| `k-tabs`, `k-tab`, `k-tab-detail` | The sections of a window; a second line in one | `Tabs` (`Kit.Tabs`) |
| `k-choices` | Two to four values of a setting, in a grid of `k-tab` | `Tabs` (`Kit.Choices`) |
| `k-row`, `k-row-text`, `k-row-title`, `k-row-label`, `k-row-trailing` | A line of a list; `is-static` when it is not pressed | `Row` (`Kit.Row`) |
| `k-switch`, `k-check` | On or off, at the right or the left of a `k-row` | `Toggles` (`Kit.ToggleRow`, `Kit.CheckRow`) |
| `k-slider`, `k-slider-label`, `k-slider-value` | A value dragged along a track | `Toggles` (`Kit.Slider`) |
| `k-card`, `k-card-text`, `k-card-eyebrow`, `k-card-title`, `k-card-body`, `k-card-corner`, `k-card-footer` | Something chosen or bought | `Card` (`Kit.Card`) |
| `k-scrim`, `k-window`, `k-window-header`, `k-window-words`, `k-window-title`, `k-window-subtitle`, `k-window-body`, `k-window-footer` | A station's window, and its sheet | `Window`, `WindowParts` (`Kit.Window`) |
| `k-reason` | Why the primary cannot be pressed | `WindowParts` (`footer.reason`) |
| `k-pane` + `list`, `detail` | A recessed well in a window's body | `Pane` (`Kit.List`, `Kit.Pane`) |
| `k-modal`, `k-modal-title`, `k-modal-body`, `k-actions` | One decision | `Dialog` (`Kit.Modal`) |
| `k-moment`, `k-moment-words`, `k-moment-eyebrow`, `k-moment-title` | A ceremony between fights; `has-corner` with a button in its corner | `Dialog` (`Kit.Moment`) |
| `k-grid` | Cards in lines of `--columns`, for a pane that scrolls | `Stack` (`Kit.Grid`) |
| `k-stack`, `k-divider`, `k-section`, `k-steps` | A column or a line, a hairline, a heading, where a flow is | `Stack` |
| `k-facts`, `k-fact`, `k-fact-label` | A label and its value, in lines | `Stack` (`Kit.Fact`) |
| `k-empty` | Nothing here, loading or failed | `Stack` (`Kit.Empty`), `Pane` (`Kit.List`'s `status`) |
| `k-tag`, `k-badge`, `k-pips`, `k-currency`, `k-stat` | A status, a count, a small count, money, a big number | `Marks` |
| `k-emblem`, `k-medallion` | An icon; an icon in its ring | `Emblem` |
| `k-bar` + `own`, `ally`, `boss`; `k-bar-label`, `notch` | Health, or progress | `Bar` (`Kit.Bar`) |
| `k-panel`, `k-pill`, `k-prompt`, `k-toast`, `k-marker` | The HUD's plate, its line, what to press, news, a mark in the world | `Hud` |
| `k-buff` | A timed buff | `Marks` (`Kit.Buff`) |
| `k-glyph`, `k-hint` | The input of an action; the same with its words | `Hud` (`Kit.Glyph`, `Kit.Hint`) |
| `k-actuator`, `k-seconds` | A combat control, its cooldown | `Actuator` (`Kit.Actuator`) |
| `k-node` with `disc`, `k-node-under`; `k-connector` | A node of the tree and the line to the next | `Actuator` (`Kit.Node`, `Kit.Connector`) |


- **States** are pinned with `is-hover`, `is-pressed`, `is-focus` (seen with the gamepad input),
  `is-selected`, `is-disabled` and `is-busy`; a mark without a state takes `is-off`.
- **Modifiers**, by class:

  | On | Modifiers |
  |---|---|
  | `k-btn` | `primary`, `danger`, `quiet`; `block`, `inline`; `icon`; `tertiary` in a window's footer. `kit.js` adds the `ENTER` prompt to an enabled footer primary, unless it has `data-enter="off"`; in a modal or a moment write the `k-glyph` yourself, and none where the Luau says `isEnterBound = false` |
  | `k-row`, `k-card` | `is-static`; a card also `is-glowing` (epic and legendary) |
  | `k-switch`, `k-check`, a pip (`<i>`) | `is-on` |
  | `k-currency` | `short` (cannot be paid), `is-off` |
  | `k-tag`, `k-emblem`, `k-medallion` | `is-off` |
  | `k-badge` | `wide` (two digits) |
  | `k-bar` | `own`, `ally`, `boss`, `meter`; `is-danger` |
  | `k-steps > span` | `is-past`, `is-here` |
  | `k-stack`, `k-panel` | `line`; a panel also `toned` |
  | `k-scrim` | `modal` (a modal's and a moment's) |
  | `k-window` | `aside` (opens over a live run: no sheet on a compact screen; `isAside` in the Luau) |
  | `k-pane` | `list`, `detail` |
  | `k-actuator` | `main`, `is-held`, `is-selected` (with an `<i class="k-selected">`), `is-cooling`, `is-pressed`, `is-off` |
  | `k-buff` | `is-harmful` |
  | `k-node` | `is-locked`, `is-short`, `is-affordable`, `is-owned`; with `is-selected`, `is-disabled` |
  | `k-connector` | `is-owned` |
  | `k-glyph` | `small`; `data-gamepad-only` |
- **Knobs** go in a `style`: `--tone` (a colour token), `--v` (a value, 0..1), `--lost`, `--w` and `--h`
  (a window, in units), `--trail` (a row's trailing box), `--corner-width` (what a card's first line leaves its corner), `--columns`,
  `--cell` (a grid's line), `--lines`, `--at` (a notch). `--tone`
  reaches what is inside, so set it on the part it is for. Never set a token.
- **Upper case is the kit's.** Write the words as they are in `Strings/es.luau`; the class
  upper-cases buttons, tabs, tags, row labels and titles, and so does its module.
- **Emblems and input glyphs are named**, never drawn: `data-emblem`, `data-size`, `data-action`
  ([Emblems in a design](../docs/ui-design-system.md#emblems-in-a-design)).
- **`data-m="Name"`** on the parts worth measuring, with the name their instance has in the Luau:
  `tools/measure.sh` compares where the two put them.
- **`data-touch-controls="off"`** on a `<section>` whose sheet puts the thumbstick and the jump button away.
  It only acts on a compact screen, as in the game. A section with a `k-modal` or a `k-moment` needs
  nothing: those put them away on any touch device.
- **A page's own CSS is layout**: which pane a compact screen shows, a pane's inside. Widths, heights and
  offsets may be numbers, in px; colours, type, line heights, radii, strokes and spacing are tokens, in a variable of
  the page too. It never gives a `k-*` class a colour, a font, a border or a background.
- **One `<style>`, and only the shared stylesheets and scripts.** A script may set a place or a knob
  (`style.setProperty("--middle", …)`), never a font or CSS text.
- **`make ui-lint` checks the names as well**: a `k-*` class that is not in `kit.css`, a class without a
  rule, a variable nobody defines, a `data-m` no instance has. A modifier the CSS has no rule for, like
  `meter`, is known by being in the tables above. What it counts is in
  [docs/ui-design-system.md](../docs/ui-design-system.md#what-the-checks-count).

## A copy of an older screen

One HTML file per screen, in this folder. Each is a faithful static copy of what the Luau code
draws, inside a simulated game viewport. **The Luau source is the authority**, then
`docs/ui-design-system.md` and `plans/gdd/ui.md` for intent.

## Page skeleton

```html
<!doctype html>
<html lang="es">
<head>
<meta charset="utf-8">
<title>StartScreen · The Complex</title>
<link rel="stylesheet" href="shared/reliquia.css">
<script src="shared/stage.js" defer></script>
<style>/* page-only rules */</style>
</head>
<!-- Sources: src/client/features/run/ui/StartScreen.luau -->
<body data-screen="StartScreen" data-source="src/client/features/run/ui/StartScreen.luau" data-backdrop="run">

<section data-state="solo" data-label="En solitario" data-backdrop="run">
  <!-- children positioned absolutely, in design units -->
</section>
<section data-state="group" data-label="En grupo"> … </section>

</body>
</html>
```

- A `<section data-state>` is one full `Scaled.Frame`: `position:absolute; inset:0`, sized to the
  **room** in design units (1280×720 at the reference). `stage.js` applies the `UIScale`.
- `data-backdrop`: `run`, `boss`, `lobby`, `dark` or `none` (the 3D world is a stand-in).
- One section per meaningful state the code can show: each tab, empty / loading / error, leader
  vs member, solo vs group, each sub-step. Use realistic sample data taken from `Config`.
- Read `shared/kit.css` before writing: it has the components. `shared/reliquia.css` has the stage and the Gothic ornaments.

## What the stage gives you

CSS variables on `.room`: `--room-w`, `--room-h`, `--scale`, `--inset` (Roblox top bar,
`Layout.inset()`), `--margin` (20 wide / 12 compact), `--band` (touch thumbstick strip,
`Layout.band()`), `--jump` (`Layout.jumpClearance()`).

Body classes, for the branches the Luau takes on `metrics.compact`, `metrics.touch` and the input mode:
`is-wide` / `is-compact`, `is-portrait`, `is-touch` (layout), `in-kbm` / `in-gamepad` / `in-touch`.
Helpers: `.only-wide`, `.only-compact`, `.hide-touch`, `.only-kbm`, `.only-gamepad`, `.only-touch`.

A browser media query is wrong here: the simulated viewport is not the browser window. Where the
Luau computes a size from `room` with arithmetic CSS cannot express, listen for the `mk:render`
event (`detail.metrics`, `detail.input`, `detail.touch`) and set sizes from a small inline script.

## Roblox → CSS

| Roblox | CSS |
|---|---|
| `UDim2.new(sx, ox, sy, oy)` | `calc(sx*100% + ox px)` |
| `AnchorPoint (ax, ay)` | `transform: translate(-ax*100%, -ay*100%)` |
| `BackgroundTransparency t` | alpha `1 - t` |
| `UIStroke` (Border) | `box-shadow: 0 0 0 <thickness> <color>` (drawn outside, like the stroke) |
| `UICorner` | `border-radius` |
| `UIGradient Rotation = 90` | `linear-gradient(180deg, …)` |
| `UIListLayout` / `UIGridLayout` | flex / grid, `Padding` → `gap` |
| `UIPadding` | `padding` |
| `TextSize n` | `font-size: npx`, line-height about 1.15 |
| `Enum.Font.Antique` | `.f-display` (Balthazar) |
| `Enum.Font.Merriweather` | `.f-title` / `.f-body` |
| `Enum.Font.GothamBold` | `.f-data` (Montserrat Bold) |
| `TextStrokeTransparency` | `.ink-stroke` |
| `Attr.vfxImage` textures, procedural emblems | CSS or inline SVG drawn to match; no external images |

Copy sizes, offsets, colours, fonts and text sizes **literally** from the code. Strings come from
`src/shared/core/Strings/es.luau` (Spanish is the source language), never invented.

## Rules

- Do not edit `shared/`. Anything one page needs goes in that page's `<style>`.
- No external assets except the fonts `reliquia.css` already imports.
- `.mk-note` is for annotations about the mockup (who sees this, when). It is hidden in bare mode.
- Render and look before calling a page done:
  `tools/shot.sh <page.html> <pc|hd|tablet|phone|phonexl|portrait> <state> <out.png> [kbm|gamepad|touch]`
  (a state the page does not have is an error)
