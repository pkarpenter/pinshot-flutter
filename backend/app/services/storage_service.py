from urllib.parse import urlparse

import boto3
from botocore.config import Config

from app.config import get_settings


class StorageService:
    """S3-compatible object storage service (configured for Cloudflare R2)."""

    def __init__(self) -> None:
        settings = get_settings()
        self.bucket = settings.S3_BUCKET
        self.endpoint = settings.S3_ENDPOINT.rstrip("/")
        self.public_url = settings.S3_PUBLIC_URL.rstrip("/")
        self.client = boto3.client(
            "s3",
            endpoint_url=self.endpoint or None,
            aws_access_key_id=settings.S3_ACCESS_KEY or None,
            aws_secret_access_key=settings.S3_SECRET_KEY or None,
            region_name="auto",
            config=Config(signature_version="s3v4"),
        )

    def upload_file(self, file_bytes: bytes, filename: str, content_type: str) -> str:
        """Upload raw file bytes to S3/R2 and return the public URL."""
        key = filename.lstrip("/")
        self.client.put_object(
            Bucket=self.bucket,
            Key=key,
            Body=file_bytes,
            ContentType=content_type,
        )
        if self.public_url:
            return f"{self.public_url}/{key}"
        return f"{self.endpoint}/{self.bucket}/{key}"

    def delete_file(self, file_url: str) -> None:
        """Delete an object from S3/R2 given its public URL."""
        key = self._extract_key(file_url)
        if not key:
            return
        self.client.delete_object(Bucket=self.bucket, Key=key)

    def _extract_key(self, file_url: str) -> str:
        if self.public_url and file_url.startswith(f"{self.public_url}/"):
            return file_url[len(self.public_url) + 1 :]
        path = urlparse(file_url).path.lstrip("/")
        bucket_prefix = f"{self.bucket}/"
        if path.startswith(bucket_prefix):
            return path[len(bucket_prefix) :]
        return path


def get_storage_service() -> StorageService:
    """FastAPI dependency factory returning a configured StorageService."""
    return StorageService()
