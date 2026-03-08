# app/routes.py
from fastapi import APIRouter, Depends, HTTPException, status, Query
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select
from datetime import date
from typing import Optional, List
from . import crud, schemas, db, models
from .auth import verify_write_api_key
from .query_parser import parse_query
from .search_logic import get_match_info

router = APIRouter(prefix="/api/v1/articles", tags=["articles"])

# ------------------- CREATE -------------------
@router.post(
    "/",
    response_model=schemas.ArticleRead,
    status_code=status.HTTP_201_CREATED,
    summary="Create a new article",
    description="Store a new news article. The hash_key is automatically computed from URL + publisheddate. Requires API key (Authorization: Bearer <key> or X-API-Key)."
)
async def create_article(
    payload: schemas.ArticleCreate,
    db_session: AsyncSession = Depends(db.get_db),
    _: None = Depends(verify_write_api_key),
):
    """
    Create a new article.
    
    The server computes a SHA-1 hash from the URL and published date,
    which becomes the primary key (hash_key) for the article.
    """
    try:
        article = await crud.create_article(db_session, payload)
        return article
    except ValueError as exc:
        # Duplicate key or other validation error
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=str(exc)
        )

# ------------------- SEARCH -------------------
@router.get(
    "/search",
    response_model=List[schemas.ArticleSearchResult],
    summary="Search articles",
    description="Advanced search with query parsing, dual matching (whole-word + substring), and optional relevance ranking."
)
async def search_articles(
    q: Optional[str] = Query(None, description="Search query string (optional - can search by dates only). Supports quoted phrases and multi-term AND logic."),
    limit: int = Query(20, ge=1, le=100, description="Maximum number of articles to return"),
    offset: int = Query(0, ge=0, description="Number of articles to skip"),
    case_sensitive: bool = Query(False, description="Enable case-sensitive substring search (default: false)"),
    date_from: Optional[date] = Query(None, description="Start date for filtering (inclusive, format: yyyy-mm-dd)"),
    date_to: Optional[date] = Query(None, description="End date for filtering (inclusive, format: yyyy-mm-dd)"),
    rank_by_relevance: bool = Query(False, description="If true, order results by relevance score; else by published date (default: false)"),
    db_session: AsyncSession = Depends(db.get_db)
):
    """
    Advanced search with query parsing and dual matching.
    
    Query parsing:
    - Split on whitespace (default operator is AND)
    - Support quoted phrases (e.g., "golden retriever")
    - Case-insensitive by default
    
    Matching modes (each term):
    - Whole-word exact match (using PostgreSQL full-text search)
    - Substring match (for terms >= 3 chars, using ILIKE)
    
    Ranking (when rank_by_relevance=true):
    - Phrase matches (highest priority)
    - Whole-word matches (medium priority)
    - Substring matches (lower priority)
    - Title matches boost over content matches
    
    Returns articles with match information for highlighting.
    Default ordering is by published date (newest first).
    """
    # Validate date range
    if date_from and date_to and date_from > date_to:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="date_from must be less than or equal to date_to"
        )
    
    # Ensure at least one search criteria is provided
    if not q and not date_from and not date_to:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="At least one search criteria must be provided: query (q), date_from, or date_to"
        )
    
    # Get articles from database
    articles = await crud.search_articles(
        db_session,
        query=q,
        limit=limit,
        offset=offset,
        case_sensitive=case_sensitive,
        date_from=date_from,
        date_to=date_to,
        rank_by_relevance=rank_by_relevance
    )
    
    # Parse query to get match information (only if query provided)
    query_parts = None
    if q and q.strip():
        query_parts = parse_query(q.strip())
    
    # Convert articles to ArticleSearchResult with match info
    results = []
    for article in articles:
        # Create base ArticleRead from article
        article_dict = {
            "hash_key": article.hash_key,
            "title": article.title,
            "url": article.url,
            "publisheddate": article.publisheddate,
            "content": article.content,
            "created_at": article.created_at,
            "updated_at": article.updated_at,
        }
        
        # Add match info if query was provided
        match_info = None
        if query_parts and query_parts.all_terms:
            match_data = get_match_info(article, query_parts)
            match_info = schemas.MatchInfo(
                title_matches=match_data['title_matches'],
                content_matches=match_data['content_matches'],
                match_types=match_data['match_types']
            )
        
        result = schemas.ArticleSearchResult(
            **article_dict,
            match_info=match_info
        )
        results.append(result)
    
    return results

# ------------------- READ BY HASH -------------------
@router.get(
    "/{hash_key}",
    response_model=schemas.ArticleRead,
    summary="Get article by hash key",
    description="Retrieve an article using its SHA-1 hash key (primary identifier)."
)
async def read_by_hash(
    hash_key: str,
    db_session: AsyncSession = Depends(db.get_db)
):
    """
    Retrieve an article by its hash key.
    
    The hash_key is a 40-character hexadecimal string returned
    when the article was created.
    """
    if len(hash_key) != 40:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid hash_key format (must be 40 hex characters)"
        )
    
    article = await crud.get_article_by_hash(db_session, hash_key)
    if not article:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Article not found"
        )
    return article

# ------------------- LIST -------------------
@router.get(
    "/",
    response_model=list[schemas.ArticleRead],
    summary="List articles",
    description="List articles with pagination, ordered by published date (newest first)."
)
async def list_articles(
    limit: int = Query(20, ge=1, le=100, description="Maximum number of articles to return"),
    offset: int = Query(0, ge=0, description="Number of articles to skip"),
    db_session: AsyncSession = Depends(db.get_db)
):
    """
    List articles with pagination.
    
    Returns articles ordered by published date (newest first).
    Default limit is 20, maximum is 100.
    """
    return await crud.list_articles(db_session, limit=limit, offset=offset)

# ------------------- UPDATE -------------------
@router.patch(
    "/{hash_key}",
    response_model=schemas.ArticleRead,
    status_code=status.HTTP_200_OK,
    summary="Update article by hash key",
    description="Partially update an article using its SHA-1 hash key. Only title and content can be updated. Requires API key (Authorization: Bearer <key> or X-API-Key)."
)
async def update_by_hash(
    hash_key: str,
    payload: schemas.ArticleUpdate,
    db_session: AsyncSession = Depends(db.get_db),
    _: None = Depends(verify_write_api_key),
):
    """
    Update an article by its hash key.
    
    Allows partial updates - only send the fields you want to change.
    Only title and content can be updated (URL and publisheddate are immutable).
    
    Returns the updated article on success, 404 if article not found.
    """
    if len(hash_key) != 40:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid hash_key format (must be 40 hex characters)"
        )
    
    # Validate that at least one field is provided
    if payload.title is None and payload.content is None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="At least one field (title or content) must be provided for update"
        )
    
    try:
        article = await crud.update_article(db_session, hash_key, payload)
        if not article:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Article not found"
            )
        return article
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(exc)
        )

# ------------------- DELETE -------------------
@router.delete(
    "/{hash_key}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Delete article by hash key",
    description="Delete an article using its SHA-1 hash key. Requires API key (Authorization: Bearer <key> or X-API-Key)."
)
async def delete_by_hash(
    hash_key: str,
    db_session: AsyncSession = Depends(db.get_db),
    _: None = Depends(verify_write_api_key),
):
    """
    Delete an article by its hash key.
    
    Returns 204 No Content on success, 404 if article not found.
    """
    if len(hash_key) != 40:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid hash_key format (must be 40 hex characters)"
        )
    
    deleted = await crud.delete_article_by_hash(db_session, hash_key)
    if not deleted:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Article not found"
        )
