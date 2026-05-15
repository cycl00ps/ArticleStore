#!/usr/bin/env python3
"""Container entrypoint: wait for DB, run migrations, start uvicorn."""

import os
import subprocess
import sys
import time


def main() -> None:
    while True:
        result = subprocess.run(
            ["alembic", "upgrade", "head"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        if result.returncode == 0:
            break
        print("Waiting for database...", flush=True)
        time.sleep(2)

    os.execvp(
        "uvicorn",
        [
            "uvicorn",
            "app.main:app",
            "--host",
            "0.0.0.0",
            "--port",
            "8000",
            "--forwarded-allow-ips",
            "*",
        ],
    )


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"entrypoint failed: {exc}", file=sys.stderr, flush=True)
        sys.exit(1)
