"""
Applet: Water Meter
Summary: Water use, 24 hours and 30 days
Description: The water meter's reading over the last 24 hours, scaled from
its low to its high, and gallons used each day for the last 30 days. Reads
the water_meter measurement in InfluxDB.
"""

load("http.star", "http")
load("humanize.star", "humanize")
load("render.star", "canvas", "render")
load("schema.star", "schema")
load("time.star", "time")

IS_2X = canvas.is2x()
SCALE = 2 if IS_2X else 1
WIDTH = 64 * SCALE
HEIGHT = 32 * SCALE

DEFAULT_DB = "sensor_data"
DEFAULT_TZ = "America/Chicago"

# One column per 12 minutes at 2x (120 columns), per 24 minutes at 1x.
POINTS = 60 * SCALE
BUCKET_SECONDS = 24 * 3600 // POINTS
DAYS = 30
CHART_WIDTH = 60 * SCALE
BAR_WIDTH = 3 if IS_2X else 1

# The meter is heard every few minutes; a reading is carried across gaps up to
# this long, and longer gaps (the gateway is down) are left blank.
MAX_GAP_SECONDS = 2 * 3600

FONT = "5x8" if IS_2X else "tom-thumb"
LABEL_HEIGHT = 8 if IS_2X else 6
LINE_HEIGHT = 22 if IS_2X else 9
BARS_HEIGHT = 24 if IS_2X else 10
SPACER = 2 if IS_2X else 1

LABEL_COLOR = "#888888"
VALUE_COLOR = "#ffffff"
LINE_COLOR = "#4fc3f7"
FILL_COLOR = "#0d4a6b"
BAR_COLOR = "#2e8bd7"
TODAY_COLOR = "#1d4f7a"

def main(config):
    tz = config.get("$tz") or DEFAULT_TZ
    url = config.str("url", "").strip()
    if url:
        if not valid_url(url):
            return render_message("InfluxDB URL should look like http://host:8086", "#ffa33a")
        data, error = fetch(url, influx_options(config), tz)
        if error:
            return render_message(error, "#ff4b3e")
    else:
        data = sample_data()
    return render.Root(child = layout(data))

def valid_url(url):
    """A URL http.get can parse. A bad one aborts the render, which Starlark
    cannot catch, and the settings page renders on every keystroke."""
    for scheme in ("http://", "https://"):
        if url.startswith(scheme):
            host = url[len(scheme):].split("/")[0]
            return host != "" and " " not in host
    return False

def influx_options(config):
    """Database and optional basic-auth credentials for InfluxDB queries."""
    options = {"db": config.str("database", "") or DEFAULT_DB}
    if config.str("username", ""):
        options["auth"] = (config.str("username", ""), config.str("password", ""))
    return options

def fetch(url, options, tz):
    now = time.now()
    end = (now.unix // BUCKET_SECONDS + 1) * BUCKET_SECONDS
    start = end - POINTS * BUCKET_SECONDS
    local = now.in_location(tz)

    # Local midnights from the day before the first bar through today.
    midnights = [
        time.time(year = local.year, month = local.month, day = local.day - DAYS + i, location = tz).unix
        for i in range(DAYS + 1)
    ]
    query = ";".join([
        "SELECT last(gallons) FROM water_meter WHERE time >= %ds AND time < %ds GROUP BY time(%ds) fill(none)" % (start - MAX_GAP_SECONDS, end, BUCKET_SECONDS),
        "SELECT first(gallons), last(gallons) FROM water_meter WHERE time >= %ds AND time < %ds GROUP BY time(1d) fill(none) tz('%s')" % (midnights[0], end, tz),
    ])
    kwargs = {"auth": options["auth"]} if "auth" in options else {}
    res = http.get(
        url.rstrip("/") + "/query",
        params = {"db": options["db"], "epoch": "s", "q": query},
        ttl_seconds = 60,
        **kwargs
    )
    if res.status_code in (401, 403):
        return None, "InfluxDB rejected the username or password"
    if res.status_code != 200:
        return None, "InfluxDB HTTP %d" % res.status_code
    results = res.json().get("results", [])
    for r in results:
        if r.get("error") == "not executed":
            # InfluxDB 1.x's whole answer to a multi-statement query on a missing database.
            return None, "No InfluxDB database \"%s\"" % options["db"]
        if r.get("error"):
            return None, r["error"]
    if len(results) != 2:
        return None, "Unexpected InfluxDB response"

    readings = {}
    for s in results[0].get("series", []):
        readings = {int(v[0]): v[1] for v in s["values"] if v[1] != None}
    by_day = {}
    for s in results[1].get("series", []):
        by_day = {int(v[0]): (v[1], v[2]) for v in s["values"] if v[1] != None}
    if not readings and not by_day:
        return None, "No water meter readings in the last %d days" % DAYS

    return {"points": bucket(readings, start), "days": daily_use(by_day, midnights)}, None

def bucket(readings, start):
    """The reading for each column, carried forward across short gaps; None where unknown."""
    last, last_t = None, None
    for t in sorted(readings):
        if t < start:
            last, last_t = readings[t], t
    points = []
    for i in range(POINTS):
        t = start + i * BUCKET_SECONDS
        if t in readings:
            last, last_t = readings[t], t
        elif last_t != None and t - last_t > MAX_GAP_SECONDS:
            last = None
        points.append(last)
    return points

def daily_use(by_day, midnights):
    """Gallons used each day, oldest first: from the previous day's last reading
    (or the day's first, when the day before has none) to the day's last; None
    for days with no readings."""
    days = []
    for i in range(1, len(midnights)):
        day = by_day.get(midnights[i])
        if not day:
            days.append(None)
            continue
        before = by_day.get(midnights[i - 1])
        days.append(max(0, day[1] - (before[1] if before else day[0])))
    return days

def sample_data():
    # A meter that counts in 50-gallon steps: showers in the morning, laundry and dishes in the evening.
    steps = {12: 1, 14: 2, 16: 1, 30: 1, 50: 1, 75: 2, 80: 1, 82: 2, 90: 1, 104: 1}
    reading = 627150
    points = []
    for i in range(POINTS):
        reading += 50 * steps.get(i * 120 // POINTS, 0)
        points.append(reading)
    days = [
        150,
        200,
        100,
        250,
        150,
        300,
        200,
        150,
        100,
        200,
        250,
        150,
        None,
        None,
        200,
        150,
        350,
        200,
        100,
        150,
        200,
        250,
        150,
        200,
        100,
        300,
        150,
        200,
        250,
        100,
    ]
    return {"points": points, "days": days}

def gallons(n):
    return humanize.comma(int(n)) + " gal"

def add(values):
    """Starlark has no sum()."""
    total = 0
    for v in values:
        total += v
    return total

def header(label, value):
    return render.Box(
        width = WIDTH,
        height = LABEL_HEIGHT,
        child = render.Row(
            expanded = True,
            main_align = "space_between",
            cross_align = "center",
            children = [
                render.Text(label, font = FONT, color = LABEL_COLOR),
                render.Text(value, font = FONT, color = VALUE_COLOR),
            ],
        ),
    )

def column(width, height, filled, top_color, fill_color):
    """A column `filled` pixels tall at the bottom of `height`; its top pixel in top_color."""

    # A Box with zero height fills its parent instead, so empty parts are left out.
    children = []
    if filled < height:
        children.append(render.Box(width = width, height = height - filled))
    if filled > 0:
        children.append(render.Box(width = width, height = 1, color = top_color))
    if filled > 1:
        children.append(render.Box(width = width, height = filled - 1, color = fill_color))
    return render.Column(children = children)

def line_chart(points, height):
    """The meter reading per column, scaled from the period's low (one pixel) to its high (full height)."""
    known = [p for p in points if p != None]
    lo = min(known) if known else 0
    hi = max(known) if known else 0
    columns = []
    for p in points:
        if p == None:
            filled = 0
        elif hi > lo:
            filled = 1 + int((p - lo) * (height - 1) / (hi - lo) + 0.5)
        else:
            filled = 1
        columns.append(column(1, height, filled, LINE_COLOR, FILL_COLOR))
    return render.Row(children = columns)

def bar_chart(days, height):
    known = [d for d in days if d != None]
    peak = max(known) if known else 0
    bars = []
    for i, d in enumerate(days):
        color = TODAY_COLOR if i == len(days) - 1 else BAR_COLOR
        filled = int(d * height / peak + 0.5) if d and peak > 0 else 0
        bars.append(render.Padding(
            pad = (0, 0, 0 if i == len(days) - 1 else 1, 0),
            child = column(BAR_WIDTH, height, filled, color, color),
        ))
    return render.Row(children = bars)

def layout(data):
    known = [p for p in data["points"] if p != None]
    day_use = gallons(known[-1] - known[0]) if known else "--"
    month = [d for d in data["days"] if d != None]
    month_use = gallons(add(month)) if month else "--"
    margin = (WIDTH - CHART_WIDTH) // 2
    return render.Column(children = [
        header("24 hours" if IS_2X else "24h", day_use),
        render.Padding(pad = (margin, 0, 0, 0), child = line_chart(data["points"], LINE_HEIGHT)),
        render.Box(width = WIDTH, height = SPACER),
        header(("%d days" if IS_2X else "%dd") % DAYS, month_use),
        render.Padding(pad = (margin, 0, 0, 0), child = bar_chart(data["days"], BARS_HEIGHT)),
    ])

def render_message(text, color):
    return render.Root(child = render.Box(child = render.WrappedText(text, color = color, align = "center", width = WIDTH)))

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Text(
                id = "url",
                name = "InfluxDB URL",
                desc = "e.g. http://192.168.1.10:8086. Leave empty for sample data.",
                icon = "server",
            ),
            schema.Text(
                id = "database",
                name = "Database",
                desc = "The database with the water_meter measurement.",
                icon = "database",
                default = DEFAULT_DB,
            ),
            schema.Text(
                id = "username",
                name = "Username",
                desc = "Only if InfluxDB has authentication on: a user that can read the database.",
                icon = "user",
            ),
            schema.Text(
                id = "password",
                name = "Password",
                desc = "Password for that user.",
                icon = "key",
                secret = True,
            ),
        ],
    )
