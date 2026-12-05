<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
# Kết nối OpenBao cho dịch vụ kết quả (pilot)

Chỉ sử dụng máy chủ OpenBao **đã được cài, mở khóa, dùng TLS và lưu trữ bền vững**. Không chạy dev mode, không cấp root token cho portal.
Phạm vi pilot là hai bí mật của bộ ký kết quả; chưa di chuyển bí mật PostgreSQL, Keycloak, S3 hoặc khóa ký sổ ghi nhận.

1. Quản trị OpenBao tạo KV v2 mount `secret/` (nếu chưa có), bật AppRole và tạo hai policy từ `read-results.hcl`, `rotate-results.hcl`:
   `bao policy write communeos-results-read core/ops/openbao/read-results.hcl` và
   `bao policy write communeos-results-rotate core/ops/openbao/rotate-results.hcl`.
2. Tạo hai AppRole riêng, mỗi role chỉ có policy tương ứng, TTL token ngắn (ví dụ 5 phút), giới hạn CIDR và SecretID TTL/use count phù hợp. Không dùng role ghi cho dịch vụ thường xuyên.
3. Khởi tạo `secret/communeos/results` với KV v2 (qua UI quản trị hoặc tệp JSON riêng có quyền 0600; không đặt giá trị trên command line). Hai trường `CITIZEN_RESULTS_TOKEN` (>=32 ký tự), `RESULTS_P12_PASSWORD` (>=12 ký tự), chỉ ký tự chữ, số, dấu chấm, gạch ngang/gạch dưới. Mật khẩu P12 phải đúng với khóa hiện có. Nên bật CAS bắt buộc trên secret.
4. Cấp role ID và secret ID vào hai file ngoài Git, quyền 0600, ví dụ `data/bao-read-role` và `data/bao-read-secret`.

```sh
python3 core/ops/openbao/client.py stage --addr "$BAO_ADDR" --ca /path/to/trusted-ca.crt \
  --role-id-file data/bao-read-role --secret-id-file data/bao-read-secret --out .env.results
```

Overlay chỉ chứa hai biến, quyền 0600, không ghi đè `.env`. Xem hướng dẫn kích hoạt signer trong `docs/COMPETITIVE_FEATURES.md`.

Luân chuyển token bằng AppRole có policy ghi riêng:

```sh
python3 core/ops/openbao/client.py rotate --addr "$BAO_ADDR" --ca /path/to/trusted-ca.crt \
  --role-id-file data/bao-rotate-role --secret-id-file data/bao-rotate-secret --out .env.results
```

Lệnh dùng compare-and-set (CAS) để không ghi đè cập nhật đồng thời, giữ mật khẩu P12. Kích hoạt overlay rồi recreate **cả citizen và results-signer** trong cùng đợt bảo trì. Có thể gián đoạn ngắn và từ chối yêu cầu nếu token lệch. Không quảng cáo zero downtime. Nếu cần quay lại, `stage --version N` với phiên bản KV trước và recreate hai service; nếu nghi ngờ khóa đã lộ, không dùng lại token cũ.

OpenBao UI/audit do quản trị OpenBao cấu hình. Không in secret, không ghi log giá trị, không xuất overlay ra CI artifact. Bảo vệ bản sao khóa P12 và mật khẩu riêng; không tự luân chuyển mật khẩu P12 khi chưa mã hóa lại khóa. Chưa kiểm thử với máy chủ OpenBao thật.
