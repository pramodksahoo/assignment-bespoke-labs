# Bespoke Labs Assignment - Part 2

Run the entire stack from Part 1 (FastAPI + PostgreSQL + Prometheus + Grafana + Traefik ingress) **inside a single Docker container**, using:

- Docker-in-Docker (DinD)
- k3d (k3s inside the container)
- Helm (to install the same `wiki-chart`)

From the host's perspective, you:

1. Build **one Docker image**
2. Run **one container**
3. Access the stack via:
   - `http://localhost:8080/users`
   - `http://localhost:8080/posts`
   - `http://localhost:8080/grafana/d/creation-dashboard-678/creation`

---

## 1. Repository Layout (Part 2)

This zip is expected to have the following structure:

```text
/                           # zip root
├─ wiki-service/            # same FastAPI service as Part 1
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
├─ wiki-chart/              # same Helm chart as Part 1 (Traefik, Grafana dashboard, etc.)
│  ├─ Chart.yaml
│  ├─ values.yaml
│  └─ templates/
│     ├─ fastapi-deployment.yaml
│     ├─ postgres-statefulset.yaml
│     ├─ prometheus-configmap.yaml
│     ├─ prometheus-deployment.yaml
│     ├─ grafana-datasource-configmap.yaml
│     ├─ grafana-dashboard-configmap.yaml
│     ├─ grafana-dashboard-provider-configmap.yaml
│     ├─ grafana-deployment.yaml
│     └─ ingress.yaml
├─ Dockerfile               # top-level: builds image that runs k3d + Helm
└─ cluster-entrypoint.sh    # script that starts DinD, creates cluster, installs chart
```

`wiki-service/` and `wiki-chart/` are copied directly from Part 1 to ensure identical behavior.

## 2. High-Level Design

When you run the `wiki-cluster` container:

1. The container starts a Docker daemon inside itself (DinD)

2. `cluster-entrypoint.sh`:
   - Forces the docker CLI to talk to the inner DinD daemon (not the host Docker)
   - Creates a k3d cluster (`wiki-cluster`) with:
     - 1 server
     - 1 agent
     - Traefik ingress (k3s default)
     - Load balancer mapping: cluster port 80 → container port 8080
   - Writes kubeconfig for the k3d cluster
   - Builds the `wiki-service:latest` image from `./wiki-service`
   - Imports that image into the k3d cluster
   - Installs the `wiki` Helm release using `./wiki-chart`

3. The cluster remains running as long as the `wiki-cluster` container is running

From the host you only need Docker installed.

## 3. Important Files

### 3.1 Top-level Dockerfile

**File:** `Dockerfile` (at Part 2 root)

Key points:

- Base image: `docker:26-dind`
- Installs:
  - `bash`, `curl`, `ca-certificates`
  - `kubectl`
  - `helm`
  - `k3d`
- Sets `WORKDIR /workspace`
- Copies:
  - `wiki-service/`
  - `wiki-chart/`
  - `cluster-entrypoint.sh` → `/cluster-entrypoint.sh`
- Sets `CMD ["/cluster-entrypoint.sh"]` so the script controls startup

### 3.2 cluster-entrypoint.sh

Responsibilities:

**Start the inner Docker daemon and make sure the CLI uses it:**

```bash
export DOCKER_HOST=unix:///var/run/docker.sock
unset DOCKER_TLS_VERIFY
unset DOCKER_CERT_PATH
dockerd-entrypoint.sh &
sleep 15
docker info
```

**Create k3d cluster and map ports:**

```bash
CLUSTER_NAME=wiki-cluster
k3d cluster create "${CLUSTER_NAME}" \
  --servers 1 \
  --agents 1 \
  --port "8080:80@loadbalancer"
```

**Write kubeconfig:**

```bash
export KUBECONFIG="$(k3d kubeconfig write ${CLUSTER_NAME})"
```

**Build and import wiki-service image:**

```bash
docker build -t wiki-service:latest ./wiki-service
k3d image import wiki-service:latest -c "${CLUSTER_NAME}"
```

**Install the Helm chart:**

```bash
helm upgrade --install wiki ./wiki-chart \
  --set fastapi.image_name=wiki-service:latest
```

**Keep container alive:**

```bash
tail -f /dev/null
```

## 4. Prerequisites (Host Machine)

- Docker (with support for `--privileged` containers)

No need to pre-install k3d, kubectl, Helm, or Traefik on the host; they are installed inside the container.

## 5. Build & Run Instructions

From the part2 root directory.

### 5.1 Build the Part 2 image

```bash
docker build -t wiki-cluster .
```

### 5.2 Run the container

```bash
docker run --privileged -p 8080:8080 wiki-cluster
```

- `--privileged` is required for DinD + k3d networking
- `-p 8080:8080` exposes the k3d load balancer (port 80 in the cluster) via port 8080 on the host

Watch the logs; you should see messages like:

- `[entrypoint] Starting dockerd...`
- `[entrypoint] Checking Docker daemon with 'docker info'...`
- `[entrypoint] Creating k3d cluster 'wiki-cluster'...`
- `[entrypoint] Installing Helm chart...`
- `[entrypoint] Cluster is coming up. Pods may take ~30-60 seconds to be Ready.`

Leave this container running while testing.

## 6. Testing from the Host

After ~30-60 seconds for pods inside the k3d cluster to become Ready:

### 6.1 Call the API

```bash
# Create a user
curl -X POST http://localhost:8080/users \
  -H "Content-Type: application/json" \
  -d '{"name": "alice"}'

# Create a post
curl -X POST http://localhost:8080/posts \
  -H "Content-Type: application/json" \
  -d '{"user_id": 1, "content": "hello from part 2"}'
```

### 6.2 Open Grafana dashboard

In a browser:

http://localhost:8080/grafana/d/creation-dashboard-678/creation

**Login:**
- user: `admin`
- password: `admin`

You should see the **"Users & Posts creation rate"** dashboard, identical to Part 1, but running entirely inside this single Docker container.

## 7. Cleanup

From the host:

```bash
# stop the running wiki-cluster container
docker ps
docker stop <wiki-cluster-container-id-or-name>

# (optional) remove the image
docker rmi wiki-cluster
```