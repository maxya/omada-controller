# Configuration

Supported environment variables are listed in `.env.example`.

Important variables:

- `OMADA_VERSION`: controller version to build and tag.
- `OMADA_URL`: official TP-Link Omada Linux `.tar.gz` artifact URL.
- `OMADA_SHA256`: optional trusted checksum.
- `OMADA_ARTIFACT_PATH`: optional staged artifact under `artifacts/`.
- `OMADA_MONGODB_URI`: set by Compose for normal use.
- `JAVA_MIN_HEAP` and `JAVA_MAX_HEAP`: used by the entrypoint to build the Java command.
- `MONGO_CACHE_GB`: WiredTiger cache cap.
- `MONGO_IMAGE`: MongoDB image tag, default `mongo:8.3`.
- `OMADA_MANAGE_HTTPS_PORT`: login/management HTTPS port.

### MongoDB and Linux kernel 6.19+

Some 8.3 builds refuse to start on newer Linux kernels due to a [TCMalloc/rseq incompatibility](https://jira.mongodb.org/browse/SERVER-121912).
Pull the current 8.3 patch and test it on the intended host before cutover. We verified
8.3.18 on Linux 7.3.7-arch1-1. If startup fails, check the [kernel fix](https://jira.mongodb.org/browse/SERVER-125742)
and update the host kernel or MongoDB patch before proceeding.

[TP-Link supports MongoDB v8](https://support.omadanetworks.com/en/document/13088/) for this controller. The guide does not list v9.
The [MongoDB Server lifecycle](https://www.mongodb.com/legal/support-policy/lifecycles) lists
October 31, 2029 for 8.3 and July 31, 2026 for 8.2. These dates are for self-managed servers. Atlas Auto Upgrade uses a separate schedule. [Migrate existing 8.2 data](backup-restore.md#move-from-mongodb-82-to-83)
before using the new defaults.

## Artifact Settings

Set `OMADA_URL` to the official TP-Link Omada Software Controller Linux `.tar.gz` download. Set `OMADA_SHA256` when you have a trusted checksum. For offline builds, place the artifact in `artifacts/` and set `OMADA_ARTIFACT_PATH`.

## Runtime Settings

The Compose files set `OMADA_MONGODB_URI` for normal deployments. Change it only when using a separately managed MongoDB instance.

Java heap settings are controlled by `JAVA_MIN_HEAP` and `JAVA_MAX_HEAP`. MongoDB memory use is controlled separately by `MONGO_CACHE_GB`.

## Port Settings

Host mode uses the host network, so configured Omada ports must be available on the Docker host. Bridge mode publishes the standard Omada ports from the container to the host.
