# Contributing

## The one thing to understand first

**The repository is the game. A `.rbxl` file is a build output.**

For **code**, Studio is a viewer and a physics sandbox attached to the repo. Rojo syncs files
from disk *into* Studio, one direction, continuously. Nothing you type into Studio's script editor
reaches the repo.

The **world** is the exception, and it travels the other way. The game is two places, the Lobby
and the Run, and what a place keeps under a service — the Lobby room, the arena maps, lighting —
is authored in Studio and lives in `places/<place>/`. You edit it in Studio, save, and
`make pull` brings it back into those files. [docs/places.md](docs/places.md) is the full
account of who owns what.

Two consequences worth having in muscle memory:

- `lobby.rbxl` and `run.rbxl` are disposable *only when nothing in them is unpulled*. `make place`
  replaces the file, so pull first if you built the world in it.
- If a change to code did not come from a file, it is not a change.

## Before the first line of code

Check the design document in [`plans/gdd/`](plans/gdd/) first. [`plans/gdd/README.md`](plans/gdd/README.md)
explains the format: decisions rather than aspirations, every number naming its `Config` key,
every system naming its feature folder, and open questions marked rather than guessed.

If a feature is not yet specified in the GDD, update the design first — the `design-doc` skill
interviews you and writes down your decisions, flagging anything left open.

## First-time setup

```bash
make setup      # installs the toolchain pinned in rokit.toml, then the Wally packages
make plugin     # Linux/Vinegar. On Windows or macOS: make plugin-win
make lsp-defs   # once per machine — the Roblox type definitions luau-lsp needs
```

`make setup` will tell you how to install [rokit](https://github.com/rojo-rbx/rokit) if you do
not have it. Everything else — rojo, lune, luau-lsp, stylua, wally — is pinned in `rokit.toml`
and installed by that one command, so your versions match CI's exactly.

### Why there are two plugin targets

`rojo plugin install` writes into Studio's plugin folder, which it finds through the platform's
standard location. Under Linux that folder is inside a Wine prefix, and rojo does not know to
look there, so `scripts/install-plugin.sh` puts the same `.rbxm` in the right place for a
Vinegar install. Both install the same plugin from the same pinned rojo version.

## Daily loop

```bash
make dev PLACE=run      # build run.rbxl, then serve the code into it (PLACE=lobby for the Lobby)
```

Open the built file in Studio, connect the plugin to `localhost:34872`, and leave `make dev`
running. Edit code files; they appear in Studio within a frame. The world does not sync from
disk: edit it in Studio, stop Play, save, and bring it back:

```bash
make pull-dry PLACE=run     # what a pull would write
make pull PLACE=run         # write it, then review: git status --short places/run
```

`PLACE` defaults to `run`; `make places` builds both files. The maps live in the Run place under
`Workspace.Maps`, so they are visible and editable in Edit mode with no preview step.

**Linux / Vinegar:** Studio only sees its own data directory, so set `PLACE_DIR` once and `make
place` / `make pull` write and read there:

```bash
export PLACE_DIR=$HOME/.var/app/org.vinegarhq.Vinegar/data/the-complex
```

Before you push:

```bash
make check      # the offline suites, style, models, the globals gate, the type ratchet, a build
```

That is exactly what CI runs. `make style` formats; `make style-check` reports without writing.

### Testing while you iterate

```bash
make test-list          # what suites exist
make test ONLY=ui       # just one
```

`make test` never needs Studio and takes under a second. It is the right thing to run on every
save. It cannot tell you whether the game *feels* right, and it cannot touch an instance — see
[docs/testing.md](docs/testing.md) for what does and does not belong in it, and for the
Studio verification steps that catch the rest.

## Branches and places

| Branch | Publishes to | Meaning |
|---|---|---|
| `develop` | nothing (active work branch) | day-to-day development; where agents and contributors work. CI builds and tests every push |
| feature branches | nothing | CI builds and tests their pull requests |
| `staging` | the develop experience | what is being tested in Roblox |
| `main` | the production experience | what players are in |

Two experiences, each with two places (the Lobby and the Run, [docs/places.md](docs/places.md)),
because a universe is the only thing Roblox isolates DataStores, passes and
badges by — there is no staging slot. **[docs/environments.md](docs/environments.md)** is why
that is the shape, how a universe is registered, how to tell which build is live, and how the
feature flags work.

Publishing is automatic on push, through `.github/workflows/publish.yml`. Its header lists the
per-environment secrets and vars to set. The develop universe has both places and their ids in `Config.ENV_IDS`, and both have been
published by hand with `rojo upload`; production's Run place does not exist yet (its ids are `0`)
and the workflow itself has not published two places; `make upload PLACE=…` publishes one place by hand. A publish from `main` also tags the commit
`release/<date>-<sha>`, which is the only durable record of what is live: rolling back means
publishing an older commit, and Roblox's own version history names no source. Assets are uploaded on the way to `staging` and the
resulting ids are committed back, so adding a sound is: drop the file in `assets/`, commit,
push. `main` only checks that no id is missing — merge up rather than publishing across.

Publishing by hand (`make upload PLACE=…`) exists for emergencies and waits 5 seconds before it fires.
It reads `ROBLOX_PLACE_ID` for the Lobby and `ROBLOX_RUN_PLACE_ID` for the Run, like the workflow.
`make publish-dev` publishes the Run then the Lobby to the develop universe the way CI does, for
when a change has to be on a real server now (the teleport smoke test needs one). Both refuse when
the live place was saved or published since this clone last pulled or published it — Studio edits
nobody pulled — unless `FORCE=1`; see [docs/places.md](docs/places.md#publishing-replaces-the-place).
CI does not take that guard: it publishes from git, and the repo is the authority there.

## Working on the world, not just code

Three kinds of thing, three authorities ([docs/places.md](docs/places.md)):

- **The world** — the Lobby room, the arena maps, lighting, anything under a service — is
  **Studio-owned**, in `places/<place>/`. Edit it in Studio, save, `make pull PLACE=…`, review the
  diff. Do not hand-edit files under `places/`: `make serve` never syncs them into a running
  Studio, and the next pull overwrites them. `make pull` leaves `src/` alone (git owns code);
  `make pull CODE=1` pulls a script that really was edited in Studio.
- **New 3D models** (enemies, props, effects, weapons) are tracked `.rbxmx` files under
  `assets/models/`, mounted at `ReplicatedStorage.Models` by `run.project.json` and cloned in
  code (`:Clone()`) — never built part-by-part at runtime. Generate them with Lune
  (`@lune/roblox`, `make models`) or author them in Blender; never hand-edit raw XML. Only use
  `.fbx` for highly complex objects when explicitly requested.
- **Props, map pieces and other static objects from Blender** are **kits**: a `.blend` under
  `blender/kits/`. Save it and run `make kits` (or leave `make kits-watch` running), and commit the
  `.blend` with `assets/kits/`. Place copies in a map from `ReplicatedStorage.Kits` in Studio. See
  [docs/kits.md](docs/kits.md).
- **Code-built geometry**, such as the Run's `WorldBuilder` clones of `Workspace.Maps`: do not
  edit the *clone* in Studio, because it is rebuilt on every server start and a move is wiped on
  Play. Edit the map it clones.

### Media

Drop the file in `assets/` and reference it by name:

```lua
local Assets = require(Shared.core.Assets)
sound.SoundId = `rbxassetid://{Assets.id("click.ogg")}`
```

`make sync-assets` uploads anything Roblox does not have and records the id (needs
`ROBLOX_API_KEY` with the `assets:write` scope); `make check-assets` reports without uploading.
A file nobody has uploaded yet answers `0`, which every caller should treat as "no media" — a
fresh clone is silent rather than broken.

### Do not use Team Create

Team Create edits a place, and the place is a build output. Anything two people do in one at the
same time is lost on the next `make place`, and a save is only worth anything once somebody
runs `make pull` on it. Collaborate through branches.

## Editor setup

The language server needs two things: the Roblox type definitions (`make lsp-defs`, once) and a
current `sourcemap.json`, which is how it resolves a `require` to a file. Regenerate it whenever
you add or rename a module:

```bash
make sourcemap          # once
make watch-sourcemap    # or keep it current
```

**Neovim** — `.nvim.lua` in the repo root wires up luau-lsp, stylua and the sourcemap refresh,
scoped to this project. Neovim reads it only with `vim.o.exrc = true`, and only after you trust
the file once.

**VS Code** — install the `luau-lsp` extension. `.luarc.json` already points it at the project
and turns on sourcemap autogeneration.

Formatting is StyLua, configured by `stylua.toml` at the repo root. StyLua searches upward from
the file it is formatting, so the repo's settings win over whatever is in your home directory —
which matters, because the common personal setup would rewrite every line on first save.
`make style` formats the tree, and `make style-check` (part of `make check`, and of CI) fails on
any file StyLua would change.

Run this once per clone so `git blame` skips the commits that only reformatted code and keeps
pointing at whoever last changed the logic:

```bash
git config blame.ignoreRevsFile .git-blame-ignore-revs
```

(GitHub's blame view reads `.git-blame-ignore-revs` on its own; this setting is for local git.)

## Documentation

Three places, and a fact belongs in exactly one:

| | |
|---|---|
| [`plans/gdd/`](plans/gdd/) | **What the game is.** Changed when the design changes. |
| [`docs/`](docs/) | **How a subsystem works.** Changed when the implementation changes. |
| A code comment | **Why this line is the way it is**, and what breaks if it changes. |

**A doc changes in the same commit as the feature it describes.** These are load-bearing —
agents read `docs/<subsystem>.md` before touching a subsystem, and so does anybody coming back
to one after a month. One stale file is enough for people to stop trusting all of them.

**Comments link to the docs rather than repeating them.** A thirty-line block above a module goes
unread at the moment it matters, drifts from the code beneath it, and cannot be linked to — so
the same paragraph gets written again in the next module that needs it. Keep the reason at the
line; put the argument in `docs/` and point at it.

The `doc-drift` skill audits all of this against the code: GDD numbers against `Config`, doc
paths against the tree, subsystems with no doc. Worth running before a release.

## Windows

Everything works, with two accommodations:

- **`.\make.ps1 <target>`** is a port of the Makefile with the same targets and the same
  `KEY=VALUE` overrides: `.\make.ps1 test ONLY=ui`, `.\make.ps1 serve PORT=34873`. The targets
  backed by shell scripts (`lsp-defs`, `sync-assets`, `logs`) run those same scripts through Git
  Bash, so there is one implementation and CI calls it directly.

  **A target added, renamed or changed in one belongs in the other in the same commit** — and so
  does a changed flag or default. They are two ports of one thing, and the drift is quiet: a
  Windows contributor runs `.\make.ps1 check`, gets a green run, and it means something weaker
  than CI's. `make.ps1` keeps its help table and its switch in step by construction, so adding a
  target there means adding both halves.
- **Line endings are LF everywhere**, enforced by `.gitattributes`. Without it StyLua rewrites
  the tree on your first save and the shell scripts fail in Git Bash with `bad interpreter:
  /bin/bash^M`. `.ps1` files are the one exception and check out CRLF.

`sync-assets` needs a working `python3` inside Git Bash — the Microsoft Store alias stub does
not count.

## Agents

Claude Code, Gemini (Gemini CLI / Antigravity), opencode, and `AGENTS.md`-compatible tools are
configured in the repo:

- `CLAUDE.md` is the single source of truth, loaded by Claude Code automatically. `GEMINI.md`
  points Gemini agents at `CLAUDE.md` (and imports it for Gemini CLI), `AGENTS.md` points
  opencode, Codex, Cursor, and other agents at the same file, and `opencode.json` also lists it
  under `instructions`. **One file, so agent instructions cannot drift.**
- Two MCP servers are configured here for every agent, so do not add them to your machine-wide agent
  config. Each tool reads its own file; change them together:

  | | |
  |---|---|
  | Claude Code, Copilot | `.mcp.json` |
  | opencode | `opencode.json` |
  | Antigravity | `.agents/mcp_config.json` |
  | Codex | `.codex/config.toml` (only once you trust the project) |
  | Cursor | `.cursor/mcp.json` |
  | Gemini CLI | `.gemini/settings.json` |

  - **RobloxStudio** starts through `scripts/studio-mcp.mjs`, which finds Studio on Windows and on
    Linux/Vinegar and works around two faults in Roblox's server
    ([docs/testing.md](docs/testing.md#when-the-studio-mcp-will-not-connect)).
  - **blender** is [mcp-for-blender](https://github.com/ahujasid/mcp-for-blender). It needs `uvx`
    ([uv](https://docs.astral.sh/uv/)) on `PATH` and the server's add-on running in an open Blender.
    Its tools run Python inside Blender, so no config here pre-allows them.
- `.claude/settings.json` pre-allows every Studio MCP tool (`mcp__RobloxStudio`) and the
  build, upload and read-only git commands, with no `ask` list, so a Studio verification
  loop runs without a prompt per call. `opencode.json` still carries the older split:
  read-only Studio tools allowed, `execute_luau` and `start_stop_play` ask first.
- Skills live in `.claude/skills/`, which `opencode.json` also lists under `skills.paths` — one
  copy, shared across tools. Two are included in the repo:

  | | |
  |---|---|
  | `design-doc` | Interviews you and writes `plans/gdd/` |
  | `doc-drift` | Checks `docs/` and `plans/gdd/` against the code |

  The 32 vendored `blender-*` skills ([EL4CTEO/blender-skills](https://github.com/EL4CTEO/blender-skills),
  start from `blender-core`) are also in `.claude/skills/`, and mirrored into `.agents/skills/`,
  the folder Antigravity and Codex read. Update both copies together; see
  `.claude/skills/README.md`.

If you change the structure rules, change `CLAUDE.md` in the same commit. It is the file
everything else — human and agent — is working from.

## Commands

`make` with no target lists everything. The ones worth knowing by heart:

| | |
|---|---|
| `make dev PLACE=lobby\|run` | build that place's file and start live sync (code only) |
| `make pull PLACE=lobby\|run` | bring a Studio save of the world back into `places/<place>/` |
| `make check` | what CI runs: suites, style, models, globals, type ratchet, a real build |
| `make test ONLY=x` | one suite, in milliseconds |
| `make style` | format |
| `make logs` | read a published server's diagnostics buffer (`ARGS="--since 30 --area travel"` to narrow it) |
| `make publish-dev` | publish the Run then the Lobby to the develop universe, refusing to overwrite unpulled Studio edits |
| `make smoke-teleport` | after `publish-dev`: a real client goes Lobby -> Run -> Lobby, then PASS/FAIL with the trip time (Linux, needs Sober) |
| `make stamp` | write the current commit into the place, so a session says which build it is |
| `make clean` | delete build outputs |
