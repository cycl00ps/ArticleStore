#!/bin/bash
# Complete Setup Script - Run AFTER initializing PostgreSQL database cluster
# This script creates the database, user, runs migrations, and starts the server
# Run from project root or from scripts/; project root is resolved automatically.

set -e
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "=== ArticleStore Complete Setup ==="
echo ""

# Check if PostgreSQL is running
if ! systemctl is-active --quiet postgresql; then
    echo "ERROR: PostgreSQL service is not running"
    echo "Please run: sudo systemctl start postgresql"
    exit 1
fi

echo "Step 1: Creating database and user..."
sudo -u postgres psql <<EOF
-- Create database (ignore error if it already exists)
CREATE DATABASE articlestore;

-- Create user (ignore error if it already exists)
CREATE USER articlestore_user WITH PASSWORD 'StrongPass!23';

-- Grant privileges
GRANT ALL PRIVILEGES ON DATABASE articlestore TO articlestore_user;
EOF

echo "Step 2: Granting schema privileges..."
sudo -u postgres psql -d articlestore <<EOF
GRANT ALL ON SCHEMA public TO articlestore_user;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO articlestore_user;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO articlestore_user;
EOF

echo "Step 3: Running database migrations..."
cd "$PROJECT_ROOT"
source .venv/bin/activate

# Check if migrations succeed, if not, provide helpful error message
if ! alembic upgrade head; then
    echo ""
    echo "ERROR: Migrations failed!"
    echo ""
    echo "If you see 'Ident authentication failed', you need to fix PostgreSQL authentication:"
    echo "  sudo bash $PROJECT_ROOT/scripts/fix_postgresql_auth.sh"
    echo ""
    echo "See docs/FIX_AUTHENTICATION.md for details."
    exit 1
fi

echo ""
echo "=== Setup Complete! ==="
echo ""
echo "To start the API server, run:"
echo "  cd $PROJECT_ROOT"
echo "  source .venv/bin/activate"
echo "  uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload"
echo ""
echo "Then visit:"
echo "  - API Docs: http://localhost:8000/docs"
echo "  - Health: http://localhost:8000/healthz"
echo ""
