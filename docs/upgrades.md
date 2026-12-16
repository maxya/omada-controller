# Omada Upgrades

For MongoDB 8.2, complete the [database migration](backup-restore.md#move-from-mongodb-82-to-83) separately.
For Linux controllers, the manifest starts at 6.2.14.11, the fix for
[TP-Link CVE-2026-84941](https://support.omadanetworks.com/us/document/133722/).
If you pinned 6.2.10.17, update the version, URL and checksum together.

Safe controller upgrade flow:

1. Read TP-Link release notes.
2. Confirm device firmware compatibility.
3. Export an Omada UI backup.
4. Run `make backup`.
5. For a network build, copy only `OMADA_VERSION`, `OMADA_URL`, and `OMADA_SHA256` from the updated `.env.example` into your existing `.env`. Clear any stale `OMADA_ARTIFACT_PATH`. For an offline build, stage the matching archive and set its filename instead. Preserve database credentials, networking and port settings.
6. Run `make build`.
7. For an already running host-mode stack, replace only the controller. `make up` checks for free ports and can fail while the old controller is listening.

   ```sh
   docker compose --env-file .env -f compose/docker-compose.host.yml up -d --no-deps --wait omada-controller
   make smoke
   ```

8. Verify login, sites, devices, adoption status, and logs.
9. Keep the previous image tag and backups until the site has run cleanly for at least 24 hours.

Do not auto-upgrade controller major versions. Watchtower is represented only as a disabled monitor-only example.

## Version Pinning

Pin `OMADA_VERSION` and use an explicit TP-Link download URL. Avoid `latest`-style workflows for the controller because Omada upgrades can change database state and device compatibility.

## After Upgrade

Verify:

- Controller login works.
- Sites and device inventory are present.
- Devices remain adopted.
- Logs do not show MongoDB authentication or migration errors.
- Automatic backups are still configured in the Omada UI.
