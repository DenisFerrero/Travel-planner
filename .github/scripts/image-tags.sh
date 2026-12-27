#!/usr/bin/env bash
# Tag delle immagini oltre a quello esatto, uno per riga: "latest", "X" e "X.Y", ognuno solo se il tag indicato è la
# versione stabile più alta della sua serie. Niente per le pre-release. Un tag di un'altra forma ferma la pipeline.
# Uso: <elenco dei tag del repository> | image-tags.sh vX.Y.Z[-rc.N]
set -euo pipefail
tag="${1:?Indica il tag}"
number='(0|[1-9][0-9]*)'
# L'elenco si legge anche se non serve: uscendo prima, chi lo scrive trova la pipe chiusa e con pipefail il passo fallisce.
if [[ "$tag" =~ ^v$number\.$number\.$number-rc\.[1-9][0-9]?$ ]]; then cat > /dev/null; exit 0; fi
if ! [[ "$tag" =~ ^v$number\.$number\.$number$ ]]; then
  echo "::error::$tag non è vMAGGIORE.MINORE.PATCH né vMAGGIORE.MINORE.PATCH-rc.N" >&2
  exit 1
fi
major="${BASH_REMATCH[1]}"
minor="${BASH_REMATCH[2]}"
stable="$( { cat; echo "$tag"; } | grep -E "^v$number\.$number\.$number$" | sort -uV)"
highest() { grep -E "$1" <<< "$stable" | tail -n 1; }
if [[ "$(highest '^v')" == "$tag" ]]; then echo latest; fi
if [[ "$(highest "^v$major\.")" == "$tag" ]]; then echo "$major"; fi
if [[ "$(highest "^v$major\.$minor\.")" == "$tag" ]]; then echo "$major.$minor"; fi
