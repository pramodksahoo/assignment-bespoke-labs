# Root Dockerfile for Part 2
# Runs k3d (K3s in Docker) inside a Docker-in-Docker container.

FROM docker:26-dind

# Install bash, curl, ca-certificates, kubectl, helm, k3d
RUN apk add --no-cache bash curl ca-certificates \
 && curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl" \
 && install -m 0755 kubectl /usr/local/bin/kubectl \
 && rm kubectl \
 && curl -s https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash \
 && curl -s https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh | bash

WORKDIR /workspace

# Copy the FastAPI service and Helm chart
COPY wiki-service/ ./wiki-service/
COPY wiki-chart/ ./wiki-chart/
COPY cluster-entrypoint.sh /cluster-entrypoint.sh

RUN chmod +x /cluster-entrypoint.sh

# Expose the port that maps to k3d's load balancer
EXPOSE 8080

# Let our entrypoint script start dockerd + cluster
CMD ["/cluster-entrypoint.sh"]
