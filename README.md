# PATH trains on Tidbyt

Shows the next PATH trains at Exchange Place and Newport (both directions) on a Tidbyt,
with line colors and minutes to arrival. Data: the Port Authority's public RidePATH feed.

A GitHub Actions job re-renders and pushes it every ~5 minutes during weekday commute hours
(about 6–9 AM and 4–7 PM Eastern, an hour later in summer), then removes it from the panel
so it never shows stale times. Edit the cron lines in `.github/workflows/push.yml` to change the hours.

Repo secrets needed (Settings → Secrets and variables → Actions):
- `TIDBYT_API_TOKEN`: the key from the Tidbyt app (Settings → General → Get API key)
- `TIDBYT_DEVICE_ID`: the device ID shown on the same screen

Preview locally: `pixlet serve path_trains.star`
