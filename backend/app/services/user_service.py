
from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy.orm import Session
from sqlalchemy.exc import IntegrityError

from app.models.user import User
from app.schemas.user import UserCreate
from app.core.security import hash_password


def get_user_by_email(
    db: Session,
    email: str
):

    email = email.strip().lower()

    return db.scalar(
        select(User).where(User.email == email)
    )


def get_user_by_id(
    db: Session,
    user_id: int
):

    return db.get(User, user_id)


def create_user(
    db: Session,
    data: UserCreate
):

    email = data.email.strip().lower()
    full_name = data.full_name.strip()

    if len(full_name) < 2:
        raise HTTPException(
            status_code=422,
            detail="Full name is too short"
        )

    existing_user = get_user_by_email(db, email)

    if existing_user is not None:
        raise HTTPException(
            status_code=409,
            detail="Email already registered"
        )

    user = User(
        full_name=full_name,
        email=email,
        password_hash=hash_password(data.password),
        role="user",
        mobility_profile=data.mobility_profile,
        is_active=True
    )

    try:
        db.add(user)
        db.commit()
        db.refresh(user)

    except IntegrityError:
        db.rollback()

        raise HTTPException(
            status_code=409,
            detail="User could not be created"
        )

    return user
