
import math


def parse_width(value):

    if value is None:
        return None

    try:
        value = float(
            str(value).strip().removesuffix("m").strip()
        )

        return value if math.isfinite(value) and value > 0 else None

    except (ValueError, TypeError):
        return None


def parse_slope(value):

    if value is None:
        return None

    try:
        value = str(value).strip()

        if not value.endswith("%"):
            return None

        slope = abs(float(value[:-1]))

        return slope if math.isfinite(slope) else None

    except (ValueError, TypeError):
        return None


def map_osm_tags(tags: dict):

    highway = tags.get("highway")
    wheelchair = tags.get("wheelchair")

    if highway == "steps":
        edge_type = "stairs"

    elif tags.get("ramp") == "yes":
        edge_type = "ramp"

    else:
        edge_type = "walkway"

    if edge_type == "stairs":
        wheelchair_accessible = False

    elif wheelchair == "yes":
        wheelchair_accessible = True

    elif wheelchair == "no":
        wheelchair_accessible = False

    else:
        wheelchair_accessible = None

    return {
        "edge_type": edge_type,
        "slope": parse_slope(tags.get("incline")),
        "width": parse_width(tags.get("width")),
        "surface_type": tags.get("surface"),
        "wheelchair_accessible": wheelchair_accessible
    }
