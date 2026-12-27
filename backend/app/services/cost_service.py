
from dataclasses import dataclass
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


@dataclass(frozen=True)
class EdgeAssessment:
    """Profile rules only. Passing does not certify safe passage."""

    conflicts: tuple[str, ...]
    missing: tuple[str, ...]

    @property
    def status(self) -> str:
        if self.conflicts:
            return "blocked"
        if self.missing:
            return "insufficient_data"
        return "passes_filters"


def assess_edge(edge, profile, preferences) -> EdgeAssessment:
    if not edge.is_active:
        return EdgeAssessment(("inactive",), ())

    conflicts = []
    missing = []
    stairs = edge.edge_type.strip().lower() == "stairs"
    if stairs and (profile == "wheelchair" or preferences.avoid_stairs):
        conflicts.append("stairs")

    # On steps the importer derives False from the stair tag itself.
    # Do not claim there was a separate wheelchair=no observation.
    if profile == "wheelchair" and not stairs:
        if edge.wheelchair_accessible is False:
            conflicts.append("wheelchair_excluded")
        elif edge.wheelchair_accessible is not True:
            missing.append("wheelchair_access")

    if preferences.max_slope is not None:
        if edge.slope is None:
            missing.append("slope")
        elif edge.slope > preferences.max_slope:
            conflicts.append("too_steep")

    if preferences.min_width is not None:
        if edge.width is None:
            missing.append("width")
        elif edge.width < preferences.min_width:
            conflicts.append("too_narrow")

    return EdgeAssessment(tuple(conflicts), tuple(missing))


def calculate_edge_cost(
    edge: Edge,
    profile: MobilityProfile,
    preferences: AccessibilityPreferences
) -> float | None:

    if assess_edge(edge, profile, preferences).status != "passes_filters":
        return None

    surface = (edge.surface_type or "").strip().lower()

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
