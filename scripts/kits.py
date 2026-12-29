#!/usr/bin/env python3
"""Blender kits -> game assets, in one command. See docs/kits.md.

    python3 scripts/kits.py                 every kit in blender/kits/       (`make kits`)
    python3 scripts/kits.py --kit Crypt     one kit                          (`make kits KIT=Crypt`)
    python3 scripts/kits.py --watch         rebuild a kit each time its .blend is saved (`make kits-watch`)
    python3 scripts/kits.py --force         re-upload even what has not changed
    python3 scripts/kits.py --reassemble    rewrite every .rbxmx from the current uploads (`make kits REASSEMBLE=1`)
    python3 scripts/kits.py --fetch studio  download through Studio instead of Open Cloud
    python3 scripts/kits.py --lint          fail on coplanar faces inside an asset, no upload (`make kits-lint`)

For each asset in a kit it exports an FBX from Blender (`blender/kits/export_kit.py`), uploads it
through Open Cloud only if its content hash changed (updating the same Roblox asset, so its id
never moves), downloads the model Roblox built, has `scripts/build-kit.luau` turn that into
`assets/kits/<Kit>/<Asset>.rbxmx`, and records it all in `assets/kits/<Kit>.lock.json`.

Standard library only, so it runs wherever Python 3.9+ does, Git Bash on Windows included.
Needs ROBLOX_API_KEY (assets:read + assets:write; legacy-asset:manage for the headless download),
read from the environment or from `.env` at the repo root.
"""

import argparse
import glob
import hashlib
import json
import os
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.request
import uuid

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BLEND_DIR = os.path.join(ROOT, "blender", "kits")
EXPORTER = os.path.join(BLEND_DIR, "export_kit.py")
LINTER = os.path.join(BLEND_DIR, "lint_kit.py")
KITS_DIR = os.path.join(ROOT, "assets", "kits")
WORK_DIR = os.path.join(ROOT, "temp", "kits")
API = "https://apis.roblox.com"
# GamesEP, the group that owns both experiences — the same default as scripts/upload-asset.sh.
# A mesh owned by anybody else does not load in the group's game.
DEFAULT_CREATOR_ID = "361026778"


class KitError(Exception):
    pass


def log(message):
    print(message, flush=True)


def load_dotenv():
    """`.env` fills in what the environment does not already say, the way `make logs` reads it."""
    path = os.environ.get("ENV_FILE") or os.path.join(ROOT, ".env")
    if not os.path.isfile(path):
        return
    with open(path, encoding="utf-8") as handle:
        for line in handle:
            line = line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, value = line.split("=", 1)
            key = key.removeprefix("export ").strip()
            os.environ.setdefault(key, value.strip().strip("'\""))


def blender_command():
    configured = os.environ.get("BLENDER")
    if configured:
        return configured
    found = shutil.which("blender")
    if found:
        return found
    # Blender's Windows installer does not put it on PATH.
    candidates = sorted(glob.glob(r"C:\Program Files\Blender Foundation\Blender *\blender.exe"))
    if candidates:
        return candidates[-1]
    raise KitError("Blender not found: put it on PATH or set BLENDER=/path/to/blender")


def sha256_file(path):
    with open(path, "rb") as handle:
        return hashlib.sha256(handle.read()).hexdigest()


# --- Open Cloud --------------------------------------------------------------------------------


def request(method, url, body=None, headers=None):
    key = os.environ.get("ROBLOX_API_KEY")
    if not key:
        raise KitError("ROBLOX_API_KEY is not set (environment or .env)")
    req = urllib.request.Request(url, data=body, method=method, headers={"x-api-key": key, **(headers or {})})
    try:
        with urllib.request.urlopen(req, timeout=120) as response:
            return response.status, response.read()
    except urllib.error.HTTPError as error:
        return error.code, error.read()
    except OSError as error:  # URLError and timeouts: no answer at all
        raise KitError(f"{method} {url.split('?')[0]} failed: {error}") from error


def creator():
    creator_id = os.environ.get("ROBLOX_CREATOR_ID") or DEFAULT_CREATOR_ID
    kind = os.environ.get("ROBLOX_CREATOR_TYPE") or "Group"
    if kind == "Group":
        return {"groupId": creator_id}
    if kind == "User":
        return {"userId": creator_id}
    raise KitError("ROBLOX_CREATOR_TYPE must be Group or User")


def multipart(fields):
    """`fields`: (name, filename or None, content type, bytes). urllib has no multipart helper."""
    boundary = uuid.uuid4().hex
    chunks = []
    for name, filename, content_type, data in fields:
        disposition = f'form-data; name="{name}"' + (f'; filename="{filename}"' if filename else "")
        chunks.append(
            f"--{boundary}\r\nContent-Disposition: {disposition}\r\nContent-Type: {content_type}\r\n\r\n".encode()
        )
        chunks.append(data)
        chunks.append(b"\r\n")
    chunks.append(f"--{boundary}--\r\n".encode())
    return b"".join(chunks), f"multipart/form-data; boundary={boundary}"


def upload(fbx_path, display_name, asset_id):
    """Creates the Roblox Model asset, or — when the lock already has one — uploads a new version
    of it. Open Cloud updates model content for `.fbx` only, which is why kits export FBX."""
    with open(fbx_path, "rb") as handle:
        data = handle.read()
    meta = {"assetType": "Model", "creationContext": {"creator": creator()}}
    if asset_id:
        meta["assetId"] = asset_id
        method, url = "PATCH", f"{API}/assets/v1/assets/{asset_id}"
    else:
        meta.update({"displayName": display_name, "description": "Blender kit asset (make kits)"})
        method, url = "POST", f"{API}/assets/v1/assets"
    body, content_type = multipart(
        [
            ("request", None, "application/json", json.dumps(meta).encode()),
            ("fileContent", os.path.basename(fbx_path), "model/fbx", data),
        ]
    )
    status, raw = request(method, url, body, {"Content-Type": content_type})
    if status >= 300:
        raise KitError(f"upload of {display_name} refused ({status}): {raw[:400].decode(errors='replace')}")
    operation = json.loads(raw).get("path")
    # Roblox imports and moderates before the asset version exists.
    for _ in range(90):
        time.sleep(2)
        # A failed poll is not a failed upload: giving up here loses the id of an asset that exists.
        try:
            status, raw = request("GET", f"{API}/assets/v1/{operation}")
            result = json.loads(raw) if raw else {}
        except (KitError, ValueError):
            continue
        if status == 429 or status >= 500:
            continue
        if result.get("error"):
            raise KitError(f"upload of {display_name} failed: {result['error']}")
        if result.get("done"):
            response = result.get("response", {})
            return str(response["assetId"]), int(response.get("revisionId", 0))
    raise KitError(f"upload of {display_name} still processing after 3 minutes ({operation})")


def fetch_cloud(asset_id, out_path):
    status, raw = request("GET", f"{API}/asset-delivery-api/v1/assetId/{asset_id}")
    if status in (401, 403):
        raise PermissionError(raw[:200].decode(errors="replace"))
    if status >= 300:
        raise KitError(f"download of {asset_id} refused ({status}): {raw[:300].decode(errors='replace')}")
    location = json.loads(raw).get("location")
    req = urllib.request.Request(location, headers={"Accept-Encoding": "gzip"})
    try:
        with urllib.request.urlopen(req, timeout=120) as response:
            data = response.read()
            zipped = response.headers.get("Content-Encoding") == "gzip" or data[:2] == b"\x1f\x8b"
    except OSError as error:
        raise KitError(f"download of {asset_id} failed: {error}") from error
    if zipped:
        import gzip

        data = gzip.decompress(data)
    with open(out_path, "wb") as handle:
        handle.write(data)


def fetch_studio(asset_id, out_path):
    result = subprocess.run(
        ["node", "scripts/kit-studio.mjs", "fetch", asset_id, out_path], cwd=ROOT, capture_output=True, text=True
    )
    if result.returncode != 0:
        raise KitError(f"Studio could not fetch {asset_id}: {(result.stderr or result.stdout).strip()[-600:]}")


def fetch(asset_id, out_path, mode):
    if mode in ("auto", "cloud"):
        try:
            return fetch_cloud(asset_id, out_path)
        except PermissionError as error:
            if mode == "cloud":
                raise KitError(f"the API key cannot download assets ({error}); add the legacy-asset:manage scope")
            log("    (key cannot download — add the legacy-asset:manage scope; using Studio instead)")
    fetch_studio(asset_id, out_path)


# --- One kit -----------------------------------------------------------------------------------


def blender_script(blend_path, script, *args):
    """Without the exit code Blender answers 0 to a script that raised, and an export cut short looks
    like a kit whose other assets were deleted."""
    return [blender_command(), "-b", blend_path, "--python-exit-code", "1", "--python", script, "--", *args]


def export(kit, blend_path):
    out = os.path.join(WORK_DIR, kit, "export")
    shutil.rmtree(out, ignore_errors=True)
    os.makedirs(out)
    result = subprocess.run(
        blender_script(blend_path, EXPORTER, out),
        cwd=ROOT,
        capture_output=True,
        text=True,
    )
    if result.returncode != 0 or "export_kit:" not in result.stdout:
        lines = [l for l in (result.stdout + result.stderr).splitlines() if "export_kit" in l or "Error" in l]
        raise KitError(f"Blender export of {kit} failed:\n  " + "\n  ".join(lines[-15:] or ["(no output)"]))
    return out


def effects_file(kit):
    return os.path.join(BLEND_DIR, f"{kit}.effects.rbxmx")


def kit_mtime(kit, path):
    """A kit changes when its .blend or its effects file is saved."""
    times = [os.path.getmtime(path)]
    if os.path.isfile(effects_file(kit)):
        times.append(os.path.getmtime(effects_file(kit)))
    return max(times)


def read_lock(kit):
    path = os.path.join(KITS_DIR, f"{kit}.lock.json")
    if os.path.isfile(path):
        with open(path, encoding="utf-8") as handle:
            return json.load(handle)
    return {"assets": {}}


def write_lock(kit, lock):
    os.makedirs(KITS_DIR, exist_ok=True)
    lock["assets"] = dict(sorted(lock["assets"].items()))
    with open(os.path.join(KITS_DIR, f"{kit}.lock.json"), "w", encoding="utf-8", newline="\n") as handle:
        json.dump(lock, handle, indent=2)
        handle.write("\n")


def fetched_path(fetched_dir, asset, asset_id, revision):
    """One file per upload, so a download kept from an older one is never built as the new."""
    return os.path.join(fetched_dir, f"{asset}.{asset_id}.v{revision}.rbxm")


def build_kit(kit, blend_path, force, fetch_mode, reassemble=False):
    log(f"kit {kit}: exporting from {os.path.relpath(blend_path, ROOT)}")
    export_dir = export(kit, blend_path)
    fetched_dir = os.path.join(WORK_DIR, kit, "fetched")
    os.makedirs(fetched_dir, exist_ok=True)
    lock = read_lock(kit)
    exported = sorted(f[:-5] for f in os.listdir(export_dir) if f.endswith(".json"))
    # Lights and particles live beside the .blend (build-kit.luau); an edit there reassembles.
    effects_path = effects_file(kit)
    effects = sha256_file(effects_path) if os.path.isfile(effects_path) else ""
    changed = 0

    for asset in exported:
        with open(os.path.join(export_dir, f"{asset}.json"), encoding="utf-8") as handle:
            meta = json.load(handle)
        entry = lock["assets"].get(asset, {})
        rbxmx = os.path.join(KITS_DIR, kit, f"{asset}.rbxmx")
        unchanged = (
            entry.get("hash") == meta["hash"] and entry.get("effects", "") == effects and os.path.isfile(rbxmx)
        )
        if unchanged and not force and not reassemble:
            continue
        changed += 1
        same_geometry = entry.get("geometry") == meta["geometry"] and entry.get("assetId")
        if same_geometry and not force:
            # The upload is current; only materials, attributes or the assembly changed. No new
            # Roblox version, no network unless the download is not cached.
            asset_id, revision = entry["assetId"], entry["revision"]
            log(f"  {asset}: reassembling…")
            fetched = fetched_path(fetched_dir, asset, asset_id, revision)
            if not os.path.isfile(fetched):
                fetch(asset_id, fetched, fetch_mode)
        else:
            verb = "updating" if entry.get("assetId") else "uploading"
            log(f"  {asset}: {verb}…")
            asset_id, revision = upload(os.path.join(export_dir, f"{asset}.fbx"), f"{kit}_{asset}", entry.get("assetId"))
            # Before the download, which can fail: the next run then goes on from this upload instead
            # of making a second asset. The empty hashes keep `make kits-check` failing until it has.
            lock["assets"][asset] = {
                "assetId": asset_id,
                "revision": revision,
                "hash": "",
                "geometry": meta["geometry"],
                "effects": "",
                "rbxmx": "",
            }
            write_lock(kit, lock)
            fetched = fetched_path(fetched_dir, asset, asset_id, revision)
            fetch(asset_id, fetched, fetch_mode)
        command = ["lune", "run", "scripts/build-kit.luau", "assemble", kit, os.path.join(export_dir, f"{asset}.json"),
                   fetched, os.path.relpath(rbxmx, ROOT).replace(os.sep, "/")]
        if effects:
            command.append(os.path.relpath(effects_path, ROOT).replace(os.sep, "/"))
        result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True)
        if result.returncode != 0:
            raise KitError(f"assembling {kit}/{asset} failed: {(result.stderr or result.stdout).strip()}")
        lock["assets"][asset] = {
            "assetId": asset_id,
            "revision": revision,
            "hash": meta["hash"],
            "geometry": meta["geometry"],
            "effects": effects,
            "rbxmx": sha256_file(rbxmx),
        }
        write_lock(kit, lock)
        log(f"  {asset}: asset {asset_id} v{revision} -> {os.path.relpath(rbxmx, ROOT)}")

    # An asset deleted in Blender leaves the game too. Its Roblox asset stays: Open Cloud cannot
    # delete one, and an old place version may still reference it.
    for asset in sorted(set(lock["assets"]) - set(exported)):
        stale = os.path.join(KITS_DIR, kit, f"{asset}.rbxmx")
        if os.path.isfile(stale):
            os.remove(stale)
        del lock["assets"][asset]
        write_lock(kit, lock)
        changed += 1
        log(f"  {asset}: removed (no longer in the .blend)")

    log(f"kit {kit}: {len(exported)} asset(s), {changed} changed")
    return changed


def kits_on_disk(only):
    blends = sorted(glob.glob(os.path.join(BLEND_DIR, "*.blend")))
    kits = {os.path.splitext(os.path.basename(p))[0]: p for p in blends}
    if only:
        if only not in kits:
            raise KitError(f"no blender/kits/{only}.blend (kits: {', '.join(kits) or 'none'})")
        return {only: kits[only]}
    return kits


def run_post_steps():
    """What every kit change implies: the files are consistent, and the Lobby warms the meshes."""
    for command in (["lune", "run", "scripts/build-kit.luau", "check"], ["lune", "run", "scripts/build-run-content.luau"]):
        result = subprocess.run(command, cwd=ROOT)
        if result.returncode != 0:
            raise KitError(f"{' '.join(command)} failed")


def build(args):
    total = 0
    for kit, path in kits_on_disk(args.kit).items():
        total += build_kit(kit, path, args.force, args.fetch, args.reassemble)
    run_post_steps()
    return total


def lint(args):
    """Runs blender/kits/lint_kit.py over each kit, strict: a coplanar overlap fails it."""
    failed = []
    for kit, path in kits_on_disk(args.kit).items():
        log(f"kit {kit}: linting")
        result = subprocess.run(blender_script(path, LINTER, "--strict"), cwd=ROOT)
        if result.returncode != 0:
            failed.append(kit)
    if failed:
        raise KitError(f"lint failed in {', '.join(failed)} (see above; docs/kits.md, \"Checks\")")


def watch(args):
    """Polls rather than using inotify/FSEvents: standard library only, and a .blend is saved a few
    times a minute at most. Blender writes `<file>@` and renames it over, so one save is one
    mtime change; waiting for the size to settle covers a slow disk anyway."""
    log("watching blender/kits/*.blend — save in Blender to rebuild that kit (Ctrl+C to stop)")
    seen = {kit: kit_mtime(kit, path) for kit, path in kits_on_disk(args.kit).items()}
    while True:
        time.sleep(1)
        for kit, path in kits_on_disk(args.kit).items():
            try:
                mtime = kit_mtime(kit, path)
            except FileNotFoundError:
                continue
            if seen.get(kit) == mtime:
                continue
            time.sleep(1)
            seen[kit] = kit_mtime(kit, path)
            try:
                build_kit(kit, path, False, args.fetch)
                run_post_steps()
                log(f"kit {kit}: done at {time.strftime('%H:%M:%S')}")
            except KitError as error:
                log(f"kit {kit}: FAILED — {error}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--kit", help="only this kit (the .blend name)")
    parser.add_argument("--force", action="store_true", help="re-upload every asset")
    parser.add_argument("--watch", action="store_true", help="rebuild a kit whenever its .blend is saved")
    parser.add_argument(
        "--reassemble", action="store_true", help="rewrite every asset without uploading (after build-kit.luau changes)"
    )
    parser.add_argument("--lint", action="store_true", help="check each kit for coplanar faces, no upload")
    parser.add_argument("--fetch", choices=("auto", "cloud", "studio"), default="auto")
    args = parser.parse_args()
    os.chdir(ROOT)
    load_dotenv()
    try:
        if args.lint:
            lint(args)
        elif args.watch:
            watch(args)
        else:
            build(args)
    except KitError as error:
        print(f"kits: {error}", file=sys.stderr)
        sys.exit(1)
    except KeyboardInterrupt:
        sys.exit(130)


if __name__ == "__main__":
    main()
