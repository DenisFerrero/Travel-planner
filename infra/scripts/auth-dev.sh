#!/usr/bin/env bash
# Accesso di sviluppo con il kit di homelab-edge (infra/edge/dev.sh): genera configurazione e segreti di Authelia in
# infra/edge/data/dev, avvia lldap, Authelia e Mailpit e crea gruppi e utenti di prova. Si può rilanciare: segreti,
# utenti e passkey esistenti restano.
#
# Utenti (password "travelplanner-dev"):
#   amministratore  admin@travelplanner.local   tutti i gruppi (travel-planner, travel-planner-admin, immich, ...)
#   bea             bea-42499@example.com       gruppo travel-planner
#   ospite          ospite@travelplanner.local  nessun gruppo: Authelia non lo fa entrare
# Authelia: https://127.0.0.1:9091 (certificato autofirmato da accettare nel browser); lldap: http://localhost:17170;
# email di Authelia (codici per registrare le passkey): http://localhost:8026.
# Con DEV_POLICY=two_factor l'accesso chiede password e passkey come in produzione (predefinito: solo password).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
# Servizi dichiarati: Travel Planner e, per l'accesso a Immich di sviluppo (immich-dev.sh), Immich.
export EDGE_SERVICES="${EDGE_SERVICES:-edge/service.toml,edge/immich.toml}"
export EDGE_COMPOSE_FILE="$ROOT/infra/docker-compose.dev.yml"
exec "$ROOT/infra/edge/dev.sh"
