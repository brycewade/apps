"""
Applet: TAR1090 Flights
Summary: Nearby flight's route
Description: Shows the nearest aircraft seen by your own tar1090 receiver as a flight card: airline logo, flight number, origin and destination, aircraft type and how far along its route it is. Routes come from FlightAware AeroAPI (optional key), adsb.lol and adsbdb.com; airlines from adsbdb.com.
Author: brycewade
"""

load("http.star", "http")
load("images/aal.png", AAL_LOGO = "file")
load("images/aar.png", AAR_LOGO = "file")
load("images/alk.png", ALK_LOGO = "file")
load("images/axb.png", AXB_LOGO = "file")
load("images/baw.png", BAW_LOGO = "file")
load("images/cpa.png", CPA_LOGO = "file")
load("images/dal.png", DAL_LOGO = "file")
load("images/ele.png", ELE_LOGO = "file")
load("images/etd.png", ETD_LOGO = "file")
load("images/ezy.png", EZY_LOGO = "file")
load("images/fdb.png", FDB_LOGO = "file")
load("images/fin.png", FIN_LOGO = "file")
load("images/ibe.png", IBE_LOGO = "file")
load("images/jal.png", JAL_LOGO = "file")
load("images/jbu.png", JBU_LOGO = "file")
load("images/kmm.png", KMM_LOGO = "file")
load("images/lan.png", LAN_LOGO = "file")
load("images/mas.png", MAS_LOGO = "file")
load("images/msr.png", MSR_LOGO = "file")
load("images/oma.png", OMA_LOGO = "file")
load("images/pal.png", PAL_LOGO = "file")
load("images/qfa.png", QFA_LOGO = "file")
load("images/qtr.png", QTR_LOGO = "file")
load("images/rja.png", RJA_LOGO = "file")
load("images/sas.png", SAS_LOGO = "file")
load("images/sia.png", SIA_LOGO = "file")
load("images/tha.png", THA_LOGO = "file")
load("images/thy.png", THY_LOGO = "file")
load("images/uae.png", UAE_LOGO = "file")
load("images/ual.png", UAL_LOGO = "file")
load("math.star", "math")
load("render.star", "canvas", "render")
load("schema.star", "schema")
load("time.star", "time")

IS_2X = canvas.is2x()
WIDTH, HEIGHT = canvas.size()

ADSBDB_URL = "https://api.adsbdb.com/v0"
ADSBLOL_ROUTESET_URL = "https://api.adsb.lol/api/0/routeset"
AEROAPI_URL = "https://aeroapi.flightaware.com/aeroapi/flights/%s"
LOGOSTREAM_URL = "https://airlines-api.logostream.dev/airlines/icao/%s?key=%s&variant=tail"

# Positions older than this are ignored.
MAX_POSITION_AGE_S = 60

# In "nearest with a route" mode, routes are looked up for at most this many
# of the nearest aircraft per render.
MAX_ROUTE_LOOKUPS = 8

# A route counts as unknown when flying it via the aircraft's position would be
# this much longer than flying it direct: the callsign's published route is
# probably out of date.
MAX_DETOUR = 1.5

# So is a route the aircraft is flying away from, except this close to either
# airport, where departures and arrivals turn.
NEAR_AIRPORT_KM = 50

ROUTE_CACHE_S = 3600

# AeroAPI bills per lookup, so it is asked only about the nearest aircraft, with an
# airline callsign, within this many miles; a flight's answer is kept for an hour.
DEFAULT_AEROAPI_RANGE_MI = "5"
AEROAPI_CACHE_S = 3600
LOGO_CACHE_S = 86400

NM_TO_MI = 1.15078
NM_TO_FT = 6076.12
EARTH_RADIUS_FT = 20902231
COMPASS = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]

LOGO_SIZE = 30 if IS_2X else 14

WHITE = "#ffffff"
GREY = "#999999"
AMBER = "#ffb000"
CYAN = "#4fc3f7"
BAR_COLOR = "#2e7dd7"
BAR_TRACK_COLOR = "#333333"
BADGE_COLORS = ["#1f6feb", "#d1242f", "#1a7f37", "#9a6700", "#8250df", "#bf3989", "#0a7ea4"]

# Airline logos, keyed by ICAO airline code (the first three letters of a
# callsign). Your own logos, checked before the built-in ones, so an entry here also
# replaces a built-in logo. To add one: put a PNG of up to 30x30 pixels in
# images/custom/, load it above like the others, and add it here, e.g.
#   load("images/custom/swa.png", SWA_CUSTOM_LOGO = "file")
#   "SWA": SWA_CUSTOM_LOGO.readall(),
CUSTOM = {
}

# Tail logos from the Flights Nearby app.
BUILT_IN = {
    "AAL": AAL_LOGO.readall(),
    "AAR": AAR_LOGO.readall(),
    "ALK": ALK_LOGO.readall(),
    "AXB": AXB_LOGO.readall(),
    "BAW": BAW_LOGO.readall(),
    "CPA": CPA_LOGO.readall(),
    "DAL": DAL_LOGO.readall(),
    "ELE": ELE_LOGO.readall(),
    "ETD": ETD_LOGO.readall(),
    "EZY": EZY_LOGO.readall(),
    "FDB": FDB_LOGO.readall(),
    "FIN": FIN_LOGO.readall(),
    "IBE": IBE_LOGO.readall(),
    "JAL": JAL_LOGO.readall(),
    "JBU": JBU_LOGO.readall(),
    "KMM": KMM_LOGO.readall(),
    "LAN": LAN_LOGO.readall(),
    "MAS": MAS_LOGO.readall(),
    "MSR": MSR_LOGO.readall(),
    "OMA": OMA_LOGO.readall(),
    "PAL": PAL_LOGO.readall(),
    "QFA": QFA_LOGO.readall(),
    "QTR": QTR_LOGO.readall(),
    "RJA": RJA_LOGO.readall(),
    "SAS": SAS_LOGO.readall(),
    "SIA": SIA_LOGO.readall(),
    "THA": THA_LOGO.readall(),
    "THY": THY_LOGO.readall(),
    "UAE": UAE_LOGO.readall(),
    "UAL": UAL_LOGO.readall(),
}

MODE_ROUTE = "route"
MODE_NEAREST = "nearest"

SAMPLE_PLANE = {"flight": "BAW283", "desc": "BOEING 787-10", "t": "B78X", "alt_baro": 38000, "gs": 488, "r_dst": 3.2, "r_dir": 47}
SAMPLE_ROUTE = {
    "callsign_iata": "BA283",
    "airline": {"name": "British Airways", "icao": "BAW", "iata": "BA"},
    "origin": {"iata_code": "LHR", "municipality": "London"},
    "destination": {"iata_code": "LAX", "municipality": "Los Angeles"},
    "progress": 0.42,
}

def main(config):
    tar_url = config.str("tar1090url", "").strip().rstrip("/")
    if not tar_url:
        plane, route = SAMPLE_PLANE, SAMPLE_ROUTE
    else:
        if not (tar_url.startswith("http://") or tar_url.startswith("https://")):
            return render_error("tar1090 URL must start with http:// or https://")
        planes = get_aircraft(tar_url)
        if planes == None:
            return render_error("Can't read aircraft from tar1090")
        if not planes:
            return []
        aeroapi = {
            "key": config.str("aeroapi_key", "").strip(),
            "range_nm": parse_miles(config.str("aeroapi_range_mi", DEFAULT_AEROAPI_RANGE_MI)) / NM_TO_MI,
        }
        plane, route = pick(planes, config.str("mode", MODE_ROUTE), aeroapi)

    callsign = plane["flight"].strip()
    airline = route["airline"] if route else {}
    icao = airline.get("icao") or airline_prefix(callsign)
    logo = get_logo(icao, config.str("logostream_api_key", ""))
    flight = {
        "number": (route.get("callsign_iata") or callsign) if route else callsign,
        "airline": airline.get("name") or "",
        "badge": airline.get("iata") or icao,
        "logo": logo,
    }
    flight["look"] = look_direction(plane, config.str("elevation_ft", ""))
    layout = layout_2x if IS_2X else layout_1x
    return render.Root(child = layout(flight, plane, route, route["progress"] if route else None))

def get_aircraft(tar_url):
    """Airborne aircraft with a callsign and a recent position, nearest first."""
    res = http.get(tar_url + "/data/aircraft.json", ttl_seconds = 5)
    if res.status_code != 200:
        return None
    planes = []
    for a in res.json().get("aircraft", []):
        if not a.get("flight", "").strip() or a.get("r_dst") == None or a.get("lat") == None:
            continue
        if a.get("seen_pos", MAX_POSITION_AGE_S + 1) > MAX_POSITION_AGE_S or a.get("alt_baro") == "ground":
            continue
        planes.append(a)
    return sorted(planes, key = lambda a: a["r_dst"])

def pick(planes, mode, aeroapi):
    """Return (plane, route); route is None when unknown, else has its "progress"."""
    candidates = planes[:MAX_ROUTE_LOOKUPS] if mode == MODE_ROUTE else planes[:1]
    nearest = planes[0]
    callsign = nearest["flight"].strip()
    if aeroapi["key"] and airline_prefix(callsign) and nearest["r_dst"] <= aeroapi["range_nm"]:
        route = aeroapi_route(callsign, aeroapi["key"])
        if route:
            route["airline"] = adsbdb_airline(callsign) or {"icao": route.pop("operator_icao"), "iata": route.pop("operator_iata")}
            return nearest, route

    routesets = adsblol_routes(candidates)
    for plane in candidates:
        callsign = plane["flight"].strip()
        found = adsbdb_route(callsign)
        legs = route_legs(routesets.get(callsign)) + ([found] if found else [])
        route = best_fit(legs, plane)
        if route:
            route["airline"] = (found or {}).get("airline") or adsbdb_airline(callsign) or {}
            return plane, route
    return nearest, None

def aeroapi_route(callsign, key):
    """The flight now in the air under this callsign, from FlightAware, or None."""
    res = http.get(AEROAPI_URL % callsign, headers = {"x-apikey": key}, ttl_seconds = AEROAPI_CACHE_S)
    if res.status_code != 200:
        return None
    now = time.now()
    flight, off = None, None
    for f in res.json().get("flights") or []:
        if f.get("cancelled") or f.get("actual_on") or not f.get("actual_off"):
            continue
        t = time.parse_time(f["actual_off"])
        if t <= now and (off == None or t > off):
            flight, off = f, t
    if not flight or not flight.get("origin") or not flight.get("destination"):
        return None

    # Share of the flight time so far; FlightAware's own figure is an hour old when cached.
    on = flight.get("estimated_on") or flight.get("scheduled_on")
    if on and time.parse_time(on) > off:
        progress = (now - off).seconds / (time.parse_time(on) - off).seconds
    else:
        progress = (flight.get("progress_percent") or 0) / 100
    return {
        "callsign_iata": flight.get("ident_iata"),
        "operator_icao": flight.get("operator_icao"),
        "operator_iata": flight.get("operator_iata"),
        "origin": aeroapi_airport(flight["origin"]),
        "destination": aeroapi_airport(flight["destination"]),
        "progress": min(max(progress, 0), 1),
    }

def aeroapi_airport(airport):
    return {
        "iata_code": airport.get("code_iata") or airport.get("code_lid") or airport.get("code_icao"),
        "municipality": airport.get("city"),
    }

def adsblol_routes(planes):
    """{callsign: adsb.lol routeset answer}, in one request for all the planes."""
    res = http.post(
        ADSBLOL_ROUTESET_URL,
        json_body = {"planes": [{"callsign": p["flight"].strip(), "lat": p["lat"], "lng": p["lon"]} for p in planes]},
        headers = {
            # Without it the API answers 201 with an empty body (as Flights Nearby (ADS-B) also found).
            "Referer": "https://api.adsb.lol/docs",
        },
        ttl_seconds = 30,
    )
    if res.status_code != 200 or type(res.json()) != "list":
        return {}
    return {r["callsign"]: r for r in res.json() if type(r) == "dict" and r.get("callsign")}

def route_legs(answer):
    """Each leg of an adsb.lol route, e.g. LAX-SFO-BOS -> LAX-SFO and SFO-BOS."""
    airports = (answer or {}).get("_airports") or []
    stops = [
        {"iata_code": a.get("iata") or a.get("icao"), "municipality": a.get("location"), "latitude": a.get("lat"), "longitude": a.get("lon")}
        for a in airports
        if a.get("lat") != None and a.get("lon") != None
    ]
    return [{"origin": stops[i], "destination": stops[i + 1]} for i in range(len(stops) - 1)]

def adsbdb_route(callsign):
    """adsbdb's route and airline for a callsign, or None."""
    res = http.get("%s/callsign/%s" % (ADSBDB_URL, callsign), ttl_seconds = ROUTE_CACHE_S)
    if res.status_code != 200:
        return None
    response = res.json().get("response")

    # An unknown callsign answers with a string instead of an object.
    if type(response) != "dict":
        return None
    return response.get("flightroute")

def adsbdb_airline(callsign):
    return (adsbdb_route(callsign) or {}).get("airline")

def best_fit(legs, plane):
    """The leg that fits the aircraft's position and heading best; None if none fit."""
    best, best_detour = None, None
    for leg in legs:
        progress, detour = leg_fit(leg, plane)
        if progress != None and (best_detour == None or detour < best_detour):
            best, best_detour = dict(leg, progress = progress), detour
    return best

def leg_fit(leg, plane):
    """(fraction flown, detour ratio); (None, None) if the leg doesn't fit the aircraft's position or heading."""
    origin, dest = leg.get("origin"), leg.get("destination")
    if not origin or not dest or origin.get("latitude") == None or dest.get("latitude") == None:
        return None, None
    total = distance_km(origin["latitude"], origin["longitude"], dest["latitude"], dest["longitude"])
    flown = distance_km(origin["latitude"], origin["longitude"], plane["lat"], plane["lon"])
    left = distance_km(plane["lat"], plane["lon"], dest["latitude"], dest["longitude"])
    if total <= 0 or flown + left > total * MAX_DETOUR:
        return None, None
    if min(flown, left) > NEAR_AIRPORT_KM and not heading_to(dest, plane):
        return None, None
    return flown / (flown + left), (flown + left) / total

def heading_to(dest, plane):
    """Whether the aircraft's track is within 90 degrees of the direction to dest; True if unknown."""
    track = plane.get("track")
    if track == None:
        return True
    p1, p2 = math.radians(plane["lat"]), math.radians(dest["latitude"])
    dl = math.radians(dest["longitude"] - plane["lon"])
    bearing = math.degrees(math.atan2(math.sin(dl) * math.cos(p2), math.cos(p1) * math.sin(p2) - math.sin(p1) * math.cos(p2) * math.cos(dl)))
    diff = abs((bearing - track + 540) % 360 - 180)
    return diff <= 90

def distance_km(lat1, lon1, lat2, lon2):
    """Great-circle distance (haversine)."""
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp, dl = p2 - p1, math.radians(lon2 - lon1)
    a = math.pow(math.sin(dp / 2), 2) + math.cos(p1) * math.cos(p2) * math.pow(math.sin(dl / 2), 2)
    return 2 * 6371 * math.asin(math.sqrt(a))

def look_direction(plane, elevation_ft):
    """(compass point, degrees above the horizon) to look from the receiver, or None."""
    bearing, dist_nm, alt = plane.get("r_dir"), plane.get("r_dst"), plane.get("alt_baro")
    if bearing == None or dist_nm == None:
        return None
    compass = COMPASS[int((bearing + 11.25) / 22.5) % 16]
    if not (type(alt) == "int" or type(alt) == "float") or dist_nm <= 0:
        return (compass, None)
    dist_ft = dist_nm * NM_TO_FT

    # Height above the receiver, less the drop of the horizon over the distance.
    height = alt - parse_feet(elevation_ft) - dist_ft * dist_ft / (2 * EARTH_RADIUS_FT)
    return (compass, max(0, int(math.degrees(math.atan2(height, dist_ft)) + 0.5)))

def parse_miles(text):
    """A distance in miles from config; 0 when blank or invalid."""
    text = text.strip()
    if text == "" or text.count(".") > 1 or not text.replace(".", "").isdigit():
        return 0
    return float(text)

def parse_feet(text):
    """A whole number of feet from config, or 0 if blank or invalid."""
    text = text.strip()
    digits = text[1:] if text.startswith("-") else text
    return int(text) if digits.isdigit() else 0

def airline_prefix(callsign):
    """ICAO airline code from an airline callsign such as UAL1700."""
    prefix = callsign[:3]
    if len(callsign) > 3 and prefix.isalpha() and callsign[3].isdigit():
        return prefix.upper()
    return None

def get_logo(icao, logostream_api_key):
    """Own logos first, then built-in ones, then logostream.dev if a key is set."""
    if not icao:
        return None
    if icao in CUSTOM:
        return CUSTOM[icao]
    if icao in BUILT_IN:
        return BUILT_IN[icao]
    if logostream_api_key:
        res = http.get(LOGOSTREAM_URL % (icao, logostream_api_key), ttl_seconds = LOGO_CACHE_S)
        if res.status_code == 200:
            return res.body()
    return None

def short_type(plane, max_chars):
    """Aircraft model without the manufacturer, e.g. "BOEING 757-200" -> "757-200"."""
    desc = plane.get("desc") or ""
    words = desc.split(" ")

    # Leading all-capital words are the manufacturer, e.g. "BOMBARDIER" or "DE HAVILLAND CANADA".
    start = 0
    for i in range(len(words) - 1):
        if not (words[i].isalpha() and words[i].isupper()):
            break
        start = i + 1
    words = words[start:]
    model = " ".join(words)
    if model and len(model) <= max_chars:
        return model

    # Too long, e.g. "Regional Jet CRJ-700": keep the word with the model number.
    for word in reversed(words):
        if [c for c in word.elems() if c.isdigit()]:
            return word[:max_chars]
    return (plane.get("t") or model)[:max_chars]

def logo_box(flight, font):
    """The airline's logo, else a badge with its code; None without an airline."""
    if flight["logo"]:
        image = render.Image(src = flight["logo"])
        w, h = image.size()
        if w > LOGO_SIZE or h > LOGO_SIZE:
            if w >= h:
                image = render.Image(src = flight["logo"], width = LOGO_SIZE, height = max(1, h * LOGO_SIZE // w))
            else:
                image = render.Image(src = flight["logo"], width = max(1, w * LOGO_SIZE // h), height = LOGO_SIZE)
        return render.Box(width = LOGO_SIZE, height = LOGO_SIZE, child = image)

    badge = flight["badge"]
    if not badge:
        return None
    code_total = 0
    for c in badge.elems():
        code_total += ord(c)
    color = BADGE_COLORS[code_total % len(BADGE_COLORS)]
    return render.Box(
        width = LOGO_SIZE,
        height = LOGO_SIZE,
        color = color,
        child = render.Text(badge[:3], font = font, color = WHITE),
    )

def progress_bar(progress, width, height):
    done = int(progress * width + 0.5)
    marker = min(max(done, 1), width) - 1
    return render.Stack(
        children = [
            render.Box(width = width, height = height, color = BAR_TRACK_COLOR),
            render.Box(width = max(done, 1), height = height, color = BAR_COLOR),
            render.Padding(pad = (marker, 0, 0, 0), child = render.Box(width = 1, height = height, color = WHITE)),
        ],
    )

def telemetry(plane, unit_sep):
    """Altitude, ground speed and distance, as far as known."""
    parts = []
    alt = plane.get("alt_baro")
    if type(alt) == "int" or type(alt) == "float":
        parts.append("%d%sft" % (int(alt), unit_sep))
    if plane.get("gs") != None:
        parts.append("%d%skt" % (int(plane["gs"]), unit_sep))
    if plane.get("r_dst") != None:
        tenths = int(plane["r_dst"] * NM_TO_MI * 10 + 0.5)
        parts.append("%d.%d%smi" % (tenths // 10, tenths % 10, unit_sep))
    return parts

def route_row(route, progress, code_font, gap):
    code_width = render.Text("WWW", font = code_font).size()[0]
    bar_width = WIDTH - 2 * code_width - 2 * gap
    if IS_2X:
        middle = render.Column(
            cross_align = "center",
            children = [
                render.Text("%d%%" % int(progress * 100 + 0.5), font = "tom-thumb", color = GREY),
                render.Box(width = 1, height = 2),
                progress_bar(progress, bar_width, 3),
            ],
        )
    else:
        middle = progress_bar(progress, bar_width, 1)
    return render.Row(
        cross_align = "center",
        children = [
            render.Text(route["origin"].get("iata_code") or "?", font = code_font, color = WHITE),
            render.Box(width = gap, height = 1),
            middle,
            render.Box(width = gap, height = 1),
            render.Text(route["destination"].get("iata_code") or "?", font = code_font, color = WHITE),
        ],
    )

def layout_2x(flight, plane, route, progress):
    text_width = WIDTH - LOGO_SIZE - 5
    logo = logo_box(flight, "6x13")
    header = render.Row(
        children = ([render.Padding(pad = (1, 1, 3, 1), child = logo)] if logo else [render.Box(width = 2, height = 1)]) + [
            render.Column(
                children = [
                    render.Box(
                        width = text_width,
                        height = 16,
                        child = render.Row(
                            expanded = True,
                            main_align = "space_between",
                            children = [
                                render.Text(flight["number"], font = "terminus-16", color = WHITE),
                                look_column(flight["look"]),
                            ],
                        ),
                    ),
                    render.Text(flight["airline"][:text_width // 5], font = "5x8", color = GREY),
                    render.Text(short_type(plane, text_width // 5), font = "5x8", color = AMBER),
                ],
            ),
        ],
    )
    if route:
        city_chars = (WIDTH // 2 - 2) // 4
        body = render.Column(
            children = [
                route_row(route, progress, "terminus-20", 4),
                render.Row(
                    expanded = True,
                    main_align = "space_between",
                    children = [
                        render.Text((route["origin"].get("municipality") or "")[:city_chars], font = "tom-thumb", color = GREY),
                        render.Text((route["destination"].get("municipality") or "")[:city_chars], font = "tom-thumb", color = GREY),
                    ],
                ),
            ],
        )
    else:
        body = render.Column(
            children = [
                render.Box(height = 4),
                render.Text("  ".join(telemetry(plane, " ")), font = "5x8", color = WHITE),
                render.Box(height = 4),
                render.Text("route unknown", font = "tom-thumb", color = GREY),
            ],
        )
    return render.Column(children = [header, render.Padding(pad = (1, 1, 1, 0), child = body)])

def look_column(look):
    if not look:
        return render.Box(width = 1, height = 1)
    compass, angle = look
    children = [render.Text(compass, font = "5x8", color = CYAN)]
    if angle != None:
        children.append(render.Text("%d°" % angle, font = "5x8", color = CYAN))
    return render.Column(cross_align = "end", children = children)

def layout_1x(flight, plane, route, progress):
    logo = logo_box(flight, "tom-thumb")
    header = render.Row(
        cross_align = "center",
        children = ([render.Padding(pad = (1, 1, 2, 1), child = logo)] if logo else [render.Box(width = 1, height = 1)]) + [
            render.Column(
                children = [
                    render.Row(
                        children = [
                            render.Text(flight["number"], font = "tb-8", color = WHITE),
                            render.Box(width = 2, height = 1),
                            render.Text(flight["look"][0] if flight["look"] else "", font = "tom-thumb", color = CYAN),
                        ],
                    ),
                    render.Text(short_type(plane, 11), font = "tom-thumb", color = AMBER),
                ],
            ),
        ],
    )
    if route:
        body = route_row(route, progress, "tb-8", 2)
    else:
        body = render.Text(" ".join(telemetry(plane, "")[:2]), font = "tom-thumb", color = GREY)
    return render.Column(children = [header, render.Box(height = 2), render.Padding(pad = (1, 0, 1, 0), child = body)])

def render_error(msg):
    return render.Root(child = render.Box(child = render.WrappedText(msg, color = "#ff0000")))

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Text(
                id = "tar1090url",
                name = "tar1090 URL",
                desc = "Base URL of your tar1090, e.g. http://192.168.1.20:8080. Leave blank for sample data.",
                icon = "towerBroadcast",
                default = "",
            ),
            schema.Dropdown(
                id = "mode",
                name = "Aircraft to show",
                desc = "Which aircraft to show when several are in range",
                icon = "plane",
                default = MODE_ROUTE,
                options = [
                    schema.Option(display = "Nearest with a known route", value = MODE_ROUTE),
                    schema.Option(display = "Nearest aircraft", value = MODE_NEAREST),
                ],
            ),
            schema.Text(
                id = "elevation_ft",
                name = "Receiver elevation (ft)",
                desc = "Ground elevation at the receiver, for the angle above the horizon. Defaults to 0.",
                icon = "mountain",
                default = "",
            ),
            schema.Text(
                id = "aeroapi_key",
                name = "FlightAware AeroAPI key",
                desc = "Optional. Routes from FlightAware for the nearest airline flight, billed per lookup by FlightAware.",
                icon = "key",
                secret = True,
                default = "",
            ),
            schema.Text(
                id = "aeroapi_range_mi",
                name = "AeroAPI range (mi)",
                desc = "Use AeroAPI only for aircraft within this many miles, to limit lookups. Defaults to 5.",
                icon = "rulerHorizontal",
                default = DEFAULT_AEROAPI_RANGE_MI,
            ),
            schema.Text(
                id = "logostream_api_key",
                name = "Logostream API key",
                desc = "Optional key from logostream.dev for logos of airlines without a built-in one",
                icon = "key",
                secret = True,
                default = "",
            ),
        ],
    )
