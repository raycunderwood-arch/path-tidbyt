# PATH trains on Tidbyt

Shows the next PATH trains at Exchange Place and Newport (both directions) on a Tidbyt,
with line colors and arrival times. Data: the Port Authority's public RidePATH feed.

Three screens, 5 seconds each (Tidbyt shows an app for 15 s), all about getting from
Sable (200 Greene St) to NYC via the Harborside light rail and PATH:

1. **GO**: every connection that lines up: when to leave (yellow), the PATH train
   (line color + WTC/33S) and where you change (NWPT = light rail north to Newport,
   EXCH = south to Exchange Place). Header counts down; green "GO NOW!" when it's time.
2. **LEAVE hh:mm**: the first connection step by step: light rail departure, PATH
   departure, and when you arrive in NYC.
3. **PATH > NYC**: the next NYC-bound PATH trains at Newport (NW) and Exchange Place (EX).

- Light rail times come from NJ Transit's published timetable (built into the app; no
  live light rail data). On New Year's, Memorial Day, July 4, Labor Day, Thanksgiving
  and Christmas it uses the weekend timetable.
- PATH times are live. Trains still upstream (Newark, Journal Square, Hoboken...) are
  projected forward by their running time, so connections show up to ~30 minutes ahead.
- Walking and transfer times are set at the top of the GO section in `path_trains.star`
  (`WALK_TO_LR`, `XFER`, `MAX_PATH_WAIT`).

A GitHub Actions job re-renders and pushes it every ~5 minutes, all day.

Repo secrets needed (Settings → Secrets and variables → Actions):
- `TIDBYT_API_TOKEN`: the key from the Tidbyt app (Settings → General → Get API key)
- `TIDBYT_DEVICE_ID`: the device ID shown on the same screen

Preview locally: `pixlet serve path_trains.star`

## Running on your own server (updates every 20s)

On an Ubuntu/Debian server with systemd, as root:

```bash
curl -fsSL https://raw.githubusercontent.com/raycunderwood-arch/path-tidbyt/main/install.sh | TIDBYT_API_TOKEN='your-key' bash
```

The server re-downloads `path_trains.star` and `push.sh` from this repo every 10 minutes, so app and push-script changes pushed here reach the server automatically (no login needed).

## More apps on the same server

`push.sh` also pushes two more apps, each its own slot in the Tidbyt rotation:

- **Ferry** (`ferry/ferry.star`, every minute): next NY Waterway boats from Paulus Hook
  (BPT = Brookfield Place, P11 = Pier 11/Wall St, W39 = Midtown). Header: "LEAVE IN 6 MIN" /
  "LEAVE NOW!", flipping to "9 MIN WALK" (already counted in). Each row: when to leave Sable (yellow, 9 min walk), pier, when the boat sails. Live departures from NY Waterway's tracker for the next
  90 minutes, the timetable (NY Waterway GTFS, valid through 2027) after that.
- **Weather** (`weather/weather.star`, every 5 min): National Weather Service temperature,
  12-hour high/low, umbrella call, and any active NWS warning in red.

## When something's wrong, it says so

- PATH service alert: the GO screen turns red and the third screen shows the alert.
- PATH times not updating (feed older than 3 min): amber "PATH DATA OLD".
- PATH site unreachable: red "PATH DOWN".
- Weather: red header for NWS warnings, amber if the forecast is very old or alerts can't
  be checked.
- Ferry: a boat 3+ min behind its timetable slot shows in red with "+5m" and the header
  turns red; amber header if NY Waterway's live tracker can't be reached (timetable times).
- Any app that can't get its data shows a red "<APP> DOWN" screen instead of old times.
- Not covered yet: light rail delays (timetable-only; live light rail needs an NJ Transit
  developer account).
