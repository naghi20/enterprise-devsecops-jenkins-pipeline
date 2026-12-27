# Pinned trusted base image from the private registry mirror.
# Replace the tag and digest with the approved Java 21 runtime image.
# The digest makes the base image exact: a moved tag cannot change it silently.
FROM registry.example.com/base/eclipse-temurin:21-jre-alpine@sha256:REPLACE_ME_BASE_IMAGE_DIGEST

# Image labels help auditors trace the image back to its source.
LABEL org.opencontainers.image.title="numeric-app" \
      org.opencontainers.image.description="Numeric application" \
      org.opencontainers.image.source="https://git.example.com/numeric-app"

# Create a dedicated non-root user and group with fixed numeric IDs.
# Kubernetes runAsUser must match this number, so the policy can verify it.
RUN addgroup -S -g 10001 appgroup \
 && adduser -S -u 10001 -G appgroup appuser \
 && mkdir -p /app /tmp \
 && chown -R 10001:10001 /app /tmp

WORKDIR /app

# COPY is used instead of ADD, because ADD can unpack archives and fetch
# remote files in ways that surprise reviewers. The JAR name matches
# the finalName value in pom.xml.
COPY --chown=10001:10001 target/numeric-app.jar /app/app.jar

# The application listens on port 8080. The Service and probes use this port.
EXPOSE 8080

# Run as the non-root user from this line onward. Never remove this line
# to fix a permission error; fix the file ownership instead.
USER 10001:10001

# The health check proves the Java process answers HTTP inside the container.
# Kubernetes probes remain the production health decision.
HEALTHCHECK --interval=30s --timeout=3s --start-period=30s --retries=3 \
  CMD wget -q -O /dev/null http://127.0.0.1:8080/actuator/health || exit 1

# Exec form entrypoint: Java receives stop signals directly from Kubernetes.
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
