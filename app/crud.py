# app/crud.py
import hashlib
from datetime import datetime, timezone, date
from sqlalchemy import select, insert, update, or_, and_
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.exc import IntegrityError
from typing import Optional
from . import models, schemas
from .query_parser import parse_query
from .search_logic import build_search_conditions, calculate_relevance_score

def _make_hash_key(url: str, publisheddate: datetime) -> str:
    """
    Generate SHA-1 hash key from URL and published date.
    
    Args:
        url: Article URL string
        publisheddate: Publication datetime (will be converted to UTC ISO-8601)
    
    Returns:
        40-character hexadecimal SHA-1 hash string
    """
    # Ensure datetime is in UTC and format consistently
    if publisheddate.tzinfo is None:
        # If naive datetime, assume UTC
        publisheddate = publisheddate.replace(tzinfo=timezone.utc)
    else:
        # Convert to UTC
        publisheddate = publisheddate.astimezone(timezone.utc)
    
    # Format as ISO-8601 string
    iso = publisheddate.isoformat()
    
    # Concatenate URL + ISO date and compute SHA-1
    data = (url + iso).encode('utf-8')
    return hashlib.sha1(data).hexdigest()

async def create_article(db: AsyncSession, payload: schemas.ArticleCreate) -> models.NewsItem:
    """
    Create a new article in the database.
    
    Args:
        db: Database session
        payload: ArticleCreate schema with article data
    
    Returns:
        Created NewsItem model instance
    
    Raises:
        ValueError: If duplicate hash_key or url is detected
    """
    # Compute hash key before inserting
    hash_key = _make_hash_key(str(payload.url), payload.publisheddate)

    # Build INSERT statement with RETURNING clause
    stmt = insert(models.NewsItem).values(
        hash_key=hash_key,
        title=payload.title,
        url=str(payload.url),
        publisheddate=payload.publisheddate,
        content=payload.content,
    ).returning(models.NewsItem)

    try:
        result = await db.execute(stmt)
        await db.commit()
        return result.scalar_one()
    except IntegrityError as exc:
        await db.rollback()
        # Check if it's a duplicate hash_key or url
        if "hash_key" in str(exc.orig) or "hash_key" in str(exc):
            raise ValueError(f"Article with this URL and published date already exists (hash collision)")
        elif "url" in str(exc.orig) or "url" in str(exc):
            raise ValueError(f"Article with URL '{payload.url}' already exists")
        else:
            raise ValueError("Database constraint violation") from exc
    except Exception as exc:
        await db.rollback()
        raise ValueError(f"Failed to create article: {str(exc)}") from exc

async def get_article_by_hash(db: AsyncSession, hash_key: str) -> models.NewsItem | None:
    """
    Retrieve an article by its hash key (primary key lookup).
    
    Args:
        db: Database session
        hash_key: 40-character SHA-1 hash string
    
    Returns:
        NewsItem instance if found, None otherwise
    """
    result = await db.execute(
        select(models.NewsItem).where(models.NewsItem.hash_key == hash_key)
    )
    return result.scalar_one_or_none()

async def list_articles(
    db: AsyncSession, 
    limit: int = 20, 
    offset: int = 0
) -> list[models.NewsItem]:
    """
    List articles with pagination, ordered by published date (newest first).
    
    Args:
        db: Database session
        limit: Maximum number of articles to return (default: 20)
        offset: Number of articles to skip (default: 0)
    
    Returns:
        List of NewsItem instances
    """
    result = await db.execute(
        select(models.NewsItem)
        .order_by(models.NewsItem.publisheddate.desc())
        .limit(limit)
        .offset(offset)
    )
    return result.scalars().all()

async def search_articles(
    db: AsyncSession,
    query: Optional[str] = None,
    limit: int = 20,
    offset: int = 0,
    case_sensitive: bool = False,
    date_from: Optional[date] = None,
    date_to: Optional[date] = None,
    rank_by_relevance: bool = False
) -> list[models.NewsItem]:
    """
    Search articles using advanced query parsing and dual matching (whole-word + substring).
    
    Supports:
    - Quoted phrases (e.g., "golden retriever")
    - Multi-term AND logic (e.g., "dogs cats" matches articles with both terms)
    - Whole-word exact matching (using PostgreSQL full-text search)
    - Substring matching (for terms >= 3 chars, using ILIKE)
    - Optional relevance ranking (default: date-ordered)
    
    Args:
        db: Database session
        query: Search query string (optional - if None, only date filtering applies)
        limit: Maximum number of articles to return (default: 20)
        offset: Number of articles to skip (default: 0)
        case_sensitive: If True, use case-sensitive substring search (default: False)
        date_from: Start date for filtering (inclusive, optional)
        date_to: End date for filtering (inclusive, optional)
        rank_by_relevance: If True, order by relevance score; else by published date (default: False)
    
    Returns:
        List of NewsItem instances matching the search query and date range
    """
    conditions = []
    
    # Parse query if provided
    query_parts = None
    if query and query.strip():
        query_parts = parse_query(query.strip())
        
        # Build search conditions from parsed query
        if query_parts.all_terms:
            search_conditions = build_search_conditions(query_parts, case_sensitive)
            if search_conditions:
                # All terms must match (AND logic)
                if len(search_conditions) == 1:
                    conditions.append(search_conditions[0])
                else:
                    conditions.append(and_(*search_conditions))
    
    # Date range filtering
    if date_from:
        # Convert date to datetime at start of day in UTC
        date_from_dt = datetime.combine(date_from, datetime.min.time()).replace(tzinfo=timezone.utc)
        conditions.append(models.NewsItem.publisheddate >= date_from_dt)
    
    if date_to:
        # Convert date to datetime at end of day in UTC
        date_to_dt = datetime.combine(date_to, datetime.max.time()).replace(tzinfo=timezone.utc)
        conditions.append(models.NewsItem.publisheddate <= date_to_dt)
    
    # Build final query
    query_stmt = select(models.NewsItem)
    
    # Apply conditions if any exist
    if conditions:
        if len(conditions) == 1:
            query_stmt = query_stmt.where(conditions[0])
        else:
            query_stmt = query_stmt.where(and_(*conditions))
    
    # Order by relevance or date
    if rank_by_relevance and query_parts and query_parts.all_terms:
        # Calculate relevance score and order by it (descending), then by date
        relevance_score = calculate_relevance_score(query_parts)
        query_stmt = query_stmt.order_by(
            relevance_score.desc(),
            models.NewsItem.publisheddate.desc()
        )
    else:
        # Default: order by published date (newest first)
        query_stmt = query_stmt.order_by(models.NewsItem.publisheddate.desc())
    
    # Apply limit and offset
    query_stmt = query_stmt.limit(limit).offset(offset)
    
    result = await db.execute(query_stmt)
    return result.scalars().all()

async def update_article(
    db: AsyncSession, 
    hash_key: str, 
    payload: schemas.ArticleUpdate
) -> models.NewsItem | None:
    """
    Update an article by its hash key.
    Only updates fields that are provided (not None) in the payload.
    
    Args:
        db: Database session
        hash_key: 40-character SHA-1 hash string
        payload: ArticleUpdate schema with fields to update
    
    Returns:
        Updated NewsItem instance if found and updated, None if not found
    """
    # First check if article exists
    article = await get_article_by_hash(db, hash_key)
    if not article:
        return None
    
    # Build update dictionary with only non-None fields
    update_data = {}
    if payload.title is not None:
        update_data['title'] = payload.title
    if payload.content is not None:
        update_data['content'] = payload.content
    
    # If no fields to update, return the article as-is
    if not update_data:
        return article
    
    # Update updated_at timestamp
    update_data['updated_at'] = datetime.now(timezone.utc)
    
    # Build UPDATE statement with RETURNING clause
    stmt = (
        update(models.NewsItem)
        .where(models.NewsItem.hash_key == hash_key)
        .values(**update_data)
        .returning(models.NewsItem)
    )
    
    try:
        result = await db.execute(stmt)
        await db.commit()
        return result.scalar_one()
    except Exception as exc:
        await db.rollback()
        raise ValueError(f"Failed to update article: {str(exc)}") from exc

async def delete_article_by_hash(db: AsyncSession, hash_key: str) -> bool:
    """
    Delete an article by its hash key.
    
    Args:
        db: Database session
        hash_key: 40-character SHA-1 hash string
    
    Returns:
        True if article was deleted, False if not found
    """
    result = await db.execute(
        select(models.NewsItem).where(models.NewsItem.hash_key == hash_key)
    )
    article = result.scalar_one_or_none()
    if not article:
        return False
    
    await db.delete(article)
    await db.commit()
    return True
