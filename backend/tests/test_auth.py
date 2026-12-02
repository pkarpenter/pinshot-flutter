import pytest
from httpx import AsyncClient


@pytest.mark.asyncio
async def test_register(client: AsyncClient) -> None:
    """POST /auth/register creates a user and returns 201 with an access token."""
    response = await client.post(
        "/auth/register",
        json={
            "email": "newuser@example.com",
            "password": "securepassword123",
        },
    )
    assert response.status_code == 201
    data = response.json()
    assert "access_token" in data
    assert data["token_type"] == "bearer"


@pytest.mark.asyncio
async def test_register_duplicate(client: AsyncClient) -> None:
    """Registering a second user with the same email returns 409 Conflict."""
    payload = {
        "email": "duplicate@example.com",
        "password": "securepassword123",
    }
    first = await client.post("/auth/register", json=payload)
    assert first.status_code == 201

    second = await client.post("/auth/register", json=payload)
    assert second.status_code == 409


@pytest.mark.asyncio
async def test_login(client: AsyncClient) -> None:
    """POST /auth/login with valid credentials returns 200 and an access token."""
    payload = {
        "email": "loginuser@example.com",
        "password": "securepassword123",
    }
    register_resp = await client.post("/auth/register", json=payload)
    assert register_resp.status_code == 201

    login_resp = await client.post("/auth/login", json=payload)
    assert login_resp.status_code == 200
    data = login_resp.json()
    assert "access_token" in data
    assert data["token_type"] == "bearer"


@pytest.mark.asyncio
async def test_login_wrong_password(client: AsyncClient) -> None:
    """POST /auth/login with an incorrect password returns 401 Unauthorized."""
    await client.post(
        "/auth/register",
        json={
            "email": "wrongpass@example.com",
            "password": "correctpassword123",
        },
    )

    login_resp = await client.post(
        "/auth/login",
        json={
            "email": "wrongpass@example.com",
            "password": "incorrectpassword",
        },
    )
    assert login_resp.status_code == 401
