FROM maven:3.9-eclipse-temurin-21-alpine AS maven-src
FROM ghcr.io/graalvm/native-image-community:21-muslib AS build
COPY --from=maven-src /usr/share/maven /usr/share/maven
ENV PATH="/usr/share/maven/bin:${PATH}"
WORKDIR /workspace
# Required fix: native-image's C-ABI probing step needs a plain writable+exec
# temp dir, or it crashes with "Unable to run .../AMD64LibCHelperDirectives".
RUN mkdir -p /build-tmp && chmod 1777 /build-tmp
ENV TMPDIR=/build-tmp

COPY spring-boot-crud/pom.xml .
COPY spring-boot-crud/src ./src

# NOTE: all native-image flags (--static --libc=musl --no-fallback -Ob
# -J-Djava.io.tmpdir=/build-tmp) live in pom.xml's <native> profile.
# Do NOT pass -Dnative-image.buildArgs here -- native-maven-plugin does
# not read that property and will silently drop the flags.
RUN mvn -B -Pnative -DskipTests clean package

FROM alpine:3.20 AS runtime
WORKDIR /app
RUN addgroup -S mtoc && adduser -S mtoc -G mtoc \
    && apk add --no-cache ca-certificates
COPY --from=build /workspace/target/product-service /app/product-service
RUN chmod +x /app/product-service && chown -R mtoc:mtoc /app
USER mtoc
EXPOSE 8080
ENTRYPOINT ["/app/product-service"]

# MTOC-DOC: GraalVM Native Image compilation environment using musl-based minimal container
