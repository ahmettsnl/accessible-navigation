
from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from fastapi.security import OAuth2PasswordRequestForm
from app.schemas.auth import TokenResponse
from app.services.auth_service import authenticate_user

from app.core.dependencies import get_current_user
from app.models.user import User
from app.core.rate_limit import (
    limit_login,
    limit_register
)

from app.db.session import get_db
from app.schemas.user import UserCreate, UserResponse
from app.services.user_service import create_user

from app.schemas.user import UserUpdate, PasswordChange

from app.services.user_service import (
    update_user_profile,
    change_user_password
)
from app.navigation_profile import register_navigation_profile


router = APIRouter(
    prefix="/auth",
    tags=["Authentication"]
)


@router.post(
    "/register",
    response_model=UserResponse,
    status_code=201,
    dependencies=[Depends(limit_register)]
)
def register(
    data: UserCreate,
    db: Session = Depends(get_db)
):

    return create_user(db, data)

@router.post(
    "/login",
    response_model=TokenResponse,
    dependencies=[Depends(limit_login)]
)
def login(
    form_data: OAuth2PasswordRequestForm = Depends(),
    db: Session = Depends(get_db)
):

    return authenticate_user(
        db,
        form_data.username,
        form_data.password
    )

@router.get(
    "/me",
    response_model=UserResponse
)
def get_my_profile(
    current_user: User = Depends(get_current_user)
):

    return current_user


@router.patch(
    "/me",
    response_model=UserResponse
)
def update_my_profile(
    data: UserUpdate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):

    return update_user_profile(
        db,
        current_user,
        data
    )


@router.post("/change-password")
def change_my_password(
    data: PasswordChange,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):

    return change_user_password(
        db,
        current_user,
        data
    )


register_navigation_profile(router, get_current_user, get_db)
