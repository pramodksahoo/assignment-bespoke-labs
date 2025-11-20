#!/usr/bin/env bash
set -euo pipefail

# Always talk to the local DinD daemon, not any inherited DOCKER_HOST
export DOCKER_HOST=unix:///var/run/docker.sock
unset DOCKER_TLS_VERIFY
unset DOCKER_CERT_PATH

echo "[entrypoint] Starting dockerd..."
dockerd-entrypoint.sh &

echo "[entrypoint] Giving dockerd time to start..."
sleep 15

echo "[entrypoint] Checking Docker daemon with 'docker info'..."
docker info

CLUSTER_NAME=wiki-cluster

echo "[entrypoint] Creating k3d cluster '${CLUSTER_NAME}'..."
k3d cluster create "${CLUSTER_NAME}" \
  --servers 1 \
  --agents 1 \
  --port "8080:80@loadbalancer"

echo "[entrypoint] Writing kubeconfig..."
export KUBECONFIG="$(k3d kubeconfig write ${CLUSTER_NAME})"

echo "[entrypoint] Building wiki-service Docker image..."
docker build -t wiki-service:latest ./wiki-service

echo "[entrypoint] Importing image into k3d cluster..."
k3d image import wiki-service:latest -c "${CLUSTER_NAME}"

echo "[entrypoint] Installing Helm chart..."
helm upgrade --install wiki ./wiki-chart \
  --set fastapi.image_name=wiki-service:latest

echo "[entrypoint] Cluster is coming up. Pods may take ~30–60 seconds to be Ready."
echo "[entrypoint] From your host you should then be able to reach:"
echo "  http://localhost:8080/users"
echo "  http://localhost:8080/posts"
echo "  http://localhost:8080/grafana/d/creation-dashboard-678/creation"

# Keep the container alive so the cluster stays up
tail -f /dev/null
