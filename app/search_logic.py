# app/search_logic.py
"""
Search logic module implementing dual matching (whole-word + substring)
and ranking functionality using PostgreSQL full-text search.
"""
import re
from typing import List, Dict
from sqlalchemy import or_, func, case, literal
from . import models
from .query_parser import QueryParts

# Minimum length for substring matching (to reduce noise)
SUBSTRING_MIN_LENGTH = 3


def build_search_conditions(
    query_parts: QueryParts,
    case_sensitive: bool = False
) -> List:
    """
    Build SQLAlchemy conditions for search matching.
    
    Implements dual matching:
    - Whole-word exact match (using tsvector/tsquery)
    - Substring match (using ILIKE, only for terms >= 3 chars)
    
    All terms must match (AND logic).
    
    Args:
        query_parts: Parsed query parts (phrases and terms)
        case_sensitive: Whether to use case-sensitive matching (affects ILIKE only)
        
    Returns:
        List of SQLAlchemy conditions to be combined with AND
    """
    conditions = []
    
    # Handle quoted phrases - use phrase matching with tsquery
    for phrase in query_parts.phrases:
        # Use plainto_tsquery for phrase matching (handles multiple words)
        phrase_condition = or_(
            models.NewsItem.title_tsvector.op('@@')(
                func.plainto_tsquery('english', phrase)
            ),
            models.NewsItem.content_tsvector.op('@@')(
                func.plainto_tsquery('english', phrase)
            )
        )
        conditions.append(phrase_condition)
    
    # Handle individual terms
    for term in query_parts.terms:
        term_conditions = []
        
        # Whole-word exact match using tsvector/tsquery
        # Use plainto_tsquery which automatically handles word boundaries
        whole_word_condition = or_(
            models.NewsItem.title_tsvector.op('@@')(
                func.plainto_tsquery('english', term)
            ),
            models.NewsItem.content_tsvector.op('@@')(
                func.plainto_tsquery('english', term)
            )
        )
        term_conditions.append(whole_word_condition)
        
        # Substring match (only for terms >= 3 chars)
        if len(term) >= SUBSTRING_MIN_LENGTH:
            if case_sensitive:
                substring_condition = or_(
                    models.NewsItem.title.like(f'%{term}%'),
                    models.NewsItem.content.like(f'%{term}%')
                )
            else:
                substring_condition = or_(
                    models.NewsItem.title.ilike(f'%{term}%'),
                    models.NewsItem.content.ilike(f'%{term}%')
                )
            term_conditions.append(substring_condition)
        
        # At least one match mode must succeed (OR within term)
        if len(term_conditions) > 1:
            conditions.append(or_(*term_conditions))
        else:
            conditions.append(term_conditions[0])
    
    return conditions


def calculate_relevance_score(
    query_parts: QueryParts
):
    """
    Calculate relevance score for ranking.
    
    Ranking order (higher is better):
    1. Phrase matches (quoted terms) - highest weight
    2. Whole-word matches - medium weight
    3. Substring matches - lower weight
    4. Title matches boost over body matches
    5. Multiple occurrences boost
    
    Args:
        query_parts: Parsed query parts
        
    Returns:
        SQLAlchemy expression for relevance score
    """
    score = literal(0)
    
    # Phrase matches (highest weight: 100 per phrase)
    for phrase in query_parts.phrases:
        phrase_score = (
            case(
                (models.NewsItem.title_tsvector.op('@@')(
                    func.plainto_tsquery('english', phrase)
                ), 100),
                else_=0
            ) +
            case(
                (models.NewsItem.content_tsvector.op('@@')(
                    func.plainto_tsquery('english', phrase)
                ), 50),
                else_=0
            )
        )
        score = score + phrase_score
    
    # Whole-word matches (medium weight: 10 per term)
    for term in query_parts.terms:
        whole_word_score = (
            case(
                (models.NewsItem.title_tsvector.op('@@')(
                    func.plainto_tsquery('english', term)
                ), 10),
                else_=0
            ) +
            case(
                (models.NewsItem.content_tsvector.op('@@')(
                    func.plainto_tsquery('english', term)
                ), 5),
                else_=0
            )
        )
        score = score + whole_word_score
        
        # Substring matches (lower weight: 1 per term, only if >= 3 chars)
        if len(term) >= SUBSTRING_MIN_LENGTH:
            substring_score = (
                case(
                    (models.NewsItem.title.ilike(f'%{term}%'), 1),
                    else_=0
                ) +
                case(
                    (models.NewsItem.content.ilike(f'%{term}%'), 0.5),
                    else_=0
                )
            )
            score = score + substring_score
    
    return score


def get_match_info(
    article: models.NewsItem,
    query_parts: QueryParts
) -> Dict:
    """
    Extract match information for highlighting.
    
    Args:
        article: The article model instance
        query_parts: Parsed query parts
        
    Returns:
        Dictionary with match information:
        - title_matches: List of (start, end, term, match_type) tuples
        - content_matches: List of (start, end, term, match_type) tuples
        - match_types: Map of term -> match type
    """
    title_matches = []
    content_matches = []
    match_types = {}
    
    title_lower = article.title.lower()
    content_lower = article.content.lower()
    
    # Process phrases
    for phrase in query_parts.phrases:
        phrase_lower = phrase.lower()
        match_type = 'phrase'
        match_types[phrase] = match_type
        
        # Find phrase in title
        start = title_lower.find(phrase_lower)
        if start != -1:
            title_matches.append((start, start + len(phrase_lower), phrase, match_type))
        
        # Find phrase in content (find all occurrences)
        content_start = 0
        while True:
            start = content_lower.find(phrase_lower, content_start)
            if start == -1:
                break
            content_matches.append((start, start + len(phrase_lower), phrase, match_type))
            content_start = start + 1
    
    # Process individual terms
    for term in query_parts.terms:
        term_lower = term.lower()
        
        # Check for whole-word match first
        whole_word_pattern = r'\b' + re.escape(term_lower) + r'\b'
        whole_word_matches = re.finditer(whole_word_pattern, title_lower)
        for match in whole_word_matches:
            title_matches.append((match.start(), match.end(), term, 'whole-word'))
            match_types[term] = 'whole-word'
        
        whole_word_matches = re.finditer(whole_word_pattern, content_lower)
        for match in whole_word_matches:
            content_matches.append((match.start(), match.end(), term, 'whole-word'))
            match_types[term] = 'whole-word'
        
        # Check for substring match (only if >= 3 chars and not already matched as whole-word)
        if len(term) >= SUBSTRING_MIN_LENGTH and term not in match_types:
            # Find substring matches (avoid overlapping with whole-word matches)
            title_start = 0
            while True:
                start = title_lower.find(term_lower, title_start)
                if start == -1:
                    break
                # Check if this position is already covered by a whole-word match
                is_covered = any(
                    m_start <= start < m_end or m_start < start + len(term) <= m_end
                    for m_start, m_end, _, m_type in title_matches
                    if m_type == 'whole-word'
                )
                if not is_covered:
                    title_matches.append((start, start + len(term_lower), term, 'substring'))
                title_start = start + 1
            
            content_start = 0
            while True:
                start = content_lower.find(term_lower, content_start)
                if start == -1:
                    break
                # Check if this position is already covered by a whole-word match
                is_covered = any(
                    m_start <= start < m_end or m_start < start + len(term) <= m_end
                    for m_start, m_end, _, m_type in content_matches
                    if m_type == 'whole-word'
                )
                if not is_covered:
                    content_matches.append((start, start + len(term_lower), term, 'substring'))
                content_start = start + 1
            
            if term not in match_types:
                match_types[term] = 'substring'
    
    # Sort matches by position
    title_matches.sort(key=lambda x: x[0])
    content_matches.sort(key=lambda x: x[0])
    
    return {
        'title_matches': title_matches,
        'content_matches': content_matches,
        'match_types': match_types
    }
