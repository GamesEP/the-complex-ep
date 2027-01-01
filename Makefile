# Development commands for this game.
#
# One universe, two places: the Lobby (the start place) and the Run (where a party fights).
# Each is a Rojo project — lobby.project.json / run.project.json — over the same src/, and
# every target that works on one place takes PLACE=lobby|run.
#
# Two authorities, and they travel in opposite directions (docs/places.md):
#   code   src/, assets/models/   git owns it      `make serve` pushes it into Studio
#   world  places/<place>/        Studio owns it   `make pull` brings a Studio save back
#   kits   blender/kits/*.blend   Blender owns it  `make kits` exports, uploads, writes assets/kits/
#
# Run `make` or `make help` to list targets.

# Which place a single-place target works on. The Run is the default because it is the one
# that mounts everything — the sourcemap and the type checks are built from it.
PLACE ?= run
PLACES = lobby run

PROJECT = $(PLACE).project.json

# The project the analysers read: the Run mounts every module the Lobby does, plus the models.
ANALYSIS_PROJECT = run.project.json

# Where the place files Studio opens are built and read back from. Override it when Studio
# cannot see the repo — under Vinegar's Flatpak sandbox it only sees its own data directory:
#   export PLACE_DIR=$$HOME/.var/app/org.vinegarhq.Vinegar/data/the-complex
PLACE_DIR ?= .

# The file Studio opens for this place, and the one `make pull` reads once Studio has saved it.
LOCAL_PLACE ?= $(PLACE_DIR)/$(PLACE).rbxl
INPUT ?= $(LOCAL_PLACE)

# Code-only projection of $(PROJECT), written by scripts/serve-project.luau. Serving the place
# project itself would push places/<place>/ over whatever is open in Studio.
SERVE_PROJECT = .serve.$(PLACE).project.json

# Artifacts matching what CI builds, for checking a build without touching Studio.
BUILD_DIR ?= build

SOURCEMAP ?= sourcemap.json

# How the sourcemap is generated, in one place: it is built from two targets — `sourcemap` for
# the language server, and the Packages rule, where wally-package-types needs one before it can
# patch the type stubs — and two copies of the flags would drift the first time one changed.
#
# Deliberately *without* `--include-non-scripts`. That flag adds every part inside every model
# under assets/, so `make watch-sourcemap` would rewrite half a megabyte of crate positions on
# every save. The scripts are all present without it, which is what both consumers actually read.
SOURCEMAP_CMD = rojo sourcemap $(ANALYSIS_PROJECT) --output $(SOURCEMAP)

# Rojo's default. Override if you run two projects at once: make serve PORT=34873
PORT ?= 34872

.DEFAULT_GOAL := help
.PHONY: help publish-dev smoke-teleport place-version setup plugin plugin-win dev serve place places build packages sourcemap watch-sourcemap fmt check test test-list audit studio-probe globals types models models-check ui-tokens ui-tokens-check ui-lint ui-lint-update ui-audit ui-audit-check ui-audit-update ui-selftest run-content run-content-check style style-check analyze lsp-defs clean upload sync-assets check-assets upload-asset pull pull-dry logs stamp kits kits-check kits-lint kits-watch kit-refresh studio

## help: List available targets
help:
	@echo "development commands"
	@echo ""
	@grep -E '^## [a-z-]+:' $(MAKEFILE_LIST) | sed 's/^## /  make /' | column -t -s ':'
	@echo ""
	@echo "Single-place targets take PLACE=lobby|run (default: $(PLACE))."
	@echo "First time?  make setup && make plugin && make dev"
	@echo "             (on Windows or macOS use 'make plugin-win')"

## setup: Install the toolchain pinned in rokit.toml
setup:
	@command -v rokit >/dev/null 2>&1 || { \
		echo "error: rokit is not installed."; \
		echo ""; \
		echo "Install it, then re-run 'make setup':"; \
		echo "  macOS/Linux:  curl -sSf https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash"; \
		echo "  Windows:      Invoke-RestMethod https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.ps1 | Invoke-Expression"; \
		echo ""; \
		echo "See https://github.com/rojo-rbx/rokit for other install options (Cargo, manual binary)."; \
		exit 1; \
	}
	rokit install
	@$(MAKE) --no-print-directory packages

## plugin: Install the Rojo Studio plugin on Linux/Vinegar (once per machine)
plugin:
	./scripts/install-plugin.sh

## plugin-win: Install the Rojo Studio plugin on Windows or macOS (once per machine)
plugin-win:
	rojo plugin install

## dev: Build this place's file, then serve the code into it — the normal way to start work
dev: place
	@./scripts/sync-assets.sh --check >/dev/null 2>&1 || { \
		echo ""; \
		echo "Note: some files in assets/ are not on Roblox yet, so they will be silent."; \
		echo "      Run 'make check-assets' to see which, 'make sync-assets' to upload them."; \
	}
	@echo ""
	@echo "Open $(LOCAL_PLACE) in Studio, then connect the Rojo plugin to localhost:$(PORT)."
	@echo "Code edits on disk sync into Studio live. The world is Studio's: edit it there,"
	@echo "save, and run 'make pull PLACE=$(PLACE)' to bring it back into places/$(PLACE)/."
	@echo ""
	@$(MAKE) --no-print-directory serve

## serve: Live-sync the code into Studio (never the world — that travels through `make pull`)
serve: Packages
	lune run scripts/serve-project.luau $(PLACE)
	rojo serve $(SERVE_PROJECT) --port $(PORT)

## packages: Download the Wally dependencies into Packages/ and ServerPackages/ and patch their types
##           Both are build outputs, gitignored and rebuilt from wally.lock, the same
##           way rokit.toml pins the toolchain. Every target that reads the project depends
##           on them: both place projects mount Packages at ReplicatedStorage.Packages and
##           ServerPackages under ServerScriptService, and rojo will not build a project whose
##           $path is missing.
packages: Packages

# A real file target rather than .PHONY, so a build only reinstalls when the manifest or the
# lock has actually moved.
#
# wally-package-types rewrites the one-line re-export stubs Wally leaves in Packages/ so
# luau-lsp can follow them to the types inside _Index. It reads a sourcemap, which is why one
# is built here — the same command `make sourcemap` runs, called directly rather than through
# the target so this does not depend on what it is a prerequisite of.
Packages: wally.toml wally.lock
	wally install
	$(SOURCEMAP_CMD)
	wally-package-types --sourcemap $(SOURCEMAP) Packages/
	wally-package-types --sourcemap $(SOURCEMAP) ServerPackages/
	@touch Packages

## place: Build this place's file for Studio from places/<place>/ and src/
##        It replaces the file. If that file holds Studio work nobody pulled, `make pull` first.
place: Packages
	@mkdir -p "$(PLACE_DIR)"
	rojo build $(PROJECT) --output "$(LOCAL_PLACE)"
	@echo "Built $(LOCAL_PLACE) from places/$(PLACE)/ and src/."

## places: Build both places' files for Studio
places:
	@for place in $(PLACES); do $(MAKE) --no-print-directory place PLACE=$$place || exit 1; done

## build: Build both places the way CI does, to verify the projects compile
build: Packages
	@mkdir -p $(BUILD_DIR)
	@for place in $(PLACES); do \
		rojo build $$place.project.json --output $(BUILD_DIR)/$$place.rbxl || exit 1; \
	done

## sourcemap: Generate sourcemap.json for luau-lsp autocomplete
sourcemap: Packages
	$(SOURCEMAP_CMD)

## watch-sourcemap: Keep the sourcemap current as files are added or renamed
watch-sourcemap: Packages
	$(SOURCEMAP_CMD) --watch

## fmt: Reformat both project files to Rojo's canonical style
fmt:
	@for place in $(PLACES); do rojo fmt-project $$place.project.json || exit 1; done

## test: Run every check that does not need Studio — the syntax sweep and the self tests
##       Narrow it while iterating: make test ONLY=ui. `make test-list` names them all,
##       from the runner itself rather than a copy here that goes stale every time one is added.
test: Packages
	lune run scripts/run-tests.luau $(if $(ONLY),--only $(ONLY))

## test-list: Name every suite `make test ONLY=` accepts
test-list:
	@lune run scripts/run-tests.luau --list

## audit: Static symbol-graph audit (cross-feature requires, Context writes/reads, Attr lifecycle).
##        Query one symbol: make audit QUERY=ctx.activeAction
audit: sourcemap
	lune run scripts/audit-luau.luau $(if $(QUERY),--query "$(QUERY)",--check)

## studio-probe: Run automated Studio MCP Play-mode combat feel & telemetry probes (needs open Studio + make serve)
##               Narrow it: make studio-probe ARGS="--only combo"
studio-probe:
	node scripts/studio-probes.mjs $(ARGS)

## style: Format every .luau file with stylua, per stylua.toml
style:
	stylua src scripts

## style-check: Report files stylua would reformat, changing nothing
style-check:
	stylua --check src scripts

## lsp-defs: Download the Roblox type definitions luau-lsp needs (once per machine)
lsp-defs:
	./scripts/fetch-luau-defs.sh

## analyze: Type-check against the Roblox API. Needs `make lsp-defs` first.
##          Not part of `make check` on its own: the codebase has type findings nobody intends to
##          fix today, and a gate that always fails stops being run. `make types` is the part of
##          it that gates, against a baseline.
analyze: sourcemap
	@test -f .lsp/globalTypes.d.luau || { echo "error: run 'make lsp-defs' first"; exit 1; }
	luau-lsp analyze --sourcemap=$(SOURCEMAP) --definitions=.lsp/globalTypes.d.luau \
		--base-luaurc=.luaurc --platform=roblox src

## globals: Fail on any undefined global. Needs `make lsp-defs` first.
##          Narrower than `make analyze` on purpose, so it can gate while analyze cannot.
##          Nothing else catches this class — `rojo build` packs source without reading it and
##          the syntax sweep compiles without resolving names, so a require through a name
##          nobody bound builds clean, passes every suite, and takes the whole realm's
##          bootstrap down on the first frame of a real server.
globals: sourcemap
	@test -f .lsp/globalTypes.d.luau || { echo "error: run 'make lsp-defs' first"; exit 1; }
	@if luau-lsp analyze --sourcemap=$(SOURCEMAP) --definitions=.lsp/globalTypes.d.luau \
		--base-luaurc=.luaurc --platform=roblox src 2>&1 | grep "Unknown global"; then \
		echo "error: the globals above are bound nowhere — reading one gets nil, requiring through one throws"; \
		exit 1; \
	else \
		echo "OK — no undefined globals."; \
	fi

## types: Fail when any file has more type errors than scripts/type-baseline.json allows
##        A ratchet, not a zero gate: the count may only go down. Lower the baseline in the
##        same change that fixes errors with `lune run scripts/check-types.luau --update`.
##        Needs `make lsp-defs` first.
types: sourcemap
	lune run scripts/check-types.luau

## models: Regenerate every generator-owned .rbxmx in assets/models/ from the Lune generators
##         Those models are generator-owned: an edit made in Studio is overwritten by the next
##         run. Change the generator, then run this. See assets/README.md.
models:
	lune run scripts/build-models.luau

## models-check: Fail when assets/models/ no longer matches what its generators produce
models-check:
	lune run scripts/build-models.luau --check

## ui-tokens: Rewrite the UI tokens of the game and the designs from tokens.json, and the emblems the designs draw
ui-tokens:
	lune run scripts/build-ui-tokens.luau
	lune run scripts/build-ui-kit-data.luau

## ui-tokens-check: Fail when the tokens no longer match tokens.json, or the designs' emblems the game's
ui-tokens-check:
	lune run scripts/build-ui-tokens.luau --check
	lune run scripts/build-ui-kit-data.luau --check

## ui-lint: Fail when an HTML design uses what Roblox cannot draw or the tokens do not name
ui-lint:
	lune run scripts/lint-ui-designs.luau

## ui-lint-update: Lower scripts/ui-lint-baseline.json to what the designs still have from before a rule
ui-lint-update:
	lune run scripts/lint-ui-designs.luau --update

## ui-audit: List what each screen writes by hand where a token belongs, and every waiver
ui-audit:
	lune run scripts/audit-ui-literals.luau

## ui-audit-check: Fail when a screen has more of them than scripts/ui-literal-baseline.json allows
ui-audit-check:
	lune run scripts/audit-ui-literals.luau --check

## ui-audit-update: Lower that baseline to what the screens carry now
ui-audit-update:
	lune run scripts/audit-ui-literals.luau --update

## ui-selftest: Run the rules of ui-lint and ui-audit against code they must and must not flag
ui-selftest:
	lune run scripts/lint-ui-designs.luau --selftest
	lune run scripts/audit-ui-literals.luau --selftest

## run-content: Rewrite the list of content the Lobby preloads for the Run
##              From assets/models/, assets/kits/ and places/run/. `make pull` and `make kits` run it.
run-content:
	lune run scripts/build-run-content.luau

## run-content-check: Fail when that list no longer matches the Run's models and maps
run-content-check:
	lune run scripts/build-run-content.luau --check

## kits: Export Blender kits, upload what changed, write assets/kits/ (docs/kits.md)
##       Needs Blender, and ROBLOX_API_KEY (assets:read + assets:write) in the environment or .env.
##       Downloads with the key's legacy-asset:manage scope, or else through an open Studio.
##       Usage: make kits                 every kit
##              make kits KIT=Crypt       one kit
##              make kits FORCE=1         re-upload even what has not changed
##              make kits REASSEMBLE=1    rewrite every .rbxmx, no upload (after build-kit.luau changes)
##              make kits FETCH=studio    download through Studio, never Open Cloud
kits:
	python3 scripts/kits.py $(if $(KIT),--kit "$(KIT)") $(if $(FORCE),--force) $(if $(REASSEMBLE),--reassemble) $(if $(FETCH),--fetch $(FETCH))

## kits-watch: Rebuild a kit every time its .blend is saved in Blender (Ctrl+C to stop)
kits-watch:
	python3 scripts/kits.py --watch $(if $(KIT),--kit "$(KIT)") $(if $(FETCH),--fetch $(FETCH))

## kits-check: Fail when assets/kits/ no longer matches its lock files (offline, no Blender)
kits-check:
	lune run scripts/build-kit.luau check

## kits-lint: Fail on coplanar faces inside a kit asset, the z-fighting kind (needs Blender, no upload)
##            Usage: make kits-lint [KIT=Cathedral]
kits-lint:
	python3 scripts/kits.py --lint $(if $(KIT),--kit "$(KIT)")

## kit-refresh: Swap stale kit copies in the place open in Studio for the current ones
##              Needs `make serve` connected. Save in Studio and `make pull` afterwards.
kit-refresh:
	node scripts/kit-studio.mjs refresh

## studio: Call one Studio MCP tool from the shell (needs an open Studio)
##         Usage: make studio TOOL=tools
##                make studio TOOL=execute_luau ARGS='{"datamodel_type":"Edit","code":"return 1"}'
studio:
	@test -n "$(TOOL)" || { echo "error: set TOOL=<tool> (TOOL=tools lists them)"; exit 1; }
	node scripts/studio.mjs "$(TOOL)" $(if $(ARGS),'$(ARGS)')

## check: What CI runs — the offline suites pass, every file is formatted, no undefined globals,
##        no new type errors, symbol-graph invariants hold, the models match their generators, the
##        UI tokens match their source, the HTML designs stay buildable, the kits match their locks, the Run content list is current, and both places build
check: test style-check models-check ui-tokens-check ui-selftest ui-lint ui-audit-check kits-check run-content-check globals types audit build
	@echo "OK — both places build."

## clean: Remove build outputs
##        Leaves the place files alone: one may hold Studio work nobody has pulled yet. And
##        leaves Packages/ alone on purpose: everything else here is regenerated from the
##        repo, and that one needs the network. Delete it by hand to force a reinstall.
clean:
	rm -rf $(BUILD_DIR)
	rm -f $(SOURCEMAP) .serve.*.project.json *.rbxlx.lock *.rbxl.lock

## sync-assets: Upload anything in assets/ that Roblox does not have, and record its id
##              Needs ROBLOX_API_KEY with the assets:write scope. CI does this on push.
sync-assets:
	./scripts/sync-assets.sh

## check-assets: Report assets that are missing from src/shared/core/Assets/AssetIds.json (no upload)
check-assets:
	./scripts/sync-assets.sh --check

## upload-asset: Upload one file and print its id, without touching the manifest
##               Usage: make upload-asset FILE=assets/click.ogg TYPE=Audio
upload-asset:
	@test -n "$(FILE)" || { echo "error: set FILE=<path>"; exit 1; }
	@test -n "$(TYPE)" || { echo "error: set TYPE=<Audio|Decal|Model>"; exit 1; }
	./scripts/upload-asset.sh "$(FILE)" "$(TYPE)"

## stamp: Write the current commit into the place, so a local session says which build it is
##        CI runs this before every publish; by hand it is for reproducing something a published
##        server reported. It modifies one tracked file and the stamp belongs to a build rather
##        than to the source, so put it back before committing:
##            git checkout src/shared/core/Build/BuildInfo.json
stamp:
	./scripts/stamp-build.sh

## publish-dev: Publish the Run, then the Lobby, to the develop universe — what CI does on staging
##              Stamps the build, uploads with CI's retries, puts the stamped file back, and
##              records each place's new live version. Refuses to overwrite a place somebody saved
##              or published to since this clone last pulled or published it (unpulled Studio
##              edits): pull first, or FORCE=1. Never touches any universe but the development
##              row of Config.ENV_IDS. Needs ROBLOX_API_KEY (universe-places:write, and asset:read
##              for the guard) in the environment or .env.
##              Usage: make publish-dev
##                     make publish-dev FORCE=1
publish-dev: Packages
	node scripts/publish-dev.mjs

## smoke-teleport: Drive a real client Lobby -> Run -> Lobby on the develop universe and report
##                 Publishes nothing: run `make publish-dev` first. Launches Sober (Linux) at the
##                 dev Lobby with the smoke launch data, follows its stdout through both teleports,
##                 reads the servers' travel/* and persistence/* records back (ROBLOX_API_KEY with
##                 universe-datastores:read), then closes it. Prints PASS/FAIL per check, the trip
##                 time and whether the saved profile followed; exits non-zero on any failure or
##                 timeout. docs/places.md#the-smoke-test.
smoke-teleport:
	node scripts/smoke-teleport.mjs

## place-version: The Studio-edit guard behind publish-dev, by hand - what this clone last saw vs live
##                Usage: make place-version ARGS="show"
##                       make place-version ARGS="record --place run"   adopt the live version
place-version:
	node scripts/place-version.mjs $(ARGS)

## logs: Read the published game's diagnostics ring buffer through Open Cloud
##       Roblox keeps no server log file — a published server's warnings never reach any
##       player's log and F9 only shows what is happening while you are standing in it. The
##       server writes its own buffer to a DataStore (features/telemetry/LogSink) and this
##       reads it back. Needs ROBLOX_API_KEY (with universe-datastores:read) and
##       ROBLOX_UNIVERSE_ID in the environment or in .env.
##       Usage: make logs                  newest server (by when it last wrote)
##              make logs ARGS="--list"    every server key, newest first
##              make logs ARGS="--all"     every server's buffer
##              make logs ARGS="--raw"     the JSON, for jq
##              make logs ARGS="--since 30 --area travel"   last 30 min, travel/* records only
logs:
	./scripts/fetch-logs.sh $(ARGS)

## pull-dry: List what `make pull` would write, and what it would leave behind, changing nothing
pull-dry: Packages
	lune run scripts/pull.luau $(PLACE) "$(INPUT)" --dry-run $(if $(filter 1 true on,$(CODE)),--code)

## pull: Bring a place saved from Studio back into places/<place>/, then review the diff
##       Stop Play and save in Studio first — an unsaved session is invisible to the CLI.
##       Scripts are left alone (git owns code); CODE=1 pulls a script edited in Studio too.
##       A pull that fails changes nothing. One that could not bring everything lists what it left
##       and exits with an error, because the place file is then the only copy.
##       Usage: make pull PLACE=lobby
##              make pull PLACE=run INPUT=~/Downloads/run.rbxl
##       Afterwards it records the place's live version as seen (the guard `make publish-dev`
##       and `make upload` read), when the credentials can read it; otherwise it says so.
pull: Packages
	lune run scripts/pull.luau $(PLACE) "$(INPUT)" $(if $(filter 1 true on,$(CODE)),--code)
	@node scripts/place-version.mjs record --place $(PLACE) --via pull || true

## upload: Publish one place by hand. Prefer pushing to staging/main and letting CI do it.
##         Needs ROBLOX_API_KEY and ROBLOX_UNIVERSE_ID in the environment, and the place's id:
##         ROBLOX_PLACE_ID for the Lobby, ROBLOX_RUN_PLACE_ID for the Run. The develop universe's
##         ids are read from Config.ENV_IDS. It refuses an id that belongs to the other place.
##         It replaces the published place with the repo's, so it refuses when the live place has
##         a newer version than this clone last pulled or published (Studio edits nobody pulled):
##         pull first, or FORCE=1.
upload: Packages
	@node scripts/upload-place.mjs $(PLACE)
