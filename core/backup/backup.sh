#!/bin/sh
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
#
# Sao lưu CommuneOS vào backups/<ngày-giờ>/ (gọi bằng: make backup).
#   communeos.dump, keycloak.dump, flowable.dump  pg_dump dạng custom, nhất quán khi hệ thống đang chạy
#   storage-data.tgz                               kho đối tượng SeaweedFS (giấy tờ hồ sơ, hồ dữ liệu Parquet)
#   <dịch vụ>-app-storage.tgz                      thư mục tệp riêng của ứng dụng (volume gắn vào /app/storage, nếu có)
#   MANIFEST.txt, SHA256SUMS                       thông tin bản sao lưu và mã băm để kiểm tra khi khôi phục
# Không sao lưu mô hình AI (tải lại được) và tệp .env (giữ riêng, chứa mật khẩu).
# Bản sao lưu chứa dữ liệu cá nhân: cất ở nơi an toàn, không đưa lên kho mã (backups/ đã có trong .gitignore).
set -eu
umask 077
COMPOSE="${COMPOSE:-docker compose}"
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
ROOT="${BACKUP_DIR:-backups}"
DEST="$ROOT/$(date +%Y%m%d-%H%M%S)"
# Optional overlays declare additional volumes and services to quiesce. A labelled extra
# volume must never be silently omitted by a base-only backup.
EXTRA_BACKUP_VOLUMES=${EXTRA_BACKUP_VOLUMES:-}
BACKUP_QUIESCE_SERVICES=${BACKUP_QUIESCE_SERVICES:-}
PROJECT=$($COMPOSE config --format json | python3 -c 'import json,sys; print(json.load(sys.stdin)["name"])')
REQUIRED=$(docker volume ls -q --filter "label=com.docker.compose.project=$PROJECT" --filter label=communeos.backup.required=true)
if [ -n "$REQUIRED" ] && [ -z "$EXTRA_BACKUP_VOLUMES" ]; then echo 'Optional storage detected: use the extension backup target.' >&2; exit 1; fi
COVERED=""
for entry in $EXTRA_BACKUP_VOLUMES; do
  svc=${entry%%:*}; rest=${entry#*:}; mount=${rest%%:*}
  id=$($COMPOSE ps -aq "$svc")
  [ -n "$id" ] || { echo "Missing extension service $svc" >&2; exit 1; }
  vol=$(docker inspect -f "{{range .Mounts}}{{if eq .Destination \"$mount\"}}{{.Name}}{{end}}{{end}}" "$id")
  [ -n "$vol" ] || { echo "Missing extension volume $svc:$mount" >&2; exit 1; }
  COVERED="$COVERED $vol"
done
for required in $REQUIRED; do
  case " $COVERED " in *" $required "*) ;; *) echo "Uncovered extension volume: $required" >&2; exit 1;; esac
done
BACKUP_RUNNING=""
if [ -n "$BACKUP_QUIESCE_SERVICES" ]; then
  RUNNING=$($COMPOSE ps --status running --services)
  for svc in $BACKUP_QUIESCE_SERVICES; do echo "$RUNNING" | grep -qx "$svc" && BACKUP_RUNNING="$svc $BACKUP_RUNNING" || true; done
  resume_extra() {
    for svc in $BACKUP_RUNNING; do
      $COMPOSE start "$svc" >/dev/null || return 1
      id=$($COMPOSE ps -q "$svc")
      [ -n "$id" ] || return 1
      n=0
      while :; do
        state=$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "$id") || return 1
        case "$state" in healthy|running) break;; exited|dead) return 1;; esac
        n=$((n+1)); [ "$n" -lt 60 ] || return 1; sleep 2
      done
    done
  }
  trap 'resume_extra || echo "WARNING: extension recovery failed; inspect services" >&2' EXIT
  # Caller orders storage last on stop; start in dependency order via compose up/start target.
  $COMPOSE stop $BACKUP_QUIESCE_SERVICES >/dev/null
fi
mkdir -p "$ROOT"
mkdir "$DEST"
DEST_ABS=$(cd "$DEST" && pwd)
MAIN_DB=$($COMPOSE exec -T db sh -c 'printf %s "$POSTGRES_DB"')

echo "Sao lưu vào $DEST"
for db in "$MAIN_DB" keycloak flowable; do
  $COMPOSE exec -T db sh -c "pg_dump -U \"\$POSTGRES_USER\" -Fc -d $db" > "$DEST/$db.dump"
  echo "  Cơ sở dữ liệu $db: $(du -h "$DEST/$db.dump" | cut -f1)"
done

# Tên volume thật (có tiền tố dự án) lấy từ container đang gắn volume đó.
volume_of() { # volume_of <dịch vụ> <thư mục trong container>
  id=$($COMPOSE ps -aq "$1")
  [ -n "$id" ] || { echo ""; return; }
  docker inspect -f "{{range .Mounts}}{{if eq .Destination \"$2\"}}{{.Name}}{{end}}{{end}}" "$id"
}
archive() { # archive <volume> <tệp>
  # Trả quyền sở hữu tệp cho người chạy lệnh (container chạy bằng root).
  docker run --rm -v "$1":/data:ro -v "$DEST_ABS":/out node:22.22.3-alpine3.22 \
    sh -c "tar czf /out/$2 -C /data . && chown $(id -u):$(id -g) /out/$2"
  echo "  Volume $1: $(du -h "$DEST/$2" | cut -f1)"
}

STORAGE=$(volume_of storage /data)
if [ -n "$STORAGE" ]; then
  # Dừng kho đối tượng vài giây để bản sao nhất quán.
  $COMPOSE stop storage >/dev/null
  archive "$STORAGE" storage-data.tgz || { $COMPOSE start storage >/dev/null; exit 1; }
  $COMPOSE start storage >/dev/null
fi
# Khóa ký số sổ ghi nhận (core/orchestrator): mất khóa thì không kiểm được các mốc đã ký.
KEYS=$(volume_of orchestrator /keys)
[ -n "$KEYS" ] && archive "$KEYS" signing-keys.tgz
# Generic explicit extension volume entries: service:mount:archive-name (no spaces).
for entry in $EXTRA_BACKUP_VOLUMES; do
  svc=${entry%%:*}; rest=${entry#*:}; mount=${rest%%:*}; filename=${rest#*:}
  case "$filename" in */*|*..*|'') exit 1;; esac
  vol=$(volume_of "$svc" "$mount")
  [ -n "$vol" ] || { echo "Missing extra volume $svc:$mount" >&2; exit 1; }
  archive "$vol" "$filename"
done
# Ứng dụng có thư mục tệp riêng (quy ước: volume gắn vào /app/storage), ví dụ tệp cũ của một ứng dụng trước khi có kho
# đối tượng. Không liệt kê tên dịch vụ: dò mọi dịch vụ của dự án.
for svc in $($COMPOSE config --services); do
  vol=$(volume_of "$svc" /app/storage)
  [ -n "$vol" ] && archive "$vol" "$svc-app-storage.tgz"
done

{
  echo "CommuneOS - bản sao lưu"
  echo "Thời điểm: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "Mã nguồn: $(git rev-parse --short HEAD 2>/dev/null || echo 'không rõ')"
  echo "Cơ sở dữ liệu chính: $MAIN_DB"
  echo "Ảnh db: $(docker inspect -f '{{.Config.Image}}' "$($COMPOSE ps -q db)" 2>/dev/null)"
  echo "Extra volumes: $EXTRA_BACKUP_VOLUMES"
  echo "Không gồm: mô hình AI (tải lại bằng make up), tệp .env (giữ riêng)."
} > "$DEST/MANIFEST.txt"
python3 "$SCRIPT_DIR/checksums.py" write "$DEST"
if [ -n "$BACKUP_RUNNING" ]; then
  trap - EXIT
  resume_extra || { echo "Backup saved, but extension recovery failed" >&2; exit 1; }
fi
echo "Xong. Nếu có Extra volumes, dùng target restore của overlay tương ứng; nếu không: make restore BACKUP=$DEST"
