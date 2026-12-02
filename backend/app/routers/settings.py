from fastapi import APIRouter, Depends
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_db
from app.dependencies import get_current_user
from app.models.user import User
from app.models.user_settings import UserSettings
from app.schemas.settings import SettingsResponse, SettingsUpdate

router = APIRouter(tags=["settings"])


async def _get_or_create_settings(db: AsyncSession, user: User) -> UserSettings:
    result = await db.execute(
        select(UserSettings).where(UserSettings.user_id == user.id)
    )
    user_settings = result.scalar_one_or_none()
    if user_settings is None:
        user_settings = UserSettings(
            user_id=user.id,
            shutter_sound=True,
            video_sound=True,
        )
        db.add(user_settings)
        await db.commit()
        await db.refresh(user_settings)
    return user_settings


@router.get("", response_model=SettingsResponse)
async def get_settings_endpoint(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> UserSettings:
    """Get the authenticated user's camera sound settings, creating defaults if absent."""
    return await _get_or_create_settings(db, current_user)


@router.put("", response_model=SettingsResponse)
async def update_settings_endpoint(
    payload: SettingsUpdate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> UserSettings:
    """Update the authenticated user's camera sound settings."""
    user_settings = await _get_or_create_settings(db, current_user)
    if payload.shutter_sound is not None:
        user_settings.shutter_sound = payload.shutter_sound
    if payload.video_sound is not None:
        user_settings.video_sound = payload.video_sound

    await db.commit()
    await db.refresh(user_settings)
    return user_settings
