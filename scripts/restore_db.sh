#!/usr/bin/env bash
# Restore a PostgreSQL backup into the Docker Postgres container.
# Usage: ./scripts/restore_db.sh <backup_file> [--drop-db]
#   backup_file: path to .sql file (e.g. from backup_db.sh). Relative to project root or absolute.
#   --drop-db: drop and recreate the database before restore (replaces current DB with backup).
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

# Parse arguments
BACKUP_FILE=""
DROP_DB=false
for arg in "$@"; do
  if [[ "$arg" == "--drop-db" ]]; then
    DROP_DB=true
  elif [[ -z "$BACKUP_FILE" ]]; then
    BACKUP_FILE="$arg"
  fi
done

# Resolve backup file path (relative to project root if not absolute)
if [[ -z "$BACKUP_FILE" ]]; then
  echo "Usage: $0 <backup_file> [--drop-db]" >&2
  echo "  backup_file: path to .sql backup (e.g. from backup_db.sh)" >&2
  echo "  --drop-db: drop and recreate the database before restore" >&2
  exit 1
fi
if [[ "$BACKUP_FILE" != /* ]]; then
  BACKUP_FILE="$PROJECT_ROOT/$BACKUP_FILE"
fi
if [[ ! -f "$BACKUP_FILE" ]]; then
  echo "Error: Backup file not found: $BACKUP_FILE" >&2
  exit 1
fi
if [[ ! -r "$BACKUP_FILE" ]]; then
  echo "Error: Backup file not readable: $BACKUP_FILE" >&2
  exit 1
fi

if [[ "$DROP_DB" == true ]]; then
  echo "Warning: --drop-db will replace the current database '$POSTGRES_DB' with the backup." >&2
  echo "Restoring from: $BACKUP_FILE" >&2
  # Connect to 'postgres' DB to drop/recreate target DB (same user as in compose)
  docker compose exec -T postgres psql -U "$POSTGRES_USER" -d postgres -c "DROP DATABASE IF EXISTS $POSTGRES_DB;"
  docker compose exec -T postgres psql -U "$POSTGRES_USER" -d postgres -c "CREATE DATABASE $POSTGRES_DB;"
  docker compose exec -T postgres psql -U "$POSTGRES_USER" -d postgres -c "GRANT ALL PRIVILEGES ON DATABASE $POSTGRES_DB TO $POSTGRES_USER;"
fi

echo "Restoring database '$POSTGRES_DB' as user '$POSTGRES_USER' from $BACKUP_FILE ..."
cat "$BACKUP_FILE" | docker compose exec -T postgres psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"
echo "Done. Restored: $BACKUP_FILE"
