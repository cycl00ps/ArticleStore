#!/bin/bash
# Fix PostgreSQL authentication to allow password authentication
# Run with: sudo bash fix_postgresql_auth.sh

set -e

echo "=== Fixing PostgreSQL Authentication ==="
echo ""

# Check if running as root
if [ "$EUID" -ne 0 ]; then 
    echo "Please run as root (use sudo)"
    exit 1
fi

PG_HBA="/var/lib/pgsql/data/pg_hba.conf"
PG_CONF="/var/lib/pgsql/data/postgresql.conf"

# Backup original file
if [ -f "$PG_HBA" ]; then
    cp "$PG_HBA" "${PG_HBA}.backup.$(date +%Y%m%d_%H%M%S)"
    echo "✓ Backed up pg_hba.conf"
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

echo "✓ Updated pg_hba.conf"

# Reload PostgreSQL configuration
echo "Reloading PostgreSQL configuration..."
systemctl reload postgresql

echo ""
echo "=== Authentication Fixed ==="
echo "PostgreSQL now accepts password authentication for local connections."
echo ""
echo "Test connection with:"
echo "  psql -U articlestore_user -d articlestore -h localhost"
