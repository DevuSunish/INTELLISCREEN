from typing import Literal

from pydantic import BaseModel, ConfigDict, Field

from app.core.constants import ASSESSMENT_TYPE_SCREENING
from app.schemas.common import UTCDateTime

AssessmentStatusValue = Literal["in_progress", "completed", "cancelled"]
ActivityStatusValue = Literal["not_started", "in_progress", "completed", "skipped"]
AgeGroupValue = Literal["5-7", "8-10", "11-13", "14-15"]
MarkValue = Literal["correct", "incorrect", "not_attempted"]


class AssessmentCreate(BaseModel):
    child_id: int = Field(gt=0)
    assessment_type: Literal["screening"] = ASSESSMENT_TYPE_SCREENING
    # Chosen by the assessor; only Session 1 is available.
    age_group: AgeGroupValue


class AssessmentStatusUpdate(BaseModel):
    status: AssessmentStatusValue


class ActivityStatusUpdate(BaseModel):
    status: ActivityStatusValue


class ActivityStatusResponse(BaseModel):
    id: int
    assessment_id: int
    activity_key: str
    status: str
    created_at: UTCDateTime | None = None
    updated_at: UTCDateTime | None = None

    model_config = ConfigDict(from_attributes=True)


class ItemResponseUpdate(BaseModel):
    """Phonological items: `mark` (open items) or `response` (multiple choice,
    marked automatically), plus optional remarks. Timed items: `duration_ms`."""

    response: str | None = Field(default=None, max_length=200)
    mark: MarkValue | None = None
    remarks: str | None = Field(default=None, max_length=2000)
    duration_ms: int | None = Field(default=None, gt=0, le=6 * 60 * 60 * 1000)


class ItemResponseOut(BaseModel):
    id: int
    assessment_id: int
    activity_key: str
    item_id: str
    response: str | None = None
    mark: str | None = None
    remarks: str | None = None
    duration_ms: int | None = None
    updated_at: UTCDateTime | None = None

    model_config = ConfigDict(from_attributes=True)


class AudioRecordingOut(BaseModel):
    id: int
    assessment_id: int
    activity_key: str
    file_path: str
    size_bytes: int
    duration_ms: int | None = None
    updated_at: UTCDateTime | None = None

    model_config = ConfigDict(from_attributes=True)


class AssessmentResponse(BaseModel):
    id: int
    child_id: int
    assessment_type: str
    status: str
    age_group: str | None = None
    session: str | None = None
    created_at: UTCDateTime | None = None
    updated_at: UTCDateTime | None = None
    completed_at: UTCDateTime | None = None
    activities: list[ActivityStatusResponse] = []
    inference_status: str | None = None
    inference_error: str | None = None
    has_result: bool = False

    model_config = ConfigDict(from_attributes=True)
