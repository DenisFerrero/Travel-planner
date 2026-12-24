# Lettura di .env.production (o .env) negli script, come la fa docker compose: KEY=VALUE con valori anche senza
# virgolette e con spazi (MAP_ATTRIBUTION=© OpenStreetMap), commenti dopo " #", variabili delle righe precedenti
# ($DOMAIN, ${DOMAIN}, ${DOMAIN:-predefinito}, ${DOMAIN-predefinito}, ma non una dentro l'altra; $$ è un dollaro).
# "source" non va bene: per bash "OpenStreetMap" sarebbe un comando e lo script si ferma.
#   source "$ROOT/infra/scripts/lib/env.sh"
#   load_env "$ENV_FILE"      esporta tutte le variabili del file

# Sostituisce le variabili in $1, da sinistra a destra: quello che entra non si interpreta di nuovo.
expand_env() {
  local rest="$1" out="" value
  local plain='^([^$]*)\$(.*)$' braces='^\{([A-Za-z_][A-Za-z0-9_]*)((:?-)([^}]*))?\}(.*)$' name='^([A-Za-z_][A-Za-z0-9_]*)(.*)$'
  while [[ "$rest" =~ $plain ]]; do
    out+="${BASH_REMATCH[1]}"
    rest="${BASH_REMATCH[2]}"
    if [[ "$rest" =~ $braces ]]; then
      local key="${BASH_REMATCH[1]}" operator="${BASH_REMATCH[3]}" fallback="${BASH_REMATCH[4]}"
      rest="${BASH_REMATCH[5]}"
      value="${!key-}"
      if [[ "$operator" == ":-" && -z "$value" ]] || [[ "$operator" == "-" && -z "${!key+x}" ]]; then
        value="$(expand_env "$fallback")"
      fi
      out+="$value"
    elif [[ "$rest" =~ $name ]]; then
      local key="${BASH_REMATCH[1]}"
      rest="${BASH_REMATCH[2]}"
      out+="${!key-}"
    else
      out+='$'
      rest="${rest#\$}"
    fi
  done
  printf '%s' "$out$rest"
}

load_env() {
  local line key value
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    [[ "$line" =~ ^[[:space:]]*(#|$) ]] && continue
    [[ "$line" =~ ^[[:space:]]*(export[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]] || continue
    key="${BASH_REMATCH[2]}"
    value="${BASH_REMATCH[3]}"
    value="${value#"${value%%[![:space:]]*}"}"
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
      value="$(expand_env "$value")"
    fi
    export "$key=$value"
  done < "$1"
}
