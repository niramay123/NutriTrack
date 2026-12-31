# Multi-stage production Dockerfile for NutriTrack Spring Boot modular monolith.
FROM eclipse-temurin:21-jdk-alpine AS build
WORKDIR /app
RUN apk add --no-cache maven
COPY pom.xml .
COPY src ./src
RUN mvn -B -DskipTests package

FROM eclipse-temurin:21-jre-alpine
WORKDIR /app
RUN addgroup -S nutritrack && adduser -S nutritrack -G nutritrack
COPY --from=build /app/target/nutritrack-backend-*.jar /app/app.jar
RUN chown -R nutritrack:nutritrack /app
USER nutritrack

# Safe defaults for 512 MB free-tier containers (override via JAVA_TOOL_OPTIONS if needed).
ENV JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=55.0 -XX:+UseSerialGC -Xss512k -XX:ReservedCodeCacheSize=48m"
ENV PORT=8080

EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
  CMD sh -c 'wget -qO- "http://127.0.0.1:${PORT:-8080}/api/v1/health" | grep -q "\"status\":\"UP\""' || exit 1

ENTRYPOINT ["java", "-jar", "/app/app.jar"]
