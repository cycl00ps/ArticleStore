#!/usr/bin/env bash
# Backup the PostgreSQL database from the Docker Postgres container.
# Usage: ./scripts/backup_db.sh [output_dir]
# Default output: backup_YYYYMMDD_HHMMSS.sql in project root (or in output_dir if given).
# Run from project root; uses .env and docker compose from project root.

set -e
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_ROOT"

# Optional: load .env so we use same DB name/user as docker-compose
if [[ -f .env ]]; then
  set -a
  source .env
  set +a
fi
POSTGRES_USER="${POSTGRES_USER:-articlestore_user}"
POSTGRES_DB="${POSTGRES_DB:-articlestore}"

OUT_DIR="${1:-.}"
mkdir -p "$OUT_DIR"
FILE="$OUT_DIR/backup_$(date +%Y%m%d_%H%M%S).sql"

echo "Backing up database '$POSTGRES_DB' as user '$POSTGRES_USER' to $FILE ..."
docker compose exec -T postgres pg_dump -U "$POSTGRES_USER" "$POSTGRES_DB" > "$FILE"
echo "Done. Backup: $FILE"
