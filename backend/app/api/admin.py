
from typing import Literal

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
