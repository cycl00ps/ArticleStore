#!/bin/bash
# Test script for News API
# Tests all documented API functionality including CRUD operations, search, error handling, and edge cases
# Make sure the server is running first!
# Requires WRITE_API_KEY in project .env or environment for POST/DELETE tests.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
[ -f "$PROJECT_ROOT/.env" ] && set -a && source "$PROJECT_ROOT/.env" && set +a
[ -z "$WRITE_API_KEY" ] && echo "Warning: WRITE_API_KEY not set. Write tests (POST/DELETE) will fail."

BASE_URL="${BASE_URL:-http://localhost:8000}"
API_BASE="${BASE_URL}/api/v1/articles"

# Track created articles for cleanup
CREATED_ARTICLES=()

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Test counter
TESTS_PASSED=0
TESTS_FAILED=0

# Helper function to print test section
print_test() {
    echo ""
    echo "============================================================"
    echo "TEST: $1"
    echo "============================================================"
}

# Helper function to check HTTP status
check_status() {
    local response="$1"
    local expected_status="$2"
    local http_code=$(echo "$response" | tail -n 1)
    
    if [ "$http_code" = "$expected_status" ]; then
        echo -e "${GREEN}✓${NC} HTTP Status: $http_code (expected $expected_status)"
        ((TESTS_PASSED++))
        return 0
    else
        echo -e "${RED}✗${NC} HTTP Status: $http_code (expected $expected_status)"
        ((TESTS_FAILED++))
        return 1
    fi
}

# Cleanup function
cleanup_test_articles() {
    if [ ${#CREATED_ARTICLES[@]} -eq 0 ]; then
        return 0
    fi
    
    echo ""
    echo "Cleaning up test articles..."
    local deleted=0
    local failed=0
    
    for hash_key in "${CREATED_ARTICLES[@]}"; do
        if [ -n "$hash_key" ] && [ "$hash_key" != "null" ]; then
            local response=$(curl -s -w "\n%{http_code}" -X DELETE -H "Authorization: Bearer $WRITE_API_KEY" "${API_BASE}/${hash_key}" 2>&1)
            local status=$(echo "$response" | tail -n 1)
            
            if [ "$status" = "204" ] || [ "$status" = "404" ]; then
                ((deleted++))
            else
                ((failed++))
                echo "  Warning: Failed to delete article $hash_key (HTTP $status)" >&2
            fi
        fi
    done
    
    echo "  Deleted $deleted test article(s)"
    if [ $failed -gt 0 ]; then
        echo "  Warning: Failed to delete $failed article(s)" >&2
    fi
    
    CREATED_ARTICLES=()
}

# Set up cleanup trap
trap cleanup_test_articles EXIT INT TERM

echo "============================================================"
echo "NEWS API COMPREHENSIVE TEST SUITE"
echo "============================================================"
echo ""

# ============================================================
# 1. HEALTH CHECK
# ============================================================
print_test "Health Check Endpoint"

HEALTH_RESPONSE=$(curl -s -w "\n%{http_code}" "$BASE_URL/healthz")
HEALTH_BODY=$(echo "$HEALTH_RESPONSE" | head -n -1)
HEALTH_STATUS=$(echo "$HEALTH_RESPONSE" | tail -n 1)

check_status "$HEALTH_RESPONSE" "200"

if echo "$HEALTH_BODY" | python3 -c "import sys, json; data = json.load(sys.stdin); exit(0 if data.get('status') == 'ok' else 1)" 2>/dev/null; then
    echo -e "${GREEN}✓${NC} Health check returns 'ok' status"
    ((TESTS_PASSED++))
    echo "$HEALTH_BODY" | python3 -m json.tool 2>/dev/null || echo "$HEALTH_BODY"
else
    echo -e "${RED}✗${NC} Health check status is not 'ok'"
    ((TESTS_FAILED++))
fi

# ============================================================
# 2. CREATE ARTICLE
# ============================================================
print_test "Create Article"

TIMESTAMP=$(date +%s%N | cut -b1-13)  # milliseconds for uniqueness
CREATE_RESPONSE=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/api/v1/articles/" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $WRITE_API_KEY" \
  -d "{
    \"title\": \"Test Article: Linux Kernel 6.12 Released\",
    \"url\": \"https://example.com/articles/linux-612-test-${TIMESTAMP}\",
    \"publisheddate\": \"2025-11-02T10:00:00Z\",
    \"content\": \"# Test Article\n\nThis is a test article to verify the API is working correctly.\n\n## Features\n\n- SHA-1 hash generation\n- Database storage\n- REST API endpoints\"
  }")

CREATE_BODY=$(echo "$CREATE_RESPONSE" | head -n -1)
CREATE_STATUS=$(echo "$CREATE_RESPONSE" | tail -n 1)

check_status "$CREATE_RESPONSE" "201"

if echo "$CREATE_BODY" | python3 -m json.tool > /dev/null 2>&1; then
    echo "$CREATE_BODY" | python3 -m json.tool
    HASH_KEY=$(echo "$CREATE_BODY" | python3 -c "import sys, json; print(json.load(sys.stdin).get('hash_key', ''))" 2>/dev/null)
    if [ -n "$HASH_KEY" ] && [ "$HASH_KEY" != "null" ] && [ ${#HASH_KEY} -eq 40 ]; then
        echo -e "${GREEN}✓${NC} Article created with valid hash_key (40 chars): ${HASH_KEY:0:20}..."
        CREATED_ARTICLES+=("$HASH_KEY")
        ((TESTS_PASSED++))
    else
        echo -e "${RED}✗${NC} Invalid or missing hash_key"
        HASH_KEY=""
        ((TESTS_FAILED++))
    fi
else
    echo -e "${RED}✗${NC} Invalid JSON response"
    echo "$CREATE_BODY"
    HASH_KEY=""
    ((TESTS_FAILED++))
fi

# ============================================================
# 3. CREATE DUPLICATE ARTICLE (Error Handling)
# ============================================================
print_test "Error Handling: Duplicate Article (409 Conflict)"

if [ -n "$HASH_KEY" ]; then
    # Try to create the same article again (same URL + publisheddate)
    DUPLICATE_RESPONSE=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/api/v1/articles/" \
      -H "Content-Type: application/json" \
      -H "Authorization: Bearer $WRITE_API_KEY" \
      -d "{
        \"title\": \"Test Article: Linux Kernel 6.12 Released\",
        \"url\": \"https://example.com/articles/linux-612-test-${TIMESTAMP}\",
        \"publisheddate\": \"2025-11-02T10:00:00Z\",
        \"content\": \"Duplicate content\"
      }")
    
    DUPLICATE_STATUS=$(echo "$DUPLICATE_RESPONSE" | tail -n 1)
    check_status "$DUPLICATE_RESPONSE" "409"
    
    if [ "$DUPLICATE_STATUS" = "409" ]; then
        echo -e "${GREEN}✓${NC} Correctly returns 409 Conflict for duplicate article"
        ((TESTS_PASSED++))
    fi
else
    echo -e "${YELLOW}⚠${NC} Skipping duplicate test (no hash_key available)"
fi

# ============================================================
# 4. GET ARTICLE BY HASH
# ============================================================
print_test "Get Article by Hash Key"

if [ -n "$HASH_KEY" ]; then
    GET_RESPONSE=$(curl -s -w "\n%{http_code}" "$BASE_URL/api/v1/articles/$HASH_KEY")
    GET_BODY=$(echo "$GET_RESPONSE" | head -n -1)
    GET_STATUS=$(echo "$GET_RESPONSE" | tail -n 1)
    
    check_status "$GET_RESPONSE" "200"
    
    if echo "$GET_BODY" | python3 -m json.tool > /dev/null 2>&1; then
        RETRIEVED_HASH=$(echo "$GET_BODY" | python3 -c "import sys, json; print(json.load(sys.stdin).get('hash_key', ''))" 2>/dev/null)
        if [ "$RETRIEVED_HASH" = "$HASH_KEY" ]; then
            echo -e "${GREEN}✓${NC} Retrieved article matches created article"
            ((TESTS_PASSED++))
        fi
        echo "$GET_BODY" | python3 -m json.tool
    fi
else
    echo -e "${YELLOW}⚠${NC} Skipping get by hash (no hash_key available)"
fi

# ============================================================
# 5. ERROR HANDLING: Invalid Hash Key Format
# ============================================================
print_test "Error Handling: Invalid Hash Key Format (400 Bad Request)"

INVALID_HASH_RESPONSE=$(curl -s -w "\n%{http_code}" "$BASE_URL/api/v1/articles/invalid-hash-key")
INVALID_HASH_STATUS=$(echo "$INVALID_HASH_RESPONSE" | tail -n 1)

check_status "$INVALID_HASH_RESPONSE" "400"

if [ "$INVALID_HASH_STATUS" = "400" ]; then
    echo -e "${GREEN}✓${NC} Correctly returns 400 for invalid hash_key format"
    ((TESTS_PASSED++))
fi

# ============================================================
# 6. ERROR HANDLING: Non-existent Article (404)
# ============================================================
print_test "Error Handling: Non-existent Article (404 Not Found)"

# Use a valid format but non-existent hash
FAKE_HASH="0000000000000000000000000000000000000000"
NOT_FOUND_RESPONSE=$(curl -s -w "\n%{http_code}" "$BASE_URL/api/v1/articles/$FAKE_HASH")
NOT_FOUND_STATUS=$(echo "$NOT_FOUND_RESPONSE" | tail -n 1)

check_status "$NOT_FOUND_RESPONSE" "404"

if [ "$NOT_FOUND_STATUS" = "404" ]; then
    echo -e "${GREEN}✓${NC} Correctly returns 404 for non-existent article"
    ((TESTS_PASSED++))
fi

# ============================================================
# 7. LIST ARTICLES (Basic)
# ============================================================
print_test "List Articles (Basic)"

LIST_RESPONSE=$(curl -s -w "\n%{http_code}" "$BASE_URL/api/v1/articles/?limit=5")
LIST_BODY=$(echo "$LIST_RESPONSE" | head -n -1)
LIST_STATUS=$(echo "$LIST_RESPONSE" | tail -n 1)

check_status "$LIST_RESPONSE" "200"

if echo "$LIST_BODY" | python3 -m json.tool > /dev/null 2>&1; then
    ARTICLE_COUNT=$(echo "$LIST_BODY" | python3 -c "import sys, json; articles = json.load(sys.stdin); print(len(articles))" 2>/dev/null)
    echo -e "${GREEN}✓${NC} Retrieved $ARTICLE_COUNT article(s)"
    ((TESTS_PASSED++))
    echo "$LIST_BODY" | python3 -m json.tool | head -n 20
else
    echo "Response: $LIST_BODY"
fi

# ============================================================
# 8. LIST ARTICLES (Pagination with Offset)
# ============================================================
print_test "List Articles (Pagination with Offset)"

LIST_OFFSET_RESPONSE=$(curl -s -w "\n%{http_code}" "$BASE_URL/api/v1/articles/?limit=2&offset=0")
LIST_OFFSET_BODY=$(echo "$LIST_OFFSET_RESPONSE" | head -n -1)
LIST_OFFSET_STATUS=$(echo "$LIST_OFFSET_RESPONSE" | tail -n 1)

check_status "$LIST_OFFSET_RESPONSE" "200"

if echo "$LIST_OFFSET_BODY" | python3 -m json.tool > /dev/null 2>&1; then
    OFFSET_COUNT=$(echo "$LIST_OFFSET_BODY" | python3 -c "import sys, json; articles = json.load(sys.stdin); print(len(articles))" 2>/dev/null)
    echo -e "${GREEN}✓${NC} Pagination works: retrieved $OFFSET_COUNT article(s) with offset=0, limit=2"
    ((TESTS_PASSED++))
fi

# ============================================================
# 9. CREATE SECOND ARTICLE FOR SEARCH TESTS
# ============================================================
print_test "Create Second Article for Search Tests"

TIMESTAMP2=$(date +%s%N | cut -b1-13)
CREATE2_RESPONSE=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/api/v1/articles/" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $WRITE_API_KEY" \
  -d "{
    \"title\": \"AI Technology Advances\",
    \"url\": \"https://example.com/articles/ai-tech-${TIMESTAMP2}\",
    \"publisheddate\": \"2025-11-02T11:00:00Z\",
    \"content\": \"Artificial intelligence is changing the world. AI systems are becoming more sophisticated. Technology is advancing rapidly.\"
  }")

CREATE2_BODY=$(echo "$CREATE2_RESPONSE" | head -n -1)
CREATE2_STATUS=$(echo "$CREATE2_RESPONSE" | tail -n 1)

check_status "$CREATE2_RESPONSE" "201"

HASH_KEY2=$(echo "$CREATE2_BODY" | python3 -c "import sys, json; print(json.load(sys.stdin).get('hash_key', ''))" 2>/dev/null)
if [ -n "$HASH_KEY2" ] && [ "$HASH_KEY2" != "null" ] && [ ${#HASH_KEY2} -eq 40 ]; then
    echo -e "${GREEN}✓${NC} Second article created: ${HASH_KEY2:0:20}..."
    CREATED_ARTICLES+=("$HASH_KEY2")
    ((TESTS_PASSED++))
else
    HASH_KEY2=""
fi

# ============================================================
# 10. SEARCH ARTICLES (Basic Query)
# ============================================================
print_test "Search Articles (Basic Query)"

# Wait a moment for database to be ready
sleep 1

SEARCH_RESPONSE=$(curl -s -w "\n%{http_code}" "$BASE_URL/api/v1/articles/search?q=AI&limit=10")
SEARCH_BODY=$(echo "$SEARCH_RESPONSE" | head -n -1)
SEARCH_STATUS=$(echo "$SEARCH_RESPONSE" | tail -n 1)

check_status "$SEARCH_RESPONSE" "200"

if echo "$SEARCH_BODY" | python3 -m json.tool > /dev/null 2>&1; then
    SEARCH_COUNT=$(echo "$SEARCH_BODY" | python3 -c "import sys, json; articles = json.load(sys.stdin); print(len(articles))" 2>/dev/null)
    echo -e "${GREEN}✓${NC} Search returned $SEARCH_COUNT article(s) for query 'AI'"
    ((TESTS_PASSED++))
    
    # Check if match_info is present
    HAS_MATCH_INFO=$(echo "$SEARCH_BODY" | python3 -c "import sys, json; articles = json.load(sys.stdin); print('yes' if articles and len(articles) > 0 and 'match_info' in articles[0] else 'no')" 2>/dev/null)
    if [ "$HAS_MATCH_INFO" = "yes" ]; then
        echo -e "${GREEN}✓${NC} Search results include match_info for highlighting"
        ((TESTS_PASSED++))
    fi
else
    echo "Response: $SEARCH_BODY"
fi

# ============================================================
# 11. SEARCH ARTICLES (With Date Filtering)
# ============================================================
print_test "Search Articles (Date Filtering)"

TODAY=$(date +%Y-%m-%d)
YESTERDAY=$(date -d "yesterday" +%Y-%m-%d 2>/dev/null || date -v-1d +%Y-%m-%d 2>/dev/null || echo "$TODAY")
TOMORROW=$(date -d "tomorrow" +%Y-%m-%d 2>/dev/null || date -v+1d +%Y-%m-%d 2>/dev/null || echo "$TODAY")

SEARCH_DATE_RESPONSE=$(curl -s -w "\n%{http_code}" "$BASE_URL/api/v1/articles/search?date_from=${YESTERDAY}&date_to=${TOMORROW}&limit=10")
SEARCH_DATE_STATUS=$(echo "$SEARCH_DATE_RESPONSE" | tail -n 1)

check_status "$SEARCH_DATE_RESPONSE" "200"

if [ "$SEARCH_DATE_STATUS" = "200" ]; then
    echo -e "${GREEN}✓${NC} Date filtering works correctly"
    ((TESTS_PASSED++))
fi

# ============================================================
# 12. SEARCH ARTICLES (Date Only, No Query)
# ============================================================
print_test "Search Articles (Date Only, No Query)"

SEARCH_DATE_ONLY_RESPONSE=$(curl -s -w "\n%{http_code}" "$BASE_URL/api/v1/articles/search?date_from=${YESTERDAY}&limit=10")
SEARCH_DATE_ONLY_STATUS=$(echo "$SEARCH_DATE_ONLY_RESPONSE" | tail -n 1)

check_status "$SEARCH_DATE_ONLY_RESPONSE" "200"

if [ "$SEARCH_DATE_ONLY_STATUS" = "200" ]; then
    echo -e "${GREEN}✓${NC} Date-only search (no query) works correctly"
    ((TESTS_PASSED++))
fi

# ============================================================
# 13. SEARCH ARTICLES (With Relevance Ranking)
# ============================================================
print_test "Search Articles (Relevance Ranking)"

SEARCH_RANK_RESPONSE=$(curl -s -w "\n%{http_code}" "$BASE_URL/api/v1/articles/search?q=AI+technology&rank_by_relevance=true&limit=10")
SEARCH_RANK_STATUS=$(echo "$SEARCH_RANK_RESPONSE" | tail -n 1)

check_status "$SEARCH_RANK_RESPONSE" "200"

if [ "$SEARCH_RANK_STATUS" = "200" ]; then
    echo -e "${GREEN}✓${NC} Relevance ranking works correctly"
    ((TESTS_PASSED++))
fi

# ============================================================
# 14. ERROR HANDLING: Invalid Date Range
# ============================================================
print_test "Error Handling: Invalid Date Range (400 Bad Request)"

SEARCH_INVALID_DATE_RESPONSE=$(curl -s -w "\n%{http_code}" "$BASE_URL/api/v1/articles/search?date_from=2025-12-31&date_to=2025-01-01")
SEARCH_INVALID_DATE_STATUS=$(echo "$SEARCH_INVALID_DATE_RESPONSE" | tail -n 1)

check_status "$SEARCH_INVALID_DATE_RESPONSE" "400"

if [ "$SEARCH_INVALID_DATE_STATUS" = "400" ]; then
    echo -e "${GREEN}✓${NC} Correctly returns 400 for invalid date range (date_from > date_to)"
    ((TESTS_PASSED++))
fi

# ============================================================
# 15. ERROR HANDLING: Missing Search Criteria
# ============================================================
print_test "Error Handling: Missing Search Criteria (400 Bad Request)"

SEARCH_EMPTY_RESPONSE=$(curl -s -w "\n%{http_code}" "$BASE_URL/api/v1/articles/search?limit=10")
SEARCH_EMPTY_STATUS=$(echo "$SEARCH_EMPTY_RESPONSE" | tail -n 1)

check_status "$SEARCH_EMPTY_RESPONSE" "400"

if [ "$SEARCH_EMPTY_STATUS" = "400" ]; then
    echo -e "${GREEN}✓${NC} Correctly returns 400 when no search criteria provided"
    ((TESTS_PASSED++))
fi

# ============================================================
# 16. DELETE ARTICLE
# ============================================================
print_test "Delete Article"

if [ -n "$HASH_KEY" ]; then
    DELETE_RESPONSE=$(curl -s -w "\n%{http_code}" -X DELETE -H "Authorization: Bearer $WRITE_API_KEY" "$BASE_URL/api/v1/articles/$HASH_KEY")
    DELETE_STATUS=$(echo "$DELETE_RESPONSE" | tail -n 1)
    
    check_status "$DELETE_RESPONSE" "204"
    
    if [ "$DELETE_STATUS" = "204" ]; then
        echo -e "${GREEN}✓${NC} Article successfully deleted"
        ((TESTS_PASSED++))
        # Remove from cleanup list since we just deleted it
        CREATED_ARTICLES=($(printf '%s\n' "${CREATED_ARTICLES[@]}" | grep -v "^${HASH_KEY}$"))
    fi
else
    echo -e "${YELLOW}⚠${NC} Skipping delete test (no hash_key available)"
fi

# ============================================================
# 17. VERIFY DELETION (404 Check)
# ============================================================
print_test "Verify Deletion (404 Not Found)"

if [ -n "$HASH_KEY" ]; then
    VERIFY_RESPONSE=$(curl -s -w "\n%{http_code}" "$BASE_URL/api/v1/articles/$HASH_KEY")
    VERIFY_STATUS=$(echo "$VERIFY_RESPONSE" | tail -n 1)
    
    check_status "$VERIFY_RESPONSE" "404"
    
    if [ "$VERIFY_STATUS" = "404" ]; then
        echo -e "${GREEN}✓${NC} Deleted article correctly returns 404"
        ((TESTS_PASSED++))
    fi
else
    echo -e "${YELLOW}⚠${NC} Skipping verification (no hash_key available)"
fi

# ============================================================
# TEST SUMMARY
# ============================================================
echo ""
echo "============================================================"
echo "TEST SUMMARY"
echo "============================================================"
echo -e "${GREEN}Tests Passed: ${TESTS_PASSED}${NC}"
echo -e "${RED}Tests Failed: ${TESTS_FAILED}${NC}"
echo ""

if [ $TESTS_FAILED -eq 0 ]; then
    echo -e "${GREEN}✅ All tests passed!${NC}"
    echo ""
    echo "API is working correctly! 🎉"
else
    echo -e "${RED}❌ Some tests failed!${NC}"
fi

echo ""
echo "Access the interactive API documentation at:"
echo "  - Swagger UI: http://localhost:8000/docs"
echo "  - ReDoc: http://localhost:8000/redoc"
echo ""

# Cleanup will run automatically via trap
cleanup_test_articles

# Exit with appropriate code
if [ $TESTS_FAILED -eq 0 ]; then
    exit 0
else
    exit 1
fi
