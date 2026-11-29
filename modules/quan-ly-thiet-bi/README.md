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
# thêm quan-ly-thiet-bi vào COMMUNEOS_MODULES trong .env, rồi:
make up
sh modules/quan-ly-thiet-bi/test.sh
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

Mở rộng khung SDK bằng `db/02-telemetry.sql`, `db/03-lifecycle.sql` và `runtime/`. MQTT nội bộ có ACL, 4 thiết bị ảo mặc định, registry tối đa 100 thiết bị, cấu hình web, telemetry, state twin, cảnh báo có Workflow, Hot/Warm/Cold, Parquet và DuckDB. Tham khảo hướng dẫn triển khai, giới hạn và nghiệm thu tại [docs/MONITORING_ITOT_COLD.md](../../docs/MONITORING_ITOT_COLD.md).
