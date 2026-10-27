from sqlalchemy import Column, DateTime, ForeignKey, Integer, String, Text, UniqueConstraint
from sqlalchemy.sql import func

from app.db.database import Base


class ItemResponse(Base):
    """What was recorded for one protocol item of an assessment.

    Phonological items carry a mark (and, for multiple choice, the chosen option);
    timed items (handwriting copy/dictation, RAN grid) carry a duration.
    """

    __tablename__ = "item_responses"
    __table_args__ = (
        UniqueConstraint("assessment_id", "item_id", name="uq_item_response_assessment_item"),
    )

    id = Column(Integer, primary_key=True, index=True)
    assessment_id = Column(Integer, ForeignKey("assessments.id"), nullable=False, index=True)
    activity_key = Column(String(50), nullable=False)
    item_id = Column(String(80), nullable=False)

    # Multiple choice: the text of the chosen option.
    response = Column(String(200), nullable=True)
    mark = Column(String(20), nullable=True)
    remarks = Column(Text, nullable=True)
    duration_ms = Column(Integer, nullable=True)

    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at = Column(
        DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False
    )


class AudioRecording(Base):
    """A WAV recording of one activity; the file lives under RECORDINGS_DIR.

    Re-recording replaces both the file and this row.
    """

    __tablename__ = "audio_recordings"
    __table_args__ = (
        UniqueConstraint("assessment_id", "activity_key", name="uq_audio_recording_assessment_key"),
    )

    id = Column(Integer, primary_key=True, index=True)
    assessment_id = Column(Integer, ForeignKey("assessments.id"), nullable=False, index=True)
    activity_key = Column(String(50), nullable=False)

    # Relative to RECORDINGS_DIR.
    file_path = Column(String(500), nullable=False)
    content_type = Column(String(50), nullable=False, default="audio/wav")
    size_bytes = Column(Integer, nullable=False)
    duration_ms = Column(Integer, nullable=True)

    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at = Column(
        DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False
    )
