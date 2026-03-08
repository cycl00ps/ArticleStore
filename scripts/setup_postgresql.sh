#!/bin/bash
# PostgreSQL Setup Script for AlmaLinux/RHEL
# Run with: sudo bash setup_postgresql.sh

set -e

echo "=== PostgreSQL Setup Script ==="
echo ""

# Check if running as root
if [ "$EUID" -ne 0 ]; then 
    echo "Please run as root (use sudo)"
    exit 1
fi

# Install PostgreSQL
echo "Step 1: Installing PostgreSQL..."
dnf install -y postgresql postgresql-server postgresql-contrib

# Initialize database (if not already initialized)
if [ ! -d /var/lib/pgsql/data ] || [ -z "$(ls -A /var/lib/pgsql/data 2>/dev/null)" ]; then
    echo "Step 2: Initializing PostgreSQL database cluster..."
    /usr/bin/postgresql-setup --initdb
    if [ $? -ne 0 ]; then
        echo "ERROR: Failed to initialize database cluster"
        exit 1
    fi
else
    echo "Step 2: PostgreSQL already initialized, skipping..."
fi

# Start and enable PostgreSQL
echo "Step 3: Starting PostgreSQL service..."
systemctl enable postgresql
systemctl start postgresql

# Create database and user
echo "Step 4: Creating database and user..."
sudo -u postgres psql <<EOF
-- Create database
CREATE DATABASE articlestore;

-- Create user
CREATE USER articlestore_user WITH PASSWORD 'StrongPass!23';

-- Grant privileges
GRANT ALL PRIVILEGES ON DATABASE articlestore TO articlestore_user;

-- Connect to database and grant schema privileges
\c articlestore
GRANT ALL ON SCHEMA public TO articlestore_user;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO articlestore_user;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO articlestore_user;
EOF

echo ""
echo "=== Setup Complete ==="
echo "PostgreSQL is installed and configured."
echo "Database: articlestore"
echo "User: articlestore_user"
echo ""
echo "Next steps:"
echo "1. cd to project root"
echo "2. source .venv/bin/activate"
echo "3. alembic upgrade head"
echo "4. uvicorn app.main:app --reload"
