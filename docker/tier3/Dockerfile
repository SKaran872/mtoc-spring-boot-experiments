# =========================================================================
# TIER 3: Profile-Guided Native (PGO + Reordering) — GraalVM Native Image
# built in two passes: (1) an instrumented binary that records a runtime
# profile (.iprof) while serving a synthetic training workload, and
# (2) a final binary compiled with --pgo=<profile> plus method/field
# layout reordering (-O3), which should match or beat standard JVM peak
# throughput while keeping native startup characteristics.
# =========================================================================

# ---- Build stage: compile app once, reused for both native passes ----
FROM container-registry.oracle.com/graalvm/native-image:21-muslib AS build-base
WORKDIR /workspace

RUN microdnf install -y maven || (apt-get update && apt-get install -y maven) || true

# Required fix: native-image's C-ABI probing step needs a plain writable+exec
# temp dir, or it crashes with "Unable to run .../AMD64LibCHelperDirectives".
RUN mkdir -p /build-tmp && chmod 1777 /build-tmp
ENV TMPDIR=/build-tmp

COPY spring-boot-crud/pom.xml .
COPY spring-boot-crud/src ./src

# ---- Pass 1: instrumented native image ----
FROM build-base AS instrumented
# NOTE: All build arguments are defined inside the native-pgo-instrument profile in pom.xml.
RUN mvn -B -Pnative,native-pgo-instrument -DskipTests clean package

# ---- Training stage: run the instrumented binary against a representative
# workload, then exit cleanly so the .iprof profile is flushed to disk.
FROM instrumented AS training
WORKDIR /workspace
COPY scripts/pgo-training-workload.sh /workspace/pgo-training-workload.sh
RUN mkdir -p /workspace/profiles && chmod +x /workspace/pgo-training-workload.sh
RUN /workspace/target/product-service-instrumented --server.port=8081 \
  -XX:ProfilesDumpFile=/workspace/profiles/default.iprof & \
  APP_PID=$! ; \
  for i in $(seq 1 60); do \
  if wget -q -O - http://127.0.0.1:8081/actuator/health 2>/dev/null | grep -q UP; then break; fi; \
  sleep 1; \
  done ; \
  ( bash /workspace/pgo-training-workload.sh http://127.0.0.1:8081 || true ) ; \
  kill -TERM $APP_PID ; \
  wait $APP_PID || true

# ---- Pass 2: final PGO-optimized native image ----
FROM build-base AS optimized
COPY --from=training /workspace/profiles/default.iprof /workspace/profiles/default.iprof
# NOTE: All build arguments are defined inside the native-pgo-optimized profile in pom.xml.
RUN mvn -B -Pnative,native-pgo-optimized -DskipTests clean package

# ---- Runtime stage ----
FROM alpine:3.20 AS runtime
WORKDIR /app
RUN addgroup -S mtoc && adduser -S mtoc -G mtoc \
  && apk add --no-cache ca-certificates
COPY --from=optimized /workspace/target/product-service /app/product-service
RUN chmod +x /app/product-service && chown -R mtoc:mtoc /app
USER mtoc

EXPOSE 8080
ENTRYPOINT ["/app/product-service"]

# MTOC-DOC: GraalVM Profile Guided Optimization Dockerfile executing two-stage build workflow
