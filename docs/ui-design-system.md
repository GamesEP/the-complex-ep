# UI Design System — Reliquia Gótica

The shared visual and layout grammar for **The Complex**, inspired by dark-fantasy classics like
*Diablo* and *Darkest Dungeon*. It combines two complementary layers into one forged-iron &
carved-stone language:

- **Top, Hub & reliquary surfaces ("Reliquia Gótica"):** dark obsidian and weathered slate plates
  (`CORNER = 3`), forged iron borders with double-bevel frames, thorny corner ornaments, central
  skull/gargoyle crests, antique bronze (`#8c6239`) and old gold (`#c5a059`) lettering, crimson wax
  seals (`#800c0c`), incandescent ember glows, and muted arcane auras (violet, cyan, steel blue).
- **Bottom-right tactile controls & upgrade nodes ("Medallón de Combate"):** circular forged-steel
  actuators (`CORNER_ROUND = 999`) with dark stone cores and `2.5px` luminous semantic outer rings
  arranged in a right-thumb arc.

Every visual asset is built procedurally in Luau (`Palette.luau`, `Widgets.luau`,
`GothicOrnaments.luau`, `GothicCursor.luau`) plus already-uploaded project textures resolved through
`ReplicatedStorage:GetAttribute(Attr.vfxImage(...))` (`softGlow`, `chainLinks`, `groundCracks`,
`runeCircle`, `whirlwindSwirl`, `impactStar`) — zero external image URLs.

The values live in `src/client/ui/theme/Palette.luau`, shared primitives live in
`src/client/ui/theme/Widgets.luau`, Gothic decorative primitives live in
`src/client/ui/theme/GothicOrnaments.luau`, and the custom forged-dagger desktop pointer lives in
`src/client/ui/GothicCursor.luau`. Never hardcode colours or corner radii inside feature screens.

---

## Colour Tokens (`Palette.luau`)

| Token | Hex | RGB | Role |
|---|---|---|---|
| `INK` | `#0D0D0F` | `13, 13, 15` | Deep obsidian backing, bar tracks, outer shadows |
| `OBSIDIAN` | `#111014` | `17, 16, 20` | Dark recessed stone backgrounds & vignettes |
| `PANEL` | `#161419` | `22, 20, 25` | Default carved-slate panel fill |
| `STEEL` (`PANEL_LIGHT`) | `#221F26` | `34, 31, 38` | Secondary dark-stone surface, actuator core base |
| `STEEL_TOP` | `#36313A` | `54, 49, 58` | Top highlight stop of machined/forged `UIGradient` |
| `IRON_DARK` | `#2E2B2F` | `46, 43, 47` | Quenched wrought-iron outer frame fill & unselected plates |
| `IRON_LIGHT` | `#746E72` | `116, 110, 114` | Forged-iron specular rim, corner spikes, iron seals |
| `STONE_SLOT` | `#1E1B20` | `30, 27, 32` | Carved stone squad/roster slot base |
| `STONE_SLOT_TOP` | `#2E2A30` | `46, 42, 48` | Top bevel gradient stop on carved stone rows |
| `BRONZE` (`BORDER`) | `#8C6239` | `140, 98, 57` | Antique bronze rims, engraved runes, sub-plaques |
| `BRONZE_DARK` | `#4E341E` | `78, 52, 30` | Deep weathered bronze fill |
| `GOLD_OLD` | `#C5A059` | `197, 160, 89` | Antique gold Gothic titles, launch button typography |
| `EMBER` | `#F28426` | `242, 132, 38` | Active forge glow, selected difficulty flame, heavy charge |
| `EMBER_CORE` | `#FFCE5E` | `255, 206, 94` | Incandescent hot ember border/text highlight |
| `BLOOD` | `#800C0C` | `128, 12, 12` | Crimson wax seals, boss/danger accent, queue badges |
| `BLOOD_BRIGHT` | `#C42426` | `196, 36, 38` | Crimson wax highlight ring & alert trim |
| `HAZARD` (`HIGHLIGHT`) | `#E0AE4C` | `224, 174, 76` | Sector tags, stat upgrades, active Slot 1, parry flash |
| `STRIKE` | `#DA2C34` | `218, 44, 52` | Attack anchor ring, Boss HP bar, low-health danger |
| `KINETIC` | `#74C6E8` | `116, 198, 232` | Dash actuator, movement passives (`2x Dash`, `2x Jump`) |
| `VITAL` | `#52C67E` | `82, 198, 126` | Player HP bar, room-cleared confirmation |
| `ARCANE_PURPLE` | `#B060F4` | `176, 96, 244` | Epic upgrade reliquary aura, Ability slot 3 |
| `ARCANE_CYAN` | `#6CCCE4` | `108, 204, 228` | Passive upgrade runic aura, Hub roster title |
| `ARCANE_BLUE` | `#4C98F5` | `76, 152, 245` | Rare / active ability reliquary aura |
| `ABILITY_1` | `#E0AE4C` | `224, 174, 76` | Active ability slot 1 (`HAZARD`) |
| `ABILITY_2` | `#4ED0A2` | `78, 208, 162` | Active ability slot 2 |
| `ABILITY_3` | `#B060F4` | `176, 96, 244` | Active ability slot 3 (`ARCANE_PURPLE`) |
| `GUARD` | `#D6CCBC` | `214, 204, 188` | Block / Parry idle ring (flashes `HAZARD` while blocking) |
| `HEAVY` | `#F28426` | `242, 132, 38` | 2-second Heavy Attack charge ring (`EMBER`) |
| `GRAB` | `#CC3068` | `204, 48, 104` | Grabber escape mash bar & trapped Attack pulse |
| `BUFF_DAMAGE` | `#E8522C` | `232, 82, 44` | Temporary damage drop buff |
| `BUFF_SPEED` | `#74C6E8` | `116, 198, 232` | Temporary speed drop buff |
| `BUFF_DEFENSE` | `#C5A059` | `197, 160, 89` | Temporary map defense buff |
| `TEXT` | `#EEE5D2` | `238, 229, 210` | Primary bone-ivory high-contrast copy |
| `PARCHMENT` | `#D4C8B2` | `212, 200, 178` | Weathered parchment card descriptions |
| `MUTED` | `#9A9086` | `154, 144, 134` | Secondary labels, slot hints, commit stamps |

---

## Typography, Geometry & Procedural Ornaments

| Token | Value | Use |
|---|---|---|
| `DISPLAY_FONT` | `Enum.Font.Antique` | Dramatic serif Gothic display headers, Hub titles, upgrade headings |
| `TITLE_FONT` | `Enum.Font.Merriweather` | Panel subtitles, button labels, upgrade card titles |
| `BODY_FONT` | `Enum.Font.Merriweather` | Weathered-parchment descriptions and Hub notices |
| `MONO_FONT` | `Enum.Font.GothamBold` | 60 FPS numeric telemetry, cooldown timers, wave counters, keycaps (`Q`/`E`/`F`) |
| `CORNER` | `3` | Carved stone & wrought-iron plates, bars, upgrade reliquaries |
| `CORNER_ROUND` | `999` | Circular combat actuators, wax seals, side medallions |
| `ACCENT_WIDTH` | `3` | Semantic accent bar on compact HUD plates |
| `STROKE` | `1.5` | Forged-iron / antique-bronze plate border |
| `ACTUATOR_STROKE` | `2.5` | Luminous semantic ring around circular actuators |

### Gothic Primitives (`GothicOrnaments.luau` & `GothicCursor.luau`)

- `StoneSurface`: weathered obsidian/slate backing with vertical bevel `UIGradient`, inner recessed
  stroke, and subtle `groundCracks` texture tint.
- `GlowAura`: radial soft-glow backdrop (`softGlow` asset) used for forge embers on the selected
  difficulty plate, chained launch hover glow, and rarity auras behind upgrade reliquary cards.
- `CornerSpikes`, `SkullCrest`, `SideMedallion`: procedural wrought-iron spikes, horned skull crest,
  and gargoyle/sigil medallions framing the Hub diptych, `SectorHeader`, and Epic/Legendary cards.
- `ChainFlanks`: chained iron links (`chainLinks` asset) + engraved bronze rune tablets (`ᚦ` / `ᚱ`)
  and glowing embers flanking the `INICIAR RUN` launch plate.
- `HeraldicWatermark`: faint centered shield & rune watermark behind `AGENTES EN EL HUB`.
- `KeycapSeal`: circular crimson wax seal (`Q` / Epic), carved runic stone seal (`E` / Passive), or
  forged-iron seal (`F` / Rare & Ability).
- `CardEmblems` (`src/client/ui/theme/CardEmblems/`): 25 sculpted dark-fantasy reliquary emblems
  inside a recessed dark-obsidian medallion (`56×56`, cast drop-shadow relief + forged highlight
  edges) covering all 40 upgrade cards — bespoke icons for all 9 active abilities (`whirlwind`,
  `roar`, `cuirass`, `lance`, `twinDaggers`, `tripleSlash`, `sanctuary`, `stainedDome`,
  `stormNova`), 8 stats (`runicBlade`, `parryCrest`, `wingedBoot`, `hourglass`, `critCrosshair`,
  `bloodChalice`, `warhammer`, `cuirass`), 5 passives (`doubleWings`, `twinChevrons`,
  `shadowStride`, `swiftFlux`, `overchargeBolt`), 12 infusions (`frostCrystal`, `plagueFlask`,
  `overchargeBolt`, `relicSun`), and 6 Dúos (`duoConvergence`).
- `GothicCursor`: plain `RenderStepped` forged-steel medieval dagger pointer (`DisplayOrder = 250`)
  replacing the system mouse cursor on desktop (automatically hides/restores on touch/gamepad) with
  an ember flash on click.

### Circular Cooldown Clipping (No `CanvasGroup`)

`Frame.ClipsDescendants` clips to a rectangular bounding box, not to `UICorner`. To fill a circular
actuator from bottom to top at 60 FPS without `CanvasGroup` VRAM overhead, `ui.Actuator` places a
circular child fill layer (`CornerRadius = 999`) with a `-90°` `UIGradient` whose `Transparency`
`NumberSequence` steps cleanly at the current charge binding (`0..1`). React never re-renders while
cooldowns or heavy-charge rings animate.

---

## Screen Zones & Platform Adaptation

Every screen mounts inside `Scaled.Frame` with `IgnoreGuiInset = true` (see
[ui-architecture.md](ui-architecture.md)), adding `Layout.inset()` to every top-anchored element.

| Zone | Desktop & Console | Mobile (`metrics.touch`) |
|---|---|---|
| **Hub (`HubPartyUi`)** | Centered obsidian-and-iron diptych: forged thorny `SquadPanel` (skull crest, carved stone slot rows, molten-ember active difficulty plate, chained bronze launch button with camera shake feedback) paired beside `HubRosterPanel` (heraldic watermark, cyan serif header), lit by flickering candlelit Hub lighting in `ArenaTheme` | Stacked compact single-column Hub panels staying inside safe margins |
| **Top-left** | `Vitals` plate (`UNIT 01` + HP bar with quarter ticks), timed drop buff chips stacked directly below (semantic stripe + draining bar + right-aligned countdown), future co-op squad strips | Compact `Vitals` plate (`176` units wide) + compact timed buff chips below (keeps bottom-left free for thumbstick) |
| **Top-center** | Carved stone-and-iron `SectorHeader` bar with central skull crest and spiked side medallions + recessed bronze `MEJORA DE SALA — ELIGE 1 [Q / E / F]` sub-plaque and 3 zero-pause Gothic reliquary `UpgradeCard`s (Epic purple/gold + red wax seal, Passive cyan + runic stone seal, Rare/Ability blue/silver + iron seal) + crimson `+N` queue chip | Compact `SectorHeader` + single-row tap-sized reliquary `UpgradeCard`s staying in upper ~22% of screen |
| **Bottom-center** | Active Boss HP bar (`UNIT // OH — TITÁN DEL SECTOR`, zero collision with top `UpgradeChoice`); active `HeavyCharge`, `StunBanner` (`¡ATURDIDO!`), and `GrabEscape` urgent plates stacked cleanly above it | Same, raised cleanly above bottom margin between the left thumbstick and right touch arc |
| **Bottom-right** | Compact forged-steel combat arc (`ATK`, `DSH`, `BLK` + up to 3 switchable ability actuators with high-contrast emblems, highlighting active slot `E` via `AbilityStore`, plus discreet `2x SALTO` / `2x DASH` passive badges) | Full thumb-sized interactive `TextButton` radial arc (`52 px` `ATK`, `42 px` `DSH`/`BLK`/abilities at `0.70` floor) wrapping cleanly around Roblox's built-in bottom-right Jump button via `Layout.jumpClearance()`; tapping any ability actuator casts directly |
| **Bottom-left** | Non-production `BuildStamp` & `DevPanel` pills (`displayOrder = 50/90`) | Roblox virtual thumbstick (no gameplay HUD panels enter `Layout.band()`; dev `BuildStamp`/`DevPanel` pills move to top-right on touch) |

---

## Extending to Future Screens

All upcoming screens in [plans/gdd/ui.md](../plans/gdd/ui.md) follow the same Dark Fantasy Gothic
shape/colour rules:

- **`UpgradeChoice`:** 3 horizontal Gothic reliquary `UpgradeCard`s with rarity/kind borders &
  glow auras (`ARCANE_PURPLE`/`GOLD_OLD` for Epic, `ARCANE_CYAN` for movement passives,
  `ARCANE_BLUE`/`IRON_LIGHT` for Rare & active abilities, `GOLD_OLD`/`BRONZE` for Common, family
  tint for Infusions/Duos), custom seals (`wax`, `runeStone`, `iron`), procedural emblems, and a
  heavy hover/pick glow + camera-shake pulse. When replacing one of 3 full active slots, the 3
  cards mirror the exact ring colours of the bottom-right active actuators.
- **`RunResult` & Wipe Revive (10 Robux):** Centered carved obsidian & bronze plaque (`#161419`,
  `GOLD_OLD` / `BLOOD` top bar, serif header + clear summary metrics) paired with a high-contrast
  forged primary action trigger.
- **Permanent Skill Tree:** Engraved bronze & iron connector traces linking `ui.Actuator` circular
  medallion nodes (dim `IRON_DARK` locked → pulsing `EMBER`/`GOLD_OLD` affordable → lit
  `ARCANE_CYAN`/`TEXT` unlocked).
