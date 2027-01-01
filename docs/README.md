# docs/

How the involved parts of this codebase work. One file per subsystem, each explaining the
decisions and the failures behind them — the long-form half of what would otherwise be a
thirty-line comment block at the top of a module.

| | |
|---|---|
| [abilities.md](abilities.md) | The 13 active abilities drafted through the 1-of-3 run upgrade pool: catalogue, ownership, the shared `UseAbility` remote, and their maths |
| [combat.md](combat.md) | The player's kit, the enemy archetypes, 4 bosses, and the waves — and who decides what |
| [controls.md](controls.md) | The settings window: desktop control schemes (Movement, Mouse Aim, Keyboard Only), aim resolution, rebinding, sound and picture preferences, persistence |
| [run.md](run.md) | 5-floor 25-room randomized run loop, 5 arena layouts, North Blast Door transitions, victory/defeat, and Retry |
| [upgrades.md](upgrades.md) | Zero-pause 1-of-3 run upgrades, queue, 3-slot replacement, Lv. 1–4 ranks, rarities, synergies, and movement passives |
| [style.md](style.md) | The Style Rank: where its points come from, live/reset/decay, attributes, and the drop bonus |
| [kits.md](kits.md) | Blender kits: one `make kits` from a saved `.blend` to game assets, and how copies placed in Studio maps stay current |
| [kit-fit.md](kit-fit.md) | Making kit assets fit together: the faults to look for (floating parts, posts poking through, glass edges, crossed bars), how to fix them by hand or as a `part_passes.py` rule, and how to check |
| [places.md](places.md) | The two places (Lobby and Run) of one universe: how a place knows which it is, Studio-owned worlds and `make pull`, and travel between them |
| [hub-and-party.md](hub-and-party.md) | The Lobby's Hub room, open/private 1–4 player parties, `HubPartyUi`, and the party's hand-off to a Run |
| [revive.md](revive.md) | Co-op Downed state, 5 s proximity ally revive, the paid group revive, Squad Vitals HUD, and 1–4 player wave/boss scaling |
| [debug-tools.md](debug-tools.md) | In-game admin Dev Panel, contracted debug commands, playtest presets, and live visual overlays |
| [tonemapping.md](tonemapping.md) | Active AgX Punchy post-processing, reference tonemappers (Khronos PBR Neutral, AgX, ACES…) and 1024×32 LUT pipeline |
| [persistence.md](persistence.md) | Saved player profiles: the session lock and how it crosses the teleport, `ProfileService`, when nothing is saved, and erasure requests |
| [progression.md](progression.md) | Cenizas on the server: when a run pays, the ledger that stops it paying twice, the Hazañas and their badges, purchases and why they are refused, the attributes, and the unlocks screen |
| [monetization.md](monetization.md) | Robux products: the path of a receipt, when it is confirmed, how a lost or repeated one is recovered, testing without paying, and the group blessings and Cenizas boost in a run |
| [localization.md](localization.md) | Every text in Spanish and English: the string tables, the one lookup, how the server names a text without writing it, and how to add one |
| [net-contract.md](net-contract.md) | How a client talks to the server, and why every remote is declared |
| [ui-architecture.md](ui-architecture.md) | Screens, scaling, stores, hooks — and the rules that are not style choices |
| [ui-design-system.md](ui-design-system.md) | The Reliquia Gótica design system: tokens, components, screen templates, HUD zones, per-input interaction rules, and what the code does not follow yet |
| [../ui-mockups/](../ui-mockups/README.md) | The screens in HTML inside a viewport that reproduces the game's scaling; open `index.html`. `design/` holds the page each screen is built from ([ui-design-system.md](ui-design-system.md#designing-a-screen)) |
| [telemetry.md](telemetry.md) | Reading a published server, and why silent failures must report |
| [analytics.md](analytics.md) | What players do: which event answers each question, where to look in Creator Hub, why there are two funnels, and Roblox's limits |
| [environments.md](environments.md) | Two experiences, what is live in each, and feature flags |
| [testing.md](testing.md) | What can be checked without Studio, and what cannot |
| [roblox-gotchas.md](roblox-gotchas.md) | Engine behaviour that has already cost somebody a day |

Design lives elsewhere: [`plans/gdd/`](../plans/gdd/) is *what the game is*, this folder is
*how it is built*. A change to what a player experiences touches the GDD; a change to how it is
implemented touches these.

## Two rules

**A doc and its feature change in the same commit.** These are load-bearing — agents read them
before working on a subsystem, and so does anybody returning to one after a month. One stale
file is enough for people to stop trusting all of them. If a PR changes how a subsystem works,
it changes that subsystem's doc; if the subsystem is new and involved enough to need one, the
PR adds it.

**Code comments reference these, they do not duplicate them.** A comment in a module says the
one thing you need to know *at that line* — usually what breaks if it changes — and links here
for the rest:

```lua
-- The root's container is the ScreenGui itself, never a Folder: a Folder has no ResetOnSpawn,
-- so the respawn reset takes the ScreenGui inside it with it. See docs/ui-architecture.md.
```

Not a thirty-line essay above every module. A long block goes unread at exactly the moment it
matters, drifts from the code beneath it, and cannot be linked to from anywhere else — the same
paragraph then gets written again in the next module that needs it.

Keep the reason in the code. Move the argument here.
