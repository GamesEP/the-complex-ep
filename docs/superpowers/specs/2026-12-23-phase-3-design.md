# Phase 3 design: progression, friends, reasons to return, simple Robux

Status: approved 2026-12-23.

Items marked **(call)** are Claude's proposals, not something the developer asked for. Everything
else was decided by the developer or is already in the GDD. The GDD (`plans/gdd/`, Spanish) and
`plans/roadmap.md` were updated to match and are the source of truth; this file keeps the reasons.

## Why

Turn a run that is fun into a game people come back to with friends. Fun in combat and playing
together come first. Progression gives a run a lasting result, and Robux only speeds up or
supports that.

**Goals**

1. Every run, won or lost, moves the player forward, and that is never lost.
2. A group that finishes a run is still a group: same server, same party, one button to go again.
3. There is something new to try after the first full clear.
4. A few simple Robux products, none of which sells power that lasts.

**Not in Phase 3:** cosmetics, carry-in items, opening the two Lobby shops, invites from outside the
Lobby server, leaderboards, notifications, subscriptions, ads. The first four are Phase 4.

**It has failed if** a paying player is permanently stronger, a non-payer feels like a burden to the
group, a party breaks up on the way back, or anyone loses progress or a purchase.

## Rules that every part obeys

- Robux never buys an ability, a tree node, a run perk or Cenizas. Cenizas are only earned.
- Robux buys only temporary effects: the group revive, group blessings and personal boosts.
- Combat strength bought with Robux is always shared by the whole party **(call)**.
- Nothing random is sold. Rerolls and the fourth card cost earned Cenizas only. This also keeps
  them away from Roblox's paid random item rules, whose wording on such perks is ambiguous.
- No daily streaks and no reward that is lost by not playing **(call)**.
- Pillar 1 holds: nobody chooses a class, weapon or ability before a run.

## Approaches considered

How temporary Robux buffs work:

| Option | Trade-off |
|---|---|
| Group blessings counted in runs | Social, nothing expires offline. Needs saved charges and a fair charging rule |
| Personal boosts on a timer | Familiar and simple. Time runs out while waiting for friends |
| Multiplier only | Least work, less to sell |

**Picked by the developer:** the first two together. The split **(call)**: blessings help everyone
for one run; boosts are personal, timed, and affect Cenizas only.

## Order of work

Each stage is playable when it ends. Existing `RP` ids keep their number; new tasks start at `RP-27`.

| Stage | Tasks | Ends when |
|---|---|---|
| 0. Quick decisions | `RP-27` visible Lobby, `RP-28` closed shops, record what the developer's co-op test covered in `HS-32` | Players see each other; shops are closed to normal players |
| A. Progress that stays | `RP-04`, `RP-05`, `RP-06`, `RP-07`, `RP-25`, `RP-08` | Earn, spend, rejoin, and feel the change in a run |
| B. Friends stay together | `RP-29` return together, `RP-30` play again together, `RP-31` group result | A party plays three runs without re-forming |
| C. Reasons to return | `RP-26` first 3 new abilities, `RP-32` feats, `RP-33` protocols and weekly trial | A player who beat OhMyGon has a new goal |
| D. Simple Robux | `RP-34` purchases, `RP-35` group revive, `RP-36` blessings, `RP-37` boosts, `RP-38` screen | Each product is bought and delivered in the develop experience |
| E. Release checks | `RP-09`–`RP-20`, `RP-22`–`RP-24`; `RP-21` becomes "document monetization" | The staging test passes on real devices |

If time runs short, cut from C in this order: weekly trial, protocols, feats **(call)**. Never cut B.
The other 6 new abilities ship later as updates in batches of 3 **(call)**.

## Stage 0

**`RP-27` Visible Lobby.** Delete `HubIsolation` and its start line, so everyone sees everyone (up to
`HUB_MAX_PLAYERS`, 24). Players do not collide with each other in the Lobby, so nobody can block a
stand **(call)**. Check frame rate on a phone with a full server; if it misses 30 FPS, lower
`HUB_MAX_PLAYERS` before adding anything cleverer **(call)**.

**`RP-28` Closed shops.** A flag, `LOBBY_SHOPS`: on in Studio and in the develop experience, off in
production, on for admins. While off, the merchant and the weapon rack show no prompt and open
nothing; the models stay as decoration. `Config.ADMIN_USER_IDS` is empty today, so production
admins need their user ids added first (the developer supplies them; only this part waits for it).

## Stage A: progress that stays

As already written in the roadmap and `plans/gdd/unlocks.md`. What this design adds:

- The profile also holds blessing charges, the armed blessings, the boost end time, one saved group
  revive counter, completed feats, the last weekly trial paid, and processed purchase ids.
- The player crosses two places, so the profile must be saved and released on leaving the Lobby, and
  the Run must wait for that release before loading. A Run never starts combat with a profile that
  is still loading. If it cannot load, the player plays without bonuses, is told nothing will be
  saved, and nothing is overwritten.
- Payment happens once per run, on victory or defeat, for players still in the run. Someone who
  leaves early is paid for what was reached up to then **(call)**.
- Reroll and the fourth card get their buttons **(call)**, which `unlocks.md` left open. Today
  `Q` / `E` / `F` and D-pad left / up / right pick cards 1 to 3.

  | | Keyboard | Gamepad | Touch |
  |---|---|---|---|
  | Fourth card | `G` | D-pad down, only while a fourth card is shown (`B` still closes) | Tap the card |
  | Reroll | `C` | Right stick click | Button inside the offer panel |

- Summoned enemies do not pay. `RunFlow` must start tracking floors cleared and bosses defeated.

**Payout formula (call).** Extra Cenizas add up instead of multiplying each other:

`total = floor(base × (1 + protocols + group blessing + personal boost))`

`base` is what `Progression.payout` returns today, difficulty included. Limits: protocols +50%, group
blessing +50%, personal boost +100%, so never more than ×3. Feats and the weekly trial pay fixed
amounts and are never multiplied.

## Stage B: friends stay together

**`RP-29` Return together.** Today each player is sent back alone to any public Lobby.

1. The launch carries the id of the Lobby server the party left from.
2. The Run sends the returning players in **one** teleport to that server. A player who leaves alone,
   mid-run or later, is sent to the same server.
3. If that server is full or gone, they go in one group teleport to a public Lobby. That will be
   common while the game is small, because an empty Lobby closes. A player who leaves later and alone
   may then land elsewhere; that is a known limit of v1.
4. The return carries the party: id, leader, privacy, difficulty and the list of players the Run
   itself saw. Teleport data can be read by the client, so the Lobby only joins players whose data
   names the same party **and** who list each other. There is no timer: it works after one run or five.
5. A failed teleport is retried a limited number of times, then reported to the player.

**While part of the group is still in a run (call).** The party in the Lobby is made of whoever is
there, and it is a normal, unlocked party: they can invite, change difficulty and launch. The
original leader leads if present; otherwise the oldest member present does, and leadership does not
jump back later. Someone who returns afterwards joins them automatically if there is room, the party
has not left, and they did not leave or get kicked. Otherwise they arrive without a party. No slots
are held.

Roblox does not promise that a group teleport without a server id lands everyone together, so this
needs a real published test with at least 2 accounts. The outbound trip has only been recorded for
one player (`docs/places.md`), so `RP-29` starts by checking that trip with two.

**`RP-30` Play again together.** `REINTENTAR RUN` exists, but one player pressing it restarts the run
for everybody. In a group it becomes a choice:

```
        FORTALEZA PURGADA
   ...stats and Cenizas earned...

   Ana    lista
   Leo    eligiendo...
   Sam    vuelve al Lobby

   [ OTRA VEZ JUNTOS ]   0:24
   [ VOLVER AL LOBBY ]
```

- 30 seconds to choose (`REPLAY_VOTE_SECONDS`); it ends early once everyone has chosen.
- Those who chose to play again start a new run in the same server, same difficulty, scaled to how
  many stayed. Everyone else, including anyone who did not answer, returns together.
- Pressing *Volver al Lobby* a second time leaves at once, alone.
- Playing solo, both buttons act immediately.

**`RP-31` Group result (call).** Each player gets one title for what they did best (most revives, most
parries, best style, most damage, and so on). Everybody gets one, it is never a ranking from best to
worst, and it pays nothing.

There is no extra "played with friends" bonus: a group of 4 already earns about 2,070 each for a
clear against 1,560 solo.

## Stage C: reasons to return (all of it is a call)

**`RP-26` First 3 abilities.** The cheapest of the nine in `plans/gdd/unlocks.md`: Lanza de Luz (500),
Sello de Escarcha (500) and Guadaña de Peste (600), with the effects written there. Approving this
document approves these three.

**`RP-32` Feats (*Hazañas*).** 12 one-time goals, shown in a tab of the tree stand. Each pays 50–300
Cenizas once, about 1,500 in total. At least half are done with others (revive a friend, win as a
group of 4, beat a boss with nobody downed). The four biggest also give a Roblox
badge. The list of 12 is written into the GDD and reviewed there before any is built.

**`RP-33` Containment protocols and weekly trial.** Protocols are optional handicaps for the group,
already proposed in `plans/research/referencias-hack-and-slash.md`. They unlock after a player's
first full clear, the leader turns them on in the party panel, and every member must have them
unlocked. They sit on top of the four difficulties and do not replace them. No protocol adds a
mechanic that the game has not taught. The six for v1, with numbers to tune by playing:

| Protocol | What changes | Cenizas |
|---|---|---|
| Horda | 25% more enemies per wave, still at most `MAX_ACTIVE_ENEMIES` at once | +10% |
| Acero | One more elite per wave, from floor 1 | +10% |
| Prisa | Enemies move 15% faster | +10% |
| Sangre Cara | Enemies deal 25% more damage | +10% |
| Sequía | Healing drops restore half | +5% |
| Lazo Frágil | Reviving a friend takes 3 seconds longer | +5% |

The weekly trial is a fixed pair of protocols, the same for everyone, chosen from the UTC week
number. It needs no unlock and counts on Normal or harder. Its two protocols pay their usual bonus.
The first time each week that a player clears floor 3 in it, they also earn 300 Cenizas. Missing a
week costs nothing.

## Stage D: simple Robux

| Product | Effect | Starting price |
|---|---|---|
| Group revive | Revives the whole party | 10 (agreed) |
| Blessing of the Edge | Party +20% damage, one run | 15 **(call)** |
| Blessing of the Bulwark | Party +25 max health, one run | 15 **(call)** |
| Blessing of the Wind | Party +12% speed, one run | 15 **(call)** |
| Blessing of Fortune | Party +50% Cenizas, one run | 25 **(call)** |
| Ash Boost, 60 minutes | Buyer +100% Cenizas | 49 **(call)** |

The three combat blessings equal exactly one Común card. All are developer products. Ids live in
`Config.ENV_IDS`; the price shown is read from Roblox, never written in the code (this replaces
`WIPE_REVIVE_ROBUX` on the revive screen), because prices can vary by region.

**`RP-34` Purchases.** One server feature handles receipts in **both** places: Roblox can deliver an
unfinished purchase in any server of the experience, and without a handler it counts as delivered. A
purchase is confirmed only after the profile holding it, and its purchase id, is saved. The same
purchase id is never granted twice. A `ROBUX_PRODUCTS` flag hides every offer; receipts are still
processed while it is off. A product whose id is `0` is not shown.

**`RP-35` Group revive.** Any member can pay, and one payment revives everybody. It stays unlimited at
a price that never rises, as agreed. Added here **(call)**:

- The 20-second countdown pauses while a member's purchase window is open, for 30 seconds at most.
- Everyone returns at full health with 3 seconds of invulnerability; enemies keep their health.
- A payment that arrives too late, or a second one for the same wipe, becomes a saved group revive.
  The buyer can use it free on a later wipe.

**`RP-36` Group blessings.**

- A party has two slots per run: one combat blessing and one Fortune. Any member can fill a slot
  with a charge they own; a filled slot refuses a second one, which stays unspent.
- Blessings are armed in the Lobby, or on the result screen before playing again. The armed choice is
  read from the owner's saved profile, not from teleport data. If two members armed the same slot,
  the leader's counts, then the oldest member's.
- The charge is spent when the first room is cleared. A failed trip, a crash or an early exit before
  that costs nothing. If the owner leaves before that point the blessing ends and is not charged.
- The HUD and the result screen say who brought it: "Bendición del Filo, de Ana".

**`RP-37` Personal boost.** The clock starts on purchase and buying again adds 60 minutes. A run that
starts with the boost active keeps it until it ends, however long it takes. It keeps counting while
the player is offline, and the screen says so before buying.

**`RP-38` Where it is sold.** A third tab, `BENDICIONES`, in the party panel at the elevator, with the
charges owned, the two slots and the boost clock. The two shops stay closed. Nothing is offered
during combat, on joining, or as a popup; the only offer inside a run is the group revive.

## Stage E: release checks

Unchanged from the roadmap except:

- `RP-21` becomes `docs/monetization.md`: how purchases are delivered, refused and recovered.
- `RP-24` analytics answers these questions: where do players leave (Lobby, party, floor, boss)? Do
  groups play a second run together? Which cards are skipped? How are Cenizas earned and spent? Which
  products are bought, and do buyers' teammates keep playing? Events are only sent from published
  games, so they can only be checked there.
- `RP-20` staging also covers: party returns together, replay vote, every product bought once, and a
  purchase interrupted by leaving.
- `ROBUX_PRODUCTS` stays off in production until `RP-20` passes. `LOBBY_SHOPS` stays off there for all
  of Phase 3. Production needs its own two
  places and product ids, which do not exist yet.

## Phase 4: shops and reach (listed, not designed)

Cosmetics and the two shops; items to buy and take into runs; invites from outside the Lobby server,
with the friend landing in the party. Carry-in items will need a decision about Pillar 1, which today
forbids depending on equipment brought from outside.

## What this reverses in the current documents

Updated in the same change that approves this design:

| Today | Becomes |
|---|---|
| Cenizas packs for Robux (`progression.md`, `scope.md`) | Never sold |
| Each player is alone in the Lobby (`systems.md`, `technical.md`, `content.md`, `docs/hub-and-party.md`) | Everyone is visible |
| A lost run sends the group to the Lobby (`systems.md`, `loop.md`) | The group chooses: again, or back together |
| Phase 3 has no monetization (`roadmap.md`: goal, exit gate, `RP-20`, `RP-21`) | It has the products in stage D |
| `RP-01` to `RP-26` | `RP-01` to `RP-38`, plus a Phase 4 list |

## Left to the builder

Profile library or own code, module boundaries, remote names, retry counts, analytics event names,
exact layouts (following `docs/ui-design-system.md`), and the wording of feats and titles in Spanish.
