#!/bin/sh
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
#
# Kiểm thử core/ops/gitops.sh (make gitops-test) trên repo Git giả lập, không cần Docker: một repo "từ xa", một bản sao
# đóng vai máy chủ. Makefile giả lập: make up lỗi khi tệp VERSION chứa "bad"; make backup ghi nhật ký.
set -u
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
SYNC="$ROOT/core/ops/gitops.sh"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export GIT_AUTHOR_NAME=kiem-thu GIT_AUTHOR_EMAIL=kiem-thu@example.invalid
export GIT_COMMITTER_NAME=kiem-thu GIT_COMMITTER_EMAIL=kiem-thu@example.invalid
FAIL=0
ok()   { echo "  ĐẠT  $1"; }
fail() { echo "  LỖI  $1"; FAIL=1; }
g() { git -C "$1" -c init.defaultBranch=main "$@" >/dev/null 2>&1; }

git init -q --bare -b main "$T/remote.git"
git clone -q "$T/remote.git" "$T/src" 2>/dev/null
printf 'backup:\n\t@echo backup >> $(LOGF)\nup:\n\t@echo up $$(cat VERSION) >> $(LOGF)\n\t@! grep -q bad VERSION\nheal:\n\t@echo heal >> $(LOGF)\n\t@echo "Đã phục hồi: api-docs"\n' > "$T/src/Makefile"
release() { # release <nội dung VERSION> [tag]
  echo "$1" > "$T/src/VERSION"
  git -C "$T/src" add -A && git -C "$T/src" commit -q -m "phiên bản $1"
  [ -z "${2:-}" ] || git -C "$T/src" tag "$2"
  git -C "$T/src" push -q --tags origin main 2>/dev/null
}
release 1 v0.1.0
git clone -q "$T/remote.git" "$T/server" 2>/dev/null
git -C "$T/server" -c advice.detachedHead=false checkout -q v0.1.0

sync() { GITOPS_ENABLED=true GITOPS_DIR="$T/server" GITOPS_REF="${REF:-v*}" GITOPS_BACKUP=true MAKE="make LOGF=$T/log" sh "$SYNC" >/dev/null 2>&1; }
field() { sed -n "s/^$1=//p" "$T/server/.gitops/status"; }
running() { git -C "$T/server" describe --tags --always HEAD; }
ups() { n=$(grep -c '^up' "$T/log" 2>/dev/null); echo "${n:-0}"; }

sync; r=$?
[ "$r" = 0 ] && [ "$(field result)" = ok ] && [ "$(ups)" = 0 ] && grep -q '^heal' "$T/log" &&
  field message | grep -q 'Đã phục hồi: api-docs' &&
  ok "Đang đúng phiên bản đích (v0.1.0): không dựng lại, chạy tự phục hồi (make heal)" ||
  fail "Đúng phiên bản: mã $r, kết quả $(field result), make up $(ups) lần"

release 2 v0.2.0
sync; r=$?
[ "$r" = 0 ] && [ "$(field result)" = updated ] && [ "$(running)" = v0.2.0 ] && grep -q '^backup' "$T/log" &&
  ok "Có tag mới v0.2.0: sao lưu, chuyển phiên bản, make up" || fail "Tag mới: mã $r, kết quả $(field result), đang chạy $(running)"

n=$(ups); sync; r=$?
[ "$r" = 0 ] && [ "$(ups)" = "$n" ] && ok "Chạy lại khi không có gì mới: không làm gì" || fail "Chạy lại: mã $r, make up $(ups) lần"

release bad v0.3.0
sync; r=$?
[ "$r" = 1 ] && [ "$(field result)" = failed ] && [ "$(running)" = v0.2.0 ] && [ -f "$T/server/.gitops/failed" ] &&
  ok "v0.3.0 lỗi khi make up: tự quay về v0.2.0, ghi nhớ phiên bản lỗi" ||
  fail "Phiên bản lỗi: mã $r, kết quả $(field result), đang chạy $(running)"
n=$(ups); sync
[ "$(ups)" = "$n" ] && [ "$(running)" = v0.2.0 ] && ok "Không thử lại phiên bản đã lỗi mỗi lần chạy" ||
  fail "Thử lại phiên bản lỗi: make up $(ups) lần (trước $n)"

release 4 v0.4.0
sync; r=$?
[ "$r" = 0 ] && [ "$(running)" = v0.4.0 ] && [ ! -f "$T/server/.gitops/failed" ] &&
  ok "Có bản sửa v0.4.0: cập nhật, bỏ ghi nhớ lỗi" || fail "Bản sửa: mã $r, đang chạy $(running)"

echo "sửa tay" >> "$T/server/VERSION"
release 5 v0.5.0
sync; r=$?
[ "$r" = 1 ] && [ "$(field result)" = drift ] && [ "$(running)" = v0.4.0 ] &&
  ok "Máy chủ bị sửa tay: báo lệch (drift), không cập nhật" || fail "Sửa tay: mã $r, kết quả $(field result), đang chạy $(running)"
git -C "$T/server" checkout -q -- VERSION

release 9 v0.9.0
release 10 v0.10.0
sync
[ "$(running)" = v0.10.0 ] && ok "So tag theo số phiên bản: v0.10.0 mới hơn v0.9.0" || fail "Thứ tự tag: đang chạy $(running)"

release 11
REF=main sync; r=$?
[ "$r" = 0 ] && [ "$(git -C "$T/server" rev-parse HEAD)" = "$(git -C "$T/src" rev-parse HEAD)" ] &&
  ok "GITOPS_REF=main: theo đầu nhánh main (chưa gắn tag)" || fail "Theo nhánh: mã $r"

GITOPS_DIR="$T/server" GITOPS_ENABLED= MAKE="make LOGF=$T/log" sh "$SYNC" >/dev/null 2>&1; r=$?
[ "$r" = 2 ] && ok "Chưa đặt GITOPS_ENABLED=true (máy phát triển): không làm gì" || fail "Chưa bật GitOps mà vẫn chạy: mã $r"

[ "$FAIL" = 0 ] && echo "KẾT QUẢ: ĐẠT" || echo "KẾT QUẢ: CÓ LỖI"
exit "$FAIL"
