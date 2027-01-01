# Co-op Downed, Ally Revive, Wipe Countdown & Squad Scaling

How 1–4 player downed state, 5-second proximity ally revives, the 20-second wipe-revive countdown, disabled mid-run auto-respawn, squad HUD telemetry, and co-op wave/boss scaling work (`plans/gdd/systems.md`, `plans/roadmap.md HS-04 / HS-28..HS-31`).

## Tunables & Pure Rules

- **Config:** [`src/shared/core/Config/Revive.luau`](../src/shared/core/Config/Revive.luau) (`ALLY_REVIVE_SECONDS = 5`, `ALLY_REVIVE_RADIUS = 8`, `ALLY_REVIVE_HEALTH_FRACTION = 0.5`, `ALLY_REVIVE_IMMUNITY_SECONDS = 2.0`, `ALLY_REVIVE_EXTRA_HELPER_BONUS = 0.35`, `WIPE_REVIVE_SECONDS = 20`, `WIPE_REVIVE_PAUSE_MAX_SECONDS = 30`, `WIPE_REVIVE_IMMUNITY_SECONDS = 3`, `WIPE_REVIVE_BODY_SECONDS = 10`, `WIPE_REVIVE_BODY_RETRY_SECONDS = 1`) and [`src/shared/core/Config/Difficulty.luau`](../src/shared/core/Config/Difficulty.luau) (`COOP_WAVE_COUNT_SCALE`, `COOP_BOSS_HEALTH_SCALE`).
- **Pure rules:** [`src/shared/features/revive/ReviveRules.luau`](../src/shared/features/revive/ReviveRules.luau) (`selfTest` verified by `make test`):
  - **Downed (solo & co-op):** Any lethal hit during an active run drops the player into `Downed = true` at `1 HP` (freezing locomotion and posing the character on the ground via `CombatAnim.downedPose`).
  - **Co-op 5 s channel:** While ≥1 teammate stands (`canAllyRevive`), standing teammates inside `8 studs` advance `ReviveProgress` (`0..1`) over `5 s` (additional helpers inside the ring accelerate slightly). Taking normal damage does **not** reset the channel; leaving the radius, getting downed, hard-stunned (`StunnedUntil`), or grabbed (`Grabbed`) interrupts and resets progress to `0`.
  - **Permanent bonuses:** the channel length and the immunity after it are the **rescuer's** (`reviveSeconds`, `reviveImmunitySeconds`; with several rescuers the best of each, `bestPerks`), while the health is that of **whoever gets up** (`reviveHealth`, points of the max-health fraction: 50% becomes 60% with both nodes; also after a cleared room and on a respawn between rooms). `ReviveSeconds` on the downed player is the length of the channel in progress, so the overhead countdown shows the real one.
  - **Lazo Frágil** ([run.md](run.md#containment-protocols)) adds 3 s to the channel after the rescuer's bonus. Extra helpers shorten those seconds like the rest.
  - **20 s Wipe Revive Countdown:** As soon as 0 teammates remain standing (`shouldStartWipeCountdown` / `isSquadWiped` — immediately on solo down, or when the last standing teammate goes down or disconnects), `ReviveService` pauses the room and opens the `Config.WIPE_REVIVE_SECONDS` (20 s) wipe-revive countdown (`WipeOffer`). A group revive ends it ([below](#the-group-revive)). Players may also vote to skip the wait via `SurrenderWipe` (`allSurrendered`: immediate in solo, unanimous in co-op).
  - **Death & disabled auto-respawn:** When the countdown reaches 0 (or everyone surrenders), `RunDirector.triggerWipe()` transitions `RunState` to `"defeat"` (`RunResult`), and every player's `Humanoid.Health` is set to `0` so Roblox plays the real death animation. Because `Players.CharacterAutoLoads = false` is set in `CombatService.start`, fallen players remain dead on the defeat screen instead of auto-respawning; `CombatService` and `RunDirector` ask `CharacterLoader` ([below](#new-bodies)) for a body on join, Hub/Preparing reset, `RetryRun`, and `ReturnToHub`.

## Server & Client Integration

- **Server (`ReviveService.luau`, `WipeOffer.luau` for the wipe countdown, and `GroupReturn.luau` for the members a group revive gives a new body):** Wired into `CombatService.hurt` via `onLethalDamage`, into `RunDirector` via `isWipeOfferActive` / `onPlayerDied`, and into `Dispatcher` via `SurrenderWipe`, `ReviveWindow` and `UseGroupRevive`. Replicates `World.WipeReviveActive`, `WipeReviveEndsAt`, `WipePausedUntil`, `WipeSurrenderCount`, `WipeSquadCount`, and per-player `Downed`, `ReviveProgress`, `ReviveSeconds`, `WipeSurrendered` and `GroupRevives` attributes. `GroupRevives` has two writers, for one number of the profile: `ReviveService` when it spends one or gives it back, and `BlessingService` when the profile loads or a purchase lands, because the Lobby has no `ReviveService` and shows them too. While `WipeReviveActive == true`, `RunDirector.isPaused()` returns `true` so enemies and drops freeze cleanly.
- **Client wipe countdown modal (`WipeReviveModal.luau`):** A `Kit.Modal` on the `MODAL` layer, under the settings window, built from [`design/wipe-revive.html`](../ui-mockups/design/wipe-revive.html); its two steps are drawn by `WipeReviveParts.luau`. Drives the 20 s timer and depleting bar with React bindings (no per-frame re-renders), shows the group revive button when there is something to use or buy, and a give-up button that asks before firing `Remotes.SurrenderWipe`. It is mounted only while the offer is open; the gate around it keeps the price loaded from the start.
- **Client visuals & animation (`ReviveVisuals.luau`, `PlayerAnimator.luau`, `CombatInput/Status.luau`):** `ReviveVisuals` renders an 8-stud diegetic ground ring and overhead `BillboardGui` over every downed player (their name and `CAÍDO`, then `REANIMANDO` and the seconds left; [design](../ui-mockups/design/world-markers.html)); `PlayerAnimator` applies `CombatAnim.downedPose` while `Downed == true` and yields completely to Roblox's death animation once `Humanoid.Health <= 0`; `CombatInput`'s `Status.syncMovementPolicy` locks locomotion (`WalkSpeed = 0`, `JumpPower = 0`, `AutoRotate = false`) while `Downed`, `WipeReviveActive`, or `RunState == "defeat"`.
- **HUD (`CombatHud/SquadVitals.luau`, `CombatHud/UrgentOverlays.luau`):** One plate beneath the top-left `Vitals` while there are teammates, with the name, the health bar and the status of each (`CAÍDO` / `REAN. XX%` / `ATRAPADO`), plus a bottom-center `DownedBanner` when the local player is downed (hidden while `WipeReviveModal` is open).

**The immunity after a revive is `ReviveImmuneUntil`, on the character**, for the ally revive and the group
one alike. No attack goes through it, not even one that ignores the Dash's i-frames (`canDodge = false`,
the swordsman's finisher), and no grab starts during it. The rule is `Defense.immunity`. It is not
`InvulnerableUntil` because a Dash writes its own 0.26 s over that one. Damage that does not go through
`CombatService.hurt` (the void, an admin) still kills.

**Whoever goes down or dies is let go by the grabber holding them** (`releaseGrab`), at that moment: the
countdown pauses the enemies, so waiting for their next step would leave the player held after a group
revive.

A finished revive counts for each rescuer towards the run's titles ([run.md](run.md#titles)).

## The group revive

One product, `groupRevive` ([monetization.md](monetization.md)). **A purchase is first a saved revive in
the buyer's profile (`groupRevives`), and is spent at once if a wipe is open.** Both paths are the same
function, `ReviveService.onSavedRevive`: `PurchaseService`'s `onGranted` reaches it, through
`onRevivePurchased`, before the purchase is saved, and the remote `UseGroupRevive()` calls it for one saved
earlier.

It takes one from the profile and gets everybody up, without yielding in between, so a wipe cannot close
halfway. With no wipe open, no run, nothing saved or a profile that cannot be written, it spends nothing.
Whoever has just bought one that was not spent is told once, by the server (`Remotes.RunNotice`), over the
fight or the result: `Tu revivir queda guardado: úsalo gratis en otra caída.` The client cannot work it out:
the count goes up and down again when one is bought and spent. That covers these cases:

| What happens | Result |
|---|---|
| Two members pay for the same wipe | The first receipt revives. The second finds no wipe, and its buyer keeps it |
| The receipt arrives after the run was lost | The buyer keeps it |
| The receipt arrives in a later wipe | It is spent there |
| The buyer leaves before the receipt | Roblox sends it again when they rejoin. They keep it |

**Who gets up:** everyone, at full health and with 3 s of immunity. The room goes on where it was and
enemies keep their health.

### New bodies

A member who really died (the void, a reset) has no body to get up, so `GroupReturn` asks
`RunDirector.respawnAsync` for a new one, at their own spot of the room's entrance
(`RunFlow.spawnOffset`). Until it comes they count as standing, and from the moment it appears nothing can
hit or grab them.

It asks again 1 s after each failure, for **10 s in all** (`WIPE_REVIVE_BODY_SECONDS`), also when Roblox
never answers. Then that member counts as dead. **If nobody in the group got up, the revive goes back to
the profile of whoever spent it, before the countdown opens again.** One member up is enough for it to be
spent. Each use is given back once at most:

| What happens while the bodies load | Result |
|---|---|
| The buyer leaves, or goes to the Lobby | They get it back at once: their profile closes before the result is known. Whoever gets up afterwards keeps playing. If the buyer is still here when their own body comes, it has half health and no immunity: they do not keep the revive and its effect too |
| The run starts again, or ends | It is given back, and a body that comes later belongs to the new run: nothing here touches it (`GroupReturn.cancel`) |
| Another member's receipt arrives | There is no countdown open, so it stays saved |
| The profile cannot be written at the end | It cannot be given back. `revive-returned` records it with `isBack = false` |

**A body that comes after the 10 s** depends on what it finds. With the countdown open it lies down like
the rest, and the next revive gets it up or the defeat takes it. With a teammate standing it gets up as it
would have in time, or at half health and without immunity if the revive was already given back. With the
run over, or another one started, nothing happens to it.

**`server/core/CharacterLoader` is the only caller of `LoadCharacterAsync`**, because Roblox advises
against a second call before the first one ends. Whoever asks second waits for the first body, so a
teammate crossing the door meanwhile neither loads the player twice nor takes their full health away. A
call that has not returned in 30 s is taken for lost and the next request makes a new one: it is the only
case in which two can overlap.

### The pause

The countdown stops while any member has a purchase window open, for **30 s in total per wipe**
(`ReviveRules.pausedCountdown`), however many windows are opened and by however many players. The client
says so with `ReviveWindow(open)`. That remote gives nothing, so lying in it is worth at most those 30 s.

- The buyer's client sends `true` when it opens the window and `false` if it is cancelled. If the purchase
  was accepted it sends nothing: the receipt closes the wipe, or the 30 s run out.
- Leaving closes the player's window.
- `WipePausedUntil` is when the pause runs out, and 0 when the countdown is running. `WipeReviveEndsAt`
  already counts the whole pause, so clients show `WipeReviveEndsAt - max(now, WipePausedUntil)`, which
  stands still by itself.
- Opening a window takes back that player's surrender. Otherwise the others surrendering would end the run
  under it.

### The screen

`RevivePurchase.slot` (a store, with a `selfTest`) decides the button:

| Shows | When |
|---|---|
| `Usar revivir guardado (n)` | The player has one. It goes first, and works with the flag off |
| `Revivir al grupo · {price} R$` | `Products.useOffer` offers it |
| `Comprando…`, `Entregando…` | Their window is open, or accepted and waiting for the receipt |
| No button | None of these |

The strings are in their natural case; the kit's buttons draw them in capitals.

- While the countdown is stopped everyone reads `Alguien está pagando: la cuenta atrás espera.`
- The player who is paying cannot surrender, and reads why.
- A purchase that was cancelled or could not open leaves `La compra no se completó.` until the next try
  (`RevivePurchase.isFailed`).
- **Surrendering asks first** (`SurrenderVote`, a store with a `selfTest`): `¿Rendirse?`, with the countdown
  still running in it. The vote is sent from there. It says what the press does (`SurrenderVote.consequence`):
  alone, or as the last one left to vote, `La run termina ahora.`; otherwise that the whole squad has to, and
  how many have.
- **If a teammate has a saved revive and the player has none**, a line says so: `{name} tiene un revivir
  guardado.` (`RevivePurchase.teammateText`, from the `GroupRevives` of the others). The buy button stays.
- **Presses do nothing for the first 0.6 s** (`Config.UI_ARM_SECONDS`, the result screen's too): whoever just
  fell is still pressing attack. The offer and the question each count their own, so a double press on
  `Rendirse` does not go through the question. So does an offer whose revive changes (a saved one that is gone
  leaves a price): it is another modal, and the focus starts again. The buttons are held back by the kit's
  `armSeconds`, and the key by the screen (`Kit.useArmed`).
- **`V` revives, in every control scheme** (`Prompts`' `revive`): it uses the saved one, or opens Roblox's own
  purchase window, which still asks. It is bound only while that button can be pressed and the settings window
  is not over the screen.
- **Enter never pays and never gives up.** It does nothing on the offer; on the question it keeps waiting,
  which is that modal's primary. With the keyboard alone, giving up is letting the countdown run out.
- **A gamepad's focus** starts on a saved revive, or on `Rendirse` when there is none, never on a price: the
  player walks to it. After the question it stays on `Rendirse`, and in the question it starts on
  `Seguir esperando`. B goes back from the question and does nothing outside it.

## Co-op Scaling & Abandonment Rescaling

- [`DifficultyScaling.luau`](../src/shared/features/enemies/DifficultyScaling.luau) scales wave enemy counts (`COOP_WAVE_COUNT_SCALE`, strictly clamped to `Config.MAX_ACTIVE_ENEMIES = 32` by `Waves.capWave`) and boss health (`COOP_BOSS_HEALTH_SCALE`, never duplicating bosses) for `1..4` players.
- [`WaveDirector.luau`](../src/server/features/enemies/WaveDirector.luau) reads the live `#Players:GetPlayers()` count right as each wave spawns, so mid-run abandonment (`HS-03`) automatically rescales subsequent waves and bosses to the remaining squad size.

## Not Yet Verified in Studio

- With 2–4 clients: the `Downed` pose, the 20 s `WipeReviveModal` countdown and the `SurrenderWipe` vote. And, with any number: the real Roblox death animation on countdown expiry, zero auto-respawn on `RunResult`, and clean `LoadCharacter()` on `RetryRun` / `ReturnToHub`.
- `LoadCharacterAsync` failing or never returning: only seen with a fake player.
- The group revive with two clients, with a gamepad, and where the focus goes when Roblox's purchase window closes. A real purchase needs the product created in Creator Hub. With one player it has been seen: the room and the boss go on, a member who died gets a new body, and the screen fits at 844x390, before its last redesign.
- Reviving with the keyboard alone (`V`), for a saved revive and for a purchase, and that neither the key nor a double press on `Rendirse` does anything in the first 0.6 s of each step.
- The teammate's line, the question before surrendering, `La compra no se completó.`, and the notice of a revive that was only saved.
