"""
NY Waterway ferries from Paulus Hook (nearest stop to Sable, 200 Greene St) into Manhattan.
Shows when to leave home for each of the next boats, where it goes and when it arrives.
Timetable from NY Waterway's published GTFS (valid through 2027); no live data.
"""

load("render.star", "render")
load("time.star", "time")

TZ = "America/New_York"

# Minutes to walk from Sable to the Paulus Hook ferry slip.
WALK = 9

# Short labels NY Waterway itself uses: Brookfield Place, Pier 11/Wall St, Midtown W 39th St.
DEST = {"BPT": "BPT", "P11": "P11", "W39": "W39"}
COLOR = {"BPT": "#00b2e6", "P11": "#85c557", "W39": "#ff0000"}

# Dates with no ferry service (from the timetable's exceptions).
NO_SERVICE = ["2026-12-25", "2027-12-25"]

# Departures from Paulus Hook: (minutes after midnight, destination, ride minutes).
WEEKDAY = [
    (360, "BPT", 7), (367, "BPT", 8), (367, "P11", 8), (375, "BPT", 7), (382, "BPT", 8),
    (390, "BPT", 7), (397, "BPT", 8), (397, "P11", 8), (405, "BPT", 7), (412, "BPT", 8),
    (420, "BPT", 7), (427, "BPT", 8), (427, "P11", 8), (435, "BPT", 7), (442, "BPT", 8),
    (450, "BPT", 7), (457, "BPT", 8), (457, "P11", 8), (465, "BPT", 7), (472, "BPT", 8),
    (480, "BPT", 7), (487, "BPT", 8), (487, "P11", 8), (495, "BPT", 7), (502, "BPT", 8),
    (510, "BPT", 7), (517, "BPT", 8), (517, "P11", 8), (525, "BPT", 7), (532, "BPT", 8),
    (540, "BPT", 7), (547, "P11", 8), (555, "BPT", 7), (570, "BPT", 7), (577, "P11", 8),
    (585, "BPT", 7), (600, "BPT", 7), (615, "BPT", 7), (630, "BPT", 7), (645, "BPT", 7),
    (660, "BPT", 7), (675, "BPT", 7), (690, "BPT", 7), (705, "BPT", 7), (720, "BPT", 7),
    (735, "BPT", 7), (750, "BPT", 7), (765, "BPT", 7), (780, "BPT", 7), (795, "BPT", 7),
    (810, "BPT", 7), (825, "BPT", 7), (840, "BPT", 7), (855, "BPT", 7), (870, "BPT", 7),
    (885, "BPT", 7), (900, "BPT", 7), (915, "BPT", 7), (922, "P11", 8), (930, "BPT", 7),
    (945, "BPT", 7), (952, "P11", 8), (960, "BPT", 7), (975, "BPT", 7), (982, "P11", 8),
    (990, "BPT", 7), (990, "W39", 20), (1005, "BPT", 7), (1012, "P11", 8), (1020, "BPT", 7),
    (1030, "W39", 20), (1035, "BPT", 7), (1042, "P11", 8), (1050, "BPT", 7), (1065, "BPT", 7),
    (1070, "W39", 20), (1072, "P11", 8), (1080, "BPT", 7), (1095, "BPT", 7), (1102, "P11", 8),
    (1110, "BPT", 7), (1110, "W39", 20), (1125, "BPT", 7), (1132, "P11", 8), (1140, "BPT", 7),
    (1150, "W39", 20), (1155, "BPT", 7), (1170, "BPT", 7), (1185, "BPT", 7), (1200, "BPT", 7),
    (1215, "BPT", 7), (1230, "BPT", 7), (1245, "BPT", 7), (1260, "BPT", 7), (1275, "BPT", 7),
    (1290, "BPT", 7), (1305, "BPT", 7), (1320, "BPT", 7), (1335, "BPT", 7), (1350, "BPT", 7),
    (1365, "BPT", 7),
]
WEEKEND = [
    (610, "BPT", 10), (640, "BPT", 10), (670, "BPT", 10), (700, "BPT", 10), (730, "BPT", 10),
    (760, "BPT", 10), (790, "BPT", 10), (820, "BPT", 10), (850, "BPT", 10), (880, "BPT", 10),
    (910, "BPT", 20), (940, "BPT", 20), (970, "BPT", 20), (1000, "BPT", 20), (1030, "BPT", 20),
    (1060, "BPT", 20), (1090, "BPT", 20), (1120, "BPT", 20), (1150, "BPT", 20),
    (1180, "BPT", 20),
]

# A boat counts as late once it's this many minutes behind the timetable.
LATE_AT = 3

def live_trips(config, now):
    """Live departures from NY Waterway's tracker, passed in by push.sh as
    live="BPT:5,P11:12,..." (minutes until departure) measured at live_at (unix seconds).
    Returns a list of (dest, departure time, live_at), or None if the live feed couldn't be read."""
    if config.get("live_ok", "") != "1":
        return None
    at = time.from_timestamp(int(config.get("live_at", "0") or "0"))
    out = []
    for item in config.get("live", "").split(","):
        if ":" not in item:
            continue
        dest, mins = item.split(":")
        if dest in DEST and mins.isdigit():
            out.append((dest, at + time.parse_duration("%sm" % mins), at))
    return out

def boats(now, live):
    local = now.in_location(TZ)
    trips = []
    for back in (0, 1):  # today, then tomorrow
        day = time.time(year = local.year, month = local.month, day = local.day, location = TZ) + time.parse_duration("%dh" % (24 * back))
        if day.format("2006-01-02") in NO_SERVICE:
            continue
        sched = WEEKEND if day.format("Mon") in ("Sat", "Sun") else WEEKDAY
        for mins, dest, ride in sched:
            trips.append(struct(dep = day + time.parse_duration("%dm" % mins), dest = dest, ride = ride))
    ride = {}
    for t in trips:
        ride[t.dest] = t.ride
    out = []
    if live:
        # The live tracker is the truth for the next 90 minutes: show its departures, and call a
        # boat late when it leaves 3+ min after the timetable slot it's closest to.
        at = live[0][2]
        for ldest, ldep, _ in live:
            near = None
            for t in trips:
                if t.dest == ldest and (near == None or abs((t.dep - ldep).minutes) < abs((near - ldep).minutes)):
                    near = t.dep
            delay = int((ldep - near).minutes) if near != None else 0
            out.append(struct(dep = ldep, dest = ldest, ride = ride.get(ldest, 8), late = delay if delay >= LATE_AT else 0))
        trips = [t for t in trips if t.dep > at + time.parse_duration("90m")]
    for t in trips:
        out.append(struct(dep = t.dep, dest = t.dest, ride = t.ride, late = 0))
    keep = []
    for t in out:
        leave = t.dep - time.parse_duration("%dm" % WALK)
        if leave >= now - time.parse_duration("30s"):
            keep.append(struct(leave = leave, dep = t.dep, dest = t.dest, late = t.late, arrive = t.dep + time.parse_duration("%dm" % t.ride)))
    out = keep
    return sorted(out, key = lambda b: b.leave.unix)

def hm(t):
    return t.in_location(TZ).format("3:04")

def row(b):
    if b.late:
        right = render.Text("+%dm" % b.late, font = "tom-thumb", color = "#f44")
    else:
        right = render.Text(hm(b.dep), font = "tom-thumb", color = "#aaa")  # when the boat sails
    return render.Row(
        expanded = True,
        main_align = "space_between",
        cross_align = "center",
        children = [
            render.Row(cross_align = "center", children = [
                render.Text(hm(b.leave), font = "tb-8", color = "#f44" if b.late else "#fc0"),
                render.Box(width = 2, height = 1),
                render.Box(width = 3, height = 6, color = COLOR[b.dest]),
                render.Box(width = 1, height = 1),
                render.Text(DEST[b.dest], font = "tb-8"),
            ]),
            right,
        ],
    )

def main(config):
    now = time.now()
    if config.get("now", ""):  # for previews/tests: pretend it's this unix time
        now = time.from_timestamp(int(config.get("now")))
    live = live_trips(config, now)
    upcoming = boats(now, live)[:3]
    if not upcoming:
        header, bg = "NO FERRIES", "#004d99"
    else:
        mins = int((upcoming[0].leave - now).minutes)
        first = upcoming[0].dep.in_location(TZ)
        if first.format("2006-01-02") != now.in_location(TZ).format("2006-01-02"):
            # No more boats today: say so, rather than showing tomorrow's times as if they were next.
            header, bg = "NEXT: " + first.format("Mon").upper() + (" AM" if first.hour < 12 else " PM"), "#555"
        elif mins <= 1:
            header, bg = "LEAVE NOW!", "#0a0"
        elif mins < 60:
            header, bg = "LEAVE IN %d MIN" % mins, "#004d99"
        else:
            header, bg = "LEAVE " + hm(upcoming[0].leave), "#004d99"
        if live == None and config.get("live_ok", "") == "0":
            bg = "#a60"  # live tracker unreachable: these are timetable times only
        elif [b for b in upcoming if b.late]:
            bg = "#c00"  # a boat is running late
    def bar(text):
        return render.Box(width = 64, height = 8, color = bg, child = render.Text(text, font = "tb-8", color = "#fff"))
    body = [row(b) for b in upcoming]
    if not header.startswith("LEAVE"):
        return render.Root(child = render.Column(children = [bar(header)] + body))
    # Flip the header between the countdown and the walk it already allows for:
    # 3 s "LEAVE IN 7 MIN", then 1.5 s "9 MIN WALK", repeated.
    frames = []
    for _ in range(4):
        frames += [render.Column(children = [bar(header)] + body)] * 6
        frames += [render.Column(children = [bar("%d MIN WALK" % WALK)] + body)] * 3
    return render.Root(delay = 500, child = render.Animation(children = frames))
