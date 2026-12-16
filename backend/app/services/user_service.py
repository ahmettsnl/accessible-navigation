
from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy.orm import Session
from sqlalchemy.exc import IntegrityError

from app.models.user import User
from app.schemas.user import UserCreate
from app.core.security import hash_password
from app.schemas.user import UserUpdate, PasswordChange
from app.schemas.user import AdminUserUpdate
from app.core.security import verify_password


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


def update_user_profile(
    db: Session,
    user: User,
    data: UserUpdate
):

    update_data = data.model_dump(
        exclude_unset=True
    )

    for field, value in update_data.items():

        if value is None:
            raise HTTPException(
                status_code=422,
                detail=f"{field} cannot be null"
            )

        if field == "full_name":
            value = value.strip()

            if len(value) < 2:
                raise HTTPException(
                    status_code=422,
                    detail="Full name is too short"
                )

        setattr(user, field, value)

    db.commit()
    db.refresh(user)

    return user


def change_user_password(
    db: Session,
    user: User,
    data: PasswordChange
):

    if not verify_password(
        data.current_password,
        user.password_hash
    ):
        raise HTTPException(
            status_code=400,
            detail="Current password is incorrect"
        )

    if verify_password(
        data.new_password,
        user.password_hash
    ):
        raise HTTPException(
            status_code=400,
            detail="New password must be different"
        )

    user.password_hash = hash_password(
        data.new_password
    )

    db.commit()

    return {
        "message": "Password changed successfully"
    }


def get_users(
    db: Session,
    is_active: bool | None = None,
    role: str | None = None
):

    query = select(User)

    if is_active is not None:
        query = query.where(
            User.is_active == is_active
        )

    if role is not None:
        query = query.where(User.role == role)

    return db.scalars(
        query.order_by(User.id)
    ).all()


def get_user_by_id(
    db: Session,
    user_id: int
):

    user = db.get(User, user_id)

    if user is None:
        raise HTTPException(
            status_code=404,
            detail="User not found"
        )

    return user


def admin_update_user(
    db: Session,
    user_id: int,
    data: AdminUserUpdate,
    current_admin: User
):

    user = get_user_by_id(db, user_id)

    if user.id == current_admin.id:
        raise HTTPException(
            status_code=400,
            detail="Cannot modify your own account"
        )

    if user.role == "admin":
        raise HTTPException(
            status_code=403,
            detail="Cannot modify another admin"
        )

    user.is_active = data.is_active

    db.commit()
    db.refresh(user)

    return user
