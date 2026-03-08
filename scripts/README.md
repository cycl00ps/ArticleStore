# Scripts

Run these from the **project root** (parent of `scripts/`). Scripts resolve the project root automatically for `.env` and `docker compose`.

| Script | Purpose |
|--------|--------|
| `backup_db.sh [output_dir]` | Backup PostgreSQL from the Docker Postgres container. Uses `.env` for DB name/user. |
| `restore_db.sh <backup_file> [--drop-db]` | Restore a backup (from `backup_db.sh`) into the Docker Postgres DB. Use `--drop-db` to replace the current database with the backup. |
| `edit_article.sh <hash_key> <title\|content>` | Edit an article's title or content via the API (PATCH). Requires `WRITE_API_KEY` in `.env` or environment. Needs `jq`. |
| `test_api.sh` | Full API test suite (CRUD, search, errors). Requires `WRITE_API_KEY` for write tests. |
| `test_search_api.sh` | Search API tests (query parsing, ranking, match info). Requires `WRITE_API_KEY` for create/cleanup. |
| `test_update_api.sh` | PATCH/update API tests. Requires `WRITE_API_KEY`. |
| `full_setup.sh` | **Optional.** All-in-one bare-metal setup (run as root): install Postgres, create DB/user, create `.venv`, run migrations. Docker is the recommended path. |
| `complete_setup.sh` | **Optional.** Run after Postgres is running: create DB/user, run migrations. For non-Docker installs. |
| `setup_postgresql.sh` | **Optional.** Install and initialize PostgreSQL (AlmaLinux/RHEL). |
| `fix_postgresql_auth.sh` | **Optional.** Switch local Postgres auth to password (md5) for `pg_hba.conf`. |

Ensure `WRITE_API_KEY` is set in the project `.env` (or environment) when using write operations or the test scripts.
