# syntax=docker/dockerfile:1

# News API web service — multi-stage build on Docker Hardened Images (Python 3.14)
FROM dhi.io/python:3.14-debian13-dev AS build

ENV PYTHONDONTWRITEBYTECODE=1
ENV PYTHONUNBUFFERED=1
ENV PATH="/app/venv/bin:$PATH"

WORKDIR /app

# libpq + gcc for psycopg2/asyncpg source builds if wheels are missing on 3.14
RUN apt-get update && apt-get install -y --no-install-recommends \
    libpq-dev gcc \
    && rm -rf /var/lib/apt/lists/*

RUN python -m venv /app/venv
COPY requirements.txt .
RUN pip install --no-cache-dir --upgrade pip \
    && pip install --no-cache-dir -r requirements.txt

COPY app/ ./app/
COPY static/ ./static/
COPY migrations/ ./migrations/
COPY alembic.ini .

FROM dhi.io/python:3.14-debian13 AS runtime

ENV PYTHONDONTWRITEBYTECODE=1
ENV PYTHONUNBUFFERED=1
ENV PATH="/app/venv/bin:$PATH"

WORKDIR /app

COPY --from=build /app/venv /app/venv
COPY --from=build /app/app /app/app
COPY --from=build /app/static /app/static
COPY --from=build /app/migrations /app/migrations
COPY --from=build /app/alembic.ini /app/alembic.ini
COPY entrypoint.py /app/entrypoint.py

USER nonroot
ENTRYPOINT ["python", "/app/entrypoint.py"]
