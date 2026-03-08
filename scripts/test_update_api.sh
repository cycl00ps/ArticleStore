#!/bin/bash
# Test script for Update API functionality
# Tests PATCH endpoint for updating article title and content
# Make sure the server is running first!
# Requires WRITE_API_KEY in project .env or environment for POST/PATCH/DELETE tests.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
[ -f "$PROJECT_ROOT/.env" ] && set -a && source "$PROJECT_ROOT/.env" && set +a
[ -z "$WRITE_API_KEY" ] && echo "Warning: WRITE_API_KEY not set. Write tests will fail."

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
echo "UPDATE API TEST SUITE"
echo "============================================================"
echo ""

# Check if jq is available for JSON parsing
if ! command -v jq &> /dev/null; then
    echo -e "${RED}ERROR: jq is required but not installed.${NC}"
    echo "Install with: sudo apt-get install jq (Ubuntu/Debian) or brew install jq (macOS)"
    exit 1
fi

# ============================================================
# 1. HEALTH CHECK
# ============================================================
print_test "Health Check Endpoint"

HEALTH_RESPONSE=$(curl -s -w "\n%{http_code}" "$BASE_URL/healthz")
HEALTH_BODY=$(echo "$HEALTH_RESPONSE" | head -n -1)
HEALTH_STATUS=$(echo "$HEALTH_RESPONSE" | tail -n 1)

check_status "$HEALTH_RESPONSE" "200"

HEALTH_STATUS_VALUE=$(echo "$HEALTH_BODY" | jq -r '.status' 2>/dev/null)
if [ "$HEALTH_STATUS_VALUE" = "ok" ]; then
    echo -e "${GREEN}✓${NC} Health check returns 'ok' status"
    ((TESTS_PASSED++))
else
    echo -e "${RED}✗${NC} Health check status is not 'ok' (got: $HEALTH_STATUS_VALUE)"
    ((TESTS_FAILED++))
fi

# ============================================================
# 2. CREATE TEST ARTICLE
# ============================================================
print_test "Create Test Article"

TIMESTAMP=$(date +%s%N | cut -b1-13)  # milliseconds for uniqueness
ORIGINAL_TITLE="Test Article: Original Title"
ORIGINAL_CONTENT="# Original Content\n\nThis is the original content that will be updated."
ORIGINAL_URL="https://example.com/articles/update-test-${TIMESTAMP}"

CREATE_RESPONSE=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/api/v1/articles/" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $WRITE_API_KEY" \
  -d "{
    \"title\": \"${ORIGINAL_TITLE}\",
    \"url\": \"${ORIGINAL_URL}\",
    \"publisheddate\": \"2025-11-02T10:00:00Z\",
    \"content\": \"${ORIGINAL_CONTENT}\"
  }")

CREATE_BODY=$(echo "$CREATE_RESPONSE" | head -n -1)
CREATE_STATUS=$(echo "$CREATE_RESPONSE" | tail -n 1)

check_status "$CREATE_RESPONSE" "201"

if echo "$CREATE_BODY" | jq '.' > /dev/null 2>&1; then
    HASH_KEY=$(echo "$CREATE_BODY" | jq -r '.hash_key' 2>/dev/null)
    if [ -n "$HASH_KEY" ] && [ "$HASH_KEY" != "null" ] && [ ${#HASH_KEY} -eq 40 ]; then
        echo -e "${GREEN}✓${NC} Article created with valid hash_key: ${HASH_KEY:0:20}..."
        CREATED_ARTICLES+=("$HASH_KEY")
        ((TESTS_PASSED++))
        
        # Store original values for comparison
        ORIGINAL_UPDATED_AT=$(echo "$CREATE_BODY" | jq -r '.updated_at' 2>/dev/null)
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

if [ -z "$HASH_KEY" ]; then
    echo -e "${RED}✗${NC} Cannot continue without a valid hash_key"
    exit 1
fi

# ============================================================
# 3. UPDATE CONTENT ONLY
# ============================================================
print_test "Update Article Content Only"

UPDATED_CONTENT="# Updated Content\n\nThis content has been updated via the PATCH endpoint.\n\n## New Section\n\n- Updated point 1\n- Updated point 2"

UPDATE_CONTENT_RESPONSE=$(curl -s -w "\n%{http_code}" -X PATCH "$BASE_URL/api/v1/articles/$HASH_KEY" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $WRITE_API_KEY" \
  -d "{
    \"content\": \"${UPDATED_CONTENT}\"
  }")

UPDATE_CONTENT_BODY=$(echo "$UPDATE_CONTENT_RESPONSE" | head -n -1)
UPDATE_CONTENT_STATUS=$(echo "$UPDATE_CONTENT_RESPONSE" | tail -n 1)

check_status "$UPDATE_CONTENT_RESPONSE" "200"

if [ "$UPDATE_CONTENT_STATUS" = "200" ]; then
    # Verify content was updated
    # Extract JSON values using jq (standard tool, used in other test scripts)
    UPDATED_CONTENT_FROM_RESPONSE=$(echo "$UPDATE_CONTENT_BODY" | jq -r '.content' 2>/dev/null)
    UPDATED_TITLE_FROM_RESPONSE=$(echo "$UPDATE_CONTENT_BODY" | jq -r '.title' 2>/dev/null)
    
    # Convert bash \n literals to actual newlines for comparison
    UPDATED_CONTENT_NORMALIZED=$(printf '%b' "$UPDATED_CONTENT")
    
    if [ "$UPDATED_CONTENT_FROM_RESPONSE" = "$UPDATED_CONTENT_NORMALIZED" ]; then
        echo -e "${GREEN}✓${NC} Content successfully updated"
        ((TESTS_PASSED++))
    else
        echo -e "${RED}✗${NC} Content was not updated correctly"
        ((TESTS_FAILED++))
    fi
    
    # Verify title remained unchanged
    if [ "$UPDATED_TITLE_FROM_RESPONSE" = "$ORIGINAL_TITLE" ]; then
        echo -e "${GREEN}✓${NC} Title remained unchanged (as expected)"
        ((TESTS_PASSED++))
    else
        echo -e "${RED}✗${NC} Title was unexpectedly changed"
        ((TESTS_FAILED++))
    fi
    
    # Verify updated_at timestamp changed
    NEW_UPDATED_AT=$(echo "$UPDATE_CONTENT_BODY" | jq -r '.updated_at' 2>/dev/null)
    if [ "$NEW_UPDATED_AT" != "$ORIGINAL_UPDATED_AT" ]; then
        echo -e "${GREEN}✓${NC} updated_at timestamp was refreshed"
        ((TESTS_PASSED++))
    else
        echo -e "${YELLOW}⚠${NC} updated_at timestamp may not have changed (could be same second)"
    fi
    
    echo "$UPDATE_CONTENT_BODY" | jq '.' 2>/dev/null || echo "$UPDATE_CONTENT_BODY"
else
    echo -e "${RED}✗${NC} Update failed with status $UPDATE_CONTENT_STATUS"
    echo "$UPDATE_CONTENT_BODY"
fi

# ============================================================
# 4. UPDATE TITLE ONLY
# ============================================================
print_test "Update Article Title Only"

UPDATED_TITLE="Test Article: Updated Title"

UPDATE_TITLE_RESPONSE=$(curl -s -w "\n%{http_code}" -X PATCH "$BASE_URL/api/v1/articles/$HASH_KEY" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $WRITE_API_KEY" \
  -d "{
    \"title\": \"${UPDATED_TITLE}\"
  }")

UPDATE_TITLE_BODY=$(echo "$UPDATE_TITLE_RESPONSE" | head -n -1)
UPDATE_TITLE_STATUS=$(echo "$UPDATE_TITLE_RESPONSE" | tail -n 1)

check_status "$UPDATE_TITLE_RESPONSE" "200"

if [ "$UPDATE_TITLE_STATUS" = "200" ]; then
    # Verify title was updated
    TITLE_FROM_RESPONSE=$(echo "$UPDATE_TITLE_BODY" | jq -r '.title' 2>/dev/null)
    CONTENT_FROM_RESPONSE=$(echo "$UPDATE_TITLE_BODY" | jq -r '.content' 2>/dev/null)
    
    if [ "$TITLE_FROM_RESPONSE" = "$UPDATED_TITLE" ]; then
        echo -e "${GREEN}✓${NC} Title successfully updated"
        ((TESTS_PASSED++))
    else
        echo -e "${RED}✗${NC} Title was not updated correctly"
        ((TESTS_FAILED++))
    fi
    
    # Verify content remained unchanged (normalize newlines for comparison)
    UPDATED_CONTENT_NORMALIZED=$(printf '%b' "$UPDATED_CONTENT")
    if [ "$CONTENT_FROM_RESPONSE" = "$UPDATED_CONTENT_NORMALIZED" ]; then
        echo -e "${GREEN}✓${NC} Content remained unchanged (as expected)"
        ((TESTS_PASSED++))
    else
        echo -e "${RED}✗${NC} Content was unexpectedly changed"
        ((TESTS_FAILED++))
    fi
else
    echo -e "${RED}✗${NC} Update failed with status $UPDATE_TITLE_STATUS"
    echo "$UPDATE_TITLE_BODY"
fi

# ============================================================
# 5. UPDATE BOTH TITLE AND CONTENT
# ============================================================
print_test "Update Both Title and Content"

FINAL_TITLE="Test Article: Final Updated Title"
FINAL_CONTENT="# Final Content\n\nThis is the final updated content.\n\n## Final Section\n\n- Final point 1\n- Final point 2\n- Final point 3"

UPDATE_BOTH_RESPONSE=$(curl -s -w "\n%{http_code}" -X PATCH "$BASE_URL/api/v1/articles/$HASH_KEY" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $WRITE_API_KEY" \
  -d "{
    \"title\": \"${FINAL_TITLE}\",
    \"content\": \"${FINAL_CONTENT}\"
  }")

UPDATE_BOTH_BODY=$(echo "$UPDATE_BOTH_RESPONSE" | head -n -1)
UPDATE_BOTH_STATUS=$(echo "$UPDATE_BOTH_RESPONSE" | tail -n 1)

check_status "$UPDATE_BOTH_RESPONSE" "200"

if [ "$UPDATE_BOTH_STATUS" = "200" ]; then
    # Verify both were updated
    TITLE_FROM_RESPONSE=$(echo "$UPDATE_BOTH_BODY" | jq -r '.title' 2>/dev/null)
    CONTENT_FROM_RESPONSE=$(echo "$UPDATE_BOTH_BODY" | jq -r '.content' 2>/dev/null)
    
    if [ "$TITLE_FROM_RESPONSE" = "$FINAL_TITLE" ]; then
        echo -e "${GREEN}✓${NC} Title successfully updated"
        ((TESTS_PASSED++))
    else
        echo -e "${RED}✗${NC} Title was not updated correctly"
        ((TESTS_FAILED++))
    fi
    
    # Normalize newlines for comparison
    FINAL_CONTENT_NORMALIZED=$(printf '%b' "$FINAL_CONTENT")
    if [ "$CONTENT_FROM_RESPONSE" = "$FINAL_CONTENT_NORMALIZED" ]; then
        echo -e "${GREEN}✓${NC} Content successfully updated"
        ((TESTS_PASSED++))
    else
        echo -e "${RED}✗${NC} Content was not updated correctly"
        ((TESTS_FAILED++))
    fi
    
    echo "$UPDATE_BOTH_BODY" | jq '.' 2>/dev/null || echo "$UPDATE_BOTH_BODY"
else
    echo -e "${RED}✗${NC} Update failed with status $UPDATE_BOTH_STATUS"
    echo "$UPDATE_BOTH_BODY"
fi

# ============================================================
# 6. VERIFY UPDATE BY GETTING ARTICLE
# ============================================================
print_test "Verify Update by Getting Article"

GET_RESPONSE=$(curl -s -w "\n%{http_code}" "$BASE_URL/api/v1/articles/$HASH_KEY")
GET_BODY=$(echo "$GET_RESPONSE" | head -n -1)
GET_STATUS=$(echo "$GET_RESPONSE" | tail -n 1)

check_status "$GET_RESPONSE" "200"

if [ "$GET_STATUS" = "200" ]; then
    VERIFIED_TITLE=$(echo "$GET_BODY" | jq -r '.title' 2>/dev/null)
    VERIFIED_CONTENT=$(echo "$GET_BODY" | jq -r '.content' 2>/dev/null)
    
    # Normalize newlines for comparison
    FINAL_CONTENT_NORMALIZED=$(printf '%b' "$FINAL_CONTENT")
    if [ "$VERIFIED_TITLE" = "$FINAL_TITLE" ] && [ "$VERIFIED_CONTENT" = "$FINAL_CONTENT_NORMALIZED" ]; then
        echo -e "${GREEN}✓${NC} Verified: Article correctly updated and persisted"
        ((TESTS_PASSED++))
    else
        echo -e "${RED}✗${NC} Verification failed: Article not correctly updated"
        ((TESTS_FAILED++))
    fi
fi

# ============================================================
# 7. ERROR HANDLING: Empty Update Payload
# ============================================================
print_test "Error Handling: Empty Update Payload (400 Bad Request)"

EMPTY_UPDATE_RESPONSE=$(curl -s -w "\n%{http_code}" -X PATCH "$BASE_URL/api/v1/articles/$HASH_KEY" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $WRITE_API_KEY" \
  -d "{}")

EMPTY_UPDATE_STATUS=$(echo "$EMPTY_UPDATE_RESPONSE" | tail -n 1)

check_status "$EMPTY_UPDATE_RESPONSE" "400"

if [ "$EMPTY_UPDATE_STATUS" = "400" ]; then
    echo -e "${GREEN}✓${NC} Correctly returns 400 for empty update payload"
    ((TESTS_PASSED++))
else
    echo -e "${YELLOW}⚠${NC} Expected 400 but got $EMPTY_UPDATE_STATUS"
fi

# ============================================================
# 8. ERROR HANDLING: Invalid Hash Key Format
# ============================================================
print_test "Error Handling: Invalid Hash Key Format (400 Bad Request)"

INVALID_HASH_RESPONSE=$(curl -s -w "\n%{http_code}" -X PATCH "$BASE_URL/api/v1/articles/invalid-hash-key" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $WRITE_API_KEY" \
  -d "{\"title\": \"Test\"}")

INVALID_HASH_STATUS=$(echo "$INVALID_HASH_RESPONSE" | tail -n 1)

check_status "$INVALID_HASH_RESPONSE" "400"

if [ "$INVALID_HASH_STATUS" = "400" ]; then
    echo -e "${GREEN}✓${NC} Correctly returns 400 for invalid hash_key format"
    ((TESTS_PASSED++))
else
    echo -e "${YELLOW}⚠${NC} Expected 400 but got $INVALID_HASH_STATUS"
fi

# ============================================================
# 9. ERROR HANDLING: Non-existent Article (404)
# ============================================================
print_test "Error Handling: Non-existent Article (404 Not Found)"

# Use a valid format but non-existent hash
FAKE_HASH="0000000000000000000000000000000000000000"
NOT_FOUND_RESPONSE=$(curl -s -w "\n%{http_code}" -X PATCH "$BASE_URL/api/v1/articles/$FAKE_HASH" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $WRITE_API_KEY" \
  -d "{\"title\": \"Test\"}")

NOT_FOUND_STATUS=$(echo "$NOT_FOUND_RESPONSE" | tail -n 1)

check_status "$NOT_FOUND_RESPONSE" "404"

if [ "$NOT_FOUND_STATUS" = "404" ]; then
    echo -e "${GREEN}✓${NC} Correctly returns 404 for non-existent article"
    ((TESTS_PASSED++))
else
    echo -e "${YELLOW}⚠${NC} Expected 404 but got $NOT_FOUND_STATUS"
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
    echo "Update API is working correctly! 🎉"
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
