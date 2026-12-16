
from datetime import datetime

from pydantic import BaseModel, ConfigDict, EmailStr, Field

from app.schemas.accessibility import MobilityProfile


class UserCreate(BaseModel):

    full_name: str = Field(
        min_length=2,
        max_length=150
    )

    email: EmailStr = Field(max_length=255)

    password: str = Field(
        min_length=8,
        max_length=128
    )

    mobility_profile: MobilityProfile = "standard"

    model_config = ConfigDict(
        str_strip_whitespace=False,
        extra="forbid"
    )


class UserResponse(BaseModel):

    id: int
    full_name: str
    email: EmailStr
    role: str
    mobility_profile: MobilityProfile
    is_active: bool
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(
        from_attributes=True
    )


class UserUpdate(BaseModel):

    full_name: str | None = Field(
        default=None,
        min_length=2,
        max_length=150
    )

    mobility_profile: MobilityProfile | None = None

    model_config = ConfigDict(extra="forbid")


class PasswordChange(BaseModel):

    current_password: str = Field(
        min_length=1,
        max_length=128
    )

    new_password: str = Field(
        min_length=8,
        max_length=128
    )

    model_config = ConfigDict(extra="forbid")


class AdminUserUpdate(BaseModel):

    is_active: bool

    model_config = ConfigDict(extra="forbid")
