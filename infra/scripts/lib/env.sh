# Lettura di .env.production (o .env) negli script, come la fa docker compose: KEY=VALUE con valori anche senza
# virgolette e con spazi (WATCHTOWER_SCHEDULE=0 0 4 * * *, EDGE_NAME=Travel Planner), commenti dopo " #",
# ${VAR} delle righe precedenti (TRAVEL_PLANNER_HOST=${DOMAIN}). "source" non va bene: per bash quelle righe sono
# comandi ("0", "Planner") e lo script si ferma.
#   source "$ROOT/infra/scripts/lib/env.sh"
#   load_env "$ENV_FILE"      esporta tutte le variabili del file

load_env() {
  local line key value ref guard
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    [[ "$line" =~ ^[[:space:]]*(#|$) ]] && continue
    [[ "$line" =~ ^[[:space:]]*(export[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]] || continue
    key="${BASH_REMATCH[2]}"
    value="${BASH_REMATCH[3]}"
    if [[ "$value" =~ ^\'(.*)\'[[:space:]]*(#.*)?$ ]]; then
      # Tra apici singoli: letterale.
      value="${BASH_REMATCH[1]}"
    else
      if [[ "$value" =~ ^\"(.*)\"[[:space:]]*(#.*)?$ ]]; then
        value="${BASH_REMATCH[1]}"
      else
        value="${value%%[[:space:]]#*}"
        value="${value%"${value##*[![:space:]]}"}"
      fi
      guard=0
      while [[ "$value" =~ \$\{([A-Za-z_][A-Za-z0-9_]*)\} ]] && (( guard++ < 20 )); do
        ref="${BASH_REMATCH[1]}"
        value="${value//"\${$ref}"/"${!ref:-}"}"
      done
    fi
    export "$key=$value"
  done < "$1"
}
