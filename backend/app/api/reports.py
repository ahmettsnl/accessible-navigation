
from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session
from fastapi import Query
from app.schemas.report import PublicReportResponse
from app.services.report_service import (
    get_active_obstacle_reports
)

from app.db.session import get_db
from app.core.rate_limit import limit_report
from app.core.dependencies import get_current_user
from app.models.user import User
from app.schemas.report import (
    ReportCreate,
    ReportResponse
)

from app.services.report_service import (
    create_report,
    get_my_reports,
    get_my_report
)


router = APIRouter(
    prefix="/reports",
    tags=["Reports"]
)


@router.post(
    "",
    response_model=ReportResponse,
    status_code=201,
    dependencies=[Depends(limit_report)]
)
def submit_report(
    data: ReportCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):

    return create_report(
        db,
        data,
        current_user
    )


@router.get(
    "/me",
    response_model=list[ReportResponse]
)
def list_my_reports(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):

    return get_my_reports(
        db,
        current_user.id
    )


@router.get(
    "/me/{report_id}",
    response_model=ReportResponse
)
def read_my_report(
    report_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user)
):

    return get_my_report(
        db,
        report_id,
        current_user.id
    )


@router.get(
    "/public",
    response_model=list[PublicReportResponse]
)
def list_public_reports(
    area_id: int = Query(gt=0),
    db: Session = Depends(get_db)
):

    return get_active_obstacle_reports(
        db,
        area_id
    )
