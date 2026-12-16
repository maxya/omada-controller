#!/usr/bin/env bash
# Run against a newly initialized database with the controller stopped.
set -euo pipefail
cd "$(dirname "$0")/.."
dump=${1:?Supply a completed backups/mongodb/<timestamp> directory}
[[ -f "$dump/.complete" ]] || { echo "Incomplete or missing dump" >&2; exit 1; }
compose=(docker compose --env-file .env -f "compose/docker-compose.${OMADA_MODE:-host}.yml")
running=$("${compose[@]}" ps --status running -q omada-controller)
[[ -z "$running" ]] || { echo "Stop the controller first" >&2; exit 1; }

(cd "$dump" && sha256sum --check --quiet .checksums)
[[ -s "$dump/.inventory" && -d "$dump/omada" ]] || { echo "Missing Omada data" >&2; exit 1; }
databases=(omada)
if [[ -d "$dump/omada_data" ]]; then databases+=(omada_data); fi

# Execute with the credentials of the running server. Never copy admin users or roles.
mongo_eval() {
  # shellcheck disable=SC2016
  "${compose[@]}" exec -T mongodb bash -ec '
    mongosh --quiet -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" \
      --authenticationDatabase admin --eval "void (() => { $1 })()"
  ' -- "$1"
}
mongo_eval 'for (const name of ["omada","omada_data"]) {
  if (db.getSiblingDB(name).getCollectionNames().length) throw Error("Nonempty target: " + name)
}'

restore=$(cat <<'SCRIPT'
set -eu
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
tar -xf - -C "$dir"
mongorestore --stopOnError --nsInclude="omada.*" --nsInclude="omada_data.*" \
  -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" \
  --authenticationDatabase admin "$dir"
SCRIPT
)
tar -C "$dump" -cf - "${databases[@]}" | "${compose[@]}" exec -T mongodb bash -c "$restore"
mongo_eval "$(cat mongodb/inventory.js)" | diff -u "$dump/.inventory" -
echo "OK: restored collection counts and indexes match the backup"
