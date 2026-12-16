# Omada Backup And Restore

Use two backup layers:

- Omada UI automatic backups for application-level recovery.
- Authenticated MongoDB dumps for disaster recovery.

## Backup

`make backup` stops the Omada controller, runs `mongodump` with the dedicated MongoDB backup user, restarts the controller, and retains the newest `BACKUP_RETENTION_COUNT` dump directories.

Backups are written under:

```text
backups/mongodb/<timestamp>/
```

The default flow intentionally stops the controller to avoid dumping while Omada is writing.

Before upgrades or major configuration changes, also export a backup from the Omada UI. The UI backup is the easiest way to restore sites, devices, and controller configuration into a clean install.

## Move from MongoDB 8.2 to 8.3

**Before running Compose up**, export an Omada UI backup, save the current revision and
securely copy your `.env`. Keep the same controller build, project name, credentials
and controller data during this migration. Schedule downtime and stop other writers.
Allow space for the original volumes, a full dump, new volumes and a temporary copy
of both application databases in the target container.

Keep the original 8.2 volumes intact for rollback. The new Compose files append `-8-3` to the
MongoDB data and config volume names. The legacy overlay selects the original pair
and 8.2 for export and rollback only. Do not use `down -v` or prune volumes.
The Make startup checks catch stale 8.2 settings and a missing target alongside
legacy data. Direct Compose commands bypass those checks.

[MongoDB limits cross-version restore guarantees](https://www.mongodb.com/docs/database-tools/mongodump/mongodump-behavior/),
especially for metadata. Rehearse with a copy of your data first. If the checks
fail, keep the original volumes and use the UI export for recovery on a clean
installation. See [kernel compatibility](configuration.md#mongodb-and-linux-kernel-619).

### 1. Capture a stopped-controller dump

Run from the updated repository root in Bash with the original database running.
For bridge mode substitute `bridge` for `host`. Keep the same shell for all steps.
Stop on any error. Verify the running image and mounts in `ps` and `inspect` before
continuing. If the stack is down, verify that both original volumes exist before
starting just MongoDB with `"${old[@]}" up -d --wait mongodb`.

```bash
export OMADA_MODE=host
stack=(docker compose --env-file .env -f "compose/docker-compose.$OMADA_MODE.yml")
old=("${stack[@]}" -f compose/profiles/legacy-mongo.yml)
"${old[@]}" ps
docker inspect --format '{{.Config.Image}} {{range .Mounts}}{{.Name}} {{end}}' "$("${old[@]}" ps -q mongodb)"
docker pull mongo:8.3
"${old[@]}" stop omada-controller
mkdir -p backups/mongodb
MONGO_IMAGE=mongo:8.2 "${old[@]}" -f compose/profiles/backup.yml run --rm --no-deps \
  --user "$(id -u):$(id -g)" mongodb-backup
```

Use the exact timestamp printed by the successful job. Keep a protected off-host
copy outside backup retention. Full dumps contain sensitive data including user
records. Verify the checksums before taking the source down.

```bash
dump=backups/mongodb/REPLACE_WITH_TIMESTAMP
test -s "$dump/.inventory" && test -f "$dump/.complete" && (cd "$dump" && sha256sum -c .checksums)
```

### 2. Restore into fresh volumes

After verification, run `"${old[@]}" down`. Set `MONGO_IMAGE=mongo:8.3` in `.env`
and clear any shell override. Check that neither new volume exists before first use.
If either exists, investigate before proceeding. Do not reuse a partial restore.

```bash
unset MONGO_IMAGE
"${stack[@]}" config --images mongodb
docker volume ls --format '{{.Name}}' | grep 'omada-mongo-' || true
"${stack[@]}" up -d --wait mongodb
./scripts/restore-mongodb.sh "$dump"
```

The helper requires a completed dump from this revision. It checks SHA256,
rejects populated application databases and restores only `omada` and `omada_data`.
The standard initialization scripts recreate accounts from `.env`. Custom users,
roles and other databases require separate handling. The helper compares collection
names, document counts and index definitions with the source before reporting success.

### 3. Check the controller or roll back

Only after a clean comparison, run `"${stack[@]}" up -d --no-build` and then
`make smoke` once Omada is ready. Sign in, check sites, adopted devices, history
and logs, then run `make backup` and verify the new dump. Keep both original
volumes and the off-host backups until acceptance.

To roll back, stop the target with `"${stack[@]}" down`, restore the saved
`.env` and run `"${old[@]}" up -d --no-build` with the original controller
image. Verify the original mounts, login and inventory again. Writes made on
8.3 after cutover will be absent on 8.2. Use rollback only for temporary recovery.

## Restore drill

For same-version disaster recovery, start only MongoDB in an isolated clean stack
and run `./scripts/restore-mongodb.sh backups/mongodb/<timestamp>` before starting
Omada. Keep the original controller data and credentials available.

Run `./tests/mongo-migration.sh` with the default controller image built locally,
Docker Compose 2.24.4+ and curl. It uses a temporary project, loopback HTTPS,
synthetic records and disposable volumes. It does not exercise physical adoption
or a configured site's admin login.

On Linux 7.3.7-arch1-1, the drill passed with Omada 6.3.0.111 and MongoDB
8.2.11 → 8.3.18. It verified both application databases, rejected a missing
BSON file and a populated destination, checked HTTPS after backup and restart,
and reopened the original 8.2 volumes to compare the rollback data.

## Password Rotation

MongoDB image init variables only apply to empty `/data/db`. Changing `.env` after first boot does not update existing users.

Use:

```sh
make rotate-mongo-password USER=omada NEW_PASSWORD='new-secret'
make rotate-mongo-password USER=omada_backup NEW_PASSWORD='new-backup-secret'
```
