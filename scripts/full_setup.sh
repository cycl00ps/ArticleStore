#!/bin/bash
# Complete News API Setup Script
# This script sets up PostgreSQL, Python environment, and runs migrations
# Run with: sudo bash full_setup.sh

set -e  # Exit on error
set -o pipefail  # Exit on pipe failure

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Error handler
error_exit() {
    echo -e "${RED}ERROR: $1${NC}" >&2
    exit 1
}

# Success message
success_msg() {
    echo -e "${GREEN}✓ $1${NC}"
}

# Warning message
warn_msg() {
    echo -e "${YELLOW}⚠ $1${NC}"
}

# Info message
info_msg() {
    echo -e "${GREEN}→ $1${NC}"
}

echo "=== News API Full Setup Script ==="
echo ""

# Check if running as root
if [ "$EUID" -ne 0 ]; then 
    error_exit "Please run as root (use sudo)"
fi

# Project root (parent of scripts/); all operations run from there
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$SCRIPT_DIR" || error_exit "Failed to change to project directory"

# ============================================================================
# STEP 1: PostgreSQL Setup (from setup_postgresql.sh)
# ============================================================================
echo "=== Step 1: PostgreSQL Setup ==="

# Install PostgreSQL
echo "Installing PostgreSQL..."
if ! dnf install -y postgresql postgresql-server postgresql-contrib; then
    error_exit "Failed to install PostgreSQL packages"
fi
success_msg "PostgreSQL packages installed"

# Initialize database (if not already initialized)
if [ ! -d /var/lib/pgsql/data ] || [ -z "$(ls -A /var/lib/pgsql/data 2>/dev/null)" ]; then
    echo "Initializing PostgreSQL database cluster..."
    if ! /usr/bin/postgresql-setup --initdb; then
        error_exit "Failed to initialize database cluster"
    fi
    success_msg "PostgreSQL database cluster initialized"
else
    warn_msg "PostgreSQL already initialized, skipping..."
fi

# Start and enable PostgreSQL
echo "Starting PostgreSQL service..."
if ! systemctl enable postgresql; then
    error_exit "Failed to enable PostgreSQL service"
fi

if ! systemctl start postgresql; then
    error_exit "Failed to start PostgreSQL service"
fi

# Wait a moment for PostgreSQL to be ready
sleep 2

if ! systemctl is-active --quiet postgresql; then
    error_exit "PostgreSQL service is not running after start"
fi
success_msg "PostgreSQL service is running"

# ============================================================================
# STEP 2: Fix PostgreSQL Authentication (from fix_postgresql_auth.sh)
# ============================================================================
echo ""
echo "=== Step 2: Configuring PostgreSQL Authentication ==="

PG_HBA="/var/lib/pgsql/data/pg_hba.conf"

if [ ! -f "$PG_HBA" ]; then
    error_exit "pg_hba.conf not found at $PG_HBA"
fi

# Backup original file
if [ -f "$PG_HBA" ]; then
    BACKUP_FILE="${PG_HBA}.backup.$(date +%Y%m%d_%H%M%S)"
    cp "$PG_HBA" "$BACKUP_FILE"
    success_msg "Backed up pg_hba.conf to $BACKUP_FILE"
fi

# Update pg_hba.conf to use md5 (password) authentication for local connections
echo "Updating pg_hba.conf..."
sed -i 's/^\(local.*all.*all.*\)ident$/\1md5/' "$PG_HBA" 2>/dev/null || true
sed -i 's/^\(host.*127\.0\.0\.1.*\)ident$/\1md5/' "$PG_HBA" 2>/dev/null || true
sed -i 's/^\(host.*::1.*\)ident$/\1md5/' "$PG_HBA" 2>/dev/null || true

# If the lines don't exist, add them
if ! grep -q "^local.*all.*all.*md5" "$PG_HBA" 2>/dev/null; then
    echo "local   all             all                                     md5" >> "$PG_HBA"
fi

if ! grep -q "^host.*127\.0\.0\.1.*md5" "$PG_HBA" 2>/dev/null; then
    echo "host    all             all             127.0.0.1/32            md5" >> "$PG_HBA"
fi

if ! grep -q "^host.*::1.*md5" "$PG_HBA" 2>/dev/null; then
    echo "host    all             all             ::1/128                 md5" >> "$PG_HBA"
fi

success_msg "Updated pg_hba.conf"

# Reload PostgreSQL configuration
echo "Reloading PostgreSQL configuration..."
if ! systemctl reload postgresql; then
    error_exit "Failed to reload PostgreSQL configuration"
fi
success_msg "PostgreSQL configuration reloaded"

# ============================================================================
# STEP 3: Create Database and User (from setup_postgresql.sh and complete_setup.sh)
# ============================================================================
echo ""
echo "=== Step 3: Creating Database and User ==="

echo "Creating database and user..."
# Create database (ignore error if it already exists)
sudo -u postgres psql -tc "SELECT 1 FROM pg_database WHERE datname = 'articlestore'" | grep -q 1 || \
    sudo -u postgres psql -c "CREATE DATABASE articlestore" || error_exit "Failed to create database"

# Create user (ignore error if it already exists)
sudo -u postgres psql -tc "SELECT 1 FROM pg_user WHERE usename = 'articlestore_user'" | grep -q 1 || \
    sudo -u postgres psql -c "CREATE USER articlestore_user WITH PASSWORD 'StrongPass!23'" || error_exit "Failed to create user"

# Update password if user exists (in case it was changed)
sudo -u postgres psql -c "ALTER USER articlestore_user WITH PASSWORD 'StrongPass!23'" || error_exit "Failed to set user password"

# Grant privileges
sudo -u postgres psql -c "GRANT ALL PRIVILEGES ON DATABASE articlestore TO articlestore_user" || error_exit "Failed to grant database privileges"

success_msg "Database and user created"

echo "Granting schema privileges..."
sudo -u postgres psql -d articlestore <<EOF || error_exit "Failed to grant schema privileges"
GRANT ALL ON SCHEMA public TO articlestore_user;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO articlestore_user;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO articlestore_user;
EOF

success_msg "Schema privileges granted"

# ============================================================================
# STEP 4: Create .env File
# ============================================================================
echo ""
echo "=== Step 4: Creating .env File ==="

cat > .env << 'EOF'
DATABASE_URL=postgresql+asyncpg://articlestore_user:StrongPass!23@localhost/articlestore
EOF

if [ ! -f .env ]; then
    error_exit "Failed to create .env file"
fi
success_msg ".env file created"

# ============================================================================
# STEP 5: Python Virtual Environment Setup
# ============================================================================
echo ""
echo "=== Step 5: Setting Up Python Virtual Environment ==="

# Get the owner of the script directory to run Python commands as that user
DIR_OWNER=$(stat -c '%U' "$SCRIPT_DIR")
info_msg "Running Python setup as user: $DIR_OWNER"

# Check if Python 3 is available
if ! sudo -u "$DIR_OWNER" command -v python3 &> /dev/null; then
    error_exit "python3 not found. Please install Python 3."
fi

# Create virtual environment if it doesn't exist (as directory owner)
if [ ! -d .venv ]; then
    echo "Creating Python virtual environment..."
    if ! sudo -u "$DIR_OWNER" python3 -m venv .venv; then
        error_exit "Failed to create virtual environment"
    fi
    success_msg "Virtual environment created"
else
    warn_msg "Virtual environment already exists, skipping creation..."
fi

# Upgrade pip (as directory owner)
echo "Upgrading pip..."
if ! sudo -u "$DIR_OWNER" bash -c "source .venv/bin/activate && pip install --upgrade pip --quiet"; then
    error_exit "Failed to upgrade pip"
fi
success_msg "pip upgraded"

# Install requirements (as directory owner)
echo "Installing requirements..."
if [ ! -f requirements.txt ]; then
    error_exit "requirements.txt not found"
fi

if ! sudo -u "$DIR_OWNER" bash -c "source .venv/bin/activate && pip install -r requirements.txt --quiet"; then
    error_exit "Failed to install requirements"
fi
success_msg "Requirements installed"

# ============================================================================
# STEP 6: Run Database Migrations (from complete_setup.sh)
# ============================================================================
echo ""
echo "=== Step 6: Running Database Migrations ==="

# Make sure we're in the right directory
cd "$SCRIPT_DIR" || error_exit "Failed to change to script directory"

# Check if alembic is available (as directory owner)
if ! sudo -u "$DIR_OWNER" bash -c "source .venv/bin/activate && command -v alembic" &> /dev/null; then
    error_exit "alembic not found. Check if requirements.txt includes alembic."
fi

# Run migrations (as directory owner)
echo "Running Alembic migrations..."
if ! sudo -u "$DIR_OWNER" bash -c "cd '$SCRIPT_DIR' && source .venv/bin/activate && alembic upgrade head"; then
    echo ""
    error_exit "Migrations failed! Check the error messages above."
fi
success_msg "Database migrations completed"

# ============================================================================
# Setup Complete
# ============================================================================
echo ""
echo "=== Setup Complete! ==="
echo ""
echo "To start the API server, run:"
echo "  cd $SCRIPT_DIR"
echo "  source .venv/bin/activate"
echo "  uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload"
echo ""
echo "Then visit:"
echo "  - API Docs: http://localhost:8000/docs"
echo "  - Health: http://localhost:8000/healthz"
echo ""
