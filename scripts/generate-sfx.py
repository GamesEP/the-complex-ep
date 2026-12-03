r"""
Generate mono 44.1 kHz Ogg Vorbis SFX assets under `assets/`.

Mirrors `scripts/generate-vfx-textures.py`: every cue is synthesized deterministically
with NumPy + SciPy DSP and encoded via FFmpeg (`libvorbis -q:a 5`, mono for clean 3D
spatialization in Roblox).

Run:
    python scripts/generate-sfx.py                  # generate all groups
    python scripts/generate-sfx.py --group flow     # player / enemies / bosses / flow / depth
    python scripts/generate-sfx.py --only ability-taunt.ogg

Then upload via `make sync-assets` (or `.\make.ps1 sync-assets`) to record their
Roblox asset IDs in `src/shared/core/Assets/AssetIds.json`.
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

LIB_DIR = Path(__file__).resolve().parent / "lib"
sys.path.insert(0, str(LIB_DIR))

from audio_dsp import SR, write_ogg  # noqa: E402
from sfx_bosses import BOSS_RECIPES  # noqa: E402
from sfx_depth import DEPTH_RECIPES  # noqa: E402
from sfx_enemies import ENEMY_RECIPES  # noqa: E402
from sfx_flow import FLOW_RECIPES  # noqa: E402
from sfx_player import PLAYER_RECIPES  # noqa: E402

OUT_DIR = Path(__file__).resolve().parent.parent / "assets"

GROUPS = {
    "player": PLAYER_RECIPES,
    "enemies": ENEMY_RECIPES,
    "bosses": BOSS_RECIPES,
    "flow": FLOW_RECIPES,
    "depth": DEPTH_RECIPES,
}


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate mono Ogg Vorbis SFX under assets/.")
    parser.add_argument("--group", choices=[*GROUPS.keys(), "all"], default="all")
    parser.add_argument("--only", help="Generate a single filename (e.g. ability-taunt.ogg)")
    args = parser.parse_args()

    selected: dict[str, object] = {}
    if args.group == "all":
        for recipes in GROUPS.values():
            selected.update(recipes)
    else:
        selected.update(GROUPS[args.group])

    if args.only:
        if args.only not in selected:
            print(f"error: unknown cue '{args.only}' in group '{args.group}'", file=sys.stderr)
            return 1
        selected = {args.only: selected[args.only]}

    total_bytes = 0
    for filename, fn in selected.items():
        samples = fn()  # type: ignore[operator]
        out_path = OUT_DIR / filename
        size = write_ogg(out_path, samples, sr=SR, quality=5)
        dur = len(samples) / SR
        total_bytes += size
        print(f"wrote assets/{filename} ({dur:.2f}s, {size} bytes)")

    print(f"generated {len(selected)} Ogg Vorbis SFX ({total_bytes / 1024:.1f} KiB total)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
