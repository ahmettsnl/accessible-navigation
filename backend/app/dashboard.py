"""Read-only admin dashboard. Use the existing admin dependency on every route."""
from datetime import datetime, timedelta, timezone
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, Query, Response
from pydantic import BaseModel
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.dependencies import require_admin
from app.db.session import get_db
from app.models.area import Area
from app.models.report import Report
from app.models.user import User

router = APIRouter(prefix="/dashboard", dependencies=[Depends(require_admin)])


class Dashboard(BaseModel):
    area_id: int
    area_name: str
    generated_at: datetime
    accounts: int
    enabled: int
    admins: int
    new_accounts: int
    reports: int
    new_reports: int
    pending: int
    approved: int
    rejected: int
    resolved: int
    expired_approved: int


class AccountRow(BaseModel):
    id: int
    full_name: str
    role: Literal["user", "admin"]
    is_active: bool


class AccountPage(BaseModel):
    items: list[AccountRow]
    next_before: int | None


@router.get("", response_model=Dashboard)
def dashboard_summary(
    response: Response,
    area_id: int = Query(gt=0),
    db: Session = Depends(get_db),
):
    response.headers["Cache-Control"] = "private, no-store"
    area = db.scalar(select(Area.name).where(Area.id == area_id, Area.is_active.is_(True)))
    if area is None:
        raise HTTPException(status_code=404, detail="Active area not found")
    now = datetime.now(timezone.utc)
    since = now - timedelta(days=7)
    # Keep each set of totals in one aggregate query. Never fetch account
    # secrets, profile fields, locations or report descriptions here.
    users = db.execute(select(
        func.count(User.id).label("accounts"),
        func.count(User.id).filter(User.is_active.is_(True)).label("enabled"),
        func.count(User.id).filter(User.role == "admin").label("admins"),
        func.count(User.id).filter(User.created_at.between(since, now)).label("new_accounts"),
    )).mappings().one()
    reports = db.execute(select(
        func.count(Report.id).label("reports"),
        func.count(Report.id).filter(Report.created_at.between(since, now)).label("new_reports"),
        *(func.count(Report.id).filter(Report.status == state).label(state)
          for state in ("pending", "approved", "rejected", "resolved")),
        func.count(Report.id).filter(
            Report.status == "approved", Report.expires_at <= now
        ).label("expired_approved"),
    ).where(Report.area_id == area_id)).mappings().one()
    return Dashboard(area_id=area_id, area_name=area, generated_at=now, **users, **reports)


@router.get("/accounts", response_model=AccountPage)
def dashboard_accounts(
    response: Response,
    state: Literal["all", "enabled", "disabled", "admin"] = "all",
    before: int | None = Query(default=None, gt=0),
    limit: int = Query(default=10, ge=1, le=50),
    db: Session = Depends(get_db),
):
    response.headers["Cache-Control"] = "private, no-store"
    statement = select(User.id, User.full_name, User.role, User.is_active)
    if state == "admin":
        statement = statement.where(User.role == "admin")
    elif state != "all":
        statement = statement.where(User.is_active.is_(state == "enabled"))
    if before is not None:
        statement = statement.where(User.id < before)
    rows = db.execute(statement.order_by(User.id.desc()).limit(limit + 1)).mappings().all()
    entries = [AccountRow(**row) for row in rows[:limit]]
    return AccountPage(items=entries, next_before=entries[-1].id if len(rows) > limit else None)
