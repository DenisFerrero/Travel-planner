#!/usr/bin/env bash
# Accesso di sviluppo: quello comune di homelab-edge (kit/dev.sh), clonato accanto a questo repository
# (Projects/homelab-edge). Genera configurazione e segreti in ../homelab-edge/kit/data/dev, avvia lldap, Authelia e
# Mailpit e crea gruppi e utenti di prova per tutti i progetti clonati lì accanto. Si può rilanciare: segreti, utenti
# e passkey esistenti restano.
#
# Utenti (password "travelplanner-dev"):
#   amministratore  admin@travelplanner.local   tutti i gruppi (travel-planner, travel-planner-admin, immich, ...)
#   bea             bea-42499@example.com       i gruppi di accesso (travel-planner, immich, ...), nessun amministratore
#   ospite          ospite@travelplanner.local  nessun gruppo: Authelia non lo fa entrare
# Authelia: https://127.0.0.1:9091 (certificato autofirmato da accettare nel browser); lldap: http://localhost:17170;
# email di Authelia (codici per registrare le passkey): http://localhost:8026.
# Con DEV_POLICY=two_factor l'accesso chiede password e passkey come in produzione (predefinito: solo password).
# Altra cartella di homelab-edge: HOMELAB_EDGE_DIR.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
EDGE="${HOMELAB_EDGE_DIR:-$ROOT/../homelab-edge}"
if [[ ! -x "$EDGE/kit/dev.sh" ]]; then
  echo "homelab-edge non trovato in $EDGE: clonalo accanto a Travel-planner (docs/sviluppo.md)" >&2
  echo "o indica la cartella con HOMELAB_EDGE_DIR." >&2
  exit 1
fi
exec "$EDGE/kit/dev.sh"
