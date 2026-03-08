# app/query_parser.py
"""
Query parsing module for search functionality.

Parses search queries to extract:
- Quoted phrases (treated as single terms)
- Individual terms (split on whitespace)
- Handles case-insensitive parsing
- Default operator between terms is AND
"""
import re
from dataclasses import dataclass
from typing import List


@dataclass
class QueryParts:
    """
    Structured representation of a parsed search query.
    
    Attributes:
        phrases: List of quoted phrases (e.g., ["golden retriever"])
        terms: List of individual terms (e.g., ["dogs", "cats"])
        all_terms: Combined list of all searchable terms (phrases + terms)
    """
    phrases: List[str]
    terms: List[str]
    all_terms: List[str]


def parse_query(query: str) -> QueryParts:
    """
    Parse a search query string into structured components.
    
    Rules:
    - Split on whitespace
    - Extract quoted phrases (preserve as single terms)
    - Default operator between terms is AND
    - Case-insensitive (normalize to lowercase)
    - Ignore extra whitespace
    
    Args:
        query: Raw search query string
        
    Returns:
        QueryParts object with parsed phrases and terms
        
    Examples:
        >>> parse_query('dogs cats')
        QueryParts(phrases=[], terms=['dogs', 'cats'], all_terms=['dogs', 'cats'])
        
        >>> parse_query('"golden retriever" cats')
        QueryParts(phrases=['golden retriever'], terms=['cats'], all_terms=['golden retriever', 'cats'])
        
        >>> parse_query('  "AI"   technology  ')
        QueryParts(phrases=['AI'], terms=['technology'], all_terms=['AI', 'technology'])
    """
    if not query:
        return QueryParts(phrases=[], terms=[], all_terms=[])
    
    # Normalize whitespace and strip
    query = query.strip()
    if not query:
        return QueryParts(phrases=[], terms=[], all_terms=[])
    
    phrases = []
    terms = []
    
    # Pattern to match quoted phrases
    # Matches: "text" or 'text' (handles escaped quotes)
    quote_pattern = r'["\']([^"\']*(?:\\.[^"\']*)*)["\']'
    
    # Find all quoted phrases
    quoted_matches = list(re.finditer(quote_pattern, query))
    
    # Track which parts of the string have been processed
    processed_indices = set()
    
    # Extract quoted phrases
    for match in quoted_matches:
        phrase = match.group(1)
        # Unescape quotes if needed
        phrase = phrase.replace('\\"', '"').replace("\\'", "'")
        # Normalize whitespace within phrase
        phrase = ' '.join(phrase.split())
        if phrase:  # Only add non-empty phrases
            phrases.append(phrase.lower())
        # Mark this range as processed
        for i in range(match.start(), match.end()):
            processed_indices.add(i)
    
    # Extract remaining text (not in quotes)
    remaining_parts = []
    i = 0
    while i < len(query):
        if i in processed_indices:
            i += 1
            continue
        
        # Find the start of the next unprocessed segment
        start = i
        while i < len(query) and i not in processed_indices:
            i += 1
        end = i
        
        if start < end:
            segment = query[start:end]
            remaining_parts.append(segment)
    
    # Process remaining text into terms
    if remaining_parts:
        remaining_text = ' '.join(remaining_parts)
        # Split on whitespace and filter empty strings
        raw_terms = [t.strip() for t in remaining_text.split() if t.strip()]
        # Normalize to lowercase and add to terms
        terms.extend([term.lower() for term in raw_terms])
    
    # Combine all terms for processing
    all_terms = phrases + terms
    
    return QueryParts(phrases=phrases, terms=terms, all_terms=all_terms)
