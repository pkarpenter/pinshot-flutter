import pytest
from httpx import AsyncClient

from app.main import app
from app.services.storage_service import get_storage_service


class _FakeStorageService:
    """In-memory stub replacing S3/R2 storage during tests."""

    def __init__(self) -> None:
        self.uploaded: dict[str, bytes] = {}
        self.deleted: list[str] = []

    def upload_file(self, file_bytes: bytes, filename: str, content_type: str) -> str:
        self.uploaded[filename] = file_bytes
        return f"https://cdn.example.com/{filename}"

    def delete_file(self, file_url: str) -> None:
        self.deleted.append(file_url)


@pytest.mark.asyncio
async def test_upload_requires_auth(client: AsyncClient) -> None:
    """POST /media/upload without an authorization header returns 401."""
    response = await client.post(
        "/media/upload",
        files={"file": ("photo.jpg", b"fake-image-bytes", "image/jpeg")},
        data={
            "type": "photo",
            "captured_at": "2026-01-01T12:00:00Z",
        },
    )
    assert response.status_code == 401


@pytest.mark.asyncio
async def test_list_media_empty(client: AsyncClient, auth_token: str) -> None:
    """GET /media with a valid token returns an empty list and total 0."""
    response = await client.get(
        "/media",
        headers={"Authorization": f"Bearer {auth_token}"},
    )
    assert response.status_code == 200
    data = response.json()
    assert data == {"items": [], "total": 0}


@pytest.mark.asyncio
async def test_upload_list_and_delete_media(
    client: AsyncClient, auth_token: str
) -> None:
    """Authenticated user can upload, list, and delete their media."""
    fake_storage = _FakeStorageService()
    app.dependency_overrides[get_storage_service] = lambda: fake_storage
    headers = {"Authorization": f"Bearer {auth_token}"}

    try:
        upload_resp = await client.post(
            "/media/upload",
            headers=headers,
            files={"file": ("stamp.jpg", b"jpeg-bytes", "image/jpeg")},
            data={
                "type": "photo",
                "captured_at": "2026-01-01T12:00:00Z",
                "lat": "19.076",
                "lng": "72.8777",
                "pincode": "400001",
                "city": "Mumbai",
                "block": "Fort",
                "landmark": "Flora Fountain",
            },
        )
        assert upload_resp.status_code == 201
        created = upload_resp.json()
        assert created["type"] == "photo"
        assert created["city"] == "Mumbai"
        assert created["pincode"] == "400001"
        assert created["file_url"].startswith("https://cdn.example.com/")

        list_resp = await client.get("/media", headers=headers)
        assert list_resp.status_code == 200
        listed = list_resp.json()
        assert listed["total"] == 1
        assert len(listed["items"]) == 1
        assert listed["items"][0]["id"] == created["id"]

        delete_resp = await client.delete(
            f"/media/{created['id']}", headers=headers
        )
        assert delete_resp.status_code == 204
        assert fake_storage.deleted == [created["file_url"]]

        list_after = await client.get("/media", headers=headers)
        assert list_after.status_code == 200
        assert list_after.json() == {"items": [], "total": 0}
    finally:
        app.dependency_overrides.pop(get_storage_service, None)


@pytest.mark.asyncio
async def test_settings_and_geocode_routes(
    client: AsyncClient, auth_token: str
) -> None:
    """Settings GET/PUT persist preferences and GET /geocode returns structured JSON."""
    headers = {"Authorization": f"Bearer {auth_token}"}

    get_resp = await client.get("/settings", headers=headers)
    assert get_resp.status_code == 200
    assert get_resp.json() == {"shutter_sound": True, "video_sound": True}

    put_resp = await client.put(
        "/settings",
        headers=headers,
        json={"shutter_sound": False},
    )
    assert put_resp.status_code == 200
    assert put_resp.json() == {"shutter_sound": False, "video_sound": True}

    geo_resp = await client.get("/geocode", params={"lat": 19.076, "lng": 72.8777})
    assert geo_resp.status_code == 200
    assert geo_resp.json() == {
        "pincode": None,
        "city": None,
        "block": None,
        "landmark": None,
    }
