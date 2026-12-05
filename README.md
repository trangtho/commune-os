<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0
-->

# CommuneOS

[![CI](https://github.com/trangtho/commune-os/actions/workflows/ci.yml/badge.svg)](https://github.com/trangtho/commune-os/actions/workflows/ci.yml)
[![Giấy phép: Apache-2.0](https://img.shields.io/badge/gi%E1%BA%A5y%20ph%C3%A9p-Apache--2.0-blue)](LICENSE)
[![REUSE](https://img.shields.io/badge/REUSE-3.3-green)](REUSE.toml)
[![Phát hành](https://img.shields.io/github/v/release/trangtho/commune-os?label=ph%C3%A1t%20h%C3%A0nh)](https://github.com/trangtho/commune-os/releases/latest)

**Tiếng Việt** · [English](README.en.md)

**Lõi mở DX-OS (DX-OS Open-Core) cho tổ chức nhiều đơn vị, có các gói nghiệp vụ cắm/rút. Ứng dụng minh họa chính:
dịch vụ hành chính cấp xã.**

CommuneOS là nền tảng headless, đa đơn vị (multi-tenant). Lõi cung cấp định danh, cổng API, dữ liệu cách ly theo
đơn vị, quy trình BPMN, kho tệp, sổ ghi nhận ký số chống sửa xóa, thông báo, AI chạy trên máy chủ của tổ chức (trợ lý
RAG, nhận dạng chữ, tác tử có người duyệt). Nghiệp vụ nằm trong
các gói, bật bằng biến `COMMUNEOS_MODULES`, không cần sửa mã của lõi:

| Gói | Nội dung |
| --- | --- |
| [`xa`](modules/xa/README.md) | Dịch vụ hành chính cấp xã: Kênh người dân, màn hình cán bộ, danh mục thủ tục, hồ sơ, trợ lý AI, dữ liệu địa giới hành chính |
| [`doanh-nghiep`](modules/doanh-nghiep/README.md) | Ví dụ doanh nghiệp: "Công ty A" duyệt đơn nghỉ phép trên cùng lõi |
| [`quan-ly-thiet-bi`](modules/quan-ly-thiet-bi/README.md) | Hội tụ IT/OT mô phỏng: thiết bị ảo gửi MQTT, bản sao số, dữ liệu nóng/ấm/lạnh (PostgreSQL → Parquet, DuckDB) |

Bài dự thi khối Phần mềm nguồn mở, Kỳ thi Olympic Tin học sinh viên Việt Nam lần thứ 35 (OLP'26), chủ đề "Xây dựng
Hệ điều hành Chuyển đổi số bằng Công nghệ Lõi nguồn mở (DX-OS Open-Core)".

**Nhóm dự thi:** ASET_1, Học viện Kỹ thuật và Công nghệ an ninh.

### Dành cho ban giám khảo

| Muốn xem | Ở đâu |
| --- | --- |
| Cài và chạy thử (lần đầu khoảng 20 phút, phần lớn là tải mô hình AI) | `make secrets && make up && make demo`, chi tiết ở [Bắt đầu nhanh](#bắt-đầu-nhanh) |
| Tra cứu địa giới hành chính (tích hợp trong gói xã mặc định) | [Kênh người dân](http://localhost:3000/dia-gioi-hanh-chinh) · [Bảng quản trị](http://localhost:3001/don-vi-hanh-chinh) |
| Mỗi yêu cầu của đề nằm ở mã nguồn nào, kiểm tra bằng lệnh nào | [Đối chiếu yêu cầu đề thi](#đối-chiếu-yêu-cầu-đề-thi), gồm bốn nguyên lý kỹ thuật |
| Tài khoản mẫu cho từng vai trò | [Tài khoản](#tài-khoản) |
| Toàn bộ kiểm thử (CI chạy ở mỗi pull request) | `make test`, `make test-platform`, `make example-enterprise`, xem [Kiểm thử](#kiểm-thử) |
| Bản phát hành kèm SBOM (SPDX, CycloneDX) và `SHA256SUMS` | [Releases](https://github.com/trangtho/commune-os/releases/latest) |
| Thêm một nghiệp vụ mới trên cùng lõi | `make module-create`, xem [Mở rộng](#mở-rộng) |

### Năng lực mở rộng

Xem [hướng dẫn tám năng lực mở rộng](docs/COMPETITIVE_FEATURES.md) về biến thể BPMN/DMN, PAdES demo, OpenBao,
Event Bus, OCR, PWA, dữ liệu công khai và Developer Portal. Các mục tích hợp cần được kiểm thử trên bản demo riêng.

Xem thêm [sáu năng lực phân tích và kiểm định](docs/ADVANTAGE_FEATURES.md): minh chứng module, IT/OT, Process Mining,
điều phối tác tử, mô phỏng tải công việc và Quality Center.

## Mục lục

- [Điểm nổi bật](#điểm-nổi-bật)
- [Giao diện](#giao-diện)
- [Kiến trúc](#kiến-trúc)
- [Đối chiếu yêu cầu đề thi](#đối-chiếu-yêu-cầu-đề-thi)
- [Bắt đầu nhanh](#bắt-đầu-nhanh)
- [Kiểm thử](#kiểm-thử)
- [Cấu hình và triển khai](#cấu-hình-và-triển-khai)
- [Mở rộng](#mở-rộng)
- [Hướng phát triển](#hướng-phát-triển)
- [Tài liệu](#tài-liệu)
- [Đóng góp](#đóng-góp)
- [Giấy phép](#giấy-phép)

## Điểm nổi bật

- **Một lõi, nhiều nghiệp vụ.** Xã, doanh nghiệp, giám sát thiết bị chạy chung một lõi. Thêm nghiệp vụ là thêm một thư
  mục gói và khai báo `module.json`, không sửa mã của lõi; `make module-create` sinh khung gói chạy được ngay.
- **Dữ liệu tách biệt từng đơn vị ngay trong cơ sở dữ liệu.** RLS của PostgreSQL lọc từng dòng theo đơn vị trong token;
  vượt qua giao diện cũng không đọc được dữ liệu đơn vị khác. Quản trị hệ thống không đọc được nội dung hồ sơ.
- **Không sửa, xóa lén được.** Mỗi thao tác ghi vào sổ nối chuỗi băm SHA-256, đầu chuỗi được ký số Ed25519 bằng khóa nằm
  ngoài cơ sở dữ liệu; trang Sổ ghi nhận chỉ ra dòng bị sửa.
- **AI chạy trên máy chủ của tổ chức.** Trợ lý trả lời có trích dẫn nguồn, nhận dạng chữ trên giấy tờ, tác tử đề xuất
  việc cần làm nhưng chỉ thực hiện khi cán bộ duyệt; không gọi dịch vụ AI bên ngoài, dữ liệu cá nhân được che trước khi
  đưa vào mô hình.
- **Số liệu có nguồn gốc.** Trung tâm điều hành tính từ sổ ghi nhận, kèm phả hệ số liệu và kiểm tra chất lượng tự động;
  dữ liệu cũ tự chuyển sang hồ dữ liệu Parquet để phân tích lịch sử.
- **Đa ngôn ngữ ở lõi.** Lõi giữ bản dịch của mọi gói (`api.i18n_bundle`); gói khai báo tệp dịch trong `module.json`,
  công cụ viết gói báo khóa còn thiếu. Bảng quản trị chuyển Tiếng Việt / English.
- **Vận hành tự động.** Một lệnh `make up` dựng toàn bộ; GitOps tự cập nhật theo tag phát hành, sao lưu trước khi cập
  nhật, tự quay về khi lỗi; tệp tải lên luôn qua kiểm dịch mã độc.
- **Dữ liệu mở và địa giới mới.** Gói xã có sẵn 34 tỉnh/thành, 3.321 xã/phường/đặc khu, đối chiếu địa chỉ cũ sang mới
  và mã bưu chính (Địa Chỉ Việt, CC BY 4.0); danh mục thủ tục công khai dạng JSON/CSV.
- **Phân tích và kiểm định.** Trung tâm kiểm định trong bảng quản trị: phân tích quy trình thực tế từ sổ ghi nhận,
  mô phỏng tải công việc, điều phối đề xuất của tác tử AI, ưu tiên kiểm tra thiết bị, minh chứng kiểm thử.

## Giao diện

Ảnh chụp từ bản chạy thật với dữ liệu mẫu của `make demo` (dữ liệu giả lập).

| Kênh người dân (http://localhost:3000) | Màn hình cán bộ xã (http://localhost:3002) |
| --- | --- |
| ![Trang chủ Kênh người dân: tìm thủ tục, nộp hồ sơ, theo dõi hồ sơ](docs/images/citizen-home.jpg) | ![Tổng quan của cán bộ: hồ sơ mới, đang xử lý, quá hạn](docs/images/commune-home.jpg) |
| Tìm thủ tục, nộp hồ sơ trực tuyến, hỏi trợ lý AI | Hồ sơ cần xử lý, việc được giao, thông báo |
| ![Hồ sơ của tôi: số hồ sơ theo trạng thái, hạn xử lý](docs/images/citizen-ho-so.jpg) | ![Trung tâm điều hành: số liệu theo ngày từ sổ ghi nhận](docs/images/commune-bao-cao.jpg) |
| Theo dõi tiến độ, hạn xử lý, bổ sung giấy tờ | Trung tâm điều hành: số liệu theo ngày, theo bước, quá hạn |

| Bảng quản trị hệ thống (http://localhost:3001) | |
| --- | --- |
| ![Tổng quan quản trị: đơn vị, hoạt động toàn hệ thống, nguồn và chất lượng dữ liệu](docs/images/admin-tong-quan.jpg) | ![Tình trạng hệ thống: từng dịch vụ của lõi tự kiểm tra](docs/images/admin-tinh-trang.jpg) |
| Đơn vị, hoạt động toàn hệ thống, nguồn và chất lượng dữ liệu | Tình trạng từng dịch vụ của lõi, tự kiểm tra mỗi 30 giây |
| ![Gói nghiệp vụ bằng tiếng Anh: tên gói, loại đơn vị, danh mục lấy từ bản dịch của lõi](docs/images/admin-goi-en.jpg) | ![Tác tử AI bằng tiếng Anh: tác tử của lõi và của từng gói](docs/images/admin-tac-tu-en.jpg) |
| Gói nghiệp vụ (English): chữ của gói lấy từ bản dịch của lõi | Tác tử AI có người duyệt, của lõi và của từng gói |
| ![Trung tâm kiểm định: phân tích quy trình thực tế từ sổ ghi nhận, thời gian trung bình và P90](docs/images/admin-kiem-dinh.jpg) | ![Danh mục địa giới hành chính: 34 tỉnh/thành, 3.321 đơn vị cấp xã, tra cứu và đối chiếu](docs/images/admin-dia-gioi.jpg) |
| Trung tâm kiểm định: quy trình thực tế, mô phỏng tải, tác tử, thiết bị, minh chứng kiểm thử | Danh mục địa giới: tra cứu, đối chiếu địa chỉ cũ, liên kết đơn vị |

| Dữ liệu mở và thông tin phần mềm (Kênh người dân) | |
| --- | --- |
| ![Tra cứu địa giới và mã bưu chính trên Kênh người dân, ghi nguồn dữ liệu](docs/images/citizen-dia-gioi.jpg) | ![Chân trang: phiên bản, giấy phép Apache-2.0, mã nguồn, nhóm, nguồn dữ liệu](docs/images/citizen-chan-trang.jpg) |
| Tra cứu địa giới mới, mã bưu chính, đối chiếu địa chỉ cũ sang mới | Chân trang: phiên bản, giấy phép, liên kết mã nguồn, nhóm ASET_1 |

## Kiến trúc

```mermaid
flowchart LR
  subgraph T2["Tầng 2 · apps/"]
    citizen["Kênh người dân"]
    commune["Màn hình cán bộ"]
    admin["Bảng quản trị"]
  end
  subgraph T1["Tầng 1 · core/"]
    gw["Cổng API<br/>APISIX"]
    idp["Định danh<br/>Keycloak"]
    rest["API dữ liệu<br/>PostgREST"]
    orch["Điều phối<br/>orchestrator"]
    files["Dịch vụ tệp"]
    av["ClamAV<br/>kiểm dịch"]
    lake["Hồ dữ liệu<br/>Parquet, DuckDB"]
    ai["AI gateway"]
    acc["Tài khoản<br/>accounts"]
    db[("PostgreSQL<br/>RLS, sổ ghi nhận")]
    flow["Flowable<br/>BPMN"]
    s3[("SeaweedFS<br/>S3")]
    llm["Ollama<br/>mạng nội bộ"]
    ocr["OCR<br/>Tesseract"]
  end
  subgraph T3["modules/"]
    m["xa · doanh-nghiep · quan-ly-thiet-bi<br/>SQL, BPMN, vai trò, tri thức"]
  end
  T2 -->|JWT| gw
  gw -. kiểm token .-> idp
  gw --> rest & orch & files & lake & ai & acc
  orch & files & lake & ai --> rest --> db
  orch --> flow
  files --> av
  files & lake --> s3
  ai --> llm & ocr
  acc --> idp
  m -. nạp khi khởi động .-> T1
```

| Thư mục | Nội dung |
| --- | --- |
| `core/` | Tầng 1: dịch vụ và API, không có giao diện |
| `apps/citizen` | Kênh người dân (Nuxt 3): tra cứu thủ tục, nộp và theo dõi hồ sơ, kho giấy tờ, trợ lý AI ([README](apps/citizen/README.md)) |
| `apps/commune` | Màn hình cán bộ (Nuxt 3): xử lý hồ sơ, giao việc, Trung tâm điều hành; trang thiết bị khi đơn vị dùng gói `quan-ly-thiet-bi` |
| `apps/admin` | Bảng quản trị hệ thống (Nuxt 4): đơn vị theo loại, gói, sổ ghi nhận, tác tử, giám sát; danh mục cấu hình của từng gói (gói xã: thủ tục hành chính; gói doanh nghiệp: loại đơn) dựng từ khai báo của gói |
| `modules/` | Gói nghiệp vụ; mỗi gói khai báo SQL, BPMN, việc định kỳ, vai trò, tri thức trong `module.json` |
| `packages/` | Mã giao diện, xác thực dùng chung cho các ứng dụng |

Ứng dụng nằm riêng trong `apps/`, không nằm trong thư mục gói, vì một ứng dụng có thể phục vụ nhiều gói. Ứng dụng chỉ
gọi lõi qua cổng API; quyền theo đơn vị do RLS trong PostgreSQL quyết định, nên vượt qua giao diện cũng không đọc được
dữ liệu đơn vị khác. Quản trị hệ thống cấu hình đơn vị, thủ tục nhưng không đọc được nội dung hồ sơ. Ranh giới lõi và
gói: [docs/LOI_DUNG_CHUNG.md](docs/LOI_DUNG_CHUNG.md).

### Dịch vụ của lõi

| Dịch vụ compose | Thành phần | Vai trò |
| --- | --- | --- |
| `identity`, `identity-setup` | Keycloak | SSO, MFA (TOTP), tài khoản theo đơn vị và vai trò |
| `gateway` | Apache APISIX | `/rest`, `/workflow`, `/files`, `/lake`, `/accounts`, `/ai` (kiểm JWT), `/public` (khách), `/docs` |
| `db`, `rest` | PostgreSQL 17 + pgvector, PostgREST | Dữ liệu có cấu trúc, API tự sinh, RLS theo đơn vị, bản dịch (`api.i18n_bundle`) |
| `workflow-engine`, `orchestrator` | Flowable, Node.js | Quy trình BPMN, việc định kỳ cho mọi gói |
| `storage`, `files` | SeaweedFS, Node.js | Kho S3 cho giấy tờ; kiểm tra định dạng, SHA-256 ([core/files](core/files/README.md)) |
| `antivirus` | ClamAV | Kiểm dịch mã độc mọi tệp tải lên trước khi lưu; không quét được thì từ chối |
| `lake` | Python, DuckDB | Hồ dữ liệu: chép ngày đã khép sổ sang Parquet, phân tích lịch sử ([core/lake](core/lake/README.md)) |
| `accounts` | Node.js | Quản lý tài khoản cán bộ qua Keycloak ([core/accounts](core/accounts/README.md)) |
| `ai`, `ai-gateway`, `ai-models` | Ollama, Node.js | Tìm kiếm lai toàn văn + vector, chọn trích dẫn, lời giải thích cho tác tử ([core/ai](core/ai/README.md)) |
| `ocr` | Tesseract | Nhận dạng chữ trên ảnh giấy tờ (tiếng Việt), chỉ trong mạng nội bộ |
| `api-docs` | Swagger UI | Tài liệu API của lõi, gọi thử được ([core/api-docs](core/api-docs/README.md)) |

AI chạy trong mạng Docker không có đường ra Internet; không gọi API AI bên ngoài. Mô hình mặc định `qwen3:1.7b`,
`bge-m3` (giấy phép Apache-2.0, MIT) không nằm trong kho mã, `make up` tự tải ở lần chạy đầu (khoảng 2,6 GB).

## Đối chiếu yêu cầu đề thi

**Tầng 1 – Lõi headless (PaaS)**

| Nhóm năng lực | Đáp ứng | Mã nguồn | Kiểm tra |
| --- | --- | --- | --- |
| Định danh và bảo mật | SSO, MFA bằng TOTP (Keycloak); `make secrets` sinh bí mật ngẫu nhiên; quét mã độc tệp tải lên; ký số Ed25519 mốc sổ ghi nhận, khóa nằm ngoài cơ sở dữ liệu. Chưa có HSM | `core/identity`, `core/ops`, `core/files`, `core/db/init/15-ky-so-so-ghi-nhan.sql` | `make test` |
| Biên mạng và đa thuê bao | APISIX kiểm JWT mọi tuyến; RLS cách ly đơn vị; che số giấy tờ, điện thoại, email trước khi đưa vào AI | `core/gateway`, `core/db/init`, `core/ai` | `make test`, `make test-sql` |
| Dịch thuật và bản địa hóa | Dịch vụ bản dịch dùng chung của lõi: ngôn ngữ hỗ trợ (vi mặc định, en), bản dịch theo gói nạp từ mục `i18n` của `module.json`, `/public/rpc/i18n_bundle` cho mọi ứng dụng, ngôn ngữ lạ về tiếng Việt; công cụ viết gói báo khóa thiếu; bảng quản trị song ngữ. Kênh người dân, màn hình cán bộ còn tiếng Việt | `core/db/init/18-ban-dia-hoa.sql`, `modules/*/i18n`, `core/sdk`, `apps/admin/app/locales` | `make test-platform`, `make test-sdk` |
| Dữ liệu có cấu trúc | PostgREST tự sinh API có RLS từng dòng; phiên bản thủ tục; chuỗi thời gian của thiết bị; số liệu điều hành `api.ops_summary` | `core/db`, `core/rest`, `modules/*/db` | `make test-platform` |
| Dữ liệu phi cấu trúc | Kho S3, dịch vụ tệp có SHA-256; chỉ mục toàn văn và vector; biểu mẫu sinh từ gói thủ tục | `core/files`, `core/db/init/10-tri-thuc.sql`, `modules/xa/packs` | `make test` |
| Quy trình và tự động hóa | Flowable BPMN cho mọi gói; việc định kỳ khai báo trong `module.json`; nạp gói thủ tục hàng loạt | `core/orchestrator`, `modules/*/bpmn` | `make example-enterprise` |
| Vận hành và giám sát | Sổ ghi nhận hash-chain có mốc ký số; mã truy vết `X-Request-Id` gắn tại cổng, ghi kèm lỗi ở mọi dịch vụ; Prometheus, Grafana, Alertmanager; CI dựng lại từ mã nguồn; sao lưu, khôi phục; GitOps kéo từ Git, tự phục hồi dịch vụ | `core/db/init/05-so-ghi-nhan.sql`, `core/gateway`, `core/monitoring`, `core/backup`, `core/ops` | `make test`, `make monitoring-test`, `make gitops-test` |
| Truyền thông | Thông báo trong ứng dụng dùng chung của lõi (theo đơn vị, vai trò, người nhận); thời gian thực (LISTEN/NOTIFY → SSE); MQTT cho thiết bị | `core/db/init/13-thong-bao.sql`, `apps/*/server/api/live.get.ts`, `modules/quan-ly-thiet-bi` | `make test-platform`, `make iot-test` |

**Tầng 2 – Không gian H-P-D-I và Tầng 3**

| Không gian | Đáp ứng | Mã nguồn |
| --- | --- | --- |
| H – Con người số | Kênh người dân, màn hình cán bộ, giao việc, lịch hẹn, tri thức nội bộ | `apps/citizen`, `apps/commune` |
| P – Quy trình số | Thủ tục hành chính, đơn nghỉ phép, xử lý sự cố thiết bị theo BPMN; biểu mẫu kiểm tra chống sai sót | `modules/*/bpmn`, `modules/xa/packs` |
| D – Dữ liệu số | Trung tâm điều hành (số liệu lõi + biểu đồ từng gói) kèm nguồn và chất lượng số liệu; lịch sử dài hạn từ hồ dữ liệu; sổ ghi nhận kiểm chứng được | `apps/commune/pages/bao-cao`, `core/db/init/12-dieu-hanh.sql`, `core/lake` |
| I – Trí tuệ số | Tìm kiếm toàn văn và vector, trợ lý RAG luôn trích dẫn nguồn; tác tử AI có người duyệt (lõi có sẵn tác tử theo dõi tiến độ cho mọi gói, gói thêm tác tử riêng; trang quản trị, giám sát tác tử); OCR giấy tờ; mô hình chạy cục bộ | `core/ai`, `core/ocr`, `core/db/init/14-tac-tu.sql`, `apps/admin/app/pages/tac-tu.vue` |
| Tầng 3 | Gói nghiệp vụ cắm/rút: xã, doanh nghiệp, quản lý thiết bị; gói định nghĩa loại đơn vị và danh mục cấu hình riêng, bảng quản trị tự dựng trang; bộ công cụ viết gói | `modules/`, `core/sdk`, `core/db/init/16-danh-muc.sql` |

**Bốn nguyên lý thiết kế của đề**

| Nguyên lý | Cách làm | Kiểm tra |
| --- | --- | --- |
| (i) Phân tách chức năng theo vòng đời và tốc độ của dữ liệu | Giao dịch tác nghiệp chạy trên PostgreSQL; lõi tự chép dữ liệu của ngày đã khép sổ sang Parquet trong kho S3 (hồ dữ liệu, có SHA-256 và đối chiếu số dòng), phân tích lịch sử bằng DuckDB trên kho đó ([core/lake](core/lake/README.md)); gói khai báo tập dữ liệu riêng bằng mục `lake`. Gói thiết bị còn chuyển hẳn sự kiện cảm biến quá hạn khỏi PostgreSQL | `make test-platform`, `make lake-export`, trang Báo cáo của cán bộ |
| (ii) Hội tụ dữ liệu hành chính (IT) và dữ liệu vận hành (OT) | Cảm biến ảo → MQTT → bản sao số → bất thường mở quy trình BPMN cho cán bộ (`make iot-scenario`) | `make iot-test`, `make iot-sql-test`, `make iot-smoke` |
| (iii) Quản trị dữ liệu: phả hệ, nguồn gốc, chất lượng | Sổ ghi nhận hash-chain ghi nguồn gốc thay đổi, mốc ký số chống viết lại cả chuỗi; mỗi báo cáo tổng hợp kèm mốc căn cứ trên sổ, phả hệ số liệu (lấy từ đâu, lọc thế nào) và kiểm tra chất lượng tự động; nhật ký truy cập dữ liệu cá nhân; thời hạn lưu trữ | `make test-platform`, mục "Nguồn và chất lượng dữ liệu" trên trang Báo cáo |
| (iv) Bảo mật không tín nhiệm (Zero-Trust) gắn với GitOps | JWT tại cổng, RLS tại cơ sở dữ liệu; mọi tệp vào hệ thống qua một cửa duy nhất của lõi, bị kiểm dịch mã độc (ClamAV, luôn bật, không quét được thì từ chối); hạ tầng khai báo trong `docker-compose.yml`, CI kiểm tra mỗi pull request; máy chủ tự kéo phiên bản từ Git (tag phát hành), sao lưu trước khi cập nhật, tự quay về khi lỗi, báo khi bị sửa tay, tự phục hồi dịch vụ dừng hoặc không đạt healthcheck mỗi 5 phút (`make gitops-install`, [core/ops](core/ops/README.md#tự-cập-nhật-theo-git-gitops)) | `make test` (tệp EICAR bị chặn), `make gitops-test`, `make heal` |

## Bắt đầu nhanh

### Yêu cầu hệ thống

Docker Engine và Docker Compose (hoặc Podman với Compose tương thích), GNU Make, Git, Python 3 (khuyến nghị 3.12).
Máy x86-64 hoặc ARM64, không cần GPU.

- **Linux:** Docker Engine và Docker Compose.
- **macOS:** Docker Desktop và `make` của Xcode Command Line Tools.
- **Windows:** Docker Desktop bật tích hợp WSL2 (Ubuntu), chạy Makefile trong terminal Linux.

Khi build Nuxt trực tiếp, dùng Node.js 22.22.3 theo `core/ops/.nvmrc`.
CI kiểm tra build native và ảnh container riêng biệt.

Xem [hướng dẫn build đa nền tảng](docs/CROSS_PLATFORM.md) để kiểm tra manifest, build sạch và các giới hạn.

| | Tối thiểu | Khuyến nghị |
| --- | --- | --- |
| CPU | 4 nhân (AI trả lời khoảng 5 giây) | 8 nhân (khoảng 3 giây) |
| RAM | 8 GB | 16 GB (bật thêm giám sát, IT/OT) |
| Ổ đĩa trống | 25 GB | 40 GB |

Đo khi chạy `make test`: các dịch vụ dùng khoảng 6,3 GB RAM (AI 3,2 GB, ClamAV 1 GB, Keycloak 0,8 GB, Flowable
0,4 GB). Giám sát thêm 0,5 GB. Docker Desktop (Windows, macOS): cấp cho Docker ít nhất 8 GB bộ nhớ.

### Cài đặt

```bash
git clone https://github.com/trangtho/commune-os.git
cd commune-os
make secrets   # tạo .env, sinh ngẫu nhiên mọi bí mật, in mật khẩu quản trị hệ thống
make up        # dựng từ mã nguồn, khởi động, chạy migration, chờ mọi dịch vụ sẵn sàng (lần đầu khoảng 20 phút)
make demo      # (tùy chọn) dữ liệu giả lập của các gói đang cài: 2 xã, Công ty A, tài khoản, hồ sơ mẫu
```

Lần đầu `make up` tải ảnh container, dựng ba ứng dụng và tải mô hình AI (khoảng 2,6 GB); các lần sau chỉ vài phút.
Lệnh in tên dịch vụ đang chờ; xong thì in "Các dịch vụ đã sẵn sàng.".

| Giao diện | Địa chỉ |
| --- | --- |
| Kênh người dân | http://localhost:3000 |
| Bảng quản trị hệ thống | http://localhost:3001 |
| Màn hình cán bộ | http://localhost:3002 |
| Tài liệu API của lõi | http://localhost:9080/docs/ |
| Keycloak | http://localhost:8080 |

Sau mỗi lần `git pull`, chạy lại `make up`: lệnh dừng nếu `.env` thiếu biến mới (`make check-env` báo tên biến) và
khởi động lại các dịch vụ chạy thẳng mã nguồn. Cổng 5432 đã bị dùng thì đổi `POSTGRES_PORT` trong `.env`. Vừa khởi
động máy mà đăng nhập báo "Hệ thống định danh đang khởi động" thì chờ khoảng 1 phút cho Keycloak sẵn sàng.

### Tài khoản

Cài mới chỉ có tài khoản **quản trị hệ thống** (`COMMUNEOS_ADMIN_USERNAME`, `COMMUNEOS_ADMIN_PASSWORD` trong `.env`).
Quản trị tạo đơn vị kèm lãnh đạo; lãnh đạo tạo cán bộ; người dân tự đăng ký ở `/dang-ky`. Tài khoản mới phải đổi mật
khẩu tạm khi đăng nhập lần đầu. Hướng dẫn: [docs/QUAN_LY_NHAN_VIEN.md](docs/QUAN_LY_NHAN_VIEN.md).

`make demo` tạo các tài khoản sau theo đúng quy trình trên, mật khẩu chung `DEMO_PASSWORD` (mặc định `Demo@2026!`),
chỉ dùng trên máy phát triển:

| Tên đăng nhập | Đơn vị | Vai trò | Dùng ở |
| --- | --- | --- | --- |
| `lanhdao.xa-a`, `lanhdao.xa-b` | `xa-a`, `xa-b` | Lãnh đạo | Màn hình cán bộ, quản lý cán bộ của xã |
| `canbo.xa-a`, `canbo.xa-b` | `xa-a`, `xa-b` | Cán bộ | Màn hình cán bộ |
| `congdan.demo` | `xa-a` | Công dân | Kênh người dân |
| `congdan.khac` | `xa-b` | Công dân | Kênh người dân, thử cách ly dữ liệu |
| `giamdoc.cong-ty-a`, `truongphong.cong-ty-a`, `nhanvien.cong-ty-a` | `cong-ty-a` | Giám đốc, trưởng phòng, nhân viên | Gói doanh nghiệp qua trang tài liệu API (http://localhost:9080/docs/, nút Authorize), bảng quản trị |

## Kiểm thử

| Lệnh | Phạm vi |
| --- | --- |
| `make test` | 62 kiểm tra qua cổng API: cách ly đơn vị, quy trình, tệp, tài khoản, Kênh người dân, Trung tâm điều hành, AI, tác tử, OCR, ký số (tự chạy `make demo`) |
| `make test-platform` | Lõi khi không có gói xã: đơn vị, gói đã cài, bản dịch, sổ ghi nhận, quy trình, báo cáo có phả hệ, hồ dữ liệu |
| `make example-enterprise` | Gói doanh nghiệp trên cùng lõi, qua cổng API |
| `make test-sql` | Mọi bài kiểm thử RLS, phân quyền bằng SQL (ROLLBACK) |
| `make test-citizen`, `make test-commune` | Kiểm thử đơn vị hai ứng dụng |
| `make e2e-citizen` | Kiểm thử giao diện bằng Playwright, chạy trong Docker |
| `make test-architecture` | Hợp đồng kiến trúc: ứng dụng chỉ gọi lõi qua cổng, mã dùng chung đồng bộ |
| `make test-competitive`, `make test-advantages` | Các năng lực mở rộng, phân tích và kiểm định (không cần Docker) |
| `make test-administrative-data` | Dữ liệu địa giới: nguồn, mã nhất quán, sinh lại SQL giống hệt |
| `make test-sdk`, `make module-validate` | Bộ công cụ viết gói, khai báo `module.json` của mọi gói |
| `make monitoring-test`, `make iot-test`, `make iot-sql-test` | Cấu hình giám sát; gói IT/OT |
| `make gitops-test` | GitOps: cập nhật theo tag, quay về khi lỗi, phát hiện sửa tay (repo Git giả lập) |
| `make format-check` | Mã đã định dạng theo `.prettierrc.json` (`make format` để định dạng) |
| `reuse lint` | Tiêu đề giấy phép của mọi tệp |

CI dựng lại toàn bộ từ mã nguồn (trừ mô hình AI) và chạy các lệnh trên ở mỗi pull request. `make help` liệt kê mọi lệnh.

## Cấu hình và triển khai

Mọi cấu hình nằm trong `.env`, có chú thích từng biến trong [.env.example](.env.example); không cần sửa mã nguồn.

| Việc | Cách làm |
| --- | --- |
| Mạng nội bộ, HTTPS (Caddy tự cấp chứng chỉ), reverse proxy khác | [core/ops](core/ops/README.md) |
| Đổi bí mật, cập nhật phiên bản | [core/ops](core/ops/README.md#bí-mật-trong-env) |
| Sao lưu, khôi phục | `make backup`, `make restore BACKUP=...` ([core/backup](core/backup/README.md)) |
| Tự phục hồi dịch vụ | `make heal`: dựng lại dịch vụ bị dừng hoặc mất, khởi động lại dịch vụ không đạt healthcheck |
| Tự cập nhật theo Git (GitOps) | `make gitops-install` trên máy chủ ([core/ops](core/ops/README.md#tự-cập-nhật-theo-git-gitops)) |
| Giám sát hệ thống | `make monitoring-up`: Prometheus, Grafana (http://localhost:3300), Alertmanager. Grafana chỉ mở trên 127.0.0.1; xem từ máy khác thì dùng đường hầm SSH và đặt `GRAFANA_PUBLIC_URL` |
| IT/OT mô phỏng | `make iot-up`: broker MQTT, worker, thiết bị ảo ([gói quản lý thiết bị](modules/quan-ly-thiet-bi/README.md)) |
| Chọn gói nghiệp vụ | `COMMUNEOS_MODULES=xa,doanh-nghiep`; để rỗng thì chỉ chạy lõi |

Mặc định các cổng http chỉ mở trên `127.0.0.1`, cookie đăng nhập có `Secure`, `HttpOnly`. Bản demo (`DEMO_MODE=true`,
dữ liệu giả lập) không được đưa ra Internet; triển khai thật đặt `DEMO_MODE=false`, dùng HTTPS và không chạy
`make demo`. Không nhập dữ liệu cá nhân thật vào bản demo.

## Mở rộng

- **Thêm thủ tục:** sao `modules/xa/packs/_template/`, sửa `pack.yaml`, nạp ở bảng quản trị → Danh mục thủ tục, rồi
  mở cho từng xã.
- **Thêm gói nghiệp vụ:** `make module-create NAME=ten-goi [KIND="Trường học"]` sinh khung chạy được ngay (SQL có RLS,
  BPMN, danh mục mẫu, `module.json`, bản dịch tiếng Anh `i18n/en.json`, kiểm thử, `demo.sh` dữ liệu mẫu; `KIND` nếu
  gói định nghĩa loại đơn vị riêng);
  thêm tên gói vào `COMMUNEOS_MODULES`, kiểm tra bằng `make module-validate NAME=ten-goi`, rồi `make up`, `make demo`.
  Dịch vụ riêng của gói (nếu có) khai báo ở `modules/ten-goi/compose.yml`, chỉ dựng khi gói được cài.
  Mẫu: [modules/doanh-nghiep](modules/doanh-nghiep/README.md); hướng dẫn: [docs/LOI_DUNG_CHUNG.md](docs/LOI_DUNG_CHUNG.md#thêm-nghiệp-vụ-mới).
- **Xây ứng dụng mới:** thêm thư mục trong `apps/`, gọi API qua cổng; danh sách API ở http://localhost:9080/docs/.

## Hướng phát triển

| Hướng | Việc tiếp theo |
| --- | --- |
| Bảo mật | Khóa ký sổ ghi nhận trong HSM (PKCS#11, SoftHSM trên máy chủ không có phần cứng); tài khoản dịch vụ riêng cho worker IT/OT |
| Vận hành | Truy vết phân tán OpenTelemetry nối tiếp mã `X-Request-Id`; trạng thái GitOps trên bảng quản trị |
| Biên mạng | Chuyển Kênh người dân, màn hình cán bộ và thông báo lỗi của lõi sang dịch vụ bản dịch của lõi (bảng quản trị, hợp đồng gói đã dùng) |
| Không gian H-P-D-I | Bảng Kanban, lịch cho cán bộ; ứng dụng di động (PWA) cho cán bộ hiện trường; bản đồ WebGIS; bản sao số theo NGSI-LD |
| Tầng 3 | Thêm gói theo lĩnh vực (y tế, giáo dục, sản xuất) bằng `make module-create`; kho gói cộng đồng dùng chung hợp đồng `module.json` |
| Cộng đồng | Phát hành theo phiên bản ngữ nghĩa, mỗi bản kèm SBOM; nhận đóng góp qua pull request ([CONTRIBUTING.md](CONTRIBUTING.md)) |

## Tài liệu

| Tài liệu | Nội dung |
| --- | --- |
| [docs/](docs/README.md) | Mục lục tài liệu |
| [Danh mục địa giới hành chính](modules/xa/dia-gioi/README.md) | Dữ liệu địa giới tích hợp trong gói xã, mã bưu chính, đối chiếu địa chỉ và liên kết đơn vị |
| [docs/LOI_DUNG_CHUNG.md](docs/LOI_DUNG_CHUNG.md) | Ranh giới lõi và gói, hợp đồng `module.json` |
| [docs/PORTAL_ARCHITECTURE.md](docs/PORTAL_ARCHITECTURE.md) | Kiến trúc ba ứng dụng: phiên đăng nhập, gọi lõi qua cổng |
| [core/README.md](core/README.md) | Các dịch vụ của lõi |
| [apps/citizen/README.md](apps/citizen/README.md) | Kênh người dân: chức năng, trợ lý AI, tích hợp tùy chọn |
| [core/ops/README.md](core/ops/README.md) | Cài trên máy chủ, HTTPS, bí mật, giám sát |
| [DEPENDENCIES.md](DEPENDENCIES.md) | Thành phần bên thứ ba, phiên bản, giấy phép |

## Đóng góp

- Báo lỗi, đề xuất: [Issues](https://github.com/trangtho/commune-os/issues)
- Quy trình đóng góp: [CONTRIBUTING.md](CONTRIBUTING.md) · Quy tắc ứng xử: [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)
- Báo lỗ hổng bảo mật: [SECURITY.md](SECURITY.md)
- Lịch sử thay đổi: [CHANGELOG.md](CHANGELOG.md)
- Người đóng góp: [Contributors](https://github.com/trangtho/commune-os/graphs/contributors)

## Giấy phép

Phát hành theo [Apache License 2.0](LICENSE): được dùng, sửa đổi, phân phối lại, kể cả cho mục đích thương mại, với
điều kiện giữ thông báo bản quyền và giấy phép. Mỗi tệp mang tiêu đề SPDX; tệp không chú thích được (JSON, hình ảnh)
khai báo trong [REUSE.toml](REUSE.toml). Thành phần bên thứ ba được lấy qua ảnh container chính thức hoặc trình quản lý
gói, có ghim phiên bản, không sửa mã nguồn: [DEPENDENCIES.md](DEPENDENCIES.md).
