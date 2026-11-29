<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0
-->

# modules/quan-ly-thiet-bi – Giám sát hạ tầng thông minh mô phỏng

Gói nghiệp vụ chạy trên lõi CommuneOS, khung do `make module-create` sinh. Không sửa mã của lõi; mọi thứ của gói
khai báo trong [`module.json`](module.json), xem [docs/LOI_DUNG_CHUNG.md](../../docs/LOI_DUNG_CHUNG.md).

| Tệp | Nội dung |
| --- | --- |
| [`module.json`](module.json) | Khai báo gói: tệp SQL, quy trình `/workflow/quan-ly-thiet-bi`, tệp đính kèm `/files/quan-ly-thiet-bi`, tài liệu tri thức |
| [`db/01-quan-ly-thiet-bi.sql`](db/01-quan-ly-thiet-bi.sql) | Bảng đề nghị (schema `quan_ly_thiet_bi`), RLS theo đơn vị, API `api.quan_ly_thiet_bi_items`, `api.quan_ly_thiet_bi_item_create`, `api.quan_ly_thiet_bi_item_status` |
| [`bpmn/quan-ly-thiet-bi.bpmn20.xml`](bpmn/quan-ly-thiet-bi.bpmn20.xml) | Quy trình: tiếp nhận → phân công đội → khắc phục → xác minh |
| [`kb/huong-dan.md`](kb/huong-dan.md) | Tài liệu cho trợ lý AI (nạp vào kho tri thức của lõi khi cài gói) |
| [`test.sh`](test.sh) | Kiểm thử qua cổng API |

## Chạy

```bash
make module-validate NAME=quan-ly-thiet-bi   # kiểm tra module.json, tệp, hàm và bảng ảo khai báo
# Thêm quan-ly-thiet-bi vào COMMUNEOS_MODULES trong .env, chưa bật profile iot ở lần cài đầu.
make secrets
# Khi cài cùng gói xa:
make up
# Trên đơn vị thử nghiệm:
make iot-sdk-test
```

Khi chỉ cài IT/OT (không cài `xa`), thay `make up` bằng lệnh dựng lõi và Admin Portal như CI;
hai portal xã cần API của gói `xa` nên không khởi động chúng:

```bash
docker compose up -d --build db db-setup identity identity-setup rest-keys rest gateway api-docs \
  workflow-engine orchestrator storage files accounts admin
sh core/tests/wait-ready.sh 900
```

Bật gói cho một đơn vị: quản trị chọn gói khi tạo đơn vị (`POST /accounts/tenants`, `"modules"`) hoặc bật ở bảng
quản trị (Đơn vị → chi tiết đơn vị).

## Ranh giới gói và giao diện

Gói chạy độc lập khi `COMMUNEOS_MODULES=quan-ly-thiet-bi` (không cần gói xã). Gọi API qua `/docs/`, đặc tả
[`api-docs.yaml`](api-docs.yaml), hoặc `make iot-sdk-test`. Muốn xem giao diện `/thiet-bi` trên Kênh cán bộ xã,
cần cài và bật cả hai gói `xa` và `quan-ly-thiet-bi` cho cùng đơn vị demo. Dùng `make iot-portal-demo` (chỉ trên
môi trường thử, mật khẩu `DEMO_PASSWORD`, trước `make iot-up` vì kiểm thử có bật/tắt gói), rồi `make iot-portal-smoke` sau khi runtime sẵn sàng. Không mở rộng
quyền đăng nhập của đơn vị chỉ dùng gói IT/OT. Không dùng bảng của gói xã trong module.

## IT/OT mô phỏng và lưu trữ lạnh

Mã nghiệp vụ nằm trong `db/02-telemetry.sql`, `db/03-lifecycle.sql` và `runtime/`. Các dịch vụ runtime được
khai báo trong profile `iot` của `docker-compose.yml` ở gốc. Gói không cần thiết bị vật lý hay gói xã.

### Khởi động runtime

1. Cài gói và tạo đơn vị đã bật gói trong bảng quản trị. Mặc định `IOT_TENANT=quan-ly-thiet-bi-thu`.
   Trên môi trường thử, dùng `make iot-sdk-test` (API) hoặc `make iot-portal-demo` (khi cài cả `xa`).
2. Nếu dùng mật khẩu demo riêng, đặt `DEMO_PASSWORD` khi chạy kiểm thử. Nếu đúng đơn vị thử nhưng quên mật khẩu,
   `IOT_RESET_DEMO_PASSWORDS=1 make iot-portal-demo` cho phép đặt lại hai tài khoản thử; không dùng trên máy chủ thật.
3. Đặt `IOT_WORKFLOW_USER` và `IOT_WORKFLOW_PASSWORD` của cán bộ thử nếu muốn tự khởi tạo BPMN. Không dùng
   tài khoản quản trị hệ thống. Hiện worker dùng password grant; chưa có service account riêng. Khi bỏ trống,
   quy trình có thể được khởi tạo khi người có quyền thao tác qua Orchestrator.
4. Chạy `make iot-up`, `make iot-status`. Nếu muốn tự khởi động ở mỗi lần `make up`, thêm `iot` vào
   `COMPOSE_PROFILES` sau khi đơn vị đã được tạo và bật gói. `make check-env` kiểm tra gói và bí mật trước khi bật.

Worker và simulator được ràng buộc một đơn vị duy nhất, không tự đổi binding khi đổi `IOT_TENANT`.
Giao diện `/thiet-bi` hiện nằm ở Kênh cán bộ xã. **Đơn vị chỉ bật IT/OT sử dụng API, chưa có giao diện riêng.**
Muốn dùng giao diện cần bật cả hai gói `xa` và `quan-ly-thiet-bi` cho đơn vị. CI kiểm thử riêng hai cấu hình này.

### Thiết bị và sự cố

MQTT nội bộ có ACL theo topic đơn vị, QoS 1 và phiên bền vững; worker chỉ ACK sau khi DB ghi nhận. UUID sự kiện
chống trùng, dữ liệu đến muộn không ghi đè Digital Twin mới hơn. Giới hạn hàng đợi broker vẫn áp dụng.
Mặc định bốn cảm biến, registry tối đa 100 thiết bị; lãnh đạo cấu hình tên, vị trí, chu kỳ 2–60 giây, ngưỡng,
cooldown, trạng thái bật/tắt và giá trị mô phỏng thủ công. Simulator có quyền DB riêng chỉ đọc cấu hình.

Ở `/thiet-bi`, đặt TEMP-001 lên 40°C (ngưỡng mặc định 35°C) để thử phát hiện sự cố. Heartbeat phát hiện offline
sau max(60 giây, 3 chu kỳ); thiết bị bị tắt chủ động không coi là offline. Sự cố mở không tạo trùng cho cùng thiết bị.
Quy trình: gửi → cán bộ tiếp nhận → lãnh đạo phân công theo vai trò → cán bộ báo cáo khắc phục → lãnh đạo xác minh.
Chỉ xác minh hoàn tất khi thiết bị bật, có dữ liệu mới và đã trở lại dưới ngưỡng. Hàng đợi khởi tạo Workflow có retry.

- `make iot-incident`: tạm dừng mô phỏng thường, gửi nhiệt độ bất thường; `make iot-resume` chạy lại.
- `make iot-scenario COUNT=36 SEED=42 INTERVAL=0.2`: kịch bản có seed.
- `make iot-stress COUNT=1000 SEED=42 INTERVAL=0.05`: gửi sự kiện và đếm broker ACK, không phải benchmark ingestion.
- `make iot-down`: dừng riêng runtime, giữ dữ liệu. Bỏ `iot` khỏi `COMPOSE_PROFILES` để không tự bật lại.

### Vòng đời dữ liệu

- **Hot:** PostgreSQL lưu telemetry chi tiết, mặc định 7 ngày (`IOT_HOT_DAYS` lúc seed); lãnh đạo có thể đổi
  chính sách 1–365 ngày. `make iot-backfill` gửi 100 sự kiện cách đây 8 ngày; `make iot-archive` chạy một batch.
- **Warm:** tổng hợp theo giờ UTC (count, sum, min, max, average), mỗi UUID chỉ tính một lần. Bảng tổng hợp nằm
  trong PostgreSQL; giao diện hiển thị 200 nhóm mới nhất.
- **Cold:** SeaweedFS riêng trên mạng nội bộ `iot-archive-internal`, volume `iot-cold-data`, bucket
  `communeos-iot-archive`, bí mật độc lập với kho giấy tờ. Archive theo ngày UTC dưới dạng Parquet + Zstd.
  Job bền vững giữ ID, cutoff, danh sách UUID, object key, số lần thử và trạng thái. Worker đọc lại, so sánh dữ liệu
  Arrow và SHA-256; hàm DB ghi catalog và xóa đúng batch trong một transaction. Khi kho lỗi, retry cùng object key.
  DB tin xác nhận kiểm chứng của worker, không đọc S3 độc lập; chưa có WORM. Không tự xóa object mồ côi.
- **Phân tích:** DuckDB thực hiện truy vấn tổng hợp cố định trên các tệp đã kiểm tra checksum, tối đa 20 archive
  khớp, khoảng giao diện tối đa 31 ngày, một job active/đơn vị. Không cho chạy SQL hay URL tùy ý. Giới hạn 5.000
  dòng/file, 32 MiB nén và 16 MiB dung lượng giải nén khai báo; deadline 120 giây kiểm giữa các tệp.
  Trung bình được tính từ tổng và số mẫu. Cuối khoảng không bao gồm, dùng UTC.

```bash
make iot-history START=2026-11-01T00:00:00Z END=2026-12-01T00:00:00Z
make iot-verify-archives  # đọc lại checksum và số dòng toàn catalog của đơn vị
```

Nhật ký chuyển tầng ghi nguồn thiết bị, schema, object key, số dòng, checksum và job ID; phạm vi governance
chỉ trong gói. Metadata chống trùng và job chưa có retention riêng. Dữ liệu mô phỏng không dùng cho hồ sơ hành chính.

### Sao lưu và phục hồi

Nếu đã có volume `iot-cold-data` và `mqtt-data`, dùng `make iot-backup` để sao lưu đồng thời DB, kho lạnh và
hàng đợi MQTT; runtime được tạm dừng và khởi động lại theo thứ tự. Không dùng `make backup` đơn thuần khi có
volume đánh dấu bắt buộc sao lưu. Giữ `.env` riêng. `make iot-restore BACKUP=...` ghi đè toàn bộ DB và volume,
chỉ dùng trên bản cài cùng cấu hình sau khi xác nhận, không phục hồi từng phần. Sau restore chạy
`make iot-verify-archives`. Cần diễn tập sao lưu và phục hồi trước khi công bố RPO/RTO.

### Kiểm thử

```bash
make module-validate
make iot-test
make iot-sql-test
make iot-smoke
make iot-verify-archives
# Chỉ chạy trên đơn vị thử nghiệm:
sh modules/quan-ly-thiet-bi/runtime/incident-smoke.sh
sh modules/quan-ly-thiet-bi/runtime/failure-smoke.sh
# Nếu dùng giao diện cán bộ xã:
make iot-portal-smoke
```

Kiểm thử sự cố lưu trữ chủ động dừng kho lạnh và kiểm tra dữ liệu nguồn còn tồn tại trước khi phục hồi. CI dựng
lõi + Admin khi chỉ cài IT/OT; dựng thêm hai portal xã khi có `xa`. Không dùng tài khoản demo hoặc dữ liệu thật
trong môi trường công khai.
