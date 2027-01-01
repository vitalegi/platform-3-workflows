#!/bin/bash
# Test di cleanup-images.yml senza GitHub: esegue lo script del workflow con un finto "gh" che elenca le versioni e
# registra le cancellazioni. Uso: scripts/test-cleanup-images.sh (exit 0 se tutti i casi passano; serve python3 con PyYAML).
set -uo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failed=0

python3 - >"$tmp/step.sh" <<'PY'
import yaml
steps = yaml.safe_load(open(".github/workflows/cleanup-images.yml"))["jobs"]["cleanup"]["steps"]
print(steps[0]["run"])
PY

mkdir "$tmp/bin"
cat >"$tmp/bin/gh" <<'SH'
#!/bin/bash
# DELETE: registra il percorso; elenco: il file dell'immagine, filtrato con il vero --jq dello script
echo "$*" >>"$CALLS"
if [[ "$*" == *"--method DELETE"* ]]; then
  last="${!#}"
  [ "${FAIL_DELETE:-}" != "${last##*/}" ]; exit
fi
path=$(grep -oE 'users/[^ ]+' <<<"$*")
image=$(cut -d/ -f5 <<<"$path")
[ -f "$FIXTURES/$image.json" ] || { echo "HTTP 404" >&2; exit 1; }
while [ "$1" != "--jq" ]; do shift; done
jq -r "$2" "$FIXTURES/$image.json"
SH
chmod +x "$tmp/bin/gh"

# versions <immagine> <n>: n versioni con id 1..n, la n è la più recente; l'elenco è in disordine
versions() {
  seq "$2" | jq -s '[.[] | {id: ., created_at: ("2026-12-" + (if . < 10 then "0" else "" end) + tostring + "T00:00:00Z"),
    metadata: {container: {tags: ["0.0." + tostring]}}}] | sort_by(.id % 3)' >"$tmp/$1.json"
}

run() { # run <immagini> <keep> <dry-run>
  : >"$tmp/calls"
  PATH="$tmp/bin:$PATH" CALLS="$tmp/calls" FIXTURES="$tmp" OWNER=tizio IMAGES="$1" KEEP="$2" DRY_RUN="$3" \
    bash -e "$tmp/step.sh" >"$tmp/out" 2>&1
}
deleted() { grep -- '--method DELETE' "$tmp/calls" | sed 's|.*/container/||; s|/versions/|:|' | sort -V | paste -sd' '; }
check() { # check <descrizione> <atteso> <ottenuto>
  if [ "$2" = "$3" ]; then echo "ok $1"; else echo "KO $1: atteso [$2], ottenuto [$3]"; cat "$tmp/out"; failed=1; fi
}

versions app-be 8; versions app-fe 6; versions pochi 5

run "app-be app-fe" 5 false; code=$?
check "restano le 5 più recenti di ogni immagine" "app-be:1 app-be:2 app-be:3 app-fe:1" "$(deleted)"
check "exit 0" 0 "$code"

run "pochi" 5 false; code=$?
check "niente da cancellare con 5 versioni" "0 " "$code $(deleted)"

run "app-be" 5 true; code=$?
check "dry-run non cancella" "0 " "$code $(deleted)"
check "dry-run elenca le versioni" 3 "$(grep -c '0\.0\.[123]\b' "$tmp/out")"

run "manca app-fe" 5 false; code=$?
check "un elenco fallito non ferma le altre immagini e dà errore" "1 app-fe:1" "$code $(deleted)"

FAIL_DELETE=2 run "app-be" 5 false; code=$?
check "una cancellazione fallita non ferma le altre e dà errore" "1 app-be:1 app-be:2 app-be:3" "$code $(deleted)"
check "una cancellazione fallita indica il ruolo da controllare" 1 "$(grep -c 'ruolo Admin' "$tmp/out")"
run "app-be" 5 false
check "nessun suggerimento se va tutto bene" 0 "$(grep -c 'ruolo Admin' "$tmp/out")"

for keep in 0 -1 x ""; do
  run "app-be" "$keep" false; code=$?
  check "keep='$keep' rifiutato senza chiamate" "1 0" "$code $(wc -l <"$tmp/calls")"
done
run "../altro" 5 false; code=$?
check "nome non valido rifiutato senza chiamate" "1 0" "$code $(wc -l <"$tmp/calls")"
run " " 5 false; code=$?
check "nessuna immagine: errore" "1 0" "$code $(wc -l <"$tmp/calls")"

exit "$failed"
