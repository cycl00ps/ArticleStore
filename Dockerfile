# News API web service
# Using python:3.12-slim (dhi.io/python:3 is 3.14; key deps lack wheels for 3.14)
FROM python:3.12-slim

WORKDIR /app

# PostgreSQL client libs for psycopg2-binary
RUN apt-get update && apt-get install -y --no-install-recommends \
    libpq-dev gcc \
    && rm -rf /var/lib/apt/lists/*

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY app/ ./app/
COPY static/ ./static/
COPY migrations/ ./migrations/
COPY alembic.ini .
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

ENTRYPOINT ["/entrypoint.sh"]
