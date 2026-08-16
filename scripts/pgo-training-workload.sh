#!/usr/bin/env bash
# Minimal CRUD traffic generator used ONLY to warm up code paths for the
# GraalVM PGO instrumented build (Tier 3, pass 1). Keep this representative
# of the real Gatling/JMeter/K6 scenario you use for RQ4, but it does not
# need to be high-volume — a few dozen requests per endpoint is typically
# enough to shift branch/inlining decisions meaningfully.
set -euo pipefail
BASE_URL="${1:-http://127.0.0.1:8081}"

echo "[pgo-training] hitting ${BASE_URL} to build a representative profile..."

for i in $(seq 1 30); do
  curl -s -o /dev/null -X POST "${BASE_URL}/api/v1/products" \
    -H "Content-Type: application/json" \
    -d "{\"name\":\"item-${i}\",\"description\":\"pgo training item\",\"price\":9.99,\"quantity\":${i}}" || true
done

for i in $(seq 1 50); do
  curl -s -o /dev/null "${BASE_URL}/api/v1/products" || true
  curl -s -o /dev/null "${BASE_URL}/api/v1/products/1" || true
done

for i in $(seq 1 15); do
  curl -s -o /dev/null -X PUT "${BASE_URL}/api/v1/products/1" \
    -H "Content-Type: application/json" \
    -d "{\"name\":\"item-updated\",\"description\":\"updated\",\"price\":19.99,\"quantity\":1}" || true
done

curl -s -o /dev/null -X DELETE "${BASE_URL}/api/v1/products/30" || true

echo "[pgo-training] done."
