<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0
-->

# apps/citizen – Kênh người dân

Ứng dụng Tầng 2 của gói nghiệp vụ xã ([modules/xa](../../modules/xa/README.md)), dựng bằng Nuxt 3, Vue 3, TypeScript,
Tailwind CSS. Người dân tra cứu thủ tục, nộp và theo dõi hồ sơ, bổ sung giấy tờ, hỏi trợ lý AI. Mọi dữ liệu đi qua lõi:
máy chủ Nuxt gọi API của lõi qua cổng APISIX (`/rest`, `/files`, `/ai`, `/accounts`) bằng token của người dân, khách
gọi các hàm công khai qua `/public`. Ứng dụng không đọc ghi bảng của PostgreSQL; kết nối PostgreSQL duy nhất là
`LISTEN` để nhận thông báo thời gian thực ([docs/REALTIME_CITIZEN.md](../../docs/REALTIME_CITIZEN.md)).

Chạy, tài khoản thử, danh sách màn hình và API: [docs/CITIZEN_SETUP.md](../../docs/CITIZEN_SETUP.md).
Chỉ dùng dữ liệu **giả lập**; không nhập giấy tờ hay thông tin cá nhân thật.

## Chức năng

| Nhóm | Chức năng | Tài liệu |
| --- | --- | --- |
| Thủ tục | Danh mục thủ tục xã mình đang mở, tìm theo tình huống, gợi ý thủ tục, lộ trình hành chính, phiên bản và nguồn văn bản của thủ tục | [PROCEDURE_VERSION_PRIVACY_RETENTION.md](docs/PROCEDURE_VERSION_PRIVACY_RETENTION.md), [LIFE_JOURNEYS_14_FEATURES.md](docs/LIFE_JOURNEYS_14_FEATURES.md) |
| Nộp hồ sơ | Biểu mẫu theo từng thủ tục (kiểm tra ở cả trình duyệt và máy chủ), tự lưu bản nháp, kiểm tra trước khi nộp, nộp nhiều thủ tục cùng lúc, phiếu tiếp nhận (mô phỏng) | [WIZARD_AND_SERVICE_BATCHES.md](docs/WIZARD_AND_SERVICE_BATCHES.md), [PREFLIGHT_COUNTER_STAGES_SUPPLEMENTS.md](docs/PREFLIGHT_COUNTER_STAGES_SUPPLEMENTS.md) |
| Giấy tờ | Tải giấy tờ (kiểm tra chữ ký định dạng, tối đa 5 MB, quét mã độc nếu bật ClamAV), phiên bản, kho giấy tờ cá nhân, tự điền biểu mẫu có nguồn dữ liệu, gợi ý điền từ ảnh giấy tờ (OCR trên máy chủ) | [VAULT_AND_AUTOFILL.md](docs/VAULT_AND_AUTOFILL.md), [HANDOFF_CITIZEN_VAULT_AUTOFILL.md](docs/HANDOFF_CITIZEN_VAULT_AUTOFILL.md) |
| Theo dõi | Tra cứu, lọc, phân trang hồ sơ; công đoạn xử lý, hạn xử lý, bổ sung theo mục; nhận kết quả; thông báo thời gian thực | [DEADLINES_CASE_ACTIONS_DELIVERY_ROUTING.md](docs/DEADLINES_CASE_ACTIONS_DELIVERY_ROUTING.md) |
| Tại quầy | Đặt lịch một cửa, chuẩn bị hồ sơ tại quầy (mã 15 phút), mã chuyển hồ sơ cho cán bộ | [REPRESENTATION_COUNTER.md](docs/REPRESENTATION_COUNTER.md), [HANDOFF_SUPPORT.md](docs/HANDOFF_SUPPORT.md) |
| Người thân | Đại diện nộp thay, hồ sơ gia đình, quyền chia sẻ, lịch tư vấn, góp ý | [ACCESS_FAMILY_CONSULTATION_FEEDBACK.md](docs/ACCESS_FAMILY_CONSULTATION_FEEDBACK.md) |
| Quyền riêng tư | Cá nhân hóa có bật/tắt, nhật ký truy cập dữ liệu, vòng đời dữ liệu, đồng bộ dữ liệu định danh (OIDC, tắt mặc định) | [PERSONALIZATION_VNEID.md](docs/PERSONALIZATION_VNEID.md) |
| Trợ lý AI | Hỏi đáp thủ tục bằng AI chạy trên máy chủ của đơn vị, luôn trích dẫn nguồn; lịch sử hỏi đáp theo tài khoản | [INTELLIGENT_SERVICES_13_FEATURES.md](docs/INTELLIGENT_SERVICES_13_FEATURES.md), [core/ai](../../core/ai/README.md) |

Danh mục thủ tục mở rộng (mô phỏng): [EXPANDED_PROCEDURE_CATALOG.md](docs/EXPANDED_PROCEDURE_CATALOG.md).
Tổng hợp 18 chức năng quyền riêng tư và dịch vụ thông minh: [FEATURES_18_CURRENT_PROJECT.md](docs/FEATURES_18_CURRENT_PROJECT.md).

## Trợ lý AI (`/tro-ly`)

- Máy chủ Nuxt gọi dịch vụ AI của lõi qua cổng: `POST /ai/ask` bằng token người dân, hoặc `POST /public/ai/ask` với
  khách. Mô hình chạy trên máy chủ của đơn vị; ứng dụng không gọi API AI bên ngoài và không có cấu hình địa chỉ AI.
- Lõi che số điện thoại, số giấy tờ, email trước khi đưa câu hỏi vào mô hình; tìm kiếm lai toàn văn và ngữ nghĩa trên
  thủ tục đã công bố, câu hỏi thường gặp; mô hình chỉ chọn số thứ tự câu, câu trích dẫn chép nguyên văn từ nguồn.
- Câu trả lời ghép từ dữ liệu thủ tục đã công bố; chỉ hiện trích dẫn thuộc nguồn được phép. Nguồn là đường dẫn trong
  ứng dụng (`/thu-tuc/<mã>`, `/huong-dan`); không tìm được nguồn đủ tin cậy thì trả lời "chưa đủ dữ liệu", không có
  trích dẫn. Không đọc hồ sơ, giấy tờ hay dữ liệu cá nhân của người hỏi.
- AI chưa sẵn sàng (chưa tải mô hình) thì vẫn tìm kiếm toàn văn trên dữ liệu đã công bố (chế độ `DATA`).
- Đã đăng nhập: câu hỏi và câu trả lời lưu theo tài khoản (`citizen_ai_conversations`, `citizen_ai_messages`, RLS theo
  công dân và xã), không đưa vào kho tri thức. Khách không được lưu lịch sử.

| API | Việc |
| --- | --- |
| `POST /api/chat` | `{ message, procedureId?, conversationId? }` → `{ answer, mode, sources, suggestions, conversationId, saved }` |
| `GET /api/chat/knowledge` | Tình trạng chỉ mục tri thức, trợ lý AI của lõi đã sẵn sàng chưa |
| `GET /api/chat/conversations?page=1` | Hội thoại của tài khoản, 20 mục mỗi trang |
| `GET /api/chat/conversations/:id?before=<mã tin>` | 60 tin gần nhất, tải thêm bằng con trỏ |
| `DELETE /api/chat/conversations/:id` | Xóa hội thoại và các tin nhắn |

## Tích hợp tùy chọn (tắt mặc định)

Đặt trong môi trường của dịch vụ `citizen` (biến trong `.env` mà `docker-compose.yml` truyền vào, hoặc
`docker-compose.override.yml`); giá trị bí mật chỉ nằm phía máy chủ.

| Biến | Việc |
| --- | --- |
| `CITIZEN_OIDC_PROVIDER`, `CITIZEN_OIDC_ISSUER`, `CITIZEN_OIDC_AUTHORIZE_URL`, `CITIZEN_OIDC_TOKEN_URL`, `CITIZEN_OIDC_JWKS_URL`, `CITIZEN_OIDC_CLIENT_ID`, `CITIZEN_OIDC_CLIENT_SECRET`, `CITIZEN_OIDC_REDIRECT_URI` | Đăng nhập qua nhà cung cấp định danh OIDC bên ngoài (Authorization Code + PKCE, kiểm chữ ký ID token, nơi cấp, đối tượng nhận, hạn, nonce). Tài khoản liên kết theo `oidc-` + 48 ký tự đầu của `SHA256(issuer + '\|' + sub)`, không liên kết theo email hay họ tên. Kết nối VNeID cần thỏa thuận và phê duyệt chính thức (`CITIZEN_VNEID_INTEGRATION_APPROVED`) |
| `CITIZEN_RESULTS_ENDPOINT`, `CITIZEN_RESULTS_TOKEN` | Dịch vụ kết quả có ký số: `GET /results/{id}` (thông tin, trạng thái xác minh) và `/results/{id}/file` (PDF, tối đa 15 MB); chỉ gọi khi hồ sơ của chính người dân đã hoàn thành. Trạng thái "đã xác minh" là do dịch vụ đó báo, ứng dụng không tự kiểm chứng chữ ký |
| `CITIZEN_OCR_ENDPOINT`, `CITIZEN_OCR_TOKEN` | Dịch vụ nhận dạng văn bản riêng (chỉ nhận địa chỉ trong mạng nội bộ) để rà soát giấy tờ trong bản nháp. Không đặt thì dùng OCR của lõi (`POST /ai/ocr`, Tesseract trên máy chủ, ảnh JPG/PNG); Kênh người dân ghép dòng chữ với nhãn trường của thủ tục |
| `CITIZEN_SUPPORT_ENDPOINT`, `CITIZEN_SUPPORT_TOKEN` | Hệ thống phiếu hỗ trợ của cán bộ bên ngoài: `GET /citizen/tickets?citizenId=<uuid>`; chỉ hiện phiếu đúng người dân và đúng xã của phiên đăng nhập. Không đặt thì dùng yêu cầu hỗ trợ của lõi (`/yeu-cau-ho-tro`) |

Phát triển trên máy: chỉ chấp nhận địa chỉ HTTP với `localhost`, `127.0.0.1`.

## Cấu trúc

| Thư mục | Nội dung |
| --- | --- |
| `pages/`, `components/`, `layouts/` | Giao diện (Vue, Tailwind CSS) |
| `server/api/` | API của ứng dụng (BFF): kiểm tra phiên, dữ liệu vào, rồi gọi lõi qua cổng |
| `server/utils/` | Phiên đăng nhập (cookie mã hóa), gọi lõi (`citizenRpc`, `publicRpc`), OIDC, thời gian thực |
| `shared/` | Định nghĩa biểu mẫu từng thủ tục, kiểm tra dữ liệu dùng chung cho trình duyệt và máy chủ |
| `tests/` | Kiểm thử đơn vị (`node --test`) |
| `e2e/` | Kiểm thử giao diện (Playwright) |
| `docs/` | Tài liệu từng nhóm chức năng |

## Kiểm thử

```bash
make test-citizen        # kiểm thử đơn vị, chạy trong Docker
make e2e-citizen         # kiểm thử Playwright (Linux/WSL2: Docker, macOS: local; cần stack demo)
make citizen-api-test    # API của lõi cho Kênh người dân (SQL, ROLLBACK)
make test-sql            # mọi bài kiểm thử RLS, phân quyền của gói xã (ROLLBACK)
```

`make e2e-citizen` tạo hồ sơ và tải giấy tờ giả lập: chỉ chạy trên cơ sở dữ liệu thử. Biến tùy chọn: `E2E_BASE_URL`
(mặc định `http://localhost:3000`), `E2E_USERNAME`, `E2E_PASSWORD`; `E2E_SUPPLEMENT_CASE_ID`, `E2E_COMPLETED_CASE_ID`
là hồ sơ của cùng người dân đã được cán bộ xử lý thật, không đặt thì các kịch bản cần bước của cán bộ được bỏ qua.

Playwright chạy đầy đủ kịch bản nghiệp vụ trên Chromium desktop; các project khác chạy smoke test không tạo hồ sơ.
Mặc định Linux và WSL2 dùng Docker với `--network host`, macOS dùng Playwright local.
Khi chạy local (macOS hoặc chủ động đặt `E2E_MODE=local`), cài Node theo `core/ops/.nvmrc`, chạy `npm ci` và
`npx playwright install` trong `apps/citizen` trước khi chạy `make e2e-citizen`.
Xem `docs/CROSS_PLATFORM.md` cho các URL và chế độ mạng.

Giấy tờ HEIC/HEIF: nếu trình duyệt giải mã được, người dùng có thể xác nhận chuyển tại thiết bị sang JPEG (giữ bản gốc).
Nếu không giải mã được, xuất ảnh JPEG thủ công; máy chủ vẫn chỉ nhận PDF/JPG/PNG tối đa 5 MB.

## Giới hạn

Biểu mẫu, danh mục thủ tục, phiếu tiếp nhận và kết quả là dữ liệu mô phỏng, chưa phải mẫu được cơ quan có thẩm quyền
phê duyệt; kết quả chưa ký số. Trước khi phục vụ người dân thật cần: mẫu biểu chính thức, định danh được phê duyệt,
dịch vụ ký số, kiểm định bảo mật, chính sách lưu trữ dữ liệu.
