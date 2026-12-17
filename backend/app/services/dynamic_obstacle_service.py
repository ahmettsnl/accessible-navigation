
from pydantic import ValidationError
from sqlalchemy.orm import Session

from app.schemas.report import RoutingImpact

from app.services.report_service import (
    get_active_obstacle_reports,
    PARTIAL_IMPACT_TYPES
)


def get_report_multiplier(
    report,
    profile: str
) -> float | None:

    if report.report_type not in PARTIAL_IMPACT_TYPES:
        return None

    if report.routing_impact is None:
        return None

    try:
        impact = RoutingImpact.model_validate(
            report.routing_impact
        )

    except ValidationError:
        return None

    if impact.impact_type == "full_block":
        return None

    if profile not in impact.affected_profiles:
        return 1.0

    if impact.impact_type == "profile_block":
        return None

    if impact.impact_type == "cost_penalty":
        return impact.cost_multiplier

    return None


def get_edge_impacts(
    db: Session,
    area_id: int,
    profile: str,
    active_reports=None
) -> dict[int, float | None]:

    reports = (
        active_reports
        if active_reports is not None
        else get_active_obstacle_reports(db, area_id)
    )

    impacts = {}

    for report in reports:

        edge_id = report.edge_id

        if edge_id is None:
            continue

        multiplier = get_report_multiplier(
            report,
            profile
        )

        if multiplier is None:

            impacts[edge_id] = None
            continue

        if edge_id in impacts and impacts[edge_id] is None:
            continue

        impacts[edge_id] = max(
            impacts.get(edge_id, 1.0),
            multiplier
        )

    return impacts
