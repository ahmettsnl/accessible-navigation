
from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy import or_
from sqlalchemy.orm import Session

from app.models.report import Report
from app.models.area import Area
from app.models.edge import Edge
from app.models.node import Node
from app.models.user import User

from app.schemas.report import ReportCreate
from app.schemas.report import RoutingImpact

from app.services.integrity_service import (
    is_node_available
)

from datetime import datetime, timezone, timedelta

from app.schemas.report import (
    ReportReview,
    ReportStatus,
    ReportType
)

def validate_report_edge(
    db: Session,
    area_id: int,
    edge_id: int
):

    edge = db.get(Edge, edge_id)

    if not edge or not edge.is_active:
        raise HTTPException(
            status_code=404,
            detail="Edge is unavailable"
        )

    start_node = db.get(Node, edge.start_node_id)
    end_node = db.get(Node, edge.end_node_id)

    if not start_node or not end_node:
        raise HTTPException(
            status_code=400,
            detail="Invalid edge connection"
        )

    if (
        start_node.area_id != area_id
        or end_node.area_id != area_id
    ):
        raise HTTPException(
            status_code=400,
            detail="Edge does not belong to this area"
        )

    if (
        not is_node_available(db, start_node)
        or not is_node_available(db, end_node)
    ):
        raise HTTPException(
            status_code=400,
            detail="Edge nodes are unavailable"
        )

    return edge


def create_report(
    db: Session,
    data: ReportCreate,
    current_user: User
):

    area = db.get(Area, data.area_id)

    if not area or not area.is_active:
        raise HTTPException(
            status_code=404,
            detail="Area is unavailable"
        )

    if data.edge_id is not None:

        validate_report_edge(
            db,
            data.area_id,
            data.edge_id
        )

    report = Report(
        user_id=current_user.id,
        **data.model_dump(),
        status="pending"
    )

    db.add(report)
    db.commit()
    db.refresh(report)

    return report

OBSTACLE_REPORT_TYPES = {
    "road_construction",
    "blocked_road",
    "broken_elevator",
    "blocked_ramp",
    "road_damage",
    "temporary_obstacle"
}


ALLOWED_STATUS_TRANSITIONS = {
    "pending": {"approved", "rejected"},
    "approved": {"resolved"},
    "rejected": set(),
    "resolved": set()
}

PARTIAL_IMPACT_TYPES = {
    "road_damage",
    "temporary_obstacle"
}

def get_my_reports(
    db: Session,
    user_id: int
):

    return db.scalars(
        select(Report)
        .where(Report.user_id == user_id)
        .order_by(Report.created_at.desc())
    ).all()


def get_my_report(
    db: Session,
    report_id: int,
    user_id: int
):

    report = db.scalar(
        select(Report).where(
            Report.id == report_id,
            Report.user_id == user_id
        )
    )

    if not report:
        raise HTTPException(
            status_code=404,
            detail="Report not found"
        )

    return report


def get_reports(
    db: Session,
    status: ReportStatus | None = None,
    area_id: int | None = None,
    report_type: ReportType | None = None,
    limit: int = 100,
    offset: int = 0
):

    query = select(Report)

    if status is not None:
        query = query.where(
            Report.status == status
        )

    if area_id is not None:
        query = query.where(
            Report.area_id == area_id
        )

    if report_type is not None:
        query = query.where(
            Report.report_type == report_type
        )

    query = (
        query
        .order_by(
            Report.created_at.desc(),
            Report.id.desc()
        )
        .offset(offset)
        .limit(limit)
    )

    return db.scalars(query).all()


def get_report_by_id(
    db: Session,
    report_id: int
):

    report = db.get(Report, report_id)

    if not report:
        raise HTTPException(
            status_code=404,
            detail="Report not found"
        )

    return report


def review_report(
    db: Session,
    report_id: int,
    data: ReportReview,
    current_admin: User
):

    report = db.scalar(
        select(Report)
        .where(Report.id == report_id)
        .with_for_update()
    )

    if not report:
        raise HTTPException(
            status_code=404,
            detail="Report not found"
        )

    if current_admin.role != "admin":
        raise HTTPException(
            status_code=403,
            detail="Admin access required"
        )

    if report.user_id == current_admin.id:
        raise HTTPException(
            status_code=403,
            detail="You cannot review your own report"
        )

    allowed_statuses = ALLOWED_STATUS_TRANSITIONS.get(
        report.status,
        set()
    )

    if data.status not in allowed_statuses:
        raise HTTPException(
            status_code=409,
            detail="Invalid report status transition"
        )

    now = datetime.now(timezone.utc)

    if data.routing_impact is not None:

        if (
            data.status != "approved"
            or report.report_type not in OBSTACLE_REPORT_TYPES
        ):
            raise HTTPException(
                status_code=400,
                detail="Routing impact can only be set during obstacle approval"
            )

    if data.status != "approved":

        if (
            data.edge_id is not None
            or data.expires_at is not None
        ):
            raise HTTPException(
                status_code=400,
                detail="Edge and expiry can only be set during approval"
            )

    if data.status == "approved":

        area = db.get(Area, report.area_id)

        if not area or not area.is_active:
            raise HTTPException(
                status_code=400,
                detail="Report area is unavailable"
            )

        edge_id = (
            data.edge_id
            if data.edge_id is not None
            else report.edge_id
        )

        if edge_id is not None:

            validate_report_edge(
                db,
                report.area_id,
                edge_id
            )

        if (
            report.report_type in OBSTACLE_REPORT_TYPES
            and edge_id is None
        ):
            raise HTTPException(
                status_code=400,
                detail="An edge must be assigned to approve this obstacle"
            )

        expires_at = data.expires_at

        if expires_at is not None:

            if (
                expires_at.tzinfo is None
                or expires_at.utcoffset() is None
            ):
                raise HTTPException(
                    status_code=400,
                    detail="Expiry must include a timezone"
                )

            if expires_at <= now:
                raise HTTPException(
                    status_code=400,
                    detail="Expiry date must be in the future"
                )

        elif report.report_type in OBSTACLE_REPORT_TYPES:

            expires_at = now + timedelta(hours=72)

        
        if report.report_type in OBSTACLE_REPORT_TYPES:

            impact = data.routing_impact or RoutingImpact(
                impact_type="full_block"
            )

            if (
                report.report_type not in PARTIAL_IMPACT_TYPES
                and impact.impact_type != "full_block"
            ):
                raise HTTPException(
                    status_code=400,
                    detail="This obstacle requires a full block"
                )

            report.routing_impact = impact.model_dump(
                mode="json"
            )

        report.edge_id = edge_id
        report.expires_at = expires_at

    report.status = data.status
    report.reviewed_by = current_admin.id
    report.review_note = data.review_note
    report.reviewed_at = now

    db.commit()
    db.refresh(report)

    return report


def get_active_obstacle_reports(
    db: Session,
    area_id: int
):

    now = datetime.now(timezone.utc)

    area = db.get(Area, area_id)

    if not area or not area.is_active:
        raise HTTPException(
            status_code=404,
            detail="Area is unavailable"
        )

    query = (
        select(Report)
        .join(Edge, Report.edge_id == Edge.id)
        .where(
            Report.area_id == area_id,
            Report.status == "approved",
            Report.report_type.in_(
                OBSTACLE_REPORT_TYPES
            ),
            Report.edge_id.is_not(None),
            Report.reviewed_at.is_not(None),
            Edge.is_active.is_(True),
            or_(
                Report.expires_at.is_(None),
                Report.expires_at > now
            )
        )
        .order_by(Report.created_at.desc())
    )

    return db.scalars(query).all()

