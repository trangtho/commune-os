#!/bin/sh
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
# Real PostgreSQL and volume round trip using production backup/restore scripts, but only fixture services.
set -eu
cd "$(dirname "$0")/../../.."
docker info >/dev/null
umask 077
mkdir -p backups
WORK=$(mktemp -d backups/restore-test.XXXXXXXX)
PROJECT="communeos-restore-test-$(basename "$WORK" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9')"
# Do not inherit the normal .env, compose overlays, profiles or project name.
: > "$WORK/empty.env"
COMPOSE="docker compose --env-file $WORK/empty.env -f core/backup/tests/compose.yml -p $PROJECT"
export COMPOSE
export COMPOSE_PROFILES=
export EXTRA_BACKUP_VOLUMES='extra:/data:extra-data.tgz'
export BACKUP_QUIESCE_SERVICES=extra
export BACKUP_DIR="$WORK/snapshots"
export CONFIRM=co RESTORE_START=khong
# Refuse to touch even a coincidentally existing test project.
[ -z "$(docker ps -aq --filter "label=com.docker.compose.project=$PROJECT")" ]
[ -z "$(docker volume ls -q --filter "label=com.docker.compose.project=$PROJECT")" ]
[ -z "$(docker network ls -q --filter "label=com.docker.compose.project=$PROJECT")" ]
cleanup() {
  code=$?
  trap - EXIT
  if [ "$code" -ne 0 ]; then
    $COMPOSE ps -a >&2 || true
    $COMPOSE logs --no-color --tail=50 >&2 || true
    echo "Fixture failed; test archives/logs retained at $WORK" >&2
  fi
  if ! $COMPOSE down -v --remove-orphans; then
    echo "Could not clean isolated project $PROJECT" >&2
    exit 1
  fi
  if [ "$code" -eq 0 ]; then rm -rf "$WORK"; fi
  exit "$code"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
$COMPOSE up -d --wait --wait-timeout 180 db storage orchestrator citizen extra
# Avoid the production app schema entirely; use distinguishable sentinels in all three databases.
for db in keycloak flowable; do
  $COMPOSE exec -T db createdb -U postgres "$db"
done
sql() { $COMPOSE exec -T db psql -X -U postgres -d "$1" -v ON_ERROR_STOP=1 -Atc "$2"; }
for db in communeos_restore_test keycloak flowable; do
  sql "$db" "CREATE TABLE restore_probe (value text NOT NULL); INSERT INTO restore_probe VALUES ('original-$db');"
done
for entry in storage:/data orchestrator:/keys citizen:/app/storage extra:/data; do
  svc=${entry%%:*}; path=${entry#*:}
  $COMPOSE exec -T "$svc" sh -ec 'printf "%s" "$2" > "$1/probe"' sh "$path" "original-$svc"
done
sh core/backup/backup.sh
# Exactly one backup created under the isolated test directory.
set -- "$BACKUP_DIR"/*
[ "$#" -eq 1 ] && [ -d "$1" ]
SNAP=$1
for file in communeos_restore_test.dump keycloak.dump flowable.dump storage-data.tgz signing-keys.tgz citizen-app-storage.tgz extra-data.tgz MANIFEST.txt SHA256SUMS; do
  [ -s "$SNAP/$file" ] || { echo "Missing fixture backup file: $file" >&2; exit 1; }
done
# Mutate the current installation after the backup.
for db in communeos_restore_test keycloak flowable; do
  sql "$db" "UPDATE restore_probe SET value='changed-$db'"
done
for entry in storage:/data orchestrator:/keys citizen:/app/storage extra:/data; do
  svc=${entry%%:*}; path=${entry#*:}
  $COMPOSE exec -T "$svc" sh -ec 'printf "%s" "$2" > "$1/probe"; touch "$1/after-backup"' sh "$path" "changed-$svc"
done
assert_unchanged() {
  for db in communeos_restore_test keycloak flowable; do
    [ "$(sql "$db" 'SELECT value FROM restore_probe')" = "changed-$db" ]
  done
  for entry in storage:/data orchestrator:/keys citizen:/app/storage extra:/data; do
    svc=${entry%%:*}; path=${entry#*:}
    [ "$( $COMPOSE exec -T "$svc" cat "$path/probe" )" = "changed-$svc" ]
    $COMPOSE exec -T "$svc" test -f "$path/after-backup"
  done
}
# Corrupted archive must be refused before stopping or replacing anything.
cp -R "$SNAP" "$WORK/corrupt"
printf x >> "$WORK/corrupt/storage-data.tgz"
if sh core/backup/restore.sh "$WORK/corrupt"; then
  echo 'Corrupted backup unexpectedly restored' >&2; exit 1
fi
assert_unchanged
# Even a self-consistent checksum manifest must not allow a missing required database.
cp -R "$SNAP" "$WORK/missing-db"
rm "$WORK/missing-db/flowable.dump" "$WORK/missing-db/SHA256SUMS"
python3 core/backup/checksums.py write "$WORK/missing-db"
if sh core/backup/restore.sh "$WORK/missing-db"; then
  echo 'Incomplete database backup unexpectedly restored' >&2; exit 1
fi
assert_unchanged
# Restore the valid backup and verify actual data, not only return codes.
sh core/backup/restore.sh "$SNAP"
for db in communeos_restore_test keycloak flowable; do
  [ "$(sql "$db" 'SELECT value FROM restore_probe')" = "original-$db" ]
done
$COMPOSE up -d --wait --wait-timeout 180 storage orchestrator citizen extra
for entry in storage:/data orchestrator:/keys citizen:/app/storage extra:/data; do
  svc=${entry%%:*}; path=${entry#*:}
  [ "$( $COMPOSE exec -T "$svc" cat "$path/probe" )" = "original-$svc" ]
  $COMPOSE exec -T "$svc" test ! -e "$path/after-backup"
done
echo 'PASS: real database/volume round trip, tamper rejection, missing-database rejection'
