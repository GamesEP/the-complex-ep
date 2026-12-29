# Verifying a change

Two halves, and knowing which half a thing belongs in is most of the skill.

`make test` runs everything that can be checked without Studio, in under a second. It cannot
touch an instance, step physics, or render a frame — so the other half is running the game, and
that half has its own traps.

---

## The offline suites

```
make test              # everything
make test ONLY=ui      # one suite
make test-list         # what suites exist — asked of the runner, so it cannot go stale
make check             # suites, style, models, kits, Run content list, globals, type ratchet, symbol audit, a build of both places. What CI runs.
make audit             # cross-feature require isolation, Context writes/reads, Attr lifecycle (or QUERY=...)
make models-check      # every generator-owned .rbxmx is byte-identical to what its generator writes
make kits-check        # every Blender kit .rbxmx matches its lock file and has its pivot at the origin
make run-content-check # the Lobby's preload list still matches the Run's models and maps
make types             # no file has more type errors than scripts/type-baseline.json allows
make studio-probe      # automated Studio MCP Play-mode combat feel & telemetry probes (needs open Studio)
```

`scripts/run-tests.luau` is one entry point rather than one script per check, so CI, the publish
workflow and `make test` all call the same command and a new suite reaches all three by being
added to `SUITES`.

| Suite | What it does |
|---|---|
| `syntax` | Compiles every `.luau` under `src/` and `scripts/` |
| `shared` | Runs `selfTest` on every pure module under `shared/features/` |
| `core` | Runs `selfTest` on every pure module in `shared/core/` (including `Net/Contract`), and checks the Studio start-up walk's skip list (below) |
| `server-core` | Runs `selfTest` on every module under `server/core/` that defines one — today `Net/RateLimiter` |
| `layout` | `ScreenMetrics.selfTest` — the scale thresholds |
| `ui` | Runs `selfTest` on every store under `client/features/*/stores/` |
| `text` | Both string tables have the same keys and arguments, every id in `Config` has its texts, every key is read, and nothing in `src/` writes a sentence outside them. See [localization.md](localization.md#what-the-suite-checks) |
| `pull` | `scripts/pull.luau` with real Rojo on a small copy: every kind of Studio edit comes back or is listed, and a pull that fails changes nothing. See [places.md](places.md#the-loop) |
| `attributes` | Every attribute name in `src/` comes from `shared/core/Attr`: no string literal in an attribute call or name list, no `Attr.<Group>.<Name>` the registry lacks, no unregistered name held in Config. See [net-contract.md](net-contract.md#attribute-names-come-from-the-registry) |
| `symmetry` | Confirms client (`CombatInput/*`) and server (`CombatService/*`) combat gates call the shared `CombatState.canPerformAction` and `CombatState.blockCooldown` helpers instead of duplicating action guards |
| `combat-sim` | Deterministic 60 Hz frame-by-frame harness (`scripts/lib/combat-sim-harness.luau`) driving the real `CombatInput/*` + `PlayerAnimator` across 6 scenarios (3-hit buffered combo, dodge offset, wall-guard rebound, hitstop clock sync, landing-vs-block Layer 1.5/2 arbitration, CC teardown) with `0` locomotion leaks, `velCount <= 1`, and `0` pose conflicts |

Four of those discover their subjects by walking the tree. A new shared rule, a new piece of
core vocabulary or a new store is tested by existing, with nothing to register.

`core` loads **every top-level file, and inside a folder only a module that defines a
`selfTest`**. That boundary is the point rather than an accident: the folders are where the parts
that reach for a service live. `Net/Remotes` creates a RemoteEvent at require time and cannot load
offline at all, so it carries no `selfTest`; `Net/Contract` is pure and does. Writing a
`selfTest` in a `core/` subfolder is the module saying it has nothing to stub.

`server-core` exists for the one kind of rule that cannot move to `shared/`: a decision whose
state only the server holds. The rate limiter is the case — its per-player buckets mean nothing
on a client, and it is the defence every remote depends on. It takes the same boundary as a
`core` folder (only a module that defines a `selfTest` is loaded), gets `Players` with an inert
`PlayerRemoving` and nothing else, and a module that needs more than that does not belong there.
A time-dependent rule like this one takes its clock as a seam — an upvalue defaulting to
`os.clock`, swapped by its own `selfTest` and restored after — rather than waiting a second.

### The sandbox

`scripts/lib/sandbox.luau` hands a Lune chunk everything a Roblox module takes for granted:
`luau.load` starts from an empty environment, so the standard library, the Roblox datatypes and
stubs for `game`/`workspace`/`require` are all supplied explicitly.

The datatypes are the real ones from `@lune/roblox`, so a CFrame computed offline is the CFrame a
server would compute. What is *not* real is anything with runtime behaviour: no signals fire, no
instance replicates, no service answers.

**`Sandbox.service` is an object that errors on any access, naming the member that reached for
it.** That is the enforcement behind the rule below — a module that grows a service dependency
fails here with the line that did it, rather than quietly testing something else.

Charm is loaded with `strict` and `frozen` turned on deliberately (they default to `isStudio()`,
and there is no `game` offline). They catch a yielding effect and an in-place mutation of a table
inside an atom — the two failures hardest to reproduce by pressing Play, and microseconds to
catch here.

### The rule for adding a suite

**If it needs a service, it does not belong here.** That is the same rule as writing a `selfTest`
at all, and it is worth taking seriously rather than working around: a test that stubs enough to
run is a test of the stubs.

What that means in practice is *extract the decision*. A rule that is `(inputs) -> outcome` with
no service in the middle can be a shared module with a `selfTest`. **Nothing under
`src/server/features/` is loaded by any suite**, so a pure decision written inside a service is
untested however simple it is: move it to the feature's `shared/features/<feature>/` module and
have the service call it with the live values. `travel/TravelPlan` (whether there is anywhere to
teleport to, and what arriving teleport data may be trusted for) and `telemetry/ClientReport` (what the server accepts from a client's fault
batch) are that move. Read a flag from Config in the caller and pass it in, so the rule stays a
function of its arguments and the test can try both values. The candidates worth the effort:

- **Orderings.** "A message arrived about an object that has already been replaced." "An effect
  fired before its screen mounted." These need two clients and a stopwatch to reproduce by hand
  and are three lines of assertion offline.
- **Thresholds.** A layout breakpoint is cheap to assert and expensive to see on a device.
- **Branch order.** Which of two "this is over" conditions wins when both apply — nothing else
  pins that, and getting it wrong is a rare, confusing, correct-looking bug.
- **Nonsense inputs.** The two values a remote can produce that should never reach a function.
  Neither should happen, both are one typo away.

Pure modules also run their own `selfTest` on start in Studio, which is the moment somebody is
about to find out they broke it. No place's wiring module lists them: `shared/core/SelfTests`
walks `Shared` by the offline runner's rules — every module under `features/`; under `core/`,
every module directly in it and every module in a Folder (Net) except those named in
`SelfTests.SKIP` — in full-name order, and errors on the first failure, naming the module. A
running game cannot read source, so `SKIP` stands in for the offline "only if it defines a
`selfTest`": it names `Net/Remotes`, which creates RemoteEvents at require time, and the `core`
suite fails if any other module that walk would require cannot load without a service, or if a
`SKIP` entry names nothing. The server-only `server-core` selfTests are offline only.

---

## `make models-check`

Every generator-owned `.rbxmx` under `assets/models/` is generated by a Lune script (the
Blender-authored rigs are checked only for being intact, and the arena maps and Lobby room are not
here at all — they are Studio-owned under `places/`, see [places.md](places.md)), so the tracked
file and its generator can drift: a generator edited without `make models`, or a model edited by hand or in
Studio. `make models-check` (`scripts/build-models.luau --check`) regenerates everything into a
scratch directory under `temp/` and fails on any byte that differs, any model generated but not
tracked, and any tracked model nothing generates. The fix is always the generator, then
`make models` — the models are generator-owned; see [assets/README.md](../assets/README.md).

---

## `make kits-check`

Every Blender kit asset in `assets/kits/` matches the hash its lock file recorded, is a single
Model with a `PrimaryPart` and its pivot at the origin, and names its kit and version. Offline,
no Blender. A failure means a kit `.rbxmx` was edited by hand, or `make kits` was interrupted.
See [kits.md](kits.md#checks).

---

## `make run-content-check`

`src/shared/core/Assets/RunContent.json` lists every mesh and texture id in the Run's models and
maps, so the Lobby can warm them while a party forms ([places.md](places.md#what-makes-the-trip-short)).
It is a sorted list built from tracked files (`scripts/build-run-content.luau`), so a model or a
Studio-edited map that adds a mesh makes the checked-in list stale. `make run-content-check`
fails on that, `make run-content` rewrites it, and `make pull` reruns it for you.

---

## `make globals`

**The one gate that reads names rather than shapes**, and the one class of error nothing else
catches.

The syntax pass compiles, so it does not resolve `require`s and knows none of Roblox's globals.
`rojo build` packs source without reading it at all. So a require through a name nobody bound —
`require(Shared.features.…)` in a module that never declared `Shared` — builds clean, passes
every suite, and then throws on the first frame of a real server, taking that whole realm's
bootstrap with it.

`make globals` runs `luau-lsp analyze` and fails on `Unknown global` alone. It is deliberately
narrower than `make analyze`, which cannot gate: a growing codebase accumulates type findings
nobody intends to fix, and the moment a gate fails for something nobody will fix, it stops being
run. An undefined global is never one of those.

It also catches the subtler half of the same class: **a `local` read a few lines above its own
declaration is the global of that name**, so it is silently `nil` rather than an error. That is
how a feature ends up sitting behind a condition that can never be true.

Needs `make lsp-defs` once per machine.

## `make types`

`make analyze` cannot gate, because the codebase carries type errors nobody is fixing today. `make
types` (`scripts/check-types.luau`) is the part of it that can: it runs the same `luau-lsp
analyze`, counts `TypeError`s per file, and fails when a file has more than
`scripts/type-baseline.json` records for it, or when a file missing from the baseline has any.
Lints such as `DeprecatedApi` are not counted.

A file's count is its distinct error *sites* (line, column, message). `luau-lsp` repeats a site
once per context it type-checked the file in, and how many contexts that is depends on the order
the filesystem lists `src` — so adding or deleting an unrelated file moved the raw count of files
nobody touched. Counting raw repeats made the ratchet fail on changes that added no error.

The count may only go down. A change that fixes errors lowers the baseline in the same change,
with `lune run scripts/check-types.luau --update`, which refuses to raise any number. A file that
reaches zero gets `--!strict`, so it cannot drift back unnoticed. `--rebaseline` writes the current
counts unconditionally; it exists for a `luau-lsp` bump in `rokit.toml`, and the baseline's diff is
then the review.

Needs `make lsp-defs` once per machine.

## `make audit`

`scripts/audit-luau.luau` pairs a line/column Luau lexer (`scripts/lib/luau-lexer.luau`) with
`luau-lsp require-graph` (`scripts/lib/symbol-graph.luau`) to enforce architectural invariants that
`luau-lsp` reference lookups alone miss (notably LHS writes like `ctx.activeAction = ...` and 1-hop
local alias mutations):

- `make audit` (`--check`, part of `make check`): verifies `0` cross-feature `require` edges across
  `src/client/features/*` and `src/server/features/*` (respecting the documented
  `HitboxVisualizer -> shared/features/enemies/EnemySpecs` exception), checks that every field in
  `CombatInput/Context.luau` is both read and written, and traces `Attr.<Group>.<Key>` lifecycle
  (`WRITE`/`READ`/`LISTEN`/`DATA`), failing on an attribute that is written and never read. One
  that only a script outside `src/` reads goes in `WRITE_ONLY_ALLOWED`, with that script's name.
- `make audit QUERY=ctx.activeAction` or `make audit QUERY=Attr.Player.OverDriveCharging`: prints
  every writer, sub-field mutator, reader, and listener with file, line, and enclosing function.

## `make smoke-teleport`

Not part of `make check`: it needs a published develop universe and a real client. It is the one
check that exercises the Lobby -> Run -> Lobby teleport, which Studio cannot. See
[places.md](places.md#the-smoke-test); the rule it triggers through,
`shared/features/travel/SmokePlan`, *is* offline (`make test ONLY=shared`) and asserts that
production refuses it. The Studio-edit guard's rule has its own check:
`node scripts/place-version.mjs --self-test`, and so has the choice of place id in `make upload`:
`node scripts/upload-place.mjs --self-test` (not in `make check`, which has no Node step).

## `make studio-probe`

`scripts/studio-probes.mjs` + `scripts/lib/studio-mcp-client.mjs` automate 6 Play-mode combat feel
and frame-budget probes against a running Roblox Studio session (`run.rbxl`, built by `make
place` and synced by `make serve`), enforcing the Edit-DataModel sync protocol (`start_stop_play(false)` -> `script_grep` ->
`start_stop_play(true)`), testing both real `HazardArc` GUI clicks and frame-exact
`LocalPlayer.StudioProbeDriver` (`BindableEvent`, mounted only in Studio) sequences, and restoring
Studio to Edit mode when done. Pass `ARGS="--only combo"` to run a single probe.

`make studio TOOL=<tool> ARGS='<json>'` calls any single Studio MCP tool through the same client,
for example `TOOL=execute_luau ARGS='{"datamodel_type":"Edit","code":"return 1"}'`, or
`TOOL=tools` to list them. An agent whose own Studio MCP connection fails can use it too.

### When the Studio MCP will not connect

Every agent starts the server through `scripts/studio-mcp.mjs`, which passes messages through
`scripts/lib/studio-mcp-bridge.mjs`. The bridge changes two things, each for a fault in Roblox's
`StudioMCP.exe`:

- **"Server's protocol version is not supported: 2026-07-28".** Newer clients send a
  `server/discover` probe first and fall back to `initialize` if it is not answered in time, which a
  cold Wine start is slow enough to cause. Once the server has seen the probe it answers
  `initialize` with 2026-07-28 whatever was asked for, and the client gives up. The bridge refuses
  the probe itself, so the server only ever sees `initialize`.
- **"Request timed out" with Studio closed.** The server holds `tools/list` for 10 s when no Studio
  is open; clients wait 5 to 10 s. The bridge answers with an empty list after 4 s and sends
  `tools/list_changed` if tools arrive later.

So **connected with no tools means the server cannot see a Studio**. Either no place is open, or the
server is switched off in Studio, which is the default on a new machine: the status bar at the bottom
right says "MCP off". Click it and turn on **Enable Studio as MCP server**. It is saved per machine,
and agents already connected pick the tools up without a restart.

`node scripts/studio-mcp.mjs --self-test` checks those rules without Studio (not in `make check`,
which has no Node step).

---

## In Studio

Everything above is a small fraction of what can break. Anything touching an instance, physics,
replication, or a frame is verified by running the game.

### The sync trap, in this exact order

1. Edit files.
2. `start_stop_play(false)` — stop any running session.
3. **Confirm the Edit datamodel actually has the change**: `script_grep`, or read `.Source` on
   the synced script with `datamodel_type: "Edit"`.
4. `start_stop_play(true)`.

Rojo syncs into the Edit datamodel, and pressing Play clones it at that instant. Starting Play
right after an edit routinely runs the *previous* version, and the resulting "the fix did
nothing" wastes a whole debugging cycle. Skipping step 3 is the most reliable way to lose an hour
in this repo.

### The MCP Luau VM is separate from the game's

`require` there returns a fresh copy of a module, so reading module state — a cached table, or
`CombatInput/Status.isInputGated()` — tells you nothing about the running game.

**It also caches across calls.** Require a module, edit it, let Rojo sync, require it again in a
later call, and you still get the *first* table, with none of your new fields — so anything
reading them fails on nil. `.Source` on the synced ModuleScript is current even when the required
table is not, which is how you tell a sync problem from a cache one.

Verify through instances and physics instead: part positions, velocities, attributes, pixel
buffers. To check a computed value, do the arithmetic inline from live instances rather than
requiring the module that holds it.

### Synthetic input does not reach `UserInputService`

Keyboard events and 3D-view mouse clicks driven over the MCP produce zero
`InputBegan`/`JumpRequest`, so keybinds and drags cannot be tested end to end. GUI button clicks
by `instance_path` *do* work, because they run in the game's VM. For everything else, call the
same code path directly — build the ray, fire the remote — and check the effect.

### Measure, don't eyeball

A screenshot proves very little on its own. Read the numbers — part positions, attribute values,
`AbsoluteSize`, pixel buffers — and report counts and coordinates. And watch which channel you
sample: a red mark leaves the red channel at 255, so checking red finds nothing.

### Pin anything that respawns

A round loop that respawns on a timer blanks state mid-test. Pin it from the **Server**
datamodel — a client-side attribute write does not replicate.

---

## `[ERROR rojo] description() is deprecated; use Display`

Means inotify is exhausted, not that anything is wrong with the project. Rojo builds a
watcher-backed VFS before it reads a single file, and when the kernel refuses another inotify
instance the real error is swallowed by that deprecation message. `make check` fails, `-vvv` adds
nothing, and the last line is `Constructing in-memory filesystem`.

```bash
find /proc/*/fd -lname anon_inode:inotify 2>/dev/null | wc -l
```

against `/proc/sys/fs/inotify/max_user_instances`. One orphaned language server can hold half of
them — kill the stale ones instead of debugging the build.
