"""Run python -m scripts.mobility_preview from backend to inspect this snapshot.
Use --write to refresh the Dart file, then format it with dart format.
No database or network access. These results never create navigation edges.
"""
import argparse
import contextlib
import io
import json
from pathlib import Path
from types import SimpleNamespace

from app.services.accessibility_service import get_accessibility_preferences
from app.services.cost_service import assess_edge, calculate_edge_cost
from app.services.dijkstra import dijkstra
from app.services.osm_mapping_service import map_osm_tags
from scripts.import_osm_file import load_elements, prepare

BASE = Path(__file__).resolve().parents[1]
PROFILES = {
    "wheelchair": "Wheelchair",
    "crutches": "Crutches",
    "limited_mobility": "Limited mobility",
    "standard": "Standard",
}
# OSM contributors, ODbL. https://www.openstreetmap.org/copyright
# Relevant tags for the exact Girne features in survey_data.dart, 2026-12-22.
STEPS = {638710929: dict(highway="steps", incline="up", ramp="no")}
OTHER = {n: dict(highway="footway") for n in
         (638710928, 638710926, 638710930, 638710925)}


def pilot():
    with contextlib.redirect_stdout(io.StringIO()):
        data = prepare(load_elements(BASE / "test_data/fiu.osm"), True)
    ways = {w["id"]: w["tags"] for w in data["elements"] if w["type"] == "way"}
    if len(ways) != 8 or any(t["highway"] != "service" for t in ways.values()):
        raise ValueError("FIU pilot changed. Review the survey before refreshing.")
    return ways


def edge_from(tags, distance, **fields):
    return SimpleNamespace(**map_osm_tags(tags), distance=distance,
                           is_active=True, is_bidirectional=False, **fields)


def group(ways, profile, prefs):
    # Each preview card represents a homogeneous group, never join segments.
    results = {assess_edge(edge_from(tags, 1), profile, prefs)
               for tags in ways.values()}
    if len(results) != 1:
        raise ValueError("Mixed evidence. Review each way separately.")
    return results.pop()


def describe(result):
    if result.conflicts == ("stairs",):
        return "Excluded by the stairs rule"
    if result.conflicts:
        raise ValueError("Review new conflicts before updating the preview.")
    if result.missing:
        names = {"wheelchair_access": "wheelchair access",
                 "slope": "slope", "width": "clear width"}
        parts = [names[k] for k in result.missing]
        return "Missing " + (", ".join(parts[:-1]) + " and " if len(parts) > 1 else "") + parts[-1]
    return "Passes profile filters. Access remains unverified."


def example(profile, prefs):
    """Invented graph. Node 1 to 6. Distances in metres, weights are costs."""
    base = dict(highway="footway", surface="asphalt", width="1.20",
                incline="0%", wheelchair="yes")
    choices = {
        2: ("Stairs", 50, dict(base, highway="steps", wheelchair="no")),
        3: ("9% slope", 70, dict(base, incline="9%", wheelchair="no")),
        4: ("0.85 m wide", 120, dict(base, width="0.85", wheelchair="no")),
        5: ("Wide, level path", 150, base),
    }
    graph = {n: [] for n in range(1, 7)}
    for n, (_, length, tags) in choices.items():
        for i, (a, b) in enumerate(((1, n), (n, 6))):
            edge = edge_from(tags, length / 2, id=2*n+i, start_node_id=a, end_node_id=b)
            weight = calculate_edge_cost(edge, profile, prefs)
            if weight is None:
                continue
            graph[a].append(dict(
                neighbor=b, edge=edge, edge_id=edge.id, start_node_id=a, end_node_id=b,
                cost=weight, distance=edge.distance, edge_type=edge.edge_type,
                type=edge.edge_type, length=edge.distance, slope=edge.slope,
                width=edge.width, surface_type=edge.surface_type,
                wheelchair_accessible=edge.wheelchair_accessible, warnings=[],
            ))
    found = dijkstra(graph, 1, 6)
    if not found:
        raise ValueError("No example path for " + profile)
    name = choices[found["node_ids"][1]][0]
    return name, float(found["total_distance"]), float(found["total_cost"])


WHY = {
    "standard": "The shortest path includes stairs, which this profile allows.",
    "crutches": "Stairs are excluded. The 9% path fits the 10% limit and has the lowest remaining cost.",
    "limited_mobility": "Stairs and the 9% slope are excluded. The 0.85 m path meets the 0.80 m minimum.",
    "wheelchair": "Only the wide, level path meets all rules, including the wheelchair access requirement.",
}


def snapshot():
    campus = pilot()
    for profile, title in PROFILES.items():
        prefs = get_accessibility_preferences(profile, None)
        rules = []
        if prefs.avoid_stairs:
            rules.append("No stairs")
        if profile == "wheelchair":
            rules.append("Wheelchair access required")
        if prefs.max_slope is not None:
            rules.append(f"Slope up to {prefs.max_slope:g}%")
        if prefs.min_width is not None:
            rules.append(f"Width at least {prefs.min_width:.2f} m")
        name, metres, _ = example(profile, prefs)
        yield dict(
            label=title,
            rules=" · ".join(rules) or "Stairs allowed · No slope or width limits",
            campus=describe(group(campus, profile, prefs)),
            stairs=describe(group(STEPS, profile, prefs)),
            other=describe(group(OTHER, profile, prefs)),
            example=f"{metres:g} m · {name}",
            reason=WHY[profile],
        )


def render(rows):
    lines = [
        "// Generated by backend/scripts/mobility_preview.py. Default profiles only.",
        "// OSM contributors (ODbL) https://www.openstreetmap.org/copyright",
        "// The example field comes from a separate synthetic graph.",
        "const mobilitySamples = [",
    ]
    for row in rows:
        lines.append("  (")
        for key, value in row.items():
            text = json.dumps(value, ensure_ascii=False).replace("$", r"\$")
            lines.append(f"    {key}: {text},")
        lines.append("  ),")
    return "\n".join(lines + ["];", ""])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args()
    rows = list(snapshot())
    print("OSM contributors (ODbL) https://www.openstreetmap.org/copyright")
    print("Unverified map tags. Distances below are synthetic examples only.")
    for row in rows:
        print(row)
    if args.write:
        out = BASE.parent / "frontend/lib/fiu_campus/mobility_samples.dart"
        out.write_text(render(rows), encoding="utf-8")
