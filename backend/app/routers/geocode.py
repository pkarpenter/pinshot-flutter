from fastapi import APIRouter, Depends, Query
from pydantic import BaseModel

from app.config import Settings, get_settings
from app.services.geocode_service import reverse_geocode

router = APIRouter(tags=["geocode"])


class GeocodeResponse(BaseModel):
    """Structured reverse-geocoded location details."""

    pincode: str | None = None
    city: str | None = None
    block: str | None = None
    landmark: str | None = None


@router.get("/geocode", response_model=GeocodeResponse)
async def geocode_coordinates(
    lat: float = Query(..., ge=-90.0, le=90.0),
    lng: float = Query(..., ge=-180.0, le=180.0),
    settings: Settings = Depends(get_settings),
) -> GeocodeResponse:
    """Reverse geocode latitude and longitude into structured address fields."""
    result = await reverse_geocode(lat=lat, lng=lng, api_key=settings.GEOCODING_API_KEY)
    return GeocodeResponse(**result)
