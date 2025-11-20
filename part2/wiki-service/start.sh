#!/usr/bin/env bash
set -e

# Run the FastAPI app. Entry point is app/main.py -> app: "app"
exec uvicorn app.main:app --host 0.0.0.0 --port "${PORT:-8000}"
