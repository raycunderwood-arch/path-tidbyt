"""
PATH train arrivals for Exchange Place and Newport.
First a "go now" screen: when to leave Sable for the Harborside light rail so that it
connects with a NYC-bound PATH at Exchange Place or Newport. Then alternates between the
two stations, showing the next trains (both directions),
each with its line color, destination and arrival time. Clock times (not countdowns)
stay correct between pushes, and trains whose time has passed are dropped.
"""

load("encoding/json.star", "json")
load("http.star", "http")
load("render.star", "render")
load("time.star", "time")

TZ = "America/New_York"

FEED_URL = "https://www.panynj.gov/bin/portauthority/ridepath.json"
ALERTS_URL = "https://www.panynj.gov/bin/portauthority/everbridge/incidents?status=All&department=Path"

# The feed updates about once a minute; older than this and the times can't be trusted.
STALE_AFTER = "3m"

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

# Hudson-Bergen Light Rail departures from Harborside, in minutes after midnight
# (values past 1440 run after midnight). From NJ Transit's published GTFS timetable
# (rail feed, Nov 2026). N = northbound to Newport, S = southbound to Exchange Place.
# Weekdays share one timetable; Saturday and Sunday share another.
HBLR_WEEKDAY_N = [
    287, 292, 307, 318, 325, 333, 337, 347, 352, 362, 366, 376, 380, 388, 392, 400, 402, 409,
    412, 414, 418, 423, 429, 433, 437, 443, 445, 451, 454, 458, 463, 467, 472, 474, 478, 481,
    487, 490, 493, 497, 502, 504, 512, 514, 518, 522, 527, 531, 535, 539, 541, 546, 553, 558,
    562, 570, 573, 580, 585, 591, 594, 605, 611, 622, 625, 633, 642, 653, 662, 673, 682, 693,
    702, 713, 722, 733, 742, 753, 762, 773, 782, 793, 802, 813, 822, 833, 842, 853, 862, 873,
    882, 893, 902, 913, 921, 931, 934, 939, 943, 946, 951, 953, 957, 965, 970, 971, 976, 983,
    986, 989, 996, 1002, 1004, 1008, 1013, 1017, 1021, 1025, 1029, 1032, 1035, 1038, 1045,
    1050, 1052, 1055, 1061, 1064, 1072, 1074, 1077, 1081, 1083, 1090, 1097, 1100, 1102, 1107,
    1113, 1118, 1121, 1124, 1131, 1136, 1142, 1147, 1153, 1158, 1161, 1163, 1172, 1179, 1182,
    1192, 1201, 1212, 1231, 1242, 1261, 1272, 1291, 1302, 1321, 1332, 1351, 1362, 1381, 1392,
    1411, 1422, 1441, 1452, 1471, 1482, 1501, 1512, 1531,
]
HBLR_WEEKDAY_S = [
    307, 313, 325, 328, 339, 341, 353, 356, 368, 370, 382, 384, 393, 397, 406, 408, 416, 420,
    428, 430, 435, 439, 442, 449, 452, 456, 463, 465, 472, 477, 481, 484, 486, 494, 496, 498,
    502, 509, 514, 516, 522, 524, 526, 530, 537, 541, 543, 551, 553, 557, 561, 565, 574, 576,
    581, 584, 590, 594, 597, 607, 614, 617, 634, 638, 647, 654, 662, 674, 682, 694, 702, 714,
    722, 734, 742, 754, 762, 774, 782, 794, 802, 814, 822, 834, 842, 854, 862, 874, 882, 894,
    902, 914, 920, 934, 937, 949, 951, 957, 959, 966, 969, 974, 977, 983, 985, 990, 992, 1000,
    1003, 1008, 1012, 1014, 1022, 1026, 1033, 1035, 1037, 1043, 1045, 1051, 1053, 1056, 1063,
    1065, 1073, 1075, 1077, 1084, 1086, 1094, 1096, 1099, 1102, 1106, 1110, 1117, 1121, 1123,
    1129, 1131, 1138, 1140, 1148, 1150, 1154, 1160, 1163, 1171, 1174, 1182, 1184, 1192, 1196,
    1206, 1212, 1220, 1230, 1240, 1242, 1260, 1272, 1290, 1302, 1320, 1332, 1350, 1362, 1380,
    1392, 1410, 1422, 1440, 1452, 1470, 1482, 1500, 1512, 1530, 1542, 1560, 1572,
]
HBLR_WEEKEND_N = [
    330, 346, 351, 366, 371, 386, 391, 406, 411, 426, 431, 446, 451, 466, 471, 486, 491, 506,
    511, 526, 531, 546, 551, 566, 571, 586, 591, 606, 611, 626, 631, 646, 651, 666, 671, 686,
    691, 706, 711, 726, 731, 746, 751, 766, 771, 786, 791, 806, 811, 826, 831, 846, 851, 866,
    871, 886, 891, 906, 911, 926, 931, 946, 951, 966, 971, 986, 991, 1006, 1011, 1026, 1031,
    1046, 1051, 1066, 1071, 1086, 1091, 1106, 1111, 1126, 1131, 1146, 1151, 1166, 1171, 1186,
    1191, 1206, 1211, 1226, 1231, 1246, 1251, 1266, 1271, 1286, 1291, 1306, 1311, 1326, 1331,
    1346, 1351, 1366, 1371, 1386, 1391, 1406, 1411, 1426, 1431, 1446, 1451, 1476, 1482, 1506,
    1516, 1546,
]
HBLR_WEEKEND_S = [
    352, 357, 372, 377, 392, 397, 412, 417, 432, 437, 452, 457, 472, 477, 492, 497, 512, 517,
    532, 537, 552, 557, 572, 577, 592, 597, 612, 617, 632, 637, 652, 657, 672, 677, 692, 697,
    712, 717, 732, 737, 752, 757, 772, 777, 792, 797, 812, 817, 832, 837, 852, 857, 872, 877,
    892, 897, 912, 917, 932, 937, 952, 957, 972, 977, 992, 997, 1012, 1017, 1032, 1037, 1052,
    1057, 1072, 1077, 1092, 1097, 1112, 1117, 1132, 1137, 1152, 1157, 1172, 1177, 1192, 1197,
    1212, 1217, 1232, 1237, 1252, 1257, 1272, 1277, 1292, 1297, 1312, 1317, 1332, 1337, 1352,
    1357, 1372, 1377, 1392, 1397, 1412, 1417, 1432, 1437, 1452, 1457, 1477, 1482, 1497, 1512,
    1522, 1542, 1552, 1572,
]

# ---- "Go now" screen: leave Sable, take the light rail from Harborside, catch a PATH to NYC.

# Minutes: Sable to the Harborside platform, and light rail platform to PATH platform.
WALK_TO_LR = 3
XFER = {"EXP": 4, "NEW": 5}

# Light rail ride from Harborside, in minutes.
LR_RIDE = {"EXP": 2, "NEW": 5}

# A connection "lines up" when the PATH leaves within this many minutes of you reaching
# its platform (so you aren't stuck waiting long).
MAX_PATH_WAIT = 8

# The "Goldilocks zone": you reach the PATH platform with at least MIN_PATH_WAIT minutes to
# spare (not too tight) and wait no more than SWEET_PATH_WAIT (not too long).
MIN_PATH_WAIT = 1
SWEET_PATH_WAIT = 3

# PATH ride from the transfer station into NYC, in minutes, by headsign.
NYC_RIDE = {
    ("NEW", "33rd street"): 15,
    ("NEW", "33rd street via hoboken"): 23,
    ("NEW", "world trade center"): 7,
    ("EXP", "world trade center"): 4,
}
LR_COLOR = "#008080"  # Hudson-Bergen Light Rail teal

# Where you change to PATH: northbound light rail to Newport, southbound to Exchange Place.
VIA = {"NEW": "NWPT", "EXP": "EXCH"}

GO_SHORT = {"33rd street": "33S", "33rd street via hoboken": "33S", "world trade center": "WTC"}

def is_holiday(day):
    """Major holidays, when the light rail runs its weekend timetable."""
    m, d, dow = day.month, day.day, day.format("Mon")
    if (m, d) in ((1, 1), (7, 4), (12, 25)):
        return True
    if m == 5 and dow == "Mon" and d > 24:  # Memorial Day: last Monday in May
        return True
    if m == 9 and dow == "Mon" and d <= 7:  # Labor Day: first Monday in September
        return True
    if m == 11 and dow == "Thu" and d >= 22 and d <= 28:  # Thanksgiving
        return True
    return False

def lr_departures(now_local):
    """Upcoming Harborside departures as (time, station code) pairs, today and early tomorrow."""
    midnight = time.time(
        year = now_local.year,
        month = now_local.month,
        day = now_local.day,
        location = TZ,
    )
    out = []
    for back in (1, 0):  # yesterday's after-midnight trips, then today's
        day_start = midnight - time.parse_duration("%dh" % (24 * back))
        weekend = day_start.format("Mon") in ("Sat", "Sun") or is_holiday(day_start)
        lists = [
            ("NEW", HBLR_WEEKEND_N if weekend else HBLR_WEEKDAY_N),
            ("EXP", HBLR_WEEKEND_S if weekend else HBLR_WEEKDAY_S),
        ]
        for code, mins in lists:
            for m in mins:
                if back == 1 and m < 1440:
                    continue
                out.append((day_start + time.parse_duration("%dm" % m), code))
    return out

# NYC-bound PATH trains that pass each transfer station, and where else to spot them earlier:
# (upstream station, minutes from there to here). Live times at upstream stations, shifted by
# the running time, see further ahead than the station's own feed (~10 min).
UPSTREAM = {
    ("EXP", "WTC"): [("EXP", 0), ("GRV", 3), ("NEW", 3), ("JSQ", 7), ("HOB", 7), ("HAR", 18), ("NWK", 20)],
    ("NEW", "WTC"): [("NEW", 0), ("HOB", 4)],
    ("NEW", "33S"): [("NEW", 0), ("GRV", 4), ("JSQ", 8)],
}

def live_nyc(data, station, now):
    """Live NYC-bound trains at a station, keyed by short destination."""
    out = []
    for st in data.get("results", []):
        if st.get("consideredStation") != station:
            continue
        for dest in st.get("destinations", []):
            if dest.get("label") != "ToNY":
                continue
            for m in dest.get("messages", []):
                head = m.get("headSign", "").lower().strip()
                name = GO_SHORT.get(head, short_name(head))
                out.append(struct(at = arrival_time(m, now), name = name, head = head, color = m.get("lineColor", "")))
    return out

def nyc_paths(data, code, now):
    """NYC-bound PATH trains leaving station `code`: live, plus projected from upstream."""
    trains = []
    for (target, dest), sources in UPSTREAM.items():
        if target != code:
            continue
        mine = []
        for src, mins in sources:
            for t in live_nyc(data, src, now):
                if t.name != dest:
                    continue
                at = t.at + time.parse_duration("%dm" % mins)
                # Skip if it's (probably) a train we already have from a closer station.
                dup = False
                for k in mine:
                    gap = (at - k.at).seconds
                    if gap < 150 and gap > -150:
                        dup = True
                        break
                if not dup and at >= now:
                    mine.append(struct(at = at, name = dest, head = t.head, color = t.color))
        trains.extend(mine)
    return sorted(trains, key = lambda t: t.at.unix)

def trip(leave, lr, ready, p, code):
    ride = NYC_RIDE.get((code, p.head), 15 if p.name == "33S" else 6)
    wait = int((p.at - ready).minutes)  # whole minutes standing on the PATH platform
    return struct(
        leave = leave,
        lr = lr,
        path = p,
        station = code,
        wait = wait,
        sweet = wait <= SWEET_PATH_WAIT,
        arrive = p.at + time.parse_duration("%dm" % ride),
    )

def connections(data, now):
    """Light rail + PATH trips that line up, earliest leave-by first."""
    paths = {code: nyc_paths(data, code, now) for code in ("EXP", "NEW")}
    found = []
    seen = {}
    for dep, code in lr_departures(now.in_location(TZ)):
        leave = dep - time.parse_duration("%dm" % WALK_TO_LR)
        if leave < now - time.parse_duration("30s") or leave > now + time.parse_duration("40m"):
            continue
        ready = dep + time.parse_duration("%dm" % (LR_RIDE[code] + XFER[code]))
        for p in paths[code]:
            if p.at - ready < time.parse_duration("%dm" % MIN_PATH_WAIT):
                continue  # too tight
            if p.at - ready > time.parse_duration("%dm" % MAX_PATH_WAIT):
                break
            key = "%s-%d" % (p.name, p.at.unix)
            if key not in seen:  # one row per PATH train: the latest light rail that makes it
                seen[key] = len(found)
                found.append(trip(leave, dep, ready, p, code))
            else:
                found[seen[key]] = trip(leave, dep, ready, p, code)
            break
    return sorted(found, key = lambda c: c.leave.unix)

def best_index(conns):
    """The trip to aim for: the next one in the Goldilocks zone, else the next one at all."""
    for i, c in enumerate(conns):
        if c.sweet:
            return i
    return 0

def go_row(c, font):
    """Leave time, PATH train, where you change, minutes on the PATH platform."""
    h = FONT_HEIGHT.get(font, 8)
    return render.Row(
        expanded = True,
        main_align = "space_between",
        cross_align = "center",
        children = [
            render.Row(
                cross_align = "center",
                children = [
                    render.Text(time_label(c.leave), font = font, color = "#0f0" if c.sweet else "#a80"),
                    render.Box(width = 2, height = 1),
                    color_block(c.path.color, h - 2),
                    render.Box(width = 1, height = 1),
                    render.Text(c.path.name, font = font, color = "#fff" if c.sweet else "#888"),
                ],
            ),
            render.Row(children = [
                render.Text(VIA_SHORT[c.station], font = font, color = "#aaa" if c.sweet else "#888"),
                render.Box(width = 2, height = 1),
                render.Text(str(c.wait), font = font, color = "#0f0" if c.sweet else "#888"),
            ]),
        ],
    )

def go_header(conns, now, font, flag = ""):
    h = FONT_HEIGHT.get(font, 8)
    if flag == "stale":
        return render.Box(width = 64, height = h, color = "#a60", child = render.Text("PATH DATA OLD", font = font, color = "#fff"))
    if not conns:
        text, bg = "GO TO NYC", "#004d99"
    else:
        best = conns[best_index(conns)]
        mins = int((best.leave - now).minutes)
        if not best.sweet:
            text, bg = "NEXT %d MIN" % max(mins, 0), "#444"
        elif mins <= 1:
            text, bg = "GO NOW!", "#0a0"
        else:
            text, bg = "GO IN %d MIN" % mins, "#004d99"
    if flag == "alert":
        bg = "#c00"  # PATH has a service alert: see the alert screen
    return render.Box(width = 64, height = h, color = bg, child = render.Text(text, font = font, color = "#fff"))

def go_frame(conns, now, font, flag = ""):
    """Screen 1: connections that line up, Goldilocks ones in green. Header counts to the next of those."""
    rows = [go_header(conns, now, font, flag)]
    if conns:
        best = best_index(conns)
        shown = conns[:3] if best < 3 else conns[:2] + [conns[best]]
        rows.append(render.Column(children = [go_row(c, font) for c in shown]))
    else:
        rows.append(render.Padding(pad = (0, 6, 0, 0), child = render.Text("No connection", font = font, color = "#888")))
    return render.Column(children = rows)

def step_row(color, label, t, font, tcolor = "#fc0"):
    h = FONT_HEIGHT.get(font, 8)
    left = [render.Text(label, font = font)]
    if color:
        left = [color_block(color, h - 2), render.Box(width = 2, height = 1)] + left
    return render.Row(
        expanded = True,
        main_align = "space_between",
        cross_align = "center",
        children = [render.Row(cross_align = "center", children = left), render.Text(time_label(t), font = font, color = tcolor)],
    )

def trip_frame(conns, now, font):
    """Screen 2: the trip to aim for, step by step."""
    h = FONT_HEIGHT.get(font, 8)
    if not conns:
        return None
    c = conns[best_index(conns)]
    lr_label = "LR " + VIA[c.station]  # light rail to the transfer station
    return render.Column(children = [
        render.Box(
            width = 64,
            height = h,
            color = "#0a0" if c.sweet and int((c.leave - now).minutes) <= 1 else "#004d99",
            child = render.Text("LEAVE " + time_label(c.leave), font = font, color = "#fff"),
        ),
        step_row(LR_COLOR.replace("#", ""), lr_label, c.lr, font),
        step_row(c.path.color, "TO " + c.path.name.replace("33S", "33ST"), c.path.at, font),
        step_row("", "ARRIVE", c.arrive, font, "#0f0"),
    ])

VIA_SHORT = {"NEW": "NW", "EXP": "EX"}

def nyc_frame(data, now, font):
    """Screen 3: next NYC-bound PATH trains at both transfer stations (live + projected)."""
    h = FONT_HEIGHT.get(font, 8)
    trains = []
    for code in ("NEW", "EXP"):
        for t in nyc_paths(data, code, now):
            trains.append(struct(at = t.at, color = t.color, label = t.name + " " + VIA_SHORT[code]))
    trains = sorted(trains, key = lambda t: t.at.unix)[:3]
    rows = [render.Box(width = 64, height = h, color = "#004d99", child = render.Text("PATH > NYC", font = font, color = "#fff"))]
    if trains:
        rows.append(render.Column(children = [step_row(t.color, t.label, t.at, font) for t in trains]))
    else:
        rows.append(render.Padding(pad = (0, 6, 0, 0), child = render.Text("No trains", font = font, color = "#888")))
    return render.Column(children = rows)

def alert_texts(url):
    """Active PATH service alerts (subject lines). None if the alert feed itself failed."""
    resp = http.get(url, ttl_seconds = 60)
    if resp.status_code != 200:
        return None
    body = json.decode(resp.body())
    out = []
    for a in body.get("data", []) or []:
        if type(a) != "dict":
            continue
        state = str(a.get("status", a.get("incidentStatus", "active"))).lower()
        if "clos" in state or "resolv" in state or "inactive" in state:
            continue
        msg = a.get("incidentMessage", {})
        if type(msg) != "dict":
            msg = {}
        text = ""
        for k in ("subject", "title", "preformattedMessage", "description", "message"):
            v = msg.get(k, a.get(k, ""))
            if type(v) == "string" and v.strip():
                text = v.strip()
                break
        out.append(text or "PATH service alert")
    return out

def feed_age(data, now):
    newest = None
    for st in data.get("results", []):
        for dest in st.get("destinations", []):
            for m in dest.get("messages", []):
                u = m.get("lastUpdated", "")
                if u:
                    t = time.parse_time(u)
                    if newest == None or t > newest:
                        newest = t
    return (now - newest) if newest != None else None

def alert_frame(texts):
    """Replaces the PATH > NYC screen while PATH has a service alert."""
    msg = texts[0]
    if len(texts) > 1:
        msg = "(%d) " % len(texts) + msg
    return render.Column(children = [
        render.Box(width = 64, height = 8, color = "#c00", child = render.Text("PATH ALERT", font = "tb-8", color = "#fff")),
        render.Padding(pad = (1, 1, 0, 0), child = render.WrappedText(msg[:80].upper(), font = "tom-thumb", color = "#fcc", width = 63)),
    ])

def main(config):
    url = config.get("feed_url", FEED_URL)
    resp = http.get(url, ttl_seconds = 10)
    if resp.status_code != 200:
        return render.Root(child = render.Column(children = [
            render.Box(width = 64, height = 8, color = "#c00", child = render.Text("PATH DOWN", font = "tb-8", color = "#fff")),
            render.Padding(pad = (1, 2, 0, 0), child = render.WrappedText("NO LIVE TIMES. CHECK BEFORE YOU GO", font = "tom-thumb", color = "#fcc", width = 62)),
        ]))
    data = json.decode(resp.body())
    now = time.now()
    font = config.get("font", DEFAULT_FONT)
    rows = int(config.get("rows", str(DEFAULT_ROWS)))

    age = feed_age(data, now)
    stale = age == None or age > time.parse_duration(STALE_AFTER)
    alerts = alert_texts(config.get("alerts_url", ALERTS_URL))
    flag = "stale" if stale else ("alert" if alerts else "")
    if stale:
        return render.Root(child = render.Column(children = [
            go_header([], now, font, "stale"),
            render.Padding(pad = (1, 2, 0, 0), child = render.WrappedText("NO NEW PATH TIMES. CHECK BEFORE YOU GO", font = "tom-thumb", color = "#fc8", width = 62)),
        ]))
    conns = connections(data, now)
    frames = [go_frame(conns, now, font, flag)]
    step = trip_frame(conns, now, font)
    if step:
        frames.append(step)
    if alerts:
        frames.append(alert_frame(alerts))
    else:
        frames.append(nyc_frame(data, now, font))
    return render.Root(
        delay = 5000,  # 3 screens x 5 s fills Tidbyt's 15 s per app
        child = render.Animation(children = frames),
    )
