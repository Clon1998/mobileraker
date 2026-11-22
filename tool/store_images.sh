#!/usr/bin/env bash
# Store images in one go: captures fresh screenshots of the real app (tool/store_live.sh) and composes them in Shotsmith
# (misc/store_layout) into every store size, written to misc/store_layout/export/<target>/en/.
#
#   tool/store_images.sh                          # all devices: capture + export
#   tool/store_images.sh -d ipad-13,duo           # only these capture devices (and the targets made from them)
#   tool/store_images.sh -s dashboard,files       # only re-capture some scenes, then export everything
#   tool/store_images.sh --no-capture             # only compose/export the screenshots already there
#   tool/store_images.sh --no-export              # only capture
#   tool/store_images.sh --preview                # compose a quick overview per target into misc/store_layout/preview/
#
# Needs: the printers of tool/store_live.sh, and Shotsmith (SHOTSMITH_APP, default /Applications/Shotsmith.app). The
# first time, turn on "AI access (MCP)" in Shotsmith's inspector; the script waits for it.
set -euo pipefail
cd "$(dirname "$0")/.."

# Capture device -> store targets composed from its screenshots (see misc/store_layout/build_project.py).
ALL_DEVICES="iphone-6.9,iphone-6.3,ipad-13,duo,duo-cover,android-phone"
targets_of() {
  case "$1" in
    iphone-6.9) echo "iphone-6.9,iphone-6.5" ;;
    iphone-6.3) echo "iphone-6.3" ;;
    ipad-13) echo "ipad-13" ;;
    # The Duo target also shows the cover display (a Shotsmith view), so it needs both captures.
    duo|duo-cover) echo "duo-inner" ;;
    android-phone) echo "android-phone" ;;
    *) echo "" ;;
  esac
}

devices="$ALL_DEVICES"
scenes=""
capture=1
export_images=1
preview=0
capture_args=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -d) devices="$2"; shift 2 ;;
    -s) scenes="$2"; shift 2 ;;
    --no-capture) capture=0; shift ;;
    --no-export) export_images=0; shift ;;
    --preview) preview=1; shift ;;
    -p|-p2) capture_args+=("$1" "$2"); shift 2 ;;
    --reset-machines) capture_args+=("$1"); shift ;;
    -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
    *) echo "Unknown option $1" >&2; exit 1 ;;
  esac
done

log() { echo "[store_images] $*"; }
project="$PWD/misc/store_layout"

if [[ "$capture" == 1 ]]; then
  args=(-d "$devices")
  [[ -n "$scenes" ]] && args+=(-s "$scenes")
  tool/store_live.sh "${args[@]}" ${capture_args[@]+"${capture_args[@]}"}
fi

[[ "$export_images" == 0 ]] && exit 0

app="${SHOTSMITH_APP:-/Applications/Shotsmith.app}"
# Not installed: a release build in the Shotsmith repo (pnpm tauri build --bundles app).
dev_build="$HOME/development/rust-projects/shotsmith/src-tauri/target/release/bundle/macos/Shotsmith.app"
[[ -z "${SHOTSMITH_APP:-}" && ! -d "$app" && -d "$dev_build" ]] && app="$dev_build"
bin="$app/Contents/MacOS/shotsmith"
[[ -x "$bin" ]] || { echo "Shotsmith not found at $app (set SHOTSMITH_APP)" >&2; exit 1; }
if ! pgrep -qf "$bin"; then
  log "starting Shotsmith"
  open -a "$app" --args "$project"
fi

targets=""
IFS=',' read -ra wanted <<<"$devices"
for d in "${wanted[@]}"; do
  t="$(targets_of "$d")"
  [[ -n "$t" ]] && targets="${targets:+$targets,}$t"
done
targets="$(tr ',' '\n' <<<"$targets" | awk 'NF && !seen[$0]++' | paste -sd, -)"

if [[ "$preview" == 1 ]]; then
  mkdir -p "$project/preview"
  python3 -I tool/store_live/shotsmith_export.py "$bin" "$project" --targets "$targets" --preview "$project/preview"
else
  python3 -I tool/store_live/shotsmith_export.py "$bin" "$project" --targets "$targets"
fi
