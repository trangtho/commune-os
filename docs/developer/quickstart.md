<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
# Bắt đầu

Yêu cầu: Docker Compose, Git, GNU Make, Python 3; Windows dùng WSL2, macOS dùng Docker Desktop. Node theo `core/ops/.nvmrc` nếu build native.

```sh
git clone https://github.com/trangtho/commune-os.git
cd commune-os
make secrets
make check-env
make up
make demo
```

Citizen `http://localhost:3000`, Admin `http://localhost:3001`, Commune `http://localhost:3002`, API `http://localhost:9080/docs/`. Tài khoản và mật khẩu demo đọc từ cấu hình của máy, không đưa lên repo.

Trên bản cài hiện có, giữ `.env` và dữ liệu; kiểm tra migration trước khi cập nhật. Không dùng `down -v`.

[Xem hướng dẫn cài đặt đầy đủ](https://github.com/trangtho/commune-os/blob/main/README.md) và [đa nền tảng](https://github.com/trangtho/commune-os/blob/main/docs/CROSS_PLATFORM.md).
