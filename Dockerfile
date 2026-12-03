# Dockerfile: multi-stage build for the Taskboard app.
# Stage 1 has Maven and the full JDK to compile; stage 2 has only a JRE and the jar.
# The final image carries no build tools and no source code: smaller and fewer CVEs.

# ---- Stage 1: build -------------------------------------------------------
FROM maven:3.9-eclipse-temurin-17 AS build
WORKDIR /src

# Copy pom.xml alone first and download dependencies. Docker caches this layer, so
# later builds that only change Java code skip the slow download.
COPY pom.xml .
RUN mvn -B -q dependency:go-offline

COPY src ./src
# Tests already ran in the pipeline's "Maven build and test" stage, so skip them here.
RUN mvn -B -q package -DskipTests

# ---- Stage 2: runtime -----------------------------------------------------
FROM eclipse-temurin:17-jre-alpine

# Pull in security fixes for OS packages published since the base image was built.
RUN apk upgrade --no-cache

# Run as an unprivileged user, never as root.
RUN addgroup -S app && adduser -S app -G app

WORKDIR /app
COPY --from=build /src/target/taskboard-*.jar /app/app.jar

# Version shown by /api/info; the pipeline passes the commit SHA with --build-arg.
ARG APP_VERSION=1.0.0
ENV APP_VERSION=${APP_VERSION}

USER app
EXPOSE 8080

# Use up to 75% of the container's memory limit for the Java heap.
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=75", "-jar", "/app/app.jar"]
