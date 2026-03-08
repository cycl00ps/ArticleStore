# Fix PostgreSQL Service Issue

This applies to **system** PostgreSQL (bare-metal install). For Docker, see [dockerinstructions.md](../dockerinstructions.md) and the backup/restore scripts (`scripts/backup_db.sh`, `scripts/restore_db.sh`).

## Problem
PostgreSQL service fails to start because the database cluster hasn't been initialized.

## Solution

Run these commands in order:

### Step 1: Initialize the Database Cluster
```bash
sudo /usr/bin/postgresql-setup --initdb
```

### Step 2: Start PostgreSQL Service
```bash
sudo systemctl start postgresql
sudo systemctl enable postgresql
```

### Step 3: Verify Service is Running
```bash
sudo systemctl status postgresql
```

You should see "Active: active (running)".

### Step 4: Create Database and User
```bash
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
```

### Step 5: Run Migrations

From the project root:
```bash
source .venv/bin/activate
alembic upgrade head
```

### Step 6: Start the API Server
```bash
uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```

## Quick One-Liner (All Steps Combined)

If you want to run everything at once:

```bash
sudo /usr/bin/postgresql-setup --initdb && \
sudo systemctl start postgresql && \
sudo systemctl enable postgresql && \
sudo -u postgres psql -c "CREATE DATABASE articlestore;" && \
sudo -u postgres psql -c "CREATE USER articlestore_user WITH PASSWORD 'StrongPass!23';" && \
sudo -u postgres psql -c "GRANT ALL PRIVILEGES ON DATABASE articlestore TO articlestore_user;" && \
sudo -u postgres psql -d articlestore -c "GRANT ALL ON SCHEMA public TO articlestore_user;" && \
sudo -u postgres psql -d articlestore -c "ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO articlestore_user;" && \
sudo -u postgres psql -d articlestore -c "ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO articlestore_user;" && \
cd /path/to/project && \
source .venv/bin/activate && \
alembic upgrade head && \
echo "Setup complete! Start server with: uvicorn app.main:app --reload"
```

## Troubleshooting

### If initialization fails:
- Check if `/var/lib/pgsql/data` exists and is empty
- Check PostgreSQL version: `rpm -qa | grep postgresql`
- Check logs: `sudo journalctl -u postgresql -n 50`

### If database creation fails:
- Verify PostgreSQL is running: `sudo systemctl status postgresql`
- Check if database already exists: `sudo -u postgres psql -l | grep articlestore`
- If it exists, drop it first: `sudo -u postgres psql -c "DROP DATABASE articlestore;"`

### If migrations fail:
- Verify database connection: `psql -U articlestore_user -d articlestore -h localhost -c "SELECT 1;"`
- Check DATABASE_URL in `.env` file
- Run migrations with verbose output: `alembic upgrade head --sql`
