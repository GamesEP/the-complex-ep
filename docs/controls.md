# Control schemes

Desktop players choose between three control schemes (`plans/gdd/systems.md`, "Esquemas de
control"). The choice changes **which keys do what and where aim comes from** — never ranges,
hitboxes, cooldowns or any server rule. Touch and gamepad are unaffected by it.

| Scheme | Aim comes from | Combat keys |
|---|---|---|
| `movement` (default) | `Humanoid.MoveDirection`, else facing, + 120° soft lock | LMB attack/heavy, RMB/F block, Shift/Q dash, 1/2/3 + E ability, R Overcharge |
| `mouseAim` | The cursor projected onto the character's floor plane, + cursor soft lock | Same keys as `movement` |
| `keyboardOnly` | Same as `movement` | J attack/heavy, K block, L/Shift dash, U/I/O cast slot 1/2/3, H/R Overcharge |

`T` toggles the Controls overlay in every scheme. **`Tab` is never bound** — it is Roblox's
player list (hidden in the Lobby, [hub-and-party.md](hub-and-party.md#the-shared-lobby)). Q/E/F stay free in `keyboardOnly` for the 1-of-3 upgrade cards.

## Where things live

| Module | Role |
|---|---|
| `shared/core/Config/Controls` | Defaults, the DataStore name, cursor-assist cones and pads |
| `shared/features/controls/ControlSchemes` | Pure: scheme defs, `sanitize`, `merge`, HUD `keycaps`, cheat-sheet rows, `intersectPlane`, `aimFromPoint`. `selfTest` |
| `shared/features/combat/Targeting.chooseCursor` | Pure: hovered enemy first, then the normal `Melee.pickTarget` cone around the cursor direction. `selfTest` |
| `server/features/controls/ControlSettingsService` | Loads/saves per-player settings, publishes them as attributes, handles `SetControlSettings` |
| `client/features/combat/CombatInput/AimResolver` | The only place that decides aim, steering and dash direction per scheme and device |
| `client/features/combat/CombatInput/InputBindings` | Rebinds the scheme's actions whenever `Attr.Player.ControlScheme` changes |
| `client/features/combat/Effects/CursorAimIndicator` | Pooled ground reticle + foot chevron in Mouse Aim |
| `client/features/controls/` | `ControlStore` (open/closed) and `ui/ControlsModal`, with `ui/ControlsFocus` for the gamepad |
| `client/ui/GothicCursor` | Hides the pointer during active combat in `keyboardOnly` until the mouse moves |

## Settings are attributes, not a reply

The four settings (`ControlScheme`, `MouseAimAssist`, `MouseDashToCursor`, `CursorReticle`) are
`Attr.Player.*` attributes written by the server. The client sends a partial patch through
`SetControlSettings` (rate 4, no `place` and no phase — both places serve it: it is editable in
the Lobby, on the start screen and mid-run) and reads the result back from the attributes like every other replicated value. The
server applies the patch with `ControlSchemes.merge`, field by field, so a malformed field keeps
the player's current value. Sanitizing the merged table instead would reset it to the default —
`{ scheme = "bogus" }` would quietly move a Mouse Aim player back to Movement.

Persistence is a DataStore (`Config.SETTINGS_STORE`) keyed by `UserId`, written on a debounce
(`SETTINGS_SAVE_DEBOUNCE`) and flushed on leave and `BindToClose`, so a choice made in the Lobby is
meant to be there in the Run after the teleport (both places read the same DataStore; whether a
setting survives the trip has not been checked, see [places.md](places.md#not-done)). Defaults are stamped on join before the read returns,
and **a read that lands after the player already changed something is discarded** — otherwise the
stored value from last session overwrites the click they just made. A Studio session without API
access gets no store and keeps in-session switching only.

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

## The Controls window

It opens over any other screen, so with a gamepad
[`ControlsFocus`](../src/client/features/controls/ui/ControlsFocus.luau) keeps the focus inside it and
binds B above the menus it covers (`High + 80` against their `+55`): B closes this window and leaves the one
behind open. The focus then goes back to what had it. A menu that takes the focus by itself has to be told
that it is covered (`isCovered`), as the party menu, the wipe screen and the result are. Seen in Studio with the
keyboard; not yet with a real gamepad.

## Rebinding

`InputBindings` unbinds and rebinds the scheme-dependent actions (`Dash`, `Ability`, `Overcharge`,
`Attack`, `Block`, `AbilityDirectSlot1..3`) on every `ControlScheme` change. It reads the attribute
directly rather than through `AimResolver`'s cache: both listen to the same signal, Roblox does not
order handlers, and the cache may not have refreshed yet. `AimResolver` caches the settings because
`CombatFrame` reads them several times per frame.

## Verifying

`make test` covers `ControlSchemes` (sanitize, keycaps, plane maths) and `Targeting.chooseCursor`.
Everything else needs Studio: reticle alignment under window resizes, kiting in Mouse Aim with
assist on and off, a full room in `keyboardOnly` without touching the mouse, switching scheme
mid-fight, persistence across the Hub → Run teleport, and the gamepad/touch fallback.
