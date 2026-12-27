"""
Applet: SpaceX Launch
Summary: Displays next SpaceX launch
Description: Displays information about an upcoming SpaceX rocket launch.
Author: rytrose
"""

load("http.star", "http")
load("images/error_image.png", ERROR_IMAGE_ASSET = "file")
load("render.star", "canvas", "render")
load("schema.star", "schema")
load("time.star", "time")

ERROR_IMAGE = ERROR_IMAGE_ASSET.readall()

# Layout, in 1x pixels; a 2x canvas doubles every size and uses 6x10, the
# 2x-height counterpart of tom-thumb that fits the doubled 10px rows.
IS_2X = canvas.is2x()
SCALE = 2 if IS_2X else 1
FONT = "6x10" if IS_2X else "tom-thumb"
WIDTH = 64 * SCALE
HEIGHT = 32 * SCALE
LINE_HEIGHT = 5 * SCALE
IMAGE_BOX_WIDTH = 32 * SCALE
IMAGE_BOX_HEIGHT = 27 * SCALE
IMAGE_WIDTH = 30 * SCALE
IMAGE_HEIGHT = 24 * SCALE
ERROR_TEXT_WIDTH = 56 * SCALE
ERROR_TEXT_HEIGHT = 22 * SCALE

# Marquees move a pixel per frame, so 2x halves the frame delay to keep the
# 1x scroll speed on the panel.
FRAME_DELAY = 25 if IS_2X else 50

# Cache constants
UPCOMING_LAUNCH_CACHE_KEY = "upcoming_launch"
UPCOMING_LAUNCH_IMAGE_CACHE_KEY = "upcoming_launch_image"
CACHE_TTL_SECONDS = 300  # 5 minutes

# Development config options
DEV_CONFIG_KEY = "dev"
SKIP_CACHE_CONFIG_KEY = "skip_cache"

# Public config options
API_KEY_CONFIG_KEY = "api_key"
SEARCH_CONFIG_KEY = "search"
LOCAL_TIME_CONFIG_KEY = "local_time"
HIDE_TBD_CONFIG_KEY = "hide_tbd"

# Every Launch Library 2 launch status except TBD (2), whose date is only a
# month, quarter or year estimate.
SCHEDULED_STATUS_IDS = "1,3,4,5,6,7,8"

# Rocket toggles: (config key, Launch Library 2 rocket configuration name).
# The API filters on one name per request, so each selected rocket is its own
# request, and the soonest launch wins. All or none selected is the plain
# SpaceX search.
ROCKETS = [
    ("falcon_9", "Falcon 9"),
    ("falcon_heavy", "Falcon Heavy"),
    ("starship", "Starship"),
]

# Launch Library 2 API URL templates
DEV_DATA_SOURCE_URL_TEMPLATE = "https://lldev.thespacedevs.com/2.2.0/launch/upcoming?search={}&mode=normal&limit=1"
DATA_SOURCE_URL_TEMPLATE = "https://ll.thespacedevs.com/2.2.0/launch/upcoming?search={}&mode=normal&limit=1"

# Background image for error screen

def get_schema():
    """Returns the pixlet app schema.

    Returns:
        schema.Schema: The schema to use.
    """

    return schema.Schema(
        version = "1",
        fields = [
            schema.Text(
                id = API_KEY_CONFIG_KEY,
                name = "API Key",
                desc = "(optional) An API key for the Lauch Library 2 API (https://thespacedevs.com/llapi).",
                icon = "key",
                default = "",
                secret = True,
            ),
            schema.Text(
                id = SEARCH_CONFIG_KEY,
                name = "Search",
                desc = "(optional) ONLY USED IF AN API KEY IS PROVIDED. A search term for the upcoming launch API. The default search is \"spacex\".",
                icon = "magnifyingGlass",
                default = "",
            ),
        ] + [
            schema.Toggle(
                id = key,
                name = name,
                desc = "Show {} launches. Applies to the default SpaceX search.".format(name),
                icon = "rocket",
                default = True,
            )
            for key, name in ROCKETS
        ] + [
            schema.Toggle(
                id = LOCAL_TIME_CONFIG_KEY,
                name = "Local time",
                desc = "Show the launch date and time in the display's time zone instead of UTC.",
                icon = "clock",
                default = False,
            ),
            schema.Toggle(
                id = HIDE_TBD_CONFIG_KEY,
                name = "Hide unscheduled launches",
                desc = "Skip launches whose date is still To Be Determined. When none are left, the app is skipped.",
                icon = "calendarXmark",
                default = False,
            ),
        ],
    )

def main(config):
    """Runs the SpaceX Launch pixlet app.

    Args:
        config (AppletConfig): The pixlet config object.

    Returns:
        render.Root: The root object to render.
    """

    launch = get_upcoming_launch(config)
    if launch == {}:
        # No upcoming launch matches the settings: skip the app.
        return []
    if not launch:
        return render_error()

    image = get_launch_image(launch)
    if not image:
        return render_error()

    name, status, status_color, window_start_day, window_start_time = get_launch_text(launch, config.bool(LOCAL_TIME_CONFIG_KEY, False))
    if not name or not status or not status_color or not window_start_day or not window_start_time:
        return render_error()

    return render.Root(
        delay = FRAME_DELAY,
        child = render.Column(
            children = [
                render.Marquee(
                    child = render.Text(name, font = FONT, color = "#005288"),
                    width = WIDTH,
                    height = LINE_HEIGHT,
                ),
                render.Row(children = [
                    render.Box(
                        child = render.Image(src = image, width = IMAGE_WIDTH, height = IMAGE_HEIGHT),
                        width = IMAGE_BOX_WIDTH,
                        height = IMAGE_BOX_HEIGHT,
                        color = "#ffffff",
                    ),
                    render.Box(
                        child = render.Column(
                            children = [
                                render.Marquee(
                                    child = render.Text(status, font = FONT, color = status_color),
                                    width = IMAGE_BOX_WIDTH,
                                    height = LINE_HEIGHT,
                                ),
                                render.Marquee(
                                    child = render.Text(window_start_day, font = FONT, color = "#a7a9ac"),
                                    width = IMAGE_BOX_WIDTH,
                                    height = LINE_HEIGHT,
                                ),
                                render.Marquee(
                                    child = render.Text(window_start_time, font = FONT, color = "#a7a9ac"),
                                    width = IMAGE_BOX_WIDTH,
                                    height = LINE_HEIGHT,
                                ),
                            ],
                            expanded = True,
                            main_align = "space_evenly",
                        ),
                    ),
                ]),
            ],
        ),
    )

def get_upcoming_launch(config):
    """Returns data about the next SpaceX launch. 

    Args:
        config (AppletConfig): The pixlet config object.

    Returns:
        dict: A dictionary of data from the Launch Library API, {} when no
            upcoming launch matches, or None on an error.
    """
    skip_cache = config.get(SKIP_CACHE_CONFIG_KEY) or False

    # Determine which API to hit, the real API has a 15 req/hr rate limit.
    # The dev API has no rate limit, but stale data.
    is_dev = config.get(DEV_CONFIG_KEY)
    if is_dev:
        url_template = DEV_DATA_SOURCE_URL_TEMPLATE
    else:
        url_template = DATA_SOURCE_URL_TEMPLATE

    # Permit a search if user provides their own API key, or if hitting the dev API.
    api_key = config.get(API_KEY_CONFIG_KEY)
    search = "spacex"
    custom_search = config.get(SEARCH_CONFIG_KEY)
    if (api_key or is_dev) and custom_search and custom_search.lower() != "spacex":
        print("Using custom search \"{}\"".format(custom_search))
        search = custom_search

    headers = {}
    if api_key:
        headers["Authorization"] = "Token {}".format(api_key)

    url = url_template.format(search, headers = headers)
    if config.bool(HIDE_TBD_CONFIG_KEY, False):
        url += "&status__ids=" + SCHEDULED_STATUS_IDS
    rockets = [name for key, name in ROCKETS if config.bool(key, True)]
    if search != "spacex" or len(rockets) in (0, len(ROCKETS)):
        return get_launch(url, CACHE_TTL_SECONDS if not skip_cache else 0)

    # Each request is cached longer so that together they stay within the
    # free API's 15 requests an hour.
    ttl = CACHE_TTL_SECONDS * len(rockets) if not skip_cache else 0
    launches = [get_launch(url + "&rocket__configuration__name=" + name.replace(" ", "%20"), ttl) for name in rockets]
    soonest = None
    for launch in launches:
        if launch and (not soonest or launch_time(launch) < launch_time(soonest)):
            soonest = launch
    if soonest:
        return soonest
    return None if None in launches else {}

def launch_time(launch):
    """Returns the launch's NET (no earlier than) time as a Unix timestamp.

    Args:
        launch (dict): A launch object as returned from the Launch Library API.

    Returns:
        int: Seconds since the Unix epoch.
    """

    return time.parse_time(launch.get("net")).unix

def get_launch(url, ttl):
    """Returns the first launch from an upcoming launch API request.

    Args:
        url (str): The upcoming launch API URL.
        ttl (int): How long to cache the response, in seconds.

    Returns:
        dict: A dictionary of data from the Launch Library API, {} when no
            upcoming launch matches, or None on an error.
    """

    response = http.get(url, ttl_seconds = ttl)
    if response.status_code != 200:
        return None

    body = response.json()
    if not body:
        return None

    results = body.get("results")
    if type(results) != "list":
        return None
    if len(results) == 0:
        return {}
    if len(results) != 1:
        return None

    launch = results[0]

    return launch

def get_launch_image(launch):
    """Returns a binary string of the image associated with the launch.

    Args:
        launch (dict): A launch object as returned from the Launch Library API.

    Returns:
        str: A string of binary image data.
    """

    image_url = launch.get("image")

    if not image_url or type(image_url) != "string":
        return None

    response = http.get(image_url, ttl_seconds = CACHE_TTL_SECONDS)
    if response.status_code != 200:
        return None

    image = response.body()

    return image

def get_launch_text(launch, local_time):
    """Returns text to display about the launch.

    Args:
        launch (dict): A launch object as returned from the Launch Library API.
        local_time (bool): Show the window start in the display's time zone
            instead of UTC.

    Returns:
        name (str): The name of the mission.
        status (str): An abbreviation for the current status of the mission.
        status_color (str): A hex color to display the status in.
        window_start_day (str): The date the launch window opens.
        window_start_time (str): The time the launch window opens.
    """

    name = launch.get("mission", {}).get("name", None)
    status = launch.get("status", {}).get("abbrev", None)
    status_color = "#a7a9ac"
    if status == "Go" or "Success":
        status_color = "#008f0c"
    elif status == "Failure":
        status_color = "#8f0926"

    window_start = launch.get("window_start", None)
    if not window_start:
        return None, None, None, None, None
    window_start_parsed = time.parse_time(window_start)
    if local_time:
        window_start_parsed = window_start_parsed.in_location(time.tz())
    window_start_day = window_start_parsed.format("01-02-06")
    window_start_time = window_start_parsed.format("15:04MST")

    return name, status, status_color, window_start_day, window_start_time

def render_error():
    """Returns an error screen.

    Returns:
       render.Root: The root object to render.
    """

    return render.Root(
        child = render.Stack(
            children = [
                render.Image(ERROR_IMAGE, width = WIDTH, height = HEIGHT),
                render.Box(
                    child = render.WrappedText("Houston, we have a problem...", font = FONT, color = "#000000", width = ERROR_TEXT_WIDTH),
                    width = WIDTH,
                    height = ERROR_TEXT_HEIGHT,
                ),
            ],
        ),
    )
