# Controls and settings

The settings window (**AJUSTES**) has three tabs: the control schemes
(**CONTROLES**), and the [sound and picture](#sound-and-picture) preferences on **AUDIO** and **GRÁFICOS**.

## Control schemes

Desktop players choose between three control schemes (`plans/gdd/systems.md`, "Esquemas de
control"). The choice changes **which keys do what and where aim comes from** — never ranges,
hitboxes, cooldowns or any server rule. Touch and gamepad are unaffected by it.

| Scheme | Aim comes from | Combat keys |
|---|---|---|
| `movement` | `Humanoid.MoveDirection`, else facing, + 120° soft lock | LMB attack/heavy, RMB/F block, Shift dash, Q/E/R cast slot 1/2/3 |
| `mouseAim` (default) | The cursor projected onto the character's floor plane, + cursor soft lock | Same keys as `movement` |
| `keyboardOnly` | Same as `movement` | J attack/heavy, K block, L/Shift dash, U/I/O cast slot 1/2/3 |

Every slot has a key that casts it outright; only a gamepad selects a slot (D-pad) and then casts
it (`Y` / `R1`). `1`/`2`/`3`/`4` pick the upgrade cards in every scheme and are nothing else's.
`Config.DEFAULT_CONTROL_SCHEME` only reaches a player with no saved settings: one who saved
`movement` keeps it.

`T` toggles the settings window in every scheme. **`Tab` is never bound** — it is Roblox's
player list, although both places hide it: it sits over the `≡` button and takes its clicks.

## Where things live

| Module | Role |
|---|---|
| `shared/core/Config/Controls` | Defaults, the DataStore name, cursor-assist cones and pads, the slider step and how much lighter effects keep |
| `shared/features/controls/ControlSchemes` | Pure: scheme defs, `sanitize`, `merge`, `intersectPlane`, `aimFromPoint`. `selfTest` |
| `shared/features/controls/Prompts` | Pure: which key or button to show for each action, and the list of the window ([Prompts](#prompts)). `selfTest` |
| `shared/features/controls/Preferences` | Pure: the sound and picture values, `sanitize`, `merge`, `step`, and the attribute of each. `selfTest` |
| `shared/features/combat/Targeting.chooseCursor` | Pure: hovered enemy first, then the normal `Melee.pickTarget` cone around the cursor direction. `selfTest` |
| `server/features/controls/ControlSettingsService` | Loads/saves per-player settings, publishes them as attributes, handles `SetControlSettings` |
| `client/features/combat/CombatInput/AimResolver` | The only place that decides aim, steering and dash direction per scheme and device |
| `client/features/combat/CombatInput/InputBindings` | Rebinds the scheme's actions whenever `Attr.Player.ControlScheme` changes |
| `client/features/combat/Effects/CursorAimIndicator` | Pooled ground reticle + foot chevron in Mouse Aim |
| `client/features/controls/stores/` | `ControlStore`: open or closed, and on which tab. `PreferenceDraft`: what the player moved and the server has not confirmed |
| `client/features/controls/PreferencesApplier` | Applies the preferences through the setters the place wiring gives it, and saves what was previewed |
| `client/features/controls/ui/` | `ControlsModal` is the window and holds every hook; `ControlsPanel` is the first tab and `PreferencesPanel` the other two, `ControlsFocus` the gamepad. Built from `ui-mockups/design/settings.html` |
| `client/core/VfxBudget` | How many sparks, lights and flames to draw, and whether ground zones have their extras |
| `client/features/enemies/EnemyAnimator/EnemyShadows` | Whether the enemies cast shadows |
| `client/ui/InputMode` | The device in hand, from `PreferredInput` |
| `client/ui/theme/InputGlyph` | Draws a prompt |
| `client/ui/SettingsButton` | The `≡`, on the Lobby, the start screen and the HUD |
| `client/ui/GothicCursor` | Hides the pointer during active combat in `keyboardOnly` until the mouse moves |

## Settings are attributes, not a reply

The settings of the scheme (`ControlScheme`, `MouseAimAssist`, `MouseDashToCursor`, `CursorReticle`) and the
preferences (`MusicVolume`, `SfxVolume`, `ScreenShake`, `ReducedVfx`, `SceneShadows`, `EnemyShadows`, `ReducedGround`) are `Attr.Player.*` attributes written by the server. The client sends a partial patch through
`SetControlSettings` (rate 8, no `place` and no phase — both places serve it: it is editable in
the Lobby, on the start screen and mid-run) and reads the result back from the attributes like every other replicated value. The
server applies the patch with `ControlSchemes.merge` and `Preferences.merge`, field by field, so a malformed field keeps
the player's current value. Sanitizing the merged table instead would reset it to the default —
`{ scheme = "bogus" }` would quietly move a Mouse Aim player back to Movement, and a volume of `NaN` would turn the music back on.

Persistence is a DataStore (`Config.SETTINGS_STORE`) keyed by `UserId`, written on a debounce
(`SETTINGS_SAVE_DEBOUNCE`) and flushed on leave and `BindToClose`, so a choice made in the Lobby is
meant to be there in the Run after the teleport (both places read the same DataStore; whether a
setting survives the trip has not been checked, see [places.md](places.md#not-done)). Both kinds go in
one flat table, so one saved before the preferences existed takes their defaults and needs no migration.
They stay out of the [profile](persistence.md) because they must work before it is ready and when it
never is.

Defaults are stamped on join before the read returns. **A patch that arrives while the table is still
being read is applied again on top of it**: discarding the read would save the defaults over every
field the player had not touched. Nothing is written before the read has answered, so a player who
leaves in that moment loses that change and keeps the rest. For the same reason, when the read has failed
`SETTINGS_LOAD_ATTEMPTS` times that session saves nothing: what the player changes lasts until they leave the
server, and `load-failed` goes to the log. A Studio session without API access gets no
store and keeps in-session switching only.

## Sound and picture

| Preference | What it moves |
|---|---|
| `musicVolume` | `SoundPlayer.setBgmVolumeScale` |
| `sfxVolume` | The `ComplexSfx` `SoundGroup`, which holds every sound of `SoundPlayer` but the music, the ones playing included |
| `screenShake` | Multiplies the amplitude in `IsoCamera`; at 0 the camera never kicks |
| `reducedVfx` | `VfxBudget`: `REDUCED_VFX_COUNT_MULT` of the sparks, smoke and debris of each burst (never fewer than one), no flash lights, and the scenery's emitters off until it is turned back |
| `sceneShadows` | `Lighting.GlobalShadows`, on this client only |
| `enemyShadows` | `CastShadow` of the enemies' parts that had it, through `EnemyAnimator.setShadows`. The Lobby passes no setter |
| `reducedGround` | `VfxBudget.drawsGroundExtras`: a `GroundAoE` zone that has hit loses its halo, scrolling lines, smoke, sparks and light |

The two volumes are on **AUDIO** and the rest on **GRÁFICOS**. What each one gives back, with 32 enemies fighting on the
laptop of `RP-16` (`plans/roadmap.md`): 1.5–4 ms of a frame without the scene's shadows, about 2 ms with lighter zones, under
1 ms without the enemies' shadows, and 4.5 ms with every switch on its lightest side.

**Lighter effects never touch a warning.** A telegraph, a danger ring, a zone's edge and the marker on a
character do not ask `VfxBudget`. The halo and the light of a ground zone are part of its warning until the hit, and only
go off from there on; its pool or seal, which shows where it hurts, never does. Outside the budget: the emitters and lights that a single ability makes for itself.

A setter is only called when its own value changes. A slider **previews** while it moves (`PreferencesApplier.preview`) and saves one patch when it is let go
(`commit`). The preview lives in `PreferenceDraft`, over the attributes and never instead of them, until the
attribute comes back with the same value; otherwise the slider would jump back between the two. With a
gamepad the patch waits `PREFERENCE_SEND_DELAY` after the last press, and two patches are never closer than
that: the server's rate limit drops the excess without a word. Closing the window or changing tab saves
what is showing.

## Mouse Aim is the classic scheme with a different steering vector

Mouse Aim keeps the classic lunge, sweet-spot stop, soft lock and recovery rules. The difference is
the vector they read: wherever classic reads `MoveDirection` as *steering*, Mouse Aim reads the
cursor direction. Movement stays movement.

- **The cursor point comes from plane intersection, not a raycast.** `GetMouseLocation` +
  `ViewportPointToRay` (both in the same inset-inclusive space as every `IgnoreGuiInset` screen),
  intersected with `Y = root.Position.Y`. A raycast would hit pillar tops, enemy heads and VFX
  parts and swing the aim around with them. Inside `MOUSE_AIM_MIN_DISTANCE` of the feet there is
  no direction and aim falls back to facing.
- **Soft lock is kept or broken by the cursor** (`MOUSE_AIM_LOCK_CONE`), so kiting with WASD keeps
  the lock and moving the cursor away drops it.
- **Recovery move-cancel judges WASD against the swing's aim**, the same `isSteeringAway` test as
  classic. It deliberately ignores the cursor lock: the cursor is aim, so drifting it must not free
  the feet mid-recovery.
- **Lunges do not abort on movement** (`allowMoveAbort = false`). Classic aborts a lunge when you
  steer away from it, because steering *is* the aim there. In Mouse Aim, walking backward while
  clicking forward is the point, and an abort would throw the swing behind you.
- **Dash follows WASD by default**, falling back to the cursor when standing still;
  `MouseDashToCursor` reverses that preference.
- With **assist off**, there is no target pick at all — the swing goes exactly along the cursor
  and there is no lunge.
- Self-centred abilities (*Santuario*, *Rugido*, *Repulsión*, *Barrera*) and *Corte Final*'s
  server-side targeting are identical in every scheme.

## Touch and gamepad always win

`AimResolver.isDesktopActive` is false on a touch layout (`Attr.Player.LayoutTouch`), on a
touch-only device, or when the last input was touch or a gamepad. Then Mouse Aim resolves exactly
like `movement`, so a mouse left resting on the desk cannot steer a controller player's swings.
Gamepad bindings are part of every scheme's action map.

## The settings window

One `≡` button opens it on every input mode: top right in the Lobby and in the HUD, with the style plate
to its left, and in the top right corner of the start screen. So do `T` and the gamepad's `ButtonSelect`. With
touch it opens on the second tab, because a scheme changes nothing there.

It is a `Kit.Window` in a layer of its own (`SETTINGS`), over every other screen, and nothing in it waits for a
button: each press applies at once. With a gamepad or a finger in use, CONTROLES starts by saying that the schemes are
for a keyboard and a mouse. The keys are at the end of its only pane.

**It never costs the player their health or their movement** (`isAside` of `Kit.Window`,
[Station](ui-design-system.md#station)): it is `800` wide, clear of the HUD's column, and on a phone a narrow window
between that column and the action arc. The thumbstick and the jump button stay out. A press outside it closes it and
never reaches what is behind, except in `Layout.band()` while those controls are out, which is theirs. Over a sheet or a
modal, which have put them away, all of the outside closes it.

It closes by itself when the offer to revive the squad starts (`WipeReviveActive`), which lasts seconds and would be
under it. While it is closed it is not mounted, so nothing of it listens to anything.

### With a gamepad

It opens over any other screen, so [`ControlsFocus`](../src/client/features/controls/ui/ControlsFocus.luau)
keeps the focus inside it and binds B, L1 and R1 above the menus it covers (`High + 80` against their `+55`): B
closes this window and leaves the one behind open, L1 and R1 change its tab. The focus then goes back to what
had it. On a slider, the D-pad's left and right move it one step. The right stick scrolls the list: the keys at its
end are only read, so the focus never reaches them.

- **A menu that takes the focus by itself has to be told that it is covered** (`isCovered`), as the party
  menu, both shops, the skill tree, the start screen, the wipe screen and the result are.
- **A key of the fight that is also a D-pad press lets it through while something has the focus**
  (`MenuFocus.takes`, in `UpgradeChoice` and the ability slots). Otherwise walking the window would pick a
  card. The keyboard's keys go on working.
- **`ButtonSelect` is sunk.** Roblox uses it to start a selection of its own in whatever is on screen, so
  every menu has to set its own focus. The two mock shops did not and could only be used that way; they use
  [`MenuFocus`](../src/client/ui/MenuFocus.luau) now. The retry button of `RunNotice`, over a fight, has
  no focus: the D-pad's down presses it, and it only shows to a gamepad while there is no upgrade to pick.

The start screen's keys (start, and the difficulty to each side) and the tree's `L1` / `R1` do nothing while
the window covers them, and a gamepad still moves and presses inside it.

Seen in Studio with the keyboard, before the tabs; not yet with a real gamepad.

## Prompts

`Prompts.prompt(action, mode, scheme)` names what to show for an action on the device in hand, and
`ui.InputGlyph` draws it: a keycap, a mouse, the platform's image of a gamepad's button, or nothing on
touch. A screen names the action and never the key.

- **A prompt follows the binding, and nothing checks that it does.** The bindings are in `InputBindings`,
  `UpgradeChoice`, `WipeReviveModal` and each menu; a key that moves there has to move in `Prompts` too.
- **One subscription per screen.** `Scaled.Provider` reads the mode and the scheme and hands them down;
  `Scaled.useInput()` gives them to whatever is inside.
- **The mode is not the layout.** `InputMode` is `PreferredInput` alone, and `ScreenMetrics` has a rule of
  its own for touch. Only the test override (`LayoutTouch`) moves both.
- **An ability slot shows what to press now** (`Prompts.slot`): on a keyboard its own key; on a gamepad
  what casts it if it is the selected one, and if not the direction of the D-pad that steps to it.
- **The upgrade cards take inputs from the fight while they are up** (the D-pad, and `B` in the view that
  replaces an ability; no key). `UpgradeStore.takenActions` says which, the wiring gives it to `CombatHud`, and
  `Prompts.unless` leaves the actuator without a prompt rather than with one that would pick a card.
- **`isGamepadOnly` is for what a keyboard has no key for**: the tabs of a window and its way back.
- **The keyboard's `back` is Backspace** (`BKSP` on a prompt), never Esc, which is Roblox's. Only the view that
  replaces an ability has it.
- **`V` revives the group on the wipe offer** (`revive`), in every scheme, and its button shows it. `Enter` does
  nothing there, so it can never pay. The binding is `WipeReviveModal`'s, live only while that button can be
  pressed ([revive.md](revive.md#the-screen)). A gamepad has no button for it: it presses what has the focus.
- `GetImageForKeyCode` answers `""` where the platform has no image. The glyph is then a keycap with the
  name of the button.

## Rebinding

`InputBindings` unbinds and rebinds the scheme-dependent actions (`Dash`, `Ability`,
`Attack`, `Block`, `AbilityDirectSlot1..3`) on every `ControlScheme` change. It reads the attribute
directly rather than through `AimResolver`'s cache: both listen to the same signal, Roblox does not
order handlers, and the cache may not have refreshed yet. `AimResolver` caches the settings because
`CombatFrame` reads them several times per frame.

## Verifying

`make test` covers `ControlSchemes` (sanitize, plane maths), `Prompts`, `Preferences`, `Targeting.chooseCursor`,
the two stores and the counts of `VfxBudget`.
Everything else needs Studio: reticle alignment under window resizes, kiting in Mouse Aim with
assist on and off, a full room in `keyboardOnly` without touching the mouse, switching scheme
mid-fight, persistence across the Hub → Run teleport, the gamepad/touch fallback, and all of the settings
window: a drag with the mouse and a finger, the volumes, the shake, lighter effects in a full room. So do the
prompts: the images of a real gamepad, and picking up another device with a menu open.
