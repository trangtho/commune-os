<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0
-->

# Lõi dùng chung và gói nghiệp vụ

CommuneOS là **lõi mở headless dùng chung cho mọi tổ chức có nhiều đơn vị** (DX-OS Open-Core): định danh, cổng API,
dữ liệu cách ly theo đơn vị, quy trình BPMN, lưu trữ tệp, sổ ghi nhận và AI chạy cục bộ. Nghiệp vụ cụ thể nằm trong
**gói nghiệp vụ** chạy trên lõi:

- **Gói nghiệp vụ xã (ứng dụng minh họa chính)** ([modules/xa](../modules/xa/README.md)): một cửa cấp xã, gồm người
  dân, thủ tục, hồ sơ, cán bộ xử lý, cùng ba ứng dụng `apps/citizen`, `apps/commune`, `apps/admin`.
- **Gói doanh nghiệp** ([modules/doanh-nghiep](../modules/doanh-nghiep/README.md)): "Công ty A" duyệt đơn nghỉ
  phép trên cùng lõi, không sửa mã của lõi. Chạy `make example-enterprise`.
- **Gói giám sát thiết bị mô phỏng** ([modules/quan-ly-thiet-bi](../modules/quan-ly-thiet-bi/README.md)): MQTT,
  trạng thái số, cảnh báo vào quy trình của lõi, lịch sử nóng/ấm/lạnh. Gói chạy độc lập qua API (`make iot-sdk-test`);
  để dùng trang `/thiet-bi` trong ứng dụng của gói xã, đơn vị phải bật cả `xa` và `quan-ly-thiet-bi`
  (`make iot-portal-demo`). Không đổi điều kiện đăng nhập Kênh cán bộ xã. Monitoring là tiện ích vận hành tùy chọn,
  không phải gói nghiệp vụ. Xem [hướng dẫn vận hành](../core/ops/README.md).

Lõi cài và chạy được khi không có gói nghiệp vụ nào (`COMMUNEOS_MODULES=` rỗng); gói nào được nạp do biến
`COMMUNEOS_MODULES` quyết định, thêm gói vào lõi đang chạy chỉ cần sửa biến rồi `make up`. Mỗi đơn vị chỉ dùng
các gói được bật cho mình: xã A bật gói `xa`, Công ty A bật gói `doanh-nghiep`; quản trị hệ thống chọn gói khi tạo đơn
vị và bật, tắt ở bảng quản trị (Đơn vị → chi tiết đơn vị).

## Ánh xạ H-P-D-I

| Trụ cột | Lõi cung cấp (dùng chung) | Gói nghiệp vụ xã dùng | Ví dụ doanh nghiệp dùng |
| --- | --- | --- | --- |
| **H** (Con người) | Đăng nhập một lần (Keycloak); đơn vị, lãnh đạo, nhân viên, đổi mật khẩu tạm (dịch vụ `accounts`); vai trò trong token, gồm vai trò riêng do gói khai báo, lãnh đạo gán cho nhân viên | Cán bộ, lãnh đạo xã, công dân; hồ sơ cán bộ, giao việc, hai cấp duyệt ([QUAN_LY_NHAN_VIEN.md](QUAN_LY_NHAN_VIEN.md)) | Giám đốc (`leader`), nhân viên (`officer`), trưởng phòng (vai trò của gói `doanh-nghiep:truong-phong`) của Công ty A |
| **P** (Quy trình) | Flowable + dịch vụ điều phối: mọi loại đối tượng chạy theo sơ đồ BPMN, chặn gọi thẳng hàm đổi trạng thái ([core/orchestrator](../core/orchestrator/README.md)) | Quy trình xử lý hồ sơ `xu-ly-ho-so`; danh mục thủ tục theo xã, gói thủ tục (`modules/xa/packs/`) | Quy trình `duyet-nghi-phep` |
| **D** (Dữ liệu) | PostgreSQL + PostgREST, cách ly đơn vị bằng RLS; kho tệp S3 (SeaweedFS) và dịch vụ tệp; sổ ghi nhận hash-chain theo đơn vị (`public.ledger_record`); số liệu điều hành tính từ sổ ghi nhận và quy trình của mọi gói (`api.ops_summary`: mới, đã xong theo ngày, trạng thái, quá hạn, thời gian xử lý; quản trị so sánh các đơn vị) | Hồ sơ, giấy tờ, Trung tâm điều hành (`apps/commune` → Điều hành: biểu đồ theo ngày, hồ sơ đang ở bước nào, theo lĩnh vực, tỷ lệ phải bổ sung), sổ ghi nhận (`apps/admin` → Sổ ghi nhận) | Đơn nghỉ phép (schema `nghi_phep`), tệp đính kèm của đơn (giấy khám bệnh...), ghi sổ từng bước duyệt; đơn theo trạng thái và biểu đồ ngày nghỉ theo tháng trên số liệu điều hành của lõi |
| **I** (Trí tuệ) | AI chạy cục bộ (Ollama); `ai-gateway` che dữ liệu cá nhân, chỉ trích dẫn từ nguồn, gộp các nguồn tri thức; kho tri thức dùng chung (tài liệu của gói và của từng đơn vị), tìm kiếm lai toàn văn + ngữ nghĩa (RAG) ([core/ai](../core/ai/README.md)) | Nguồn tri thức riêng: thủ tục, câu hỏi thường gặp, hướng dẫn nghiệp vụ; trợ lý thủ tục cho người dân, trợ lý nghiệp vụ cho cán bộ | Quy chế nghỉ phép của gói, tài liệu riêng do giám đốc nạp; nhân viên hỏi trợ lý |

## Ranh giới trong mã nguồn

| Thư mục | Thuộc | Nội dung |
| --- | --- | --- |
| `core/` | Lõi | Mọi dịch vụ: `identity` (Keycloak), `gateway` (APISIX), `db`/`rest` (PostgreSQL, PostgREST), `workflow-engine`/`orchestrator` (Flowable, dịch vụ điều phối), `storage`/`files` (kho tệp), `accounts` (tài khoản), `ai`/`ai-gateway`/`ocr` (AI, nhận dạng chữ), `api-docs` |
| `core/db/init/` | Lõi | Đơn vị, hàm đọc token, quy trình, sổ ghi nhận và ký số mốc sổ, nhật ký tài khoản, danh sách gói, móc đầu yêu cầu, số liệu điều hành, thông báo, tác tử AI ([core/db](../core/db/README.md)) |
| `modules/xa/` | Gói xã | Công dân, thủ tục, hồ sơ (SQL, kiểm thử SQL), quy trình `xu-ly-ho-so`, dữ liệu mẫu, gói thủ tục, cấu hình Keycloak của Kênh người dân (`identity/realm.json`), đặc tả API riêng (`api-docs.yaml`), kiểm thử qua lõi (`tests/`) |
| `modules/doanh-nghiep/` | Gói doanh nghiệp | Đơn nghỉ phép (SQL), quy trình `duyet-nghi-phep`, kiểm thử |
| `apps/` | Ứng dụng | Kênh người dân, màn hình cán bộ (của gói xã); bảng quản trị (quản trị nền tảng: đơn vị, gói, sổ ghi nhận; danh mục thủ tục chỉ hiện khi cài gói xã). Chỉ gọi lõi qua cổng API |

Lõi không biết gói nào tồn tại; mọi thứ riêng của gói nằm trong khai báo `module.json` của gói, lõi chỉ đọc:

| Thành phần của lõi | Đọc mục | Gói xã khai báo |
| --- | --- | --- |
| `core/db/migrate.sh` | `db`, `knowledge`, `roles`, `publicRpc`, `workflows`, `stats`, `agents`, `catalogs`, `lake`, `tenantKind`, `tenantKinds`, `i18n` | 45 tệp SQL; hàm khách gọi được (`procedure_catalog`...); 4 biểu đồ trên Trung tâm điều hành; 2 tác tử AI |
| Dịch vụ điều phối | `workflows`, `jobs`, `agents` | Quy trình hồ sơ `/workflow/dossiers`; nhắc việc, rà soát lưu trữ; chạy tác tử định kỳ |
| Dịch vụ tệp | `attachments`, `files` | Giấy tờ hồ sơ, giấy tờ cán bộ, giấy tờ trong mã chuyển hồ sơ |
| Hồ dữ liệu (`core/lake`) | `lake` | Các bước của hồ sơ theo thủ tục, lĩnh vực (chép sang Parquet để phân tích lịch sử) |
| Dịch vụ tài khoản | `registration` | Công dân tự đăng ký (client `citizen-app`, vai trò `citizen`) |
| `identity-setup` (Keycloak) | `identity`, `roles` | Client, vai trò, thuộc tính của Kênh người dân |
| `ai-gateway` | `knowledgeProvider`, `registration` | Tri thức thủ tục, câu hỏi thường gặp, hướng dẫn nghiệp vụ |
| Trang tài liệu API | `api-docs.yaml` của gói | Đặc tả "CommuneOS – Gói xã" |
| Bảng quản trị | `catalogs`, `tenantKind`, `i18n` (qua `api.i18n_bundle`) | Thủ tục hành chính trên trang "Gói nghiệp vụ"; loại đơn vị "Xã, phường" khi tạo đơn vị; tên gói, danh mục, tác tử, tên thao tác trong sổ theo ngôn ngữ người dùng chọn |

- PostgREST gọi `public.rest_pre_request()` của lõi đầu mỗi yêu cầu: chặn khách gọi hàm không do gói nào khai báo
  (`publicRpc`), rồi gọi móc của các gói (gói xã đặt biến RLS của công dân, `public.register_request_hook`). Cổng API vì
  vậy chỉ cần một luật chung `/public/rpc/*`, không liệt kê tên hàm của gói nào.
- Realm Keycloak của lõi (`core/identity/realm/communeos-realm.json`) không có client, vai trò, thuộc tính của gói.
- `make test-architecture` kiểm tra SQL của lõi, mã của các dịch vụ lõi, cấu hình cổng, realm và đặc tả API của lõi không
  nhắc tới bảng, hàm, đường dẫn, client của gói xã.
- CI có job "Chỉ lõi, không có gói xã": dựng lõi không có gói nào (`COMMUNEOS_MODULES=`), chạy `make test-platform`;
  rồi cài thêm gói doanh nghiệp vào lõi đang chạy (`COMMUNEOS_MODULES=doanh-nghiep`), chạy lại `make test-platform` (kiểm
  tra thêm rằng không có bảng, API nào của gói xã) và `make example-enterprise`; cuối cùng sinh một gói mới bằng
  `make module-create`, cài vào lõi đang chạy và chạy bài kiểm thử của gói đó.

Gói nghiệp vụ chỉ được dựa vào phần lõi: bảng `tenants`, các hàm đọc token, `is_workflow_call`, `ledger_record`,
`register_request_hook`, `tenant_has_module`, `require_module`, `has_role`, dịch vụ tài khoản. Không đọc ghi bảng của gói
khác.

**Vai trò theo gói** (`core/db/init/11-vai-tro-goi.sql`): gói khai báo vai trò riêng trong `module.json` (mục `roles`);
`identity-setup` tạo vai trò `<gói>:<vai trò>` trong Keycloak; lãnh đạo đơn vị gán cho nhân viên
(`PUT /accounts/staff/{id}/roles`), chỉ vai trò của gói đơn vị đã bật. Gói kiểm tra bằng `public.has_role('<gói>:<vai trò>')`
trong RLS và hàm của mình. Ví dụ gói doanh nghiệp: bước "trưởng phòng duyệt" trước giám đốc.

**Gói theo đơn vị** (`core/db/init/08-goi-theo-don-vi.sql`): bảng `tenant_modules` ghi đơn vị nào bật gói nào. Gói tự
kiểm tra trong RLS (`public.tenant_has_module(tenant_id, '<gói>')`) và trong hàm (`public.require_module('<gói>')`), nên
đơn vị không bật gói thì API của gói trả rỗng hoặc 403. Ví dụ gói xã: đơn vị không bật gói xã không có thủ tục, hồ sơ,
không hiện trong danh sách đăng ký công dân, người của đơn vị không đăng nhập được màn hình cán bộ xã
(`apps/commune` hỏi `api.my_modules()`). Tắt gói không xóa dữ liệu; bật lại thì thấy lại.

## Thêm nghiệp vụ mới

Nhanh nhất: `make module-create NAME=<tên-gói> TITLE="Tên hiển thị"` sinh khung gói chạy được ngay (bảng có RLS theo
đơn vị, API tạo và xem, quy trình duyệt BPMN, tệp đính kèm, tài liệu tri thức cho trợ lý AI, sổ ghi nhận, `test.sh`
kiểm thử qua cổng API, `demo.sh` tạo đơn vị và tài khoản mẫu); thêm tên gói vào `COMMUNEOS_MODULES`, `make up`,
`make demo`, `sh modules/<tên-gói>/test.sh`. Sửa khung
theo nghiệp vụ, rồi `make module-validate NAME=<tên-gói>` kiểm tra `module.json` theo đúng quy tắc các dịch vụ lõi
áp dụng khi nạp gói: mục không có trong hợp đồng (gõ nhầm), tệp khai báo không có, hàm hoặc bảng ảo khai báo mà SQL
của gói không tạo, sơ đồ BPMN thiếu quy trình hoặc trạng thái kết thúc, tên trùng với gói khác. Công cụ:
`core/sdk/module-sdk.mjs` (`make test-sdk` kiểm thử chính công cụ này).

Các bước khi tự viết, theo mẫu [modules/doanh-nghiep](../modules/doanh-nghiep/README.md):

1. **Thư mục gói:** `modules/<tên-gói>/` gồm `module.json`, `db/`, `bpmn/`, bài kiểm thử.
2. **Dữ liệu (`db/*.sql`, chạy lại được):** bảng trong schema riêng, có cột đơn vị (`tenant_id` tham chiếu `tenants`);
   bật RLS lọc theo `public.current_tenant_code()`, gói đã bật (`public.tenant_has_module`) và vai trò (`public.has_role`);
   hàm ghi gọi `public.require_module('<gói>')`; API là bảng ảo `security_invoker`
   và hàm `SECURITY DEFINER` trong schema `api`; ghi sổ bằng `public.ledger_record`; cấp quyền cho vai trò
   `commune-app`; cuối tệp `NOTIFY pgrst, 'reload schema'`.
3. **Quy trình (`bpmn/*.bpmn20.xml`):** mỗi `userTask` có `id` trùng một trạng thái; nhánh đi tiếp theo biến `action`.
4. **Khai báo (`module.json`, xem đầy đủ ở [modules/xa/module.json](../modules/xa/module.json)):** `name`, `title`, `version`; `db` (tệp SQL theo thứ tự chạy); `workflows` (loại đối
   tượng, sơ đồ, bảng ảo, hàm đổi trạng thái, [các trường](../core/orchestrator/README.md#thêm-loại-đối-tượng-gói-nghiệp-vụ));
   `jobs` nếu cần việc định kỳ; `attachments` nếu đối tượng cần đính kèm tệp ([cách khai báo](../core/files/README.md));
   `roles` nếu gói cần vai trò riêng (`name`, `title`, `description`; dùng trong gói là `<gói>:<name>`);
   `knowledge` nếu có tài liệu nội bộ cho trợ lý AI (tệp Markdown, mỗi `## ...` là một mục; `audience` `staff` hoặc
   `public`); `knowledgeProvider` nếu gói có nguồn tri thức riêng ([core/ai](../core/ai/README.md#nguồn-tri-thức));
   `files` nếu gói cần đường dẫn tệp riêng; `publicRpc` cho hàm khách chưa đăng nhập được gọi; `stats` cho biểu đồ
   riêng trên Trung tâm điều hành (`rpc`, `title`, `unit`; hàm `api.<rpc>(p_days int)` trả `[{label, value}]`, chạy bằng
   quyền người gọi; số liệu chung đã có sẵn từ `workflows` và sổ ghi nhận, bước gửi ghi sổ hành động `submitted`); `agents`
   cho tác tử AI nghiệp vụ riêng (`name`, `title`, `description`, `detect`, `action`, `approver` là `leader` hoặc `staff`,
   `everyMinutes`; hàm `api.<detect>(p_tenant text)` trả `[{ref, title, reason, params}]`, hàm `api.<action>` là API sẵn có
   của gói, nhận `params` làm tham số có tên; [cơ chế](../core/db/init/14-tac-tu.sql)). Không khai báo gì thì đối tượng
   có quy trình của gói vẫn được tác tử "Theo dõi tiến độ" của lõi theo dõi; `tenantKind` nếu gói định nghĩa một loại
   đơn vị (`{ code, title }`, ví dụ "Xã, phường") và `tenantKinds` nếu gói dùng được cho loại khác (danh sách mã; không
   khai báo gì thì gói dùng cho mọi loại đơn vị); `catalogs` cho danh mục cấu hình trong bảng quản trị (`name`, `title`,
   `view`, `key`, `fields`, `save`, `tenantToggle`, hoặc `page` nếu gói có trang riêng; bảng quản trị tự dựng thẻ trên trang "Gói nghiệp vụ",
   trang danh mục, tab bật/tắt theo đơn vị; mẫu: danh mục "Loại đơn nghỉ phép" của gói doanh nghiệp,
   [cơ chế](../core/db/init/16-danh-muc.sql); khung do `make module-create` sinh có sẵn một danh mục mẫu, thêm
   `KIND="Tên loại"` thì có cả `tenantKind`); `registration` và
   `identity` nếu gói có người dùng bên ngoài tự đăng ký (như công dân của gói xã); `i18n` cho bản dịch
   (`{ "en": "i18n/en.json", "vi": "i18n/vi.json" }`, mỗi tệp là `{ "khóa": "văn bản" }`; tiếng Việt là chữ gốc trong
   `module.json`, khóa theo cấu trúc `module.json` như `title`, `catalogs.<tên>.fields.<cột>.label`,
   `agents.<tên>.title`, cộng khóa tự do `ledger.<thao tác>`, `status.<mã>`, `ui.<...>`; lõi nạp vào
   `core_messages` và phục vụ mọi ứng dụng qua `/public/rpc/i18n_bundle`, `make module-validate` báo khóa sai, khóa thiếu;
   [cơ chế](../core/db/init/18-ban-dia-hoa.sql); khung do `make module-create` sinh có sẵn `i18n/en.json`);
   `api-docs.yaml` cạnh `module.json` để trang tài liệu API hiện đường dẫn riêng của gói.
   Hàm đổi trạng thái phải kiểm tra `public.is_workflow_call()` để mọi bước đi qua sơ đồ.
5. **Cài gói:** `make module-validate NAME=<tên-gói>`, thêm tên gói vào `COMMUNEOS_MODULES` trong `.env`, chạy `make up`.
   Makefile không ghi cứng tên gói nào: mỗi gói đang cài thành một `--profile` cùng tên, và `modules/<tên-gói>/compose.yml`
   (nếu có) được nạp thêm. Gói cần dịch vụ riêng (ứng dụng, worker) khai báo trong tệp đó, đường dẫn `build` tính từ gốc
   kho mã; gói không có trong `COMMUNEOS_MODULES` thì dịch vụ không được dựng. `make heal` và GitOps dùng cùng cấu hình.
6. **Đơn vị, tài khoản:** quản trị hệ thống tạo đơn vị kèm lãnh đạo và chọn gói (`POST /accounts/tenants` với
   `"modules": ["<gói>"]`, hoặc bảng quản trị → Đơn vị → Thêm đơn vị); lãnh đạo tạo nhân viên (`POST /accounts/staff`).
   Dữ liệu mẫu: `modules/<tên-gói>/demo.sh` gọi `core/sdk/demo-tenant.sh` (tạo đơn vị, lãnh đạo, nhân viên, gán vai trò
   của gói qua API của lõi); `make demo` chạy `demo.sh` của mọi gói đang cài.
7. **Gọi qua cổng:** `/rest/...` cho dữ liệu, `/workflow/<loại>/<mã>/actions` cho từng bước. Giao diện (nếu cần) là ứng
   dụng mới trong `apps/` (hoặc trong thư mục gói, khai báo ở `compose.yml` của gói), chỉ gọi cổng API.

## Giới hạn hiện tại

- Vai trò của lõi cố định (`leader`, `officer`, `sys_admin`); gói thêm vai trò riêng qua mục `roles` (tên `<gói>:<vai trò>`)
  hoặc qua phần định danh `identity` (gói xã: `citizen`, `receptionist`, `supervisor`).
- Hồ sơ cán bộ, giao việc, hai cấp duyệt (`modules/xa/db/17-nhan-vien.sql`) còn thuộc gói xã vì gắn với hồ sơ (khóa
  ngoại tới hồ sơ, duyệt kết quả hồ sơ) và màn hình cán bộ xã gọi trực tiếp; gói khác tự làm phần tương ứng của mình.

## Vì sao bài toán minh họa là cấp xã

- Đề cho phép đội thi chọn bài toán minh họa. Chính quyền cấp xã là bài toán nhiều đơn vị khó: hàng nghìn xã trên
  cùng một lõi, dữ liệu xã này không lộ sang xã khác, dữ liệu cá nhân của người dân phải được bảo vệ, AI không được
  gửi dữ liệu ra ngoài. Lõi đáp ứng được bài toán này thì đáp ứng được tổ chức có yêu cầu nhẹ hơn.
- Lõi dùng lại được: ví dụ doanh nghiệp chạy trên cùng lõi, cùng cách cách ly đơn vị, cùng động cơ quy trình và sổ
  ghi nhận, chỉ thêm một thư mục gói nghiệp vụ.
