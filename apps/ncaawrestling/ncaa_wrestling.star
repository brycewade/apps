"""
Applet: NCAA Wrestling
Summary: NCAA wrestling team rankings
Description: The latest NWCA coaches poll team rankings for NCAA men's
(Division I, II or III) or women's wrestling.
Author: brycewade
"""

load("http.star", "http")
load("render.star", "canvas", "render")
load("schema.star", "schema")

WIDTH, HEIGHT = canvas.size()
IS_2X = canvas.is2x()
SCALE = 2 if IS_2X else 1

ROWS = 3
HEADER_HEIGHT = 8 * SCALE
ROW_HEIGHT = 8 * SCALE
RANK_WIDTH = 9 * SCALE
LOGO_BOX_WIDTH = 9 * SCALE
LOGO_WIDTH = 8 * SCALE
LOGO_HEIGHT = 6 * SCALE

HEADER_FONT = "terminus-14" if IS_2X else "tb-8"
LABEL_FONT = "terminus-12" if IS_2X else "CG-pixel-3x5-mono"
RANK_FONT = "terminus-12" if IS_2X else "CG-pixel-4x5-mono"
NAME_FONT = "terminus-12" if IS_2X else "CG-pixel-3x5-mono"
NAME_CHAR_WIDTH = 6 if IS_2X else 4

HEADER_COLOR = "#FFA500"
LABEL_COLOR = "#ffffff"
RANK_COLOR = "#FFA500"
NAME_COLOR = "#ffffff"
VALUE_COLOR = "#bbbbbb"
ROW_COLORS = ["#1a1a1a", "#000000"]

# NWCA rankings feed: free, no key; asks for no more than one request a minute
# and credit to the poll it names (see README).
API = "https://rankings.nwcatech.org/api/v1/rankings?division=%s&type=%s"
RANKINGS_TTL = 3600
LOGO_TTL = 86400

DIVISIONS = {
    "d1-men": ("ncaa-d1-men", "dual-team", "D1 MEN"),
    "d2-men": ("ncaa-d2-men", "tournament-team", "D2 MEN"),
    "d3-men": ("ncaa-d3-men", "dual-team", "D3 MEN"),
    "women": ("ncaa-nc-women", "tournament-team", "WOMEN"),
}

# Per poll, the first of these columns it has is shown at the right of each row.
VALUE_FIELDS = ["record", "dual_record", "points", "total_pts"]

NAME_PREFIXES = [("North ", "N. "), ("Northern ", "N. "), ("South ", "S. "), ("Southern ", "S. "), ("East ", "E. "), ("Eastern ", "E. "), ("West ", "W. "), ("Western ", "W. "), ("Central ", "C. ")]
NAME_NICKNAMES = {"Army West Point": "Army"}

def main(config):
    division, ranking_type, title = DIVISIONS.get(config.get("division", "d1-men"), DIVISIONS["d1-men"])
    count = config.get("teams", "10")
    speed = int(config.get("rotationSpeed", "5"))
    show_logos = config.bool("logos", True)

    res = http.get(API % (division, ranking_type), ttl_seconds = RANKINGS_TTL)
    if res.status_code != 200:
        return []
    data = res.json()
    teams = data.get("rankings", [])
    if not teams:
        return []
    if count != "all":
        teams = teams[:int(count)]

    header = header_row(title, short_label(data.get("release", {}).get("label", "")))
    pages = []
    for start in range(0, len(teams), ROWS):
        rows = [team_row(t, i, show_logos) for i, t in enumerate(teams[start:start + ROWS])]
        pages.append(render.Column(children = [header] + rows))

    return render.Root(
        delay = speed * 1000,
        show_full_animation = True,
        child = render.Animation(children = pages),
    )

def short_label(label):
    # "Week 6" -> "Wk 6", "Ranking #2" -> "#2"
    if label.startswith("Week "):
        return "Wk " + label[5:]
    if label.startswith("Ranking "):
        return label[8:]
    return label

def header_row(title, label):
    left = ("NWCA " + title) if IS_2X else title
    return render.Box(
        width = WIDTH,
        height = HEADER_HEIGHT,
        child = render.Row(
            expanded = True,
            main_align = "space_between",
            cross_align = "center",
            children = [
                render.Text(left, font = HEADER_FONT, color = HEADER_COLOR),
                render.Text(label, font = LABEL_FONT, color = LABEL_COLOR),
            ],
        ),
    )

def team_name(name):
    # Strip first-place votes "(15)" and state hints "(IA)".
    if name.endswith(")") and name.rfind(" (") > 0:
        name = name[:name.rfind(" (")]
    name = NAME_NICKNAMES.get(name, name)
    for long, short in NAME_PREFIXES:
        if name.startswith(long) and len(name) > len(long):
            name = short + name[len(long):]
            break
    if name.endswith(" State"):
        name = name[:-len(" State")] + " St"
    return name

def fit(name, chars):
    # Keep " St" when trimming, so "Minnesota St" doesn't become "Minnesota".
    if len(name) <= chars:
        return name
    if name.endswith(" St") and chars > 4:
        return name[:chars - 3].rstrip() + " St"
    return name[:chars]

def team_value(team):
    for field in VALUE_FIELDS:
        v = team.get(field)
        if v:
            v = str(v).strip("()")
            if v.endswith(".0"):
                v = v[:-2]
            return v
    return ""

def logo(url):
    if not url:
        return None
    res = http.get(url, ttl_seconds = LOGO_TTL)
    if res.status_code != 200:
        return None
    return res.body()

def team_row(team, i, show_logos):
    value = team_value(team)
    value_width = (len(value) * NAME_CHAR_WIDTH) + SCALE
    logo_width = LOGO_BOX_WIDTH if show_logos else 0
    name_width = WIDTH - RANK_WIDTH - logo_width - value_width
    name = fit(team_name(team.get("name", "")), max(1, (name_width - SCALE) // NAME_CHAR_WIDTH))

    children = [
        render.Box(
            width = RANK_WIDTH,
            height = ROW_HEIGHT,
            child = render.Text(str(int(team.get("rank", 0))), font = RANK_FONT, color = RANK_COLOR),
        ),
    ]
    if show_logos:
        image = logo(team.get("logo_url"))
        children.append(render.Box(
            width = LOGO_BOX_WIDTH,
            height = ROW_HEIGHT,
            child = render.Image(image, width = LOGO_WIDTH, height = LOGO_HEIGHT) if image else None,
        ))
    children.extend([
        render.Box(
            width = name_width,
            height = ROW_HEIGHT,
            child = render.Row(
                expanded = True,
                main_align = "start",
                cross_align = "center",
                children = [render.Box(width = SCALE, height = 1), render.Text(name, font = NAME_FONT, color = NAME_COLOR)],
            ),
        ),
        render.Box(
            width = value_width,
            height = ROW_HEIGHT,
            child = render.Row(
                expanded = True,
                main_align = "end",
                cross_align = "center",
                children = [render.Text(value, font = NAME_FONT, color = VALUE_COLOR)],
            ),
        ),
    ])
    return render.Box(
        width = WIDTH,
        height = ROW_HEIGHT,
        color = ROW_COLORS[i % 2],
        child = render.Row(cross_align = "center", children = children),
    )

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Dropdown(
                id = "division",
                name = "Division",
                desc = "Which NWCA coaches poll to show",
                icon = "trophy",
                default = "d1-men",
                options = [
                    schema.Option(display = "NCAA Division I men", value = "d1-men"),
                    schema.Option(display = "NCAA Division II men", value = "d2-men"),
                    schema.Option(display = "NCAA Division III men", value = "d3-men"),
                    schema.Option(display = "NCAA women", value = "women"),
                ],
            ),
            schema.Dropdown(
                id = "teams",
                name = "Teams to show",
                desc = "How far down the rankings to go",
                icon = "listOl",
                default = "10",
                options = [
                    schema.Option(display = "Top 5", value = "5"),
                    schema.Option(display = "Top 10", value = "10"),
                    schema.Option(display = "Top 25", value = "25"),
                    schema.Option(display = "All ranked", value = "all"),
                ],
            ),
            schema.Dropdown(
                id = "rotationSpeed",
                name = "Seconds per page",
                desc = "How long each page of three teams is shown",
                icon = "stopwatch",
                default = "5",
                options = [
                    schema.Option(display = "3", value = "3"),
                    schema.Option(display = "5", value = "5"),
                    schema.Option(display = "8", value = "8"),
                ],
            ),
            schema.Toggle(
                id = "logos",
                name = "Show logos",
                desc = "Show each team's logo",
                icon = "image",
                default = True,
            ),
        ],
    )
