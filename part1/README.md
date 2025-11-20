# Bespoke Labs Assignment - Part 1

Productionize the given FastAPI "Wikipedia-like" API using:

- Docker (for the application)
- PostgreSQL (instead of SQLite)
- Prometheus (scraping `/metrics`)
- Grafana (dashboard for metric rates)
- Kubernetes + Helm
- Traefik as the Ingress controller

The goal is to expose:

- `/users/*` → FastAPI service
- `/posts/*` → FastAPI service
- `/grafana/d/creation-dashboard-678/creation` → Grafana dashboard

---

## 1. Repository Layout (Part 1)

This zip is expected to have the following structure:

```text
/                           # zip root
├─ wiki-service/            # FastAPI service container
│  ├─ Dockerfile
│  ├─ requirements.txt
│  ├─ start.sh
│  └─ app/
│     ├─ main.py
│     ├─ database.py
│     ├─ models.py
│     ├─ schemas.py
│     ├─ metrics.py
│     └─ __init__.py
└─ wiki-chart/              # Helm chart for app + Postgres + Prometheus + Grafana
   ├─ Chart.yaml
   ├─ values.yaml
   └─ templates/
      ├─ fastapi-deployment.yaml
      ├─ postgres-statefulset.yaml
      ├─ prometheus-configmap.yaml
      ├─ prometheus-deployment.yaml
      ├─ grafana-datasource-configmap.yaml
      ├─ grafana-dashboard-configmap.yaml
      ├─ grafana-dashboard-provider-configmap.yaml
      ├─ grafana-deployment.yaml
      └─ ingress.yaml
```

## 2. Code Changes from the Original Assignment

### 2.1 Database: SQLite → PostgreSQL (configurable)

**File:** `wiki-service/app/database.py`

Main changes:

- Added `import os`
- Switched to using an environment variable `DATABASE_URL`, with a fallback to SQLite for local dev

```python
import os
from sqlalchemy.ext.asyncio import create_async_engine, AsyncSession, async_sessionmaker
from sqlalchemy.orm import DeclarativeBase

DATABASE_URL = os.getenv("DATABASE_URL", "sqlite+aiosqlite:///./app.db")

engine = create_async_engine(
    DATABASE_URL,
    echo=True,
    future=True,
)

AsyncSessionLocal = async_sessionmaker(
    engine,
    expire_on_commit=False,
)

class Base(DeclarativeBase):
    pass

async def get_db() -> AsyncSession:
    async with AsyncSessionLocal() as session:
        try:
            yield session
        finally:
            await session.close()
```

- **Local:** uses SQLite by default
- **Kubernetes:** `DATABASE_URL` is injected by the Deployment to point at PostgreSQL via asyncpg

### 2.2 FastAPI Dockerfile

**File:** `wiki-service/Dockerfile`

- Multi-stage build to keep runtime image small
- Installs Python dependencies, including asyncpg
- Exposes the app on port 8000
- Uses `start.sh` to launch uvicorn (`app.main:app`)

### 2.3 Helm Chart Highlights

**FastAPI Deployment (`fastapi-deployment.yaml`)**
- Image name controlled by `fastapi.image_name` (default `wiki-service:latest`)
- Sets `DATABASE_URL` env variable to PostgreSQL connection string

**PostgreSQL (`postgres-statefulset.yaml`)**
- StatefulSet with 5Gi PVC
- Credentials & DB name from `values.yaml`

**Prometheus**
- ConfigMap `wiki-prometheus-config` with `prometheus.yml`
- Scrapes `wiki-fastapi:8000/metrics` for:
  - `users_created_total`
  - `posts_created_total`

**Grafana**
- Data source ConfigMap pointing to Prometheus
- Dashboard JSON in `grafana-dashboard-configmap.yaml`:
  - UID: `creation-dashboard-678`
  - Title: `creation`
  - Single panel with:
    - `rate(users_created_total[5m])`
    - `rate(posts_created_total[5m])`
- Dashboard provider ConfigMap in `grafana-dashboard-provider-configmap.yaml` to load dashboards from `/var/lib/grafana/dashboards`
- `grafana-deployment.yaml` mounts:
  - Datasource config
  - Dashboard provider config
  - Dashboard JSON

**Ingress (`ingress.yaml`)**
- Uses Traefik via `ingressClassName: traefik`
- Routes:
  - `/users` and `/posts` → `wiki-fastapi` service
  - `/grafana` → `wiki-grafana` service

Resources are configured so total requests/limits stay within approximately 2 CPUs and 4 GiB RAM.

## 3. Prerequisites

- Docker
- kubectl
- Helm 3
- A Kubernetes cluster with **Traefik** as ingress (e.g., k3d/k3s default)

## 4. Build & Deploy Instructions

From the part1 root directory.

### 4.1 Build wiki-service image

```bash
cd wiki-service
docker build -t wiki-service:latest .
cd ..
```

If your cluster does not share the Docker daemon, push the image to a registry or load it into the cluster as appropriate.

### 4.2 Install the Helm chart

```bash
helm upgrade --install wiki ./wiki-chart
```

### 4.3 Verify resources

```bash
kubectl get pods
kubectl get svc
kubectl get ingress
```

You should see pods for:
- `wiki-fastapi`
- `wiki-postgres`
- `wiki-prometheus`
- `wiki-grafana`

And an ingress named `wiki-ingress` with class `traefik`.

## 5. Testing the Deployment

### 5.1 Using port-forward (easiest for API & metrics)

```bash
kubectl port-forward svc/wiki-fastapi 8000:8000
```

In another terminal:

**Create a user and a post:**

```bash
curl -X POST http://localhost:8000/users \
  -H "Content-Type: application/json" \
  -d '{"name": "alice"}'

curl -X POST http://localhost:8000/posts \
  -H "Content-Type: application/json" \
  -d '{"user_id": 1, "content": "hello world"}'
```

**Open Swagger UI in a browser:**
- http://localhost:8000/docs

**Check metrics:**

```bash
curl http://localhost:8000/metrics | grep '_created_total'
```

You should see `users_created_total` and `posts_created_total` counters.

### 5.2 Access via Traefik ingress

Assuming Traefik routes `wiki-ingress` on http://localhost:

**API:**
- POST http://localhost/users
- POST http://localhost/posts

**Grafana dashboard:**
- http://localhost/grafana/d/creation-dashboard-678/creation

**Login credentials:**
- user: `admin`
- password: `admin`

You should see the **"Users & Posts creation rate"** dashboard panel.

## 6. Cleanup

```bash
helm uninstall wiki
kubectl delete pvc data-wiki-postgres-0  # if present
```