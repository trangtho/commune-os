#!/bin/sh
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
#
# GitOps kéo từ Git: máy chủ tự đưa mình về đúng phiên bản Git chỉ định, không ai sửa tay trên máy chủ.
# Một lần chạy (make gitops-sync; systemd timer của make gitops-install chạy 5 phút một lần):
#   1. Máy chủ bị sửa tay (tệp do Git quản lý có thay đổi chưa commit) → dừng, báo "lệch" (drift), không cập nhật.
#   2. git fetch; phiên bản đích theo GITOPS_REF trong .env:
#        "v*" (mặc định): tag phát hành mới nhất (so theo số phiên bản); tên nhánh, ví dụ "main": đầu nhánh đó.
#   3. Đã đúng phiên bản đích → tự phục hồi (make heal: dựng lại dịch vụ bị dừng/mất, khởi động lại dịch vụ không đạt
#      healthcheck), không cập nhật. Khác → make backup (GITOPS_BACKUP=false để bỏ), chuyển sang phiên bản
#      đích, make up (dựng, chạy migration, chờ mọi dịch vụ sẵn sàng).
#   4. make up lỗi → quay về phiên bản trước, make up lại, báo "failed"; ghi nhớ phiên bản lỗi (.gitops/failed) để
#      không thử lại mỗi 5 phút. Phát hành phiên bản sửa (tag mới) thì tự cập nhật; muốn thử lại bản cũ: xóa tệp đó.
# Trạng thái ghi ở .gitops/status (key=value) và nhật ký .gitops/sync.log; mã thoát 0 khi đúng phiên bản đích.
# Chỉ chạy khi .env có GITOPS_ENABLED=true (máy chủ), để máy phát triển không bị chuyển về tag phát hành.
# Biến môi trường (kiểm thử): GITOPS_DIR (thư mục mã nguồn), GITOPS_REMOTE (mặc định origin), MAKE (mặc định make).
set -u
DIR=${GITOPS_DIR:-$(cd "$(dirname "$0")/../.." && pwd)}
cd "$DIR" || exit 2
MAKE=${MAKE:-make}
REMOTE=${GITOPS_REMOTE:-origin}
val() { [ -f .env ] && grep -E "^$1=" .env | tail -1 | cut -d= -f2- | tr -d '"'"'"; }
REF=${GITOPS_REF:-$(val GITOPS_REF)}; REF=${REF:-v*}
BACKUP=${GITOPS_BACKUP:-$(val GITOPS_BACKUP)}; BACKUP=${BACKUP:-true}
ENABLED=${GITOPS_ENABLED:-$(val GITOPS_ENABLED)}
if [ "$ENABLED" != true ]; then
  echo "GitOps chưa bật: đặt GITOPS_ENABLED=true trong .env trên máy chủ (máy phát triển không bật)."; exit 2
fi
STATE=.gitops
mkdir -p "$STATE"

now() { date -u +%Y-%m-%dT%H:%M:%SZ; }
log() { echo "$(now) $*" | tee -a "$STATE/sync.log"; }
# status <kết quả> <thông điệp>: ok | updated | drift | failed | error
status() {
  {
    echo "result=$1"
    echo "message=$2"
    echo "ref=$REF"
    echo "target=${TARGET:-}"
    echo "running=$(git rev-parse --short HEAD 2>/dev/null)"
    echo "running_describe=$(git describe --tags --always 2>/dev/null)"
    echo "checked_at=$(now)"
  } > "$STATE/status.tmp" && mv "$STATE/status.tmp" "$STATE/status"
  log "[$1] $2"
}

# Một lần chạy tại một thời điểm (systemd timer và người gọi tay không chồng nhau).
LOCK="$STATE/lock"
if ! mkdir "$LOCK" 2>/dev/null; then
  echo "$(now) Đang có lần đồng bộ khác chạy ($LOCK), bỏ qua"; exit 0
fi
trap 'rmdir "$LOCK" 2>/dev/null' EXIT INT TERM

# 1. Phát hiện sửa tay: chỉ xét tệp Git quản lý (.env, backups/, .gitops/ không thuộc Git).
if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
  status drift "Máy chủ có thay đổi chưa commit: $(git status --porcelain --untracked-files=no | head -5 | tr '\n' ' '). Không cập nhật; đưa thay đổi lên Git hoặc git checkout -- ."
  exit 1
fi

# 2. Phiên bản đích.
if ! git fetch --quiet --tags --prune "$REMOTE" 2>"$STATE/fetch.err"; then
  status error "Không kéo được từ $REMOTE: $(head -1 "$STATE/fetch.err")"; exit 1
fi
case "$REF" in
  *'*'*) TARGET=$(git tag -l "$REF" --sort=-v:refname | head -1) ;;
  *) TARGET=$(git rev-parse --verify --quiet "refs/remotes/$REMOTE/$REF" >/dev/null && echo "$REMOTE/$REF") ;;
esac
if [ -z "$TARGET" ]; then status error "Không tìm thấy phiên bản theo GITOPS_REF=$REF"; exit 1; fi
WANT=$(git rev-parse "$TARGET^{commit}")
HAVE=$(git rev-parse HEAD)
if [ "$WANT" = "$HAVE" ]; then
  if HEAL=$($MAKE --no-print-directory heal 2>>"$STATE/sync.log"); then
    status ok "Đang chạy đúng $TARGET; $(echo "$HEAL" | tail -1)"; exit 0
  fi
  status error "Đang chạy đúng $TARGET nhưng tự phục hồi lỗi: $(echo "$HEAL" | tail -1) (xem docker compose ps)"; exit 1
fi
if [ "$(cat "$STATE/failed" 2>/dev/null)" = "$WANT" ]; then
  status failed "Bỏ qua $TARGET: lần cập nhật trước đã lỗi; chờ phiên bản mới (xóa .gitops/failed để thử lại)"; exit 1
fi

# 3. Cập nhật.
log "Cập nhật $(git describe --tags --always HEAD) → $TARGET"
if [ "$BACKUP" = true ] && ! $MAKE backup >>"$STATE/sync.log" 2>&1; then
  status failed "Sao lưu lỗi, không cập nhật sang $TARGET"; exit 1
fi
git -c advice.detachedHead=false checkout --quiet "$WANT" || { status failed "Không chuyển được sang $TARGET"; exit 1; }
if $MAKE up >>"$STATE/sync.log" 2>&1; then
  rm -f "$STATE/failed"
  status updated "Đã cập nhật sang $TARGET"; exit 0
fi
echo "$WANT" > "$STATE/failed"

# 4. Lỗi: quay về phiên bản trước.
log "make up lỗi ở $TARGET, quay về $(git rev-parse --short "$HAVE")"
git -c advice.detachedHead=false checkout --quiet "$HAVE"
if $MAKE up >>"$STATE/sync.log" 2>&1; then
  status failed "Cập nhật sang $TARGET lỗi, đã quay về phiên bản trước (xem .gitops/sync.log)"
else
  status failed "Cập nhật sang $TARGET lỗi, quay về phiên bản trước cũng lỗi: cần xử lý tay (xem .gitops/sync.log)"
fi
exit 1
