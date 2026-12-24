# Tree Stand and Unlocks Screen (RP-25, RP-08) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A player walks to a stand on the Lobby's east wall, sees what their Cenizas can buy, and buys it.

**Architecture:** The screen reads what the player owns from the replicated attributes and asks `Progression.refusal` what each item's state is, so it can never disagree with the server about a price or a requirement. Its Charm store holds only what is on screen (tab, branch, selection, the purchase in flight). The stand is Studio-owned, like the merchant's; `HubZones` opens and closes the screen.

**Tech Stack:** Luau `--!strict`, React + Charm, Roblox Studio.

**Spec:** `plans/gdd/unlocks.md` (El puesto del árbol, catálogo), `plans/gdd/ui.md` (Árbol de progresión permanente), `docs/ui-design-system.md` (Window, Tabs, Row, Tree node, Station, Interaction), roadmap `RP-25`, `RP-08`.

## Global Constraints

- Three tabs now: **ÁRBOL**, **HABILIDADES**, **VENTAJAS**. **HAZAÑAS** arrives with `RP-32`; the tab bar must take a fourth without a redesign.
- The tree shows **one branch at a time**, with a selector for the 6. The Cenizas balance is always visible.
- Node states: owned `VITAL` ring; affordable `HAZARD` ring with a slow pulse; available but poor `BRONZE` ring, cost in `STRIKE`; locked `IRON_DARK` ring, `MUTED` emblem. Never colour alone: each state also has a word or a mark. Connectors at right angles, `BRONZE` when both ends are owned, else `IRON_DARK`.
- **Select, then act.** A press on an item only selects it. The primary button buys, and carries the price: `COMPRAR · 120`.
- **A refusal says why** next to the disabled button.
- Player-facing text in Spanish, upper case on titles, tabs and buttons, names and effects from `Config` only. Amounts through `Progression.formatAmount`.
- Window at most 1040×600 on wide; on a phone it fills the safe area. No text under 12 units (14 on compact), no touch target under 60 units on touch. Scroll panels set `Active = true`. The panel sets `Active = true`.
- `displayOrder = 49`, like the merchant's window. Never mirror a replicated attribute in the store. Hooks only in the root component, in fixed order, never in a loop.
- No cross-feature requires; `places/Lobby.luau` wires. Files under ~1,000 lines, functions under ~100 except the hook-bound root.
- The catalogue is `Config.TREE_NODES`, `TREE_BRANCHES`, `ABILITY_UNLOCKS`, `RUN_PERKS`, `FREE_ABILITIES`: the screen has no list of its own, so `RP-26`'s abilities appear by themselves.

## Review Focus

- Without a ready profile (`ProfileStatus` not `ready`, `Currency` absent): the screen opens, says the progress has not loaded, and buys nothing; the balance is not shown as 0.
- A press on buy whose answer never comes (refused by the server, or lost): the button leaves its busy state and says it did not go through.
- Buying twice fast, or changing the selection while a purchase is in flight: one purchase, and the button of another item does not show it as its own.
- Walking away, or dying, with the screen open: it closes and gamepad focus is released.
- An owned id the catalogue no longer has: ignored, no error.

---

### Task 1: The store and the screen (`RP-08`)

**Files:**
- Modify: `src/shared/features/progression/Progression.luau`
- Create: `src/client/features/progression/stores/ProgressionStore.luau`
- Create: `src/client/features/progression/ui/SkillTree.luau` (root, with every hook), plus hook-free siblings: `TreePane.luau`, `ListPane.luau`, `DetailPane.luau` (split further if one grows)

**Interfaces — produces:**
- `Progression.profileFrom(currency: any, nodes: any, abilities: any, perks: any): Profile` from the four attributes; anything missing counts as nothing owned.
- `Progression.missing(kind: PurchaseKind, id: string, profile: Profile): { string }`: titles of what would open a locked item, any one of them.
- `ProgressionStore`: atoms `open: boolean`, `tab: "tree" | "ability" | "perk"`, `branch: string` (a `TREE_BRANCHES` id), `selected: string?`, `pending: { kind, id, at }?`, `failed: string?` (id whose purchase did not go through); `setOpen(bool)` (closing clears selection, pending and failed), `selectTab`, `stepTab(delta)` (wraps), `selectBranch`, `select(id)`, `beginPurchase(kind, id, now): boolean` (false while one is in flight), `settle(owned: (kind, id) -> boolean, now)` (clears `pending` when owned; after `PURCHASE_TIMEOUT_SECONDS = 4` clears it and sets `failed`), `reset()`, `selfTest()`.
- `SkillTree.start({ onDismiss: () -> () })`.

- [ ] **Step 1:** self tests in `Progression.luau`: `profileFrom(nil, nil, nil, nil)` equals `emptyProfile()`; `profileFrom(140, "vitality_1", "taunt", "")` refuses `vitality_1` as `owned`, allows `vitality_2`, refuses `vitality_a1` as `locked`; `missing("node", "vitality_top", empty)` gives the titles of `a2` and `b2`; `missing("perk", "reroll_2", empty)` gives `Mano del Destino I`. Run `make test ONLY=shared`: fails, then implement.
- [ ] **Step 2:** `ProgressionStore.selfTest`: opens and closes; closing clears selection and pending; tabs wrap both ways; selecting a tab or a branch clears the selection; a second `beginPurchase` in flight is refused; `settle` clears it once owned and sets no `failed`; at 3.9 s it is still pending, at 4 s it is not and `failed` is its id; selecting another item clears `failed`. Run `make test ONLY=ui`.
- [ ] **Step 3:** the screen. Header: title `ÁRBOL DE CENIZAS`, balance (`Progression.formatAmount` + `CENIZAS`), close. Tab bar. Two panes side by side when the panel is at least 760 units wide, stacked otherwise. Tree pane: branch selector (six, each with how many of its 7 nodes are owned), then the branch drawn left to right (1, 2, the A path above the B path, top). List pane (abilities, perks): rows with emblem, name, one effect line, and price or state; the 3 free abilities are listed first as `LIBRE`. Detail pane: name, effect, state or what it requires (`Requiere Corazón de Piedra o Cáliz Rebosante`), price against balance (`Te faltan 40 Cenizas`), primary button: `COMPRAR · 120`, `COMPRANDO…` while pending, disabled with the reason, or `ADQUIRIDO`. Nothing selected: one line inviting to choose.
- [ ] **Step 4:** input: gamepad `L1`/`R1` step tabs and `B` closes, bound only while open and passed through otherwise; focus goes to the first item when the screen opens or changes tab with a gamepad, and is released on close.
- [ ] **Step 5:** `make check`, stage the files.

### Task 2: The stand (`RP-25`) and the wiring

**Files:**
- Studio: `ComplexHub.LobbyTreeZone`, pulled into `places/lobby/Workspace/World/ComplexHub.rbxm`
- Modify: `src/client/features/hub/HubZones.luau`, `src/client/places/Lobby.luau`

**Interfaces — consumes:** `ProgressionStore.setOpen`, `SkillTree.start` from Task 1. **Produces:** `HubZones.dismissTree()`, callbacks `onEnterTree`, `onLeaveTree`.

- [ ] **Step 1:** `HubZones`: the elevator and the shop are the same code twice; one `watchZone` for the three, then the tree. The tree stand is not behind `LOBBY_SHOPS`.
- [ ] **Step 2:** the stand: the merchant's frame turned 90° about the room's centre, so they mirror each other, with an altar and a bronze tree of six lit branches in place of the counter and the chest. `Trigger` with a `TreePrompt` (`Examinar el Árbol` / `Árbol de Cenizas`).
- [ ] **Step 3:** wire `Lobby.luau`; opening one screen closes the others.

### Task 3: Studio check and docs (controller)

- [ ] **Step 1:** Studio, one player: walk in, walk away, prompt, dismiss and re-enter; buy a node, an ability and a perk with the mouse; every state of a node; no profile; sizes 1280×720, 1920×1080, 667×375, 844×390, 390×844, 1024×768: no overlap, no cut text, no text under the floor; gamepad keys as far as Studio can send them; the merchant and the elevator still work.
- [ ] **Step 2:** `docs/progression.md` (the screen, the store), `docs/hub-and-party.md` (the stand, `watchZone`), `docs/README.md` if needed, `plans/gdd/unlocks.md` (look of the stand), `plans/gdd/ui.md`, roadmap `RP-25`/`RP-08` to `[~]`.
- [ ] **Step 3:** `make check`, commit, final whole-branch review.
