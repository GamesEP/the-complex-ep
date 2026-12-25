# Settings, button prompts and kill switches (RP-10, RP-11, RP-19) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A player can set music, effects, camera shake and lighter effects from any device, every prompt shows the button of the device in their hands, and a broken launch or shop can be switched off without a republish.

**Architecture:** The Controls window becomes the one settings window (`docs/ui-design-system.md`: "One `≡` button opens controls and settings on every input mode"), so its focus and `isCovered` rules stay valid. The new settings travel the way the control ones do: a patch through `SetControlSettings`, sanitized, published as player attributes, saved in the same store. Prompts read one input-mode atom and one component.

**Tech Stack:** Luau `--!strict`, React, Charm, Roblox `UserInputService.PreferredInput` and `GetImageForKeyCode`.

**Spec:** `plans/roadmap.md` (`RP-10`, `RP-11`, `RP-19`); `docs/ui-design-system.md` (Settings controls, Input glyph, Button, Accessibility); `docs/controls.md`.

## Global Constraints

- `--!strict`, `scripts/type-baseline.json` stays `{}`; files under ~1,000 lines, functions under ~100; comments say only why.
- No cross-feature requires: pass functions in from `src/client/places/{Lobby,Run}.luau`.
- Player text in Spanish, upper case on buttons and labels. No key name inside a string.
- Per-frame values use bindings, never `setState`; replicated attributes are never mirrored in a store.
- A slider's track is a `GuiButton`; scroll panels have `Active = true`; hit areas on touch at least 44 design units high.
- Every attribute is registered in `shared/core/Attr`. Pure modules carry a `selfTest`; no test of colour, layout or order.
- Lighter effects never remove or shrink a telegraph, a danger ring, a zone's edge or the marker on a character: only sparks, smoke, debris, lights and ambience.
- Docs change with the code: `docs/controls.md`, `docs/ui-design-system.md` (Adoption rows closed), `docs/hub-and-party.md`, `docs/environments.md`, `plans/gdd/ui.md`.

## Review Focus

- A saved table from before these fields exist: the four new ones take their defaults and the old ones survive.
- A client that sends `NaN`, `math.huge`, a negative or a string as a volume: the current value stays.
- A drag that ends outside the slider, or while the window closes: the last value shown is the one saved.
- Changing device in the middle of a menu: prompts change, focus and layout do not jump.
- The launch switch turned off while a party is already travelling: that trip goes on.

---

### Task 1: The settings window (RP-10)

**Files:**
- Create: `src/shared/features/controls/Preferences.luau`, `src/client/features/controls/ui/PreferencesPanel.luau`, `src/client/features/controls/PreferencesApplier.luau`, `src/client/core/VfxBudget.luau`, `src/client/ui/theme/Slider.luau`, `src/client/ui/SettingsButton.luau`
- Modify: `src/shared/core/Config/Controls.luau`, `src/shared/core/Attr.luau`, `src/server/features/controls/ControlSettingsService.luau`, `src/client/features/controls/ui/ControlsModal.luau`, `src/client/core/SoundPlayer.luau`, `src/client/features/camera/IsoCamera.luau`, `src/client/core/{ImpactVfx,BeamVfx,SlashVfx,GroundAoE}.luau`, `src/client/core/Vfx/{Rings,Dynamic}.luau`, `src/client/features/world/ArenaTheme.luau`, `src/client/features/hub/HubAmbience.luau`, `src/client/places/{Lobby,Run}.luau`, `HubPartyUi/init.luau`, `CombatHud/init.luau`, `StartScreen.luau`
- Delete: `src/client/ui/MusicVolumeButton.luau` (the window replaces it)

**Interfaces:**
- Produces `Preferences`: `type Values = { musicVolume: number, sfxVolume: number, screenShake: number, reducedVfx: boolean }`; `defaults(): Values`; `sanitize(raw: any): Values`; `merge(base: Values, patch: any): Values`; `step(value: number): number` (to the nearest 0.05). Defaults `1, 1, 1, false`. Volumes and shake are 0..1.
- Produces `Attr.Player.MusicVolume`, `SfxVolume`, `ScreenShake`, `ReducedVfx`.
- Produces `SoundPlayer.setSfxVolumeScale(scale: number)`, `IsoCamera.setShakeScale(scale: number)`, `VfxBudget.setReduced(on: boolean)`, `VfxBudget.count(n: number): number`, `VfxBudget.allowsLights(): boolean`.
- Produces `PreferencesApplier.start(deps: { setMusic, setSfx, setShake: (number) -> (), setReducedVfx: (boolean) -> () })` and `PreferencesApplier.preview(patch)`, which applies without saving.
- Produces `Config.REDUCED_VFX_COUNT_MULT = 0.35`.

- [ ] **Step 1: `Preferences` tests, then code.** `selfTest`: `sanitize(nil)` is the defaults; `sanitize({ scheme = "mouseAim", musicVolume = 0.5 })` keeps 0.5 and defaults the rest; `merge` keeps the current value for `0/0`, `math.huge`, `-1`, `"1"`; `step(0.524) == 0.5`; `step(1.2) == 1`.
- [ ] **Step 2: Server.** `ControlSettingsService` keeps both kinds in one saved table with flat keys (no migration, same store and key) and publishes the four new attributes, defaults on join included. `RP-04` left open whether to move this to the profile: it stays, because it must work before the profile is ready.
- [ ] **Step 3: Effects.** SFX: one `SoundGroup` for every sound `SoundPlayer` makes except the music. Shake: multiplies the amplitude; 0 is none. `VfxBudget.count(n)`: `n` normally, `math.max(1, math.floor(n * mult))` when reduced; used at every `:Emit(` of `client/core`, the debris count, and the flash lights; ambience emitters of `ArenaTheme` and `HubAmbience` go off while reduced and come back after.
- [ ] **Step 4: Window.** Title `AJUSTES`, two tabs: `CONTROLES` (what it has today) and `SONIDO Y PANTALLA` (sliders `MÚSICA`, `EFECTOS`, `TEMBLOR DE CÁMARA` with their percentage, toggle `EFECTOS LIGEROS` with the line `Menos chispas y luces. Los avisos de peligro no cambian.`). On touch it opens on the second tab. A drag previews through `PreferencesApplier.preview` and sends one patch when it ends; with a gamepad, left and right move a focused slider by 0.05 and the patch goes 0.3 s after the last press. L1/R1 change tab.
- [ ] **Step 5: One button.** `SettingsButton` (`≡`, at least 44 high on touch) in the Lobby (top right, where `CONTROLES [T]` is), the Run's HUD and the start screen, on **every** input mode; gone are the music button and the two old `CONTROLES` buttons. It covers nothing of `Layout`'s reserved zones on 667×375 and 844×390. Gamepad opens it with `ButtonSelect`, bound and sunk beside `T`: by default Roblox uses that button to start its own menu selection, which nothing here needs, because each menu sets its own focus. Check that no screen relied on it and say so in `docs/controls.md`.
- [ ] **Step 6: Docs and check.** `make -j2 --output-sync=target check` exits 0.

### Task 2: Prompts for the device in hand (RP-11)

**Files:**
- Create: `src/shared/features/controls/Prompts.luau`, `src/client/ui/InputMode.luau`, `src/client/ui/theme/InputGlyph.luau`
- Modify: `ScreenMetrics.luau` (reads `InputMode`), `Widgets.luau` and `GothicOrnaments.luau` (keycaps draw an `InputGlyph`), `HazardArc`, `UpgradeCard`, `RerollButton`, `UpgradeChoice`, `ControlsModal`, `StartScreen`, `CombatHud/{init,StyleBadge}`, `RunResult`, `WipeReviveModal`, `HubPartyUi/*`, `SkillTree`, and the grab-escape prompt

**Interfaces:**
- Consumes: `SettingsButton` and the window of Task 1.
- Produces `Prompts`: `type Mode = "keyboard" | "gamepad" | "touch"`; `type Action = "attack" | "block" | "dash" | "ability" | "overcharge" | "card1" | "card2" | "card3" | "card4" | "reroll" | "confirm" | "back" | "tabPrevious" | "tabNext" | "settings" | "slot1" | "slot2" | "slot3"`; `prompt(action: Action, mode: Mode, scheme: ControlSchemes.SchemeId): { text: string?, button: string? }`: `text` for a key or the mouse, `button` the name of the gamepad `KeyCode`, both nil on touch.
- Produces `InputMode.mode` (Charm atom of `Prompts.Mode`), fed by `UserInputService.PreferredInput`.
- Produces `InputGlyph { action, size, color?, zIndex? }`: the platform's image from `UserInputService:GetImageForKeyCode`, a keycap, a mouse emblem, or nothing.

- [ ] **Step 1: `Prompts` tests, then code.** `selfTest`: attack is the left mouse button in `movement`, `J` in `keyboardOnly`, `ButtonX` on gamepad and nothing on touch; `card1` is `Q` and `DPadLeft`; `reroll` is `C` and `ButtonR3`; every action has a prompt in keyboard and gamepad for every scheme. The buttons are the ones `InputBindings` and `UpgradeChoice` really bind.
- [ ] **Step 2: Mode and glyph.** `ScreenMetrics` keeps deciding the layout by its own rule and `_force`; with `LayoutTouch` forced, `InputMode` is `touch`.
- [ ] **Step 3: Screens.** Every place in the design system's Adoption row 12, and every literal key in `src/client` (`grep -rnE '\[[A-Z0-9 /]+\]|"LMB"|"RMB"' src/client`), uses the component. `DevPanel` is exempt. The Controls tab lists the gamepad's buttons while a gamepad is in use.
- [ ] **Step 4: Docs and check.** Adoption rows 12 and 13 (glyph part) closed; `make -j2 --output-sync=target check` exits 0.

### Task 3: Kill switches (RP-19)

**Files:**
- Modify: `src/shared/core/Config/Flags.luau`, `src/server/places/{Lobby,Run}.luau`, `src/server/features/party/PartyService.luau`, `src/server/features/progression/ProgressionService.luau`, the Run's replay path, `src/client/features/progression/ui/SkillTree` (message), `docs/environments.md`, `docs/progression.md`, `docs/hub-and-party.md`

**Interfaces:**
- Produces flags `PARTY_TELEPORT` and `PROGRESSION_PURCHASES`: default `true` in all three environments, `staff = false`.

- [ ] **Step 1: Test.** `Flags.selfTest`: with an override `false`, both are off for a staff member and for a player, in every environment.
- [ ] **Step 2: Launch.** With `PARTY_TELEPORT` off for the leader, `requestLaunch` answers `Las runs están en pausa por mantenimiento. Prueba en unos minutos.`, before the party is locked. Trips already under way, going back to the Lobby and playing again in the same Run server are untouched.
- [ ] **Step 3: Purchases.** With `PROGRESSION_PURCHASES` off, the three buys of `ProgressionService` are refused with a reason the screen shows (`Las compras están en pausa por mantenimiento.`) and nothing is charged. What is owned keeps working. Receipts of Robux are not touched.
- [ ] **Step 4: Docs and check.** `docs/environments.md` lists every switch, what it stops, what it does not, and how to turn it off. There is no `PERSISTENCE_WRITES`: stopping saves would lose progress and leave paid receipts unconfirmed; the answer to a storage fault is that profile's own not-ready state (`docs/persistence.md`).

### Task 4: Studio and docs (controller)

- [ ] One player, Lobby and Run: each slider and the toggle heard, seen and still there after rejoining; the window over the party menu, the wipe screen and the result; 1096×623, 844×390, 667×375; the prompts in the three schemes. A gamepad cannot be simulated in Studio on this machine: say so.
- [ ] `RP-21`: `docs/monetization.md` says how to add a product with its id per universe and how to switch every offer off.
- [ ] `plans/roadmap.md`: `RP-10`, `RP-11`, `RP-19`, `RP-21`.
