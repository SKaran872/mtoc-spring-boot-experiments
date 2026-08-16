# MTOC: Microservice Tiered Optimization Curve — Supporting Code and Data

This repository contains the supporting code, measurement scripts, and raw experimental data for the paper:

> **MTOC: A Tiered Optimization Framework for Mitigating Microservice Cold Starts Under CPU Throttling**
> Karan Singh, Hemant Kumar — Department of Electronics & Communication Engineering, Delhi Technological University

The application under test is a standard Spring Boot 3.3.4 CRUD microservice backed by PostgreSQL. The scientific contribution of the paper is the **four-tier MTOC optimization framework** and its **controlled empirical evaluation under CPU throttling** (Docker `cgroups`, unrestricted and 0.5 vCPU conditions, N = 15 independent runs per tier per condition) — not the application code itself, which is intentionally simple and representative rather than novel.

## What this repository reproduces

All figures reported in the paper can be reproduced from this repository:

| Paper result | Source in this repo |
|---|---|
| Cold-start latency, unrestricted CPU, N=15/tier (Table 1) | `scripts/cold-boot-trial.sh` + `docker/tier{0,1,2,3}/Dockerfile` |
| Cold-start latency, 0.5 vCPU throttled, N=15/tier (Table 2) | Same script, run with `--cpus="0.5"` |
| Peak memory (RSS), both CPU conditions (Section on Memory Footprint) | `scripts/cold-boot-trial.sh` (RSS sampling via `docker stats`) |
| Native-image build time, Tier 2 vs. Tier 3 | `docker build --no-cache` timing on `docker/tier2/Dockerfile`, `docker/tier3/Dockerfile` |
| Raw per-trial CSV datasets underlying all statistical tests | `results/` (see below) |

## Repository layout

```
mtoc-project/
├── spring-boot-crud/        Spring Boot 3.3 / Java 21 CRUD microservice
│                             (identical source across all 4 tiers; only the
│                             build/run strategy differs between tiers)
├── docker/
│   ├── docker-compose.yml   Local PostgreSQL for development
│   ├── tier0/Dockerfile     Baseline JIT JVM ("fat JAR")
│   ├── tier1/Dockerfile     JIT + AppCDS (Application Class Data Sharing)
│   ├── tier2/Dockerfile     GraalVM static native image (AOT, no PGO)
│   └── tier3/Dockerfile     GraalVM native image + PGO (two-pass build)
├── scripts/
│   ├── build-all-tiers.sh          Builds all 4 Docker images
│   ├── pgo-training-workload.sh    Traffic generator used to train the Tier 3 PGO profile
│   └── cold-boot-trial.sh          Cold-start latency (TTFR) and peak-memory (RSS) benchmark harness
├── results/                 Raw per-trial CSV output for every table in the paper
└── k8s/                     Exploratory Kubernetes manifests (see note below)
```

## Reproducing the paper's measurements

```bash
# 1. Build all four tier images
./scripts/build-all-tiers.sh

# 2. Start PostgreSQL
docker compose -f docker/docker-compose.yml up -d

# 3. Run N=15 cold-start + memory trials per tier, unrestricted CPU
./scripts/cold-boot-trial.sh tier0 15 results-tier0-normal.csv
./scripts/cold-boot-trial.sh tier1 15 results-tier1-normal.csv
./scripts/cold-boot-trial.sh tier2 15 results-tier2-normal.csv
./scripts/cold-boot-trial.sh tier3 15 results-tier3-normal.csv

# 4. Repeat under 0.5 vCPU throttling
./scripts/cold-boot-trial.sh tier0 15 results-tier0-throttled.csv --cpus 0.5
./scripts/cold-boot-trial.sh tier1 15 results-tier1-throttled.csv --cpus 0.5
./scripts/cold-boot-trial.sh tier2 15 results-tier2-throttled.csv --cpus 0.5
./scripts/cold-boot-trial.sh tier3 15 results-tier3-throttled.csv --cpus 0.5
```

Each output CSV row is `trial,tier,cpu_limit,ttfr_ms,peak_mem_mib,timestamp_utc`. Mean, median, standard deviation, min, and max reported in the paper's tables are computed directly from these columns.

### Environment used for the reported results

- 12th Gen Intel Core i3-1220P, 16 GB RAM, Windows 11 + WSL2 (Ubuntu) + Docker 29.6.2
- Host JDK: OpenJDK 21.0.12 LTS (Eclipse Temurin); native-image toolchain: GraalVM for JDK 21 (`ghcr.io/graalvm/native-image-community:21-muslib`)
- Spring Boot 3.3.4, `spring-boot.aot.enabled=true` for Tiers 2–3

Absolute latency figures are expected to vary on different hardware; the paper's Threats to Validity section discusses this explicitly. The relative ordering across tiers is expected to be robust to hardware changes.

## Known caveats (see paper's Threats to Validity section for full discussion)

- **PGO profile representativeness (Tier 3):** the training workload in `pgo-training-workload.sh` exercises the CRUD endpoints synthetically. It is not a replay of real production traffic; a differently-shaped training workload could change Tier 3's measured benefit.
- **Single-host, single-application evaluation:** all results are from one Spring Boot CRUD service on one machine. See the paper for the corresponding external-validity discussion.

## Note on the `k8s/` directory

The `k8s/` folder contains **exploratory Kubernetes manifests and CPU-boost operator notes that were not used to produce any result reported in the paper**. All measurements in the paper use Docker's native `cgroups`-based CPU throttling (`docker run --cpus`) directly, not a Kubernetes cluster, due to the evaluation host's memory and CPU constraints (see Methodology, Section 3.2 of the paper). The Kubernetes tooling here is retained as a starting point for future work extending this study to an orchestrated, multi-tenant environment, and should not be interpreted as part of this paper's evaluation.

## License

MIT — see `LICENSE`.