# Docker Instructions (Docker Compose)

This guide describes how to deploy the News Article Store API using Docker Compose with the specified images, from cloning the repo to a running stack. The web interface is bound to **localhost only** so you can put a web proxy in front of it later.

**Quick deploy (Docker installed):** clone the repo → pull images → copy `.env.example` to `.env` and set `POSTGRES_*` and `WRITE_API_KEY` (for write operations) → `docker compose build && docker compose up -d` → open `http://127.0.0.1:8000`.

## Prerequisites

- **Docker** and **Docker Compose** installed. Compose must support `depends_on` with `condition: service_healthy` (Compose v2.1+ or Compose file format 3.x with healthchecks).
- **Git** to clone the repository.
- Access to pull images from `dhi.io`. If the registry requires authentication, run `docker login dhi.io` before pulling.

## 1. Clone the repository

Clone the repo and go into the project directory:

```bash
git clone https://github.com/cycl00ps/ArticleStore.git
cd ArticleStore
```

Use your actual clone URL if different (e.g. SSH or another host).

## 2. Pull the images

Pull the hardened base images (Postgres plus both Python stages used by the web build):

```bash
docker pull dhi.io/postgres:18-alpine3.22-dev
docker pull dhi.io/python:3.14-debian13-dev
docker pull dhi.io/python:3.14-debian13
```

The **web** service is a multi-stage build on Docker Hardened Images (see `Dockerfile`): `3.14-debian13-dev` for `pip install`, `3.14-debian13` for the runtime. Do not use the floating tag `dhi.io/python:3` in production — it tracks the latest 3.x release. FIPS tags need separate registry access; use non-FIPS tags if FIPS pulls fail.

## 3. Configuration

Credentials and data location are controlled by environment variables. `docker-compose.yml` uses:

- `POSTGRES_USER` (default: `articlestore_user`)
- `POSTGRES_PASSWORD` (default: `StrongPass!23`)
- `POSTGRES_DB` (default: `articlestore`)
- Postgres data is stored in a Docker named volume `articlestore_postgres_data` by default, so it persists across `docker compose down` / `up`. To use a host path instead, add a bind mount in `docker-compose.yml` (e.g. `${POSTGRES_DATA_PATH:-./data/postgres}:/var/lib/postgresql/18/data`) and ensure that directory is owned by `70:70` (postgres user in the image) before first start.
- `WRITE_API_KEY` — required for write operations (POST, PATCH, DELETE). Use a long random secret (e.g. 32+ chars). Not set by default; if missing, write requests return 500 until configured.

**Using a `.env` file:** Copy `.env.example` to `.env` in the project root and set values. Compose will use them; the web service's `DATABASE_URL` is built from these variables (do not set `DATABASE_URL` in `.env` for Docker — Compose sets it with host `postgres`). Do not commit `.env` if it contains real secrets.

**Production:** Set `POSTGRES_PASSWORD` (and optionally `POSTGRES_USER` / `POSTGRES_DB`) in `.env` to override the defaults. Set `WRITE_API_KEY` to a long random value and use HTTPS so the key is never sent in clear text.

**Write operations (POST, PATCH, DELETE)** require an API key. Set `WRITE_API_KEY` in the server environment (e.g. in `.env` for Docker). Clients must send it as `Authorization: Bearer <key>` or `X-API-Key: <key>`. Reads (GET) do not require auth. To generate a key: `openssl rand -hex 32` or `python3 -c "import secrets; print(secrets.token_hex(32))"`.

## 4. Build and run

From the project root (the directory you cloned into, e.g. `ArticleStore`):

```bash
docker compose build
docker compose up -d
```

To watch the web service logs (migrations and uvicorn startup):

```bash
docker compose logs -f web
```

Press Ctrl+C to stop following logs; the containers keep running.

## 5. Verification

- **Health check:**  
  `curl -s http://127.0.0.1:8000/healthz`  
  Expected: `{"status":"ok"}`

- **Reads (no auth):**  
  `curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:8000/api/v1/articles/`  
  Expected: `200`

- **Write without key (should fail):**  
  `curl -s -o /dev/null -w "%{http_code}" -X POST http://127.0.0.1:8000/api/v1/articles/ -H "Content-Type: application/json" -d '{"title":"x","url":"https://example.com/x","publisheddate":"2025-02-01T12:00:00Z","content":"x"}'`  
  Expected: `401`

- **Write with key (replace `YOUR_KEY` with your `WRITE_API_KEY`):**  
  `curl -s -o /dev/null -w "%{http_code}" -X POST http://127.0.0.1:8000/api/v1/articles/ -H "Content-Type: application/json" -H "Authorization: Bearer YOUR_KEY" -d '{"title":"x","url":"https://example.com/x","publisheddate":"2025-02-01T12:00:00Z","content":"x"}'`  
  Expected: `201`

- **Web UI:**  
  Open in a browser on the same host:
  - `http://127.0.0.1:8000` — main UI  
  - `http://127.0.0.1:8000/docs` — OpenAPI/Swagger  
  - `http://127.0.0.1:8000/redoc` — ReDoc  

The app is bound to **127.0.0.1:8000** on the host, so it is not reachable from other machines. Use `127.0.0.1` or `localhost` from the host.

## 6. Stopping and data

- **Stop containers (keep data):**  
  `docker compose down`

- **Stop and remove the Postgres data (deletes all DB data):**  
  `docker compose down -v` (the `-v` flag removes the named volume). Use only when you intend to wipe the database.

- **Data location:**  
  The database is stored in a Docker named volume `articlestore_postgres_data` by default (persists across `down`/`up`). To back up or inspect data, use `pg_dump`/`psql` from the container (see section 7), or `docker volume inspect articlestore_postgres_data` to see the volume path on the host.

## 7. Backup and restore

The database runs inside the Postgres container. The **recommended** way is to use the project scripts (they read `.env` and use `docker compose`; the stack must be running).

**Recommended: use the project scripts (from project root)**

- **Backup:**  
  `./scripts/backup_db.sh [output_dir]`  
  Writes `backup_YYYYMMDD_HHMMSS.sql` to the current directory (or `output_dir` if given). Uses `POSTGRES_USER` and `POSTGRES_DB` from `.env` (defaults `articlestore_user`, `articlestore`).

- **Restore:**  
  `./scripts/restore_db.sh <backup_file> [--drop-db]`  
  Restores the given `.sql` file into the database. Use `--drop-db` to drop and recreate the database before restore, so the current DB is fully replaced by the backup. Without `--drop-db`, the SQL is applied on top of existing data (may conflict if objects already exist).

Example:

```bash
./scripts/backup_db.sh
# ... later, to replace the DB with that backup:
./scripts/restore_db.sh backup_20250203_120000.sql --drop-db
```

**Alternatively: raw docker commands**

From the project root, with the stack running:

- **Backup:**  
  `docker compose exec -T postgres pg_dump -U articlestore_user articlestore > backup_$(date +%Y%m%d_%H%M%S).sql`  
  (Replace `articlestore_user` / `articlestore` if you set different `POSTGRES_USER` / `POSTGRES_DB` in `.env`.)

- **Restore:**  
  `cat backup_20250203_120000.sql | docker compose exec -T postgres psql -U articlestore_user articlestore`  
  Use your backup filename. To replace the database first, use `./scripts/restore_db.sh backup_20250203_120000.sql --drop-db` or stop the stack, run `docker compose down -v`, then `docker compose up -d`, then the restore command above.

## 8. Putting a web proxy in front

The app listens only on the host's loopback (`127.0.0.1:8000`). Your proxy (nginx, Caddy, Traefik, etc.) should run on the same host and use:

- **Upstream URL:** `http://127.0.0.1:8000`

The app trusts forwarded headers (`X-Forwarded-Proto`, `X-Forwarded-Host`), so redirects use the client's scheme and host (e.g. HTTPS). No extra proxy config is needed for redirects.

No change to this Compose setup is required. **Production:** Terminate HTTPS at the proxy so clients never send `WRITE_API_KEY` in clear text. Optionally, restrict the app's CORS/origin settings to the proxy's public hostname (see `app/main.py` CORS middleware).

## 9. Exposing PostgreSQL for debugging (optional)

By default, Postgres is not published to the host. To connect from the host (e.g. with `psql`), add under the `postgres` service in `docker-compose.yml`:

```yaml
ports:
  - "127.0.0.1:5432:5432"
```

Then connect with:

```bash
psql -h 127.0.0.1 -U articlestore_user -d articlestore
```

## 10. Troubleshooting

- **Migrations fail:**  
  Check `docker compose logs web`. Ensure `DATABASE_URL` in the web service uses hostname `postgres` (the service name) and the same password as the `postgres` service. If the DB is not ready yet, the entrypoint retries; wait a bit and check logs again.

- **Cannot access the UI:**  
  Use `http://127.0.0.1:8000` (or `http://localhost:8000`) from the same host. The port is not bound to `0.0.0.0`, so other hosts cannot reach it.

- **Write requests return 401 "Invalid or missing API key":**  
  Set `WRITE_API_KEY` in `.env` (and ensure the web container was restarted or recreated so it picks up the value). Send the key in the request as `Authorization: Bearer <key>` or `X-API-Key: <key>`.

- **Write requests return 500 "Server configuration error: WRITE_API_KEY is not set":**  
  The server has no API key configured. Add `WRITE_API_KEY` to `.env` and run `docker compose up -d` (or restart the web service) so the container gets the variable.

- **Postgres not ready / healthcheck failing:**  
  Check `docker compose logs postgres`. If the hardened image uses a different path or command for `pg_isready`, adjust the `healthcheck` under the `postgres` service in `docker-compose.yml` (e.g. `pg_isready -U articlestore_user -d articlestore`).

- **Python image / pip install issues:**  
  The build stage installs into a venv on `dhi.io/python:3.14-debian13-dev`. If `pip install` fails on crypto-linked wheels, use `--no-binary` for those packages (see [DHI Python guides](https://hub.docker.com/hardened-images/catalog/dhi/python/guides)). As a fallback, change Dockerfile tags to `3.12-debian13-dev` / `3.12-debian13`.
