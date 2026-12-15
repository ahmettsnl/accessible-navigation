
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
