# MongoDB

The default stack uses the official `mongo:8.3` image (override the tag with `MONGO_IMAGE` in `.env`) with authentication enabled. Initialization scripts under `mongodb/init/` run only when `/data/db` is empty.

Changing passwords in `.env` after first boot does not update existing MongoDB users. Use `make rotate-mongo-password USER=omada` or `USER=omada_backup` so MongoDB and local configuration are changed together.

Host mode uses a private Docker bridge without publishing a MongoDB port.
[Move existing 8.2 installations to fresh 8.3 volumes](../docs/backup-restore.md#move-from-mongodb-82-to-83).
