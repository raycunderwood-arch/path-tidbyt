"""
PATH train arrivals for Exchange Place and Newport.
Alternates between the two stations, showing the next trains (both directions),
each with its line color, destination and arrival time. Clock times (not countdowns)
stay correct between pushes, and trains whose time has passed are dropped.
"""

load("encoding/json.star", "json")
load("http.star", "http")
load("render.star", "render")
load("time.star", "time")

TZ = "America/New_York"

FEED_URL = "https://www.panynj.gov/bin/portauthority/ridepath.json"

STATIONS = [
    ("EXP", "EXCHANGE PL"),
    ("NEW", "NEWPORT"),
]

# Destination -> short label that fits the 64px screen.
SHORT = {
    "world trade center": "WTC",
    "33rd street": "33 ST",
    "33rd street via hoboken": "33/HOB",
    "hoboken": "HOBOKEN",
    "journal square": "JSQ",
    "journal square via hoboken": "JSQ/HOB",
    "newark": "NEWARK",
    "harrison": "HARRISON",
}

# Defaults; can be overridden with config (font=..., rows=...) for previews.
DEFAULT_FONT = "tb-8"
DEFAULT_ROWS = 3

# Pixel height of each font's line, used for sizing the color block and header.
FONT_HEIGHT = {
    "tom-thumb": 6,
    "tb-8": 8,
    "5x8": 8,
    "6x10": 10,
    "6x10-rounded": 10,
    "Dina_r400-6": 10,
}

def short_name(headsign):
    key = headsign.lower().strip()
    if key in SHORT:
        return SHORT[key]
    return headsign.upper()[:7]

def color_block(line_color, h):
    # lineColor is "4D92FB" or "4D92FB,FF9900" for trains running two lines.
    colors = ["#" + c.strip() for c in line_color.split(",") if c.strip()]
    if not colors:
        colors = ["#888"]
    if len(colors) == 1:
        return render.Box(width = 3, height = h, color = colors[0])
    top = h // 2 + h % 2
    return render.Column(children = [
        render.Box(width = 3, height = top, color = colors[0]),
        render.Box(width = 3, height = h - top, color = colors[1]),
    ])

def arrival_time(m, now):
    # Arrival = when the feed was updated + seconds to arrival from then.
    secs = int(m.get("secondsToArrival", "0") or "0")
    updated = m.get("lastUpdated", "")
    base = time.parse_time(updated) if updated else now
    return base + time.parse_duration("%ds" % secs)

def time_label(t):
    return t.in_location(TZ).format("3:04")

def trains_for(data, code, rows, now):
    trains = []
    for st in data.get("results", []):
        if st.get("consideredStation") != code:
            continue
        for dest in st.get("destinations", []):
            for m in dest.get("messages", []):
                at = arrival_time(m, now)
                if at < now - time.parse_duration("30s"):
                    continue  # already left
                trains.append(struct(
                    at = at,
                    secs = (at - now).seconds,
                    name = short_name(m.get("headSign", "?")),
                    color = m.get("lineColor", ""),
                ))
    return sorted(trains, key = lambda t: t.secs)[:rows]

def train_row(t, font):
    h = FONT_HEIGHT.get(font, 8)
    return render.Row(
        expanded = True,
        main_align = "space_between",
        cross_align = "center",
        children = [
            render.Row(
                cross_align = "center",
                children = [
                    color_block(t.color, h - 2),
                    render.Box(width = 2, height = 1),
                    render.Text(t.name, font = font),
                ],
            ),
            render.Text(time_label(t.at), font = font, color = "#fc0"),
        ],
    )

def station_frame(title, trains, font):
    h = FONT_HEIGHT.get(font, 8)
    rows = [
        render.Box(
            width = 64,
            height = h,
            color = "#004d99",
            child = render.Text(title, font = font, color = "#fff"),
        ),
    ]
    if not trains:
        rows.append(render.Padding(
            pad = (0, 6, 0, 0),
            child = render.Text("No trains", font = font, color = "#888"),
        ))
    if trains:
        rows.append(render.Column(children = [train_row(t, font) for t in trains]))
    return render.Column(children = rows)

def main(config):
    url = config.get("feed_url", FEED_URL)
    resp = http.get(url, ttl_seconds = 30)
    if resp.status_code != 200:
        return render.Root(child = render.Column(children = [
            render.Text("PATH", font = "tb-8", color = "#fc0"),
            render.Text("feed error %d" % resp.status_code, font = "tom-thumb"),
        ]))
    data = json.decode(resp.body())
    now = time.now()
    font = config.get("font", DEFAULT_FONT)
    rows = int(config.get("rows", str(DEFAULT_ROWS)))

    frames = [station_frame(title, trains_for(data, code, rows, now), font) for code, title in STATIONS]
    return render.Root(
        delay = 7500,  # each station shows for 7.5 seconds
        child = render.Animation(children = frames),
    )
