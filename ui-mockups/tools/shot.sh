#!/usr/bin/env bash
# Screenshot one state of one mockup at a device's exact pixel size.
#   tools/shot.sh <page.html> <device> <state> <out.png> [input]
# device: pc | hd | tablet | phone | phonexl | portrait      input: kbm | gamepad | touch
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
page="$1"; device="$2"; state="$3"; out="$4"; input="${5:-}"
case "$device" in
  pc) size=1280,720 ;; hd) size=1920,1080 ;; tablet) size=1024,768 ;;
  phone) size=667,375 ;; phonexl) size=844,390 ;; portrait) size=375,667 ;;
  *) echo "unknown device: $device" >&2; exit 2 ;;
esac
# A page writes its sections by hand or in a script, so the page is asked and not its source.
hash="device=$device&state=$state&bare=1"
[ -n "$input" ] && hash="$hash&input=$input"
chrome="$(command -v google-chrome || command -v chromium-browser || command -v chromium)"
profile="$(mktemp -d)"
trap 'rm -rf "$profile"' EXIT
# The page runs once: it is drawn, and its errors go to the log.
"$chrome" --headless=new --disable-gpu --hide-scrollbars --no-first-run \
  --user-data-dir="$profile" --window-size="$size" --virtual-time-budget=4000 \
  --enable-logging=stderr --screenshot="$out" "file://$here/$page#$hash" >/dev/null 2>"$profile/log" || {
  cat "$profile/log" >&2
  exit 1
}
if grep -q 'mockup: no state' "$profile/log"; then
  rm -f "$out"
  echo "unknown state: $state (in $page)" >&2
  exit 2
fi
echo "$out"
