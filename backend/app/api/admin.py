
from typing import Literal
from app.dashboard import router as dashboard_router
from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session
from app.db.session import get_db
from app.models.user import User
from app.core.dependencies import require_admin
from app.schemas.user import (
    UserResponse,
    AdminUserUpdate
)
from app.services.user_service import (
    get_users,
    get_user_by_id,
    admin_update_user
)
from fastapi import Query
from app.schemas.report import (
    ReportResponse,
    ReportReview,
    ReportStatus,
    ReportType
)
from app.services.report_service import (
    get_reports,
    get_report_by_id,
    review_report
)
from app.schemas.report import EdgeSuggestion
from app.services.edge_suggestion_service import (
    suggest_report_edges
)


router = APIRouter(
    prefix="/admin",
    tags=["Admin"],
    dependencies=[Depends(require_admin)]
)


@router.get(
    "/users",
    response_model=list[UserResponse]
)
def list_users(
    is_active: bool | None = None,
    role: Literal["user", "admin"] | None = None,
    db: Session = Depends(get_db)
):

    return get_users(db, is_active, role)


@router.get(
    "/users/{user_id}",
    response_model=UserResponse
)
def get_user_details(
    user_id: int,
    db: Session = Depends(get_db)
):

    return get_user_by_id(db, user_id)


@router.patch(
    "/users/{user_id}",
    response_model=UserResponse
)
def update_user_status(
    user_id: int,
    data: AdminUserUpdate,
    current_admin: User = Depends(require_admin),
    db: Session = Depends(get_db)
):

    return admin_update_user(
        db,
        user_id,
        data,
        current_admin
    )


@router.get(
    "/reports",
    response_model=list[ReportResponse]
)
def list_reports(
    status: ReportStatus | None = None,
    area_id: int | None = Query(default=None, gt=0),
    report_type: ReportType | None = None,
    limit: int = Query(default=100, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db)
):

    return get_reports(
        db=db,
        status=status,
        area_id=area_id,
        report_type=report_type,
        limit=limit,
        offset=offset
    )


@router.get(
    "/reports/{report_id}",
    response_model=ReportResponse
)
def read_report(
    report_id: int,
    db: Session = Depends(get_db)
):

    return get_report_by_id(
        db,
        report_id
    )


@router.patch(
    "/reports/{report_id}",
    response_model=ReportResponse
)
def update_report(
    report_id: int,
    data: ReportReview,
    db: Session = Depends(get_db),
    current_admin: User = Depends(require_admin)
):

    return review_report(
        db,
        report_id,
        data,
        current_admin
    )


@router.get(
    "/reports/{report_id}/suggested-edges",
    response_model=list[EdgeSuggestion]
)
def get_suggested_edges(
    report_id: int,
    max_distance: float = Query(
        default=50,
        gt=0,
        le=500
    ),
    limit: int = Query(
        default=5,
        ge=1,
        le=20
    ),
    db: Session = Depends(get_db)
):

    return suggest_report_edges(
        db,
        report_id,
        max_distance,
        limit
    )


router.include_router(dashboard_router)
