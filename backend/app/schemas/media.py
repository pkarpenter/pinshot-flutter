from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict


class MediaResponse(BaseModel):
    """Serialized media record returned by media endpoints."""

    id: UUID
    user_id: UUID
    type: Literal["photo", "video"] | str
    file_url: str
    captured_at: datetime
    lat: float | None = None
    lng: float | None = None
    pincode: str | None = None
    city: str | None = None
    block: str | None = None
    landmark: str | None = None
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)


class MediaListResponse(BaseModel):
    """Paginated list of user media items."""

    items: list[MediaResponse]
    total: int
