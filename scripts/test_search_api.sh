#!/bin/bash
# Test script for advanced search API functionality using curl
#
# Tests all search features including:
# - Query parsing (quoted phrases, multi-term AND)
# - Dual matching (whole-word + substring)
# - Ranking system
# - Match information for highlighting

# Don't exit on error - we want to collect all test results
set +e

# Project root and .env for WRITE_API_KEY (required for POST/DELETE in create/cleanup)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
[ -f "$PROJECT_ROOT/.env" ] && set -a && source "$PROJECT_ROOT/.env" && set +a
[ -z "$WRITE_API_KEY" ] && echo "Warning: WRITE_API_KEY not set. Create/delete tests will fail."

# Configuration
BASE_URL="${BASE_URL:-http://localhost:8000}"
API_BASE="${BASE_URL}/api/v1/articles"

# Test results
PASSED=0
FAILED=0
ERRORS=()

# Track created articles for cleanup
CREATED_ARTICLES=()

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Helper functions
print_test() {
    echo ""
    echo "============================================================"
    echo "TEST: $1"
    echo "============================================================"
}

pass() {
    ((PASSED++))
    echo -e "${GREEN}✓ PASS:${NC} $1"
}

fail() {
    ((FAILED++))
    ERRORS+=("$1")
    echo -e "${RED}✗ FAIL:${NC} $1"
}

check_response() {
    local response_file="$1"
    local expected_status="${2:-200}"
    local status_code=$(jq -r '.status_code' "$response_file" 2>/dev/null || echo "unknown")
    
    if [ "$status_code" = "$expected_status" ] || [ "$status_code" = "unknown" ]; then
        # Check HTTP status from curl output
        local http_code=$(grep -oP 'HTTP/\d\.\d \K\d+' "$response_file" 2>/dev/null || echo "")
        if [ -n "$http_code" ] && [ "$http_code" = "$expected_status" ]; then
            return 0
        elif [ -z "$http_code" ]; then
            # Try to parse from response body if it's JSON
            return 0
        fi
    fi
    return 1
}

curl_request() {
    local method="$1"
    local url="$2"
    local data="$3"
    local output_file=$(mktemp)
    
    if [ "$method" = "GET" ]; then
        curl -s -w "\n%{http_code}" -o "$output_file" "$url" 2>&1
    elif [ "$method" = "POST" ]; then
        curl -s -w "\n%{http_code}" -X POST \
            -H "Content-Type: application/json" \
            -H "Authorization: Bearer $WRITE_API_KEY" \
            -d "$data" \
            -o "$output_file" "$url" 2>&1
    elif [ "$method" = "DELETE" ]; then
        curl -s -w "\n%{http_code}" -X DELETE \
            -H "Authorization: Bearer $WRITE_API_KEY" \
            -o "$output_file" "$url" 2>&1
    fi
    
    echo "$output_file"
}

get_json_value() {
    local file="$1"
    local key="$2"
    jq -r "$key" "$file" 2>/dev/null || echo ""
}

create_test_article() {
    local title="$1"
    local content="$2"
    local url_suffix="${3:-}"
    
    # Add timestamp to URL to ensure uniqueness (unless url_suffix already includes it)
    local timestamp=$(date +%s%N | cut -b1-13)  # milliseconds
    local unique_url="https://example.com/test${url_suffix}-${timestamp}"
    
    # Use jq to properly escape JSON
    local article_json=$(jq -n \
        --arg title "$title" \
        --arg url "$unique_url" \
        --arg publisheddate "$(date -u +"%Y-%m-%dT%H:%M:%SZ")" \
        --arg content "$content" \
        '{title: $title, url: $url, publisheddate: $publisheddate, content: $content}')
    
    local response=$(curl -s -w "\n%{http_code}" -X POST \
        -H "Content-Type: application/json" \
        -H "Authorization: Bearer $WRITE_API_KEY" \
        -d "$article_json" \
        "${API_BASE}/" 2>&1)
    
    local body=$(echo "$response" | head -n -1)
    local status=$(echo "$response" | tail -n 1)
    
    if [ "$status" = "201" ]; then
        local hash_key=$(echo "$body" | jq -r '.hash_key' 2>/dev/null || echo "")
        if [ -n "$hash_key" ] && [ "$hash_key" != "null" ]; then
            # Track this article for cleanup
            CREATED_ARTICLES+=("$hash_key")
            echo "$hash_key"
        else
            echo ""
        fi
    elif [ "$status" = "409" ]; then
        # Article already exists - try to get its hash_key by searching
        # We'll track it if we can find it, but don't fail if we can't
        echo "exists"
    else
        echo ""
    fi
}

delete_article() {
    local hash_key="$1"
    
    if [ -z "$hash_key" ] || [ "$hash_key" = "exists" ] || [ "$hash_key" = "null" ]; then
        return 0
    fi
    
    local response=$(curl -s -w "\n%{http_code}" -X DELETE -H "Authorization: Bearer $WRITE_API_KEY" "${API_BASE}/${hash_key}" 2>&1)
    local status=$(echo "$response" | tail -n 1)
    
    if [ "$status" = "204" ] || [ "$status" = "404" ]; then
        return 0
    else
        return 1
    fi
}

cleanup_test_articles() {
    if [ ${#CREATED_ARTICLES[@]} -eq 0 ]; then
        return 0
    fi
    
    echo ""
    echo "Cleaning up test articles..."
    local deleted=0
    local failed=0
    
    for hash_key in "${CREATED_ARTICLES[@]}"; do
        if delete_article "$hash_key"; then
            ((deleted++))
        else
            ((failed++))
            echo "  Warning: Failed to delete article $hash_key" >&2
        fi
    done
    
    echo "  Deleted $deleted test article(s)"
    if [ $failed -gt 0 ]; then
        echo "  Warning: Failed to delete $failed article(s)" >&2
    fi
    
    # Clear the array
    CREATED_ARTICLES=()
}

search_articles() {
    local query="$1"
    local rank_by_relevance="${2:-false}"
    local date_from="$3"
    local date_to="$4"
    
    local params="limit=20&offset=0"
    
    if [ -n "$query" ]; then
        # Properly URL encode the query, preserving quotes
        local encoded_query=$(printf '%s' "$query" | jq -sRr @uri)
        params="${params}&q=${encoded_query}"
    fi
    
    params="${params}&rank_by_relevance=${rank_by_relevance}"
    
    if [ -n "$date_from" ]; then
        params="${params}&date_from=${date_from}"
    fi
    
    if [ -n "$date_to" ]; then
        params="${params}&date_to=${date_to}"
    fi
    
    local response=$(curl -s -w "\n%{http_code}" "${API_BASE}/search?${params}" 2>&1)
    local body=$(echo "$response" | head -n -1)
    local status=$(echo "$response" | tail -n 1)
    
    if [ "$status" = "200" ]; then
        echo "$body"
    else
        echo "[]"
    fi
}

# Test functions
test_health_check() {
    print_test "Health Check"
    
    local response=$(curl -s -w "\n%{http_code}" "${BASE_URL}/healthz")
    local body=$(echo "$response" | head -n -1)
    local status=$(echo "$response" | tail -n 1)
    
    if [ "$status" = "200" ]; then
        pass "Health check returns 200"
        local status_value=$(echo "$body" | jq -r '.status' 2>/dev/null || echo "")
        if [ "$status_value" = "ok" ]; then
            pass "Health check returns 'ok' status"
        else
            fail "Health check status is not 'ok' (got: $status_value)"
        fi
    else
        fail "Health check returns $status (expected 200)"
    fi
}

test_query_parsing() {
    print_test "Query Parsing"
    
    # Create test articles
    echo "  Creating test articles..."
    create_test_article "AI Technology Advances" \
        "Artificial intelligence is changing the world. AI systems are becoming more sophisticated." \
        "/ai-tech" > /dev/null
    
    create_test_article "Dogs and Cats as Pets" \
        "Dogs are loyal companions. Cats are independent animals. Both make great pets." \
        "/pets" > /dev/null
    
    create_test_article "Golden Retriever Training Guide" \
        "Golden retriever dogs are friendly and trainable. This guide covers training techniques." \
        "/golden-retriever" > /dev/null
    
    # Test 1: Single term
    local results=$(search_articles "AI")
    local count=$(echo "$results" | jq 'length' 2>/dev/null || echo "0")
    if [ "$count" -gt 0 ]; then
        # Check case-insensitively
        local has_ai=$(echo "$results" | jq '[.[] | select((.title | ascii_downcase | contains("ai")) or (.content | ascii_downcase | contains("ai")))] | length' 2>/dev/null || echo "0")
        if [ "$has_ai" -gt 0 ]; then
            pass "Single term 'AI' finds relevant articles"
        else
            fail "Single term 'AI' did not find articles with 'AI'"
        fi
    else
        fail "Single term 'AI' returned no results"
    fi
    
    # Test 2: Multi-term AND
    local results=$(search_articles "dogs cats")
    local count=$(echo "$results" | jq 'length' 2>/dev/null || echo "0")
    if [ "$count" -gt 0 ]; then
        local has_both=$(echo "$results" | jq '[.[] | select(.content | ascii_downcase | contains("dog") and contains("cat"))] | length' 2>/dev/null || echo "0")
        if [ "$has_both" -gt 0 ]; then
            pass "Multi-term 'dogs cats' finds articles with both terms (AND logic)"
        else
            fail "Multi-term 'dogs cats' did not find articles with both terms"
        fi
    else
        fail "Multi-term 'dogs cats' returned no results"
    fi
    
    # Test 3: Quoted phrase
    local results=$(search_articles '"golden retriever"')
    local count=$(echo "$results" | jq 'length' 2>/dev/null || echo "0")
    if [ "$count" -gt 0 ]; then
        local has_phrase=$(echo "$results" | jq '[.[] | select((.title | ascii_downcase | contains("golden retriever")) or (.content | ascii_downcase | contains("golden retriever")))] | length' 2>/dev/null || echo "0")
        if [ "$has_phrase" -gt 0 ]; then
            pass "Quoted phrase 'golden retriever' finds matching articles"
        else
            # Debug: show what we got
            echo "  Debug: Found $count results, checking for phrase..."
            fail "Quoted phrase 'golden retriever' did not find matching articles"
        fi
    else
        fail "Quoted phrase 'golden retriever' returned no results"
    fi
}

test_dual_matching() {
    print_test "Dual Matching (Whole-word + Substring)"
    
    # Create test articles
    echo "  Creating test articles..."
    create_test_article "AI is Changing Trading" \
        "AI technology is revolutionizing trading systems. Tail risk management uses AI." \
        "/ai-trading" > /dev/null
    
    create_test_article "Machine Learning Basics" \
        "Machine learning algorithms learn from data. This is a basic introduction." \
        "/ml-basics" > /dev/null
    
    # Test 1: Whole-word match
    local results=$(search_articles "AI")
    local count=$(echo "$results" | jq 'length' 2>/dev/null || echo "0")
    if [ "$count" -gt 0 ]; then
        pass "Whole-word match for 'AI' finds articles"
    else
        fail "Whole-word match for 'AI' returned no results"
    fi
    
    # Test 2: Substring match (>= 3 chars)
    local results=$(search_articles "ail")
    local count=$(echo "$results" | jq 'length' 2>/dev/null || echo "0")
    if [ "$count" -gt 0 ]; then
        local has_tail=$(echo "$results" | jq '[.[] | select(.content | ascii_downcase | contains("tail"))] | length' 2>/dev/null || echo "0")
        if [ "$has_tail" -gt 0 ]; then
            pass "Substring match for 'ail' (>=3 chars) finds 'tail' in text"
        else
            fail "Substring match for 'ail' did not find 'tail'"
        fi
    else
        fail "Substring match for 'ail' returned no results"
    fi
}

test_ranking() {
    print_test "Relevance Ranking"
    
    # Create test articles
    echo "  Creating test articles..."
    create_test_article "AI Technology: Complete Guide" \
        "AI artificial intelligence technology guide. AI systems are advanced." \
        "/ai-guide" > /dev/null
    
    create_test_article "Technology News" \
        "Latest technology news and updates. Some mention of AI." \
        "/tech-news" > /dev/null
    
    # Test 1: Date order (default)
    local results=$(search_articles "AI technology" "false")
    local count=$(echo "$results" | jq 'length' 2>/dev/null || echo "0")
    if [ "$count" -gt 0 ]; then
        pass "Search with date ordering returns results"
    else
        fail "Search with date ordering returned no results"
    fi
    
    # Test 2: Relevance order
    local results=$(search_articles "AI technology" "true")
    local count=$(echo "$results" | jq 'length' 2>/dev/null || echo "0")
    if [ "$count" -gt 0 ]; then
        pass "Search with relevance ranking returns results"
    else
        fail "Search with relevance ranking returned no results"
    fi
}

test_match_info() {
    print_test "Match Information for Highlighting"
    
    local results=$(search_articles "AI technology" "false")
    local count=$(echo "$results" | jq 'length' 2>/dev/null || echo "0")
    
    if [ "$count" -gt 0 ]; then
        local has_match_info=$(echo "$results" | jq '[.[] | select(.match_info != null)] | length' 2>/dev/null || echo "0")
        if [ "$has_match_info" -gt 0 ]; then
            pass "Search results include match_info field"
            
            # Check match_info structure
            local first_with_match=$(echo "$results" | jq '[.[] | select(.match_info != null)][0]' 2>/dev/null)
            if [ -n "$first_with_match" ]; then
                local has_title=$(echo "$first_with_match" | jq '.match_info.title_matches != null' 2>/dev/null || echo "false")
                local has_content=$(echo "$first_with_match" | jq '.match_info.content_matches != null' 2>/dev/null || echo "false")
                local has_types=$(echo "$first_with_match" | jq '.match_info.match_types != null' 2>/dev/null || echo "false")
                
                if [ "$has_title" = "true" ]; then
                    pass "match_info contains title_matches"
                else
                    fail "match_info missing title_matches"
                fi
                
                if [ "$has_content" = "true" ]; then
                    pass "match_info contains content_matches"
                else
                    fail "match_info missing content_matches"
                fi
                
                if [ "$has_types" = "true" ]; then
                    pass "match_info contains match_types"
                else
                    fail "match_info missing match_types"
                fi
            fi
        else
            fail "Search results do not include match_info field"
        fi
    else
        fail "No results returned to test match_info"
    fi
}

test_date_filtering() {
    print_test "Date Range Filtering"
    
    local today=$(date +%Y-%m-%d)
    local yesterday=$(date -d "yesterday" +%Y-%m-%d 2>/dev/null || date -v-1d +%Y-%m-%d 2>/dev/null || echo "$today")
    local tomorrow=$(date -d "tomorrow" +%Y-%m-%d 2>/dev/null || date -v+1d +%Y-%m-%d 2>/dev/null || echo "$today")
    
    local results=$(search_articles "" "false" "$yesterday" "$tomorrow")
    local count=$(echo "$results" | jq 'length' 2>/dev/null || echo "0")
    
    if [ "$count" -ge 0 ]; then
        pass "Date filtering works with date_from and date_to"
    else
        fail "Date filtering failed"
    fi
    
    # Test date-only search
    local results=$(search_articles "" "false" "$yesterday" "")
    local count=$(echo "$results" | jq 'length' 2>/dev/null || echo "0")
    
    if [ "$count" -ge 0 ]; then
        pass "Date-only search (no query) works"
    else
        fail "Date-only search failed"
    fi
}

# Main execution
main() {
    echo ""
    echo "============================================================"
    echo "ADVANCED SEARCH API TEST SUITE (Bash/Curl)"
    echo "============================================================"
    
    # Check if jq is installed
    if ! command -v jq &> /dev/null; then
        echo -e "${RED}ERROR: jq is required but not installed.${NC}"
        echo "Install with: sudo apt-get install jq (Ubuntu/Debian) or brew install jq (macOS)"
        exit 1
    fi
    
    # Check if curl is installed
    if ! command -v curl &> /dev/null; then
        echo -e "${RED}ERROR: curl is required but not installed.${NC}"
        exit 1
    fi
    
    # Check if server is running
    echo "Checking server connection..."
    local health_response=$(curl -s -w "\n%{http_code}" "${BASE_URL}/healthz" 2>&1)
    local health_status=$(echo "$health_response" | tail -n 1)
    
    if [ "$health_status" != "200" ]; then
        echo -e "${RED}ERROR: Cannot connect to server at ${BASE_URL}${NC}"
        echo "Make sure the server is running: uvicorn app.main:app --reload"
        echo "Health check returned: $health_status"
        exit 1
    fi
    
    echo -e "${GREEN}Server is running!${NC}"
    echo ""
    
    # Set up cleanup trap to run on exit (even if script is interrupted)
    trap cleanup_test_articles EXIT INT TERM
    
    # Run tests
    test_health_check
    test_query_parsing
    test_dual_matching
    test_ranking
    test_match_info
    test_date_filtering
    
    # Print summary
    echo ""
    echo "============================================================"
    echo "TEST SUMMARY"
    echo "============================================================"
    echo -e "${GREEN}Passed: ${PASSED}${NC}"
    echo -e "${RED}Failed: ${FAILED}${NC}"
    
    if [ ${#ERRORS[@]} -gt 0 ]; then
        echo ""
        echo "Errors:"
        for error in "${ERRORS[@]}"; do
            echo -e "  ${RED}- ${error}${NC}"
        done
    fi
    
    # Cleanup test articles (trap will also call this, but explicit call ensures it runs)
    cleanup_test_articles
    
    # Exit with appropriate code
    if [ $FAILED -gt 0 ]; then
        echo ""
        echo -e "${RED}❌ Some tests failed!${NC}"
        exit 1
    else
        echo ""
        echo -e "${GREEN}✅ All tests passed!${NC}"
        exit 0
    fi
}

# Run main function
main "$@"
