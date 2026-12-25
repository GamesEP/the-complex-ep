# Monetization: how a Robux purchase is delivered

Six developer products ([the design](../plans/gdd/progression.md)). A purchase only ever changes the
buyer's saved profile: a blessing charge, a saved revive or minutes of boost. Everything else reads
the profile, so a late, repeated or double payment needs no case of its own.

*(Built: the delivery. Nothing is offered or spent yet: `RP-35` to `RP-38`.)*

| Piece | Does |
|---|---|
| `shared/core/Config/Monetization.luau` | The products: name, text and the key of their id |
| `shared/features/monetization/Purchases.luau` | What each product changes in a profile, and which product an id is. Pure, with a `selfTest` |
| `server/features/monetization/PurchaseService.luau` | Receives the receipts, in both places |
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
   with it. If it errors, that is recorded and the delivery goes on.
6. `ProfileService.saveAsync`. Confirmed → `PurchaseGranted`. Not confirmed → `NotProcessedYet`.

A repeated receipt also waits for the save. The first delivery may have put the id in the profile and
then failed to save it.

## When something goes wrong

| What happens | What the player gets |
|---|---|
| The player leaves during the save | `saveAsync` answers `false` as soon as `ProfileService.forget` ends the session, so the answer is `NotProcessedYet`. That last save carries the product and the id together. The next delivery finds the id and only confirms |
| That last save fails too | Neither the product nor the id is on disk, so the next delivery gives it |
| The data store is down | `saveAsync` tries again every 3 s for 30 s, then `NotProcessedYet`. The product can already be used in this session |
| Two servers get the same receipt | Only the one holding the profile can write to it. The other gets the profile later, with the id inside |
| The profile did not load | `NotProcessedYet`. It is delivered the next time they join with a profile that loads |

A profile remembers its last 200 purchase ids (`Config.PURCHASE_IDS_KEPT`). A receipt sent again after
200 newer purchases would be delivered twice.

## Ids and the flag

The ids are in `Config.ENV_IDS`, one per product and universe, and are `0` until the product is created
in Creator Hub ([environments.md](environments.md#what-must-be-environment-scoped)). An id of `0`
matches no receipt. No price is in the code: Roblox's differs by player.

The flag `ROBUX_PRODUCTS` is for hiding offers. **It never stops a receipt:** whoever paid gets what
they paid for, also after the flag goes off.

## Testing without paying

The admin command `simulatePurchase { product, purchaseId? }` makes up a receipt and sends it through
the same function as a real one ([debug-tools.md](debug-tools.md)). Send the same `purchaseId` twice to
see a repeated delivery. It is refused in production, even with `DEBUG_ALLOW_IN_PRODUCTION` on.

`make test ONLY=shared` covers `Purchases`. That Roblox calls the handler, and calls it again after a
rejoin, needs a real product in a published universe.

## Reading what happened

```
make logs ARGS="--area monetization"
```

| Code | Means |
|---|---|
| `delivered` | Saved and confirmed. The detail says `granted` or `repeated` |
| `unknown-product` | A receipt for an id this build does not know. If it goes on, `Config.ENV_IDS` is wrong |
| `on-granted-error` | What was to happen at once failed. The purchase itself is in the profile |

All carry `userId`, `productId` and `purchaseId`. A save that was not confirmed is
`persistence/save-unconfirmed`.
