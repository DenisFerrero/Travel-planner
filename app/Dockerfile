# Immagine dell'app web: build Flutter servita da Caddy (infra/Caddyfile), che inoltra all'API /api, /hubs e /health.
# In produzione sta dietro Traefik (homelab-edge), che riceve l'HTTPS: Caddy serve solo HTTP interno, sulla porta 8080
# e senza privilegi.
# Contesto di build: la radice del repository.
#   docker build -f app/Dockerfile -t travel-planner-web .
ARG FLUTTER_VERSION=3.50.1
# Impronta dell'archivio (https://storage.googleapis.com/flutter_infra_release/releases/releases_linux.json): cambia
# con la versione.
ARG FLUTTER_SHA256=4ad17fc8462fbcef2ba19ff4a78c0a16b7147fde1add8578e267ea62cdb92678

# L'app web compilata non dipende dall'architettura: la build gira sempre sulla piattaforma di chi compila,
# solo l'immagine finale di Caddy cambia tra amd64 e arm64.
FROM --platform=$BUILDPLATFORM debian:bookworm-slim AS build
ARG FLUTTER_VERSION
ARG FLUTTER_SHA256
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils \
 && rm -rf /var/lib/apt/lists/*
RUN curl -fsSL -o /tmp/flutter.tar.xz "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz" \
 && echo "$FLUTTER_SHA256  /tmp/flutter.tar.xz" | sha256sum -c - \
 && tar -xJf /tmp/flutter.tar.xz -C /opt \
 && rm /tmp/flutter.tar.xz \
 && git config --global --add safe.directory /opt/flutter
ENV PATH=/opt/flutter/bin:$PATH
RUN flutter config --no-analytics && flutter precache --web
WORKDIR /src
COPY app/ ./
# API sullo stesso dominio. Sfondo della mappa e crediti li indica il server (/api/map), non la build:
# la stessa immagine vale per ogni installazione.
RUN flutter pub get --enforce-lockfile && flutter build web --release --dart-define=API_BASE_URL=

FROM caddy:2.11
# Utente senza privilegi (la porta 8080 non li chiede); /config e /data (configurazione salvata e stato di Caddy) sue.
# Nel compose di produzione sono in memoria (tmpfs), con il resto del file system in sola lettura.
# Lo stesso uid 10001 è nei tmpfs di infra/docker-compose.yml.
RUN addgroup -S -g 10001 caddy \
 && adduser -S -D -H -u 10001 -G caddy -h /srv caddy \
 && chown -R caddy:caddy /config /data
COPY infra/Caddyfile /etc/caddy/Caddyfile
COPY --from=build /src/build/web /srv/web
USER caddy
EXPOSE 8080
