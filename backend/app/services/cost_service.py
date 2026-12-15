
from app.models.edge import Edge

from app.schemas.accessibility import (
    AccessibilityPreferences,
    MobilityProfile
)


ROUGH_SURFACES = {
    "gravel",
    "sand",
    "dirt",
    "grass",
    "cobblestone",
    "unpaved"
}


def calculate_edge_cost(
    edge: Edge,
    profile: MobilityProfile,
    preferences: AccessibilityPreferences
) -> float | None:

    if not edge.is_active:
        return None

    edge_type = edge.edge_type.strip().lower()

    surface = (
        edge.surface_type or ""
    ).strip().lower()

    # Wheelchair accessibility
    if profile == "wheelchair":
        if edge_type == "stairs":
            return None

        if edge.wheelchair_accessible is not True:
            return None

    # Stairs restriction
    if preferences.avoid_stairs:
        if edge_type == "stairs":
            return None

    # Maximum slope restriction
    if preferences.max_slope is not None:
        if edge.slope is None:
            return None

        if edge.slope > preferences.max_slope:
            return None

    # Minimum width restriction
    if preferences.min_width is not None:
        if edge.width is None:
            return None

        if edge.width < preferences.min_width:
            return None

    cost = float(edge.distance)

    # Rough surface penalty
    if preferences.avoid_rough_surfaces:
        if surface in ROUGH_SURFACES:
            cost *= 1.5

        elif not surface:
            cost *= 1.2

    # Dynamic slope penalty
    if preferences.avoid_steep_slopes:
        if edge.slope is not None:
            cost *= 1 + (edge.slope / 100) * 5

    return round(cost, 4)
