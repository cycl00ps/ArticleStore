# app/schemas.py
from pydantic import BaseModel, HttpUrl, Field, validator
from datetime import datetime
from typing import List, Dict, Tuple, Optional

class ArticleCreate(BaseModel):
    """
    Request schema for creating a new article.
    Client sends title, url, publisheddate, and content.
    Server computes hash_key automatically.
    """
    title: str = Field(..., max_length=255, description="Article title")
    url: HttpUrl = Field(..., description="Article URL (must be unique)")
    publisheddate: datetime = Field(..., description="Publication date in ISO-8601 format")
    content: str = Field(..., max_length=10_000_000, description="Article content (markdown or HTML, max 10 MiB)")

    @validator('title')
    def strip_title(cls, v):
        """Remove leading/trailing whitespace from title."""
        return v.strip()

    @validator('content')
    def content_len(cls, v):
        """Validate content length does not exceed 10 MiB."""
        if len(v) > 10_000_000:
            raise ValueError('content exceeds 10 MiB limit')
        return v

    class Config:
        json_schema_extra = {
            "example": {
                "title": "Linux Kernel 6.12 Released",
                "url": "https://example.com/articles/linux-612",
                "publisheddate": "2025-10-30T14:12:00Z",
                "content": "# New Features\n\n- Performance improvements\n- Security patches"
            }
        }

class ArticleUpdate(BaseModel):
    """
    Request schema for updating an article.
    All fields are optional to allow partial updates.
    Only title and content can be updated (URL and publisheddate are immutable).
    """
    title: Optional[str] = Field(None, max_length=255, description="Article title (optional)")
    content: Optional[str] = Field(None, max_length=10_000_000, description="Article content (optional, max 10 MiB)")

    @validator('title')
    def strip_title(cls, v):
        """Remove leading/trailing whitespace from title."""
        if v is not None:
            return v.strip()
        return v

    @validator('content')
    def content_len(cls, v):
        """Validate content length does not exceed 10 MiB."""
        if v is not None and len(v) > 10_000_000:
            raise ValueError('content exceeds 10 MiB limit')
        return v

    class Config:
        json_schema_extra = {
            "example": {
                "title": "Updated Article Title",
                "content": "# Updated Content\n\n- New information"
            }
        }

class ArticleRead(BaseModel):
    """
    Response schema for article retrieval.
    Includes hash_key (computed server-side) and all article fields.
    """
    hash_key: str = Field(..., description="SHA-1 hash identifier (40 hex characters)")
    title: str
    url: str
    publisheddate: datetime
    content: str
    created_at: datetime
    updated_at: datetime

    class Config:
        from_attributes = True
        json_schema_extra = {
            "example": {
                "hash_key": "9b75d8c613bf08ff163f2635fc80a2f1e5c9b7a6",
                "title": "Linux Kernel 6.12 Released",
                "url": "https://example.com/articles/linux-612",
                "publisheddate": "2025-10-30T14:12:00+00:00",
                "content": "# New Features\n\n- Performance improvements",
                "created_at": "2025-11-02T09:15:12.345678+00:00",
                "updated_at": "2025-11-02T09:15:12.345678+00:00"
            }
        }


class MatchInfo(BaseModel):
    """
    Match information for highlighting search results.
    """
    title_matches: List[Tuple[int, int, str, str]] = Field(
        default_factory=list,
        description="List of (start, end, term, match_type) tuples for title matches"
    )
    content_matches: List[Tuple[int, int, str, str]] = Field(
        default_factory=list,
        description="List of (start, end, term, match_type) tuples for content matches"
    )
    match_types: Dict[str, str] = Field(
        default_factory=dict,
        description="Map of term -> match type (phrase/whole-word/substring)"
    )


class ArticleSearchResult(ArticleRead):
    """
    Response schema for search results.
    Extends ArticleRead with match information for highlighting.
    """
    match_info: Optional[MatchInfo] = Field(
        default=None,
        description="Match information for highlighting (only present in search results)"
    )

    class Config:
        from_attributes = True
