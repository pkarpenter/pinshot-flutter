import uuid
from datetime import datetime
from pathlib import Path
from typing import Literal
from uuid import UUID

from fastapi import (
    APIRouter,
    Depends,
    File,
    Form,
    HTTPException,
    Query,
    Response,
    UploadFile,
    status,
)
from fastapi.concurrency import run_in_threadpool
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_db
from app.dependencies import get_current_user
from app.models.media import Media
from app.models.user import User
from app.schemas.media import MediaListResponse, MediaResponse
from app.services.storage_service import StorageService, get_storage_service

router = APIRouter(tags=["media"])


@router.post("/upload", response_model=MediaResponse, status_code=status.HTTP_201_CREATED)
async def upload_media(
    file: UploadFile = File(...),
    type: Literal["photo", "video"] = Form(...),
    captured_at: datetime = Form(...),
    lat: float | None = Form(None),
    lng: float | None = Form(None),
    pincode: str | None = Form(None),
    city: str | None = Form(None),
    block: str | None = Form(None),
    landmark: str | None = Form(None),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    storage: StorageService = Depends(get_storage_service),
) -> Media:
    """Upload a photo or video to object storage and store its geolocation metadata."""
    file_bytes = await file.read()
    if not file_bytes:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Uploaded file is empty",
        )

    suffix = Path(file.filename).suffix.lower() if file.filename else ""
    if not suffix:
        suffix = ".jpg" if type == "photo" else ".mp4"
    object_key = f"{current_user.id}/{uuid.uuid4()}{suffix}"
    content_type = file.content_type or (
        "image/jpeg" if type == "photo" else "video/mp4"
    )

    file_url = await run_in_threadpool(
        storage.upload_file,
        file_bytes,
        object_key,
        content_type,
    )

    media = Media(
        user_id=current_user.id,
        type=type,
        file_url=file_url,
        captured_at=captured_at,
        lat=lat,
        lng=lng,
        pincode=pincode,
        city=city,
        block=block,
        landmark=landmark,
    )
    db.add(media)
    await db.commit()
    await db.refresh(media)
    return media


@router.get("", response_model=MediaListResponse)
async def list_media(
    skip: int = Query(0, ge=0),
    limit: int = Query(50, ge=1, le=100),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> MediaListResponse:
    """Return paginated media records belonging to the authenticated user."""
    total_result = await db.execute(
        select(func.count()).select_from(Media).where(Media.user_id == current_user.id)
    )
    total = int(total_result.scalar_one())

    items_result = await db.execute(
        select(Media)
        .where(Media.user_id == current_user.id)
        .order_by(Media.captured_at.desc(), Media.created_at.desc())
        .offset(skip)
        .limit(limit)
    )
    items = list(items_result.scalars().all())
    return MediaListResponse(
        items=[MediaResponse.model_validate(item) for item in items],
        total=total,
    )


@router.delete("/{media_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_media(
    media_id: UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    storage: StorageService = Depends(get_storage_service),
) -> Response:
    """Delete a media record owned by the authenticated user from storage and database."""
    result = await db.execute(select(Media).where(Media.id == media_id))
    media = result.scalar_one_or_none()
    if media is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Media not found",
        )
    if media.user_id != current_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Not authorized to delete this media",
        )

    await run_in_threadpool(storage.delete_file, media.file_url)
    await db.delete(media)
    await db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
