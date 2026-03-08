# How to Start and Test the API

## With Docker (recommended)

From the project root:

```bash
docker compose up -d
```

The API is available at http://127.0.0.1:8000. To stop:

```bash
docker compose down
```

To restart after changes:

```bash
docker compose up -d --build
```

See [dockerinstructions.md](../dockerinstructions.md) for full Docker usage, backup/restore, and verification.

## Without Docker (local uvicorn)

If you are running PostgreSQL separately (e.g. system install or Docker Postgres only), from the project root:

### Development (auto-reload)

```bash
source .venv/bin/activate
uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```

### Production (multiple workers)

```bash
source .venv/bin/activate
uvicorn app.main:app --host 0.0.0.0 --port 8000 --workers 4
```

Stop with `Ctrl+C`. To run in the background: `nohup uvicorn app.main:app --host 0.0.0.0 --port 8000 > server.log 2>&1 &` and stop with `pkill -f "uvicorn app.main:app"`.

## Access points

- **Web UI:** http://localhost:8000/
- **Swagger UI:** http://localhost:8000/docs
- **ReDoc:** http://localhost:8000/redoc
- **Health:** http://localhost:8000/healthz

## Quick test

1. **Health:** `curl http://localhost:8000/healthz`
2. **Create article** (replace `YOUR_WRITE_API_KEY`):  
   `curl -X POST http://localhost:8000/api/v1/articles/ -H "Content-Type: application/json" -H "Authorization: Bearer YOUR_WRITE_API_KEY" -d '{"title":"Test","url":"https://example.com/test","publisheddate":"2025-11-02T10:00:00Z","content":"Test"}'`
3. **List:** `curl "http://localhost:8000/api/v1/articles?limit=10"`

## Automated test script

From the project root (with the server running and `WRITE_API_KEY` set in `.env`):

```bash
./scripts/test_api.sh
```

This exercises health, create, get, list, search, and delete. See [scripts/README.md](../scripts/README.md).

## Production (without Docker)

For production deployment without Docker, use a process manager (e.g. systemd) to run uvicorn. Configure it to use your `.env` and the same `DATABASE_URL` / `WRITE_API_KEY`. See [DEPLOYMENT.md](DEPLOYMENT.md) and [dockerinstructions.md](../dockerinstructions.md) for production notes (proxy, HTTPS, secrets).
