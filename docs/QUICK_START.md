# Quick Start Guide

## Run with Docker (recommended)

From the project root:

1. **Configure:** Copy `.env.example` to `.env` and set `POSTGRES_PASSWORD` and `POSTGRES_USER`/`POSTGRES_DB` if desired. Set `WRITE_API_KEY` (required for create/update/delete). Example: `openssl rand -hex 32`.

2. **Build and start:**
   ```bash
   docker compose build
   docker compose up -d
   ```

3. **Verify:** Open http://127.0.0.1:8000/healthz (expect `{"status":"ok"}`) and http://127.0.0.1:8000/docs for the API.

4. **Test a write** (replace `YOUR_WRITE_API_KEY` with your key):
   ```bash
   curl -X POST http://localhost:8000/api/v1/articles/ \
     -H "Content-Type: application/json" \
     -H "Authorization: Bearer YOUR_WRITE_API_KEY" \
     -d '{"title":"Test Article","url":"https://example.com/test","publisheddate":"2025-11-02T10:00:00Z","content":"Test content"}'
   ```

## Alternative: run the app locally (against Docker Postgres)

If you prefer to run the API server on the host while Postgres runs in Docker:

1. Start only Postgres: from project root, `docker compose up -d postgres`.
2. Copy `.env.example` to `.env` and set `DATABASE_URL` to point at localhost (e.g. `postgresql+asyncpg://articlestore_user:StrongPass!23@127.0.0.1:5432/articlestore`). Expose Postgres in `docker-compose.yml` with `ports: ["127.0.0.1:5432:5432"]` under the postgres service.
3. From project root: create a venv, install deps (`pip install -r requirements.txt`), run `alembic upgrade head`, then `uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload`.

See [SETUP_INSTRUCTIONS.md](SETUP_INSTRUCTIONS.md) for more detail.

## Documentation

- [dockerinstructions.md](../dockerinstructions.md) — Full Docker deploy, backup/restore, troubleshooting
- [SETUP_INSTRUCTIONS.md](SETUP_INSTRUCTIONS.md) — Detailed setup (Docker and alternative)
- [README.md](../README.md) — Project overview
