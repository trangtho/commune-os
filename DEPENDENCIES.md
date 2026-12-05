<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0
-->

# Thành phần bên thứ ba

CommuneOS không đính kèm mã nguồn của dự án khác trong kho này. Mọi thành
phần dưới đây được lấy qua ảnh container chính thức hoặc trình quản lý gói,
ghim phiên bản trực tiếp khi có thể, và **không bị chỉnh sửa mã nguồn**; việc tùy biến chỉ thực
hiện bằng tệp cấu hình.

Quy tắc: thêm một dòng vào bảng trong cùng pull request đưa thành phần mới
vào dự án. Trước khi thêm, mở tệp LICENSE của dự án đó để xác nhận giấy phép
thuộc danh sách OSI (https://opensource.org/licenses).

## Dữ liệu mở đóng gói (không phải thư viện phần mềm)

| Thành phần | Snapshot | Giấy phép dữ liệu | Nguồn / vai trò |
| --- | --- | --- | --- |
| Địa Chỉ Việt – đơn vị hành chính Việt Nam | 2026-11-02 (văn bản đến 20/09/2026 theo nguồn) | CC BY 4.0 | [Dữ liệu mở](https://diachiviet.com/du-lieu-mo/), danh mục tỉnh/xã và đối chiếu cũ–mới |
| Danh mục hành chính cũ của Thang Le Quoc (được nguồn sử dụng) | 01/03/2025 theo nguồn | MIT | [vietnamese-provinces-database](https://github.com/thanglequoc/vietnamese-provinces-database) |

CC BY 4.0 là giấy phép dữ liệu, không phải giấy phép phần mềm OSI; mã tích hợp của CommuneOS vẫn là Apache-2.0. Dữ liệu và SQL được sinh từ dữ liệu giữ nguyên thông báo ghi công tại `modules/dia-gioi-hanh-chinh/data/UPSTREAM-NOTICE`. Không nhập mã nguồn của dự án ngoài, không thêm thư viện phần mềm mới.

## Dịch vụ (ảnh container)

| Thành phần    | Phiên bản | Giấy phép          | Nguồn                                      | Dùng để                                     |
| ------------- | --------- | ------------------ | ------------------------------------------ | ------------------------------------------- |
| PostgreSQL + pgvector | 17, pgvector 0.8.1 | PostgreSQL License | Ảnh `pgvector/pgvector:0.8.1-pg17-trixie` (dựng trên ảnh chính thức `postgres`) | Cơ sở dữ liệu, tìm kiếm vector |
| Keycloak      | 26.8.2    | Apache-2.0         | Ảnh chính thức `quay.io/keycloak/keycloak` | Định danh, đăng nhập một lần (SSO), cấp JWT |
| Apache APISIX | 3.20.0    | Apache-2.0         | Ảnh chính thức `apache/apisix`             | Cửa ngõ API: định tuyến, kiểm JWT           |
| Node.js       | 22.22.3-alpine3.22 | MIT                | Ảnh chính thức `node`                      | Chạy các ứng dụng Nuxt và dịch vụ điều phối |
| PostgREST     | 16.5      | MIT                | Ảnh chính thức postgrest/postgrest         | API dữ liệu sau gateway                     |
| Flowable REST | 8.0.0     | Apache-2.0         | Ảnh chính thức flowable/flowable-rest      | Động cơ quy trình BPMN                      |
| SeaweedFS     | 4.53      | Apache-2.0         | Ảnh chính thức chrislusf/seaweedfs         | Kho đối tượng chuẩn S3 (giấy tờ hồ sơ)      |
| Ollama        | 0.12.6    | MIT                | Ảnh chính thức `ollama/ollama`             | Chạy mô hình AI cục bộ (CPU hoặc GPU)       |
| Tesseract OCR | 5.5.0     | Apache-2.0         | Gói Alpine 3.22 `tesseract-ocr`, `tesseract-ocr-data-vie`, `tesseract-ocr-data-eng` (dữ liệu Apache-2.0), cài khi dựng `core/ocr` trên `node:22.22.3-alpine3.22` | Nhận dạng chữ trên ảnh giấy tờ, chạy cục bộ |
| ClamAV        | 1.5.2     | GPL-2.0-only       | Ảnh chính thức `clamav/clamav-debian` (amd64, arm64) | Kiểm dịch mã độc tệp tải lên, chạy dịch vụ riêng |
| Swagger UI    | 5.17.14   | Apache-2.0         | Ảnh chính thức `swaggerapi/swagger-ui`     | Trang tài liệu API của lõi (`/docs/`)       |
| Caddy         | 2.10.2    | Apache-2.0         | Ảnh chính thức `caddy` (tùy chọn)          | Proxy HTTPS, tự cấp chứng chỉ (`COMPOSE_PROFILES=https`) |

## Thư viện (trình quản lý gói)

Phiên bản là bản cài đặt chính xác ghi trong `package-lock.json` của từng ứng dụng (`npm ci` cài đúng bản này).

| Thư viện              | Phiên bản | Giấy phép  | Nơi dùng                                       |
| --------------------- | --------- | ---------- | ---------------------------------------------- |
| Nuxt                  | 4.6.4     | MIT        | `apps/admin`                                   |
| Nuxt                  | 3.21.11   | MIT        | `apps/citizen`, `apps/commune`                 |
| Vue                   | 3.5.45    | MIT        | `apps/admin`, `apps/citizen`, `apps/commune`   |
| Vue Router            | 5.5.1     | MIT        | `apps/admin`                                   |
| Vue Router            | 4.6.5     | MIT        | `apps/citizen`, `apps/commune`                 |
| Tailwind CSS          | 3.4.19    | MIT        | `apps/admin`, `apps/citizen`, `apps/commune`   |
| `@nuxtjs/tailwindcss` | 6.14.0    | MIT        | `apps/admin`, `apps/citizen`, `apps/commune`   |
| `lucide-vue-next`     | 1.0.0     | ISC        | `apps/admin`, bộ biểu tượng                    |
| `lucide-vue-next`     | 0.468.0   | ISC        | `apps/citizen`, `apps/commune`, bộ biểu tượng  |
| `@fontsource/be-vietnam-pro` | 5.3.0 | OFL-1.1 | `apps/admin`, `apps/citizen`, `apps/commune`, phông chữ đóng gói cùng ứng dụng |
| `pg`                  | 8.23.1    | MIT        | `apps/citizen` (LISTEN thời gian thực)        |
| `zod`                 | 3.25.76   | MIT        | `apps/citizen`, `apps/commune`                 |
| TypeScript            | 5.9.3     | Apache-2.0 | `apps/citizen`, `apps/commune`                 |
| `vue-tsc`             | 2.2.12    | MIT        | `apps/commune`, kiểm tra kiểu                  |
| `@types/pg`           | 8.23.1    | MIT        | `apps/citizen` (LISTEN thời gian thực)        |
| `@types/node`         | 22.20.5   | MIT        | `apps/citizen`, `apps/commune`                 |
| `@playwright/test`    | 1.65.1    | Apache-2.0 | `apps/citizen`, kiểm thử giao diện             |
| Prettier              | 3.3.3     | MIT        | Định dạng mã (`make format`), chạy qua `npx` trong Docker, không đóng gói cùng ứng dụng |

Các dịch vụ của lõi (`core/orchestrator`, `core/files`, `core/accounts`, `core/ai`) chỉ dùng Node.js, không có thư viện ngoài.

Thư viện bắc cầu: đã đối chiếu giấy phép của toàn bộ 894 gói trong ba `package-lock.json` (trường `license` trong
`package.json` của từng gói đã cài). Tất cả thuộc danh sách OSI hoặc là phạm vi công cộng: MIT, ISC, Apache-2.0,
BSD-2-Clause, BSD-3-Clause, 0BSD, MIT-0, BlueOak-1.0.0, MPL-2.0, CC0-1.0, OFL-1.1. Ba trường hợp cần ghi rõ, đều chỉ
dùng khi dựng ứng dụng (không chạy trong sản phẩm): `caniuse-lite` (CC-BY-4.0, bảng dữ liệu trình duyệt của
Browserslist), `node-forge` (giấy phép kép BSD-3-Clause hoặc GPL-2.0, dùng theo BSD-3-Clause), `only` (MIT, ghi
trong Readme của gói). Bản phát hành kèm SBOM dạng SPDX và CycloneDX liệt kê đầy đủ các thành phần.

## Mô hình AI

Kho mã không chứa trọng số mô hình. Dịch vụ `ai-models` tải mô hình từ thư viện Ollama vào volume
Docker ở lần chạy đầu. Mô hình chạy trên máy chủ của đơn vị, không gọi API AI bên ngoài vì dữ liệu là dữ liệu mật.

| Mô hình | Phiên bản (thẻ Ollama) | Giấy phép | Dùng để |
| --- | --- | --- | --- |
| Qwen3 1.7B (Alibaba Qwen) | `qwen3:1.7b` | Apache-2.0 | Chọn câu trích dẫn (mặc định, `AI_CHAT_MODEL`) |
| BGE-M3 (BAAI) | `bge-m3` | MIT | Vector 1024 chiều cho tìm kiếm ngữ nghĩa (`AI_EMBED_MODEL`) |

Đổi mô hình qua `.env` thì người triển khai tự kiểm tra giấy phép của mô hình đó; chỉ dùng mô hình
có giấy phép mở (Apache-2.0, MIT).

## Monitoring / IT-OT tùy chọn (profile)

| Thành phần | Phiên bản ghim | Giấy phép dự án | Nguồn / vai trò |
| --- | --- | --- | --- |
| Prometheus | 3.4.2 | Apache-2.0 | `prom/prometheus`, metrics |
| Grafana OSS | 12.0.2 | AGPL-3.0-only | `grafana/grafana`, dashboard độc lập |
| Alertmanager | 0.28.1 | Apache-2.0 | `prom/alertmanager`, định tuyến cảnh báo nội bộ |
| Node Exporter | 1.9.1 | Apache-2.0 | `prom/node-exporter`, tùy chọn metrics Linux host/VM |
| Blackbox Exporter | 0.26.0 | Apache-2.0 | `prom/blackbox-exporter`, health probe |
| PostgreSQL Exporter | 0.17.1 | Apache-2.0 | `prometheuscommunity/postgres-exporter`, pg_monitor |
| Eclipse Mosquitto | 2.0.22 | EPL-2.0 OR EDL-1.0 | `eclipse-mosquitto`, MQTT broker |
| Python | 3.12-slim | PSF-2.0 | `python`, worker/simulator, hồ dữ liệu `core/lake` |
| paho-mqtt | 2.1.0 | EPL-2.0 OR EDL-1.0 | PyPI, MQTT |
| psycopg (binary) | 3.2.9 | LGPL-3.0-only | PyPI, driver PostgreSQL |
| boto3 | 1.39.3 | Apache-2.0 | PyPI, S3 |
| pyarrow | 20.0.0 | Apache-2.0 | PyPI, Parquet |
| duckdb | 1.3.2 | MIT | PyPI, ghi Parquet và truy vấn lịch sử (gói thiết bị, `core/lake`) |
| prometheus-client | 0.22.1 | Apache-2.0 | PyPI, metrics worker |

Các thư viện Python ghim chính xác trong `modules/quan-ly-thiet-bi/runtime/requirements.txt` và
`core/lake/requirements.txt`.

## Năng lực mở rộng (ký số, tài liệu và quản lý bí mật)

| Thành phần | Phiên bản | Giấy phép dự án | Nguồn / vai trò |
| --- | --- | --- | --- |
| pyHanko | 0.25.3 | MIT | [PyPI](https://pypi.org/project/pyHanko/0.25.3/), ký và xác minh PDF PAdES thử nghiệm |
| ReportLab | 4.4.0 | BSD ([license.txt trong gói](https://pypi.org/project/reportlab/4.4.0/)) | Tạo PDF kết quả thử nghiệm |
| MkDocs | 1.6.1 | BSD-2-Clause | [PyPI](https://pypi.org/project/mkdocs/1.6.1/), dựng Developer Portal |
| Python (ảnh nền bộ ký) | `python:3.12-slim` | PSF-2.0 (Python); các gói hệ điều hành theo giấy phép riêng | [Ảnh chính thức](https://hub.docker.com/_/python), Dockerfile của `modules/xa/results` |
| OpenBao | Máy chủ ngoài, phiên bản do người triển khai chọn | MPL-2.0 | [LICENSE](https://github.com/openbao/openbao/blob/main/LICENSE), KV v2/AppRole qua HTTPS; không đóng gói hoặc tự cài máy chủ |

Phiên bản thư viện trực tiếp được ghim tại `modules/xa/results/requirements.txt` và `docs/requirements-docs.txt`.
Ảnh Python dùng thẻ `3.12-slim` (không ghim digest); các dependency bắc cầu Python và gói Debian, gồm `fonts-dejavu-core`,
cần đối chiếu giấy phép theo môi trường dựng thực tế và SBOM. Không suy rộng giấy phép Python cho toàn bộ ảnh.
OpenBao là dịch vụ độc lập, không sửa mã nguồn hoặc nhúng vào CommuneOS; cần kiểm tra LICENSE của phiên bản triển khai.

## Tương thích giấy phép

Mã của CommuneOS phát hành theo Apache-2.0. Các thành phần dùng giấy phép copyleft được dùng theo cách không tạo ra
tác phẩm phái sinh gộp với mã của dự án, nên không ảnh hưởng tới giấy phép Apache-2.0:

| Thành phần | Giấy phép | Cách dùng |
| --- | --- | --- |
| ClamAV | GPL-2.0-only | Tiến trình riêng trong container riêng; dịch vụ tệp gửi dữ liệu qua giao thức mạng clamd |
| Grafana OSS | AGPL-3.0-only | Tiến trình riêng trong container riêng (profile `monitoring`), không sửa mã; chỉ thêm tệp cấu hình, dashboard JSON của dự án |
| Eclipse Mosquitto | EPL-2.0 hoặc EDL-1.0 | Tiến trình riêng trong container riêng (profile `iot`), giao tiếp qua MQTT |
| paho-mqtt | EPL-2.0 hoặc EDL-1.0 | Thư viện Python không sửa đổi, dùng theo EDL-1.0 (BSD-3-Clause) |
| psycopg | LGPL-3.0-only | Thư viện Python nạp động, không sửa đổi; LGPL cho phép dùng trong phần mềm theo giấy phép khác |
| MPL-2.0 (một số gói npm) | MPL-2.0 | Gói không sửa đổi, cài qua npm; MPL-2.0 chỉ áp dụng ở cấp tệp của chính gói đó |

Không tệp nào của các dự án trên được sao chép vào kho mã này; tất cả lấy qua ảnh container chính thức hoặc trình quản lý
gói theo phiên bản trong các bảng trên; OpenBao là dịch vụ ngoài do người triển khai quản lý.
