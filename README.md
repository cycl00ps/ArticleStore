# News Article Store

REST API and web UI for storing, searching, and browsing news articles. Articles are identified by a SHA-1 hash of URL + published date. Built with FastAPI and PostgreSQL; can be run locally or with Docker.

## What it does

- **API** — Store and retrieve news articles. The primary key is a hash of URL + published date ([app/models.py](app/models.py)).
- **Search** — Full-text search on title and content (PostgreSQL), with query parsing (quoted phrases, multi-term AND), optional date range, case-sensitive option, and relevance ranking.
- **Web UI** — Browser UI at `/` for searching (query + date filters, case-sensitive, rank-by-relevance), pagination, and article detail view; dark mode toggle.
- **Auth** — Reads (GET) are public; create/update/delete require an API key (`WRITE_API_KEY`), sent as `Authorization: Bearer <key>` or `X-API-Key`.

## How to use it

Run the app, then open the root URL (e.g. `http://127.0.0.1:8000`) for the web UI or visit `/docs` for the API.

- **Web UI** — Open the root URL to search and browse articles. No auth needed for search or list.
- **API**
  - **Reads:** `GET /api/v1/articles/` (list), `GET /api/v1/articles/search?q=...` (search; optional `date_from`, `date_to`, `rank_by_relevance`, etc.), `GET /api/v1/articles/{hash_key}` (single article).
  - **Writes:** POST, PATCH, and DELETE require the write API key (see [dockerinstructions.md](dockerinstructions.md) or [.env.example](.env.example)).
  - **Interactive docs:** [Swagger UI](/docs) and [ReDoc](/redoc) for the full API reference.

## Getting started

**Recommended:** Run with Docker from the project root:

1. Copy `.env.example` to `.env` and set `POSTGRES_*` and `WRITE_API_KEY`.
2. Run `docker compose build && docker compose up -d`.
3. Open `http://127.0.0.1:8000` for the web UI or `/docs` for the API.

For non-Docker setup and troubleshooting, see [docs/](docs/) and the scripts in [scripts/](scripts/).

## Deployment

Deployment with Docker Compose is documented in **[dockerinstructions.md](dockerinstructions.md)**. See that file for prerequisites, verification, and production notes.

## Scripts and docs

- **scripts/** — Shell scripts for backup (`backup_db.sh`), editing articles by hash (`edit_article.sh`), API tests (`test_api.sh`, `test_search_api.sh`, `test_update_api.sh`), and optional bare-metal setup (`full_setup.sh`, `complete_setup.sh`, `setup_postgresql.sh`, `fix_postgresql_auth.sh`). Run from project root; scripts that perform writes require `WRITE_API_KEY` in `.env` or the environment.
- **docs/** — Extended guides: [API_DOCUMENTATION.md](docs/API_DOCUMENTATION.md), [DEPLOYMENT.md](docs/DEPLOYMENT.md), [QUICK_START.md](docs/QUICK_START.md), [SETUP_INSTRUCTIONS.md](docs/SETUP_INSTRUCTIONS.md), [START_SERVER.md](docs/START_SERVER.md), plus [FIX_AUTHENTICATION.md](docs/FIX_AUTHENTICATION.md) and [FIX_POSTGRESQL.md](docs/FIX_POSTGRESQL.md) for troubleshooting.

## Configuration

Copy [.env.example](.env.example) to `.env` and set `POSTGRES_*` and `WRITE_API_KEY`. See [dockerinstructions.md](dockerinstructions.md) and [.env.example](.env.example) for details.

## Health

`GET /healthz` returns `{"status":"ok"}` when the service is up.
