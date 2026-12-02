#!/bin/sh
# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
#
# Dữ liệu mẫu của gói doanh nghiệp (make demo chạy khi gói có trong COMMUNEOS_MODULES): đơn vị Công ty A, giám đốc,
# nhân viên, trưởng phòng (vai trò doanh-nghiep:truong-phong), tạo qua API của lõi. Chạy lại được.
# Quy trình đơn nghỉ phép đầy đủ: make example-enterprise.
set -eu
sh core/sdk/demo-tenant.sh doanh-nghiep cong-ty-a "Công ty A" giamdoc.cong-ty-a nhanvien.cong-ty-a \
  truongphong.cong-ty-a:doanh-nghiep:truong-phong
