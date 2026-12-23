"""
Applet: Ambient Weather
Summary: Your local weather
Description: Show readings from your Ambient weather station.
Author: Jon Maddox
"""

load("encoding/json.star", "json")
load("http.star", "http")
load("render.star", "canvas", "render")
load("schema.star", "schema")
load("time.star", "time")

AMBIENT_DEVICES_URL = "https://api.ambientweather.net/v1/devices"

IS_2X = canvas.is2x()
SCALE = 2 if IS_2X else 1

PADDING = SCALE
WIND_SPACER_WIDTH = 2 * SCALE
WIND_SPACER_HEIGHT = SCALE

TITLE_FONT = "terminus-14" if IS_2X else "tom-thumb"
TEXT_FONT = "terminus-16" if IS_2X else "tb-8"
HI_LO_FONT = "tb-8"
RAIN_FONT = "terminus-12"
HI_LO_SPACER_WIDTH = 2 * SCALE
TEMP_HISTORY_TTL_SECONDS = 600
API_REQUEST_SPACING = time.parse_duration("1100ms")

def main(config):
    print("Running applet")

    stationID = config.get("station_id", None)
    history = None

    if is_string_blank(stationID):
        print("using sample data")
        stations_res = json.decode(SAMPLE_STATIONS_RESPONSE)
        station = stations_res[0]
    else:
        print("using real data")
        if IS_2X:
            history = get_history(config, stationID)
        station = get_station(config)

    if not station:
        return []

    conditions = station["lastData"]

    temp = "N/A"
    tempKey = None
    humidity = "N/A"
    uv = None
    windInfo = None

    if config.get("temp_sensor_index", None) == "tempSensor1":
        if "tempf" in conditions.keys():
            tempKey = "tempf"
        elif "temp1f" in conditions.keys():
            tempKey = "temp1f"
    elif config.get("temp_sensor_index", None) == "tempSensor2":
        if "temp2f" in conditions.keys():
            tempKey = "temp2f"
    elif config.get("temp_sensor_index", None) == "tempSensorInside":
        if "tempinf" in conditions.keys():
            tempKey = "tempinf"
    if tempKey:
        temp = "%d°" % conditions[tempKey]

    if config.get("humidity_sensor_index", None) == "humiditySensor1":
        if "humidity" in conditions.keys():
            humidity = "%d%%" % conditions["humidity"]
        elif "humidity1" in conditions.keys():
            humidity = "%d%%" % conditions["humidity1"]
    elif config.get("humidity_sensor_index", None) == "humiditySensor2":
        if "humidity2" in conditions.keys():
            humidity = "%d%%" % conditions["humidity2"]
    elif config.get("humidity_sensor_index", None) == "humiditySensorInside":
        if "humidityin" in conditions.keys():
            humidity = "%d%%" % conditions["humidityin"]

    if "windspeedmph" in conditions.keys():
        windSpeed = "%dmph" % conditions["windspeedmph"]
        windDirection = wind_direction(conditions["winddir"])
        windInfo = "%s %s" % (windSpeed, windDirection)

    if "uv" in conditions.keys():
        uv = "UV %d" % conditions["uv"]

    stationName = station["info"]["name"]

    title = config.get("title", None)
    if is_string_blank(title):
        title = stationName

    uvChild = None
    windInfoChild = None
    hiLoChild = None
    rainChild = None

    # The 64x32 layout has no room for these.
    if IS_2X:
        if tempKey:
            if is_string_blank(stationID):
                tempRange = (55.1, 68.4)
            else:
                tempRange = get_temp_range(history, tempKey, conditions)
            if tempRange:
                hiLoChild = render.Column(children = [
                    render.Text(content = "%d" % tempRange[1], color = "#f66", font = HI_LO_FONT),
                    render.Text(content = "%d" % tempRange[0], color = "#6cf", font = HI_LO_FONT),
                ])
        if "eventrainin" in conditions.keys():
            rain = "Rain %s\"" % format_inches(conditions["eventrainin"])
            rate = conditions.get("hourlyrainin", 0)
            if rate > 0:
                rain += " %s\"/hr" % format_inches(rate)
            rainChild = render.Text(content = rain, color = "#4af", font = RAIN_FONT)
    if uv:
        uvChild = render.Text(
            content = uv,
            color = "#ff0",
            font = TEXT_FONT,
        )
    if windInfo:
        windInfoChild = render.Text(
            content = windInfo,
            font = TEXT_FONT,
        )

    return render.Root(
        delay = 500,
        child = render.Box(
            padding = PADDING,
            child = render.Column(
                expanded = True,
                main_align = "space_around",
                cross_align = "center",
                children = [
                    render.Row(
                        expanded = True,
                        main_align = "center",
                        children = [
                            render.Text(
                                content = title,
                                font = TITLE_FONT,
                            ),
                        ],
                    ),
                    render.Row(
                        expanded = True,
                        main_align = "space_around",
                        children = [
                            render.Row(
                                cross_align = "center",
                                children = [
                                    render.Text(
                                        content = temp,
                                        color = "#2a2",
                                        font = TEXT_FONT,
                                    ),
                                    render.Box(width = HI_LO_SPACER_WIDTH, height = 1) if hiLoChild else None,
                                    hiLoChild,
                                ],
                            ),
                            render.Text(
                                content = humidity,
                                color = "#66f",
                                font = TEXT_FONT,
                            ),
                            uvChild,
                        ],
                    ),
                    render.Row(
                        expanded = True,
                        main_align = "center",
                        children = [
                            render.Box(width = WIND_SPACER_WIDTH, height = WIND_SPACER_HEIGHT),
                            windInfoChild,
                        ],
                    ),
                    rainChild,
                ],
            ),
        ),
    )

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Text(
                id = "title",
                name = "Title",
                desc = "Optionally overide the name of the station.",
                icon = "gear",
            ),
            schema.Text(
                id = "application_key",
                name = "Application Key",
                desc = "Ambient Weather Application Key.",
                icon = "key",
                secret = True,
            ),
            schema.Text(
                id = "api_key",
                name = "API Key",
                desc = "Ambient Weather API Key.",
                icon = "key",
                secret = True,
            ),
            schema.Text(
                id = "station_id",
                name = "Station ID",
                desc = "Your Ambient Weather station MAC address.",
                icon = "temperatureHalf",
            ),
            schema.Dropdown(
                id = "temp_sensor_index",
                name = "Temperature Sensor",
                desc = "Choose which Temperature sensor to show.",
                icon = "list",
                default = "tempSensor1",
                options = [
                    schema.Option(
                        display = "Inside",
                        value = "tempSensorInside",
                    ),
                    schema.Option(
                        display = "Sensor 1",
                        value = "tempSensor1",
                    ),
                    schema.Option(
                        display = "Sensor 2",
                        value = "tempSensor2",
                    ),
                ],
            ),
            schema.Dropdown(
                id = "humidity_sensor_index",
                name = "Humidity Sensor",
                desc = "Choose which Humidity sensor to show.",
                icon = "list",
                default = "humiditySensor1",
                options = [
                    schema.Option(
                        display = "Inside",
                        value = "humiditySensorInside",
                    ),
                    schema.Option(
                        display = "Sensor 1",
                        value = "humiditySensor1",
                    ),
                    schema.Option(
                        display = "Sensor 2",
                        value = "humiditySensor2",
                    ),
                ],
            ),
        ],
    )

SAMPLE_STATIONS_RESPONSE = """[
	{
		"macAddress": "A9:B8:0B:A6:34:33",
		"lastData": {
			"dateutc": 1649165580000,
			"tempinf": 70.5,
			"humidityin": 47,
			"baromrelin": 30.08,
			"baromabsin": 30.033,
			"tempf": 65.3,
			"battout": 1,
			"humidity": 83,
			"winddir": 157,
			"windspeedmph": 5.4,
			"windgustmph": 8.1,
			"maxdailygust": 11.4,
			"hourlyrainin": 0,
			"eventrainin": 0,
			"dailyrainin": 0,
			"weeklyrainin": 0.031,
			"monthlyrainin": 0.862,
			"totalrainin": 21.402,
			"solarradiation": 368.23,
			"uv": 3,
			"batt_co2": 1,
			"feelsLike": 65.3,
			"dewPoint": 60,
			"feelsLikein": 69.5,
			"dewPointin": 49.3,
			"lastRain": "2022-04-03T11:41:00.000Z",
			"tz": "America/New_York",
			"date": "2022-04-05T13:33:00.000Z"
		},
		"info": {
			"name": "Nags Head",
			"coords": {
				"coords": {
					"lat": 35.9257597,
					"lon": -75.6183493
				},
				"address": "6701 S Virginia Dare Trail, Nags Head, NC 27959",
				"location": "Nags Head",
				"elevation": 0.0002911043993663043,
				"geo": {
					"type": "Point",
					"coordinates": [
						-75.6183493,
						35.9257597
					]
				}
			}
		}
	}
]"""

def is_string_blank(string):
    return string == None or len(string) == 0

def get_station(config):
    stations = get_stations(config)
    stationID = config.get("station_id", None)
    if stationID == None:
        return None

    for station in stations:
        if station["macAddress"] == stationID:
            return station

    return None

def get_stations(config):
    applicationKey = config.get("application_key", None)
    apiKey = config.get("api_key", None)

    if is_string_blank(applicationKey) or is_string_blank(apiKey):
        return []

    print("Fetching stations...")
    res = http.get(
        url = AMBIENT_DEVICES_URL,
        params = {
            "applicationKey": applicationKey,
            "apiKey": apiKey,
        },
        ttl_seconds = 30,
    )
    if res.status_code != 200:
        fail("station request failed with status code: %d - %s" %
             (res.status_code, res.body()))

    stations = res.json()

    return stations

def get_history(config, stationID):
    # The station's 5-minute readings for the last 24 hours, or None. Fetched
    # before the current conditions because it is cached longer: when it was
    # a real request, wait so the next one stays within the API's limit of one
    # request per second per key.
    res = http.get(
        url = "%s/%s" % (AMBIENT_DEVICES_URL, stationID),
        params = {
            "applicationKey": config.get("application_key", ""),
            "apiKey": config.get("api_key", ""),
        },
        ttl_seconds = TEMP_HISTORY_TTL_SECONDS,
    )
    if res.headers.get("Tidbyt-Cache-Status") == "MISS":
        wait(API_REQUEST_SPACING)
    if res.status_code != 200:
        print("history request failed with status code: %d" % res.status_code)
        return None
    return res.json()

def wait(duration):
    # Starlark has no sleep.
    deadline = time.now() + duration
    for _ in range(1000000000):
        if time.now() >= deadline:
            return

def get_temp_range(history, tempKey, conditions):
    # Today's low and high since local midnight, or None without history.
    if history == None:
        return None

    tz = conditions.get("tz", "UTC")
    now = time.now().in_location(tz)
    midnightMs = time.time(year = now.year, month = now.month, day = now.day, location = tz).unix * 1000

    temps = [conditions[tempKey]]
    for record in history:
        if record.get("dateutc", 0) >= midnightMs and tempKey in record:
            temps.append(record[tempKey])
    return (min(temps), max(temps))

def format_inches(value):
    hundredths = int(value * 100 + 0.5)
    return "%d.%s" % (hundredths // 100, str(100 + hundredths % 100)[1:])

def wind_direction(heading):
    if heading <= 360 and heading >= 348.75:
        return "N"
    elif heading >= 0 and heading <= 11.25:
        return "N"
    elif heading >= 11.25 and heading <= 33.75:
        return "NNE"
    elif heading >= 33.75 and heading <= 56.25:
        return "NE"
    elif heading >= 56.25 and heading <= 78.75:
        return "ENE"
    elif heading >= 78.75 and heading <= 101.25:
        return "E"
    elif heading >= 101.25 and heading <= 123.75:
        return "ESE"
    elif heading >= 123.75 and heading <= 146.25:
        return "SE"
    elif heading >= 146.25 and heading <= 168.75:
        return "SSE"
    elif heading >= 168.75 and heading <= 191.25:
        return "S"
    elif heading >= 191.25 and heading <= 213.75:
        return "SSW"
    elif heading >= 213.75 and heading <= 236.25:
        return "SW"
    elif heading >= 236.25 and heading <= 258.75:
        return "WSW"
    elif heading >= 258.75 and heading <= 281.25:
        return "W"
    elif heading >= 281.25 and heading <= 303.75:
        return "WNW"
    elif heading >= 303.75 and heading <= 326.25:
        return "NW"
    elif heading >= 326.25 and heading <= 348.47:
        return "NNW"

    return "-"
