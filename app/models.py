# app/models.py
from sqlalchemy import Column, Text, TIMESTAMP
from sqlalchemy.dialects.postgresql import CHAR, TSVECTOR
from .db import Base

class NewsItem(Base):
    """
    SQLAlchemy ORM model for news articles.
    Primary key is hash_key (SHA-1 hash of URL + publisheddate).
    """
    __tablename__ = "news_item"

    # Primary identifier – SHA-1 hex string (40 characters)
    hash_key = Column(CHAR(40), primary_key=True, unique=True)

    # Payload fields
    title = Column(Text, nullable=False)
    url = Column(Text, nullable=False, unique=True)
    publisheddate = Column(TIMESTAMP(timezone=True), nullable=False)
    content = Column(Text, nullable=False)

    # Full-text search columns (generated columns in database)
    title_tsvector = Column(TSVECTOR, nullable=True)
    content_tsvector = Column(TSVECTOR, nullable=True)

    # Auditing columns
    created_at = Column(TIMESTAMP(timezone=True), server_default="now()")
    updated_at = Column(TIMESTAMP(timezone=True), server_default="now()")
