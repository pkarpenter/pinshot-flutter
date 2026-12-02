import logging
from typing import Any

import httpx

logger = logging.getLogger(__name__)

GOOGLE_GEOCODE_URL = "https://maps.googleapis.com/maps/api/geocode/json"


def _empty_geocode_result() -> dict[str, str | None]:
    return {
        "pincode": None,
        "city": None,
        "block": None,
        "landmark": None,
    }


def _parse_geocode_results(results: list[dict[str, Any]]) -> dict[str, str | None]:
    extracted = _empty_geocode_result()
    for result in results:
        for component in result.get("address_components", []):
            types: list[str] = component.get("types", [])
            long_name: str | None = component.get("long_name")
            if not long_name:
                continue

            if extracted["pincode"] is None and "postal_code" in types:
                extracted["pincode"] = long_name
            if extracted["city"] is None and "locality" in types:
                extracted["city"] = long_name
            if extracted["block"] is None and (
                "sublocality_level_1" in types or "sublocality" in types
            ):
                extracted["block"] = long_name
            if extracted["landmark"] is None and any(
                t in types for t in ("point_of_interest", "establishment", "premise")
            ):
                extracted["landmark"] = long_name
    return extracted


async def reverse_geocode(lat: float, lng: float, api_key: str) -> dict[str, str | None]:
    """Reverse geocode latitude/longitude using Google Maps Geocoding API."""
    if not api_key:
        return _empty_geocode_result()

    params = {
        "latlng": f"{lat},{lng}",
        "key": api_key,
    }

    try:
        async with httpx.AsyncClient(timeout=10.0) as client:
            response = await client.get(GOOGLE_GEOCODE_URL, params=params)
            response.raise_for_status()
            payload: dict[str, Any] = response.json()
    except (httpx.HTTPError, ValueError) as exc:
        logger.warning("Geocoding request failed: %s", exc)
        return _empty_geocode_result()

    if payload.get("status") != "OK":
        logger.warning("Geocoding API returned status=%s", payload.get("status"))
        return _empty_geocode_result()

    results: list[dict[str, Any]] = payload.get("results", [])
    if not results:
        return _empty_geocode_result()

    return _parse_geocode_results(results)
