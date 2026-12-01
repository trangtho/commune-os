#!/bin/sh
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
#
# Cài (install) hoặc gỡ (uninstall) systemd timer chạy core/ops/gitops.sh 5 phút một lần trên máy chủ Linux.
#   make gitops-install    make gitops-uninstall
# Dịch vụ chạy bằng người dùng hiện tại (phải dùng được docker), trong thư mục mã nguồn này. Cần sudo.
set -eu
ACTION=${1:-install}
DIR=$(cd "$(dirname "$0")/../.." && pwd)
USER_NAME=$(id -un)
UNIT=communeos-gitops
SYSTEMD=/etc/systemd/system

command -v systemctl >/dev/null || { echo "Máy này không có systemd; chạy định kỳ bằng cron: */5 * * * * cd $DIR && sh core/ops/gitops.sh"; exit 1; }

if [ "$ACTION" = uninstall ]; then
  sudo systemctl disable --now "$UNIT.timer" 2>/dev/null || true
  sudo rm -f "$SYSTEMD/$UNIT.service" "$SYSTEMD/$UNIT.timer"
  sudo systemctl daemon-reload
  echo "Đã gỡ GitOps (thư mục .gitops/ giữ lại để xem nhật ký)."
  exit 0
fi

grep -q '^GITOPS_ENABLED=true' "$DIR/.env" 2>/dev/null || { echo "Đặt GITOPS_ENABLED=true trong $DIR/.env trước (chỉ trên máy chủ)."; exit 1; }
docker info >/dev/null 2>&1 || { echo "Người dùng $USER_NAME chưa dùng được docker (thêm vào nhóm docker trước)."; exit 1; }
git -C "$DIR" remote get-url origin >/dev/null || { echo "Thư mục $DIR không có remote origin."; exit 1; }

sudo tee "$SYSTEMD/$UNIT.service" >/dev/null <<EOF
[Unit]
Description=CommuneOS GitOps: đồng bộ máy chủ với phiên bản trên Git
After=docker.service network-online.target
Wants=network-online.target

[Service]
Type=oneshot
User=$USER_NAME
WorkingDirectory=$DIR
ExecStart=/bin/sh $DIR/core/ops/gitops.sh
EOF

sudo tee "$SYSTEMD/$UNIT.timer" >/dev/null <<EOF
[Unit]
Description=CommuneOS GitOps: kiểm tra Git 5 phút một lần

[Timer]
OnBootSec=2min
OnUnitActiveSec=5min

[Install]
WantedBy=timers.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable --now "$UNIT.timer"
echo "Đã bật GitOps: máy chủ theo GITOPS_REF trong .env (mặc định tag phát hành mới nhất v*), kiểm tra 5 phút một lần."
echo "Xem trạng thái: make gitops-status"
