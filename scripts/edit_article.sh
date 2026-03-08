#!/bin/bash
# Edit article title or content via the API (PATCH). Requires WRITE_API_KEY in .env or environment.
# Usage: ./scripts/edit_article.sh <hash_key> <title|content>
# Run from project root or from scripts/; .env is read from project root.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
[ -f "$PROJECT_ROOT/.env" ] && set -a && source "$PROJECT_ROOT/.env" && set +a

BASE_URL="${BASE_URL:-http://localhost:8000}"
API_BASE="${BASE_URL}/api/v1/articles"

# Colors
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Check arguments
if [ $# -lt 2 ]; then
    echo -e "${RED}Usage: $0 <hash_key> <title|content>${NC}"
    echo "Example: $0 26bee6a9988b1570dbd032a5f03a3ca50f5841ca content"
    exit 1
fi

HASH_KEY="$1"
FIELD="$2"

# Validate hash_key format
if [ ${#HASH_KEY} -ne 40 ]; then
    echo -e "${RED}Error: hash_key must be 40 characters${NC}"
    exit 1
fi

# Validate field
if [ "$FIELD" != "title" ] && [ "$FIELD" != "content" ]; then
    echo -e "${RED}Error: field must be 'title' or 'content'${NC}"
    exit 1
fi

# Check if jq is available
if ! command -v jq &> /dev/null; then
    echo -e "${RED}Error: jq is required but not installed.${NC}"
    echo "Install with: sudo apt-get install jq (Ubuntu/Debian) or brew install jq (macOS)"
    exit 1
fi

if [ -z "$WRITE_API_KEY" ]; then
    echo -e "${RED}Error: WRITE_API_KEY is not set. Set it in $PROJECT_ROOT/.env or the environment for PATCH.${NC}"
    exit 1
fi

# Create temp file
TEMP_FILE=$(mktemp /tmp/article_edit_${FIELD}.XXXXXX.txt)
echo "Temp file: $TEMP_FILE"

# Fetch article
echo -e "${YELLOW}Fetching article...${NC}"
RESPONSE=$(curl -s -w "\n%{http_code}" "${API_BASE}/${HASH_KEY}")

HTTP_CODE=$(echo "$RESPONSE" | tail -n 1)
BODY=$(echo "$RESPONSE" | head -n -1)

if [ "$HTTP_CODE" != "200" ]; then
    echo -e "${RED}Error: Failed to fetch article (HTTP $HTTP_CODE)${NC}"
    echo "$BODY"
    rm -f "$TEMP_FILE"
    exit 1
fi

# Extract the field value
FIELD_VALUE=$(echo "$BODY" | jq -r ".${FIELD}" 2>/dev/null)

if [ -z "$FIELD_VALUE" ] || [ "$FIELD_VALUE" = "null" ]; then
    echo -e "${RED}Error: Could not extract ${FIELD} from article${NC}"
    rm -f "$TEMP_FILE"
    exit 1
fi

# Write to temp file
echo "$FIELD_VALUE" > "$TEMP_FILE"

# Show current value
echo -e "${GREEN}Current ${FIELD}:${NC}"
echo "----------------------------------------"
head -n 5 "$TEMP_FILE"
if [ $(wc -l < "$TEMP_FILE") -gt 5 ]; then
    echo "... ($(wc -l < "$TEMP_FILE") total lines)"
fi
echo "----------------------------------------"
echo ""

# Get original content for comparison
ORIGINAL_CONTENT=$(cat "$TEMP_FILE")

# Determine editor
if [ -n "$EDITOR" ]; then
    EDITOR_CMD="$EDITOR"
elif command -v nano &> /dev/null; then
    EDITOR_CMD="nano"
elif command -v vim &> /dev/null; then
    EDITOR_CMD="vim"
elif command -v vi &> /dev/null; then
    EDITOR_CMD="vi"
else
    EDITOR_CMD=""
fi

# Edit the file
if [ -n "$EDITOR_CMD" ]; then
    echo -e "${YELLOW}Opening ${FIELD} in ${EDITOR_CMD}...${NC}"
    echo "Make your changes and save the file, then close the editor."
    echo ""
    $EDITOR_CMD "$TEMP_FILE"
else
    echo -e "${YELLOW}No editor found. Please edit the file manually:${NC}"
    echo "$TEMP_FILE"
    echo ""
    echo "Press Enter when you're done editing..."
    read -r
fi

# Read updated content
UPDATED_CONTENT=$(cat "$TEMP_FILE")

# Check if content changed
if [ "$ORIGINAL_CONTENT" = "$UPDATED_CONTENT" ]; then
    echo -e "${YELLOW}No changes detected. Nothing to update.${NC}"
    rm -f "$TEMP_FILE"
    exit 0
fi

# Confirm update
echo ""
echo -e "${YELLOW}Ready to update ${FIELD}. Press Enter to continue or Ctrl+C to cancel...${NC}"
read -r

# Build JSON payload
if [ "$FIELD" = "title" ]; then
    JSON_PAYLOAD=$(jq -n --arg title "$UPDATED_CONTENT" '{title: $title}')
else
    JSON_PAYLOAD=$(jq -n --arg content "$UPDATED_CONTENT" '{content: $content}')
fi

# Update article (requires WRITE_API_KEY)
echo -e "${YELLOW}Uploading changes...${NC}"
UPDATE_RESPONSE=$(curl -s -w "\n%{http_code}" -X PATCH "${API_BASE}/${HASH_KEY}" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $WRITE_API_KEY" \
  -d "$JSON_PAYLOAD")

UPDATE_HTTP_CODE=$(echo "$UPDATE_RESPONSE" | tail -n 1)
UPDATE_BODY=$(echo "$UPDATE_RESPONSE" | head -n -1)

if [ "$UPDATE_HTTP_CODE" = "200" ]; then
    echo -e "${GREEN}✓ Successfully updated ${FIELD}!${NC}"
    echo ""
    echo "Updated article:"
    echo "$UPDATE_BODY" | jq '.' 2>/dev/null || echo "$UPDATE_BODY"
else
    echo -e "${RED}✗ Failed to update article (HTTP $UPDATE_HTTP_CODE)${NC}"
    echo "$UPDATE_BODY"
    rm -f "$TEMP_FILE"
    exit 1
fi

# Cleanup
rm -f "$TEMP_FILE"
echo ""
echo -e "${GREEN}Done!${NC}"
