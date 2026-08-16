#!/usr/bin/env bash
# Builds Tier 0-3 Docker images. Run from the repo root.
# Requires: Docker with buildx, ~10-15 min for Tier 2/3 native builds.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "==> Building Tier 0 (Baseline JIT)"
docker build -f docker/tier0/Dockerfile -t mtoc/product-service:tier0 .

echo "==> Building Tier 1 (Shift-Left JVM: AppCDS + Spring AOT)"
docker build -f docker/tier1/Dockerfile -t mtoc/product-service:tier1 .

echo "==> Building Tier 2 (Static Native)"
docker build -f docker/tier2/Dockerfile -t mtoc/product-service:tier2 .

echo "==> Building Tier 3 (PGO Native) -- this runs an instrumented build,"
echo "    a training workload, then a final optimized build. Slowest tier."
docker build -f docker/tier3/Dockerfile -t mtoc/product-service:tier3 .

echo "==> All tiers built:"
docker images | grep "mtoc/product-service"

echo ""
echo "If using Kind, load the images into the cluster with:"
echo "  kind load docker-image mtoc/product-service:tier0 --name mtoc"
echo "  kind load docker-image mtoc/product-service:tier1 --name mtoc"
echo "  kind load docker-image mtoc/product-service:tier2 --name mtoc"
echo "  kind load docker-image mtoc/product-service:tier3 --name mtoc"
echo ""
echo "If using Minikube:"
echo "  minikube image load mtoc/product-service:tier0"
echo "  (repeat for tier1/2/3)"
