# News Article Store API Documentation

## Overview

The News Article Store API is a REST API for storing, retrieving, and searching news articles. Articles are uniquely identified by a SHA-1 hash key computed from the article's URL and published date. The API provides advanced search capabilities including query parsing, dual matching (whole-word + substring), relevance ranking, and match information for highlighting.

**Base URL:** `http://localhost:8000`  
**API Version:** `/api/v1/articles`  
**Documentation:** Available at `/docs` (Swagger UI) and `/redoc` (ReDoc)

---

## Authentication

Read operations (GET) are public. **Write operations** (POST, PATCH, DELETE) require an API key. The server expects the key in the environment variable `WRITE_API_KEY`; clients must send it on every write request.

**Accepted headers:**
- `Authorization: Bearer <key>`
- `X-API-Key: <key>`

**Example (replace `YOUR_WRITE_API_KEY` with your actual key):**
```bash
curl -X POST http://localhost:8000/api/v1/articles/ \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer YOUR_WRITE_API_KEY" \
  -d '{"title":"Test","url":"https://example.com/x","publisheddate":"2025-01-01T12:00:00Z","content":"x"}'
```

If the key is missing or invalid, the API returns `401 Unauthorized`.

---

## Table of Contents

1. [Health Check](#health-check)
2. [Article Management](#article-management)
   - [Create Article](#create-article)
   - [Get Article by Hash](#get-article-by-hash)
   - [List Articles](#list-articles)
   - [Update Article](#update-article)
   - [Delete Article](#delete-article)
3. [Advanced Search](#advanced-search)
   - [Search Endpoint](#search-endpoint)
   - [Query Parsing](#query-parsing)
   - [Dual Matching System](#dual-matching-system)
   - [Relevance Ranking](#relevance-ranking)
   - [Match Information](#match-information)
   - [Date Filtering](#date-filtering)
4. [Data Models](#data-models)
5. [Error Handling](#error-handling)
6. [Additional Features](#additional-features)

---

## Health Check

### GET `/healthz`

Health check endpoint for monitoring and load balancers.

**Response:**
- **Status Code:** `200 OK`
- **Body:**
  ```json
  {
    "status": "ok"
  }
  ```

**Example:**
```bash
curl http://localhost:8000/healthz
```

---

## Article Management

### Create Article

**POST `/api/v1/articles/`**

Creates a new article in the database. The server automatically computes a SHA-1 hash key from the URL and published date, which becomes the article's primary identifier. Requires API key (see [Authentication](#authentication)).

**Request Body:**
```json
{
  "title": "Linux Kernel 6.12 Released",
  "url": "https://example.com/articles/linux-612",
  "publisheddate": "2025-10-30T14:12:00Z",
  "content": "# New Features\n\n- Performance improvements\n- Security patches"
}
```

**Field Requirements:**
- `title` (string, max 255 chars): Article title (whitespace trimmed)
- `url` (HTTP URL): Article URL (must be unique)
- `publisheddate` (ISO-8601 datetime): Publication date with timezone
- `content` (string, max 10 MiB): Article content (markdown or HTML)

**Response:**
- **Status Code:** `201 Created`
- **Body:** `ArticleRead` object with computed `hash_key` and timestamps

**Example Response:**
```json
{
  "hash_key": "9b75d8c613bf08ff163f2635fc80a2f1e5c9b7a6",
  "title": "Linux Kernel 6.12 Released",
  "url": "https://example.com/articles/linux-612",
  "publisheddate": "2025-10-30T14:12:00+00:00",
  "content": "# New Features\n\n- Performance improvements",
  "created_at": "2025-11-02T09:15:12.345678+00:00",
  "updated_at": "2025-11-02T09:15:12.345678+00:00"
}
```

**Error Responses:**
- `409 Conflict`: Article with this URL and published date already exists (duplicate hash_key)
- `400 Bad Request`: Validation error (invalid URL, content too long, etc.)

**Example:**
```bash
curl -X POST http://localhost:8000/api/v1/articles/ \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer YOUR_WRITE_API_KEY" \
  -d '{
    "title": "AI Technology Advances",
    "url": "https://example.com/ai-tech",
    "publisheddate": "2025-01-23T10:00:00Z",
    "content": "Artificial intelligence is changing the world."
  }'
```

---

### Update Article

**PATCH `/api/v1/articles/{hash_key}`**

Updates an existing article by hash key. Only `title` and/or `content` can be updated (partial body). Requires API key (see [Authentication](#authentication)).

**Path Parameters:**
- `hash_key` (string, 40 hex characters): The article's unique hash identifier

**Request Body:** (at least one field required)
```json
{
  "title": "Updated title",
  "content": "Updated content (markdown or HTML)"
}
```

**Response:**
- **Status Code:** `200 OK`
- **Body:** Full `ArticleRead` object with updated fields and refreshed `updated_at`

**Error Responses:**
- `400 Bad Request`: Invalid hash_key format, or empty body (no title or content provided)
- `401 Unauthorized`: Missing or invalid API key
- `404 Not Found`: Article not found

**Example:**
```bash
curl -X PATCH http://localhost:8000/api/v1/articles/9b75d8c613bf08ff163f2635fc80a2f1e5c9b7a6 \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer YOUR_WRITE_API_KEY" \
  -d '{"title": "Updated Title"}'
```

---

### Get Article by Hash

**GET `/api/v1/articles/{hash_key}`**

Retrieves a single article by its 40-character SHA-1 hash key.

**Path Parameters:**
- `hash_key` (string, 40 hex characters): The article's unique hash identifier

**Response:**
- **Status Code:** `200 OK`
- **Body:** `ArticleRead` object

**Error Responses:**
- `400 Bad Request`: Invalid hash_key format (must be exactly 40 hex characters)
- `404 Not Found`: Article not found

**Example:**
```bash
curl http://localhost:8000/api/v1/articles/9b75d8c613bf08ff163f2635fc80a2f1e5c9b7a6
```

---

### List Articles

**GET `/api/v1/articles/`**

Lists articles with pagination, ordered by published date (newest first).

**Query Parameters:**
- `limit` (integer, default: 20, max: 100): Maximum number of articles to return
- `offset` (integer, default: 0): Number of articles to skip (for pagination)

**Response:**
- **Status Code:** `200 OK`
- **Body:** Array of `ArticleRead` objects

**Example:**
```bash
curl "http://localhost:8000/api/v1/articles/?limit=10&offset=0"
```

---

### Delete Article

**DELETE `/api/v1/articles/{hash_key}`**

Deletes an article by its hash key. Requires API key (see [Authentication](#authentication)).

**Path Parameters:**
- `hash_key` (string, 40 hex characters): The article's unique hash identifier

**Response:**
- **Status Code:** `204 No Content` (success)
- **Body:** Empty

**Error Responses:**
- `400 Bad Request`: Invalid hash_key format
- `401 Unauthorized`: Missing or invalid API key
- `404 Not Found`: Article not found

**Example:**
```bash
curl -X DELETE http://localhost:8000/api/v1/articles/9b75d8c613bf08ff163f2635fc80a2f1e5c9b7a6 \
  -H "Authorization: Bearer YOUR_WRITE_API_KEY"
```

---

## Advanced Search

### Search Endpoint

**GET `/api/v1/articles/search`**

Advanced search with query parsing, dual matching (whole-word + substring), optional relevance ranking, and match information for highlighting.

**Query Parameters:**

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `q` | string | `null` | Search query string (optional - can search by dates only) |
| `limit` | integer | `20` | Maximum number of articles to return (1-100) |
| `offset` | integer | `0` | Number of articles to skip (for pagination) |
| `case_sensitive` | boolean | `false` | Enable case-sensitive substring search |
| `date_from` | date | `null` | Start date for filtering (inclusive, format: `yyyy-mm-dd`) |
| `date_to` | date | `null` | End date for filtering (inclusive, format: `yyyy-mm-dd`) |
| `rank_by_relevance` | boolean | `false` | If `true`, order by relevance score; else by published date |

**Response:**
- **Status Code:** `200 OK`
- **Body:** Array of `ArticleSearchResult` objects (extends `ArticleRead` with optional `match_info`)

**Error Responses:**
- `400 Bad Request`: 
  - `date_from` must be less than or equal to `date_to`
  - At least one search criteria must be provided (`q`, `date_from`, or `date_to`)

**Example:**
```bash
curl "http://localhost:8000/api/v1/articles/search?q=AI+technology&limit=20&rank_by_relevance=true"
```

---

### Query Parsing

The search endpoint supports sophisticated query parsing:

#### 1. Quoted Phrases
Quoted text is treated as a single phrase that must appear exactly as written.

**Example:**
- Query: `"golden retriever"` matches articles containing the exact phrase "golden retriever"
- Query: `"AI" technology` matches articles with "AI" as a phrase AND the word "technology"

#### 2. Multi-term AND Logic
Multiple terms separated by whitespace use AND logic - all terms must be present in the article.

**Example:**
- Query: `dogs cats` matches articles containing both "dogs" AND "cats"
- Query: `"machine learning" AI` matches articles with the phrase "machine learning" AND the term "AI"

#### 3. Whitespace Handling
- Terms are split on whitespace
- Extra whitespace is normalized
- Case-insensitive (normalized to lowercase)

**Examples:**
- `"AI"   technology` → phrases: `["AI"]`, terms: `["technology"]`
- `dogs cats` → phrases: `[]`, terms: `["dogs", "cats"]`
- `"golden retriever" training` → phrases: `["golden retriever"]`, terms: `["training"]`

---

### Dual Matching System

Each search term uses a dual matching approach:

#### 1. Whole-word Matching
- Uses PostgreSQL full-text search (`tsvector`/`tsquery`)
- Matches complete words with proper word boundaries
- Handles stemming and language-specific rules (English)

#### 2. Substring Matching
- Uses `ILIKE` (case-insensitive) or `LIKE` (case-sensitive if `case_sensitive=true`)
- Only applies to terms with **3 or more characters** (to reduce noise)
- Matches the term anywhere within words

#### Matching Logic
- **Within a term:** Whole-word OR substring (at least one must match)
- **Between terms:** All terms must match (AND logic)
- **Case sensitivity:** Controlled by `case_sensitive` parameter (default: false)

**Examples:**
- Query: `AI` → Matches "AI" as whole word, or "tail" if searching for substring "ail" (≥3 chars)
- Query: `technology` → Matches whole word "technology" OR substring matches like "technologies"
- Query: `AI technology` → Articles must contain both "AI" (whole-word) AND "technology" (whole-word or substring)

---

### Relevance Ranking

When `rank_by_relevance=true`, results are ordered by a calculated relevance score instead of publication date.

#### Scoring System

**Phrase Matches (Highest Priority):**
- Title phrase match: **100 points**
- Content phrase match: **50 points**

**Whole-word Matches (Medium Priority):**
- Title whole-word match: **10 points**
- Content whole-word match: **5 points**

**Substring Matches (Lower Priority):**
- Title substring match: **1 point**
- Content substring match: **0.5 points**

#### Ranking Behavior
- Higher scores rank first
- Title matches boost over content matches
- Multiple occurrences increase the score
- Falls back to date ordering if no query provided
- Secondary sort by published date (newest first) when scores are equal

**Example:**
```bash
curl "http://localhost:8000/api/v1/articles/search?q=AI+technology&rank_by_relevance=true"
```

---

### Match Information

Search results include `match_info` for highlighting search terms in the UI.

**Match Info Structure:**
```json
{
  "match_info": {
    "title_matches": [
      [start_index, end_index, "term", "match_type"]
    ],
    "content_matches": [
      [start_index, end_index, "term", "match_type"]
    ],
    "match_types": {
      "term": "phrase|whole-word|substring"
    }
  }
}
```

**Fields:**
- `title_matches`: Array of `[start, end, term, match_type]` tuples for title matches
- `content_matches`: Array of `[start, end, term, match_type]` tuples for content matches
- `match_types`: Map of term → match type (`phrase`, `whole-word`, or `substring`)

**Match Types:**
- `phrase`: Quoted phrase match
- `whole-word`: Complete word match
- `substring`: Partial word match (only for terms ≥3 chars)

**Note:** `match_info` is only included when a search query (`q`) is provided.

**Example Response:**
```json
{
  "hash_key": "abc123...",
  "title": "AI Technology Advances",
  "content": "Artificial intelligence is changing technology.",
  "match_info": {
    "title_matches": [[0, 2, "AI", "whole-word"]],
    "content_matches": [
      [0, 2, "AI", "whole-word"],
      [45, 55, "technology", "whole-word"]
    ],
    "match_types": {
      "AI": "whole-word",
      "technology": "whole-word"
    }
  }
}
```

---

### Date Filtering

Search supports date range filtering with or without a text query.

**Features:**
- Filter by `date_from` (inclusive start date)
- Filter by `date_to` (inclusive end date)
- Can search by dates only (no `q` parameter required)
- Dates are converted to UTC for comparison
- `date_from` must be ≤ `date_to`

**Date Format:** `yyyy-mm-dd` (e.g., `2025-01-23`)

**Examples:**
```bash
# Search by date range only
curl "http://localhost:8000/api/v1/articles/search?date_from=2025-01-01&date_to=2025-01-31"

# Search with query and date filter
curl "http://localhost:8000/api/v1/articles/search?q=AI&date_from=2025-01-01&date_to=2025-01-31"

# Search from a specific date onwards
curl "http://localhost:8000/api/v1/articles/search?date_from=2025-01-01"
```

---

## Data Models

### ArticleCreate

Request schema for creating a new article.

```json
{
  "title": "string (max 255 chars)",
  "url": "HTTP URL (unique)",
  "publisheddate": "ISO-8601 datetime",
  "content": "string (max 10 MiB)"
}
```

### ArticleRead

Response schema for article retrieval.

```json
{
  "hash_key": "string (40 hex characters)",
  "title": "string",
  "url": "string",
  "publisheddate": "ISO-8601 datetime",
  "content": "string",
  "created_at": "ISO-8601 datetime",
  "updated_at": "ISO-8601 datetime"
}
```

### ArticleSearchResult

Response schema for search results (extends `ArticleRead`).

```json
{
  "hash_key": "string",
  "title": "string",
  "url": "string",
  "publisheddate": "ISO-8601 datetime",
  "content": "string",
  "created_at": "ISO-8601 datetime",
  "updated_at": "ISO-8601 datetime",
  "match_info": {
    "title_matches": [[int, int, "string", "string"]],
    "content_matches": [[int, int, "string", "string"]],
    "match_types": {"string": "string"}
  }
}
```

### MatchInfo

Match information for highlighting (only in search results).

```json
{
  "title_matches": [
    [start_index, end_index, "term", "match_type"]
  ],
  "content_matches": [
    [start_index, end_index, "term", "match_type"]
  ],
  "match_types": {
    "term": "phrase|whole-word|substring"
  }
}
```

### Database Schema

**Table: `news_item`**

| Column | Type | Description |
|--------|------|-------------|
| `hash_key` | CHAR(40) | Primary key (SHA-1 hash of URL + publisheddate) |
| `title` | TEXT | Article title (not null) |
| `url` | TEXT | Article URL (not null, unique) |
| `publisheddate` | TIMESTAMP(timezone) | Publication date (not null) |
| `content` | TEXT | Article content (not null) |
| `title_tsvector` | TSVECTOR | Generated full-text search column |
| `content_tsvector` | TSVECTOR | Generated full-text search column |
| `created_at` | TIMESTAMP(timezone) | Auto-generated creation timestamp |
| `updated_at` | TIMESTAMP(timezone) | Auto-generated update timestamp |

---

## Error Handling

### HTTP Status Codes

| Code | Description |
|------|-------------|
| `200 OK` | Successful GET request |
| `201 Created` | Article successfully created |
| `204 No Content` | Article successfully deleted |
| `400 Bad Request` | Invalid request (validation error, invalid parameters) |
| `404 Not Found` | Article not found |
| `409 Conflict` | Duplicate article (same URL + publisheddate) |

### Error Response Format

```json
{
  "detail": "Error message describing what went wrong"
}
```

### Common Error Scenarios

1. **Invalid hash_key format:**
   ```json
   {
     "detail": "Invalid hash_key format (must be 40 hex characters)"
   }
   ```

2. **Duplicate article:**
   ```json
   {
     "detail": "Article with this URL and published date already exists (hash collision)"
   }
   ```

3. **Invalid date range:**
   ```json
   {
     "detail": "date_from must be less than or equal to date_to"
   }
   ```

4. **Missing search criteria:**
   ```json
   {
     "detail": "At least one search criteria must be provided: query (q), date_from, or date_to"
   }
   ```

---

## Additional Features

### CORS Support

CORS middleware is enabled for all origins (configurable for production). Allows cross-origin requests from web applications.

### Static Files

The API serves a web UI from the `/static` directory:
- Static files mounted at `/static`
- Root endpoint (`/`) serves `index.html` if available

### API Documentation

Interactive API documentation available at:
- **Swagger UI:** `/docs`
- **ReDoc:** `/redoc`
- **OpenAPI JSON:** `/openapi.json`

### Database Features

- **PostgreSQL** with full-text search capabilities
- **Async operations** using SQLAlchemy async
- **Full-text search** using `tsvector` columns for efficient text matching
- **Automatic timestamps** for `created_at` and `updated_at`

### Hash Key Generation

The `hash_key` is computed as:
```
SHA-1(url + publisheddate_iso8601_utc)
```

This ensures:
- Unique identification based on URL and publication date
- Consistent hashing (same URL + date = same hash)
- 40-character hexadecimal string

---

## Example Usage

### Complete Workflow

```bash
# 1. Health check
curl http://localhost:8000/healthz

# 2. Create an article
curl -X POST http://localhost:8000/api/v1/articles/ \
  -H "Content-Type: application/json" \
  -d '{
    "title": "AI Technology Advances",
    "url": "https://example.com/ai-tech",
    "publisheddate": "2025-01-23T10:00:00Z",
    "content": "Artificial intelligence is changing the world. AI systems are becoming more sophisticated."
  }'

# 3. Search for articles
curl "http://localhost:8000/api/v1/articles/search?q=AI+technology&rank_by_relevance=true"

# 4. Get article by hash
curl http://localhost:8000/api/v1/articles/9b75d8c613bf08ff163f2635fc80a2f1e5c9b7a6

# 5. List articles
curl "http://localhost:8000/api/v1/articles/?limit=10&offset=0"

# 6. Delete article
curl -X DELETE http://localhost:8000/api/v1/articles/9b75d8c613bf08ff163f2635fc80a2f1e5c9b7a6
```

### Advanced Search Examples

```bash
# Search with quoted phrase
curl "http://localhost:8000/api/v1/articles/search?q=%22golden+retriever%22"

# Search with multiple terms (AND logic)
curl "http://localhost:8000/api/v1/articles/search?q=dogs+cats"

# Search with date range
curl "http://localhost:8000/api/v1/articles/search?date_from=2025-01-01&date_to=2025-01-31"

# Search with query and date filter
curl "http://localhost:8000/api/v1/articles/search?q=AI&date_from=2025-01-01&rank_by_relevance=true"

# Case-sensitive search
curl "http://localhost:8000/api/v1/articles/search?q=AI&case_sensitive=true"
```

---

## Notes

- All timestamps are in UTC and ISO-8601 format
- Content field supports up to 10 MiB of text
- Title is automatically trimmed of leading/trailing whitespace
- Hash keys are case-sensitive 40-character hexadecimal strings
- Search is case-insensitive by default (can be enabled with `case_sensitive=true`)
- Substring matching only applies to terms with 3 or more characters
- The API uses async operations for better performance
- Full-text search uses PostgreSQL's English language configuration

---

## Version

**API Version:** 0.1.0  
**Last Updated:** January 2025
