"""
Drive to work: time in current traffic, delay, when to leave, and arrival if you left now.
push.sh gets the times from TomTom and passes them in (seconds):
  travel = drive time now, delay = part of it due to traffic, later = drive time near 9:00.
"""

load("render.star", "render")
load("time.star", "time")

TZ = "America/New_York"
START = 9 * 60  # be at work by, minutes after midnight
PARKING = 5  # minutes from parking to being at work

# Minutes of traffic delay that turn the header yellow, then red.
SLOW = 5
BAD = 15

def row(label, value, color):
    return render.Row(
        expanded = True,
        main_align = "space_between",
        children = [render.Text(label, font = "tb-8"), render.Text(value, font = "tb-8", color = color)],
    )

def main(config):
    travel = int(config.get("travel", "0"))
    if travel <= 0:
        fail("no traffic data")
    delay = int(config.get("delay", "0")) // 60
    later = int(config.get("later", str(travel)))

    now = time.now().in_location(TZ)
    midnight = time.time(year = now.year, month = now.month, day = now.day, location = TZ)
    due = midnight + time.parse_duration("%dm" % START)

    # Plan on whichever is slower: traffic now, or what's expected closer to 9:00.
    leave = due - time.parse_duration("%ds" % (max(travel, later) + PARKING * 60))
    arrive = now + time.parse_duration("%ds" % (travel + PARKING * 60))

    bg = "#c00" if delay >= BAD else ("#a60" if delay >= SLOW else "#0a0")
    go = (leave - now).minutes <= 1
    return render.Root(child = render.Column(children = [
        render.Box(width = 64, height = 8, color = bg, child = render.Text("WORK %d MIN" % (travel // 60), font = "tb-8", color = "#fff")),
        row("TRAFFIC", "+%dm" % delay, "#f66" if delay >= BAD else ("#fc0" if delay >= SLOW else "#0f0")),
        row("LEAVE", "NOW" if go else leave.format("3:04"), "#f66" if go else "#fc0"),
        row("ARRIVE", arrive.format("3:04"), "#f66" if arrive > due else "#0f0"),
    ]))
