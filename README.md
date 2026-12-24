# PATH trains on Tidbyt

Shows the next PATH trains at Exchange Place and Newport (both directions) on a Tidbyt,
with line colors and arrival times. Data: the Port Authority's public RidePATH feed.

Three screens, 5 seconds each (Tidbyt shows an app for 15 s), all about getting from
Sable (200 Greene St) to NYC via the Harborside light rail and PATH:

1. **GO**: connections that line up: when to leave, the PATH train (line color + WTC/33S),
   where you change (NW = light rail north to Newport, EX = south to Exchange Place) and
   minutes waiting on the PATH platform. Green rows are in the "Goldilocks zone" (1-3 min
   wait: not too tight, not too long); longer waits are dimmed. The header counts down to
   the next green one, then says "GO NOW!". A gray "NEXT n MIN" means no green one is in sight.
2. **LEAVE hh:mm**: that trip step by step: light rail departure, PATH departure, and
   when you arrive in NYC.
3. **PATH > NYC**: the next NYC-bound PATH trains at Newport (NW) and Exchange Place (EX).

- Light rail times come from NJ Transit's published timetable (built into the app; no
  live light rail data). On New Year's, Memorial Day, July 4, Labor Day, Thanksgiving
  and Christmas it uses the weekend timetable.
- PATH times are live. Trains still upstream (Newark, Journal Square, Hoboken...) are
  projected forward by their running time, so connections show up to ~30 minutes ahead.
- Walking and transfer times are set at the top of the GO section in `path_trains.star`
  (`WALK_TO_LR`, `XFER`, `MIN_PATH_WAIT`, `SWEET_PATH_WAIT`, `MAX_PATH_WAIT`).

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

- **Work** (`drive/drive.star`, every 5 min, weekdays 6:00-9:15 except major holidays):
  drive time to work in current traffic, delay, when to leave to be there by 9:00, and when
  you'd arrive leaving now. Off until `TOMTOM_KEY`, `DRIVE_FROM` and `DRIVE_TO` ("lat,lon")
  are set in `/etc/path-tidbyt.env` (optional `DRIVE_VIA` pins the route). Keep addresses out
  of this public repo.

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
