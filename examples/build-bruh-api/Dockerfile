# EXAMPLE, not built here: build-bruh-api's Dockerfile under "build once, promote".
# Packs the jar that ./mvnw package (locally) or the Maven build stage (CI) built; compiles nothing. Replaces both
# today's from-source Dockerfile and local.Dockerfile. Its .dockerignore lets in only target/build-bruh-api-*.jar.

# Extract stage: splits the jar into layers, least to most often changed
FROM gcr.io/distroless/java25-debian13:nonroot AS extract
WORKDIR /build
COPY target/build-bruh-api-*.jar application.jar
RUN ["/usr/bin/java", "-Djarmode=tools", "-jar", "application.jar", "extract", "--layers", "--destination", "extracted"]

FROM gcr.io/distroless/java25-debian13:nonroot
LABEL org.opencontainers.image.source="https://github.com/esistegalaber/build-bruh-api" \
      org.opencontainers.image.licenses="AGPL-3.0-only"
WORKDIR /app
COPY --from=extract /build/extracted/dependencies/ ./
COPY --from=extract /build/extracted/spring-boot-loader/ ./
COPY --from=extract /build/extracted/snapshot-dependencies/ ./
COPY --from=extract /build/extracted/application/ ./
USER 65532:65532
ENV JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=75"
EXPOSE 8080
ENTRYPOINT ["/usr/bin/java", "-jar", "/app/application.jar"]
