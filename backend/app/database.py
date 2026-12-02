from collections.abc import AsyncGenerator

from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
from sqlalchemy.orm import DeclarativeBase

from app.config import get_settings

settings = get_settings()

engine = create_async_engine(settings.DATABASE_URL, echo=False)

AsyncSessionLocal = async_sessionmaker(
    bind=engine,
    class_=AsyncSession,
    expire_on_commit=False,
)


class Base(DeclarativeBase):
    """Base declarative class for all SQLAlchemy ORM models."""


async def get_db() -> AsyncGenerator[AsyncSession, None]:
    """Yield an async database session and roll back on unhandled exceptions."""
    async with AsyncSessionLocal() as session:
        try:
            yield session
        except Exception:
            await session.rollback()
            raise

from sqlalchemy import event

@event.listens_for(Base.metadata, "before_create")
def _strip_postgres_defaults(target, connection, **kwargs):
    if connection.dialect.name == "sqlite":
        for table in target.tables.values():
            for column in table.columns:
                if column.server_default is not None and "gen_random_uuid" in str(column.server_default.arg):
                    column.server_default = None
