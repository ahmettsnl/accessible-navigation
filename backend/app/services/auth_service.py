
from fastapi import HTTPException
from sqlalchemy.orm import Session

from app.core.security import (
    verify_password,
    create_access_token
)

from app.services.user_service import get_user_by_email
from app.schemas.auth import TokenResponse


def authenticate_user(
    db: Session,
    email: str,
    password: str
):

    user = get_user_by_email(db, email)

    if user is None or not verify_password(
        password,
        user.password_hash
    ):
        raise HTTPException(
            status_code=401,
            detail="Invalid email or password",
            headers={"WWW-Authenticate": "Bearer"}
        )

    if not user.is_active:
        raise HTTPException(
            status_code=403,
            detail="Account is inactive"
        )

    token = create_access_token(user.id)

    return TokenResponse(
        access_token=token,
        token_type="bearer"
    )
