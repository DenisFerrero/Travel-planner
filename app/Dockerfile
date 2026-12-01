# Immagine dell'app web: build Flutter servita da Caddy (infra/Caddyfile), che inoltra all'API /api, /hubs, /health e /r.
# In produzione sta dietro Traefik (kit di homelab-edge, infra/edge), che riceve l'HTTPS: Caddy serve solo HTTP interno.
# Contesto di build: la radice del repository.
#   docker build -f app/Dockerfile -t travel-planner-web .
ARG FLUTTER_VERSION=3.50.1

# L'app web compilata non dipende dall'architettura: la build gira sempre sulla piattaforma di chi compila,
# solo l'immagine finale di Caddy cambia tra amd64 e arm64.
FROM --platform=$BUILDPLATFORM debian:bookworm-slim AS build
ARG FLUTTER_VERSION
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils \
 && rm -rf /var/lib/apt/lists/*
RUN curl -fsSL "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz" \
    | tar -xJ -C /opt \
 && git config --global --add safe.directory /opt/flutter
ENV PATH=/opt/flutter/bin:$PATH
RUN flutter config --no-analytics && flutter precache --web
WORKDIR /src
COPY app/ ./
# API sullo stesso dominio. Sfondo della mappa e crediti li indica il server (/api/map), non la build:
# la stessa immagine vale per ogni installazione.
RUN flutter pub get && flutter build web --release --dart-define=API_BASE_URL=

FROM caddy:2.10
COPY infra/Caddyfile /etc/caddy/Caddyfile
COPY --from=build /src/build/web /srv/web
