#!/usr/bin/env bash
# RQ1 cold-boot / TTFR harness.
#
# Usage:
#   ./cold-boot-trial.sh <tier0|tier1|tier2|tier3> <num_trials> [output.csv]
#
# For each trial:
#   1. Deletes the existing pod for the tier's Deployment (K8s recreates it).
#   2. Polls the Service's ClusterIP (via `kubectl exec` from a debug pod, or
#      port-forward — see NOTE below) until the first HTTP 200 is returned.
#   3. Records wall-clock TTFR in milliseconds, plus RSS (via
#      `kubectl top pod` once available) to the output CSV.
#
# NOTE: This script assumes you have network access to the pod IP directly
# (e.g. running inside the cluster, or via `kubectl port-forward` in a
# separate terminal). Adjust ENDPOINT below to match your setup.
set -euo pipefail

TIER="${1:?Usage: $0 <tier0|tier1|tier2|tier3> <num_trials> [output.csv]}"
TRIALS="${2:?Usage: $0 <tier0|tier1|tier2|tier3> <num_trials> [output.csv]}"
OUT_CSV="${3:-results-${TIER}-cold-boot.csv}"
NAMESPACE="mtoc-bench"
DEPLOYMENT="product-service-${TIER}"
LABEL_SELECTOR="app=product-service,tier=$(kubectl -n "$NAMESPACE" get deploy "$DEPLOYMENT" -o jsonpath='{.spec.selector.matchLabels.tier}')"
LOCAL_PORT=18080

if [ ! -f "$OUT_CSV" ]; then
  echo "trial,tier,ttfr_ms,rss_mb,timestamp_utc" > "$OUT_CSV"
fi

for i in $(seq 1 "$TRIALS"); do
  echo "[$TIER] Trial $i/$TRIALS: deleting pod to force cold boot..."
  kubectl -n "$NAMESPACE" delete pod -l "$LABEL_SELECTOR" --wait=true --grace-period=0 --force >/dev/null 2>&1 || true

  # Wait for a new pod to appear
  NEW_POD=""
  for attempt in $(seq 1 60); do
    NEW_POD=$(kubectl -n "$NAMESPACE" get pod -l "$LABEL_SELECTOR" -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)
    [ -n "$NEW_POD" ] && break
    sleep 0.5
  done
  if [ -z "$NEW_POD" ]; then
    echo "  ! Could not find new pod, skipping trial"
    continue
  fi

  # Port-forward in the background, then hammer /actuator/health/readiness
  kubectl -n "$NAMESPACE" port-forward "pod/${NEW_POD}" "${LOCAL_PORT}:8080" >/tmp/pf-${TIER}.log 2>&1 &
  PF_PID=$!
  sleep 0.3   # let the forward establish

  START_NS=$(date +%s%N)
  TTFR_MS=""
  for attempt in $(seq 1 600); do   # up to ~60s at 100ms polling
    if curl -s -o /dev/null -w "%{http_code}" "http://127.0.0.1:${LOCAL_PORT}/actuator/health/readiness" 2>/dev/null | grep -q "200"; then
      END_NS=$(date +%s%N)
      TTFR_MS=$(( (END_NS - START_NS) / 1000000 ))
      break
    fi
    sleep 0.1
  done

  RSS_MB=$(kubectl -n "$NAMESPACE" top pod "$NEW_POD" --no-headers 2>/dev/null | awk '{print $3}' | sed 's/Mi//' || echo "NA")

  kill "$PF_PID" 2>/dev/null || true
  wait "$PF_PID" 2>/dev/null || true

  if [ -z "$TTFR_MS" ]; then
    echo "  ! Timed out waiting for readiness"
    TTFR_MS="TIMEOUT"
  fi

  echo "  TTFR: ${TTFR_MS} ms | RSS: ${RSS_MB} Mi"
  echo "${i},${TIER},${TTFR_MS},${RSS_MB},$(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$OUT_CSV"
done

echo "Done. Results appended to ${OUT_CSV}"
