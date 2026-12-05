<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
# Tính năng mở rộng

Tám hạng mục mở rộng, triển khai gia tăng, không thay thế luồng hiện tại:

- Quy trình BPMN mẫu riêng theo `module.json`, bảng quyết định DMN FIRST giới hạn, giữ instance đang chạy.
- Dịch vụ PAdES demo tùy chọn, chỉ lãnh đạo phát hành hồ sơ hoàn thành; không có giá trị pháp lý.
- OpenBao KV v2/AppRole cho bí mật bộ ký (pilot, dùng server TLS hiện có).
- Hàng đợi sự kiện giao dịch PostgreSQL, retry và dead-letter; sự cố IT/OT → thông báo lãnh đạo.
- OCR tiếng Việt: hộp vùng chữ, đối chiếu và benchmark dữ liệu giả lập.
- PWA: chỉ cache tài nguyên tĩnh công khai; không cache hồ sơ hoặc token.
- Danh mục công khai JSON, CSV, JSON Schema; không xuất dữ liệu cá nhân.
- Developer Portal song ngữ ở mức bắt đầu và kiến trúc.

Hướng dẫn cấu hình, giới hạn và nghiệm thu nằm trong [COMPETITIVE_FEATURES.md](https://github.com/trangtho/commune-os/blob/main/docs/COMPETITIVE_FEATURES.md) của phiên bản sau khi merge. Không giả định các chức năng đã chạy thành công khi chưa có minh chứng.
