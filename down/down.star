"""
Shown in place of an app when it can't get its data (site unreachable, script error), so
the Tidbyt never keeps showing old times as if they were current. config: name, msg.
"""

load("render.star", "render")

def main(config):
    name = config.get("name", "DATA")
    msg = config.get("msg", "NO DATA. CHECK BEFORE YOU GO")
    return render.Root(child = render.Column(children = [
        render.Box(width = 64, height = 8, color = "#c00", child = render.Text(name + " DOWN", font = "tb-8", color = "#fff")),
        render.Padding(pad = (1, 2, 0, 0), child = render.WrappedText(msg, font = "tom-thumb", color = "#fcc", width = 62)),
    ]))
