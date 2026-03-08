# Fix PostgreSQL Authentication Error

This applies to **system** PostgreSQL (bare-metal install). For Docker, use the backup/restore and deployment steps in [dockerinstructions.md](../dockerinstructions.md).

## Problem
Alembic migrations fail with: `FATAL: Ident authentication failed for user "articlestore_user"`

This happens because PostgreSQL is configured to use "ident" authentication (matching system users) instead of password authentication.

## Solution

Run the authentication fix script from the project root:

```bash
sudo bash scripts/fix_postgresql_auth.sh
```

This script will:
1. Backup the current `pg_hba.conf` file
2. Update it to use `md5` (password) authentication for local connections
3. Reload PostgreSQL configuration

## Manual Fix (Alternative)

If you prefer to fix it manually:

### Step 1: Edit pg_hba.conf
```bash
sudo nano /var/lib/pgsql/data/pg_hba.conf
```

### Step 2: Find these lines and change `ident` to `md5`:
```
# Change from:
local   all             all                                     ident
host    all             all             127.0.0.1/32            ident
host    all             all             ::1/128                 ident

# To:
local   all             all                                     md5
host    all             all             127.0.0.1/32            md5
host    all             all             ::1/128                 md5
```

### Step 3: Reload PostgreSQL
```bash
sudo systemctl reload postgresql
```

## Verify Fix

Test the connection:
```bash
psql -U articlestore_user -d articlestore -h localhost
# Enter password: StrongPass!23
```

If it connects successfully, you're good to go!

## Continue Setup

After fixing authentication, from the project root run migrations:
```bash
source .venv/bin/activate
alembic upgrade head
```

Then start the server:
```bash
uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```
