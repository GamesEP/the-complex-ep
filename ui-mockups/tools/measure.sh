#!/usr/bin/env bash
# Print where one state of a design page puts every element tagged data-m="Name":
#   tools/measure.sh <page.html> <device> <state> [input]  >  html.txt
# One line per name: `Name x y w h`, in design units from the top-left of the room. The Luau screen
# gives its instances the same Names; tools/measure-studio.luau prints the same lines from a
# playtest, and `lune run scripts/compare-ui.luau html.txt studio.txt` shows what differs.
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
page="$1"; device="$2"; state="$3"; input="${4:-}"
case "$device" in
  pc) size=1280,720 ;; hd) size=1920,1080 ;; tablet) size=1024,768 ;;
  phone) size=667,375 ;; phonexl) size=844,390 ;; portrait) size=375,667 ;;
  *) echo "unknown device: $device" >&2; exit 2 ;;
esac
hash="device=$device&state=$state&bare=1&measure=1"
[ -n "$input" ] && hash="$hash&input=$input"
chrome="$(command -v google-chrome || command -v chromium-browser || command -v chromium)"
profile="$(mktemp -d)"
trap 'rm -rf "$profile"' EXIT
out="$("$chrome" --headless=new --disable-gpu --hide-scrollbars --no-first-run \
  --user-data-dir="$profile" --window-size="$size" --virtual-time-budget=5000 \
  --dump-dom "file://$here/$page#$hash" 2>/dev/null \
  | awk '/id="mk-measure"/{f=1; next} /<\/pre>/{f=0} f')"
if [ -z "$out" ]; then echo "measure: $page has no data-m element in state $state" >&2; exit 1; fi
if grep -q '^ERROR ' <<<"$out"; then grep '^ERROR ' <<<"$out" >&2; exit 1; fi
printf '%s\n' "$out"
