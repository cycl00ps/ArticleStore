# app/auth.py
"""
API key authentication for write operations (POST, PATCH, DELETE).
Read operations do not require auth.
"""
import os
import secrets
from typing import Optional

from fastapi import Depends, HTTPException, status
from fastapi.security import APIKeyHeader, HTTPAuthorizationCredentials, HTTPBearer

# Optional: accept Bearer token or X-API-Key header
_api_key_header = APIKeyHeader(name="X-API-Key", auto_error=False)
_http_bearer = HTTPBearer(auto_error=False)


def _get_expected_key() -> str:
    """Expected API key from environment. Raises 500 if not configured."""
    key = os.getenv("WRITE_API_KEY", "").strip()
    if not key:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Server configuration error: WRITE_API_KEY is not set",
        )
    return key


async def verify_write_api_key(
    credentials: Optional[HTTPAuthorizationCredentials] = Depends(_http_bearer),
    x_api_key: Optional[str] = Depends(_api_key_header),
) -> None:
    """
    Validate API key for write operations.
    Accepts either Authorization: Bearer <key> or X-API-Key: <key>.
    Uses constant-time comparison. Never logs the key.
    """
    expected = _get_expected_key()

    # Prefer Bearer, then X-API-Key
    provided: Optional[str] = None
    if credentials and credentials.credentials:
        provided = credentials.credentials.strip()
    if not provided and x_api_key:
        provided = x_api_key.strip()

    if not provided or not secrets.compare_digest(provided, expected):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or missing API key",
        )
