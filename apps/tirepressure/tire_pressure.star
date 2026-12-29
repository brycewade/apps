"""
Applet: Tire Pressure
Summary: A car's tire pressures
Description: The latest pressure from each of a car's four TPMS sensors,
colored by how far it is from the recommended pressure, read from InfluxDB.
Optionally shown only when a tire is outside the green range.
"""

load("http.star", "http")
load("render.star", "canvas", "render")
load("schema.star", "schema")
load("time.star", "time")

IS_2X = canvas.is2x()
SCALE = 2 if IS_2X else 1
WIDTH = 64 * SCALE
HEIGHT = 32 * SCALE

DEFAULT_DB = "sensor_data"
DEFAULT_MEASUREMENT = "tire_pressure"
KPA_PER_PSI = 6.894757

# Sensors report only when the car is near the receiver; older readings are ignored.
LOOKBACK_DAYS = 30

# (config key, label)
POSITIONS = [
    ("front_left", "Front left"),
    ("front_right", "Front right"),
    ("rear_left", "Rear left"),
    ("rear_right", "Rear right"),
]

STATUS_COLORS = {"green": "#3bd16f", "yellow": "#f2c230", "red": "#ff4b3e", "none": "#666666"}
NAME_COLOR = "#ffffff"
AGE_COLOR = "#888888"

# Top view of a car, front up: B body, G glass, L headlights, T tail lights, . nothing.
CAR_2X = [
    "...BBBBBBBB...",
    ".BBBBBBBBBBBB.",
    "BLLBBBBBBBBLLB",
    "BBBBBBBBBBBBBB",
    "BBBBBBBBBBBBBB",
    "BBBBBBBBBBBBBB",
    "BBBBBBBBBBBBBB",
    "BBBBBBBBBBBBBB",
    "BBBBBBBBBBBBBB",
    "BBBBBBBBBBBBBB",
    "BBBBBBBBBBBBBB",
    "BBBBBBBBBBBBBB",
    "BBGGGGGGGGGGBB",
    "BGGGGGGGGGGGGB",
    "BGGGGGGGGGGGGB",
    "BGGGGGGGGGGGGB",
    "BBBBBBBBBBBBBB",
    "BGBBBBBBBBBBGB",
    "BGBBBBBBBBBBGB",
    "BGBBBBBBBBBBGB",
    "BGBBBBBBBBBBGB",
    "BGBBBBBBBBBBGB",
    "BGBBBBBBBBBBGB",
    "BGBBBBBBBBBBGB",
    "BGBBBBBBBBBBGB",
    "BGBBBBBBBBBBGB",
    "BGBBBBBBBBBBGB",
    "BGBBBBBBBBBBGB",
    "BBBBBBBBBBBBBB",
    "BBGGGGGGGGGGBB",
    "BGGGGGGGGGGGGB",
    "BBGGGGGGGGGGBB",
    "BBBBBBBBBBBBBB",
    "BBBBBBBBBBBBBB",
    "BBBBBBBBBBBBBB",
    "BBBBBBBBBBBBBB",
    "BBBBBBBBBBBBBB",
    "BBBBBBBBBBBBBB",
    "BBBBBBBBBBBBBB",
    "BBBBBBBBBBBBBB",
    "BBBBBBBBBBBBBB",
    "BBBBBBBBBBBBBB",
    "BBBBBBBBBBBBBB",
    "BTTBBBBBBBBTTB",
    ".BBBBBBBBBBBB.",
    "..BBBBBBBBBB..",
]

CAR_1X = [
    ".BBBBB.",
    "BLBBBLB",
    "BBBBBBB",
    "BBBBBBB",
    "BBBBBBB",
    "BGGGGGB",
    "BGGGGGB",
    "BBBBBBB",
    "BGBBBGB",
    "BGBBBGB",
    "BGBBBGB",
    "BGBBBGB",
    "BBBBBBB",
    "BGGGGGB",
    "BBBBBBB",
    "BBBBBBB",
    "BBBBBBB",
    "BBBBBBB",
    "BBBBBBB",
    "BTBBBTB",
    ".BBBBB.",
]

CAR_COLORS = {"B": "#4a4a4a", "G": "#1c2f45", "L": "#c8c890", "T": "#7a2020"}

# Wheels sit outside the body; their rows count from the top of the art.
WHEEL_WIDTH = 3 if IS_2X else 1
WHEEL_HEIGHT = 10 if IS_2X else 5
WHEEL_TOPS = {"front": 4, "rear": 32} if IS_2X else {"front": 2, "rear": 14}

HEADER_HEIGHT = 10 if IS_2X else 6
NAME_FONT = "6x10" if IS_2X else "tom-thumb"
AGE_FONT = "5x8" if IS_2X else "tom-thumb"
NUMBER_FONT = "terminus-18" if IS_2X else "tb-8"
SIDE_WIDTH = 44 if IS_2X else 24
CAR_WIDTH = WIDTH - 2 * SIDE_WIDTH
BODY_HEIGHT = HEIGHT - HEADER_HEIGHT

def main(config):
    units = config.str("units", "psi")
    targets = {
        "front": parse_number(config.str("front_target", "")),
        "rear": parse_number(config.str("rear_target", "")),
    }
    tolerance = {
        "unit": config.str("tolerance_unit", "percent"),
        "yellow": parse_number(config.str("yellow_beyond", "5")),
        "red": parse_number(config.str("red_beyond", "10")),
    }
    sensors = {key: config.str(key, "").strip() for key, _ in POSITIONS}

    url = config.str("url", "").strip()
    if url:
        if not valid_url(url):
            return render_message("InfluxDB URL should look like http://host:8086", "#ffa33a")
        measurement = config.str("measurement", "").strip() or DEFAULT_MEASUREMENT
        for name in [measurement] + sensors.values():
            if not valid_id(name):
                return render_message("Use only letters, digits, - and _ in IDs", "#ffa33a")
        if not [s for s in sensors.values() if s]:
            return render_message("Set the sensor ID for each tire", "#ffa33a")
        readings, error = fetch(url, influx_options(config), measurement, sensors)
        if error:
            return render_message(error, "#ff4b3e")
    else:
        readings = sample_data()
        sample_target = 35.0 if units == "psi" else 240.0
        targets = {k: v if v != None else sample_target for k, v in targets.items()}

    tires = {}
    for key, _ in POSITIONS:
        reading = readings.get(key)
        target = targets["front" if key.startswith("front") else "rear"]
        if target != None and units == "kpa":
            target = target / KPA_PER_PSI
        tires[key] = {
            "psi": reading["psi"] if reading else None,
            "status": status(reading["psi"], target, tolerance) if reading else "none",
        }

    if config.bool("alerts_only", False) and not [t for t in tires.values() if t["status"] in ("yellow", "red")]:
        return []

    times = [r["time"] for r in readings.values() if r]
    age = age_text(time.now().unix - max(times)) if times else ""
    return render.Root(child = layout(config.str("name", ""), age, tires, units))

def valid_url(url):
    """A URL http.get can parse. A bad one aborts the render, which Starlark
    cannot catch, and the settings page renders on every keystroke."""
    for scheme in ("http://", "https://"):
        if url.startswith(scheme):
            host = url[len(scheme):].split("/")[0]
            return host != "" and " " not in host
    return False

def valid_id(text):
    """Measurement names and sensor IDs go into the query, so only plain ones are allowed."""
    return text.replace("-", "").replace("_", "").isalnum() or text == ""

def parse_number(text):
    """A positive number, or None when the setting is blank or not a number."""
    text = text.strip()
    if text == "" or text.count(".") > 1 or not text.replace(".", "").isdigit():
        return None
    return float(text)

def influx_options(config):
    """Database and optional basic-auth credentials for InfluxDB queries."""
    options = {"db": config.str("database", "") or DEFAULT_DB}
    if config.str("username", ""):
        options["auth"] = (config.str("username", ""), config.str("password", ""))
    return options

def fetch(url, options, measurement, sensors):
    """{position: {"psi": ..., "time": ...} or None} from each sensor's last reading."""
    ids = [s for s in sensors.values() if s]
    query = "SELECT last(pressure_psi) FROM \"%s\" WHERE time > now() - %dd AND (%s) GROUP BY \"sensor\"" % (
        measurement,
        LOOKBACK_DAYS,
        " OR ".join(["\"sensor\" = '%s'" % s for s in ids]),
    )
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
    if len(results) != 1:
        return None, "Unexpected InfluxDB response"
    if results[0].get("error"):
        return None, results[0]["error"]

    by_sensor = {}
    for s in results[0].get("series", []):
        value = s["values"][0]
        by_sensor[s["tags"]["sensor"]] = {"time": int(value[0]), "psi": value[1]}
    if not by_sensor:
        return None, "No readings from these sensors in %d days" % LOOKBACK_DAYS
    return {key: by_sensor.get(sensors[key]) for key, _ in POSITIONS}, None

def status(psi, target, tolerance):
    """green, yellow or red by how far psi is from target, either way; none without a target."""
    if target == None or tolerance["yellow"] == None:
        return "none"
    off = abs(psi - target)
    if tolerance["unit"] == "percent":
        off = off / target * 100
    elif tolerance["unit"] == "kpa":
        off = off * KPA_PER_PSI
    if off <= tolerance["yellow"]:
        return "green"
    if tolerance["red"] == None or off <= tolerance["red"]:
        return "yellow"
    return "red"

def sample_data():
    now = time.now().unix
    return {
        "front_left": {"psi": 33.5, "time": now - 7200},
        "front_right": {"psi": 34.25, "time": now - 7200},
        "rear_left": {"psi": 32.0, "time": now - 7200},
        "rear_right": {"psi": 29.5, "time": now - 7200},
    }

def age_text(seconds):
    if seconds < 3600:
        return "%dm" % max(1, seconds // 60)
    if seconds < 2 * 86400:
        return "%dh" % (seconds // 3600)
    return "%dd" % (seconds // 86400)

def pressure_text(psi, units):
    if psi == None:
        return "--"
    if units == "kpa":
        return "%d" % int(psi * KPA_PER_PSI + 0.5)
    tenths = int(psi * 10 + 0.5)
    return "%d.%d" % (tenths // 10, tenths % 10)

def tire_cell(tire, units):
    return render.Box(
        width = SIDE_WIDTH,
        height = BODY_HEIGHT // 2,
        child = render.Text(pressure_text(tire["psi"], units), font = NUMBER_FONT, color = STATUS_COLORS[tire["status"]]),
    )

def car_rows(art):
    """Pixel art, one string per row, as rows of colored runs."""
    rows = []
    for line in art:
        runs = []
        i = 0
        for _ in range(len(line)):
            if i >= len(line):
                break
            j = i
            for _ in range(len(line)):
                if j < len(line) and line[j] == line[i]:
                    j += 1
            color = CAR_COLORS.get(line[i])
            if color:
                runs.append(render.Box(width = j - i, height = 1, color = color))
            else:
                runs.append(render.Box(width = j - i, height = 1))
            i = j
        rows.append(render.Row(children = runs))
    return render.Column(children = rows)

def car(tires):
    """A top view of a car, front up, with each wheel in its tire's color."""
    art = CAR_2X if IS_2X else CAR_1X
    body_w, body_h = len(art[0]), len(art)
    left = (CAR_WIDTH - body_w) // 2
    top = (BODY_HEIGHT - body_h) // 2
    wheel_left = {"left": left - WHEEL_WIDTH, "right": left + body_w}
    children = [render.Padding(pad = (left, top, 0, 0), child = car_rows(art))]
    for key, _ in POSITIONS:
        end, side = key.split("_")
        children.append(render.Padding(
            pad = (wheel_left[side], top + WHEEL_TOPS[end], 0, 0),
            child = render.Box(width = WHEEL_WIDTH, height = WHEEL_HEIGHT, color = STATUS_COLORS[tires[key]["status"]]),
        ))
    return render.Box(width = CAR_WIDTH, height = BODY_HEIGHT, child = render.Stack(children = children))

def layout(name, age, tires, units):
    header = render.Box(
        width = WIDTH,
        height = HEADER_HEIGHT,
        child = render.Row(
            expanded = True,
            main_align = "space_between",
            cross_align = "center",
            children = [
                render.Text(name, font = NAME_FONT, color = NAME_COLOR),
                render.Text(age, font = AGE_FONT, color = AGE_COLOR),
            ],
        ),
    )
    return render.Column(children = [
        header,
        render.Row(children = [
            render.Column(children = [tire_cell(tires["front_left"], units), tire_cell(tires["rear_left"], units)]),
            car(tires),
            render.Column(children = [tire_cell(tires["front_right"], units), tire_cell(tires["rear_right"], units)]),
        ]),
    ])

def render_message(text, color):
    return render.Root(child = render.Box(child = render.WrappedText(text, color = color, align = "center", width = WIDTH)))

def get_schema():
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
            desc = "The database with the tire readings.",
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
        schema.Text(
            id = "measurement",
            name = "Measurement",
            desc = "Holds pressure_psi, with each sensor's ID in a \"sensor\" tag.",
            icon = "table",
            default = DEFAULT_MEASUREMENT,
        ),
        schema.Text(
            id = "name",
            name = "Car name",
            desc = "Shown at the top.",
            icon = "car",
        ),
    ]
    for key, label in POSITIONS:
        fields.append(schema.Text(
            id = key,
            name = label + " sensor ID",
            desc = "The TPMS sensor ID of the %s tire." % label.lower(),
            icon = "circleDot",
        ))
    fields.extend([
        schema.Dropdown(
            id = "units",
            name = "Units",
            desc = "For the recommended pressures and the numbers shown.",
            icon = "gauge",
            default = "psi",
            options = [
                schema.Option(display = "PSI", value = "psi"),
                schema.Option(display = "kPa", value = "kpa"),
            ],
        ),
        schema.Text(
            id = "front_target",
            name = "Front pressure",
            desc = "The recommended front tire pressure, in the units above.",
            icon = "gauge",
        ),
        schema.Text(
            id = "rear_target",
            name = "Rear pressure",
            desc = "The recommended rear tire pressure, in the units above.",
            icon = "gauge",
        ),
        schema.Dropdown(
            id = "tolerance_unit",
            name = "Tolerance in",
            desc = "How the yellow and red limits below are measured, above or below the recommended pressure.",
            icon = "rulerHorizontal",
            default = "percent",
            options = [
                schema.Option(display = "Percent", value = "percent"),
                schema.Option(display = "PSI", value = "psi"),
                schema.Option(display = "kPa", value = "kpa"),
            ],
        ),
        schema.Text(
            id = "yellow_beyond",
            name = "Yellow beyond",
            desc = "A tire this far off is yellow; closer is green.",
            icon = "triangleExclamation",
            default = "5",
        ),
        schema.Text(
            id = "red_beyond",
            name = "Red beyond",
            desc = "A tire this far off is red.",
            icon = "circleExclamation",
            default = "10",
        ),
        schema.Toggle(
            id = "alerts_only",
            name = "Only when out of range",
            desc = "Show nothing unless a tire is yellow or red.",
            icon = "bell",
            default = False,
        ),
    ])
    return schema.Schema(version = "1", fields = fields)
