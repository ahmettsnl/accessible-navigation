
from app.schemas.route import RouteWarning

from app.services.dynamic_obstacle_service import (
    get_report_multiplier
)


def get_route_warnings(
    reports,
    profile: str,
    route_edge_ids: set[int]
) -> list[RouteWarning]:

    warnings = []

    for report in reports:

        if report.edge_id not in route_edge_ids:
            continue

        multiplier = get_report_multiplier(
            report,
            profile
        )

        if multiplier is None or multiplier <= 1:
            continue

        report_name = report.report_type.replace(
            "_", " "
        )

        warnings.append(
            RouteWarning(
                report_id=report.id,
                edge_id=report.edge_id,
                report_type=report.report_type,
                message=(
                    f"An approved {report_name} "
                    "report affects this route."
                ),
                cost_multiplier=multiplier
            )
        )

    return warnings
