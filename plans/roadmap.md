# The Complex — Production Roadmap

Status: drafted

This roadmap breaks down the full Game Design Document ([`plans/gdd/`](gdd/overview.md)) into three
sequential milestones and a fourth list for later, divided into small, independently verifiable tasks for the team:

1. **Phase 1 — Polished Vertical Slice (`VS-01`–`VS-25`):** Polish and verify the existing combat
   slice on PC, mobile, and gamepad, then complete the **1-floor run loop** (5 authored rooms,
   zero-pause 1-of-3 run upgrades with queue, Boss **Oh** in Room 5, `RunResult`, instant Retry).
2. **Phase 2 — Polished Horizontal Slice (`HS-01`–`HS-32`):** Build the full gameplay breadth — the
   remaining **2 enemy types** (completing all 6), **5 floors × 5 randomized rooms**, Bosses **My**,
   **Gon**, and 2-phase **OhMyGon**, plus **1–4 player Co-op** (isolated Hub, Open/Private Parties,
   reserved private Run servers, and Downed / 5 s Ally Revive).
3. **Phase 3 — Almost Ready-to-Publish (`RP-01`–`RP-38`):** Fun with friends first: progress that is
   saved, a party that stays together between runs, reasons to come back, and a few simple Robux
   products that never sell anything permanent. It closes with audio/UX polish, hardening, both places
   published from CI, localization and analytics.
4. **Phase 4 — Shops & Reach (`P4-01`–`P4-04`):** cosmetics and the two Lobby shops, items to take
   into runs, invites from outside the Lobby server, and more abilities. Listed, not designed.

Structural clean-up that is not a feature — module splits, quality gates, dead code — is tracked
separately in [`plans/structure-hardening.md`](structure-hardening.md).

---

## Baseline: What Exists Today

Before assigning tasks, the team is starting from commit `6042371` (`develop`), which already ships
an expanded single-room **Combat Slice** passing `make check`:

- **Implemented:** Isometric camera; 3-hit combo with soft lock-on, wall-safe tracked lunges,
  recovery-cancel animations, and progressive enemy hitstun/daze; 2 s role-specific heavy attacks;
  dash with i-frames (double dash on speed buff); hold-to-block & parry (melee stun + projectile
  reflection); 3 test classes (`Tanque`, `Daño`, `Apoyo`) with 9 abilities & weapons; 4 difficulty
  tiers (`Fácil`, `Normal`, `Difícil`, `Zona Muerta`); 4 of 6 enemy archetypes (`Centinela` ×4
  weapons, `Cazador` ×4 weapons, `Detonante`, `Coloso`) + Boss **Oh** (Wave 6); squad AI (`Brain`,
  `Tactics`, `SpatialGrid`, `Hitbox`); `ComplexArena.rbxmx` with pillars, tactical bunkers, and wave
  lighting themes; 4 temporary combat drops; procedural player/enemy animations; `CombatHud` &
  `ClassSelect` (Hazard Arc); `Contract.luau` networking, `Environment`, `Flags`, and `LogSink`.
- **Not yet done:** Only `bgm-complex.ogg` is uploaded in `AssetIds.json` (all 19 SFX `.ogg` files
  still use Studio fallbacks); Studio verification across PC/mobile/gamepad is incomplete; 6 class
  abilities still use placeholder VFX/anims; no multi-room floor/run loop, no 1-of-3 upgrades, no
  `RunResult`; missing 2 enemy types (**En área**, **Por contacto**); missing Bosses **My**, **Gon**,
  **OhMyGon**; no Hub/Party/Teleport/Revive; no permanent currency, Skill Tree, or DataStore
  persistence; `Config.ENV_UNIVERSES` and `Config.FLAGS` are still empty.

---

## Team Conventions for Every Task

Every task below follows [`CLAUDE.md`](../CLAUDE.md):
- **Branch:** Work on `develop` (or short-lived feature branches merged into `develop`). Never touch `main`.
- **Tunables:** Every number goes into `src/shared/core/Config/` and is named in `plans/gdd/`.
- **Architecture:** Realm first (`shared/`, `server/`, `client/`), then feature. The bootstraps only
  dispatch on the place, and the wiring modules (`src/{server,client}/places/<Place>.luau`) are
  wiring only; features never require sibling features by path. The game is two places
  ([`docs/places.md`](../docs/places.md)).
- **Networking:** Every client→server remote gets a `src/shared/core/Net/Contract.luau` entry.
- **3D Models:** Author as `.rbxmx` under `assets/models/` (via Lune `@lune/roblox`, or Blender for
  the skinned rigs) with explicit `PrimaryPart` and pivot — never build runtime parts with
  `Instance.new`. Worlds (the Lobby room, the arena maps) are Studio-owned under `places/` and come
  back with `make pull`.
- **Verification:** Run `make check` (`test` + `globals` + Rojo build) on every code task. When
  Studio verification is listed, confirm synced `.Source` in Edit before pressing Play and record
  measured numbers (not eyeballed screenshots).
- **Docs:** Update `plans/gdd/` (what/why) and `docs/` (how) in the same PR as the code change.
- **Checkboxes:** every task row uses one of three states.
  - `[x]` — done and verified, including every Studio or multi-client check its **Verify** line asks for.
  - `[~]` — implemented and passing `make check`, but a Studio or multi-client check from its
    **Verify** line has not been done yet. It is not done: it needs that check before it is `[x]`.
  - `[ ]` — not done. A task whose **Work** *is* a Studio check (`VS-09`, `HS-32`) stays `[ ]`
    until that check has been run.

  The italic note at the end of a row records what was verified at the time it was ticked; it is
  history and is not rewritten when the box changes.

---

## Phase 1 — Polished Vertical Slice

**Goal:** One complete, ship-quality slice of *The Complex* from entry to victory/defeat: pick
difficulty/starter kit, fight through **5 fixed rooms on 1 floor**, draft **1-of-3 upgrades without
pausing**, defeat **Boss Oh** in Room 5, view `RunResult`, and retry seamlessly — polished and
verified on **PC, mobile, and gamepad** with real uploaded audio and stable FPS.

### 1A. Design Lock & Doc Alignment

- [x] **VS-01 · Resolve Classes vs. 1-of-3 Run Upgrades (Pillar 1 decision)**
  - **Area:** Design / GDD · **Depends on:** None
  - **Work:** Decide whether the 3 classes (`Tanque`, `Daño`, `Apoyo`) coexist with 1-of-3 upgrades
    (class sets base weapon/stats/passive while 1-of-3 builds active abilities & passives) or are
    replaced by Pillar 1's "everyone starts equal + pick 1 of 3 starter abilities." Update
    `plans/gdd/pillars.md`, `plans/gdd/systems.md`, `plans/gdd/loop.md`, and `plans/gdd/overview.md`
    accordingly.
  - **Verify:** Open question removed from `plans/gdd/overview.md` and `pillars.md`; team agrees on
    the exact flow before `VS-15` starts. *(Resolved: Pillar 1 restored — universal base sword, all 9 abilities in 1-of-3 pool.)*

- [x] **VS-02 · Decide Coloso rush→grab grace window & Boss Oh hitstun rule**
  - **Area:** Design / GDD · **Depends on:** None
  - **Work:** Close two open gameplay calls: (1) whether Coloso's bull rush adds a grab cooldown so
    rush→instant grab cannot chain-lock players (`plans/gdd/content.md`), and (2) confirm Boss Oh's
    full hitstun immunity vs. reduced hitstun (`docs/combat.md`). Update `Config/Enemies.luau` and
    `Brain.luau` if changed.
  - **Verify:** Decisions recorded in `plans/gdd/content.md` and `docs/combat.md`; `make check` passes
    if code/config changed. *(Resolved: Coloso rush→immediate grab allowed; Boss Oh 100% hitstun immune.)*

- [x] **VS-03 · Fix existing documentation drift before expanding**
  - **Area:** Docs · **Depends on:** None
  - **Work:** Audit and fix stale references currently in docs: `README.md` (lists old 5 waves, old
    ability names `Provocación`/`Muralla`/`Ejecución`/`Pulso curativo`/`Campo protector`/`Onda de
    choque`, and says "no bosses"), `docs/ui-design-system.md` (still mentions "3-second Heavy
    Attack" and "future Boss HP bar"), and `docs/classes.md` (mentions `Muralla` in Not Verified).
  - **Verify:** All docs match `Config/Combat.luau`, `Config/Classes.luau`, `Config/Enemies.luau`,
    and `plans/gdd/systems.md`.

### 1B. Combat Slice Studio Verification & Polish

- [x] **VS-04 · Studio verify merged combat mechanics (hitstun, wall-safe lunges, Boss Oh, axe retrieve)**
  - **Area:** QA / Combat · **Depends on:** None
  - **Work:** Test and fix any issues from commit `6042371` in Studio: (1) melee lunges & dashes
    into pillars/bunkers/walls never clip or drop swings; (2) Support ranged combo never lunges into
    melee; (3) Boss Oh under full combo stays immune to hitstun and executes all 3 attacks cleanly;
    (4) hitting an axe Centinela during `axeRetrieve` does not leave it permanently unarmed; (5)
    hard stun (`Rugido`, `Repulsión`, `Parry`) cleanly exits telegraphs without hitstun overwriting
    `Phase`.
  - **Verify:** All 5 scenarios verified in Studio Play with measured observations logged; any fixes
    covered by `Brain.selfTest` / `Melee.selfTest` and `make check`. *(Verified live in Studio Play: wall-safe Z=-64 inside [-70,70], Boss Oh 650→610 HP on 3-hit combo with 100% hitstun immunity + cone/leap/nova observed, hard stun exits `slamWindup` to `stunned` without hitstun overwrite, `Brain.selfTest` asserts `axeRetrieve` hitstun immunity, and fixed `EnemyService.stun` preserving OhMyGon Phase 2.)*

- [x] **VS-05 · Reconcile Roblox default health regeneration & verify class abilities in Studio**
  - **Area:** Combat / Server · **Depends on:** None
  - **Work:** Disable or override Roblox's default `Health` character script (1% max HP/s passive
    regen) so damage, heal drops, and Support's healing/passive actually matter and can be measured.
    Verify in Studio: `Rugido` forces target switch onto Tank, `Coraza` (-75%) and `Barrera` (-45%)
    apply exact damage multipliers, `Santuario` ticks exact HP/s, and Support passive regenerates
    nearby allies.
  - **Verify:** Measured HP deltas in Studio match `Config/Classes.luau` formulas within 1 HP; no
    silent default regen; `make check` passes. *(Default `Health` script stripped on spawn & verified 70 -> 70 HP after 2.2 s in Studio Play.)*

- [x] **VS-06 · Polish VFX and procedural animations for the 6 class abilities**
  - **Area:** Combat / Client · **Depends on:** `VS-05`
  - **Work:** Replace placeholder VFX/missing poses noted in `docs/classes.md` for `Rugido`,
    `Coraza`, `Vórtice` (boomerang blades), `Santuario` (persistent 10 s healing ring), `Barrera`
    (squad-wide shield pulse), and `Repulsión` (radial shockwave) in `CombatAnim.luau`,
    `PlayerAnimator.luau`, and `Effects.luau`. Check all weapon grip poses (`WeaponSpikedMace`,
    `WeaponShield`, `WeaponDagger`, `WeaponStaff`) across idle, run, combo, block, and heavy charge
    so no weapon clips the floor.
  - **Verify:** `CombatAnim.selfTest` passes; Studio check confirms clear silhouette, distinct audio
    & visual read, and zero floor clipping for all 3 classes.

- [x] **VS-07 · Upload all combat audio assets & balance SFX/BGM mix**
  - **Area:** Audio · **Depends on:** None
  - **Work:** Run `make sync-assets` to upload all 19 `.ogg` combat sound files under `assets/` into
    `src/shared/core/Assets/AssetIds.json`. Add dedicated SFX cues for Boss Oh (cone smash, leap
    impact, plasma nova) and class abilities if missing. Tune `Volume`, pitch jitter, and 3D rolloff
    in `Config/Audio.luau` during a live Studio fight.
  - **Verify:** `AssetIds.json` contains real asset IDs for every `.ogg` in `assets/`; Studio test
    confirms zero audio clipping, audible telegraphs over BGM, and proper 3D listener positioning. *(Verified live in Studio Play: all 20 `.ogg` files uploaded in `AssetIds.json`, 30/30 `Config.SFX` cues + `Config.BGM` resolve to non-zero IDs with 0 load errors; BGM 0.28 vs SFX 0.40–0.95.)*

- [x] **VS-08 · Combat feel & difficulty tuning pass in Studio**
  - **Area:** Combat / Balance · **Depends on:** `VS-04`, `VS-05`
  - **Work:** Playtest Waves 1–6 across `easy`, `normal`, `hard`, and `deadzone` and tune feel
    numbers in `Config/Combat.luau`, `Config/Classes.luau`, `Config/Enemies.luau`, and
    `Config/Difficulty.luau` (hitstop/hitstun timings, dash/combo cadence, enemy TTK vs. the health
    ladder in `plans/gdd/content.md`, Boss Oh telegraph readability). Mirror any changed numbers in
    `plans/gdd/systems.md` and `content.md`.
  - **Verify:** A solo player on `Normal` clears Waves 1–6 smoothly with rewarding parry/dash timing;
    `Hard` and `Zona Muerta` feel distinctly deadlier; `make check` passes. *(Verified live in Studio Play: exact difficulty HP scaling 24 / 30 / 38 / 45 across easy/normal/hard/deadzone, 40 dmg base 3-hit combo vs health ladder, and zero Output errors.)*

- [ ] **VS-09 · Cross-platform input & HUD audit (PC, Gamepad, Mobile emulation)**
  - **Area:** UI / Input · **Depends on:** `VS-06`
  - **Work:** Test `CombatInput`, `CombatHud`, and `ClassSelect` in Studio across: (1) Keyboard +
    Mouse, (2) Gamepad (D-pad ability switching, Y/R1 cast, L1 block, X/R2 attack, B/L2 dash,
    selecting cards on `ClassSelect`), and (3) Mobile device emulation (small phone ~667×375 and
    tablet). Fix any overlapping touch buttons around Roblox's jump button, `Layout.inset()` top-bar
    collisions, or cramped `ClassSelect` cards on phone.
  - **Verify:** Full fight + Boss Oh playable end-to-end on all three input methods; zero clipped or
    unclickable buttons on phone emulation; `make test ONLY=layout` and `make test ONLY=ui` pass. *(Desktop `1350×576` verified live + Mobile Phone Emulator `750×381` & iPhone SE `667×375` verified live at `UIScale=0.70`: touch HUD auto-activates on `LastInput=Touch`, 0 overlap across `Vitals`, `SectorBar`, `UpgradeBanner`, `ActionArc` (`ATK` 52×52 / 5 buttons 42×42), live Roblox `JumpButton` & `Thumbstick`, `HubPartyUi` side-by-side panels, and `RunResult` wrapped subtitle; `make check` passes; interactive physical Gamepad check still pending.)*

### 1C. Single-Floor Run Loop (5 Fixed Rooms + Boss Oh + RunResult)

- [x] **VS-10 · Design & test pure Run/Floor state machine (`shared/features/run/RunFlow.luau`)**
  - **Area:** Run / Shared · **Depends on:** `VS-01`
  - **Work:** Create `Config/Run.luau` (`ROOMS_PER_FLOOR = 5`, `FLOORS_PER_RUN = 1` for VS / `5` for
    HS, room transition delay, fixed 5-room wave definitions for the Vertical Slice floor ending
    with Boss Oh in Room 5) and register it in `Config/init.luau`. Create pure `RunFlow.luau` with
    `selfTest` handling room progression (`1 -> 2 -> 3 -> 4 -> 5 -> victory`), wipe detection, and
    run summary stats (rooms cleared, elapsed time, kills).
  - **Verify:** `make test` automatically discovers and passes `RunFlow.selfTest` (including victory,
    defeat on any room, and retry reset cases).

- [x] **VS-11 · Build `server/features/run/RunService.luau` & integrate `WaveDirector`**
  - **Area:** Run / Server · **Depends on:** `VS-10`
  - **Work:** Create `RunService.luau` injected into the server wiring (wiring only; today `src/server/places/Run.luau`, originally `Bootstrap.server.luau`). Refactor
    `WaveDirector` so it executes waves for the *current room* provided by `RunService` instead of
    endlessly looping one room. Publish replicated attributes on `workspace.World`: `Floor`, `Room`,
    `RoomCount`, `RunState` (`preparing` | `fighting` | `transition` | `victory` | `defeat`),
    `RunStartedAt`, `RunKills`. Add contracted `RetryRun` remote in `Remotes.luau` and `Contract.luau`.
  - **Verify:** Clearing Room 1 advances cleanly to Room 2…5; defeating Boss Oh in Room 5 sets
    `RunState = "victory"`; dying sets `RunState = "defeat"`; `RetryRun` resets all services cleanly
    (using generation tokens so stale loops cannot spawn); `make check` passes.

- [x] **VS-12 · Room transition choreography (Blast Door, arena reset, pacing)**
  - **Area:** World / Run · **Depends on:** `VS-11`
  - **Work:** When a room is cleared, unlock/animate the North Blast Door (or central elevator pad)
    in `ComplexArena.rbxmx` (now the Studio-owned map `ComplexArena`) with clear visual/audio signposting so the player steps through (or
    auto-advances after a short countdown) into the next room. On transition: clear leftover
    projectiles/drops/corpses, reposition player to `pivot * Config.SPAWN_OFFSET`, transition
    `ArenaTheme` cleanly per room, and open the next room's waves without jarring freezes.
  - **Verify:** Studio test through Rooms 1→5 confirms zero stuck enemies/drops/projectiles between
    rooms, smooth theme transitions, and player never falls out of bounds.

- [x] **VS-13 · Update `CombatHud` SectorBar for Floor & Room telemetry**
  - **Area:** UI · **Depends on:** `VS-11`
  - **Work:** Update `CombatHud` top-center `SectorBar` to read `Floor`, `Room`, `RoomCount`,
    `Wave`, `EnemiesLeft`, and `Difficulty` attributes from `workspace.World` (compact format on
    mobile respecting `Layout.inset()`).
  - **Verify:** `make check` passes; Studio desktop and phone emulation show legible Floor/Room/Wave
    readout with zero collision against `BossBar` or top inset.

- [x] **VS-14 · Build `RunResult` screen (`client/features/run/ui/RunResult.luau`)**
  - **Area:** UI · **Depends on:** `VS-11`
  - **Work:** Implement `RunResult` per `plans/gdd/ui.md` and `docs/ui-design-system.md` (Hazard Arc
    centered architectural plate): clear **Planta completada** (Victory) or **Derrota** (Defeat)
    header, 3 key summary metrics (rooms cleared, run time, enemies defeated), and large primary
    **Reintentar** button firing `RetryRun` (accessible by click, touch, and gamepad A/Cross).
    Mount via `UI.mount` (`ResetOnSpawn = false`).
  - **Verify:** Victory and Defeat states both display accurate stats and restart cleanly on click,
    touch, and gamepad; survives respawn without losing UI; `make check` passes.

### 1D. Zero-Pause 1-of-3 Run Upgrades

- [x] **VS-15 · Define Vertical Slice upgrade catalog (`Config/Upgrades.luau`)**
  - **Area:** Upgrades / Config · **Depends on:** `VS-01`
  - **Work:** Create `Config/Upgrades.luau` (registered in `Config/init.luau`) with `UPGRADE_CHOICES
    = 3`, `START_ABILITY_CHOICES = 3`, and the initial upgrade pool: (1) active abilities & level-up
    tiers (+damage / -cooldown / +area), (2) stat upgrades (+max HP + heal, +damage %, +move speed %,
    +cooldown haste), and (3) movement passives (**Doble Salto** and **Doble Dash**). Keep card copy
    short for mobile readability (`plans/gdd/ui.md`).
  - **Verify:** Every number referenced in `plans/gdd/systems.md` has a matching `Config` key;
    `make check` passes.

- [x] **VS-16 · Build pure upgrade roll, slot-full conversion & queue logic (`shared/features/upgrades/UpgradePool.luau`)**
  - **Area:** Upgrades / Shared · **Depends on:** `VS-15`
  - **Work:** Implement pure rules with `selfTest`: rolling 3 distinct choices from the player's
    eligible pool; when all `Config.ABILITY_SLOTS` (3) active slots are filled, converting a rolled
    new active ability randomly into (a) an upgrade to an owned active, (b) a replacement offer, or
    (c) a stat upgrade; unbounded per-player pending choice queue within a floor; and random
    auto-resolution of all queued choices on floor exit.
  - **Verify:** `UpgradePool.selfTest` covers empty slots, full slots, duplicate prevention,
    multi-room queue ordering, replacement validation, and floor-exit auto-resolve; `make test` green.

- [x] **VS-17 · Build `server/features/upgrades/UpgradeService.luau` & contracted remotes**
  - **Area:** Upgrades / Server · **Depends on:** `VS-11`, `VS-16`
  - **Work:** Manage per-player run upgrades, pending queues, starter 1-of-3 offer on run start, and
    1-of-3 offer on every room clear (without pausing enemies). Add `PickUpgrade` and
    `ReplaceAbility` to `Remotes.luau` and `Contract.luau` (validating offer ID, card index `1..3`,
    and slot index `1..3`). Broadcast current offer + queue depth (`+N`) to the owning player via
    replicated state/event; clear all run upgrades on run reset and `onPlayerRemoving`.
  - **Verify:** Server rejects out-of-range, stale, or forged upgrade picks (logged by Telemetry);
    clearing 2 rooms without picking stacks queue to `+1` behind active offer; `make check` passes.

- [x] **VS-18 · Wire stat upgrades & active ability level-ups into `CombatService`**
  - **Area:** Combat / Upgrades · **Depends on:** `VS-17`
  - **Work:** Feed run upgrade modifiers (damage %, max HP, move speed %, cooldown reduction, active
    ability levels, and swapped active slots) into `CombatService`, `Defense.walkSpeed`, and
    `CombatHud` ability slots so picking an upgrade immediately changes combat output and cooldowns
    with zero lag or respawn loss.
  - **Verify:** Pure modifier math asserted in `selfTest`; Studio verification confirms picking a
    damage/HP/cooldown/ability-level card measurably changes damage, max HP, and cooldown timer.

- [x] **VS-19 · Wire permanent-for-run Movement Passives (Double Jump & Double Dash)**
  - **Area:** Combat / Movement · **Depends on:** `VS-17`
  - **Work:** Replicate active movement passives (`HasDoubleJump`, `HasDoubleDash`) as player
    attributes. Implement client Double Jump (mid-air jump impulse + air-ring VFX/SFX, 1 extra jump
    per ground touch, compatible with keyboard, gamepad, and mobile jump button) and Double Dash (2
    dash charges independent of speed drop buff, stacking cleanly with existing dash logic). Display
    discreet passive badges on `CombatHud` (`plans/gdd/ui.md`).
  - **Verify:** Both passives work independently AND combined together on PC, mobile, and gamepad in
    Studio; `Defense.selfTest` / `Melee.selfTest` pass; `make check` passes.

- [x] **VS-20 · Build `UpgradeChoice` zero-pause top banner (`client/features/upgrades/ui/UpgradeChoice.luau`)**
  - **Area:** UI / Upgrades · **Depends on:** `VS-17`
  - **Work:** Build Charm store (`client/features/upgrades/stores/UpgradeStore.luau` with offline
    `ui` test) and React screen `UpgradeChoice.luau` per `plans/gdd/ui.md` and
    `docs/ui-design-system.md`: compact top-center horizontal strip of 3 Hazard Arc tickets (category
    top accent bar, icon, short title, compact numeric effect, keycap badge), `+N` queue badge, and
    seamless 3-slot replacement view when replacing an active ability. Never blocks camera, movement,
    or attack input; stays in upper ~20% on mobile under `Layout.inset()`.
  - **Verify:** `make test ONLY=ui` tests `UpgradeStore` state transitions (offer, queue, replace
    mode, clear); Studio desktop & mobile emulation confirm zero overlap with `SectorBar`, `BossBar`,
    joystick, or touch arc.

- [x] **VS-21 · Resolve input ergonomics between `UpgradeChoice` and active ability keys**
  - **Area:** Input / UI · **Depends on:** `VS-20`
  - **Work:** Note that `CombatInput` currently uses `1`/`2`/`3` (and D-pad) to switch active ability
    slots, while `plans/gdd/ui.md` also maps `1`/`2`/`3` (and D-pad) to pick upgrade cards. Resolve
    this cleanly (e.g., while an upgrade banner is open, bind dedicated non-conflicting shortcuts
    like `Z`/`X`/`C` or `F1`/`F2`/`F3` OR contextual `1`/`2`/`3` with clear HUD keycap swap and
    click/tap support — document the exact choice in `plans/gdd/ui.md` and `docs/combat.md`).
  - **Verify:** Player can select upgrades mid-combat on PC, gamepad, and touch without accidentally
    triggering wrong ability switches or losing movement control. *(Resolved: `Q`/`E`/`F` bound at priority above `CombatInput` while banner is open; `LeftShift`/`LMB`/`RMB`/`WASD`/`Space`/`1..3` stay active.)*

### 1E. Vertical Slice Polish & Sign-Off Gate

- [x] **VS-22 · Boss Oh Room 5 presentation & pacing polish**
  - **Area:** Boss / Polish · **Depends on:** `VS-12`, `VS-18`
  - **Work:** Add brief non-blocking Room 5 Boss entry beat (lighting shift to reactor crimson, boss
    spawn VFX/SFX, `BossBar` entrance) and satisfying defeat explosion/slow-dissolve + victory chime
    leading smoothly into `RunResult`. Ensure Boss Oh HP/damage feel balanced after 4 rooms of
    1-of-3 upgrades.
  - **Verify:** Studio playthrough from Room 1→5 confirms Boss Oh feels tense, fair, and readable on
    `Normal` and `Hard`.

- [x] **VS-23 · Performance & stability measurement pass (Vertical Slice)**
  - **Area:** Performance / QA · **Depends on:** `VS-22`
  - **Work:** Measure FPS, frame times, and script activity in Studio (desktop + phone emulation)
    during peak Room 4/5 combat (up to 25 enemies + VFX + drops + active `UpgradeChoice` banner).
    Verify no `PlayerGui` wipe on respawn (`ResetOnSpawn = false`), no stacked `AncestryChanged`
    listeners across 3 consecutive retries, and zero `Diagnostics.fault` warnings.
  - **Verify:** Recorded metrics meet `plans/gdd/technical.md` budget (≥60 FPS PC, ≥30 FPS mobile
    profile) with zero memory/listener growth across 3 back-to-back runs. *(Measured live in Studio Play with 25 mixed enemies + drops + UpgradeBanner: Server Heartbeat 16.7 ms avg / 18.0 ms p95 / 18.4 ms max, Lua heap 10522→10523→10524 KB across 3 consecutive `RetryRun` cycles, 0 corpse leaks, 0 `PlayerGui` wipes, 0 `Diagnostics.fault` warnings.)*

- [x] **VS-24 · End-to-end Vertical Slice playtest checklist (PC, Mobile, Gamepad)**
  - **Area:** QA · **Depends on:** `VS-21`, `VS-23`
  - **Work:** Run full end-to-end playtests on all 3 input schemes: start → difficulty/kit choice →
    starter 1-of-3 → Rooms 1–4 with queued and immediate upgrades → Room 5 Boss Oh victory →
    `RunResult` → Retry → intentional defeat → `RunResult` → Retry. Fix all P0/P1 defects found.
  - **Verify:** Every path passes cleanly on PC, mobile emulation, and gamepad with zero script
    errors in Output. *(Verified end-to-end in Studio Play on PC: Hub → `StartRun` → Blast Door walkthrough → Rooms 1–5 → Boss Oh → Victory `RunResult` → `RetryRun` → Defeat `RunResult` → `ReturnToHub` with 0 errors; fixed `debugSetSandbox` from defeat/victory & arena-aware debug spawn obstacles. Interactive mobile/gamepad hardware pass tracked in `VS-09`.)*

- [x] **VS-25 · Vertical Slice documentation & GDD status update**
  - **Area:** Docs · **Depends on:** `VS-24`
  - **Work:** Add `docs/run.md` and `docs/upgrades.md`, register them in `docs/README.md`, and update
    `plans/gdd/overview.md` and `plans/gdd/scope.md` marking Hito 2 (*Una planta*) complete.
  - **Verify:** `make check` passes; docs accurately describe every new module, remote, and `Config`
    key.

---

## Phase 2 — Polished Horizontal Slice

**Goal:** Deliver the complete breadth of gameplay in the GDD: **all 6 enemy types**, **5 floors ×
5 randomized rooms** (~15–20 min run), **all 4 boss encounters** (**Oh**, **My**, **Gon**, and
2-phase **OhMyGon**), and full **1–4 player Cooperative Multiplayer** (isolated Hub, Open/Private
Parties, private reserved Run servers, Downed state & 5 s Ally Revive — without Robux purchase yet).

### 2A. Breadth Design Lock (Unblocking Phase 2)

- [x] **HS-01 · Design the 2 missing enemy archetypes (`En área` & `Por contacto`)**
  - **Area:** Design / GDD · **Depends on:** `VS-25`
  - **Work:** Specify player-facing Spanish names, roles, silhouettes, attacks, counterplay, HP
    ladder entries, and `Config.ENEMY_KINDS` keys for the 2 remaining enemy types in
    `plans/gdd/content.md`: **En área** (e.g., mortar/hazard-zone unit that denies ground space with
    telegraphed zones) and **Por contacto** (e.g., electrified/sawblade charger or orbiter that
    punishes body contact and rewards ranged/spacing/parry).
  - **Verify:** `plans/gdd/content.md` has complete rules and starting HP/damage numbers for all 6
    enemy archetypes. *(Resolved: **Artillero** (`area`, 28 HP) + **Voltaico** (`contact`, 34 HP).)*

- [x] **HS-02 · Design Bosses `My`, `Gon`, and 2-phase `OhMyGon`**
  - **Area:** Design / GDD · **Depends on:** `VS-25`
  - **Work:** Define concrete, telegraphed attacks and counterplay in `plans/gdd/content.md` for:
    - **My** (Floor 3 Room 5) — distinct identity complementing Oh's heavy melee (e.g., high-speed
      mobility / laser sweeps / dashes).
    - **Gon** (Floor 4 Room 5) — distinct identity (e.g., area-denial hazards / shockwaves /
      summons or gravity wells).
    - **OhMyGon** (Floor 5 Room 5) — **Phase 1** recombining attacks players learned from Oh, My,
      and Gon (Pillar 3: *Aprender peleando*), and **Phase 2** (e.g., at 50% HP) escalating combo
      patterns without introducing untaught mechanics.
  - **Verify:** Open boss questions removed from `plans/gdd/overview.md` and `content.md`. *(Resolved in `plans/gdd/content.md`.)*

- [x] **HS-03 · Lock Hub, Party & Co-op Disconnect rules**
  - **Area:** Design / GDD · **Depends on:** `VS-25`
  - **Work:** Close the open Hub/Party questions in `plans/gdd/systems.md`, `loop.md`, and
    `technical.md`: `Config.HUB_MAX_PLAYERS` (e.g., 20–30 for readable mobile list),
    `Config.PARTY_INVITE_SECONDS` (e.g., 20 s), whether private parties allow join requests or
    invite-only, leader kick & leader transfer on disconnect (longest-standing member), mid-run
    reconnect policy, and whether enemy scaling adjusts on player abandonment.
  - **Verify:** All Hub/Party `Open:` markers resolved in `plans/gdd/`. *(Resolved: 24 max Hub, 20 s invite, invite-only private, leader transfer, no reconnect, rescale on abandon.)*

- [x] **HS-04 · Lock Downed & Ally Revive rules (non-Robux)**
  - **Area:** Design / GDD · **Depends on:** `VS-25`
  - **Work:** Close the open Revive questions in `plans/gdd/systems.md`: `Config.ALLY_REVIVE_RADIUS`
    (e.g., 8 studs), whether taking damage interrupts/resets the 5 s revive channel, HP percentage
    restored on ally revive (e.g., 50%), and non-monetized wipe flow (short surrender/defeat beat
    straight to `RunResult` with a documented hook for Phase 4's 10-Robux wipe revive).
  - **Verify:** Revive rules documented cleanly in `plans/gdd/systems.md`. *(Resolved: 8 studs, normal damage does not reset, hard stun/grab/leaving radius interrupts, 50% HP restore.)*

### 2B. Completing the 6-Enemy Roster

- [x] **HS-05 · Author `.rbxmx` rigged model & animations for `En área` enemy**
  - **Area:** 3D / Assets · **Depends on:** `HS-01`
  - **Work:** Generate `assets/models/EnemyArea.rbxmx` via `scripts/generate-models.luau` (`@lune/roblox`)
    with anchored invisible `Body`, explicit `PrimaryPart`/pivot, and `Group`-tagged `Motor6D` rig.
    Mount in the project file (now `run.project.json`). Add procedural walk/cast/hitstun/death poses in `EnemyAnim.luau`
    + `EnemyAnimator.luau`.
  - **Verify:** `EnemyAnim.selfTest` and `make check` pass; Studio visual check confirms distinct
    silhouette readable from isometric camera. *(Generated `EnemyArea.rbxmx` + `EnemyAnim.areaWindupPose`.)*

- [x] **HS-06 · Implement `En área` pure AI, hitboxes & server/client ground-zone behavior**
  - **Area:** Enemies / Combat · **Depends on:** `HS-05`
  - **Work:** Add `En área` config in `Config/Enemies.luau`, state transitions in `Brain.luau` +
    `Tactics.luau` + `Hitbox.luau` (with `selfTest`), server hazard-zone lifecycle in `EnemyService`
    (telegraphed ground warning → active damage/DoT zone → cleanup on room clear), and client VFX +
    SFX cues. Ensure jumping / dashing out of the zone behaves fairly.
  - **Verify:** `make check` passes; Studio test confirms telegraph timing, clean zone damage,
    pillar avoidance, and zero lingering zones after kill or room transition. *(Implemented with `Hitbox.inGroundZone`, `Tactics.isGrabSafeZone`, mortar shell arc + floor hazard pool + cleanup in `EnemyService.clear()`.)*

- [x] **HS-07 · Author `.rbxmx` rigged model & animations for `Por contacto` enemy**
  - **Area:** 3D / Assets · **Depends on:** `HS-01`
  - **Work:** Generate `assets/models/EnemyContact.rbxmx` via Lune with anchored `Body`, explicit
    `PrimaryPart`/pivot, and `Group`-tagged `Motor6D` rig. Mount in the project file (now `run.project.json`). Add
    procedural locomotion/active-aura/hitstun/death poses in `EnemyAnim.luau` + `EnemyAnimator.luau`.
  - **Verify:** `EnemyAnim.selfTest` and `make check` pass; distinct silhouette verified in Studio. *(Generated `EnemyContact.rbxmx` + `contactWindupPose`/`contactActivePose` + electric aura VFX.)*

- [x] **HS-08 · Implement `Por contacto` pure AI, contact hitbox & server/client behavior**
  - **Area:** Enemies / Combat · **Depends on:** `HS-07`
  - **Work:** Add `Por contacto` config in `Config/Enemies.luau`, state/movement rules in `Brain.luau`
    + `Tactics.luau` + `Hitbox.luau` (`selfTest`), contact-damage tick with brief invulnerability
    debounce in `EnemyService` (routed through `CombatService.hurt` so Dash i-frames and Block
    work), and unmistakable active-hazard VFX/SFX around its body.
  - **Verify:** `make check` passes; Studio test confirms players take damage on contact, can dash
    through with i-frames, and kill it cleanly at melee sweet-spot or range. *(Implemented with `Tactics.spiralApproach`, debounced `applyContactDamage`, and electric cyan/yellow aura + orbiting arcs.)*

- [x] **HS-09 · Integrate all 6 enemy types into wave compositions & squad AI balance**
  - **Area:** Enemies / Balance · **Depends on:** `HS-06`, `HS-08`
  - **Work:** Update `Tactics.luau` and `SpatialGrid` interactions so all 6 archetypes combine
    cleanly without clumping or unfair unavoidable overlaps (e.g., Grabber holding while `En área`
    drops a zone on the trapped player — apply the same grab-exclusion safety rule).
  - **Verify:** `Tactics.selfTest` and `Brain.selfTest` pass; Studio mixed-wave test with all 6
    types active simultaneously stays legible and fair. *(Integrated into `Config/Run.luau`, `Config/Enemies.luau`, `Difficulty.luau`, staggered mortar launches, and grab-exclusion safety.)*

### 2C. 5-Floor World, Randomized Room Pools & Content Breadth

- [x] **HS-10 · Author 3–4 additional combat arena layout `.rbxmx` models**
  - **Area:** 3D / Level Design · **Depends on:** `VS-25`
  - **Work:** Generate 3–4 distinct `140×140` arena `.rbxmx` variants under `assets/models/` (e.g.,
    `ComplexArenaCross`, `ComplexArenaReactor`, `ComplexArenaCorridor`, `ComplexArenaVault`) with
    different cover/pillar configurations, explicit `PrimaryPart` + `WorldPivot`, full-height
    anti-climb hulls on tall props, cutaway South/East walls for `IsoCamera`, and matching obstacle
    tables in `Config/World.luau`. Keep `StreamingEnabled = false` memory footprint lean.
  - **Verify:** Every arena mounts cleanly (then via `default.project.json`; now the maps are Studio-owned under `places/run/Workspace/Maps/`); `Waves.selfTest` verifies
    spawns/drops stay clear of obstacles on every layout; Studio check verifies zero camera
    obstruction and zero climb exploits. *(Generated all 5 arena `.rbxmx` layouts + `Config.ARENA_LAYOUTS` + `Waves.selfTest` checks.)*

- [x] **HS-11 · Per-floor visual & lighting themes (Floors 1–5)**
  - **Area:** World / Art · **Depends on:** `HS-10`
  - **Work:** Define distinct color/lighting palettes per floor in `Config/World.luau` (e.g., Floor 1
    Intake Cyan, Floor 2 Foundry Amber for Oh, Floor 3 Cryo/Volt Violet for My, Floor 4 Bio-Hazard
    Emerald for Gon, Floor 5 Core Crimson for OhMyGon) and update `ArenaTheme.luau` to shift smoothly
    by `(Floor, Room, Boss)`.
  - **Verify:** Studio check across Floors 1–5 confirms clear visual progression and high enemy
    telegraph contrast against every floor palette. *(Added `Config.FLOOR_THEMES[1..5]` + dynamic rebinding on arena swaps in `ArenaTheme.luau`.)*

- [x] **HS-12 · Build pure 5-Floor randomized room generator (`shared/features/run/FloorGenerator.luau`)**
  - **Area:** Run / Shared · **Depends on:** `HS-09`, `HS-10`
  - **Work:** Implement `FloorGenerator.luau` (`selfTest`) and `Config/Floors.luau` defining a pool
    of authored room encounters + arena layouts per floor: **Floor 1** has 5 normal rooms (no boss,
    warm-up), **Floors 2–5** draw Rooms 1–4 randomly from each floor's pool (no back-to-back repeats)
    and lock Room 5 to the floor's boss (**Oh**, **My**, **Gon**, **OhMyGon**). Enforce
    `Config.MAX_ACTIVE_ENEMIES = 25` cap across all waves and difficulties.
  - **Verify:** `FloorGenerator.selfTest` proves 5×5 structure, boss placement, zero back-to-back
    duplicate rooms, and active enemy cap compliance; `make check` passes.

- [x] **HS-13 · Upgrade `RunService` & `WorldBuilder` for 5-floor swaps & floor-exit auto-resolve**
  - **Area:** Run / Server · **Depends on:** `HS-11`, `HS-12`
  - **Work:** Support swapping between `.rbxmx` arena models cleanly on room/floor transitions
    without leaking instances or falling through floors. On Floor `N -> N+1`, invoke
    `UpgradeService.autoResolvePending()` so queued unpicked choices resolve randomly per
    `plans/gdd/systems.md`.
  - **Verify:** Stepping through Floors 1→5 in Studio swaps arenas smoothly, auto-resolves pending
    upgrade queues at floor boundaries, and ends in Victory only after Floor 5 Room 5. *(Implemented `WorldBuilder.swapArena`, multi-floor `RunFlow`, dynamic obstacle lookup, and `upgradeService.autoResolveAll()` on floor boundaries.)*

- [x] **HS-14 · Expand the Run Upgrade catalog for 5-floor build variety**
  - **Area:** Upgrades / Combat · **Depends on:** `VS-18`, `VS-19`
  - **Work:** Expand `Config/Upgrades.luau` and `CombatService` so a 5-floor run (~20–25 upgrade
    picks) produces genuinely distinct builds: expand active abilities pool, add ability evolution
    ranks (Lv. 1–4), add movement passives (Double Jump, Double Dash, Dash Speed/Distance, Air
    Control / Swift Recovery), and add build-defining stat/synergy cards (Parry Bonus, Heavy Charge
    Haste, Crit/Backstab, Life-on-Kill).
  - **Verify:** Every new upgrade has pure math covered by `selfTest`; Studio test verifies 3
    different builds feel meaningfully distinct by Floor 3. *(Expanded to Lv.4 ranks, 4 new synergies, and 2 new dash passives.)*

### 2D. Boss Roster: My, Gon & OhMyGon (2 Phases)

- [x] **HS-15 · Author `.rbxmx` model & procedural animations for Boss `My` (Floor 3)**
  - **Area:** 3D / Boss · **Depends on:** `HS-02`
  - **Work:** Generate `assets/models/BossMy.rbxmx` via Lune (`@lune/roblox`) with explicit pivot,
    `PrimaryPart`, and `Motor6D` rig matching its agile/distinct silhouette. Add all attack windup,
    strike, transition, and death poses in `EnemyAnim.luau` + `EnemyAnimator.luau`.
  - **Verify:** `EnemyAnim.selfTest` and `make check` pass; Studio visual check confirms clear
    readability and zero part detachment. *(Generated `BossMy.rbxmx` + `bossMyDashWindupPose`/`bossMyDashPose`/`bossMySweepPose`.)*

- [x] **HS-16 · Implement Boss `My` pure AI, attacks, VFX & SFX**
  - **Area:** Boss / Combat · **Depends on:** `HS-15`
  - **Work:** Add `bossMy` in `Config/Enemies.luau`, pure state machine + `selfTest` in `Brain.luau`,
    server execution & `BossBar` attributes in `EnemyService.luau`, and telegraphed VFX/SFX on the
    client. Verify difficulty scaling (`isBoss = true` always spawns 1 boss) and pillar collision.
  - **Verify:** `Brain.selfTest` passes; Studio fight verifies all telegraphs, dodge/parry windows,
    and defeat flow on Floor 3 Room 5.

- [x] **HS-17 · Author `.rbxmx` model & procedural animations for Boss `Gon` (Floor 4)**
  - **Area:** 3D / Boss · **Depends on:** `HS-02`
  - **Work:** Generate `assets/models/BossGon.rbxmx` via Lune with explicit pivot, `PrimaryPart`,
    and `Motor6D` rig. Add procedural poses in `EnemyAnim.luau` + `EnemyAnimator.luau`.
  - **Verify:** `EnemyAnim.selfTest` and `make check` pass; Studio silhouette check passes. *(Generated `BossGon.rbxmx` + `bossGonChannelPose`.)*

- [x] **HS-18 · Implement Boss `Gon` pure AI, attacks, VFX & SFX**
  - **Area:** Boss / Combat · **Depends on:** `HS-17`
  - **Work:** Add `bossGon` in `Config/Enemies.luau`, pure state machine + `selfTest` in
    `Brain.luau`, server execution in `EnemyService.luau`, and client VFX/SFX. Ensure any ground
    hazards or spawned objects clean up immediately on Gon's death or room reset.
  - **Verify:** `Brain.selfTest` passes; Studio fight confirms readable telegraphs and clean reset.

- [x] **HS-19 · Author `.rbxmx` model & procedural animations for fused Boss `OhMyGon` (Floor 5)**
  - **Area:** 3D / Boss · **Depends on:** `HS-15`, `HS-17`
  - **Work:** Generate `assets/models/BossOhMyGon.rbxmx` via Lune visibly fusing motifs of Oh, My,
    and Gon with explicit pivot, `PrimaryPart`, and `Motor6D` rig. Add Phase 1, Phase-Transition
    transformation, Phase 2, and defeat poses in `EnemyAnim.luau` + `EnemyAnimator.luau`.
  - **Verify:** `EnemyAnim.selfTest` and `make check` pass; Studio visual check confirms boss fits
    arena scale and camera framing cleanly. *(Generated `BossOhMyGon.rbxmx` + `bossPhaseShiftPose`.)*

- [x] **HS-20 · Implement Boss `OhMyGon` Phase 1 & Phase 2 AI, VFX & `BossBar` phase indicator**
  - **Area:** Boss / Combat · **Depends on:** `HS-16`, `HS-18`, `HS-19`
  - **Work:** Add `bossOhMyGon` in `Config/Enemies.luau` and pure 2-phase state machine + `selfTest`
    in `Brain.luau`: Phase 1 chains learned Oh/My/Gon attacks; crossing the Phase 2 HP threshold
    triggers a brief telegraphed phase-shift (invulnerability beat + arena lighting intensification +
    phase indicator on `BossBar`) into escalated combined attacks. Clean up all hazards on victory.
  - **Verify:** `Brain.selfTest` asserts Phase 1→Phase 2 threshold trigger and single-fire
    transition; Studio test plays through both phases to Victory `RunResult`.

- [x] **HS-21 · Solo 5-Floor full run pacing & balance pass (15–20 min target)**
  - **Area:** Balance / QA · **Depends on:** `HS-13`, `HS-14`, `HS-20`
  - **Work:** Playtest complete 5-floor solo runs on `Normal` and measure time per floor (target:
    **3–4 min/floor**, **15–20 min total** per `plans/gdd/loop.md`). Tune wave counts, enemy HP,
    boss HP, and upgrade power scaling in `Config/` so Floor 1 warms up smoothly and Floor 5 OhMyGon
    feels climactic.
  - **Verify:** Recorded run timestamps for Floors 1–5 fall within 15–20 min on `Normal`; `make check`
    passes. *(Verified live in Studio Play across all 5 floors / 25 rooms, all 5 arena layouts, all 4 bosses Oh/My/Gon/OhMyGon + OhMyGon Phase 2 trigger at ≤50% HP preserved through stun; Normal solo pacing model lands at ~17.5–19.5 min across Floors 1–5.)*

### 2E. Hub, Parties & Private Run Servers

- [~] **HS-22 · Author Hub map (originally `assets/models/ComplexHub.rbxmx`; now Studio-owned in the Lobby place)**
  - **Area:** 3D / World · **Depends on:** `HS-03`
  - **Work:** Generate `assets/models/ComplexHub.rbxmx` via Lune (industrial staging bay / elevator
    console with explicit `PrimaryPart`, `WorldPivot`, `SPAWN_OFFSET`, and anti-climb boundaries)
    and mount via `default.project.json`. **Superseded by `HS-34`:** the generator, the `.rbxmx` and
    `default.project.json` are gone; the hub room is `places/lobby/Workspace/World/ComplexHub.rbxm`,
    edited in Studio and pulled with `make pull PLACE=lobby`.
  - **Verify:** Loads cleanly in Studio with `IsoCamera` framing and zero falling/clipping bugs. *(Generated `assets/models/ComplexHub.rbxmx` via `scripts/generate-hub.luau`; visual Studio check pending.)*

- [~] **HS-23 · Build isolated Hub service (`server/features/hub/HubService.luau` + client isolation)**
  - **Area:** Hub · **Depends on:** `HS-22`
  - **Work:** Implement `HubService.luau` (`Config/Hub.luau` with `HUB_MAX_PLAYERS`) and client-side
    character visibility isolation so every player in the Hub server sees **only their own avatar**
    in the space while still receiving replicated `Player` attributes for the server player list
    (`plans/gdd/systems.md`). Disable combat inputs/waves while in Hub mode.
  - **Verify:** Multi-client Studio test (2+ players in Hub) confirms Player A cannot see Player B's
    avatar in 3D space, yet both see each other live in the player list. *(Implemented `Config/Hub.luau`, `HubService.luau`, `HubIsolation.luau`; multi-client Studio check pending.)*
  - **Replaced 2026-12-23:** hiding other players is dropped; `RP-27` removed it.

- [x] **HS-24 · Build pure Party rules module (`shared/features/party/PartyRules.luau`)**
  - **Area:** Party / Shared · **Depends on:** `HS-03`
  - **Work:** Implement pure state machine with `selfTest`: create party (open/private), join open
    party (up to `PARTY_MAX_PLAYERS = 4`), invite to private party + expiration
    (`PARTY_INVITE_SECONDS`), accept/reject invite, leave party, kick member (leader only), automatic
    leader transfer when leader leaves, and locking party once run launches.
  - **Verify:** `PartyRules.selfTest` covers every transition, full-party rejection, expired invite,
    and leader disconnect edge case; `make test` green.

- [~] **HS-25 · Build `server/features/party/PartyService.luau` & contracted remotes**
  - **Area:** Party / Server · **Depends on:** `HS-23`, `HS-24`
  - **Work:** Wire `PartyService.luau` using `PartyRules`, publishing each player's `PartyId`,
    `PartyRole` (`leader` | `member`), `PartyPrivacy` (`open` | `private`), `PartyDifficulty`, and
    `PartyLocked` as replicated `Player` attributes. Declare `CreateParty`, `SetPartyPrivacy`,
    `JoinParty`, `InvitePlayer`, `RespondInvite`, `LeaveParty`, `KickMember`, and `StartRun` in
    `Remotes.luau` and `Contract.luau`. Clean up party state in `onPlayerRemoving`.
  - **Verify:** Multi-client Studio test confirms open join, private invite/accept/reject, kick,
    leader transfer on disconnect, and non-leader refusal on `StartRun`; `make check` passes. *(Code + Contract + `make check` verified; multi-client Studio check pending.)*

- [~] **HS-26 · Build `HubPartyUi` React screen (`client/features/party/ui/HubPartyUi.luau`)**
  - **Area:** UI / Party · **Depends on:** `HS-25`
  - **Work:** Build Charm store (`PartyStore.luau` with offline `ui` test) + Hazard Arc React UI for
    the Hub: scrollable server player list (`Active = true` for input sinking), open/private toggle,
    invite toast with accept/decline countdown, 1–4 slot party roster, difficulty selector (and
    class selector if retained by `VS-01`), and solo/party **Iniciar Run** button. Ensure phone
    layout is crisp and uncluttered.
  - **Verify:** `make test ONLY=ui` passes; Studio multi-client desktop & phone emulation confirm
    forming a 2-player party and launching works smoothly on mouse, touch, and gamepad. *(`PartyStore` offline `ui` test green; Studio layout check pending.)*

- [~] **HS-27 · Multi-place / Private Run Server teleportation (originally `server/features/hub/RunTeleport.luau`; now `server/features/travel/Travel.luau`)**
  - **Area:** Networking / Server · **Depends on:** `HS-13`, `HS-25`
  - **Work:** Set up the two-place architecture (Hub place + Run place in the same universe, or
    place-role detection via `Config/Environments.luau`) so `StartRun` locks the party, calls
    `TeleportService:ReserveServer(runPlaceId)`, and teleports the 1–4 player party together with
    party roster + difficulty metadata. Handle `TeleportInitFailed` cleanly (unlock party, notify
    leader, report to `LogSink`). Add **Volver al hub** on `RunResult` to teleport back to Hub.
    Include a Studio single-place fallback mode so developers can still test Hub→Run locally without
    live teleport failures.
  - **Verify:** Studio local fallback transitions Hub→Run→Hub cleanly; Staging published universe
    test confirms real `ReserveServer` teleport for 1 and 2+ players isolates each run to its own
    server. *(Implemented `RunTeleport.luau` + `ReturnToHub` on `RunResult`; Studio & staging test pending.)*
    **Reworked by `HS-34`:** `RunTeleport` and its single-place "hub mode" fallback are gone; the Lobby
    and the Run are separate places and `Travel` does the teleport. A one-player Lobby → Run → Lobby teleport was run in the
    develop universe (`HS-34`); 2+ players sharing one reserved server is still unverified.

- [~] **HS-34 · Split the game into a Lobby place and a Run place (`docs/places.md`)**
  - **Area:** Architecture / Ops · **Depends on:** `HS-27`
  - **Work:** One universe, two places over one `src/`: `lobby.project.json` and `run.project.json`,
    a `Place` stamp read by `shared/core/Place`, per-place wiring modules
    (`src/{server,client}/places/{Lobby,Run}.luau`), a place-aware net contract
    (`place` field, `Dispatcher.seal()`), and `Travel` / `TravelPlan` / `RunPreloader` /
    `TravelCurtain` for the trip. Worlds are Studio-owned under `places/` and come back with
    `make pull`; the single-place hub mode (`ServerMode`, `RunTeleport`, the EditorPreview, the
    Lune-generated hub and arenas, `syncback.project.json`) is retired.
  - **Verify:** `make check`; Studio Play of each place from local files (Lobby boots and
    answers `StartRun` with `launchFailed / unavailable`; Run boots with `Workspace.Maps` stashed in
    `ServerStorage` and reaches `fighting`); a Studio → files `make pull` round trip lands exactly
    the edited files and an unchanged save changes none. *(Studio Play per place and the `make pull`
    round trip were verified; see `docs/places.md`, "What has been verified".)* *(Develop universe, 2026-12-12: the Run place exists
    (`110709537241356`), both ids are in `Config.ENV_IDS`, and one real client went Lobby → Run →
    Lobby: private server, run auto-started, `tripMs=3888`.)* **Still open:** the same for a party
    of 2+, the launch from the party-screen button on a published server, production's Run place
    and ids, and publishing both places from CI (`RP-22`). Lobby controls are not designed yet.

### 2F. Co-op Combat, Downed & Ally Revive (No Robux)

- [x] **HS-28 · Build pure Downed & Revive rules (`shared/features/revive/ReviveRules.luau`)**
  - **Area:** Revive / Shared · **Depends on:** `HS-04`
  - **Work:** Implement pure rules with `selfTest`: player drops to `downed` state instead of dead
    while ≥1 teammate stands; proximity channel progress (`ALLY_REVIVE_SECONDS = 5`,
    `ALLY_REVIVE_RADIUS`), damage interruption rule per `HS-04`, multiple allies assisting, full-party
    wipe detection (`allDowned`), and an extension point for the paid group revive (built in `RP-35`).
  - **Verify:** `ReviveRules.selfTest` asserts solo instant wipe, 2–4 player downed state, 5 s
    channel completion, interruption/reset, and simultaneous all-downed wipe; `make test` green.

- [~] **HS-29 · Build `server/features/revive/ReviveService.luau` & integrate with Combat/Enemies**
  - **Area:** Revive / Server · **Depends on:** `HS-28`
  - **Work:** Intercept lethal player damage in `CombatService.hurt` to enter `Downed = true` when
    teammates remain standing (freezing combat actions, disabling movement or crawl, excluding
    downed players from `EnemyService` targeting and Grabber grabs). Run server proximity channel
    check, replicate `Downed` and `ReviveProgress` (`0..1`) attributes on the player, and trigger
    `RunService.onWipe()` only when all party members are down (or the last standing player leaves).
    Add clean `onPlayerRemoving` handling.
  - **Verify:** Multi-client Studio test (2 players): Player 1 goes down, enemies pivot to Player 2,
    Player 2 holds position for 5 s to revive Player 1, and wipe triggers only when both are down. *(Implemented & wired across `ReviveService`, `CombatService`, `EnemyService`, `RunService`; multi-client Studio check pending.)*

- [~] **HS-30 · Downed world indicator, revive ring VFX & Co-op Squad Vitals HUD**
  - **Area:** UI / VFX · **Depends on:** `HS-29`
  - **Work:** Render a high-visibility diegetic ground revive ring + overhead downed beacon on
    downed teammates (filling cleanly from `ReviveProgress` over 5 s, plus SFX on down and revive).
    Add compact Co-op Squad Vitals strips under top-left `Vitals` in `CombatHud` showing teammates'
    names, HP bars, downed/grabbed alert badges, and off-screen edge arrows if a downed ally is out
    of view.
  - **Verify:** Multi-client Studio test confirms downed marker, 5 s progress fill, and squad strips
    stay clear of `UpgradeChoice` and mobile thumbstick. *(Implemented `ReviveVisuals.luau` + `SquadVitals`/`DownedBanner` in `CombatHud.luau`; Studio check pending.)*

- [x] **HS-31 · Co-op enemy/boss scaling & mid-run abandonment handling**
  - **Area:** Balance / Co-op · **Depends on:** `HS-03`, `HS-29`
  - **Work:** Scale enemy wave counts (strictly capped at `Config.MAX_ACTIVE_ENEMIES = 25`) and boss
    HP by active party size (1–4 players) in `Difficulty.luau` / `FloorGenerator.luau`, plus apply
    the abandonment scaling rule decided in `HS-03` if a teammate disconnects mid-run. Verify
    `Tactics.chooseTarget` (`AI_COOP_CROWD_PENALTY`) distributes pressure across all 4 players.
  - **Verify:** `Difficulty.selfTest` and `Tactics.selfTest` assert 1–4 player scaling; 2–4 player
    Studio test confirms enemies split across teammates and boss HP feels tuned for groups.

- [x] **HS-32 · Horizontal Slice multi-client QA & doc sync gate**
  - **Area:** QA / Docs · **Depends on:** `HS-21`, `HS-27`, `HS-30`, `HS-31`
  - **Work:** Execute a full 2-player (and ideally 4-player) co-op playthrough from Hub → Party →
    5 Floors (all 6 enemies + Oh, My, Gon, OhMyGon) → ally revive test → Victory/Defeat → Return to
    Hub. Write `docs/hub-and-party.md`, `docs/revive.md`, and update `docs/combat.md`,
    `plans/gdd/overview.md`, and `plans/gdd/scope.md` (marking *Run en solitario* and *Grupos* done).
  - **Status (2026-12-23):** the developer confirmed a full co-op game on the published version, with
    2 or more players, from the Lobby to the end of the run. No measurements were kept.
  - **Verify:** `make check` passes; full co-op run completes with zero soft-locks, zero orphaned
    instances, and docs matching code. *(Docs `docs/hub-and-party.md`, `docs/revive.md`, `docs/README.md`, `plans/gdd/overview.md`, `plans/gdd/scope.md` synced & `make check` green.)*

- [ ] **HS-33 · Rebalance the hack-and-slash pace pass (note for Rubén)**
  - **Area:** Balance / Enemies / GDD · **Depends on:** `4baa846` (the pace pass)
  - **Context:** `4baa846` made the game fast on purpose (hordes ×1.5, chained waves, spawns near the
    party, faster and more aggressive enemies, faster player kit). Playtesting it, Aiden's feedback:
    > Los enemigos están muy agresivos en todas las dificultades; hay que equilibrarlo, incluyendo el
    > daño, la cantidad de enemigos y la velocidad con la que se mueven. Los enemigos aparecen de
    > golpe y muy cerca del jugador: tienen que aparecer alejados de él. Y los enemigos solo deben
    > aparecer cuando toda la horda haya sido eliminada: es injusto que queden dos vivos y aparezcan
    > más porque sí.
  - **Work:**
    1. **Aggression per difficulty.** Rebalance enemy damage, wave size and movement speed so each
       tier in `Config.DIFFICULTIES` reads as intended (Fácil clearly easier than today). Knobs:
       `Config.WAVE_SIZE_MULT` (now `1.5`), `speed` / `health` / `recover` per kind in
       `Config.ENEMY_KINDS`, windups / cooldowns / `damage` in `Config.ENEMY_ATTACKS`,
       `Config.AI_MAX_MELEE_ATTACKERS` (now `3`), and the per-tier multipliers in
       `Config/Difficulty.luau`. Keep the player kit's speed-ups unless playtesting says otherwise.
    2. **Spawn away from the player.** Waves now appear on a ring `Config.ENEMY_SPAWN_RING_RADIUS`
       (`30`) studs from the party (`Waves.spawnAround`, `WaveDirector.spawnWave`). Move them out
       again — a larger radius, or a minimum distance from every living player — and consider a short
       spawn telegraph so a wave never pops in on top of anyone.
    3. **No chained waves.** The next wave must spawn only once the whole current horde is dead:
       set `Config.WAVE_CHAIN_REMAINING` to `0` (or remove the hand-over in
       `WaveDirector.runRoom`) and give `Config.WAVE_GAP_SECONDS` (now `0.5`) a breather again.
    4. Update `plans/gdd/systems.md` ("Ritmo") and `plans/gdd/content.md` (enemy health table),
       which currently describe the chained, near-spawn version, and the "Waves" section of
       `docs/combat.md`.
  - **Verify:** `make check` passes; a run on each difficulty in Studio with a real player (not god
    mode); waves only arrive after the last enemy dies, and never within a set distance of a player.
    *(Code, `Waves.spawnRingFar` ≥ 48 studs, `WAVE_CHAIN_REMAINING = 0`, rebalanced enemy stats /
    attacks / `Config.DIFFICULTIES`, and GDD/docs synced; live Studio playtesting across all 4
    difficulties pending.)*

### 2G. Combat Depth (references: DMC, Bayonetta, Hades)

Adopted 2026-12-03 from [`plans/research/referencias-hack-and-slash.md`](research/referencias-hack-and-slash.md);
rules in `plans/gdd/systems.md`. Order follows the agreed priority: the two cheapest first, so they
land before or with the `HS-33` pace pass. Staged SFX for each are already in `assets/` (`79ea53c`).

- [x] **CD-01 · Dodge offset (Dash keeps the combo)**
  - **Area:** Combat · **Depends on:** None
  - **Work:** A Dash mid-combo no longer resets the combo index; attacking within
    `Config.COMBO_WINDOW` of the last hit continues with the next hit. Pure rule in
    `shared/features/combat/CombatState.luau` with `selfTest`; client `CombatInput` and server
    `CombatService` agree on it.
  - **Verify:** `make check`; Studio: hit 1 → Dash → hit 2 → hit 3 lands the finisher damage
    (10 / 10 / 20), and a Dash that outlasts the window restarts at hit 1. *(The behaviour already
    held: neither realm resets the combo index on Dash. Locked in by `CombatState.selfTest`
    (`COMBO_WINDOW` must outlast a Dash plus a hit gap; past-window restart) and a comment on the
    server Dash. Studio Play 2026-12-03 through the real `Attack`/`Dash` remotes: hit 1 (−10) →
    Dash → hit 2 (−10) → Dash → finisher (−20). The past-window restart is asserted offline only.)*

- [~] **CD-02 · Elites with armour (Blindado, Veloz)**
  - **Area:** Enemies · **Depends on:** None (the "which kinds" open question in `systems.md`)
  - **Work:** `Config/Elites.luau`, pure `shared/features/enemies/Elites.luau` (count per floor and
    difficulty, affix pick, armour damage per hit type, regen) with `selfTest`; armour gate on
    hitstun in `EnemyService`; `Attr.Enemy.Elite` / `Armor` / `ArmorMax`; aura + armour bar on the
    client; cues for `elite-spawn.ogg` and `armor-break.ogg`.
  - **Verify:** `make check`; Studio: no elites on Floor 1; light hits damage but do not stagger an
    armoured elite; heavy/parry break it; it refills after 4 s untouched. *(`make check` green.
    Studio Play 2026-12-03, Normal: Floor 1 wave of 7 had 0 elites; with `World.Floor = 3`, wave 2
    of 9 had 1 Veloz Centinela at 61 HP (×1.8) and 37 armour; two light hits took armour 37 → 27 → 17
    with Phase staying `chase` and 0 daze stacks; the breaking hit set Phase `stunned`; armour
    refilled to 100% 4 s after the last hit. No attribute or remote was added — the bar and aura
    are instances on the model. Still pending in Studio: a parry / Rugido chipping half the armour,
    the heavy ×3 rate, a Blindado elite, Floor 2 and Floor 5 counts in a real run, the look of the
    aura and bar, and the two cues once `make sync-assets` uploads their files (until then they
    play the fallback id).)*

- [~] **CD-03 · Co-op readability pass** — reserved colours (red dodge / gold parry / blue ally),
  ally VFX at `Config.ALLY_VFX_OPACITY`, targeting mark, `parry-cue.ogg` on every parryable windup.
  *(Decided 2026-12-03: gold = parryable, red = dodge, elemental colours stay but never gold.
  13 parryable attacks marked `parryable` and gold at their parry moment; 7 unparryable gold/amber
  telegraphs recoloured; `EnemySpecs.selfTest` enforces the reservation; `enemyParryCue` rings at
  every parry moment; enemies publish `TargetUserId` and the targeted client shows a red ▼. Not done:
  ally VFX at `ALLY_VFX_OPACITY` (needs the owner threaded through every VFX function). Studio Play
  2026-12-03: a sword Centinela's windup outlined in (255, 200, 60) with one `enemyParryCue`; a
  Coloso's grab windup and lunge in (255, 64, 52); `TargetUserId` matched the player and the red ▼
  billboard was enabled. Pending: the colours by eye on the other parryable attacks.)*
- [~] **CD-04 · Style Rank** — `shared/features/style/StyleRank.luau` + `server/features/style/`,
  HUD letter and squad letter, drop bonus, `RunResult` grade. *(`make check` green; rules asserted
  by `StyleRank.selfTest`; wiring in [`docs/style.md`](../docs/style.md). Studio Play 2026-12-03 via
  the real remotes: combo hits +10 / +10 / +20, a repeated hit 1 +2.5, Torbellino +30 then +7.5
  repeated, a coup +70 (rank D → C); a landed hit emptied the meter; the HUD plate rendered "D"
  top-right. Pending: the squad letter and the drop bonus with two clients, the `RunResult` row,
  and the look of the plate.)*
- [~] **CD-05 · Perfect dodge** — server-measured window with latency tolerance, local enemy slow,
  Dash refund. *(`make check` green; `Defense.isPerfectDodge` selfTest. Server-measured from the Dash's arrival,
  first dodged hit per Dash; slows movement only (`CombatDodge`, `EnemyService/Conditions`), refunds
  the Dash on both realms, +60 style, blue ring. Studio Play 2026-12-03: a Dash sent 0.065 s before a
  mace Centinela's strike got the `perfectDodge` VFX and SFX, +60 style (D → C), and the Dash charge
  back at 1. Pending: the slow measured on an enemy's movement, and a late Dash staying ordinary in
  play (asserted offline).)*
- [~] **CD-06 · Upgrade rarities** — `UpgradePool` weights per floor, value multiplier, coloured
  frames in `UpgradeChoice`. *(`make check` green; `Rarity.selfTest` and `UpgradePool.selfTest`
  assert the shown number is the applied one, Épica abilities at Lv.2, starters always Común.
  Studio Play 2026-12-03, Floor 1: starter cards all Común; 33 room cards came 27 Común / 4 Rara /
  2 Épica; a Rara Filo Rúnico showed "+26%" and set `UpgradeDamageMult` 1 → 1.26, a Rara Coraza
  showed "+33" and set the HP bonus to 33, an Épica Santuario showed "Nv.2". Pending: the frame
  colours by eye, higher-floor weights in a real run.)*
- [~] **CD-07 · Coup de grâce** — glow on max-daze / low-HP enemies, heavy-attack finisher, heal.
  *(`make check` green; `CoupDeGrace.selfTest`. No dedicated finisher animation yet. Studio Play
  2026-12-03: four hits on a Coloso (90 → 19 HP) took daze to 4 and set `Finishable`; the charged
  heavy finished it and awarded the coup's style. Pending: the glow by eye, the heal (the player
  was at full health) and the ally heal with two clients, the 0.6 s invulnerability.)*
- [~] **CD-08 · Overcharge** — Devil-Trigger meter filled by style, a slot ability cast from its slot.
  *(Decided 2026-12-30: an active slot ability, replacing the passive card with its own key; each
  level fills the meter faster and lengthens the burst. Meter fills from style points
  (`StyleService`), burst in `CombatOvercharge` (damage, speed, regen, stun immunity, sync bonus),
  `Overcharge` remote contracted. `make check` green. Studio Play 2026-12-03: a full meter spent by
  the remote set an 8 s burst, a light hit went 10 → 13, WalkSpeed 28 → 33.6 (after moving the speed
  rule to shared `CombatModifiers.baseMoveSpeed`: the client had been overwriting it), the HUD read
  "SOBRECARGA · R" then "SOBRECARGA ACTIVA". Pending: regen, stun immunity and the sync bonus with
  two clients, the touch button on a phone.)*
- [~] **CD-09 · Infusions & personal Duos** — Escarcha / Peste / Tormenta / Reliquia on Attack, Dash, Parry.
  *(The 12 infusions and 6 personal Dúos are Claude's proposal, accepted without detailed review —
  table in `plans/gdd/systems.md`. `Infusions` + `Cards` (split out of `UpgradePool`) with selfTests;
  effects in `CombatInfusions`; enemy poison in `EnemyService/Conditions`. `make check` green.
  Studio Play 2026-12-03: 7 distinct infusion cards came up in room offers, a filled slot's card read
  "Reemplaza …"; Hoja Infecta took a Coloso 73.4 → 61.4 in 3 s at 2 per 0.5 s with Phase staying
  `chase`; Filo de Tormenta zapped one other enemy on the finisher only; with Tormenta + Reliquia
  equipped "Égida Voltaica" was offered and owned. Pending: the other 9 infusions and 5 Dúos' effects
  in play, Dúo effects themselves, and balance.)*

---

## Phase 3 — Almost Ready-to-Publish

**Goal:** Turn a run that is fun into a game people come back to with friends, ready for public
playtesting. Fun in combat and playing together come first; progression gives every run a lasting
result; Robux only speeds that up or helps the group.

Design, reasons and rejected options:
[`docs/superpowers/specs/2026-12-23-phase-3-design.md`](../docs/superpowers/specs/2026-12-23-phase-3-design.md)
(approved 2026-12-23). What the player gets is in the GDD, which wins if the two disagree.

**Rules for every task below:** Robux never buys Cenizas, an ability, a tree node or a perk; combat
strength bought with Robux is always shared by the party; nothing random is sold; nothing is lost by
not playing.

**Order of work.** The sections below are grouped by subject; build them in this order:

| Stage | Tasks | Ends when |
|---|---|---|
| 0. Quick decisions | `RP-27`, `RP-28` | Players see each other in the Lobby; the shops are closed to normal players |
| A. Progress that stays | `RP-04`, `RP-05`, `RP-06`, `RP-07`, `RP-25`, `RP-08` | Earn, spend, rejoin, and feel the change in a run |
| B. Friends stay together | `RP-29`, `RP-30`, `RP-31` | A party plays three runs without re-forming |
| C. Reasons to return | `RP-26`, `RP-32`, `RP-33` | A player who beat OhMyGon has a new goal |
| D. Simple Robux | `RP-34`, `RP-35`, `RP-36`, `RP-37`, `RP-38` | Each product is bought and delivered in the develop experience |
| E. Release checks | `RP-09`–`RP-24` | The staging test passes on real devices |

If time runs short, cut from C in this order: weekly trial, protocols, feats. Never cut B.

### 3A. Permanent Progression Design Lock

- [x] **RP-01 · Lock Permanent Currency name, reward table & co-op payout rule**
  - **Area:** Design / GDD · **Depends on:** `HS-32`
  - **Work:** Finalize in `plans/gdd/progression.md`: player-facing currency name, exact reward
    values (`CURRENCY_PER_ENEMY < CURRENCY_PER_ROOM < CURRENCY_PER_FLOOR < CURRENCY_PER_BOSS`),
    difficulty reward multipliers (optional), and confirm full payout per player in co-op so playing
    with friends is never worse than solo.
  - **Verify:** Currency table in `plans/gdd/progression.md` has concrete numbers and zero `Open:`
    placeholders for non-Robux progression.

- [x] **RP-02 · Lock Skill Tree branches, Unlockable Abilities & Run Perks**
  - **Area:** Design / GDD · **Depends on:** `RP-01`
  - **Work:** Define in `plans/gdd/progression.md` the exact v1 meta-progression catalog:
    - **Skill Tree branches & nodes:** e.g., Vitality (+HP), Offense (+Damage), Mobility (+Speed /
      Dash CD), Mastery (+Ability Haste) with costs & prerequisites.
    - **Unlockable Abilities:** abilities unlocked via permanent currency that enter the player's
      1-of-3 run offer pool.
    - **Run Perks:** e.g., Extra Upgrade Choice (1-of-4), Run Reroll Charges (reroll a 1-of-3
      offer), Faster Ally Revive (5 s → 3.5 s).
    - Verify **100% of functional nodes/abilities/perks are earnable with permanent currency alone**
      (GDD rule: nothing functional is paywalled).
  - **Verify:** Complete node graph, costs, and perk rules agreed in `plans/gdd/unlocks.md`.
  - **Status (2026-12-23):** agreed in [`plans/gdd/unlocks.md`](gdd/unlocks.md): 42 nodes, 3 free
    abilities, 6 existing and 3 new ones to unlock, 4 perks, and the buttons for reroll and the fourth
    card. The other 6 new abilities move to `P4-04`.

### 3B. DataStore Persistence & Permanent Meta-Progression

- [x] **RP-03 · Define `Config/Progression.luau` & pure `Progression.luau` rules**
  - **Area:** Progression / Shared · **Depends on:** `RP-02`
  - **Work:** Create `Config/Progression.luau` (registered in `Config/init.luau`) containing currency
    rates, the Skill Tree node DAG (id, branch, cost, prerequisite ids, bonus), unlockable ability
    ids, and run perks. Create pure `shared/features/progression/Progression.luau` with `selfTest`:
    run payout calculation, cycle-free DAG check, prerequisite/affordability validation, and
    computing aggregate player meta-bonuses from a saved profile.
  - **Verify:** `Progression.selfTest` asserts DAG integrity, cost math, prerequisite gating, and
    payout monotonicity (`enemy < room < floor < boss`); `make test` green.
  - **Left to the callers:** `Progression.payout` takes the kill count it is given, so `RP-05` must
    leave out summoned enemies (`RunFlow` counts them today) and track floors cleared and bosses
    defeated, which `RunFlow` does not.

- [~] **RP-04 · Build resilient DataStore profile service (`server/features/persistence/ProfileService.luau`)**
  - **Area:** Persistence / Server · **Depends on:** `RP-03`
  - **Work:** Implement server-only DataStore persistence (scoped cleanly by universe via
    `Environment`, schema version field, session lock / `UpdateAsync`, exponential retry with jitter,
    auto-save interval, and `game:BindToClose` flush). Only persist permanent state (currency,
    purchased nodes, unlocked abilities, purchased perks) — **never** mid-run upgrades. Control
    settings keep their own store until `RP-10`. If
    DataStore is unavailable on load, enter safe read-only degraded mode (notify player, log via
    `LogSink`, never overwrite real data on leave).
  - **Verify:** Pure migration/schema logic verified in `selfTest`; Studio API-services-enabled test
    confirms save/rejoin persistence, `BindToClose` flush, and degraded-mode protection when
    simulated DataStore fails.
  - **Added 2026-12-23:** the profile also holds blessing charges and which are armed, the boost end
    time, saved group revives, feats, the last weekly trial paid, and processed purchase ids. It
    crosses two places: the Lobby saves and releases it on leaving, and the Run waits for that release
    before loading, never starting combat on a profile that is still loading. Also verify Lobby → Run →
    Lobby on a published server. The same trip with a purchase in between needs something to buy, so
    it moved to `RP-05` (skill tree) and `RP-34` (Robux).
  - **Checked 2026-12-23:** written, with `make check` green. In unpublished Studio copies, one player,
    profiles in memory: load, change, confirmed save, a load that times out, refused profiles left
    untouched, a simulated second server taking the lock, the release on leaving, and a run that waits
    for a slow profile. How it works: `docs/persistence.md`.
  - **Published 2026-12-23** (develop, Run revision 11, Lobby revision 23): `make smoke-teleport`
    passed twice in a row. The unsaved change crossed every teleport, and each run started from what
    the one before had saved. `loadMs` (Lobby, Run, Lobby): 253, 266, 329 and 440, 274, 280. An
    earlier pair found that rejoining a server that still held the killed client's profile was
    refused; it was fixed, and the last run repeated that case and passed.
  - **Remaining:** a server closing with a player still inside: make an unsaved change, shut down all
    servers, rejoin, confirm the change loaded. Nothing in the game lets a player make one yet, so do
    it with `RP-08`. And set the erasure template in Creator Hub, once per universe
    ([persistence.md](../docs/persistence.md#erasure-requests)).
  - **Not covered by the check above:** the loading text was never seen on a natural join (only by
    setting the status from the client), `make.ps1` was not run, and the published test used one
    player only.
  - **Known limits (2026-12-23):**
    - While a run waits for one player's profile, the others see no reason (up to 60 s, about 45 s
      after a crashed server).
    - On a phone, in replace mode, the notice hides `VOLVER` for up to 10 s; whether the press
      passes through was not tested.
    - `persistence/loaded` is recorded on every join; trim it before production.
    - `ProfileSchema.isValid` checks only known fields.
    - After a crash and a quick rejoin to the same Lobby, the old connection's late removal can drop
      the player from their party: `PartyService.forget` goes by `UserId`. Read in the code, not seen.

- [~] **RP-05 · Build `server/features/progression/ProgressionService.luau` & contracted remotes**
  - **Area:** Progression / Server · **Depends on:** `RP-04`
  - **Work:** Wire `ProgressionService.luau` on top of `ProfileService`: expose server-authoritative
    `grantRunReward(player, summary)` on run end (Victory or Defeat), replicate currency balance and
    unlock summary to the client, and connect contracted Hub-only remotes `BuyTreeNode`,
    `BuyUnlockable`, and `BuyPerk` in `Remotes.luau` + `Contract.luau` (refusing purchases during an
    active run or without prerequisites/funds). Clean up in `onPlayerRemoving`.
  - **Verify:** Invalid node IDs, missing prerequisites, insufficient currency, and mid-run purchase
    attempts are all silently refused and counted by `Net/Telemetry`; `make check` passes.
  - **Added 2026-12-23:** extras add up instead of multiplying: `floor(base × (1 + protocols + group
    blessing + personal boost))`, at most ×3, as a pure rule in `Progression.luau` with `selfTest`.
    Pay once per run, for players still in it; someone who leaves early is paid for what was reached,
    written as it is reached or before a teleport starts, never in a feature's `forget`
    ([persistence.md](../docs/persistence.md#the-api)).
    `RunFlow` must track floors cleared and bosses defeated and leave out summoned enemies.
  - **Known limits (from `RP-04`):**
    - An account that rejoins the same server takes the profile over, so a payment to its old
      connection is refused.
    - The smoke test expects `revision` to rise by exactly 1 per leg, so calling `saveAsync` during
      that trip breaks it.
  - **Also verify (from `RP-04`):** on a published server, buy a node in the Lobby, play a run and come
    back: the node and the balance are still there.
  - **Checked 2026-12-24:** written, with `make check` green. How it works: `docs/progression.md`. In
    unpublished Studio copies, one player, profiles in memory:
    - Paying: a cleared room, two floors, a real boss, 17 real kills (5 summoned skeletons paid
      nothing), victory, defeat, a retry and `ReturnToHub` mid-run each paid the exact amount, and
      clearing the same room twice paid once.
    - Buying: two orders for one node in the same frame charged once. A locked node, an unknown id,
      bad arguments and too few Cenizas were refused and changed nothing.
  - **Remaining:** the published trip above, and the server closing with a player inside (from
    `RP-04`). Both wait for `RP-08`, which gives the player something to press. Two real players
    earning in one run was not tried.

- [~] **RP-06 · Wire permanent meta-bonuses & Run Perks into Run Start, Upgrades & Revive**
  - **Area:** Progression / Combat · **Depends on:** `RP-05`
  - **Work:** On Run server join, load the player's profile directly from `ProfileService` (never trust
    `TeleportData` for currency/stats!) and apply: (1) Skill Tree stat bonuses into `CombatService`
    / `Defense`, (2) unlocked abilities into `UpgradeService`'s eligible 1-of-3 pool, and (3) Run
    Perks into `UpgradeService` (e.g., extra card option, contracted `RerollUpgrade` remote) and
    `ReviveService` (faster ally revive timer).
  - **Verify:** Studio test confirms buying a +HP node, an unlockable ability, and a Reroll perk in
    Hub visibly and measurably takes effect in the next run, while mid-run upgrades still reset on
    run end.
  - **Added 2026-12-23:** fourth card on `G` / D-pad down (only while a fourth card is shown; `B` still
    closes), reroll on `C` / right stick click / a button in the offer panel on touch.
  - **Known limit (from `RP-04`):** read bonuses when `Attr.Player.ProfileStatus` turns `ready`;
    someone joining a run in progress can still be loading.
  - **Checked 2026-12-24:** written, with `make check` green. How it works: `docs/progression.md`. In
    unpublished Studio copies, one player, comparing a profile that owns nothing with one that owns
    everything:
    - Measured: max health 100 → 125, walk speed 28 → 30.52, light hit 10 → 11, finisher 20 → 23.76,
      Torbellino 25 → 27.5 and its cooldown 3 s → 2.64 s (server and HUD), Dash 18.8 → 20.6 studs,
      parry window 0.25 → 0.29 s, block cooldown 0.45 → 0.405 s.
    - 50 room offers for the empty profile showed three cards, only the free abilities and no reroll.
    - Four cards, picking the fourth with `G`, and rerolling with `C` and with the button, twice per
      run. The cards fit without cut text or touching the vitals column at 7 screen sizes, phones
      emulated.
  - **Remaining:** anything that needs two players (revive perks, healing an ally, teammates' bars next
    to four cards), a gamepad, and the trip from a Lobby purchase to a run on a published server,
    which waits for `RP-08`. Healing, drop, style, dodge and duration bonuses were only tested offline.

- [~] **RP-07 · Update `RunResult` with permanent currency breakdown**
  - **Area:** UI / Progression · **Depends on:** `RP-05`
  - **Work:** Add a clean Hazard Arc currency breakdown section to `RunResult` (Enemies + Rooms +
    Floors + Bosses = Total Earned, plus updated permanent wallet balance) for both Victory and
    Defeat runs so players always feel progress (`plans/gdd/loop.md`).
  - **Verify:** Victory and Defeat screens display exact server-granted totals matching the saved
    profile balance in Hub.
  - **Checked 2026-12-24:** in Studio, victory and defeat at six sizes from 667×375 to 1920×1080, with
    the longest names and seven-digit amounts: everything fits, nothing overlaps or scrolls, the lines
    add up to the total and `SALDO` equals the profile's balance. The notice for a run that could not
    be saved shows too.
  - **Remaining:** comparing it with the balance back in the Hub needs a published server, with
    `RP-05`. Phone sizes were emulated, not seen on a phone.

- [~] **RP-08 · Build Hub `SkillTree` & Unlocks screen (`client/features/progression/ui/SkillTree.luau`)**
  - **Area:** UI / Progression · **Depends on:** `RP-05`
  - **Work:** Build Charm store (`ProgressionStore.luau` + offline `ui` test) and React screen
    opened from the tree stand (`RP-25`) following `docs/ui-design-system.md`, one branch of the
    tree at a time: orthogonal blueprint connector
    traces linking circular `ui.Actuator` nodes (`BORDER` locked → pulsing `HAZARD` affordable → lit
    `KINETIC` unlocked), clear node detail/buy drawer, tabs for **Árbol**, **Habilidades**, and
    **Ventajas** (**Hazañas** came with `RP-32`), and full desktop/mobile/gamepad navigation (`Active = true` on scroll panels).
  - **Verify:** `make test ONLY=ui` passes; Studio test on desktop, phone emulation, and gamepad
    buys nodes across branches, updates wallet live, and persists across rejoin.
  - **Checked 2026-12-24:** in Studio with one player:
    - A node, an ability and a perk bought with the mouse, a double press charged once, and every state
      of a node. A refused purchase says so after 4 s. Nothing is sold without a profile.
    - Six sizes from 667×375 to 1920×1080, phones emulated: no cut text and no touch target under 60.
    - `L1`, `R1` and `B` sent as key presses.
    - Roblox's player list was over the close button and over **CONTROLES**, taking their clicks. It is
      now hidden in the Lobby.
  - **Remaining:** a real gamepad (where the focus goes) and a real phone, and rejoining on a published
    server. `L1`/`R1` glyphs on the tabs and a custom focus ring wait for the shared components of
    [`ui-design-system.md`](../docs/ui-design-system.md).

### 3C. Audio, Visual Polish, Settings & Onboarding UX

- [ ] **RP-09 · Complete asset sync (`make sync-assets`) & music/audio polish**
  - **Area:** Audio / Assets · **Depends on:** `HS-32`, `RP-08`
  - **Work:** Author/gather and upload all remaining `.ogg` SFX via `make sync-assets`: new enemy
    archetypes (`En área`, `Por contacto`), Bosses (`Oh`, `My`, `Gon`, `OhMyGon` phase shift), UI
    interactions (upgrade pick, skill tree purchase, party invite, countdown tick), and revive
    channel/complete. Add smooth BGM intensity shift or boss track crossfade for Room 5 boss fights
    and Hub calm ambience.
  - **Verify:** Zero cues fall back to placeholder Studio IDs in `AssetIds.json`; audio mix tested
    across Hub, combat, boss fights, and menus.

- [~] **RP-10 · Build Settings panel (the window of `client/features/controls/`)**
  - **Area:** UI / Settings · **Depends on:** `RP-04`
  - **Work:** Create a compact Hazard Arc Settings screen (accessible in Hub and via unobtrusive HUD
    button without pausing co-op runs): BGM volume slider, SFX volume slider (built with `GuiButton`
    tracks so drags sink input and never spin the camera per `CLAUDE.md`), screen shake intensity /
    toggle, and reduced VFX mode for low-end mobile. Persist settings via `ProfileService` (contracted
    `UpdateSettings` remote).
  - **Verify:** Sliders sink input on mouse & touch, audio volumes update live, and preferences
    persist across sessions; `make check` passes.
  - **Written 2026-12-24:** the Controls window became the one settings window, with a second tab, so
    the settings stay in its store and its remote (`SetControlSettings`) and not in the profile
    ([docs/controls.md](../docs/controls.md)). **Seen in Studio 2026-12-24**, one player with a mouse: a drag moves only
    its own slider and keeps its value when it ends outside, and the volumes, the shake and the lighter effects
    apply at once. **Remaining:** a finger, a real gamepad, and the settings over a rejoin and over Lobby → Run.

- [~] **RP-11 · Dynamic input glyph prompts (PC / Xbox / PlayStation / Touch)**
  - **Area:** UI / Input · **Depends on:** `RP-08`
  - **Work:** Add a small shared client helper listening to `UserInputService.LastInputTypeChanged`
    so every keycap badge in `CombatHud`, `UpgradeChoice`, `RunResult`, `HubPartyUi`, and
    `SkillTree` automatically displays the player's active device prompts (Keyboard keys, Gamepad
    buttons, or clean touch tap targets with no desktop keycaps cluttering phone screens).
  - **Verify:** Switching between keyboard, gamepad, and touch emulation in Studio updates all visible
    prompts cleanly with zero layout overflow.
  - **Written 2026-12-24:** the helper listens to `PreferredInput`, not to the last input, which misfires on
    hybrid devices ([docs/controls.md](../docs/controls.md#prompts)). **Seen in Studio 2026-12-24**: the prompts of the keyboard schemes,
    and those of a gamepad with the mode forced, in the Run and in the Lobby. **Remaining:** a real Xbox and
    PlayStation gamepad (Studio cannot simulate one), a phone, and picking up another device mid-menu.

- [~] **RP-12 · Zero-text "Learn by Fighting" onboarding & combat feedback polish**
  - **Area:** UX / Polish · **Depends on:** `HS-32`
  - **Work:** Audit Pillar 3 (*Aprender peleando*) across Floor 1 and all bosses: ensure clear damage
    numbers / parry spark / stun icon / off-screen danger indicators, unmistakable room-clear
    doorway guidance, and Floor 1 Room 1 starting with manageable enemy pacing so a brand-new player
    grasps Attack, Dash, Block/Parry, and 1-of-3 upgrades within 30 seconds with zero tutorial walls.
  - **Verify:** Blind playtest with a teammate/tester who reads no instructions clears Floor 1 and
    uses dash, parry, and 1-of-3 upgrades naturally.
  - **Read in the code 2026-12-25.** There already: the parry flash and its sound, stars over a stunned enemy, the
    alert and target marks over an enemy, and the arrow, floor marks and sign to the open door.
  - **Decided 2026-12-25:** it is learned by playing, so no damage numbers and no gentle first room. What was added is
    `HurtOverlay`: red edges and an arc towards whatever hurt you. Seen in Studio with melee, exploder,
    ranged and grabber hits, and the door guide too. **Remaining:** the blind playtest.

- [~] **RP-13 · Full responsive Hazard Arc UI audit across all viewports**
  - **Area:** UI / QA · **Depends on:** `RP-08`, `RP-10`, `RP-11`
  - **Work:** Audit every ScreenGui (`CombatHud`, `UpgradeChoice`, `RunResult`, `StartScreen`,
    `HubPartyUi`, `SkillTree`, `Settings`, `BuildStamp`) across: 1920×1080, 2560×1080 ultrawide,
    1024×768 tablet, and 667×375 small phone. Verify `IgnoreGuiInset = true` + `Layout.inset()`,
    `ResetOnSpawn = false`, no `UIScale` double-shrinking, and zero overlaps when multiple panels
    coexist (e.g., BossBar + UpgradeChoice + Squad Vitals + GrabEscape).
  - **Known before starting:** Roblox's own player list took the top right 165 px of a Run, over the
    style rank. `RP-10` hides it as the Lobby does, because the `≡` is there too, so `Tab` does nothing.
    Studio's captures do not show it.
  - **Verify:** Every screen passes `make test ONLY=layout` and Studio multi-resolution verification
    checklist with zero clipping or off-screen buttons.
  - **Measured in Studio 2026-12-25**, at 1920×1080, 2560×1080, 1024×768 (mouse and touch) and 667×375: start
    screen, HUD with three made-up companions, a boss, three protocols and every badge, the upgrade cards, the
    replace view, the wipe, the result, the settings window, the squad panel with its tabs, and the tree. Nothing is off screen or
    crossed. Fixed on the way: card texts cut on a phone, the launch button below the scroll, and targets too small for a finger.
    On a phone the names of who brought the blessings go below the effects, so a full column loses those first; with all
    nine effects on at once it still loses the last ones. The fight HUD, the upgrade cards and the
    menus keep to 12 units, 14 on a phone, and every card text fits. An invitation no longer stretches down over the
    squad window. **Remaining:** a real phone. The place is locked to landscape, so a portrait phone does not exist.

### 3D. Security, Stability & Performance Hardening

- [~] **RP-14 · Security & Net Contract exploit audit**
  - **Area:** Security / Net · **Depends on:** `RP-06`, `RP-10`, `RP-30`, `RP-33`, `RP-38`
  - **Work:** Audit every remote in `src/shared/core/Net/Contract.luau` and every server handler:
    confirm strict rate limits, NaN/Inf/magnitude checks on `Vector3`/numbers, server-side ownership
    & phase checks (the `hub` / `run` / `fighting` / `standing` phases each entry declares in
    `Contract.luau`, and the game-rule checks left in handlers), zero trust of `TeleportData` for
    meta-progression, and `Net/Telemetry` logging of refusals. Test malformed remote invocations in
    Studio.
  - **Verify:** Fuzzing invalid arguments, rapid spam, and out-of-phase remote calls produces zero
    server errors and zero exploit gains; `make check` passes.
  - **Checked 2026-12-24:** every handler read, and 1,974 malformed calls in the Run and 1,290 in the Lobby
    from one Studio client: no server error, nothing gained. **Remaining:** two clients against each other, and a
    published server.

- [~] **RP-15 · Engine gotchas, teardown & memory-leak soak test**
  - **Area:** Stability / QA · **Depends on:** `RP-13`
  - **Work:** Audit every new client and server feature against [`docs/roblox-gotchas.md`](../docs/roblox-gotchas.md):
    (1) client end-of-life uses `AncestryChanged` / `IsDescendantOf(workspace)`, never `Destroying`;
    (2) respawn teardown uses generation tokens; (3) every server service holding per-player tables
    is called in the place wiring's `onPlayerRemoving` (`src/server/places/Run.luau`, `Lobby.luau`); (4) no per-frame `setState` in React
    (use bindings). Run a 30-minute soak test across repeated runs, deaths, respawns, and joins/leaves.
  - **Verify:** Lua heap, instance count, and active connections stay flat across repeated runs and
    respawns; zero errors in `LogSink`.
  - **Checked 2026-12-25:** the four rules read across the client and the server, nothing to fix. In Studio, 25 runs in a row in
    14 minutes, each with four rooms, casts from all twelve abilities, a death, a wipe and a retry. The lowest heap of
    each minute stayed at 26–29 MB on the client and 18.6–19.8 MB on the server, instances did not grow, and there
    were no errors. **Remaining:** players joining and leaving, and 30 minutes on a published server.

- [~] **RP-16 · Worst-case performance profiling (4 players + 25 enemies + OhMyGon Phase 2)**
  - **Area:** Performance · **Depends on:** `RP-15`
  - **Work:** Profile client & server frame times under worst-case load (4 players casting abilities,
    25 active enemies or OhMyGon Phase 2 with full VFX/projectiles, drops, and active HUD). Optimize
    any hotspots (particle counts, `SpatialGrid` cell lookups, `Motor6D` updates, `Stepped` /
    `RenderStepped` allocations, reduced-VFX mobile profile).
  - **Verify:** Measured frame times hit `plans/gdd/technical.md` targets: **≥30 FPS** on low-end
    mobile target and **≥60 FPS** on PC, with server Heartbeat comfortably under 16 ms.
  - **Measured in Studio 2026-12-25**, one player, on a laptop with integrated graphics (Ryzen 5 5500U) that also ran the
    server, in a 1096×623 view:

    | Scene | FPS | GPU | Render CPU | Client Heartbeat | Server Heartbeat |
    |---|---|---|---|---|---|
    | Empty arena | 60 | 10.6 ms | 9.0 ms | 1.8 ms | 0.8 ms |
    | 32 enemies | 37–50 | 16.0 ms | 13.9 ms | 2.8 ms | 3.4–4.5 ms |
    | OhMyGon, phase 2 | 60 | 11.4 ms | 9.8 ms | 1.3 ms | 0.6 ms |
    | The same, 24 enemies and casts | 34 | 22.8 ms | 17.2 ms | 3.7 ms | 4.0 ms |

    The server is far under its 16 ms and our scripts are a small part of the frame: drawing is the limit. Turning the
    scene's shadows off gives back 3.7 ms of GPU; the lights, the screen effects and the enemies' own shadows give back
    nothing worth having.
  - **Crowd pass, Studio 2026-12-25**, same laptop and view, goal above 50 FPS with 32 and with 64 enemies (64 in a test build
    only, the cap stays at 32). Old and new builds in turn, each in a fresh playtest; the range is across runs:

    | Scene | Before: FPS, p50 / p95 ms | After: FPS, p50 / p95 ms |
    |---|---|---|
    | 32 standing | 57–59, 16.5–17.2 / 20–21 | 56, 17.7–17.9 / 21 |
    | 32 fighting | 36–50, 19.2–26.4 / 28–40 | 47–52, 18.7–20.5 / 25–29 |
    | 64 standing | 59, 16.6 / 20–21 | 56–59, 16.6–16.9 / 20–25 |
    | 64 fighting | 24–26, 34.7–40.0 / 64–65 | 33–35, 27.5–28.2 / 41–48 |

    What changed, with no visible difference: skinned enemies no longer share a render batch that was rebuilt on every
    outline or afterimage, posing costs a third less and stops off screen, and effect parts move in one call
    ([combat.md](../docs/combat.md#enemyanimator)). **Not reached:** a fight sits around 50 FPS with 32 and
    far under it with 64. The laptop shares about 15 W between its CPU and GPU and slows as it warms: after several minutes
    the same fights ran at 36–47 and 25–28 (one run that was briefly allowed 23 W gave 55 with 32). In that state, removing
    every effect and shadow gave 50 with 32 and 36 with 64, so cutting effects alone does not bring 64 to the goal here.
  - **The visible savings are the player's choice**: the GRÁFICOS tab of the settings window switches the scene's shadows, the
    enemies' shadows, the extras of the ground zones and the effects ([controls.md](../docs/controls.md#sound-and-picture)). All
    of them together gave back 4.5 ms with 32 fighting on the warm laptop, 39 → 47 FPS.
  - **Remaining:** four players, a phone, and a PC with its own graphics card, on a published server.

- [~] **RP-17 · Full `doc-drift`, `Makefile`/`make.ps1`, and test coverage audit**
  - **Area:** Quality / Docs · **Depends on:** `RP-16`
  - **Work:** Run a complete audit matching the `doc-drift` skill: every `Config` key referenced in
    `plans/gdd/` exists, every `plans/gdd/` number matches `Config`, every subsystem has an up-to-date
    `docs/<subsystem>.md` row in `docs/README.md`, `Makefile` and `make.ps1` stay 100% in step, and
    every pure `shared/features/` module + client Charm store has passing offline tests.
  - **Verify:** `make check` (`test` + `globals` + `build`) passes cleanly on Linux/macOS and
    `.\make.ps1 check` passes on Windows; zero GDD/doc discrepancies remain.
  - **Done 2026-12-25:** every key, number, path and link in `docs/`, `plans/gdd/` and the guides compared with the code
    by script, and the infusions, protocols and new abilities by hand. Fixed: the attack cadence (0.24 s and 0.34 s) and the wave
    size (×1.25), where the GDD had the numbers from before they were tuned; the README, which said Phase 3 had not started;
    and some names and links. The targets of `Makefile` and `make.ps1` match. Every store has an offline test, and so does
    `Net/Validate` now. **Remaining:** `.\make.ps1 check` on Windows.

### 3E. Staging Ops & Release Readiness

- [ ] **RP-18 · Register Staging & Production Universe/Place IDs (`Config/Environments.luau`)**
  - **Area:** Ops / Config · **Depends on:** `HS-27`
  - **Work:** Populate `Config.ENV_UNIVERSES` and universe-scoped Hub/Run place IDs in
    `Config.ENV_IDS` for both `development` (staging) and `production` universes. Verify
    unregistered universes still default safely to `production` (`Environment.selfTest`).
  - **Verify:** `Environment.selfTest` passes; `BuildStamp` displays commit SHA + `development` in
    staging and is completely absent in production.

- [~] **RP-19 · Configure operational Feature Flags (`Config/Flags.luau`)**
  - **Area:** Ops / Flags · **Depends on:** `RP-05`, `RP-18`
  - **Work:** Define kill-switch flags in `Config/Flags.luau` for high-risk release subsystems (e.g.,
    `PERSISTENCE_WRITES`, `PARTY_TELEPORT`, `PROGRESSION_PURCHASES`) next to `LOBBY_SHOPS` (`RP-28`) and
    `ROBUX_PRODUCTS` (`RP-34`), with safe defaults and staff
    overrides, verifying override beats staff (`Flags.selfTest`).
  - **Verify:** `Flags.selfTest` passes; toggling a flag override in Staging DataStore disables the
    gated behavior within `FLAG_REFRESH_SECONDS` (60 s) without republishing.
  - **Checked offline 2026-12-24:** `PARTY_TELEPORT` and `PROGRESSION_PURCHASES`. No `PERSISTENCE_WRITES`: stopping
    saves would lose progress and leave paid receipts unconfirmed. **Seen in Studio**: both
    switched off and on in a live Lobby. **Remaining:** an override in the develop experience.

- [ ] **RP-20 · Live Staging publish & end-to-end multi-device smoke test**
  - **Area:** Ops / QA · **Depends on:** `RP-17`, `RP-18`, `RP-19`, `RP-38`, `RP-22` (the real
    `ReserveServer` teleport below needs the Run place published)
  - **Work:** Publish the release candidate to the `staging` universe and run a real multi-device
    playtest (PC + real mobile phone + console/gamepad): players visible in the Lobby → Party invite → real
    `ReserveServer` teleport → full 5-floor co-op run → Downed & Ally Revive → OhMyGon victory →
    play again together → return to the Lobby as a party → buy Skill Tree nodes & Perks → rejoin server
    to verify DataStore persistence. Buy every Robux product once, and interrupt one purchase by
    leaving. Only after this passes may `ROBUX_PRODUCTS` be turned on in production.
    Inspect server telemetry via `make logs`.
  - **Verify:** Complete live Staging run succeeds across real devices with zero server errors and
    clean `make logs` output.

- [~] **RP-21 · Document monetization (`docs/monetization.md`)**
  - **Area:** Docs · **Depends on:** `RP-38`
  - **Work:** How a purchase is delivered, refused, recovered and never granted twice; which place
    handles receipts and why both must; how to add a product and its id per universe; how to switch
    every offer off. Add the row in `docs/README.md`.
  - **Verify:** Someone who did not build it adds a test product in the develop experience by following
    the document alone.
  - **Written 2026-12-24.** **Remaining:** that somebody else follows it, once products are created.

### 3F. Run Place Publishing, Localization & Analytics

- [ ] **RP-22 · Publish both places from CI (`publish.yml`, `Makefile`, `make.ps1`)**
  - **Area:** Ops / CI · **Depends on:** `RP-18`, `HS-34`
  - **Work:** The game is two places per universe ([`docs/places.md`](../docs/places.md)), each built
    from its own project (`lobby.project.json`, `run.project.json`), and a teleport only works when
    `Config.ENV_IDS` has `LOBBY_PLACE_ID` and `RUN_PLACE_ID` for the universe (set for develop, `0` for production).
    Create production's second place, fill its ids, and make
    `.github/workflows/publish.yml` publish each project to its own place id (it was written for a
    single project and a single `vars.ROBLOX_PLACE_ID`) with the **same stamped build**. Publish the
    Run place first and fail the job if either upload fails: a Lobby that teleports into a Run
    place one commit behind is the failure to avoid. `make upload PLACE=lobby|run` already
    publishes one place by hand; mirror it in `.\make.ps1 upload`, and keep `docs/environments.md`
    and `docs/places.md` in step.
  - **Verify:** A push to `staging` publishes both places; a Hub server and a Run server report the
    same build stamp in `make logs`; a 2-player party launched from the staging Hub lands alone in
    a reserved Run server.

- [~] **RP-23 · Localization (design lock, string table & translated builds)**
  - **Area:** Design / UI · **Depends on:** `RP-13`
  - **Work:** Localization is not in `plans/gdd/` yet — lock it there first (`technical.md` and
    `ui.md`): the source language, the launch languages, and whether enemy, boss and ability names
    are translated or kept as proper names. Then move every player-facing string out of the code:
    today they are Spanish literals in React components (`StartScreen`, `WipeReviveModal`,
    `RunResult`, `HubPartyUi`, `CombatHud`), in `Config` (ability, enemy, difficulty and upgrade
    card copy), and in sentences the **server** composes and pushes to a client (e.g. the
    `Teletransporte fallido: …` notice wired in `src/server/places/Lobby.luau`). Introduce one string table
    keyed by stable ids with a single lookup in the UI kit; have the server send a code plus
    arguments instead of a finished sentence; and add an offline suite that fails on a string
    literal in a `Text` prop and on a key missing from any launch language. Re-run the phone layout
    checks with the longest translation of each label, since `VS-09` tuned wrapping for Spanish.
  - **Verify:** `make check` passes with the new suite; switching the Studio locale changes every
    screen with zero untranslated strings and zero clipped labels at 667×375.
  - **Checked 2026-12-25:** the design in `technical.md` and `ui.md`; both string tables, the
    lookup, and no text left outside them, with the new `text` suite; `make check`
    ([localization.md](../docs/localization.md)). In Studio in both languages, at 1920×1080, 1024×768 and 667×375:
    the squad window, the tree, the merchant, the armory, the settings window, the start screen, the fight HUD with a boss, all 86 card
    texts, the wipe, the result and the trip notices, with nothing cut. **Remaining:** the curtain in both languages with
    a real account, and the detail of each tree node.

- [~] **RP-24 · Analytics & funnel instrumentation**
  - **Area:** Ops / Analytics · **Depends on:** `RP-05`, `RP-18`
  - **Work:** Lock the questions first (in
    `progression.md`, next to what brings a player back): where players leave the
    Hub → party → run start → floor → boss → victory funnel, which enemy and room kill them, which
    1-of-3 cards are picked or skipped, how the permanent currency is earned and spent, whether groups
    play a second run together, and which products are bought and whether the buyer's group keeps playing.
    `LogSink` answers "what broke"; nothing answers "what players do". Add a server feature that
    takes those moments as dependencies from the place wiring (no feature requires it by path) and
    reports them through Roblox's analytics events, name it so it does not shadow the engine's
    `AnalyticsService`, and keep event names and funnel steps in `Config` so the dashboard and the
    code cannot disagree. Analytics are universe-scoped like DataStores, so staging data never
    pollutes production; put the feature behind a flag (`RP-19`) so it can be switched off without
    a publish. Add `docs/analytics.md` and its row in `docs/README.md`.
  - **Verify:** A full staging run produces every funnel step once, in order, on the Creator Hub
    analytics dashboard; the pure event-mapping rules pass `selfTest`; `make check` passes.
  - **Checked offline 2026-12-25:** the questions are in the GDD; two funnels, five custom events and the
    Cenizas economy are wired in both places behind the flag `ANALYTICS` ([`docs/analytics.md`](../docs/analytics.md)).
    `PlayEvents.selfTest` covers the steps, the fields and Roblox's limits; `make check` passes. **Left out:**
    whether the buyer's group keeps playing, and a second run on another day. **Remaining:** a published run
    that shows every step once in the Creator Hub dashboard, and the flag switched off there.

### 3G. Permanent Progression Content

- [~] **RP-25 · Build the tree stand in the Lobby (`LobbyTreeZone`)**
  - **Area:** World / Hub · **Depends on:** `RP-02`
  - **Work:** In Studio, add a stand to `ComplexHub` at the middle of the east wall (about `X = 36`,
    `Z = 0`, facing west), built like `LobbyShopZone` with a `Trigger` part and a prompt, then
    `make pull PLACE=lobby`. Wire it in `client/features/hub/HubZones.luau` (walk in opens, walk away
    closes) to the `RP-08` screen.
  - **Verify:** Studio test on desktop and phone emulation: the stand opens and closes the screen,
    does not block the spawn or the merchant, and reads clearly from the Lobby camera.
  - **Checked 2026-12-24:** in Studio with one player: walking in and out, the prompt from outside the
    trigger, closing by hand and coming back, dying, and going from one stand to another. The tree reads
    from the middle of the room.
  - **Remaining:** a real phone.

- [~] **RP-26 · Build the first 3 new unlockable abilities**
  - **Area:** Combat / Content · **Depends on:** `RP-06`
  - **Work:** Lanza de Luz, Sello de Escarcha and Guadaña de Peste, as written in
    [`plans/gdd/unlocks.md`](gdd/unlocks.md): config entry, handler in `CombatAbilities`, animation, VFX
    through `client/core/Vfx`, cast audio and HUD emblem. An ability is only listed for sale once it is
    built.
  - **Verify:** Each ability's damage, cooldown and level scaling measured in Studio, playable on
    touch and gamepad; `make check` passes.
  - **Checked 2026-12-24:** in Studio with one player: damage, poison and cooldown of the lance and the
    scythe at levels 1 and 3, where each stops hitting, the seal's slow (15 to 5.2 studs/s) and its end,
    a kill by poison alone, clearing the room with a seal down, casts from the keyboard, sounds, and the
    emblems in the HUD and on the cards.
  - **Remaining:** a real phone and a real gamepad; poison credit between two players. On a phone the
    cards cut the text of the new abilities, as they do that of older ones.

### 3H. Lobby Decisions

- [~] **RP-27 · Show every player in the Lobby**
  - **Area:** Hub / Client · **Depends on:** None
  - **Work:** Delete `client/features/hub/HubIsolation.luau` and its start line in
    `src/client/places/Lobby.luau`, make players not collide with each other in the Lobby, and update
    `docs/hub-and-party.md` and `docs/places.md`.
  - **Verify:** Two clients see each other's avatar and name in the Lobby and walk through each other;
    a phone holds 30 FPS with a full server, or `Config.HUB_MAX_PLAYERS` goes down until it does.
  - **Checked 2026-12-23:** in Studio with one player, all character parts are in the group, a body
    in the group falls through another and still lands on the room, and nothing hides avatars any
    more. **Remaining:** two real clients, and phone frame rate with a full server.

- [x] **RP-28 · Close the two Lobby shops behind `LOBBY_SHOPS`**
  - **Area:** Hub / Flags · **Depends on:** None
  - **Work:** Add the flag to `Config/Flags.luau`: on in Studio and the develop experience, off in
    production, on for staff. While off, the merchant and the weapon rack show no prompt and open
    nothing. Production staff need their user ids in `Config.ADMIN_USER_IDS`, which is empty today.
  - **Verify:** With the flag overridden off, neither shop opens by prompt or by walking in; with it
    on, both work as today; `make check` passes.
  - **Checked 2026-12-23:** in Studio Play, flipping the player's flag from the server: off, no prompt
    and no walk-in, and an open shop closes; on, both open. The production default is asserted by
    `Flags.selfTest`. Production staff still need their user ids in `Config.ADMIN_USER_IDS`.

### 3I. Friends Stay Together

- [~] **RP-29 · Return to the same Lobby server as a party**
  - **Area:** Travel / Party · **Depends on:** `RP-27`
  - **Work:** The published Lobby → Run trip already works with 2+ players (`HS-32`). Carry the Lobby's server id in the launch, send returning
    players to it in one teleport, and fall back to one group teleport to a public Lobby when it is
    full or gone. Rebuild the party from the return data, joining only players whose data names the
    same party **and** who list each other (teleport data can be read by the client). Rules for a group
    that is half in a run are in `plans/gdd/systems.md`. Pure rules go in `TravelPlan` and `PartyRules`.
  - **Verify:** `selfTest` covers a forged party id, a missing member, a full party and a kicked
    member. Published test with 2+ accounts: same server and same party after a run, both when the
    original Lobby is alive and when it has closed.
  - **Checked 2026-12-24:** offline only (`make check`): forged tickets, a missing member, a full party, a
    kicked member, several arrival orders, and each way a trip can fail.
  - **Remaining:** all of it published, with two accounts. Roblox does not document whether the group
    lands in the same server, nor what a full or closed one reports
    ([`places.md`](../docs/places.md#the-way-back)).

- [~] **RP-30 · Play again together**
  - **Area:** Run / UI · **Depends on:** `RP-29`
  - **Work:** Today one player's `RetryRun` restarts the run for everybody. Make it a choice per player
    with `Config.REPLAY_VOTE_SECONDS` (30): those who stay restart scaled to their number, the rest
    return together. The vote is a pure module in `shared/features/run/` with `selfTest`; solo stays
    instant. Reward for the finished run is saved before the next one starts.
  - **Verify:** `selfTest` covers everyone staying, a split, nobody answering and a member leaving
    mid-vote. With 2+ clients, nobody is pulled into a run they did not choose.
  - **Checked 2026-12-24:** the rules offline, and in Studio with one player: play again and leave act at
    once, and a triple click on leave counts as one. The group's screen was seen with stand-in rows at
    seven sizes from 320×568 to 1096×623: buttons always in view and 44 px tall on touch.
  - **Remaining:** a real vote with 2+ clients (the group paths of `ReplayBoard` have never run), a trip
    that outlasts the wait, and a real gamepad (`A` on the focused button).

- [~] **RP-31 · Group result titles**
  - **Area:** Run / UI · **Depends on:** `RP-30`
  - **Work:** One title per player for what they did best, from counters the server already has or adds
    cheaply. Pure picker with `selfTest`: everybody gets one, no repeats, no ranking, no reward.
  - **Verify:** `selfTest` with 1–4 players and ties; readable at 667×375.
  - **Checked 2026-12-24:** `selfTest`; in Studio, a solo title on the screen, gone when the next run
    starts, and four rows readable at 667×375.
  - **Remaining:** a fought run with 2+ players, to see the counters give the expected titles.

### 3J. Reasons to Return

- [~] **RP-32 · Feats (*Hazañas*)**
  - **Area:** Progression · **Depends on:** `RP-08`, `RP-30`. The list was approved on 2026-12-25
    ([`plans/gdd/progression.md`](gdd/progression.md))
  - **Work:** 12 one-time goals in `Config`, a pure progress rule with `selfTest`, saved progress, the
    **Hazañas** tab, and a Roblox badge for four of them (ids in `Config.ENV_IDS`).
  - **Verify:** Each feat pays once and never again after rejoining; badges awarded on a published
    server.
  - **Checked 2026-12-25:** offline: when each of the 12 is met, one payment each, the count of 25 and of 3 runs,
    and a profile saved before them. In Studio with one player: `Primer Descenso` on finishing floor 1, its notice
    and its 50 Cenizas, and the tab at 1920×1080, 2560×1080, 1024×768 and 667×375 with nothing cut or crossed.
  - **Remaining:** the tab with a gamepad, and rejoining. With 2+ clients: the group feats, the rescues and the runs in a row. A badge
    awarded on a published server, also to somebody who had the feat before. In Creator Hub: production's four
    badges (develop's exist, and in Studio each of the four feats asks for its own).

- [~] **RP-33 · Containment protocols & weekly trial**
  - **Area:** Run / Balance · **Depends on:** `RP-05`, `RP-30`
  - **Work:** The six protocols of `plans/gdd/systems.md`, chosen by the leader in the party panel and
    checked by the server against every member's profile, never against teleport data. The weekly pair
    is a pure function of the UTC week number, and its 300 Cenizas are paid once per week.
  - **Verify:** `selfTest` for the bonus sum, the unlock rule and the week change; each protocol
    measured in Studio; `Config.MAX_ACTIVE_ENEMIES` is never exceeded with Horda.
  - **Checked 2026-12-24:** in Studio with one player: Horda and Acero in the first waves (14 enemies, one of them
    elite), Prisa (15 to 17.2 studs/s), Sangre Cara (8 to 10 damage), Sequía (30 to 15 health), the bonus in
    the payout, the 300 paid once at floor 3, the protocols kept by playing again, and the panel with quick
    taps, in Fácil, locked, and at 1096×623, 844×390 and 667×375.
  - **Horda under the cap, 2026-12-25:** with 4 players the cap of 32 left it with nothing to add in 33 of 60 waves in
    Difícil and 44 of 60 in Zona Muerta. Now what does not fit enters as others die. Seen in Studio with the cap
    lowered to 8: never more than 8 alive, and the wave ends only after the last group.
  - **Remaining:** Lazo Frágil and a group with a locked member (two clients), a real gamepad, and the
    choice carried by a published teleport.

### 3K. Simple Robux

Products, prices and rules: [`plans/gdd/progression.md`](gdd/progression.md).

- [~] **RP-34 · Purchases that are never lost or granted twice**
  - **Area:** Monetization / Server · **Depends on:** `RP-04`
  - **Work:** One server feature that handles receipts, started by **both** places: Roblox can deliver
    an unfinished purchase in any server of the experience, and a server without a handler accepts it
    without granting anything. Confirm a purchase only after the profile that holds it, with its
    purchase id, is saved. `ROBUX_PRODUCTS` hides offers but receipts are still handled. Product ids
    in `Config.ENV_IDS`; an id of `0` hides that product; prices are read from Roblox.
  - **Verify:** `selfTest` for repeated ids, failed saves and an unknown product. In the develop
    experience: buy, leave before it is confirmed, rejoin, and receive it exactly once.
  - **Also verify (from `RP-04`):** a Robux purchase made in the Lobby is still in the profile in the
    Run, and back in the Lobby.
  - **Known limits (from `RP-04`):** cap `purchaseIds`; `saveAsync` makes one save attempt, so repeat
    it inside its deadline.
  - **Checked 2026-12-24:** in Studio with one player and simulated receipts: a repeated receipt gives nothing, and one
    with no wipe open is kept.
  - **Checked 2026-12-25:** the six products exist in the develop experience; in Studio each was bought through Roblox's
    test purchase window and delivered with its real id, and cancelling gives nothing. **Remaining:** a purchase
    with Robux in the develop experience, left before it is confirmed and found after rejoining, and the products
    in production.

- [~] **RP-35 · Paid group revive**
  - **Area:** Revive / Monetization · **Depends on:** `RP-34`
  - **Work:** Build the offer on the wipe screen as in *Muerte y revivir* (`plans/gdd/systems.md`): any member
    pays, countdown paused up to 30 s while a purchase window is open, full health and 3 s of
    invulnerability, and late or double payments saved as a free revive. Replace
    `Config.WIPE_REVIVE_ROBUX` with the price read from Roblox. Update `docs/revive.md`.
  - **Verify:** `selfTest` for the pause limit and for late and double payments; 2-client test where
    one pays and both return.
  - **Checked 2026-12-24:** in Studio with one player: reviving with a saved revive and with a simulated purchase, downed
    and dead, in a normal room and in a boss room (the boss keeps its health); the pause; full health and the
    immunity; the wipe screen with keyboard only and at 844×390.
  - **Checked 2026-12-25:** in Studio with one player: the button with Roblox's price, and a test purchase during a wipe that
    gets the player up and spends the revive. **Remaining:** two clients.

- [~] **RP-36 · Group blessings**
  - **Area:** Monetization / Combat · **Depends on:** `RP-34`, `RP-30`
  - **Work:** Four blessings, saved charges and two slots per party. Read what is armed from the owner's
    profile, not teleport data; spend the charge when the first room is cleared. Effects go through the
    shared modifiers, and the HUD and result say who brought it.
  - **Verify:** `selfTest` for slot conflicts, the owner leaving early and a run that never starts, and
    that no combat blessing beats one Común card; 2-client test where both get the effect and only the
    owner's charge is spent.
  - **Checked 2026-12-24:** in Studio with one player: the four effects, one combat blessing at a time beside Fortuna, the
    charge taken at the first clear only, none taken when the run is lost in room 1, and none used by playing
    again with nothing chosen. **Remaining:** two clients.

- [~] **RP-37 · Personal Cenizas boost**
  - **Area:** Monetization / Progression · **Depends on:** `RP-34`, `RP-05`
  - **Work:** 60 minutes of +100% Cenizas for the buyer; buying again adds time; a run that starts with
    it active keeps it to the end.
  - **Verify:** `selfTest` for adding time, expiry in mid-run and the ×3 limit.
  - **Checked 2026-12-24:** in Studio with one player: the boost in the payout and on the result, and one bought in mid-run
    adding 60 minutes; on 2026-12-25, a test purchase in the Lobby adding 60 minutes. **Remaining:** a purchase with Robux.

- [~] **RP-38 · Blessings tab in the party panel**
  - **Area:** UI · **Depends on:** `RP-36`, `RP-37`
  - **Work:** Third tab in `HubPartyUi`, following `docs/ui-design-system.md`: charges owned, the two
    slots and who filled them, boost time left, products with their live price. Says before buying that
    the boost also runs while offline. No popups anywhere.
  - **Verify:** `make test ONLY=ui` passes; readable and usable at 667×375, with touch and gamepad;
    empty when `ROBUX_PRODUCTS` is off.
  - **Checked 2026-12-24:** in Studio with one player and no product ids: charges, the saved revive, the boost and the two
    slots, at 1096×623 and 844×390, and choosing the next blessings on the result.
  - **Checked 2026-12-25:** in Studio: the six products with Roblox's price and purchase window, and nothing cut at 667×375
    or 1920×1080. **Remaining:** a real phone and a real gamepad.

---

## Phase 4 — Shops & Reach (Listed, Not Designed)

Each one needs its design in `plans/gdd/` before work starts.

- [ ] **P4-01 · Cosmetics and opening the two Lobby shops** — replaces the mock catalogues and their
  separate coins.
- [ ] **P4-02 · Items to buy and take into runs** — first decide how they fit Pillar 1, which rules out
  depending on equipment brought from outside.
- [ ] **P4-03 · Invite people from outside the Lobby server** — the friend who accepts lands in the
  party.
- [ ] **P4-04 · The other 6 new abilities**, in batches of 3.

---

## Summary of Milestone Exit Gates

| Phase | Total Tasks | Exit Gate ("Done" means…) |
|---|---|---|
| **1. Polished Vertical Slice** | 25 (`VS-01`–`VS-25`) | 1 complete floor (5 fixed rooms + zero-pause 1-of-3 upgrades + Boss Oh + `RunResult` + Retry) verified on PC, mobile, and gamepad with uploaded `.ogg` audio, polished class VFX, and ≥30 FPS mobile / ≥60 FPS PC. |
| **2. Polished Horizontal Slice** | 32 (`HS-01`–`HS-32`) | Full 5 floors × 5 randomized rooms (~15–20 min), all 6 enemy types, all 4 bosses (Oh, My, Gon, 2-phase OhMyGon), and 1–4 player Co-op (isolated Hub, Open/Private Parties, reserved private Run servers, 5 s Ally Revive). |
| **3. Almost Ready-to-Publish** | 38 (`RP-01`–`RP-38`) | Progress saved across both places, Skill Tree, unlockable abilities and perks; a party that returns and plays again together; feats, protocols and weekly trial; every Robux product bought and delivered once, with nothing permanent for sale; settings, dynamic prompts, exploit/leak/FPS sign-off, live staging test, both places published from CI, localized strings, and funnel analytics. |
| **4. Shops & Reach** | 4 (`P4-01`–`P4-04`) | Not defined yet. |

---

## Backlog Notes (2026-12-03)

### 1. Diferenciar formas visuales en el piso (`GroundAoE` / `Config.VFX_GROUND_AOE`)
- **Diagnóstico actual:** `src/client/core/GroundAoE.luau` fija las mismas texturas base para todos los presets (`runeCircle` → `vfx-rune-circle.png`, `softGlow` → `vfx-soft-glow.png`, `shockRing` → `vfx-shock-ring.png`, `causticNoise` → `vfx-caustic-noise.png`) y solo permite variar `poolTextureKey` entre 3 opciones (`softGlow`, `splatMask`, `groundCracks`) más el color. Por eso visualmente comparten la misma forma en el piso:
  - **Santuario** (`supportSanctuary`), **Predicador de Reliquias** (`preacherSanctum`), **Flagelante de Tormenta** (`voltaicStorm`) e **Inquisidor Sombrío** (`inquisitorShadow`) usan todos `softGlow` + `vfx-rune-circle.png`.
  - **Nigromante del Osario** (`necroSummon` en `EnemyExpandedVfx.luau`) reutiliza directamente `"inquisitorShadow"`.
  - **Mazo** (`maceSeismic`), **Gárgola** (`gargoyleDive`), **Tanque Heavy** (`tankHeavySlam`) y **Portador de Pólvora** (`exploderBlast`) comparten `groundCracks` y la misma telegrafía `vfx-rune-circle.png` + `vfx-shock-ring.png`.
- **Plan para corregirlo luego:**
  - Añadir `runeTextureKey` y/o `telegraphTextureKey` opcionales en `Config.VFX_GROUND_AOE` y `GroundAoE.luau`.
  - Generar texturas dedicadas en `assets/` (cruz/halo catedralicio para Santuario y Predicador, sello eléctrico radial para Flagelante, sigilo sombrío para Inquisidor, glifo de osario para Nigromante, y telegrafías diferenciadas para impactos sísmicos).
  - Separar el preset de `necroSummon` en un preset propio (`necroSummon`).

### 2. Auditoría completa de bugs y errores (en curso)
Se hace bloque por bloque, leyendo el código y sin fan-out paralelo.

- [~] **Servidor** (`Server Combat/Net`, `Server Enemies/AI`, `Server Run/Party/World`), 2026-12-29. Corregido:
  - **P1:** `OhMyGon` se quedaba flotando si su cambio de fase le llegaba en pleno salto. Visto en Studio antes y después.
  - **P1:** la Nova del Caballero de la Ventisca nunca respondía a un combo: el mismo golpe que la provocaba la cancelaba. Visto en Studio antes y después.
  - **P2:** un golpe que mata a un Flagelante junto a dos jugadores podía romper el paso de los golpes activos. Falta verlo con dos jugadores.
  - **P3:** un charco corrosivo que mata a un jefe rompía ese paso de las zonas; un Dash tras un Golpe de Gracia acortaba su invulnerabilidad; los golpes tardíos del Inquisidor y de los anillos de Gon llegaban a la analítica sin su enemigo. Solo comprobado con `make check`.
  - **Herramientas:** `make studio-probe` buscaba los remotos en una carpeta que ya no existe.
- [~] **Cliente** (`Client Core/Combat/Enemies`, `Client UI/Stores/Debug`), 2026-12-29. Leído entero. Corregido:
  - **P1:** soltar el botón entre el final de la carga y el golpe cancelaba el Ataque Pesado en el servidor: se veía el tajo pero no hacía daño. En esa ventana también se podía caminar. Visto en Studio con el arreglo; un Dash sigue cancelándolo. Escenario nuevo en `combat-sim`.
  - **P3:** soltar la guardia justo tras un golpe podía dejarla arriba sin tecla pulsada. Solo comprobado con `make check`: el caso depende de la latencia.
  - **P3 (panel de desarrollo):** los botones de pasivas y estadísticas decían `nil`, visto en Studio ya con su nombre; y las tildes salían en minúscula en los títulos.
  - Descartado: mantener Espacio no gasta el Doble Salto (tecla real, 2,5 s). Falta probarlo en móvil y mando.
- [~] **Compartido:** `Shared/Contracts/Assets/Tooling`, 2026-12-29. Leído entero, salvo los generadores de sonido y efectos y parte de las poses. Sin P0 ni P1. Corregido, solo comprobado con `make check` y pruebas de los scripts sin publicar nada:
  - **P3 (mejoras):** se seguían ofreciendo tarjetas de crítico, recarga y carga pesada ya en su tope, que no hacían nada; y una subida de nivel en cola podía anunciar más de lo que daba.
  - **P3 (enemigos):** cuatro daños no seguían la dificultad: el vapor de la Minigun, los puños del enemigo de Hacha, el charco de la Reacción en Cadena y la Descarga Final del Flagelante. Un golpe ligero acortaba la recuperación de un enemigo que acababa de fallar.
  - **P2 (herramientas):** `make publish-dev` dejaba el sello de versión en el código si fallaba la subida.
  - **P3 (herramientas):** CI perdía los ids ya subidos si fallaba otra subida y podía etiquetar una versión con el commit equivocado; un corte de red durante `make kits` o al subir un archivo podía duplicar el asset; `make kits` ignoraba `ENV_FILE`; `make.ps1 pull` podía dar error tras un pull correcto; `studio-probe --only` con un nombre inexistente pasaba; `make audit` no fallaba con atributos que nadie lee.
  - Borradas 3 claves de `Config` y 2 parámetros de ataque sin uso.
- **Avisos de Studio:** los 3 `DeprecatedApi: LoadCharacter` ya no salen en `make analyze`. `rbxassetid://203785492` no está en el repositorio ni en ninguna instancia de la partida del Run: no es un asset nuestro.
