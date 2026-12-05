<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
# Kiến trúc và mở rộng

| Tầng | Trách nhiệm |
| --- | --- |
| Core | Keycloak, APISIX, PostgREST, RLS, Flowable, kho tệp, AI, hồ dữ liệu, giám sát |
| Apps | Citizen, Commune, Admin: BFF gọi qua API, không giữ JWT ở trình duyệt |
| Modules | SQL, BPMN, quyền, gói thủ tục, tri thức và subscriber |
| Packages | Giao diện và xác thực dùng chung |

Tạo module mẫu (trên bản sao phát triển):

```sh
make module-create NAME=mua-sam
make module-validate NAME=mua-sam
make test-sdk
```

Thêm module vào cấu hình cục bộ rồi triển khai trên môi trường thử nghiệm. Việc tắt module không được xóa dữ liệu.

[Hợp đồng lõi và gói](https://github.com/trangtho/commune-os/blob/main/docs/LOI_DUNG_CHUNG.md) · [Module SDK](https://github.com/trangtho/commune-os/tree/main/core/sdk) · [Đóng góp](https://github.com/trangtho/commune-os/blob/main/CONTRIBUTING.md).
