"""
PATH train arrivals for Exchange Place and Newport.
Alternates between the two stations, showing the next 4 trains (both directions),
each with its line color, destination and minutes until arrival.
"""

load("encoding/json.star", "json")
load("http.star", "http")
load("render.star", "render")

FEED_URL = "https://www.panynj.gov/bin/portauthority/ridepath.json"

STATIONS = [
    ("EXP", "EXCHANGE PL"),
    ("NEW", "NEWPORT"),
]

# Destination -> short label that fits the 64px screen.
SHORT = {
    "world trade center": "WTC",
    "33rd street": "33 ST",
    "33rd street via hoboken": "33 ST/HOB",
    "hoboken": "HOBOKEN",
    "journal square": "JSQ",
    "journal square via hoboken": "JSQ/HOB",
    "newark": "NEWARK",
    "harrison": "HARRISON",
}

ROWS = 4
FONT = "tom-thumb"

def short_name(headsign):
    key = headsign.lower().strip()
    if key in SHORT:
        return SHORT[key]
    return headsign.upper()[:9]

def color_block(line_color):
    # lineColor is "4D92FB" or "4D92FB,FF9900" for trains running two lines.
    colors = ["#" + c.strip() for c in line_color.split(",") if c.strip()]
    if not colors:
        colors = ["#888"]
    if len(colors) == 1:
        return render.Box(width = 3, height = 5, color = colors[0])
    return render.Column(children = [
        render.Box(width = 3, height = 3, color = colors[0]),
        render.Box(width = 3, height = 2, color = colors[1]),
    ])

def minutes_label(seconds):
    if seconds < 60:
        return "NOW"
    return "%dm" % (seconds // 60)

def trains_for(data, code):
    trains = []
    for st in data.get("results", []):
        if st.get("consideredStation") != code:
            continue
        for dest in st.get("destinations", []):
            for m in dest.get("messages", []):
                secs = int(m.get("secondsToArrival", "0") or "0")
                trains.append(struct(
                    secs = secs,
                    name = short_name(m.get("headSign", "?")),
                    color = m.get("lineColor", ""),
                ))
    return sorted(trains, key = lambda t: t.secs)[:ROWS]

def train_row(t):
    return render.Row(
        expanded = True,
        main_align = "space_between",
        cross_align = "center",
        children = [
            render.Row(
                cross_align = "center",
                children = [
                    color_block(t.color),
                    render.Box(width = 2, height = 1),
                    render.Text(t.name, font = FONT),
                ],
            ),
            render.Text(minutes_label(t.secs), font = FONT, color = "#fc0"),
        ],
    )

def station_frame(title, trains):
    rows = [
        render.Box(
            width = 64,
            height = 7,
            color = "#004d99",
            child = render.Text(title, font = FONT, color = "#fff"),
        ),
    ]
    if not trains:
        rows.append(render.Padding(
            pad = (0, 6, 0, 0),
            child = render.Text("No trains", font = FONT, color = "#888"),
        ))
    if trains:
        rows.append(render.Padding(
            pad = (0, 1, 0, 0),
            child = render.Column(children = [train_row(t) for t in trains]),
        ))
    return render.Column(children = rows)

def main(config):
    url = config.get("feed_url", FEED_URL)
    resp = http.get(url, ttl_seconds = 30)
    if resp.status_code != 200:
        return render.Root(child = render.Column(children = [
            render.Text("PATH", font = FONT, color = "#fc0"),
            render.Text("feed error %d" % resp.status_code, font = FONT),
        ]))
    data = json.decode(resp.body())

    frames = [station_frame(title, trains_for(data, code)) for code, title in STATIONS]
    return render.Root(
        delay = 7500,  # each station shows for 7.5 seconds
        child = render.Animation(children = frames),
    )
