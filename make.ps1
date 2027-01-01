#Requires -Version 5.1
<#
.SYNOPSIS
    PowerShell port of the Makefile: same targets, same variables.

.DESCRIPTION
    Usage mirrors make:

        .\make.ps1 <target> [KEY=VALUE ...]

    Examples:
        .\make.ps1                  # list targets
        .\make.ps1 test ONLY=ui
        .\make.ps1 dev PLACE=lobby
        .\make.ps1 pull PLACE=run
        .\make.ps1 serve PORT=34873
        .\make.ps1 check
        .\make.ps1 upload-asset FILE=assets/click.ogg TYPE=Audio

    Variables resolve like make's '?=': KEY=VALUE on the command line first,
    then the environment, then the built-in default.

    One universe, two places: lobby.project.json and run.project.json over the
    same src/. Single-place targets take PLACE=lobby|run (default: run). Code
    travels from git into Studio ('serve'); the world travels from Studio back
    into places/<place>/ ('pull'). See docs/places.md.

    Packages/ and ServerPackages/ are build outputs, gitignored and rebuilt from wally.lock;
    'setup' installs it and every target that reads the project keeps it
    current, the same way the Makefile's Packages prerequisite does.

    publish-dev, place-version and the guard inside pull/upload are node scripts
    (scripts/*.mjs), the same ones the Makefile runs. smoke-teleport drives Sober,
    which exists for Linux only, so here it only says so.

    The targets backed by shell scripts (lsp-defs, sync-assets, check-assets,
    upload-asset, logs, stamp) run the same scripts/*.sh through Git Bash, so the
    logic stays in one place and CI calls those scripts directly. sync-assets
    needs a working python3 inside Git Bash; the Microsoft Store python3 alias
    stub does not count.

    This file and the Makefile are two ports of one thing and they drift the
    moment only one of them is edited. A target added to either belongs in
    both, and `check` running the same steps in both is what keeps a Windows
    contributor's green run meaning what CI's green run means.

    ARGS with spaces must be a single quoted token:
        .\make.ps1 logs "ARGS=--list"
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Target = 'help',

    [Parameter(ValueFromRemainingArguments = $true)]
    [object[]]$Rest
)

# ---------------------------------------------------------------------------
# KEY=VALUE overrides, exactly like make's command-line variables.
# ---------------------------------------------------------------------------

$Opt = @{}
foreach ($token in $Rest) {
    # PowerShell parses an unquoted comma token (AT=0,0,600) into an array
    # before it reaches us; rejoin it so the value keeps its commas.
    if ($token -is [array]) { $token = $token -join ',' }
    if ($token -match '^([A-Za-z_][A-Za-z0-9_]*)=(.*)$') {
        $Opt[$Matches[1]] = $Matches[2]
    }
    else {
        Write-Host "error: unexpected argument '$token'"
        Write-Host "Pass overrides as KEY=VALUE, e.g.  .\make.ps1 test ONLY=layout"
        exit 1
    }
}

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

function Get-MakeVar {
    param([string]$Name, [string]$Default)
    if ($Opt.ContainsKey($Name)) { return $Opt[$Name] }
    $value = [Environment]::GetEnvironmentVariable($Name)
    if ($value) { return $value }
    return $Default
}

function Invoke-Native {
    param([string]$Exe, [string[]]$ArgList)
    if (-not (Get-Command $Exe -ErrorAction SilentlyContinue)) {
        throw "$Exe is not on PATH - run '.\make.ps1 setup' to install the toolchain pinned in rokit.toml"
    }
    & $Exe @ArgList
    if ($LASTEXITCODE -ne 0) { throw "$Exe exited with code $LASTEXITCODE" }
}

function Find-Bash {
    # Prefer Git for Windows' bash; a bare 'bash' on PATH can be WSL's, which
    # does not share this repo's tooling assumptions.
    $candidates = @()
    if ($env:ProgramFiles)        { $candidates += Join-Path $env:ProgramFiles 'Git\bin\bash.exe' }
    if (${env:ProgramFiles(x86)}) { $candidates += Join-Path ${env:ProgramFiles(x86)} 'Git\bin\bash.exe' }
    if ($env:LOCALAPPDATA)        { $candidates += Join-Path $env:LOCALAPPDATA 'Programs\Git\bin\bash.exe' }
    foreach ($candidate in $candidates) {
        if (Test-Path $candidate) { return $candidate }
    }
    # -All: the first 'bash' on PATH can be WSL's System32 stub with a real
    # Git Bash (scoop, choco, per-user Git) further down the PATH.
    $onPath = Get-Command bash -All -ErrorAction SilentlyContinue |
        Where-Object { $_.Source -and $_.Source -notlike '*System32*' } |
        Select-Object -First 1
    if ($onPath) { return $onPath.Source }
    throw 'Git Bash not found. Install Git for Windows (https://git-scm.com) to run this target.'
}

function Invoke-BashScript {
    param([string]$Script, [string[]]$ScriptArgs = @())
    & (Find-Bash) $Script @ScriptArgs
    if ($LASTEXITCODE -ne 0) { throw "$Script exited with code $LASTEXITCODE" }
}

function Invoke-Python {
    # The py launcher first: on a stock Windows install 'python' and 'python3' can be the
    # Microsoft Store alias stubs, which open the Store instead of running anything.
    param([string[]]$ArgList)
    if (Get-Command py -ErrorAction SilentlyContinue) { $exe = 'py'; $ArgList = @('-3') + $ArgList }
    elseif (Get-Command python -ErrorAction SilentlyContinue) { $exe = 'python' }
    else { throw 'Python 3 not found - install it from python.org (the py launcher comes with it)' }
    & $exe @ArgList
    if ($LASTEXITCODE -ne 0) { throw "python exited with code $LASTEXITCODE" }
}

function Get-KitArgs {
    # The Makefile's KIT=, FORCE=, REASSEMBLE= and FETCH= overrides, as scripts/kits.py flags.
    param([switch]$Watch)
    $kitArgs = @('scripts/kits.py')
    if ($Watch) { $kitArgs += '--watch' }
    $kit = Get-MakeVar 'KIT' $null
    if ($kit) { $kitArgs += @('--kit', $kit) }
    if (-not $Watch -and (Get-MakeVar 'FORCE' $null)) { $kitArgs += '--force' }
    if (-not $Watch -and (Get-MakeVar 'REASSEMBLE' $null)) { $kitArgs += '--reassemble' }
    $fetch = Get-MakeVar 'FETCH' $null
    if ($fetch) { $kitArgs += @('--fetch', $fetch) }
    return $kitArgs
}

function Split-ShellArgs {
    # Quote-aware split for ARGS, mirroring the shell that expands $(ARGS) in
    # the Makefile: --root 'My Map' stays two tokens, quotes stripped.
    param([string]$Line)
    $tokens = @()
    foreach ($match in [regex]::Matches($Line, '(?:[^\s''"]+|''[^'']*''|"[^"]*")+')) {
        $tokens += ($match.Value -replace '''([^'']*)''', '$1' -replace '"([^"]*)"', '$1')
    }
    return $tokens
}

# One table drives both the help listing and the unknown-target check, so
# drift errors in both directions: a target advertised here without a switch
# case hits the switch's default throw, and a switch case missing from here
# is rejected before the switch is reached.
$TargetHelp = [ordered]@{
    'help'            = 'List available targets'
    'setup'           = 'Install the toolchain pinned in rokit.toml, then the Wally packages'
    'plugin'          = 'Install the Rojo Studio plugin on Linux/Vinegar (once per machine)'
    'plugin-win'      = 'Install the Rojo Studio plugin on Windows or macOS (once per machine)'
    'dev'             = "Build this place's file, then serve the code into it - the normal way to start work"
    'serve'           = "Live-sync the code into Studio (never the world - that travels through 'pull')"
    'packages'        = 'Download the Wally dependencies into Packages/ and ServerPackages/ and patch their types'
    'place'           = "Build this place's file for Studio from places/<place>/ and src/"
    'places'          = "Build both places' files for Studio"
    'build'           = 'Build both places the way CI does, to verify the projects compile'
    'sourcemap'       = 'Generate sourcemap.json for luau-lsp autocomplete'
    'watch-sourcemap' = 'Keep the sourcemap current as files are added or renamed'
    'fmt'             = "Reformat both project files to Rojo's canonical style"
    'test'            = 'Run every check that does not need Studio - the syntax sweep and the self tests'
    'test-list'       = "Name every suite '.\make.ps1 test ONLY=' accepts"
    'audit'           = 'Static symbol-graph audit (cross-feature requires, Context writes/reads, Attr lifecycle; optional QUERY=...)'
    'studio-probe'    = 'Run automated Studio MCP Play-mode combat feel & telemetry probes (needs open Studio + serve)'
    'style'           = 'Format every .luau file with stylua, per stylua.toml'
    'style-check'     = 'Report files stylua would reformat, changing nothing'
    'lsp-defs'        = 'Download the Roblox type definitions luau-lsp needs (once per machine)'
    'analyze'         = "Type-check against the Roblox API. Needs '.\make.ps1 lsp-defs' first."
    'globals'         = "Fail on any undefined global. Needs '.\make.ps1 lsp-defs' first."
    'types'           = 'Fail when any file has more type errors than scripts/type-baseline.json allows'
    'models'          = 'Regenerate every generator-owned .rbxmx in assets/models/ from the Lune generators'
    'models-check'    = 'Fail when assets/models/ no longer matches what its generators produce'
    'ui-tokens'       = 'Rewrite the UI tokens of the game and the designs from tokens.json, and the emblems the designs draw'
    'ui-tokens-check' = 'Fail when the tokens no longer match tokens.json, or the designs'' emblems the game''s'
    'ui-lint'         = 'Fail when an HTML design uses what Roblox cannot draw or the tokens do not name'
    'ui-lint-update'  = 'Lower scripts/ui-lint-baseline.json to what the designs still have from before a rule'
    'ui-audit'        = 'List what each screen writes by hand where a token belongs, and every waiver'
    'ui-audit-check'  = 'Fail when a screen has more of them than scripts/ui-literal-baseline.json allows'
    'ui-audit-update' = 'Lower that baseline to what the screens carry now'
    'ui-selftest'     = 'Run the rules of ui-lint and ui-audit against code they must and must not flag'
    'run-content'     = 'Rewrite the list of content the Lobby preloads for the Run'
    'run-content-check' = "Fail when that list no longer matches the Run's models and maps"
    'check'           = 'What CI runs - suites pass, formatted, models match, UI tokens match, HTML designs buildable, kits match their locks, Run content list current, no undefined globals, no new type errors, audit passes, and both places build'
    'clean'           = 'Remove build outputs'
    'sync-assets'     = 'Upload anything in assets/ that Roblox does not have, and record its id'
    'check-assets'    = 'Report assets missing from src/shared/core/Assets/AssetIds.json (no upload)'
    'upload-asset'    = 'Upload one file and print its id, without touching the manifest'
    'stamp'           = 'Write the current commit into the place, so a session says which build it is'
    'logs'            = "Read the published game's diagnostics ring buffer through Open Cloud (ARGS=--list|--all|--raw|--since N|--area X)"
    'publish-dev'     = 'Publish the Run, then the Lobby, to the develop universe like CI does; refuses to overwrite unpulled Studio edits (FORCE=1 overrides)'
    'smoke-teleport'  = 'Linux only: drive a real client Lobby -> Run -> Lobby on the develop universe and report (publish-dev first)'
    'place-version'   = 'The Studio-edit guard behind publish-dev, by hand: ARGS="show" or ARGS="record --place run"'
    'pull-dry'        = "List what 'pull' would write and leave behind, changing nothing"
    'pull'            = 'Bring a place saved from Studio back into places/<place>/, then review the diff (CODE=1 pulls scripts too)'
    'upload'          = 'Publish one place by hand (PLACE=), refusing to overwrite the other place or unpulled Studio edits (FORCE=1). Prefer CI.'
    'kits'            = 'Export Blender kits, upload what changed, write assets/kits/ (KIT=, FORCE=1, REASSEMBLE=1, FETCH=studio)'
    'kits-watch'      = 'Rebuild a kit every time its .blend is saved in Blender (Ctrl+C to stop)'
    'kits-check'      = 'Fail when assets/kits/ no longer matches its lock files (offline, no Blender)'
    'kits-lint'       = 'Fail on coplanar faces inside a kit asset, the z-fighting kind (needs Blender, no upload; KIT=)'
    'kit-refresh'     = 'Swap stale kit copies in the place open in Studio for the current ones (needs serve)'
    'studio'          = 'Call one Studio MCP tool from the shell: TOOL=<tool> ARGS=<json> (TOOL=tools lists them)'
}

function Show-Help {
    Write-Host 'development commands (make.ps1)'
    Write-Host ''
    foreach ($entry in $TargetHelp.GetEnumerator()) {
        Write-Host ('  .\make.ps1 {0,-18} {1}' -f $entry.Key, $entry.Value)
    }
    Write-Host ''
    Write-Host 'Variables are passed like make:  .\make.ps1 test ONLY=layout   .\make.ps1 serve PORT=34873'
    Write-Host 'lsp-defs, sync-assets, check-assets, upload-asset, logs and stamp run scripts/*.sh through Git Bash.'
    Write-Host 'publish-dev, place-version, pull and upload run scripts/*.mjs with node (publish-dev stamps the build through Git Bash).'
    Write-Host ''
    Write-Host "Single-place targets take PLACE=lobby|run (default: $Place)."
    Write-Host 'First time?  .\make.ps1 setup; .\make.ps1 plugin-win; .\make.ps1 dev'
}

# ---------------------------------------------------------------------------
# Variables - same defaults as the Makefile. INPUT tracks LOCAL_PLACE.
# ---------------------------------------------------------------------------

$Places           = @('lobby', 'run')
$Place            = Get-MakeVar 'PLACE'            'run'
if ($Places -notcontains $Place) {
    Write-Host "error: PLACE must be one of: $($Places -join ', ') (got '$Place')"
    exit 1
}
$Project          = "$Place.project.json"
# The project the analysers read: the Run mounts every module the Lobby does, plus the models.
$AnalysisProject  = 'run.project.json'
# Where the place files Studio opens are built and read back from. See the Makefile.
$PlaceDir         = Get-MakeVar 'PLACE_DIR'        '.'
$LocalPlace       = Get-MakeVar 'LOCAL_PLACE'      (Join-Path $PlaceDir "$Place.rbxl")
$InputPlace       = Get-MakeVar 'INPUT'            $LocalPlace
# Code-only projection of the place project, written by scripts/serve-project.luau. Serving
# the place project itself would push places/<place>/ over whatever is open in Studio.
$ServeProject     = ".serve.$Place.project.json"
$BuildDir         = Get-MakeVar 'BUILD_DIR'        'build'
$Sourcemap        = Get-MakeVar 'SOURCEMAP'        'sourcemap.json'
$Port             = Get-MakeVar 'PORT'             '34872'

# Composite building blocks, so dev/check/analyze can reuse targets.

# One spelling of the sourcemap flags, like the Makefile's SOURCEMAP_CMD: two
# copies would drift the first time one changed. Deliberately *without*
# --include-non-scripts - see the Makefile for why.
function Invoke-SourcemapCommand {
    param([switch]$Watch)
    $argList = @('sourcemap', $AnalysisProject, '--output', $Sourcemap)
    if ($Watch) { $argList += '--watch' }
    Invoke-Native rojo $argList
}

function Invoke-PackagesTarget {
    # Mirror of the Makefile's Packages file target: reinstall only when
    # wally.toml or wally.lock is newer than Packages/. Both place projects
    # mount Packages at ReplicatedStorage.Packages and ServerPackages under
    # ServerScriptService, and rojo will not build a project whose $path is
    # missing.
    $stamp = Get-Item 'Packages' -ErrorAction SilentlyContinue
    if ($stamp) {
        $newest = (Get-Item 'wally.toml', 'wally.lock' |
            Measure-Object -Property LastWriteTime -Maximum).Maximum
        if ($stamp.LastWriteTime -ge $newest) { return }
    }
    Invoke-Native wally @('install')
    # wally-package-types rewrites Wally's one-line re-export stubs so
    # luau-lsp can follow them to the types inside _Index. It reads a
    # sourcemap, which is why one is built here.
    Invoke-SourcemapCommand
    Invoke-Native wally-package-types @('--sourcemap', $Sourcemap, 'Packages/')
    Invoke-Native wally-package-types @('--sourcemap', $Sourcemap, 'ServerPackages/')
    (Get-Item 'Packages').LastWriteTime = Get-Date
}

function Invoke-TestTarget {
    Invoke-PackagesTarget
    $argList = @('run', 'scripts/run-tests.luau')
    $only = Get-MakeVar 'ONLY' $null
    if ($only) { $argList += @('--only', $only) }
    Invoke-Native lune $argList
}

function Invoke-PlaceTarget {
    # Replaces the file. If it holds Studio work nobody pulled, 'pull' first.
    param([string]$Name = $Place)
    Invoke-PackagesTarget
    New-Item -ItemType Directory -Force -Path $PlaceDir | Out-Null
    $output = if ($Name -eq $Place) { $LocalPlace } else { Join-Path $PlaceDir "$Name.rbxl" }
    Invoke-Native rojo @('build', "$Name.project.json", '--output', $output)
    Write-Host "Built $output from places/$Name/ and src/."
}

function Invoke-BuildTarget {
    Invoke-PackagesTarget
    New-Item -ItemType Directory -Force -Path $BuildDir | Out-Null
    foreach ($name in $Places) {
        Invoke-Native rojo @('build', "$name.project.json", '--output', (Join-Path $BuildDir "$name.rbxl"))
    }
}

function Invoke-ServeTarget {
    Invoke-PackagesTarget
    Invoke-Native lune @('run', 'scripts/serve-project.luau', $Place)
    Invoke-Native rojo @('serve', $ServeProject, '--port', $Port)
}

function Invoke-SourcemapTarget {
    param([switch]$Watch)
    Invoke-PackagesTarget
    Invoke-SourcemapCommand -Watch:$Watch
}

# ---------------------------------------------------------------------------
# Targets
# ---------------------------------------------------------------------------

Push-Location $PSScriptRoot
try {
    if (-not $TargetHelp.Contains($Target)) {
        Write-Host "error: unknown target '$Target'"
        Write-Host ''
        Show-Help
        exit 1
    }

    switch ($Target) {

        'help' { Show-Help }

        'setup' {
            if (-not (Get-Command rokit -ErrorAction SilentlyContinue)) {
                Write-Host 'error: rokit is not installed.'
                Write-Host ''
                Write-Host "Install it, then re-run '.\make.ps1 setup':"
                Write-Host '  Windows:  Invoke-RestMethod https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.ps1 | Invoke-Expression'
                Write-Host ''
                Write-Host 'See https://github.com/rojo-rbx/rokit for other install options (Cargo, manual binary).'
                exit 1
            }
            Invoke-Native rokit @('install')
            Invoke-PackagesTarget
        }

        'plugin' {
            Write-Host "'plugin' installs the Rojo Studio plugin on Linux/Vinegar. On Windows use:  .\make.ps1 plugin-win"
        }

        'plugin-win' { Invoke-Native rojo @('plugin', 'install') }

        'dev' {
            Invoke-PlaceTarget
            $bash = $null
            try { $bash = Find-Bash } catch { }
            if ($bash) {
                $checkOutput = & $bash scripts/sync-assets.sh --check 2>&1
                if ($LASTEXITCODE -ne 0) {
                    # Exit 127 (or 'command not found' anywhere in the output)
                    # is the check itself failing to run - usually python3
                    # missing inside Git Bash - not assets being out of sync.
                    if ($LASTEXITCODE -eq 127 -or "$checkOutput" -match 'command not found') {
                        Write-Host ''
                        Write-Host 'Note: the asset check itself could not run - a dependency is missing inside Git Bash:'
                        $checkOutput | Select-Object -Last 3 | ForEach-Object { Write-Host "      $_" }
                        Write-Host '      sync-assets needs a working python3 in Git Bash; the Microsoft Store alias stub does not count.'
                    }
                    else {
                        Write-Host ''
                        Write-Host 'Note: some files in assets/ are not on Roblox yet, so they will be silent.'
                        Write-Host "      Run '.\make.ps1 check-assets' to see which, '.\make.ps1 sync-assets' to upload them."
                    }
                }
            }
            else {
                Write-Host ''
                Write-Host 'Note: Git Bash not found - skipping the asset check.'
            }
            Write-Host ''
            Write-Host "Open $LocalPlace in Studio, then connect the Rojo plugin to localhost:$Port."
            Write-Host "Code edits on disk sync into Studio live. The world is Studio's: edit it there,"
            Write-Host "save, and run '.\make.ps1 pull PLACE=$Place' to bring it back into places/$Place/."
            Write-Host ''
            Invoke-ServeTarget
        }

        'serve' { Invoke-ServeTarget }

        'packages' { Invoke-PackagesTarget }

        'place' { Invoke-PlaceTarget }

        'places' { foreach ($name in $Places) { Invoke-PlaceTarget -Name $name } }

        'build' { Invoke-BuildTarget }

        'sourcemap' { Invoke-SourcemapTarget }

        'watch-sourcemap' { Invoke-SourcemapTarget -Watch }

        'fmt' { foreach ($name in $Places) { Invoke-Native rojo @('fmt-project', "$name.project.json") } }

        'test' { Invoke-TestTarget }

        'test-list' { Invoke-Native lune @('run', 'scripts/run-tests.luau', '--list') }

        'audit' {
            Invoke-SourcemapTarget
            $query = Get-MakeVar 'QUERY' $null
            if ($query) {
                Invoke-Native lune @('run', 'scripts/audit-luau.luau', '--query', $query)
            }
            else {
                Invoke-Native lune @('run', 'scripts/audit-luau.luau', '--check')
            }
        }

        'studio-probe' {
            $extra = Get-MakeVar 'ARGS' $null
            $probeArgs = @('scripts/studio-probes.mjs')
            if ($extra) { $probeArgs += Split-ShellArgs $extra }
            Invoke-Native node $probeArgs
        }

        'style' { Invoke-Native stylua @('src', 'scripts') }

        'style-check' { Invoke-Native stylua @('--check', 'src', 'scripts') }

        'lsp-defs' { Invoke-BashScript 'scripts/fetch-luau-defs.sh' }

        'analyze' {
            Invoke-SourcemapTarget
            if (-not (Test-Path '.lsp/globalTypes.d.luau')) {
                Write-Host "error: run '.\make.ps1 lsp-defs' first"
                exit 1
            }
            Invoke-Native luau-lsp @('analyze', "--sourcemap=$Sourcemap", '--definitions=.lsp/globalTypes.d.luau',
                '--base-luaurc=.luaurc', '--platform=roblox', 'src')
        }

        # Narrower than 'analyze' on purpose, so it can gate while analyze cannot: a growing
        # codebase accumulates type findings nobody intends to fix, and an undefined global is
        # never one of them. Nothing else catches this class - rojo packs source without reading
        # it, and the syntax sweep compiles without resolving names, so a require through a name
        # nobody bound builds clean, passes every suite, and takes the realm's bootstrap down on
        # the first frame of a real server.
        'globals' {
            Invoke-SourcemapTarget
            if (-not (Test-Path '.lsp/globalTypes.d.luau')) {
                Write-Host "error: run '.\make.ps1 lsp-defs' first"
                exit 1
            }
            $found = & luau-lsp analyze "--sourcemap=$Sourcemap" '--definitions=.lsp/globalTypes.d.luau' `
                '--base-luaurc=.luaurc' '--platform=roblox' 'src' 2>&1 |
                Select-String -SimpleMatch 'Unknown global'
            if ($found) {
                $found | ForEach-Object { Write-Host $_.Line }
                Write-Host 'error: the globals above are bound nowhere - reading one gets nil, requiring through one throws'
                exit 1
            }
            Write-Host 'OK - no undefined globals.'
            # Explicit: otherwise this script exits with luau-lsp's own code, which is non-zero
            # for any type finding at all, and `check` (which reads $LASTEXITCODE) fails on a
            # clean run. The Makefile's `globals` already exits 0 here.
            exit 0
        }

        # A ratchet, not a zero gate: the count per file may only go down. One implementation,
        # shared with the Makefile and CI. Lower the baseline with
        # 'lune run scripts/check-types.luau --update' in the change that fixes the errors.
        'types' {
            Invoke-SourcemapTarget
            Invoke-Native lune @('run', 'scripts/check-types.luau')
        }

        # The generator-owned half of assets/models/: a Studio edit is overwritten by the next
        # run. See assets/README.md.
        'models' { Invoke-Native lune @('run', 'scripts/build-models.luau') }
        'models-check' { Invoke-Native lune @('run', 'scripts/build-models.luau', '--check') }

        # One source for the game's tokens and the HTML designs'. See docs/ui-design-system.md.
        'ui-tokens' {
            Invoke-Native lune @('run', 'scripts/build-ui-tokens.luau')
            Invoke-Native lune @('run', 'scripts/build-ui-kit-data.luau')
        }
        'ui-tokens-check' {
            Invoke-Native lune @('run', 'scripts/build-ui-tokens.luau', '--check')
            Invoke-Native lune @('run', 'scripts/build-ui-kit-data.luau', '--check')
        }
        'ui-lint' { Invoke-Native lune @('run', 'scripts/lint-ui-designs.luau') }
        'ui-lint-update' { Invoke-Native lune @('run', 'scripts/lint-ui-designs.luau', '--update') }
        'ui-audit' { Invoke-Native lune @('run', 'scripts/audit-ui-literals.luau') }
        'ui-audit-check' { Invoke-Native lune @('run', 'scripts/audit-ui-literals.luau', '--check') }
        'ui-audit-update' { Invoke-Native lune @('run', 'scripts/audit-ui-literals.luau', '--update') }
        'ui-selftest' {
            Invoke-Native lune @('run', 'scripts/lint-ui-designs.luau', '--selftest')
            Invoke-Native lune @('run', 'scripts/audit-ui-literals.luau', '--selftest')
        }

        # From assets/models/, assets/kits/ and places/run/. 'pull' and 'kits' run it for you.
        'run-content' { Invoke-Native lune @('run', 'scripts/build-run-content.luau') }
        'run-content-check' { Invoke-Native lune @('run', 'scripts/build-run-content.luau', '--check') }

        # Blender owns the kits (docs/kits.md); the same script the Makefile runs.
        'kits' { Invoke-Python (Get-KitArgs) }
        'kits-watch' { Invoke-Python (Get-KitArgs -Watch) }
        'kits-check' { Invoke-Native lune @('run', 'scripts/build-kit.luau', 'check') }
        'kits-lint' {
            $lintArgs = @('scripts/kits.py', '--lint')
            $kit = Get-MakeVar 'KIT' $null
            if ($kit) { $lintArgs += @('--kit', $kit) }
            Invoke-Python $lintArgs
        }
        'kit-refresh' { Invoke-Native node @('scripts/kit-studio.mjs', 'refresh') }

        'studio' {
            $tool = Get-MakeVar 'TOOL' $null
            if (-not $tool) { Write-Host 'error: set TOOL=<tool> (TOOL=tools lists them)'; exit 1 }
            $studioArgs = @('scripts/studio.mjs', $tool)
            $json = Get-MakeVar 'ARGS' $null
            if ($json) { $studioArgs += $json }
            Invoke-Native node $studioArgs
        }

        'check' {
            Invoke-TestTarget
            & $PSCommandPath 'style-check'
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            & $PSCommandPath 'models-check'
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            & $PSCommandPath 'ui-tokens-check'
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            & $PSCommandPath 'ui-selftest'
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            & $PSCommandPath 'ui-lint'
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            & $PSCommandPath 'ui-audit-check'
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            & $PSCommandPath 'kits-check'
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            & $PSCommandPath 'run-content-check'
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            & $PSCommandPath 'globals'
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            & $PSCommandPath 'types'
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            & $PSCommandPath 'audit'
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            Invoke-BuildTarget
            Write-Host 'OK - both places build.'
        }

        'clean' {
            # Leaves the place files alone: one may hold Studio work nobody has pulled yet.
            # And leaves Packages/ alone on purpose: everything else here is regenerated
            # from the repo, and that one needs the network.
            Remove-Item -Path $BuildDir -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -Path $Sourcemap, '.serve.*.project.json' -Force -ErrorAction SilentlyContinue
            Remove-Item -Path '*.rbxlx.lock', '*.rbxl.lock' -Force -ErrorAction SilentlyContinue
        }

        'sync-assets' { Invoke-BashScript 'scripts/sync-assets.sh' }

        'check-assets' { Invoke-BashScript 'scripts/sync-assets.sh' @('--check') }

        'upload-asset' {
            $file = Get-MakeVar 'FILE' $null
            $type = Get-MakeVar 'TYPE' $null
            if (-not $file) { Write-Host 'error: set FILE=<path>'; exit 1 }
            if (-not $type) { Write-Host 'error: set TYPE=<Audio|Decal|Model>'; exit 1 }
            Invoke-BashScript 'scripts/upload-asset.sh' @($file, $type)
        }

        'logs' {
            $extra = Get-MakeVar 'ARGS' $null
            $logArgs = @()
            if ($extra) { $logArgs = Split-ShellArgs $extra }
            Invoke-BashScript 'scripts/fetch-logs.sh' $logArgs
        }

        # CI runs this before every publish; by hand it is for reproducing something a
        # published server reported. It modifies one tracked file, and the stamp belongs to a
        # build rather than to the source, so put it back before committing:
        #   git checkout src/shared/core/Build/BuildInfo.json
        'stamp' { Invoke-BashScript 'scripts/stamp-build.sh' }

        'pull-dry' {
            Invoke-PackagesTarget
            $pullArgs = @('run', 'scripts/pull.luau', $Place, $InputPlace, '--dry-run')
            $code = Get-MakeVar 'CODE' '0'
            if (@('1', 'true', 'on') -contains $code.ToLowerInvariant()) { $pullArgs += '--code' }
            Invoke-Native lune $pullArgs
        }

        # Stop Play and save in Studio first - an unsaved session is invisible to the CLI.
        # Scripts are left alone (git owns code); CODE=1 pulls a script edited in Studio too.
        # A pull that fails changes nothing; one that left something behind lists it and fails.
        'pull' {
            Invoke-PackagesTarget
            $pullArgs = @('run', 'scripts/pull.luau', $Place, $InputPlace)
            $code = Get-MakeVar 'CODE' '0'
            if (@('1', 'true', 'on') -contains $code.ToLowerInvariant()) { $pullArgs += '--code' }
            Invoke-Native lune $pullArgs
            # Records the live version as seen (the guard publish-dev and upload read). The
            # Makefile's `|| true`: a key that cannot read it must not fail a pull that worked.
            if (Get-Command node -ErrorAction SilentlyContinue) {
                & node scripts/place-version.mjs record --place $Place --via pull
                $global:LASTEXITCODE = 0
            }
        }

        # What CI does on staging, by hand. The Run then the Lobby, the stamp put back after,
        # and a refusal when the live place holds Studio edits nobody pulled (FORCE=1 overrides).
        'publish-dev' {
            Invoke-PackagesTarget
            if (Get-MakeVar 'FORCE' $null) { $env:FORCE = Get-MakeVar 'FORCE' $null }
            # The stamp is a bash script; node must be told which bash is Git's, not WSL's.
            $env:BASH_EXE = Find-Bash
            Invoke-Native node @('scripts/publish-dev.mjs')
        }

        # Sober, the Roblox client this drives, exists for Linux only.
        'smoke-teleport' {
            Write-Host 'error: smoke-teleport is Linux only - it launches Sober, the Roblox client for Linux, and reads its stdout.'
            Write-Host 'On Windows: make publish-dev, join the dev Lobby with launchData=smoke-teleport in the deep link'
            Write-Host '(roblox://experiences/start?placeId=<lobby>&launchData=smoke-teleport), then read the result with'
            Write-Host '  .\make.ps1 logs "ARGS=--area travel --since 10"'
            Write-Host 'and the saved profile''s revision in each server (it must go up by 1 per teleport) with'
            Write-Host '  .\make.ps1 logs "ARGS=--all --area persistence --since 10"'
            exit 1
        }

        'place-version' {
            $extra = Get-MakeVar 'ARGS' $null
            $pvArgs = @('scripts/place-version.mjs')
            if ($extra) { $pvArgs += Split-ShellArgs $extra }
            Invoke-Native node $pvArgs
        }

        # Replaces the published place with the repo's: if somebody edited that place in
        # Studio and nobody pulled it, their work is gone. Pull first.
        'upload' {
            # Variables passed to make.ps1 reach node through the environment, as with make.
            foreach ($name in @('ROBLOX_API_KEY', 'ROBLOX_UNIVERSE_ID', 'ROBLOX_PLACE_ID', 'ROBLOX_RUN_PLACE_ID', 'FORCE')) {
                $value = Get-MakeVar $name $null
                if ($value) { Set-Item "env:$name" $value }
            }
            Invoke-PackagesTarget
            Invoke-Native node @('scripts/upload-place.mjs', $Place)
        }

        default {
            throw "target '$Target' is in the help table but has no switch case - add one"
        }
    }
}
catch {
    Write-Host "error: $($_.Exception.Message)"
    exit 1
}
finally {
    Pop-Location
}
