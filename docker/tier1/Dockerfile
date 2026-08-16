# =========================================================================
# TIER 1: Shift-Left JVM (Open-World AOT)
# Spring AOT processing + AppCDS (dynamic CDS archive generated at build
# time). Retains 100% reflection / dynamic-proxy support — this is NOT a
# closed-world build, it just front-loads class-loading and bean
# definition work that would otherwise happen at every cold start.
# =========================================================================

# ---- Build stage ----
FROM maven:3.9-eclipse-temurin-21-alpine AS build
WORKDIR /workspace
COPY spring-boot-crud/pom.xml .
RUN mvn -B -q dependency:go-offline || true
COPY spring-boot-crud/src ./src

# 1. Package with Spring AOT processing enabled
RUN mvn -B -q clean package -DskipTests -Dspring-boot.aot.enabled=true

# 2. Extract the layered jar so we can run the app once to record a
#    class-list, then generate an AppCDS archive from that class-list.
#    (This is the "training run" — it must exercise the same code paths
#    the benchmark will hit, i.e. Spring context startup + first request.)
RUN mkdir -p /workspace/cds && cp target/product-service.jar /workspace/cds/app.jar

WORKDIR /workspace/cds

# Generate a dynamic CDS archive in one shot (JDK 19+ supports
# -XX:ArchiveClassesAtExit without a separate -Xshare:dump step).
# We start the app, hit /actuator/health once it's up, then send SIGTERM
# so the JVM exits cleanly and writes app-cds.jsa.
RUN java -Dspring.aot.enabled=true \
         -XX:ArchiveClassesAtExit=/workspace/cds/app-cds.jsa \
         -jar app.jar --server.port=8080 & \
    APP_PID=$! ; \
    for i in $(seq 1 60); do \
      if wget -q -O - http://127.0.0.1:8080/actuator/health 2>/dev/null | grep -q UP; then break; fi; \
      sleep 1; \
    done ; \
    kill -TERM $APP_PID ; \
    wait $APP_PID || true

# ---- Runtime stage ----
FROM eclipse-temurin:21-jre-alpine AS runtime
WORKDIR /app

RUN addgroup -S mtoc && adduser -S mtoc -G mtoc
COPY --from=build /workspace/cds/app.jar /app/product-service.jar
COPY --from=build /workspace/cds/app-cds.jsa /app/app-cds.jsa
RUN chown -R mtoc:mtoc /app
USER mtoc

EXPOSE 8080

# -XX:SharedArchiveFile loads the pre-baked class metadata/bean graph.
# spring.aot.enabled=true tells Spring to use the AOT-generated bean
# definitions/proxies instead of doing classpath scanning at boot.
ENTRYPOINT ["java", \
  "-Dspring.aot.enabled=true", \
  "-XX:SharedArchiveFile=/app/app-cds.jsa", \
  "-XX:+AutoCreateSharedArchive", \
  "-jar", "/app/product-service.jar"]

# MTOC-DOC: JVM optimization container featuring Spring AOT pre-compilation and AppCDS
