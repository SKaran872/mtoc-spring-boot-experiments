# MTOC Benchmark Codebase — Phase 1

Supporting codebase for the paper evaluating the **Multi-Tier Optimization
Continuum (MTOC)** across Tier 0 (Baseline JIT), Tier 1 (Shift-Left JVM:
AppCDS + Spring AOT), Tier 2 (Static Native / GraalVM), and Tier 3
(Profile-Guided Native / GraalVM PGO), plus the Kubernetes CPU Boost
infrastructure layer (RQ2).

## Repo layout

```
mtoc-project/
├── spring-boot-crud/        Spring Boot 3.3 / Java 21 CRUD microservice
│                             (Product entity — identical source across
│                             all 4 tiers; only the build/run strategy differs)
├── docker/
│   ├── docker-compose.yml   Local Postgres for dev
│   ├── tier0/Dockerfile     Standard `java -jar`
│   ├── tier1/Dockerfile     Spring AOT + AppCDS (dynamic CDS archive)
│   ├── tier2/Dockerfile     GraalVM static native image
│   └── tier3/Dockerfile     GraalVM native + PGO (2-pass build)
├── k8s/
│   ├── base/                Namespace + Postgres deployment for the cluster
│   ├── tier0..tier3/        Deployment + Service per tier, identical
│   │                         resource requests/limits (250m/256Mi ->
│   │                         1000m/512Mi) so only the runtime strategy varies
│   └── cpu-boost/           kube-startup-cpu-boost operator notes + CRs (RQ2)
└── scripts/
    ├── build-all-tiers.sh          Builds all 4 Docker images
    ├── pgo-training-workload.sh    Traffic generator used inside Tier 3's build
    └── cold-boot-trial.sh          RQ1 TTFR/RSS benchmark harness
```

## Local dev loop (before you touch Kubernetes)

```bash
# 1. Start Postgres
docker compose -f docker/docker-compose.yml up -d

# 2. Run the app directly (Tier 0 style, fastest inner loop)
cd spring-boot-crud
mvn spring-boot:run

# 3. Smoke-test the CRUD API
curl -X POST localhost:8080/api/v1/products \
  -H "Content-Type: application/json" \
  -d '{"name":"Widget","description":"test","price":9.99,"quantity":10}'
curl localhost:8080/api/v1/products
```

## Building all 4 tiers

```bash
./scripts/build-all-tiers.sh
```

This sandbox environment cannot reach Maven Central / GraalVM's container
registry, so these builds must be run on your own machine or CI. Notes per
tier:

- **Tier 0**: standard multi-stage Maven build. Should just work.
- **Tier 1**: builds with `-Dspring-boot.aot.enabled=true`, then runs the
  jar once inside the build stage to generate an AppCDS archive
  (`-XX:ArchiveClassesAtExit`). If you're on JDK < 19, swap this for the
  two-step `-Xshare:dump` classic CDS workflow instead.
- **Tier 2**: uses `ghcr.io/graalvm/native-image-community:21-muslib` for
  static/musl linking so the runtime image can stay Alpine-based like
  Tiers 0/1. If reflection errors show up at runtime, wire up
  `NativeRuntimeHints` (see `spring-boot-crud/.../config/NativeRuntimeHints.java`)
  via `@ImportRuntimeHints` on `ProductServiceApplication`.
- **Tier 3**: two native-image passes (instrument → train → optimize).
  **Replace `scripts/pgo-training-workload.sh` with real traffic that
  matches your actual Gatling/JMeter/K6 RQ4 scenario** — the quality of
  the PGO profile directly depends on how representative this training
  run is. A profile trained on unrepresentative traffic can make Tier 3
  perform *worse* than Tier 2 on your real benchmark, which is itself a
  valid (and interesting) finding to report if it happens.

## Kubernetes setup

```bash
# Kind, with the feature gate kube-startup-cpu-boost needs (see k8s/cpu-boost/README.md)
kind create cluster --name mtoc --config k8s/cpu-boost/kind-cluster.yaml

# Load images
for t in tier0 tier1 tier2 tier3; do
  kind load docker-image mtoc/product-service:$t --name mtoc
done

# Enable metrics-server (Kind doesn't ship it by default)
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml
# On Kind you'll likely need --kubelet-insecure-tls; patch the Deployment
# args if `kubectl top` returns no data.

# Deploy namespace + Postgres + all 4 tiers
kubectl apply -f k8s/base/namespace.yaml
kubectl apply -f k8s/base/postgres.yaml
kubectl apply -f k8s/tier0/deployment.yaml
kubectl apply -f k8s/tier1/deployment.yaml
kubectl apply -f k8s/tier2/deployment.yaml
kubectl apply -f k8s/tier3/deployment.yaml

kubectl -n mtoc-bench get pods -w
```

Then set up `kube-startup-cpu-boost` per `k8s/cpu-boost/README.md` for RQ2.

## Running RQ1 (cold-start / memory)

```bash
./scripts/cold-boot-trial.sh tier0 50 results-tier0.csv
./scripts/cold-boot-trial.sh tier1 50 results-tier1.csv
./scripts/cold-boot-trial.sh tier2 50 results-tier2.csv
./scripts/cold-boot-trial.sh tier3 50 results-tier3.csv
```

Each CSV row is `trial,tier,ttfr_ms,rss_mb,timestamp_utc`. Compute
p50/p90/p99 from the `ttfr_ms` column per tier for your results table.

## Mapping to your 4 research questions

| RQ | What this repo gives you | What you still need to add |
| --- | --- | --- |
| RQ1 (cold-start/memory) | `cold-boot-trial.sh`, identical resource limits per tier | PSS across 5 concurrent replicas — extend the script to sum `smaps_rollup` Pss across a ReplicaSet, or use `crictl stats` |
| RQ2 (CPU boost) | `k8s/cpu-boost/` CRs for all 4 tiers, README on the operator's actual primitives | cgroup throttling metrics collection (`container_cpu_cfs_throttled_seconds_total`) — wire up a Prometheus + kube-state-metrics stack, or scrape cAdvisor directly |
| RQ3 (Pareto cost efficiency) | Dockerfiles report build time if you `time ./scripts/build-all-tiers.sh` | CI/CD build-node CPU-hours (depends on your CI provider's billing API); cloud TCO model (spreadsheet, not code) |
| RQ4 (steady-state transition) | Identical app/DB across tiers so load-test results are comparable | Gatling/JMeter/K6 scenario definitions themselves (not included — tell me which tool you want and I'll draft the scenario) |

## Known gaps / things to sanity-check before you trust the numbers

- **Tier 2/3 Hibernate + Postgres JDBC driver reflection**: Spring Boot 3's
  AOT engine auto-detects most of this, but Hibernate's dynamic proxying
  and the pgjdbc driver's `SQLData`/reflection-based type handling have
  historically needed extra `native-image` hints. If Tier 2/3 containers
  crash-loop with `ClassNotFoundException` or
  `MissingReflectionRegistrationError`, that's the first place to look —
  run the app in tracing agent mode (`-agentlib:native-image-agent=config-output-dir=...`)
  against a real request to auto-generate the missing config.
- **AppCDS archive staleness (Tier 1)**: `-XX:+AutoCreateSharedArchive` is
  included as a fallback so the container won't hard-fail if the `.jsa`
  is incompatible with the runtime JVM build, but a silently-regenerated
  archive defeats the point of Tier 1 — check container startup logs for
  `CDS` warnings.
- **PGO profile representativeness (Tier 3)**: flagged above, worth
  repeating — this is the single biggest threat to Tier 3's validity.
