from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.schemas.common import UTCDateTime


class ChildProfileCreate(BaseModel):
    participant_code: str = Field(min_length=1, max_length=50)
    age_years: int | None = Field(default=None, ge=3, le=18)
    gender: str | None = Field(default=None, max_length=30)
    grade: str | None = Field(default=None, max_length=30)

    @field_validator("participant_code")
    @classmethod
    def _strip_code(cls, value: str) -> str:
        value = value.strip()
        if not value:
            raise ValueError("Participant code is required")
        return value


class ChildProfileResponse(BaseModel):
    id: int
    participant_code: str
    age_years: int | None
    gender: str | None = None
    grade: str | None = None
    is_demo: bool
    created_at: UTCDateTime | None = None

    model_config = ConfigDict(from_attributes=True)
