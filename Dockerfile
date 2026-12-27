FROM maven:3.9-eclipse-temurin-17 AS build

WORKDIR /app/backend

COPY backend/pom.xml ./
COPY backend/.mvn/ ./.mvn/

RUN mvn -B dependency:go-offline

COPY backend/src/ ./src/
COPY frontend/ /app/frontend/

RUN mvn -B clean package -DskipTests


FROM eclipse-temurin:17-jre-jammy AS runtime

WORKDIR /app

RUN apt-get update \
    && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --system --gid 10001 selab \
    && useradd --system --uid 10001 --gid selab \
       --no-create-home --shell /usr/sbin/nologin selab

COPY --from=build --chown=10001:10001 \
    /app/backend/target/selab-0.1.0.jar /app/app.jar

ARG APP_VERSION=local
ENV APP_VERSION=${APP_VERSION}
ENV JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=50.0"

USER 10001:10001

EXPOSE 8080

HEALTHCHECK --interval=10s --timeout=3s \
    --start-period=60s --retries=3 \
    CMD curl -fsS http://127.0.0.1:8080/actuator/health || exit 1

ENTRYPOINT ["java", "-jar", "/app/app.jar"]