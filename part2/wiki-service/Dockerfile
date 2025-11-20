# wiki-service/Dockerfile
# Multi-stage build for a small runtime image

FROM python:3.11-slim AS builder

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    libpq-dev \
  && rm -rf /var/lib/apt/lists/*

COPY requirements.txt .
RUN pip install --upgrade pip \
 && pip wheel --no-cache-dir --no-deps -r requirements.txt -w /wheels


FROM python:3.11-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app

RUN apt-get update && apt-get install -y --no-install-recommends \
    curl \
  && rm -rf /var/lib/apt/lists/*

COPY --from=builder /wheels /wheels
RUN pip install --no-cache-dir /wheels/* && rm -rf /wheels

# Copy the FastAPI application code (app/ folder)
COPY app ./app
COPY start.sh /start.sh

RUN chmod +x /start.sh

# Default DB URL will be overwritten by Kubernetes
ENV PORT=8000 \
    DATABASE_URL=postgresql+asyncpg://wiki_user:wiki_password@wiki-postgres:5432/wiki_db

EXPOSE 8000

CMD ["/start.sh"]
