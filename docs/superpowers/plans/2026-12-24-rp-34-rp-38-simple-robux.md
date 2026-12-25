# Simple Robux (RP-34 to RP-38) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Six developer products that are delivered exactly once: a group revive, four one-run group blessings and a 60-minute Cenizas boost.

**Architecture:** A receipt only ever changes the saved profile (a charge, a saved revive, minutes of boost) together with its purchase id, and is confirmed after that save. Everything else reads the profile: the wipe spends a saved revive, the run start picks the armed blessings, the payment asks whether the boost was on. So a late, repeated or double payment needs no case of its own.

**Tech Stack:** Luau `--!strict`, ProfileStore, `MarketplaceService`, React.

**Spec:** `plans/gdd/progression.md` (Robux), `plans/gdd/systems.md` (Muerte y revivir), `plans/gdd/ui.md`, `docs/superpowers/specs/2026-12-23-phase-3-design.md` (Stage D); roadmap `RP-34` to `RP-38`.

## Global Constraints

- Products, exact: `groupRevive` Revivir al grupo; `edge` Bendición del Filo, +20% damage; `bulwark` Bendición del Baluarte, +25 max health; `wind` Bendición del Viento, +12% speed; `fortune` Bendición de la Fortuna, +50% Cenizas; `ashBoost` Impulso de Cenizas, +100% Cenizas for 60 minutes. The first five are for the whole group; the boost is only for who buys it.
- Robux never buys an ability, a tree node, a run perk or Cenizas. Nothing random. No offer in combat, on joining or as a popup; the only offer in a run is the group revive.
- Ids live in `Config.ENV_IDS` for both environments, `0` until created in Creator Hub. A product whose id is `0` is not shown. Prices are read from Roblox on the **client** (`GetProductInfoAsync(id, Enum.InfoType.Product).PriceInRobux`), because they differ by player; no price is written in the code.
- `MarketplaceService.ProcessReceipt`, set in **both** places before anybody can join, whatever the flag says: without it Roblox marks a purchase as delivered. It returns `PurchaseGranted` only when the profile that holds the purchase id is confirmed saved. Roblox calls it again only when the player rejoins or buys again, and may call it on two servers at once.
- The flag `ROBUX_PRODUCTS` (off in production, on elsewhere, staff on) hides offers. It never stops a receipt.
- Offers are shown only to a player whose `ProfileStatus` is `ready`: a purchase could not be delivered to anyone else.
- A combat blessing equals one Común card (`Config` values asserted equal in a `selfTest`). Total extras stay under `CURRENCY_EXTRA_MAX`: at most ×3.
- State goes to the client by attributes registered in `shared/core/Attr`. New remotes are contracted. Player text in Spanish. No cross-feature requires; `places/*.luau` wires. Files under ~1,000 lines, functions under ~100.
- Nothing is created in Creator Hub and nothing is published by these tasks.

## Review Focus

- The same receipt twice, on two servers, or after the player left before the save was confirmed.
- A receipt for an id this build does not know, or for a player whose profile did not load.
- The payment arrives when the wipe is over, when a second member also paid, or after everyone surrendered.
- The owner of a blessing leaves before the first room is cleared, or two members armed the same slot.
- The boost ends in the middle of a run; the server's clock and the profile disagree.

---

### Task 1: Receipts (RP-34)

**Files:**
- Create: `src/shared/core/Config/Monetization.luau` (+ `init.luau` `PARTS`), `src/shared/features/monetization/Purchases.luau`, `src/server/features/monetization/PurchaseService.luau`, `docs/monetization.md` (+ `docs/README.md`)
- Modify: `src/shared/core/Config/{Environments,Flags}.luau`, `src/server/features/persistence/ProfileService.luau`, `src/server/features/debug/DebugService.luau`, `src/shared/features/debug/DebugCommands.luau`, `src/server/places/{Lobby,Run}.luau`

**Interfaces (Produces):**
- `Config.PRODUCT_ORDER`, `Config.PRODUCTS: { [string]: { idKey: string, title: string, effect: string } }` with `idKey` `PRODUCT_GROUP_REVIVE`, `PRODUCT_BLESSING_EDGE`, `PRODUCT_BLESSING_BULWARK`, `PRODUCT_BLESSING_WIND`, `PRODUCT_BLESSING_FORTUNE`, `PRODUCT_ASH_BOOST`; `Config.PURCHASE_IDS_KEPT = 200`; `Config.ASH_BOOST_SECONDS = 3600`.
- `Purchases.productFor(productId: number, idOf: (string) -> number?): string?` (an id of 0 matches nothing).
- `Purchases.apply(data: ProfileData, purchaseId: string, product: string, now: number): "granted" | "repeated"`: grants and appends the id, dropping the oldest past the cap. `groupRevive` raises `groupRevives`; a blessing raises `blessings.charges[id]`; `ashBoost` sets `boostEndsAt = max(boostEndsAt, now) + ASH_BOOST_SECONDS`.
- `PurchaseService.start({ isSettled, readProfile, updateProfile, saveAsync, onGranted: ((Player, string) -> ())?, record })`. `onGranted` runs after `apply` and before the save, so whatever it spends is saved with the purchase.
- Admin command `simulatePurchase` `{ product: string, purchaseId: string? }`: the same path with a made-up receipt. Refused when `Environment.isProduction()`.

- [ ] **Step 1: Failing tests** in `Purchases.selfTest`:

```lua
assert(Purchases.apply(data, "a", "edge", 100) == "granted" and data.blessings.charges.edge == 1)
assert(Purchases.apply(data, "a", "edge", 100) == "repeated" and data.blessings.charges.edge == 1, "the same receipt gives nothing more")
-- ashBoost at 100 → 3700; again at 200 → 7300 (adds up); once more at 9000 → 12600 (starts now).
-- the 201st id drops the first; productFor(0, ...) and an unknown id are nil.
```

- [ ] **Step 2:** Implement the pure rules. Run `make test ONLY=shared`. Expected: PASS.
- [ ] **Step 3: `saveAsync`** repeats its save attempt every `Config.PROFILE_SAVE_RETRY_SECONDS` (3) inside its deadline.
- [ ] **Step 4: The handler.** Player not here → `NotProcessedYet`. Wait for `isSettled`, stopping if they leave; no ready profile → `NotProcessedYet`. Unknown product → `NotProcessedYet` and a `record` (never confirmed: a newer build may know it). Otherwise `apply`, `onGranted` if it was granted, and `saveAsync`: confirmed → `PurchaseGranted`, not confirmed → `NotProcessedYet`. A repeated id also needs the confirmed save. An error inside `onGranted` must not lose the receipt.
- [ ] **Step 5: Run** the full check. Expected: exit 0.

### Task 2: The paid group revive (RP-35)

**Files:**
- Create: `src/client/core/Products.luau`, `src/server/features/revive/WipeOffer.luau` (if `ReviveService` would pass ~500 lines)
- Modify: `src/shared/features/revive/ReviveRules.luau`, `src/server/features/revive/ReviveService.luau`, `src/client/features/revive/ui/WipeReviveModal.luau`, `src/shared/core/Config/Revive.luau`, `src/shared/core/Attr.luau`, `src/shared/core/Net/{Remotes,Contract}.luau`, `src/server/places/Run.luau`, `docs/revive.md`, `docs/monetization.md`

**Interfaces:**
- Consumes: Task 1.
- Produces: `Products.useOffer(product: string): { price: number?, isOffered: boolean }` and `Products.prompt(product: string)` (client; the only code that calls `MarketplaceService` there; Task 4 uses it too). `isOffered` needs the flag, an id, a ready profile and `IsForSale`.
- `ReviveRules.pausedCountdown(endsAt: number, pausedFor: number, openSince: number?, now: number): (number, number)`: the new end and the total pause, never above `Config.WIPE_REVIVE_PAUSE_MAX_SECONDS` (30) per wipe, however many windows are opened.
- `ReviveService.onSavedRevive(player)`: when a wipe is open, takes one `groupRevives` from the player and revives everybody; otherwise does nothing. Used by `PurchaseService`'s `onGranted` for `groupRevive` and by the remote `UseGroupRevive()`.
- Remote `ReviveWindow(open: boolean)`; attribute `Player.GroupRevives`; `Config.WIPE_REVIVE_IMMUNITY_SECONDS = 3`.

- [ ] **Step 1: Failing tests** for `pausedCountdown`: one window of 10 s moves the end by 10; two windows of 20 s move it by 30 in total; a window left open stops counting at 30.
- [ ] **Step 2: Server.** The countdown pauses while any member's window is open. The buyer's client keeps it open from the prompt until it is cancelled, or, if it was bought, until the revive arrives. Reviving: everyone at full health, 3 s of invulnerability, the room resumes, enemies keep their health. A receipt that arrives with no wipe open, or a second one, leaves the saved revive in the profile.
- [ ] **Step 3: Remove** the `onWipeOffer` hook, `resolveWipe` and `Config.WIPE_REVIVE_ROBUX`, with their tests and text.
- [ ] **Step 4: The screen.** The reserved slot becomes the button: `REVIVIR AL GRUPO · {price} R$`, or `USAR REVIVIR GUARDADO ({n})` when the player has one (that one costs nothing and has priority). With no offer and no saved revive the slot is not drawn. While a window is open everyone sees `ALGUIEN ESTÁ PAGANDO…` and the countdown stopped. Keyboard, touch and gamepad reach both buttons.
- [ ] **Step 5: Run** the full check. Expected: exit 0.

### Task 3: Blessings and the boost in the run (RP-36, RP-37)

**Files:**
- Create: `src/shared/features/monetization/Blessings.luau`, `src/server/features/monetization/BlessingService.luau`
- Modify: `src/shared/core/Config/Monetization.luau`, `src/shared/core/Attr.luau`, `src/shared/core/Net/{Remotes,Contract}.luau`, `src/shared/features/progression/PermanentStats.luau`, `src/server/features/progression/ProgressionService.luau`, `src/server/features/run/RunDirector/init.luau`, `src/server/places/{Lobby,Run}.luau`, `docs/{monetization,progression,run}.md`

**Interfaces:**
- Consumes: Task 1.
- Produces: `Config.BLESSINGS: { [string]: { slot: "combat" | "fortune", stats: { [string]: number } } }`.
- `Blessings.arm(data: ProfileData, slot: string, id: string): string?` (the refusal, or nil; `""` disarms; needs a charge).
- `Blessings.resolve(members: { { userId: number, isLeader: boolean, order: number, armed: { [string]: string }, charges: { [string]: number } } }): { [string]: { id: string, userId: number } }`: one winner per slot, the leader's first, then the oldest member's; an armed blessing without a charge does not count.
- Remote `ArmBlessing(slot: string, id: string)`, both places. Attributes `Player.BlessingCharges` (`"edge:2,wind:1"`), `Player.BlessingsArmed` (`"combat:edge"`), `Player.BoostEndsAt`; `World.BlessingCombat`, `World.BlessingCombatBy`, `World.BlessingFortune`, `World.BlessingFortuneBy` (id and display name); `Player.Blessing` (the combat id acting on that player, read by `PermanentStats.of` like the nodes are).
- `ProgressionService` gains `extrasFor: (Player) -> Progression.Extras`.

- [ ] **Step 1: Failing tests:** `resolve` (leader over older member; older over newer; no charge; two slots from two members), `arm`, each combat blessing's stat equal to its Común card in `Config.STAT_UPGRADES`, and `PermanentStats.from` with a blessing.
- [ ] **Step 2: Server.** At every run start, after the profiles settle, read what is armed from the profiles, publish it and apply it, also to whoever joins later. When the first room is cleared take one charge from the owner, disarm it, and keep the effect to the end even if the owner leaves. If the owner leaves before that, the effect ends and nothing is charged. A run that never starts charges nothing.
- [ ] **Step 3: Pay.** Fortune gives `extras.blessing = 0.5` to everyone. The boost gives `extras.boost = 1` to a player whose `boostEndsAt` was later than the start of the run (or than their arrival, for someone who joins it late), until the run ends.
- [ ] **Step 4: Run** the full check. Expected: exit 0.

### Task 4: Where it is sold and shown (RP-38)

**Files:**
- Create: `src/client/features/party/ui/HubPartyUi/BlessingsPanel.luau`
- Modify: `src/client/features/party/ui/HubPartyUi/{init,HubHeader,HubState}.luau`, `src/client/features/party/stores/PartyStore.luau`, `src/client/features/run/ui/RunResult.luau` and siblings, `src/client/features/combat/ui/CombatHud` (one line), `docs/{hub-and-party,monetization,ui-design-system}.md`

**Interfaces:** Consumes: Tasks 2 (`Products`) and 3 (attributes, `ArmBlessing`).

- [ ] **Step 1:** Third tab `BENDICIONES`: charges owned, the group's two slots and who fills each (`FILO · ANA`), the boost's time left, and the six products with their live price. The boost's button says before buying: `El tiempo corre aunque no estés conectado.` With the flag off or no ids: no tab.
- [ ] **Step 2:** The result screen lets a player arm a charge they own for the next run; it sells nothing. The HUD and the result say who brought it: `Bendición del Filo, de Ana`.
- [ ] **Step 3: Tests** in `PartyStore.selfTest` for the tab's rows (no charges, one armed, both slots filled by others, boost running and over). Run `make test ONLY=ui`, then the full check. Expected: exit 0.

### Task 5: Studio and docs (controller)

- [ ] **Step 1: Studio, one player**, with `simulatePurchase`: the same id twice; a revive during a wipe, after it, and from a saved one; the pause and its 30 s limit; each blessing's stat measured; the charge spent on the first clear and not before; the boost across a run's end; the tab at 667×375 and with a keyboard only.
- [ ] **Step 2: Docs**, GDD wording (built) and roadmap `RP-34` to `RP-38` `[~]` with what remains: the products created in Creator Hub, real purchases in the develop experience, two clients, real phone and gamepad.
