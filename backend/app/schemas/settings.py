from pydantic import BaseModel, ConfigDict


class SettingsResponse(BaseModel):
    """User camera sound settings."""

    shutter_sound: bool
    video_sound: bool

    model_config = ConfigDict(from_attributes=True)


class SettingsUpdate(BaseModel):
    """Partial update payload for user camera sound settings."""

    shutter_sound: bool | None = None
    video_sound: bool | None = None
