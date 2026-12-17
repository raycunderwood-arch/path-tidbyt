# PATH trains on Tidbyt

Shows the next PATH trains at Exchange Place and Newport (both directions) on a Tidbyt,
with line colors and minutes to arrival. Data: the Port Authority's public RidePATH feed.

A GitHub Actions job re-renders and pushes it every ~5 minutes, all day.

Repo secrets needed (Settings → Secrets and variables → Actions):
- `TIDBYT_API_TOKEN`: the key from the Tidbyt app (Settings → General → Get API key)
- `TIDBYT_DEVICE_ID`: the device ID shown on the same screen

Preview locally: `pixlet serve path_trains.star`

## Running on your own server (updates every 60s)

On an Ubuntu/Debian server with systemd, as root:

```bash
curl -fsSL https://raw.githubusercontent.com/raycunderwood-arch/path-tidbyt/main/install.sh | TIDBYT_API_TOKEN='your-key' bash
```

The server re-downloads `path_trains.star` from this repo hourly, so app changes pushed here reach the panel automatically.
