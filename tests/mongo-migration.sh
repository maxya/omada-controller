#!/usr/bin/env bash
# Requires the locally built default Omada image and Docker Compose 2.24.4+.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
export COMPOSE_PROJECT_NAME="omada-drill-${tmp##*.}"
COMPOSE_PROJECT_NAME=${COMPOSE_PROJECT_NAME,,}
cp -r compose mongodb scripts "$tmp/"
cp .env.example "$tmp/.env"
cd "$tmp"
set -a
# shellcheck disable=SC1091
source .env
set +a
mkdir -p certs backups/mongodb
cat > drill.yml <<'YAML'
services:
  omada-controller:
    ports: !override ["127.0.0.1::8043"]
  mongodb:
    healthcheck:
      interval: 2s
      start_interval: 2s
YAML
export OMADA_MODE=bridge
base=(docker compose --env-file .env -f compose/docker-compose.bridge.yml -f drill.yml)
legacy=("${base[@]}" -f compose/profiles/legacy-mongo.yml)
cleanup() {
  "${base[@]}" down -v
  "${legacy[@]}" down -v
  rm -rf "$tmp"
}
trap cleanup EXIT
query() {
  # shellcheck disable=SC2016
  "${base[@]}" exec -T mongodb bash -ec '
    mongosh --quiet -u "$OMADA_MONGO_USER" -p "$OMADA_MONGO_PASSWORD" --authenticationDatabase omada --eval "$1"
  ' -- "$1"
}
login() {
  local addr
  addr=$("${base[@]}" port omada-controller 8043)
  curl -kfsS --retry 60 --retry-all-errors --retry-delay 2 --max-time 5 "https://$addr/login" -o /dev/null 2>/dev/null
  echo "Login endpoint responded"
}
"${legacy[@]}" up --no-build -d
login
"${legacy[@]}" stop omada-controller
query 'print(db.version())
if (!db.version().startsWith("8.2.")) throw Error("Wrong source")
for (const name of ["omada", "omada_data"]) {
  const c = db.getSiblingDB(name).migration_probe
  c.insertOne({_id: 1, value: name})
  c.createIndex({value: 1}, {unique: true})
}'
snapshot='for (const name of ["omada", "omada_data"]) {
  const d = db.getSiblingDB(name)
  for (const key of d.getCollectionNames().sort()) {
    const c = d.getCollection(key)
    print(name, key, c.countDocuments({}), JSON.stringify(c.getIndexes().sort((a,b) => a.name.localeCompare(b.name))))
  }
  if (d.migration_probe.findOne({_id:1}).value !== name) throw Error(name)
}'
query "$snapshot" > before
MONGO_IMAGE=mongo:8.2 "${legacy[@]}" -f compose/profiles/backup.yml run --rm --no-deps --user "$(id -u):$(id -g)" mongodb-backup
"${legacy[@]}" down
"${base[@]}" up -d --wait mongodb
query 'print(db.version())
if (!db.version().startsWith("8.3.")) throw Error("Wrong target")'
dump=(backups/mongodb/*)
probe="${dump[0]}/omada/migration_probe.bson"
mv "$probe" "$probe.saved"
if scripts/restore-mongodb.sh "${dump[0]}"; then exit 1; fi
mv "$probe.saved" "$probe"
scripts/restore-mongodb.sh backups/mongodb/*
query "$snapshot" > after
diff -u before after
wc -l after
if scripts/restore-mongodb.sh backups/mongodb/*; then exit 1; fi
"${base[@]}" up --no-build -d
login
scripts/backup.sh
login
test "$(find backups -name .complete | wc -l)" -eq 2
"${base[@]}" down
"${legacy[@]}" up -d --wait mongodb
query "$snapshot" > rollback
diff -u before rollback
echo "Migration drill passed"
