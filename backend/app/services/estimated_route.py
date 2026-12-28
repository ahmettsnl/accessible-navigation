"""Isolated FIU study graph. Never mutate a database edge or relax live routing."""
from collections import Counter
from math import isfinite
from typing import Literal

from fastapi import HTTPException
from pydantic import BaseModel, StrictBool
from sqlalchemy import select

from app.models import Edge, Node
from app.schemas.route import RouteRequest, RouteWarning
from app.schemas.accessibility import MobilityProfile
from app.services.accessibility_service import get_accessibility_preferences
from app.services.alternative_route_service import route_options
from app.services.cost_service import assess_edge, ROUGH_SURFACES
from app.services.dijkstra import dijkstra
from app.services.dynamic_obstacle_service import get_edge_impacts
from app.services.fiu45_snapshot import POINTS, LINKS
from app.services.report_service import get_active_obstacle_reports
from app.services.route_warning_service import get_route_warnings

LENGTHS = {frozenset((a, b)): length for a, b, length in LINKS}
# Prototype ranking weights. Not a safety standard or a physiological model.
GRADE_WEIGHT = {"standard": 1/100, "wheelchair": 2/64,
                "crutches": 1/100, "limited_mobility": 1/64}


class EstimateRequest(RouteRequest):
    acknowledge_unverified: StrictBool


class EstimateOption(BaseModel):
    kind: Literal["best_score", "shortest", "alternative"]
    node_ids: list[int]
    total_distance: float
    score: float
    grade_cost: float
    surface_cost: float
    report_cost: float
    max_section_grade: float
    short_sections: int
    widths_unknown: int
    wheelchair_unknown: int
    warnings: list[RouteWarning]


class EstimateResponse(BaseModel):
    mode: Literal["estimated"] = "estimated"
    access_verified: Literal[False] = False
    profile: MobilityProfile
    options: list[EstimateOption]


def _match(node):
    if node.latitude is None or node.longitude is None:
        return None
    for index, (lat, lon, _) in POINTS.items():
        if abs(node.latitude - lat) < 1e-6 and abs(node.longitude - lon) < 1e-6:
            return index
    return None


def _eligible_grade(edge, pair, prefs, data, multiplier):
    length = edge.distance
    expected = LENGTHS.get(pair)
    if expected is None or not isfinite(length) or abs(length - expected) > 0.05:
        return None
    if edge.edge_type.strip().lower() != "walkway":
        return None
    if multiplier is None or not isfinite(multiplier) or multiplier < 1:
        return None
    if edge.width is not None and (not isfinite(edge.width) or edge.width <= 0):
        return None
    if edge.slope is not None and not isfinite(edge.slope):
        return None
    if assess_edge(edge, data.profile, prefs).conflicts:
        return None
    if data.preferences and data.preferences.min_width is not None and edge.width is None:
        return None  # An explicit minimum needs a recorded width.

    a, b = pair
    grade = (abs(edge.slope) if edge.slope is not None else
             100 * abs(POINTS[a][2] - POINTS[b][2]) / length)
    if prefs.max_slope is not None and grade > prefs.max_slope:
        return None
    return grade


def _score(edge, prefs, data, multiplier, grade):
    length = edge.distance
    terrain = length * GRADE_WEIGHT[data.profile] * grade**2 if prefs.avoid_steep_slopes else 0
    surface = (edge.surface_type or "").strip().lower()
    rough = 0
    if prefs.avoid_rough_surfaces:
        rough = length * (0.5 if surface in ROUGH_SURFACES else 0 if surface else 0.2)
    base = length + terrain + rough
    return dict(grade=grade, grade_cost=terrain, surface_cost=rough,
                report_cost=base*(multiplier-1), cost=round(base*multiplier, 6),
                widths_unknown=int(edge.width is None),
                wheelchair_unknown=int(edge.wheelchair_accessible is None),
                short_sections=int(length < 30))


def _study_links(db, data: RouteRequest):
    """Share eligibility checks. No route scoring or user-facing path here."""
    start, end = data.start_node_id, data.end_node_id
    if start == end:
        raise HTTPException(400, "Select different points")
    first = db.get(Node, start)
    if first is None or not first.is_active or first.floor_id is not None or not _match(first):
        raise HTTPException(404, "Outside FIU terrain coverage")
    area = first.area_id
    # Checks active area and selects only approved, unexpired edge impacts.
    reports = get_active_obstacle_reports(db, area)
    impacts = get_edge_impacts(db, area, data.profile, active_reports=reports)
    nodes = db.scalars(select(Node).where(Node.area_id == area, Node.is_active.is_(True),
                       Node.floor_id.is_(None), Node.latitude.between(35.329, 35.331),
                       Node.longitude.between(33.360, 33.363))).all()
    matches = {n.id: k for n in nodes if (k := _match(n)) is not None}
    counts = Counter(matches.values())
    ids = {i: k for i, k in matches.items() if counts[k] == 1}
    if start not in ids or end not in ids:
        raise HTTPException(404, "Outside FIU terrain coverage")
    edges = db.scalars(select(Edge).where(Edge.is_active.is_(True),
                       Edge.start_node_id.in_(list(ids)), Edge.end_node_id.in_(list(ids)))).all()
    # An extra parallel link must not bypass a blocked edge.
    pairs = {e.id: frozenset((ids[e.start_node_id], ids[e.end_node_id])) for e in edges}
    parallel = Counter(pairs.values())
    prefs = get_accessibility_preferences(data.profile, data.preferences)
    links = []
    for e in edges:
        key = pairs[e.id]
        if parallel[key] != 1:
            continue
        multiplier = impacts.get(e.id, 1.0)
        grade = _eligible_grade(e, key, prefs, data, multiplier)
        if grade is not None:
            links.append((e, multiplier, grade))
    return ids, links, prefs, reports


def missing_access_data(db, data: RouteRequest) -> bool:
    """Check connectivity only. Never invent consent or return a path."""
    if data.start_node_id == data.end_node_id:
        return False
    try:
        ids, links, prefs, _ = _study_links(db, data)
    except HTTPException as exc:
        if exc.status_code == 404:
            return False
        raise
    # A disconnected graph or a hard exclusion alone must not trigger an offer.
    neighbors = {i: [] for i in ids}
    for edge, _, _ in links:
        missing = bool(assess_edge(edge, data.profile, prefs).missing)
        a, b = edge.start_node_id, edge.end_node_id
        neighbors[a].append((b, missing))
        if edge.is_bidirectional:
            neighbors[b].append((a, missing))

    def connected(include_unknown):
        seen = {data.start_node_id}
        pending = [data.start_node_id]
        while pending:
            for target, missing in neighbors[pending.pop()]:
                if target in seen or (missing and not include_unknown):
                    continue
                if target == data.end_node_id:
                    return True
                seen.add(target)
                pending.append(target)
        return False

    return connected(True) and not connected(False)


def estimate_routes(db, data: EstimateRequest):
    if not data.acknowledge_unverified:
        raise HTTPException(400, "Acknowledge the unverified preview first")
    start, end = data.start_node_id, data.end_node_id
    ids, links, prefs, reports = _study_links(db, data)
    graph = {i: [] for i in ids}
    metrics = {}
    for e, multiplier, grade in links:
        part = _score(e, prefs, data, multiplier, grade)
        metrics[e.id] = part
        link = dict(edge=e, distance=e.distance, cost=part["cost"])
        graph[e.start_node_id].append(dict(link, neighbor=e.end_node_id))
        if e.is_bidirectional:
            graph[e.end_node_id].append(dict(link, neighbor=e.start_node_id))

    options = []
    for kind, path in route_options(graph, start, end, dijkstra):
        used = {step["edge_id"] for step in path["steps"]}
        def total(key):
            return sum(metrics[i][key] for i in used)
        options.append(EstimateOption(
            kind="best_score" if kind == "recommended" else kind,
            node_ids=path["node_ids"], total_distance=path["total_distance"],
            score=path["total_cost"], grade_cost=round(total("grade_cost"), 4),
            surface_cost=round(total("surface_cost"), 4), report_cost=round(total("report_cost"), 4),
            max_section_grade=round(max(metrics[i]["grade"] for i in used), 4),
            widths_unknown=total("widths_unknown"), wheelchair_unknown=total("wheelchair_unknown"),
            short_sections=total("short_sections"),
            warnings=get_route_warnings(reports, data.profile, used),
        ))
    if not options:
        raise HTTPException(404, "No estimated route")
    return EstimateResponse(profile=data.profile, options=options)
