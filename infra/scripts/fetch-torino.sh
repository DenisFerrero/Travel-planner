#!/usr/bin/env bash
# Scarica i dati della regione di prova (Torino) per lo sviluppo: equivale a
#   infra/scripts/build-region.sh --download-only --compose infra/docker-compose.dev.yml torino
# Poi vedi infra/README.md per costruire il grafo e avviare i servizi.
set -euo pipefail
exec "$(dirname "$0")/build-region.sh" --download-only --compose "$(dirname "$0")/../docker-compose.dev.yml" torino
