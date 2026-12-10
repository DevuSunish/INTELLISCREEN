# INTELLISCREEN Dart API server, for Render (or any Docker host).
# Recordings go to Cloudflare R2 when R2_* variables are set; see render.yaml.

FROM dart:stable AS build
WORKDIR /app
COPY pubspec.yaml pubspec.lock ./
RUN dart pub get
COPY bin ./bin
COPY lib ./lib
RUN dart compile exe bin/server.dart -o /app/server \
 && dart compile exe bin/recordings.dart -o /app/recordings

FROM debian:stable-slim
# CA certificates: TLS to Neon and Cloudflare R2.
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --system --home /app intelliscreen
WORKDIR /app
COPY --from=build /app/server /app/recordings /app/
# Without R2 the server saves recordings here. On Render this folder is wiped
# whenever the server sleeps or restarts, so set R2_* before real screenings.
RUN mkdir -p /app/recordings-data && chown intelliscreen /app/recordings-data
ENV INTELLISCREEN_RECORDINGS_DIR=/app/recordings-data
USER intelliscreen
# Render sets PORT; the server listens on 0.0.0.0.
EXPOSE 8000
CMD ["/app/server"]
