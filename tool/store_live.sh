#!/usr/bin/env bash
# Live store screenshots: runs the real app on simulators/emulators against a real printer, navigates through the
# scenes (tool/store_live/driver.dart) and saves the device screenshots to misc/store_live/<device>/.
#
#   tool/store_live.sh                       # all devices
#   tool/store_live.sh -d iphone-6.9,android-phone
#   tool/store_live.sh -s dashboard,files    # only some scenes
#   tool/store_live.sh -p http://printer.local -p2 http://printer2.local   # main printer, 2nd one for the overview
#   tool/store_live.sh -l de                 # app language
#   tool/store_live.sh --keep-print          # leave the dummy print running afterwards
#   tool/store_live.sh --reset-machines      # delete the app's other machines on the devices (clean overview)
#   tool/store_live.sh --list
#
# The printers default to STORE_PRINTER and STORE_PRINTER2, which tool/store_live/local.env (gitignored) can set:
#   STORE_PRINTER=http://printer.local
#   STORE_PRINTER2=http://printer2.local
set -euo pipefail
cd "$(dirname "$0")/.."

ANDROID_SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$HOME/development/sdks/android}}"
ADB="$ANDROID_SDK/platform-tools/adb"
EMULATOR="$ANDROID_SDK/emulator/emulator"

# id | platform | simulator name or AVD | note
DEVICES=(
  "iphone-6.9|ios|iPhone 17 Pro Max|App Store 6.9\" (1320x2868)"
  "iphone-6.3|ios|iPhone 17 Pro|App Store 6.3\" (1206x2622)"
  "ipad-13|ios|iPad Pro 13-inch (M5)|App Store 13\" iPad (2064x2752)"
  "duo|ios|iPhone Duo|iPhone Duo inner display (unfolded, landscape)"
  "duo-cover|ios|iPhone Duo|iPhone Duo cover display (folded, portrait)"
  "android-phone|android|Pixel_8a_GP|Play Store phone"
  "android-tablet|android|Pixel_Tablet|Play Store 10\" tablet"
)

if [[ -f tool/store_live/local.env ]]; then
  # shellcheck disable=SC1091
  source tool/store_live/local.env
fi
printer="${STORE_PRINTER:-}"
printer2="${STORE_PRINTER2:-}"
selected="iphone-6.9,android-phone"
scenes=""
lang="en"
keep_print=0
reset_machines=0
out_root="misc/store_live"

while [[ $# -gt 0 ]]; do
  case "$1" in
    -d) selected="$2"; shift 2 ;;
    -s) scenes="$2"; shift 2 ;;
    -p) printer="$2"; shift 2 ;;
    -p2) printer2="$2"; shift 2 ;;
    -l) lang="$2"; shift 2 ;;
    --keep-print) keep_print=1; shift ;;
    --reset-machines) reset_machines=1; shift ;;
    -o) out_root="$2"; shift 2 ;;
    --all) selected="$(printf '%s\n' "${DEVICES[@]}" | cut -d'|' -f1 | paste -sd, -)"; shift ;;
    --list) printf '%s\n' "${DEVICES[@]}" | awk -F'|' '{printf "%-16s %-8s %-24s %s\n", $1, $2, $3, $4}'; exit 0 ;;
    -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
    *) echo "Unknown option $1" >&2; exit 1 ;;
  esac
done

if [[ -z "$printer" || -z "$printer2" ]]; then
  echo "No printers: pass -p and -p2, or set STORE_PRINTER and STORE_PRINTER2 (e.g. in tool/store_live/local.env)" >&2
  exit 1
fi

log() { echo "[store_live] $*"; }

# The "printing" scene starts a dummy print (tool/store_live/assets, only dwells) and heats the bed to 60 °C.
# Stop both on exit without
# CANCEL_PRINT, whose macro would retract and park; never touches any other print.
stop_dummy_print() {
  [[ "$keep_print" == 1 ]] && return
  local state
  state="$(curl -sf -m 5 "$printer/printer/objects/query?print_stats&extruder=target&heater_bed=target" | python3 -c "
import json,sys; s=json.load(sys.stdin)['result']['status']; p=s['print_stats']
print(p['filename'] if p['state'] in ('printing','paused') else '-', s['extruder']['target'], s['heater_bed']['target'])" 2>/dev/null || true)"
  read -r file ext bed <<<"$state"
  if [[ "$file" == voron_design_cube_v6_PLA_35m3s.gcode ]]; then
    log "stopping the dummy print"
    curl -sf -m 5 -X POST "$printer/printer/gcode/script?script=SDCARD_RESET_FILE" >/dev/null || true
  fi
  # Heaters only when they still have the tool's targets and no other print runs.
  if [[ "$file" == - || "$file" == voron_design_cube_v6_PLA_35m3s.gcode ]] && [[ "$ext" == 200.0 || "$bed" == 60.0 ]]; then
    log "turning the heaters off"
    curl -sf -m 5 -X POST "$printer/printer/gcode/script?script=M104%20S0" >/dev/null || true
    curl -sf -m 5 -X POST "$printer/printer/gcode/script?script=M140%20S0" >/dev/null || true
  fi
}
trap stop_dummy_print EXIT

ios_udid() { # "<udid> <os version>", newest runtime first
  xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
for rt in sorted(d, reverse=True):
  for dev in d[rt]:
    if dev['name']==sys.argv[1]:
      print(dev['udid'], rt.rsplit('.',1)[-1].split('-',1)[1].replace('-','.')); sys.exit()
" "$1"
}

boot_ios() {
  local udid="$1"
  xcrun simctl bootstatus "$udid" -b >/dev/null
  # System language (lock screen, system prompts) = the run's language; needs a reboot when it changes.
  local region current
  case "$lang" in en) region=US ;; pt) region=BR ;; zh) region=CN ;; *) region="$(echo "$lang" | tr '[:lower:]' '[:upper:]')" ;; esac
  current="$(xcrun simctl spawn "$udid" defaults read -g AppleLocale 2>/dev/null || true)"
  if [[ "$current" != "${lang}_$region" ]]; then
    log "setting the simulator language to ${lang}_$region (reboot)"
    xcrun simctl spawn "$udid" defaults write -g AppleLanguages -array "$lang"
    xcrun simctl spawn "$udid" defaults write -g AppleLocale "${lang}_$region"
    xcrun simctl shutdown "$udid"
    xcrun simctl bootstatus "$udid" -b >/dev/null
  fi
  xcrun simctl status_bar "$udid" override --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --operatorName '' --batteryState charged --batteryLevel 100
}

boot_android() { # prints the adb serial
  local avd="$1" serial
  serial="$(android_serial "$avd")"
  if [[ -z "$serial" ]]; then
    "$EMULATOR" -avd "$avd" -no-snapshot-save -no-boot-anim >/dev/null 2>&1 &
    for _ in $(seq 1 120); do
      serial="$(android_serial "$avd")"
      [[ -n "$serial" ]] && break
      sleep 2
    done
  fi
  [[ -z "$serial" ]] && { echo "Emulator $avd did not start" >&2; exit 1; }
  until [[ "$("$ADB" -s "$serial" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == "1" ]]; do sleep 2; done
  # Swipe lock screen (no PIN) for the lock screen scene.
  "$ADB" -s "$serial" shell locksettings set-disabled false >/dev/null || true
  # The companion's progress bar notification is silent, which the lock screen hides by default.
  "$ADB" -s "$serial" shell settings put secure lock_screen_show_silent_notifications 1
  # The lock screen scenes wait a few minutes for the print, the display must not go dark meanwhile.
  "$ADB" -s "$serial" shell settings put system screen_off_timeout 1800000
  # System UI demo mode: fixed clock, full battery and signal, no notification icons.
  "$ADB" -s "$serial" shell settings put global sysui_demo_allowed 1
  local b="am broadcast -a com.android.systemui.demo -e command"
  "$ADB" -s "$serial" shell "$b enter" >/dev/null
  "$ADB" -s "$serial" shell "$b clock -e hhmm 0941" >/dev/null
  "$ADB" -s "$serial" shell "$b battery -e level 100 -e plugged false" >/dev/null
  "$ADB" -s "$serial" shell "$b network -e wifi show -e level 4 -e mobile show -e datatype lte -e level 4" >/dev/null
  "$ADB" -s "$serial" shell "$b notifications -e visible false" >/dev/null
  echo "$serial"
}

android_serial() { # serial of the running emulator with this AVD name
  local s
  for s in $("$ADB" devices | awk '/^emulator-/{print $1}'); do
    if [[ "$("$ADB" -s "$s" emu avd name 2>/dev/null | head -1 | tr -d '\r')" == "$1" ]]; then echo "$s"; return; fi
  done
}

IFS=',' read -ra wanted <<<"$selected"
for id in "${wanted[@]}"; do
  line="$(printf '%s\n' "${DEVICES[@]}" | grep "^$id|" || true)"
  [[ -z "$line" ]] && { echo "Unknown device $id (see --list)" >&2; exit 1; }
  IFS='|' read -r _ platform name _ <<<"$line"
  out="$out_root/$id"
  display=""
  os_version=""
  if [[ "$platform" == ios ]]; then
    read -r serial os_version <<<"$(ios_udid "$name")"
    [[ -z "$serial" ]] && { echo "No simulator named $name" >&2; exit 1; }
    log "$id: booting $name ($serial)"
    boot_ios "$serial"
    if [[ "$id" == duo || "$id" == duo-cover ]]; then
      # Inner display = the larger panel, cover = the smaller one (the simulator also lists 8K/720p virtual displays).
      display="$(xcrun simctl io "$serial" enumerate 2>/dev/null | python3 -c "
import re,sys
panels=[]
for block in sys.stdin.read().split('\\n\\n'):
  u=re.search(r'UUID: (\\S+)',block); w=re.search(r'Default width: (\\d+)',block); h=re.search(r'Default height: (\\d+)',block)
  if u and w and h:
    w,h=int(w.group(1)),int(h.group(1))
    if max(w,h)>4000 or min(w,h)<1000: continue
    panels.append((w*h,u.group(1)))
panels.sort()
print((panels[0] if sys.argv[1]=='duo-cover' else panels[-1])[1] if panels else '')" "$id")"
      # Folding/unfolding can't be scripted: the display we need must be on (the other one is black).
      probe="$(mktemp -d)"
      xcrun simctl io "$serial" screenshot --type=png --display="$display" "$probe/d.png" >/dev/null 2>&1
      sips -Z 32 -s format bmp "$probe/d.png" --out "$probe/d.bmp" >/dev/null
      if python3 -c "
import sys; d=open(sys.argv[1],'rb').read(); px=d[int.from_bytes(d[10:14],'little'):]  # 32 bit BGRA
sys.exit(0 if max(v for i,v in enumerate(px) if i%4!=3)<16 else 1)" "$probe/d.bmp"; then
        rm -rf "$probe"
        if [[ "$id" == duo ]]; then how="inner display is off: unfold it and turn it to landscape"
        else how="cover display is off: fold it (portrait)"; fi
        echo "The Duo's $how in DeviceHub, then run again." >&2
        exit 1
      fi
      rm -rf "$probe"
    fi
  else
    log "$id: booting $name"
    serial="$(boot_android "$name")"
  fi
  # With --keep-app-running the app stays installed (keeps the iOS Live Activity permission), but a leftover app
  # process (e.g. woken by a push) keeps flutter drive from connecting, so stop it first.
  if [[ "$platform" == ios ]]; then
    xcrun simctl terminate "$serial" com.mobileraker.ios >/dev/null 2>&1 || true
  else
    "$ADB" -s "$serial" shell am force-stop com.mobileraker.android || true
    # Awake and unlocked (an aborted lock screen scene leaves it asleep), the app would not start properly otherwise.
    "$ADB" -s "$serial" shell input keyevent KEYCODE_WAKEUP || true
    "$ADB" -s "$serial" shell wm dismiss-keyguard || true
  fi
  log "$id: running app on $serial"
  STORE_PLATFORM="$platform" STORE_DEVICE="$serial" STORE_DISPLAY="$display" STORE_DEVICE_NAME="$name" STORE_DEVICE_OS="$os_version" STORE_OUT="$out" \
    STORE_PRINTER="$printer" STORE_PRINTER2="$printer2" STORE_SCENES="$scenes" STORE_LOCALE="$lang" STORE_RESET_MACHINES="$reset_machines" PATH="$ANDROID_SDK/platform-tools:$PATH" \
    flutter drive --target tool/store_live/app_main.dart --driver tool/store_live/driver.dart -d "$serial" \
    --no-pub --dart-define=STORE_SCREENSHOTS=true --keep-app-running
  log "$id: screenshots in $out"
done
