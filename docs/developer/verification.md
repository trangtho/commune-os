<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
# Kiểm thử và minh chứng

```sh
make module-validate
make test-sdk
make test-architecture
make test-citizen
make test-commune
make test-competitive
make format-check
```

Trên môi trường demo riêng đã khởi động: `make event-bus-test`, `make test`, `make test-sql`, kiểm thử PAdES, E2E và truy cập QR theo tài liệu tính năng. Không chạy thử khôi phục trên dữ liệu thật.

Xem [CI](https://github.com/trangtho/commune-os/actions) và [phát hành](https://github.com/trangtho/commune-os/releases). Chỉ công bố kết quả cùng commit, thời điểm, môi trường và phương pháp đo. Các job CI chưa chạy không phải chứng nhận thành công.
