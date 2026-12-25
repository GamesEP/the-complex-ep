# Monetization: how a Robux purchase is delivered

Six developer products ([the design](../plans/gdd/progression.md)). A purchase only ever changes the
buyer's saved profile: a blessing charge, a saved revive or minutes of boost. Everything else reads
the profile, so a late, repeated or double payment needs no case of its own.

*(Built, and all six are offered in the Lobby. They exist in the develop experience only, and have been bought with
Studio's free test purchases, not yet with Robux; see [Ids and the flag](#ids-and-the-flag).)*

| Piece | Does |
|---|---|
| `shared/core/Config/Monetization.luau` | The products: name, text and the key of their id |
| `shared/features/monetization/Purchases.luau` | What each product changes in a profile, and which product an id is. Pure, with a `selfTest` |
| `server/features/monetization/PurchaseService.luau` | Receives the receipts, in both places |
| `client/core/Products.luau` | Whether a product can be offered, its price, and its purchase window |
| `client/features/party/stores/ProductPurchase.luau` | Where a purchase made in the Lobby is, from the press until the server has it. Tested offline |
| `client/features/party/stores/BlessingChoice.luau` | What the Lobby's panel says. Pure, with a `selfTest` |
| `ReviveService` ([revive.md](revive.md#the-group-revive)) | Spends the group revives |
| `shared/features/monetization/Blessings.luau` | The rules of blessings and boost: arm, resolve, charge, and their attributes as text. Pure, with a `selfTest` |
| `server/features/monetization/BlessingService.luau` | Arms and publishes them in both places; in the Run, starts, charges and ends them |
| `ProfileService` ([persistence.md](persistence.md)) | Saves, and says when a save is confirmed |

| Product | Changes in the profile |
|---|---|
| `groupRevive` | `groupRevives` + 1 |
| `edge`, `bulwark`, `wind`, `fortune` | `blessings.charges[product]` + 1 |
| `ashBoost` | `boostEndsAt`: 60 more minutes from its end, or from now if it is over |

## What Roblox does

`MarketplaceService.ProcessReceipt` is one function, set by one server script. Roblox calls it with a
receipt when a player buys, and when a buyer with an unconfirmed receipt joins.

- **With no handler set, the receipt is marked as delivered and lost.** So each place sets it right
  after the log starts, before anything in the wiring can yield, whatever the flag says.
- It is called only while the buyer is in the server, but it may yield without a limit, and its
  answer still counts after they leave.
- **`NotProcessedYet` has no timed retry.** The receipt comes back when the player rejoins or buys
  something else.
- It may run on two servers at once for one purchase, and a `PurchaseGranted` may fail to be recorded
  and come back.

## The path of a receipt

1. The buyer is not in this server → `NotProcessedYet`.
2. Wait until their profile has settled. They leave, or it cannot be saved → `NotProcessedYet`.
3. The id is of no product in this build → `NotProcessedYet`, and `unknown-product` is recorded. It is
   never confirmed, because a newer build may know it.
4. `Purchases.apply` gives the product and adds the `PurchaseId` to the profile, in one change. If the
   id is already there it gives nothing.
5. `onGranted` runs, only if something was given: it can spend the purchase at once, and that is saved
   with it. If it errors, that is recorded and the delivery goes on. A group revive that was not spent there
   is announced to its buyer ([revive.md](revive.md#the-group-revive)).
6. `ProfileService.saveAsync`. Confirmed → `PurchaseGranted`. Not confirmed → `NotProcessedYet`.

A repeated receipt also waits for the save. The first delivery may have put the id in the profile and
then failed to save it.

## Offering a product

`client/core/Products` is the only client code that calls `MarketplaceService`.

- **`Products.useOffers(products)`** is a hook: `{ price, isOffered, status }` for each, and
  **`Products.useOffer(product)`** is the same for one. It is offered only with the flag on, an id that is not 0,
  a `ready` profile and `IsForSale`. Until all of that is known the answer is no. The price is asked from the
  client, because it depends on the player's country. If Roblox does not answer it asks again every 15 s.
- **`status` is why not:** `off` (flag or id), `waiting` (the profile), `loading`, `failed` (Roblox did not
  answer) or `unavailable` (not for sale). Only `offered` has a price that may be shown.
- **`Products.prompt(product)`** opens Roblox's window and yields until it closes. `true` means the player
  accepted, not that they have it: `PromptProductPurchaseFinished` can come before the receipt, or without
  one. Nothing is ever given for it.

### From the press to the receipt

The Lobby's panel sells all six products ([hub-and-party.md](hub-and-party.md#blessings-in-the-lobby)). What the
player owns is always read from the attributes. `ProductPurchase` keeps only what they cannot say: that a
purchase is on its way.

| Phase | From | Until | The button |
|---|---|---|---|
| `window` | The press | Roblox's window closes | `COMPRANDO…`, and no other product can be bought: Roblox shows one window at a time |
| `paid` | The player accepted | The server's count of that product goes above what it was before | `CONFIRMANDO…` |
| `late` | 20 s without that | The same | `SIN CONFIRMAR`, and the row says a paid one arrives when they rejoin |

A cancelled window leaves no trace. The receipt may come before the window closes, so a purchase ends only
once both have happened. One that is `paid` or `late` is not sold again in that session.

**With the flag off or no ids there is no shop**, but whoever has charges, a saved revive or boost time still
sees them, without prices, and can prepare the charges.

**The result screen sells nothing.** `NextBlessings` only prepares charges the player already owns. The Cenizas of
the blessing and of the boost have a line each, `FORTUNA` and `IMPULSO`, only when they paid something.
`Blessings.credits` writes who brought each blessing, for the HUD and the result screen.

## When something goes wrong

| What happens | What the player gets |
|---|---|
| The player leaves during the save | `saveAsync` answers `false` as soon as `ProfileService.forget` ends the session, so the answer is `NotProcessedYet`. That last save carries the product and the id together. The next delivery finds the id and only confirms |
| That last save fails too | Neither the product nor the id is on disk, so the next delivery gives it |
| The data store is down | `saveAsync` saves again 3 s after each failure, for 30 s, then `NotProcessedYet`. The product can already be used in this session |
| Two servers get the same receipt | Only the one holding the profile can write to it. The other gets the profile later, with the id inside |
| The profile did not load | `NotProcessedYet`. It is delivered the next time they join with a profile that loads |

A profile remembers its last 200 purchase ids (`Config.PURCHASE_IDS_KEPT`). A receipt sent again after
200 newer purchases would be delivered twice.

## Blessings

A blessing acts on the whole group for one run. The numbers are `Config.BLESSINGS`, and the texts in
`Config.PRODUCTS` are written from them.

| When | What happens |
|---|---|
| The Lobby, or a Run whose run has not started or is over | `ArmBlessing(slot, id)` writes the choice in the player's saved profile; `""` disarms. It needs a charge and spends nothing |
| A run starts, with every profile settled | `Blessings.resolve` picks one per slot (`combat`, `fortune`) from the profiles: the leader's, else the oldest member's. Whoever is already on their way to the Lobby is left out |
| Someone joins later, or their profile loads later | The blessings act on them too. Until the first room is cleared, what they had armed fills a slot that was empty when the run started (`Blessings.fillLate`), and it is charged with the others. Of two, the first to be ready has it. A slot somebody filled is not taken, and one whose owner left stays empty |
| The first room is cleared, whichever room it is | One charge is taken from each owner and their slot is disarmed, even with charges left. From here it lasts to the end of the run, with or without its owner |
| The owner leaves before that, or is on their way to the Lobby when the room is cleared | It ends for everyone, uncharged. The next in line does not take the slot |
| Their profile refuses the write | The same: it ends, uncharged |

- **Teleport data only says who leads and who is older.** What is armed is read from the profiles.
- **Fortuna pays only once it is charged**, first room included. A run lost in its first room costs no
  charge, so it pays no extra either; otherwise it could be repeated for free.
- **Playing again reads the profiles again**, so each run is prepared on purpose.
- **A combat blessing is a permanent stat for one run:** `PermanentStats` reads `Player.Blessing` like
  the tree's nodes. It is set before the stats are reset for the run, so everyone starts with the
  health of Baluarte. One that comes late raises the maximum for everyone, and the health by those same
  points at most. When one ends midway, `UpgradeService` lowers the maximum, and the health with it if it
  was above.
- Admin commands: jumping from the start screen begins no run, so it reads no blessings. Forcing a
  victory clears no room, so it charges nothing.

## The boost

`boostEndsAt` is Unix time and runs offline too. Whether it counts in a run is decided **once per
player**: it was active when the run started, or when they arrived if that was later. So one that ends
midway pays to the end, and one bought midway is for the next run.

A profile that turns `ready` late is judged by those same two moments. Two servers' clocks may differ by
a moment, which only matters for a boost ending as the run starts.

## Attributes

| Attribute | Holds |
|---|---|
| `Player.BlessingCharges` | `"edge:2,wind:1"`; read with `Blessings.decodeCharges` |
| `Player.BlessingsArmed` | `"combat:edge"`, for the next run; read with `Blessings.decodeArmed` |
| `Player.BoostEndsAt` | Unix time, 0 with none. Compare it with `workspace:GetServerTimeNow()` |
| `Player.GroupRevives` | The saved group revives. Two writers, `BlessingService` and `ReviveService` ([revive.md](revive.md#server--client-integration)) |
| `Player.Blessing` | Run only: the combat blessing acting on them, or `""` |
| `World.BlessingCombat`, `World.BlessingFortune` | Run only: the id in each slot of this run, or `""`. They stay on the result screen |
| `World.BlessingCombatBy`, `World.BlessingFortuneBy` | The display name of who brought it |

The first four are absent without a profile that can be saved. In the Lobby and on the result screen nobody
has won a slot yet: the winners come from giving `Blessings.resolve` the members' own attributes, with
`PartyRole` and `PartyOrder`. In the Lobby `PartyService` writes those two; in the Run, `Travel`, as each
member arrives. Whoever prepared a slot that somebody else fills reads the same line on both
(`Blessings.coveredText`). The result leaves out those who chose the Lobby.

A refused `ArmBlessing` is silent, and `core/Net/Telemetry` counts why: `unknown` (slot or id), `none`
(no charge), `in-run` or `unsaved`.

## Ids and the flag

The ids are in `Config.ENV_IDS`, one per product and universe, and are `0` until the product is created
in Creator Hub ([environments.md](environments.md#what-must-be-environment-scoped)). An id of `0`
matches no receipt. No price is in the code: Roblox's differs by player.

The flag `ROBUX_PRODUCTS` is for hiding offers. **It never stops a receipt:** whoever paid gets what
they paid for, also after the flag goes off.

### Switching every offer off

Write the override against the published universe, for example from Studio's command bar with that
experience open and API access on. Every server follows within 60 s:

```lua
game:GetService("DataStoreService"):GetDataStore("Flags"):UpdateAsync("overrides", function(flags)
	flags = flags or {}
	flags.ROBUX_PRODUCTS = false -- nil goes back to the default
	return flags
end)
```

What players own still shows and still works. To hide one product only, take it off sale in Creator Hub.

## Creating the products of a universe

For each universe apart, because a product belongs to one experience:

1. In Creator Hub, open the experience and create a developer product per entry of `Config.PRODUCTS`, with
   the name, the price ([the design](../plans/gdd/progression.md)) and an image.
2. Copy each id into that universe's row of `Config.ENV_IDS`, under the product's `idKey`.
3. `make check`, then publish **both** places. A place that does not know the id cannot deliver a receipt that
   reaches it: Roblox keeps it and tries again, and the log says `unknown-product`.
4. Buy it once in the Lobby. The price must show, and `make logs ARGS="--area monetization"` must say
   `delivered`. In the develop experience also leave as soon as Roblox says it is paid, and rejoin: it must
   be there once.

## Adding a new product

1. Design it in the GDD first: nothing permanent, nothing random, and any help in a fight is shared by the group.
2. `Config/Monetization.luau`: an entry in `PRODUCTS` and its place in `PRODUCT_ORDER`. A blessing also needs
   its entry in `BLESSINGS` under the same key, and that is all: it is saved as charges and offered by the Lobby.
3. Its `idKey` in every row of `Config.ENV_IDS`, `0` until it exists. `Purchases.selfTest` fails if one is missing.
4. Anything that is not a blessing needs a branch in `Purchases.apply`, which writes it to the profile, and a
   field there ([persistence.md](persistence.md)). It must not yield or touch anything but the profile.
5. Something that has to happen at once, like the group revive, goes in the place's `onGranted`. It must also
   work when it never runs, because the receipt can arrive in the other place or in a later session.
6. Follow [Creating the products of a universe](#creating-the-products-of-a-universe). Before the id exists, try
   it with `simulatePurchase`.

## Testing without paying

The admin command `simulatePurchase { product, purchaseId? }` makes up a receipt and sends it through
the same function as a real one ([debug-tools.md](debug-tools.md)). Send the same `purchaseId` twice to
see a repeated delivery. With `groupRevive` during a wipe the group gets up; at any other time it stays saved
(`GroupRevives` on the player). It opens no purchase window. It is refused in production, even with `DEBUG_ALLOW_IN_PRODUCTION` on.

With the ids in place, Studio's own purchase window works too: it says "This is a test purchase", charges nothing,
and sends a receipt with the real product id through `ProcessReceipt`. The same window can carry an offer for
Roblox's own subscription, which is **not** a test: read it before pressing anything.

`make test ONLY=shared` covers `Purchases` and `Blessings`, and `make test ONLY=ui` what the Lobby's panel says and the
phases of a purchase. That Roblox calls the handler, and calls it again after a
rejoin, needs a real product in a published universe.

## Reading what happened

```
make logs ARGS="--area monetization"
```

| Code | Means |
|---|---|
| `delivered` | Saved and confirmed. The detail says `granted` or `repeated` |
| `revive-used` | A saved group revive was spent, bought just then or earlier. Only carries `userId` |
| `revive-returned` | A group revive got nobody up in time and went back to `userId`. With `isBack = false` it could not: their profile was not writable ([revive.md](revive.md#new-bodies)) |
| `unknown-product` | A receipt for an id this build does not know. If it goes on, `Config.ENV_IDS` is wrong |
| `on-granted-error` | What was to happen at once failed. The purchase itself is in the profile |
| `blessing-charged` | The first room was cleared and `userId`'s charge taken. The detail is the blessing |
| `blessing-not-charged` | It could not be taken, so the blessing ended |

`delivered`, `unknown-product` and `on-granted-error` carry `userId`, `productId` and `purchaseId`. A save that was not confirmed is
`persistence/save-unconfirmed`.
