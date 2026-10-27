import re

from pydantic import BaseModel, ConfigDict, Field, field_validator

_EMAIL_PATTERN = re.compile(r"[^@\s]+@[^@\s]+\.[^@\s]+")
# Digits with optional leading +, spaces, dashes and brackets; 7 to 15 digits.
_PHONE_PATTERN = re.compile(r"\+?[0-9 ()\-]+")


def normalize_email(value: str) -> str:
    return value.strip().lower()


class RegisterRequest(BaseModel):
    full_name: str = Field(max_length=100)
    email: str = Field(max_length=255)
    password: str = Field(min_length=8, max_length=128)
    role: str = Field(default="parent", pattern="^(parent|teacher|assessor)$")
    phone: str | None = Field(default=None, max_length=30)

    @field_validator("full_name")
    @classmethod
    def validate_full_name(cls, value: str) -> str:
        name = " ".join(value.split())
        if len(name) < 2:
            raise ValueError("Full name is required")
        return name

    @field_validator("phone")
    @classmethod
    def validate_phone(cls, value: str | None) -> str | None:
        phone = (value or "").strip()
        if not phone:
            return None
        digits = sum(ch.isdigit() for ch in phone)
        if not _PHONE_PATTERN.fullmatch(phone) or not 7 <= digits <= 15:
            raise ValueError("Enter a valid phone number")
        return phone

    @field_validator("email")
    @classmethod
    def validate_email(cls, value: str) -> str:
        email = normalize_email(value)
        if not _EMAIL_PATTERN.fullmatch(email):
            raise ValueError("A valid email address is required")
        return email


class LoginRequest(BaseModel):
    email: str = Field(min_length=1, max_length=255)
    password: str = Field(min_length=1, max_length=128)

    @field_validator("email")
    @classmethod
    def normalize(cls, value: str) -> str:
        return normalize_email(value)


class UserResponse(BaseModel):
    id: int
    email: str
    role: str
    full_name: str | None = None
    phone: str | None = None

    model_config = ConfigDict(from_attributes=True)


class AuthResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    expires_in: int
    user: UserResponse
