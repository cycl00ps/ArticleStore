# Deployment Instructions (Docker Compose)

This guide describes how to deploy the News Article Store API using Docker Compose with the specified hardened images. The web interface is bound to **localhost only** so you can put a web proxy in front of it later.

## Prerequisites

- **Docker** and **Docker Compose** installed. Compose must support `depends_on` with `condition: service_healthy` (Compose v2.1+ or Compose file format 3.x with healthchecks).
- Access to pull images from `dhi.io`. If the registry requires authentication, run `docker login dhi.io` before pulling.

## 1. Pull the hardened images

Pull the two base images so they are cached for the build and run:

```bash
docker pull dhi.io/postgres:18-alpine3.22-dev
docker pull dhi.io/python:3.14-debian13-dev
docker pull dhi.io/python:3.14-debian13
```

The **web** service uses a multi-stage build (see `Dockerfile`): dependencies are installed on `3.14-debian13-dev`, then the app runs on the minimal `3.14-debian13` runtime image. Pulling both Python images here ensures base layers are cached before `docker compose build`.

FIPS variants (`3.14-fips-debian13-dev` / `3.14-fips-debian13`) require separate DHI entitlement; if pulls return 401 or not found, use the non-FIPS tags above (current `Dockerfile` default).

## 2. Configuration

Credentials are controlled by environment variables. `docker-compose.yml` uses:

- `POSTGRES_USER` (default: `articlestore_user`)
- `POSTGRES_PASSWORD` (default: `StrongPass!23`)
- `POSTGRES_DB` (default: `articlestore`)

**Using a `.env` file:** Copy `.env.example` to `.env` in the project root and set values. Compose will use them; the web service's `DATABASE_URL` is built from these variables. Do not commit `.env` if it contains real secrets.

**Production:** Set `POSTGRES_PASSWORD` (and optionally `POSTGRES_USER` / `POSTGRES_DB`) in `.env` to override the defaults.

## 3. Build and run

From the project root:

```bash
cd /path/to/ArticleStore
docker compose build
docker compose up -d
```

To watch the web service logs (migrations and uvicorn startup):

```bash
docker compose logs -f web
```

Press Ctrl+C to stop following logs; the containers keep running.

## 4. Verification

- **Health check:**  
  `curl -s http://127.0.0.1:8000/healthz`  
  Expected: `{"status":"ok"}`

- **Web UI:**  
  Open in a browser on the same host:
  - `http://127.0.0.1:8000` — main UI  
  - `http://127.0.0.1:8000/docs` — OpenAPI/Swagger  
  - `http://127.0.0.1:8000/redoc` — ReDoc  

The app is bound to **127.0.0.1:8000** on the host, so it is not reachable from other machines. Use `127.0.0.1` or `localhost` from the host.

## 5. Stopping and data

- **Stop containers (keep data):**  
  `docker compose down`

- **Stop and remove the Postgres volume (deletes all DB data):**  
  `docker compose down -v`  
  Use only when you intend to wipe the database.

- **Volume location:**  
  Docker stores the `postgres_data` volume in its data directory (e.g. under `/var/lib/docker/volumes/` on Linux). Use `docker volume inspect articlestore_postgres_data` (or the project-prefixed name Compose created) to see the path.

- **Backup and restore:**  
  From the project root (with the stack running), use `./scripts/backup_db.sh [output_dir]` to create a SQL backup and `./scripts/restore_db.sh <backup_file> [--drop-db]` to restore. Use `--drop-db` to replace the current database with the backup. Full details and alternative raw `docker compose exec` commands are in [dockerinstructions.md](../dockerinstructions.md) section 7.

## 6. Putting a web proxy in front

The app listens only on the host’s loopback (`127.0.0.1:8000`). Your proxy (nginx, Caddy, Traefik, etc.) should run on the same host and use:

- **Upstream URL:** `http://127.0.0.1:8000`

No change to this Compose setup is required. Optionally, restrict the app’s CORS/origin settings to the proxy’s public hostname (see `app/main.py` CORS middleware).

## 7. Exposing PostgreSQL for debugging (optional)

By default, Postgres is not published to the host. To connect from the host (e.g. with `psql`), add under the `postgres` service in `docker-compose.yml`:

```yaml
ports:
  - "127.0.0.1:5432:5432"
```

Then connect with:

```bash
psql -h 127.0.0.1 -U articlestore_user -d articlestore
```

## 8. Troubleshooting

- **Migrations fail:**  
  Check `docker compose logs web`. Ensure `DATABASE_URL` in the web service uses hostname `postgres` (the service name) and the same password as the `postgres` service. If the DB is not ready yet, the entrypoint retries; wait a bit and check logs again.

- **Cannot access the UI:**  
  Use `http://127.0.0.1:8000` (or `http://localhost:8000`) from the same host. The port is not bound to `0.0.0.0`, so other hosts cannot reach it.

- **Postgres not ready / healthcheck failing:**  
  Check `docker compose logs postgres`. If the hardened image uses a different path or command for `pg_isready`, adjust the `healthcheck` under the `postgres` service in `docker-compose.yml` (e.g. `pg_isready -U articlestore_user -d articlestore`).

- **Python image / pip install issues:**  
  The build stage uses a venv inside `dhi.io/python:3.14-debian13-dev`. If `pip install` fails on packages with OpenSSL bindings (e.g. `cryptography`, `asyncpg`), rebuild them from source per the [DHI Python migration guide](https://hub.docker.com/hardened-images/catalog/dhi/python/guides) (e.g. `pip install --no-binary cryptography cryptography`). If 3.14 wheels are unavailable for multiple deps, switch the Dockerfile tags to `3.12-debian13-dev` / `3.12-debian13` (same layout).
