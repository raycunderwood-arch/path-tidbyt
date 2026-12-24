#!/usr/bin/env bash
# Renders the apps and pushes them to the Tidbyt. The server's run.sh fetches this file from
# GitHub every 10 minutes and runs it on every timer tick (every 20 s), so edits here reach
# the server without logging in.
#
#   PATH (path_trains.star)  every tick     installation "pathtrains"
#   Ferry (ferry/ferry.star) every minute   installation "ferry"  (+ NY Waterway live times)
#   Weather (weather/...)    every 5 min    installation "weather"
#   Work (drive/drive.star)  every 5 min    installation "drive"  (weekday mornings only)
#
# One app failing doesn't stop the others; the script exits non-zero if PATH failed.
set -uo pipefail
APP_DIR="${APP_DIR:-/opt/path-tidbyt}"
WORK="${STATE_DIRECTORY:-/tmp}"
REPO_RAW="${REPO_RAW:-https://raw.githubusercontent.com/raycunderwood-arch/path-tidbyt/main}"
PIXLET="${PIXLET:-$APP_DIR/pixlet}"

# Keep a repo file up to date (every 10 min), keeping the last good copy if GitHub fails.
fetch() {
  local src="$1" dest="$WORK/$1"
  mkdir -p "$(dirname "$dest")"
  if [ ! -f "$dest" ] || [ -n "$(find "$dest" -mmin +10)" ]; then
    if curl -fsSL --max-time 10 "$REPO_RAW/$src" -o "$dest.new" && [ -s "$dest.new" ]; then
      mv "$dest.new" "$dest"
    else
      rm -f "$dest.new"
      touch -c "$dest"  # don't hammer GitHub while it's down
    fi
  fi
  [ -f "$dest" ]
}

# True if app $1 hasn't been pushed for at least $2 seconds.
due() {
  local stamp="$WORK/.$1.pushed"
  [ ! -f "$stamp" ] || [ $(( $(date +%s) - $(stat -c %Y "$stamp") )) -ge "$2" ]
}

# render_push <name> <star file> <installation id> <label for the DOWN screen> [key=value ...]
# If the app can't render (its site is unreachable, say), push a red "<label> DOWN" screen
# instead, so the Tidbyt never keeps showing old times as if they were current.
render_push() {
  local out="$WORK/$1.webp" ok=0
  if "$PIXLET" render "$2" "${@:5}" -o "$out"; then
    ok=1
  else
    echo "render failed: $1" >&2
    fetch down/down.star && "$PIXLET" render "$WORK/down/down.star" "name=$4" -o "$out" || return 1
  fi
  "$PIXLET" push --api-token "$TIDBYT_API_TOKEN" --installation-id "$3" "$TIDBYT_DEVICE_ID" "$out" || { echo "push failed: $1" >&2; return 1; }
  touch "$WORK/.$1.pushed"
  [ $ok = 1 ]
}

status=0
render_push path "$WORK/path_trains.star" pathtrains PATH || status=1

# NY Waterway's live departure board for Paulus Hook, as "BPT:5,P11:12" (minutes from now).
# Prints nothing and fails if the tracker can't be read; the ferry app then says so.
ferry_live() {
  curl -fsS --max-time 8 "https://nywaterway.connexionz.net/rtt/public/utility/file.aspx?contenttype=SQLXML&Name=RoutePositionET.xml&PlatformTag=17" |
    python3 -c '
import sys, xml.etree.ElementTree as ET
root = ET.fromstring(sys.stdin.read())
if root.tag != "RoutePositionET":
    sys.exit(1)
out = []
for d in root.iter("Destination"):
    n = d.get("Name", "").lower()
    code = "BPT" if ("brookfield" in n or "bpt" in n or "wfc" in n) else "P11" if ("pier 11" in n or "wall" in n) else "W39" if ("39" in n or "midtown" in n) else ""
    for t in d.iter("Trip"):
        eta = t.get("ETA", "")
        if code and eta.isdigit():
            out.append("%s:%s" % (code, eta))
print(",".join(out))
'
}

if due ferry 55 && fetch ferry/ferry.star; then
  at=$(date +%s)
  if live=$(ferry_live); then
    render_push ferry "$WORK/ferry/ferry.star" ferry FERRY live_ok=1 "live_at=$at" "live=$live" || true
  else
    render_push ferry "$WORK/ferry/ferry.star" ferry FERRY live_ok=0 || true
  fi
fi
if due weather 295 && fetch weather/weather.star; then
  render_push weather "$WORK/weather/weather.star" weather WEATHER || true
fi

# Drive to work: only with TOMTOM_KEY, DRIVE_FROM and DRIVE_TO set, on weekday mornings.
LOCAL_TZ='EST5EDT,M3.2.0,M11.1.0'
work_morning() {
  local dow md hm m d
  read -r dow md hm <<< "$(TZ="$LOCAL_TZ" date '+%u %m%d %H%M')"
  m=${md:0:2} d=$((10#${md:2}))
  [ "$dow" -le 5 ] && [ $((10#$hm)) -ge 600 ] && [ $((10#$hm)) -lt 915 ] || return 1
  case "$md" in 0101|0704|1225) return 1 ;; esac
  case "$m$dow" in
    051) [ $d -lt 25 ] ;;               # Memorial Day
    091) [ $d -gt 7 ] ;;                # Labor Day
    114) [ $d -lt 22 ] || [ $d -gt 28 ] ;;  # Thanksgiving
  esac
}

# TomTom route summary as "travel_seconds delay_seconds". $1 = extra query parameters.
# The address goes to curl on stdin, so the key never shows in the process list.
drive_route() {
  printf 'url = "https://api.tomtom.com/routing/1/calculateRoute/%s:%s%s/json?key=%s&traffic=true&travelMode=car%s"\n' \
    "$DRIVE_FROM" "${DRIVE_VIA:+$DRIVE_VIA:}" "$DRIVE_TO" "$TOMTOM_KEY" "$1" |
    curl -fsS --max-time 6 -K - |
    python3 -c '
import sys, json
s = json.load(sys.stdin)["routes"][0]["summary"]
print(int(s["travelTimeInSeconds"]), int(s["trafficDelayInSeconds"]))
'
}

if [ -n "${TOMTOM_KEY:-}" ] && [ -n "${DRIVE_FROM:-}" ] && [ -n "${DRIVE_TO:-}" ]; then
  if work_morning; then
    if due drive 295 && fetch drive/drive.star; then
      args=()
      if cur=$(drive_route ""); then
        args=("travel=${cur% *}" "delay=${cur#* }")
        # Traffic builds through the morning, so also ask how long the trip takes near 9:00.
        by=$(TZ="$LOCAL_TZ" date '+%Y-%m-%dT08:55:00%:z')
        if later=$(drive_route "&arriveAt=$by"); then args+=("later=${later% *}"); fi
      fi
      # With no args the app fails on purpose, which shows "WORK DOWN".
      render_push drive "$WORK/drive/drive.star" drive WORK ${args[@]+"${args[@]}"} || true
    fi
  elif [ -f "$WORK/.drive.pushed" ]; then
    # Morning's over: take the screen out of the rotation.
    "$PIXLET" delete --api-token "$TIDBYT_API_TOKEN" "$TIDBYT_DEVICE_ID" drive && rm -f "$WORK/.drive.pushed"
  fi
fi
exit $status
