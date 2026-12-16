#!/usr/bin/env bash
# Keep make up from silently starting a blank database after a checkout update.
set -euo pipefail
cd "$(dirname "$0")/.."
compose=(docker compose --env-file .env -f compose/docker-compose.host.yml)
image=$("${compose[@]}" config --images mongodb)
if [[ "$image" == mongo:8.2* ]]; then
  echo "MongoDB 8.2 is retired. Follow docs/backup-restore.md before starting." >&2
  exit 1
fi
project=$("${compose[@]}" config --format json | jq -er .name)
volumes=$(docker volume ls --format '{{.Name}}')
if grep -Fxq "${project}_omada-mongo-data" <<< "$volumes" &&
   ! grep -Fxq "${project}_omada-mongo-data-8-3" <<< "$volumes"; then
  echo "Legacy MongoDB volume found. Migrate first using docs/backup-restore.md." >&2
  exit 1
fi
