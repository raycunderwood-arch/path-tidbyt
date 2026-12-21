#!/usr/bin/env bash
# Renders the apps and pushes them to the Tidbyt. The server's run.sh fetches this file from
# GitHub every 10 minutes and runs it on every timer tick (every 20 s), so edits here reach
# the server without logging in.
#
#   PATH (path_trains.star)  every tick     installation "pathtrains"
#   Ferry (ferry/ferry.star) every minute   installation "ferry"  (+ NY Waterway live times)
#   Weather (weather/...)    every 5 min    installation "weather"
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
exit $status
