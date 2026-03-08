#!/usr/bin/env sh
set -e

# Wait for PostgreSQL to be ready (alembic will fail until DB accepts connections)
until alembic upgrade head 2>/dev/null; do
  echo "Waiting for database..."
  sleep 2
done

exec uvicorn app.main:app --host 0.0.0.0 --port 8000 --forwarded-allow-ips '*'
