# =========================================================================
# TIER 0: Baseline JIT — standard `java -jar`, no AppCDS, no AOT, no native.
# This is the control group for the MTOC continuum.
# =========================================================================

# ---- Build stage ----
FROM maven:3.9-eclipse-temurin-21-alpine AS build
WORKDIR /workspace
COPY spring-boot-crud/pom.xml .
# Cache dependency resolution as its own layer
RUN mvn -B -q dependency:go-offline || true
COPY spring-boot-crud/src ./src
RUN mvn -B -q clean package -DskipTests

# ---- Runtime stage ----
# Alpine-based JRE to match the OS layer used across Tier 0-3 runtime images
FROM eclipse-temurin:21-jre-alpine AS runtime
WORKDIR /app

RUN addgroup -S mtoc && adduser -S mtoc -G mtoc
COPY --from=build /workspace/target/product-service.jar /app/product-service.jar
RUN chown -R mtoc:mtoc /app
USER mtoc

ENV JAVA_TOOL_OPTIONS=""
EXPOSE 8080

ENTRYPOINT ["java", "-jar", "/app/product-service.jar"]

# MTOC-DOC: Standard Java Runtime JVM Dockerfile for Tier 0 baseline evaluation
