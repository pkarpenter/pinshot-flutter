import asyncio
from app.database import engine, Base
from app.models import user, media, user_settings  # Ensure models are loaded
import uvicorn

async def init_db():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
    print("Database tables initialized successfully.")

if __name__ == "__main__":
    asyncio.run(init_db())
    print("Starting FastAPI server at http://127.0.0.1:8000 ...")
    uvicorn.run("app.main:app", host="0.0.0.0", port=8000, reload=True)
