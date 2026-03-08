# Setup Instructions

## Recommended: Docker (full stack)

From the project root:

1. Copy `.env.example` to `.env`. Set `POSTGRES_PASSWORD` (and optionally `POSTGRES_USER`, `POSTGRES_DB`). Set `WRITE_API_KEY` (e.g. `openssl rand -hex 32`).
2. Run:
   ```bash
   docker compose build
   docker compose up -d
   ```
3. The web app and Postgres run in containers. Migrations run automatically on startup. Open http://127.0.0.1:8000 and http://127.0.0.1:8000/docs.

See [dockerinstructions.md](../dockerinstructions.md) for verification, backup/restore, and troubleshooting.

## Alternative: system PostgreSQL and local app

If you want to run PostgreSQL on the host and the API server locally:

### 1. Install and set up PostgreSQL

From the project root:

```bash
sudo bash scripts/setup_postgresql.sh
```

This installs PostgreSQL, initializes the database, creates the `articlestore` database and `articlestore_user` user, and starts the service. Or follow [FIX_POSTGRESQL.md](FIX_POSTGRESQL.md) for manual steps.

### 2. After PostgreSQL is running

From the project root:

```bash
source .venv/bin/activate
alembic upgrade head
uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```

Ensure `.env` contains `DATABASE_URL` (e.g. `postgresql+asyncpg://articlestore_user:YourPassword@localhost/articlestore`) and `WRITE_API_KEY` for write operations.

### 3. Verify

- **PostgreSQL:** `sudo systemctl status postgresql` or `docker ps` if using Docker for Postgres only.
- **API:** http://localhost:8000/docs, http://localhost:8000/healthz.
- **Test with curl:** Include `Authorization: Bearer YOUR_WRITE_API_KEY` (or `X-API-Key: YOUR_WRITE_API_KEY`) for POST/PATCH/DELETE. See [API_DOCUMENTATION.md](API_DOCUMENTATION.md).

## Troubleshooting

- **Connection errors:** Check PostgreSQL is running; ensure `DATABASE_URL` in `.env` matches your setup. For Docker, see [dockerinstructions.md](../dockerinstructions.md).
- **Migrations:** Run `alembic upgrade head` from the project root with the correct `DATABASE_URL`. If you see "Ident authentication failed", see [FIX_AUTHENTICATION.md](FIX_AUTHENTICATION.md) (system Postgres only).
- **Port 8000 in use:** Stop the process using the port or run uvicorn on another port (e.g. `--port 8001`).
