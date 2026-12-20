"""
Commute weather for Sable (200 Greene St, Jersey City) from the National Weather Service
(api.weather.gov, free, no key): temperature now, high/low over the next 12 hours, whether
you need an umbrella and when, and any active NWS warning in red. Problems getting the
forecast are shown on screen rather than old numbers.
"""

load("encoding/json.star", "json")
load("http.star", "http")
load("render.star", "render")
load("time.star", "time")

TZ = "America/New_York"
POINT = "40.7195,-74.0340"
# NWS forecast grid for that point (from api.weather.gov/points/40.7195,-74.0340).
HOURLY_URL = "https://api.weather.gov/gridpoints/OKX/32,42/forecast/hourly"
HEADERS = {"User-Agent": "(tidbyt-commute-weather)", "Accept": "application/geo+json"}

# Rain chance (%) at which to say "umbrella".
UMBRELLA_AT = 30

def get_json(url, ttl):
    resp = http.get(url, headers = HEADERS, ttl_seconds = ttl)
    if resp.status_code != 200:
        return None
    return json.decode(resp.body())

def bar(text, bg, fg = "#fff"):
    return render.Box(width = 64, height = 8, color = bg, child = render.Text(text, font = "tom-thumb", color = fg))

def problem(msg):
    return render.Root(child = render.Column(children = [
        bar("WEATHER", "#900"),
        render.Padding(pad = (1, 4, 0, 0), child = render.WrappedText(msg, font = "tom-thumb", color = "#f88", width = 62)),
    ]))

def hour_label(t):
    return t.in_location(TZ).format("3PM")

def main(config):
    hourly = get_json(HOURLY_URL, 600)
    if not hourly:
        return problem("Forecast service not responding")
    periods = hourly.get("properties", {}).get("periods", [])
    now = time.now()
    upcoming = [p for p in periods if time.parse_time(p["endTime"]) > now][:12]
    if not upcoming:
        return problem("Forecast is out of date")

    # Flag a stale forecast. NWS issues new ones a few times a day, so only complain
    # when it has gone much longer than usual.
    updated = hourly.get("properties", {}).get("updateTime", "")
    stale = updated and (now - time.parse_time(updated)) > time.parse_duration("18h")

    cur = upcoming[0]
    temps = [p["temperature"] for p in upcoming]
    rain = [(int((p.get("probabilityOfPrecipitation") or {}).get("value") or 0), p) for p in upcoming]
    wet = [r for r in rain if r[0] >= UMBRELLA_AT]

    # Active warnings/advisories for this spot.
    alerts = get_json("https://api.weather.gov/alerts/active?point=" + POINT, 300)
    events = []
    if alerts:
        for f in alerts.get("features", []):
            ev = f.get("properties", {}).get("event", "")
            if ev and ev not in events:
                events.append(ev)

    if events:
        name = events[0].upper().replace("WARNING", "WRN").replace("ADVISORY", "ADV").replace("STATEMENT", "STMT")
        if len(events) > 1:
            name = "%d: " % len(events) + name
        top = bar(name[:16], "#c00")
    elif stale:
        top = bar("FORECAST OLD", "#a60")
    elif not alerts:
        top = bar("ALERTS N/A", "#a60")
    else:
        top = bar("WEATHER", "#004d99")

    if wet:
        pct, p = wet[0]
        rain_row = render.Text("UMBRELLA %d%% %s" % (max([r[0] for r in wet]), hour_label(time.parse_time(p["startTime"]))), font = "tom-thumb", color = "#6cf")
    else:
        rain_row = render.Text("NO RAIN TIL " + hour_label(time.parse_time(upcoming[-1]["endTime"])), font = "tom-thumb", color = "#6c6")

    return render.Root(child = render.Column(children = [
        top,
        render.Row(cross_align = "end", children = [
            render.Text("%d°" % cur["temperature"], font = "6x10", color = "#fc0"),
            render.Box(width = 2, height = 1),
            render.Text(cur.get("shortForecast", "")[:10].upper(), font = "tom-thumb"),
        ]),
        render.Text("HI %d  LO %d" % (max(temps), min(temps)), font = "tom-thumb", color = "#ccc"),
        rain_row,
    ]))
