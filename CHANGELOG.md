<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0
-->

# Lịch sử thay đổi

Mọi thay đổi đáng chú ý của dự án được ghi tại đây.
Định dạng theo [Keep a Changelog](https://keepachangelog.com/vi/1.1.0/),
đánh số phiên bản theo [Semantic Versioning](https://semver.org/lang/vi/).

## [Chưa phát hành]

## [0.3.0] - 2026-12-06

Bản dự thi OLP'26 của nhóm ASET_1 (Học viện Kỹ thuật và Công nghệ an ninh). So với 0.2.0: dữ liệu địa giới hành
chính mới trong gói xã (34 tỉnh/thành, 3.321 xã/phường/đặc khu, đối chiếu địa chỉ cũ sang mới, mã bưu chính);
Trung tâm kiểm định (phân tích quy trình từ sổ ghi nhận, mô phỏng tải công việc, điều phối đề xuất của tác tử AI,
ưu tiên kiểm tra thiết bị IT/OT, minh chứng kiểm thử); biến thể quy trình BPMN/DMN theo thủ tục, hàng đợi sự kiện
giao dịch giữa các gói, danh mục thủ tục công khai JSON/CSV, Kênh người dân cài như ứng dụng (PWA), OCR có vùng chữ,
ký PDF PAdES và OpenBao ở mức thử nghiệm, cổng tài liệu cho nhà phát triển; chân trang ghi phiên bản, giấy phép,
mã nguồn và nhóm. Chi tiết từng thay đổi bên dưới.

### Thêm (chân trang, tên nhóm, 2026-12-06)

- Chân trang ở Kênh người dân (liên kết Hướng dẫn, Dữ liệu mở, Tra cứu địa giới, Liên hệ; phiên bản, giấy phép
  Apache-2.0, liên kết mã nguồn, tên nhóm, ghi nguồn dữ liệu địa giới CC BY 4.0, dòng "Bản thử nghiệm" khi chạy demo),
  một dòng ở màn hình cán bộ và bảng quản trị (song ngữ). Phiên bản lấy từ `package.json` của từng ứng dụng.
- Tên nhóm dự thi đổi thành ASET_1 trong README, README tiếng Anh và CHANGELOG.
- README: ảnh giao diện mới (tra cứu địa giới, chân trang, Trung tâm kiểm định, danh mục địa giới), điểm nổi bật và
  lệnh kiểm thử của các năng lực mới.

### Sửa (giao diện, 2026-12-06)

- Bảng quản trị: mục "Trung tâm kiểm định" trên thanh bên bị cắt chữ và mất biểu tượng; nay dùng tên ngắn, biểu tượng
  riêng, biểu tượng không bị co.
- Kênh người dân: trang Tra cứu địa giới có tiêu đề riêng thay cho tiêu đề chung "Dịch vụ công dân".
- Kênh người dân: bấm "Chọn để soạn địa chỉ" nay hiện thông báo, đánh dấu kết quả đã chọn, cuộn tới khung soạn địa chỉ
  và thêm nút "Sao chép địa chỉ".
- Kênh người dân: khách chưa đăng nhập không còn gọi API thông báo, hồ sơ mỗi 15 giây (hết lỗi 401 trong console).
- Kênh người dân: lời mời cài ứng dụng chuyển từ dải dưới đầu trang xuống thẻ ở chân trang, có nút "Cài đặt" khi trình
  duyệt hỗ trợ, nếu không thì hiện hướng dẫn.

### Thêm (dữ liệu mở địa giới hành chính)

- Dữ liệu địa giới tích hợp trong gói `xa`: danh mục 34 tỉnh/thành, 3.321 đơn vị cấp xã, 10.618 dòng đối chiếu và mã bưu chính (snapshot Địa Chỉ Việt dựng ngày 02/11/2026).
- API công khai qua hợp đồng module; tra cứu tiếng Việt có/không dấu, phân trang, đối chiếu một-nhiều và phiên bản dữ liệu theo SHA-256.
- Kênh người dân tra cứu và soạn địa chỉ; quản trị viên liên kết địa giới với tenant hiện có, không tự đổi quyền hoặc nơi tiếp nhận hồ sơ. Xem `modules/xa/dia-gioi/README.md`.

### Thêm (phân tích vận hành và kiểm định, 2026-12-05)

- Kiểm chứng sinh gói nghiệp vụ bằng Module SDK, đối chiếu SHA-256 của mã nguồn lõi trước/sau; chưa thay thế kiểm thử cài gói thực tế.
- Chấm điểm ưu tiên thiết bị IT/OT từ telemetry, ngưỡng, kết nối và sự cố; tác tử đề xuất, lãnh đạo duyệt và kiểm tra lại rủi ro.
- Phân tích quy trình từ sổ ghi nhận (Process Mining): số lượt chuyển tiếp, thời gian trung bình, P90 và sàng lọc đường đi BPMN.
- Rà soát đề xuất chồng lấn giữa các tác tử AI theo đơn vị và đối tượng, không tự động duyệt hoặc hủy.
- Mô phỏng tải công việc 7 ngày theo lịch sử lượt gửi và năng lực xử lý giả định.
- Quality Center tại `/kiem-dinh-he-thong`: giao diện song ngữ, mục điều hướng quản trị, phân tích vận hành và nhập báo cáo kiểm thử JSON.

### Bổ sung khả năng mở rộng (2026-12-05)

- Khai báo biến thể BPMN theo gói thủ tục và bảng quyết định DMN FIRST giới hạn; một mẫu đăng ký tạm vắng.
- Profile `signed-results`: bộ ký PDF PAdES thử nghiệm, phát hành từ màn hình lãnh đạo, xác minh qua CA demo; không có giá trị pháp lý.
- Pilot OpenBao KV v2/AppRole cho bí mật bộ ký, luân chuyển token có CAS và overlay riêng.
- Event Bus giao dịch PostgreSQL với retry, chống trùng, số liệu giám sát và ví dụ sự cố IT/OT gửi thông báo.
- OCR vùng chữ và benchmark tổng hợp tiếng Việt; Citizen PWA chỉ cache tài nguyên công khai.
- Danh mục thủ tục công khai JSON/CSV/JSON Schema; chưa cấp giấy phép dữ liệu thay cơ quan sở hữu.
- Developer Portal MkDocs và workflow kiểm thử bổ sung. Xem `docs/COMPETITIVE_FEATURES.md` để nghiệm thu.

## [0.2.0] - 2026-12-05

Bản dự thi OLP 2026 của nhóm ASET_1 (Học viện Kỹ thuật và Công nghệ an ninh). So với 0.1.0: lõi dùng
chung cho nhiều gói nghiệp vụ (xã, doanh nghiệp, giám sát thiết bị) và bộ công cụ viết gói; đủ bốn nguyên lý kỹ
thuật của đề: hồ dữ liệu Parquet (vòng đời dữ liệu), IT/OT với bản sao số, phả hệ và kiểm tra chất lượng trên báo
cáo tổng hợp, kiểm dịch mã độc bắt buộc cùng GitOps tự cập nhật và tự phục hồi; dịch vụ dịch thuật và bản địa hóa
của lõi, bảng quản trị song ngữ Việt - Anh; tác tử AI có người duyệt, OCR, ký số Ed25519 sổ ghi nhận, mã truy vết;
dựng và kiểm thử trên Linux, macOS, Windows, amd64 và arm64; sao lưu, khôi phục được kiểm thử tự động. Chi tiết
từng thay đổi bên dưới.

### Thêm (dịch thuật và bản địa hóa của lõi, 2026-12-05)

- Dịch vụ bản địa hóa dùng chung ở Tầng 1 (`core/db/init/18-ban-dia-hoa.sql`): ngôn ngữ hỗ trợ (`vi` mặc định, `en`),
  bản dịch theo gói, `api.i18n_bundle(p_lang)` gọi được khi chưa đăng nhập (`/public/rpc/i18n_bundle`); ngôn ngữ chưa
  hỗ trợ thì trả tiếng Việt.
- Hợp đồng gói thêm mục `i18n` trong `module.json` (`{ "en": "i18n/en.json" }`): `db-setup` tự nạp, gỡ gói thì xóa
  bản dịch; `make module-validate` báo khóa gõ sai, khóa còn thiếu; `make module-create` sinh sẵn `i18n/en.json`. Ba gói
  có sẵn (xã, doanh nghiệp, quản lý thiết bị) có bản dịch tiếng Anh đầy đủ, kể cả tên thao tác trong sổ ghi nhận.
- Bảng quản trị có nút chuyển Tiếng Việt / English (nhớ lựa chọn, mặc định tiếng Việt): toàn bộ giao diện được dịch;
  chữ của các gói (tên gói, loại đơn vị, danh mục, tác tử, tên thao tác trong sổ) lấy từ lõi, không ghi cứng trong ứng
  dụng; lỗi đăng nhập trả mã lỗi để giao diện dịch.
- Kiểm thử: `make test-platform` kiểm tra bản dịch lõi trả khớp tệp của từng gói; `make test-sdk`,
  `make test-architecture` kiểm tra hợp đồng `i18n`.
- README có mục "Điểm nổi bật" và "Giao diện" với ảnh chụp thật của ba ứng dụng (`docs/images/`), ghi tên nhóm dự thi
  (ASET_1, Học viện Kỹ thuật và Công nghệ an ninh); thêm README tiếng Anh `README.en.md`.

### Sửa (trợ năng, 2026-12-05)

- Nhãn ô nhập gắn với ô (`for`/`id`) ở trang đăng nhập của Màn hình cán bộ, trang đổi trạng thái hồ sơ và trang bảo mật
  của Kênh người dân: trình đọc màn hình đọc đúng tên ô, bấm vào nhãn thì con trỏ vào ô.

### Sửa (bảng quản trị báo "Không kết nối được API lõi", 2026-12-05)

- Khi chưa bật giám sát, trang Giám sát gửi 9 truy vấn tới máy `prometheus` không tồn tại mỗi 15 giây; mỗi lần tra tên
  treo vài giây, làm nghẽn DNS của máy chủ bảng quản trị nên các trang khác báo "Không kết nối được API lõi". Nay thử
  bằng một truy vấn, không có thì nhớ "chưa bật" trong 60 giây. Proxy API lõi ghi nguyên nhân lỗi kết nối vào log.

### Sửa và chuẩn hóa (đa nền tảng, 2026-12-02)

- Đồng nhất Node.js 22.22.3/Alpine 3.22 trong Dockerfile, Compose và công cụ kiểm thử; khai báo `engines` và `core/ops/.nvmrc`.
- Sửa bộ so khớp kiểm thử mã nguồn, thêm kiểm thử hồi quy; bật đọc TypeScript và liệt kê file test không phụ thuộc shell.
- Bổ sung CI build native Linux/macOS/Windows và kiểm tra ảnh/build Docker AMD64/ARM64; thêm `make check-images`, `make build-all`.
- Sao lưu/khôi phục kiểm tra SHA-256 bằng Python, tương thích bản sao lưu cũ, chặn thiếu tệp trước thao tác ghi đè.
- Playwright có ma trận Chromium, Firefox, WebKit, điện thoại, tablet và 4K; chỉ kịch bản desktop chính sửa dữ liệu demo.
- Bổ sung fallback CSS, thông báo clipboard và chuyển HEIC/HEIF sang JPEG tại thiết bị khi trình duyệt có bộ giải mã,
  không thay giới hạn dung lượng hoặc kiểm tra tệp ở máy chủ. Xem `docs/CROSS_PLATFORM.md`.

### Tài liệu (2026-12-01)

- README có phần "Hướng phát triển": HSM, OpenTelemetry, đa ngôn ngữ, Kanban, PWA, WebGIS, NGSI-LD, gói theo lĩnh vực.

### Thêm (GitOps kéo từ Git, 2026-12-01)

- Máy chủ tự cập nhật theo Git (`core/ops/gitops.sh`, `make gitops-install` cài systemd timer 5 phút một lần): theo tag
  phát hành mới nhất (`GITOPS_REF=v*`) hoặc một nhánh; sao lưu trước khi cập nhật, tự quay về phiên bản trước khi
  `make up` lỗi và không thử lại bản lỗi; báo lệch khi tệp do Git quản lý bị sửa tay trên máy chủ. Chỉ chạy khi
  `GITOPS_ENABLED=true` (máy phát triển không bị chuyển về tag). Kiểm thử `make gitops-test` trên repo Git giả lập, chạy
  trong CI.

### Thêm (hồ dữ liệu của lõi, 2026-12-01)

- Dịch vụ `lake` (`core/lake`, `core/db/init/17-ho-du-lieu.sql`): tự chép dữ liệu của ngày đã khép sổ sang Parquet
  trong kho S3 của lõi (bucket `communeos-lake`), phân vùng theo đơn vị, tập dữ liệu, ngày; mỗi tệp có SHA-256, lõi
  đối chiếu số dòng trước khi ghi nhận. Phân tích lịch sử qua `/lake` bằng DuckDB, theo quyền người gọi, kiểm lại
  SHA-256 trước khi đọc. Lõi có sẵn tập sổ ghi nhận; gói khai báo tập riêng ở mục `lake` của `module.json` (gói xã:
  các bước của hồ sơ). Trang Báo cáo của cán bộ có mục "Lịch sử dài hạn từ hồ dữ liệu"; trang Tình trạng của bảng
  quản trị theo dõi dịch vụ. `make lake-export` chép ngay; kiểm thử trong `make test-platform`.

### Sửa (cài một gói bất kỳ, không cần gói xã, 2026-12-02)

- `make up` lỗi khi `COMMUNEOS_MODULES` không có gói xã (ví dụ chỉ cài gói của mình): lệnh luôn dựng Kênh người dân và
  màn hình cán bộ xã, hai ứng dụng này cần gói xã. Nay Makefile không ghi cứng tên gói nào: dịch vụ chỉ của một gói
  khai báo `profiles: [<gói>]` (hai ứng dụng trên: profile `xa`) hoặc nằm trong `modules/<gói>/compose.yml`, và chỉ
  được dựng khi gói đó có trong `COMMUNEOS_MODULES`. `make heal`, GitOps dùng cùng cấu hình.
- `make demo` chỉ tạo dữ liệu mẫu của gói xã, lỗi khi không cài gói xã. Nay mỗi gói tự mang `modules/<gói>/demo.sh`,
  `make demo` chạy của các gói đang cài. `core/sdk/demo-tenant.sh` tạo đơn vị, lãnh đạo, nhân viên mẫu qua API của lõi
  cho gói bất kỳ; `make module-create` sinh sẵn `demo.sh` dùng công cụ này.

### Thay đổi (kiểm dịch mã độc, tự phục hồi, quản trị dữ liệu báo cáo, 2026-12-01)

- Kiểm dịch mã độc luôn bật: dịch vụ `antivirus` (ClamAV, ảnh `clamav/clamav-debian` chạy cả amd64 và arm64, có sẵn
  cơ sở dữ liệu mẫu virus) không còn là tùy chọn; dịch vụ tệp chờ ClamAV sẵn sàng, không quét được thì từ chối, phát
  hiện mã độc thì ghi nhật ký `malware_blocked`; `/files/health` báo trạng thái ClamAV. Kiểm thử tệp EICAR trong
  `make test`.
- Tự phục hồi: `make heal` dựng lại dịch vụ bị dừng hoặc mất, khởi động lại dịch vụ không đạt healthcheck; GitOps gọi
  mỗi lần đồng bộ (5 phút).
- Báo cáo tổng hợp (`api.ops_summary`) kèm khối `governance`: mốc căn cứ trên sổ ghi nhận (dòng, mã băm), phả hệ từng
  nhóm số liệu và kiểm tra chất lượng tự động (chuỗi băm, mốc ký số, nguồn gốc đối tượng, thời điểm, độ mới); hiển thị ở
  trang Báo cáo của cán bộ và trang tổng quan của bảng quản trị. Kiểm thử trong `make test-platform`.

### Thay đổi (giao diện gọn để trình diễn, bộ công cụ viết gói, 2026-12-01)

- Trang chủ Kênh người dân chỉ giữ việc chính (tìm thủ tục, nộp, theo dõi hồ sơ): bỏ thẻ trợ lý AI trùng với thanh
  điều hướng và nút nổi, bỏ link nhóm thủ tục (đã có ở Tài khoản của tôi); thủ tục gợi ý chỉ hiện khi chưa có hồ sơ.
- Trang "Tài khoản của tôi" (Kênh người dân) mỗi nhóm hiện 3 chức năng dùng nhiều nhất, các mục khác mở bằng "Xem
  thêm"; trang Tác tử AI (màn hình cán bộ) lọc theo tác tử kèm số lượng, mỗi lần 20 đề xuất; trang Giám sát hệ thống
  chỉ hiện ô IT/OT, máy Linux khi có số liệu; màn hình cán bộ hiện thanh cuộn.
- Bộ công cụ viết gói: khung gói có sẵn danh mục mẫu "Loại đề nghị" (`catalogs`); `make module-create ... KIND="Trường
  học"` cho gói định nghĩa loại đơn vị riêng.
- Gói quản lý thiết bị: broker MQTT chạy bằng người dùng `mosquitto` (uid 1883), không cần root.

### Thay đổi (định dạng mã, 2026-12-01)

- Định dạng mã thống nhất bằng Prettier (`.prettierrc.json`, `make format`, `make format-check`, CI kiểm tra); kiểm thử
  đọc mã nguồn so khớp không phụ thuộc định dạng (`core/tests/source-match.mjs`). Trình xử lý sự kiện nhiều câu lệnh
  trong template chuyển thành hàm.

### Thêm (tác tử AI, OCR, ký số sổ ghi nhận, mã truy vết, 2026-11-30)

- Tác tử AI có người duyệt, dùng chung cho mọi gói (`core/db/init/14-tac-tu.sql`): tác tử đọc dữ liệu và tạo đề xuất,
  cán bộ (hoặc lãnh đạo) duyệt thì lõi mới gọi hàm hành động bằng quyền của người duyệt, mọi quyết định ghi sổ ghi nhận.
  Lõi có sẵn tác tử "Theo dõi tiến độ" cho mọi loại đối tượng có quy trình (gói không phải khai báo); gói thêm tác tử
  riêng ở mục `agents` của `module.json` (gói xã: gợi ý phân công, nhắc hạn xử lý; gói doanh nghiệp: ưu tiên đơn nghỉ
  phép sắp đến ngày). Mô hình AI cục bộ viết lại lý do thành một câu ngắn; câu có con số lạ bị bỏ. Màn hình cán bộ có
  trang "Tác tử AI" để duyệt; bảng quản trị có trang quản trị, giám sát tác tử (bật, tắt, chạy ngay, tỷ lệ được duyệt).
- Thông báo trong ứng dụng dùng chung của lõi (`core/db/init/13-thong-bao.sql`): theo đơn vị, vai trò, người nhận;
  màn hình cán bộ hiện chung với thông báo của gói xã.
- Nhận dạng chữ (OCR) chạy trên máy chủ: dịch vụ `ocr` (Tesseract 5.5, tiếng Việt) trong mạng nội bộ, `POST /ai/ocr`
  qua cổng. Kênh người dân dùng mặc định để gợi ý điền biểu mẫu từ ảnh giấy tờ; dịch vụ OCR riêng vẫn cấu hình được.
- Ký số mốc sổ ghi nhận (`core/db/init/15-ky-so-so-ghi-nhan.sql`): dịch vụ điều phối ký đầu chuỗi của từng đơn vị bằng
  khóa Ed25519 trong volume `signing-keys` (ngoài cơ sở dữ liệu, có trong `make backup`); viết lại cả chuỗi sẽ bị phát
  hiện. `GET /workflow/ledger/signatures`, `POST /workflow/ledger/sign`; trang Sổ ghi nhận hiện kết quả kiểm.
- Mã truy vết: cổng APISIX gắn `X-Request-Id` cho mọi yêu cầu, ghi vào nhật ký truy cập; dịch vụ của lõi ghi kèm lỗi và
  trả trong thông báo lỗi 5xx.
- Kiểm thử: `make test` 61 kiểm tra (thêm tác tử, OCR, ký số), `make test-platform` kiểm tác tử, thông báo của lõi khi
  không có gói, kiểm thử đơn vị OCR.

### Thêm (loại đơn vị, danh mục cấu hình theo gói, 2026-11-30)

- Loại đơn vị: gói định nghĩa loại (`tenantKind`, gói xã: "Xã, phường", gói doanh nghiệp: "Doanh nghiệp") và loại dùng
  được gói (`tenantKinds`; không khai báo: mọi loại). Tạo đơn vị chọn loại trước, chỉ hiện gói hợp loại; cơ sở dữ liệu
  từ chối bật gói khác loại (`api.set_tenant_module`, `api.set_tenant_kind`). Đơn vị cũ nhận loại từ gói đang bật.
- Danh mục cấu hình theo gói (`core/db/init/16-danh-muc.sql`, mục `catalogs`): bảng quản trị có trang "Gói nghiệp vụ"
  (thẻ từng gói đã cài, thanh bên không dài thêm theo số gói), tự dựng trang danh mục (bảng, form thêm/sửa) và tab bật/tắt theo đơn vị; gói có trang riêng
  khai báo `page` (gói xã: Thủ tục hành chính). Gói doanh nghiệp thêm danh mục "Loại đơn nghỉ phép" (số ngày tối đa,
  có lương); đơn ghi loại phải là loại đơn vị đã bật, không quá số ngày tối đa.
- Bảng quản trị bỏ các mã nhỏ sau tiêu đề (mã gói, phiên bản, mã đơn vị, mã thủ tục).
- Thủ tục hành chính (gói xã) chỉ liệt kê, đếm các đơn vị dùng gói xã (không còn hiện doanh nghiệp).
- Trang Giám sát hệ thống khi chưa bật profile `monitoring`: hiện cách bật thay cho bảng số trống.

### Sửa lỗi (2026-11-30)

- Trang đăng nhập màn hình cán bộ không cuộn được khi nội dung cao hơn màn hình.
- Bảng Đơn vị của bảng quản trị bóp cột khi màn hình hẹp: chữ xuống từng dòng, nhãn trạng thái vỡ, nút thao tác bị cắt.
- Tải giấy tờ: chọn tệp ngay sau khi tệp trước vừa tải xong bị bỏ qua mà không báo (cũng là nguyên nhân kiểm thử giao
  diện thỉnh thoảng hỏng); component chỉ báo tải xong sau khi đã mở khóa.
- Trang quản trị tác tử gom theo nơi khai báo (có sẵn trong lõi, từng gói) và số đơn vị đang dùng gói.

### Sửa lỗi (AI dùng ít bộ nhớ hơn, 2026-11-30)

- Bước nạp sẵn mô hình không đặt độ dài ngữ cảnh nên Ollama nạp `qwen3:1.7b` với 4096 token, trong khi câu hỏi dùng
  2048: tốn bộ nhớ đệm và có thể nạp lại mô hình ở câu hỏi đầu tiên. Mọi lời gọi (chọn trích dẫn, tạo vector, nạp
  sẵn) dùng chung `AI_NUM_CTX` (mặc định 2048), Ollama đặt `OLLAMA_CONTEXT_LENGTH` khớp. Bộ nhớ của dịch vụ AI khi
  chạy `make test` giảm từ 3,8 GB xuống 3,2 GB.
- README: yêu cầu hệ thống theo số đo thực tế (CPU, RAM, ổ đĩa; thời gian trả lời của AI theo số nhân CPU).
- README viết lại gọn: sơ đồ kiến trúc, bảng gói nghiệp vụ, bảng lệnh kiểm thử, cấu hình và triển khai dạng bảng, mục
  lục tài liệu. Hướng dẫn reverse proxy khác chuyển sang `core/ops/README.md`; chi tiết Kênh người dân ở
  `apps/citizen/README.md`. `docs/CITIZEN_SETUP.md` cài bằng `make secrets` thay cho sửa `.env` bằng tay.

### Thay đổi (chuẩn bị phát hành, 2026-11-30)

- Bản phát hành chỉ đóng gói mã nguồn dạng `.tar.gz` (định dạng mở), bỏ tệp `.zip`.
- `DEPENDENCIES.md`: phiên bản thư viện lấy đúng theo `package-lock.json`; đã đối chiếu giấy phép toàn bộ gói npm bắc
  cầu; thêm bảng tương thích giấy phép (ClamAV, Grafana, Mosquitto, psycopg chạy hoặc nạp tách biệt).
- README: giới thiệu bộ công cụ viết gói, Trung tâm điều hành, gói quản lý thiết bị; bảng đối chiếu yêu cầu đề thi;
  `apps/citizen/README.md` viết lại bằng tiếng Việt theo hiện trạng.
- Bỏ ghi chú nội bộ (`docs/ghi-chu/`) và `docs/ui-references/` (mô tả ảnh không có trong kho); tài liệu Kênh người
  dân bỏ hướng dẫn cập nhật bằng tệp nén, vá.
- Sửa ngày ghi sai ở các mục lịch sử thay đổi ngày 27/11.

### Sửa lỗi (2026-11-30)

- `CITIZEN_SUPPORT_ENDPOINT`, `CITIZEN_SUPPORT_TOKEN` không được truyền vào container Kênh người dân nên không bật được
  hệ thống phiếu hỗ trợ bên ngoài; thêm vào `docker-compose.yml`, `.env.example`.

### Thêm (Giám sát hệ thống, IT/OT mô phỏng và vòng đời dữ liệu, 2026-11-29)

- Giám sát dịch vụ lõi bằng Prometheus, Grafana, Alertmanager và các exporter; trang Giám sát hệ thống trong bảng
  quản trị. Profile `monitoring` độc lập với các gói nghiệp vụ.
- Gói `quan-ly-thiet-bi`: MQTT, registry cảm biến mô phỏng, Digital Twin, ngưỡng và cảnh báo mất kết nối; quy trình
  xử lý sự cố BPMN, phân quyền theo đơn vị và sổ ghi nhận. Profile `iot` cung cấp runtime tùy chọn.
- Tổng hợp telemetry theo giờ; chuyển dữ liệu lịch sử sang Parquet trên SeaweedFS, kiểm tra SHA-256 và dữ liệu trước
  khi xóa bản nóng; retry, nhật ký chuyển tầng, truy vấn DuckDB có giới hạn và sao lưu nhất quán.
- Tích hợp bí mật vào `make secrets`, kiểm tra theo profile bằng `make check-env`; kiểm thử độc lập qua API và tích hợp
  Kênh cán bộ xã. Hướng dẫn: [vận hành](core/ops/README.md) và [gói thiết bị](modules/quan-ly-thiet-bi/README.md).

### Thêm (Trung tâm điều hành, không gian Dữ liệu số [D], 2026-11-28)

- Lõi tính số liệu điều hành cho mọi gói (`core/db/init/12-dieu-hanh.sql`, `POST /rest/rpc/ops_summary`): đối tượng mới
  và đã xong theo từng ngày (7–366 ngày, múi giờ trong `core_settings`), trạng thái hiện tại, số đang quá hạn, thời gian
  từ lúc gửi tới lúc xong của từng loại đối tượng có quy trình; quản trị hệ thống thấy so sánh các đơn vị (không thấy dữ
  liệu nghiệp vụ). Nguồn là sổ ghi nhận và bảng ảo các gói khai báo ở `workflows` (`migrate.sh` đồng bộ vào
  `core_workflows`), tính bằng quyền người gọi nên RLS vẫn áp dụng: lãnh đạo đơn vị chỉ thấy đơn vị mình.
- Gói khai báo biểu đồ riêng ở mục mới `stats` của `module.json` (`api.ops_widgets` liệt kê theo gói đơn vị đang dùng).
  Gói xã: hồ sơ theo lĩnh vực, thủ tục nhiều hồ sơ nhất, tỷ lệ phải bổ sung giấy tờ, hồ sơ quá hạn theo lĩnh vực
  (`modules/xa/db/38-thong-ke.sql`); gói doanh nghiệp: ngày nghỉ đã duyệt theo tháng. `make module-validate` kiểm tra
  mục `stats`.
- Màn hình cán bộ: trang "Báo cáo" thành "Trung tâm điều hành": chọn 7/30/90 ngày, thẻ số liệu (mới, đã xong, đang xử
  lý, quá hạn, thời gian xử lý trung bình), biểu đồ mới và đã xong theo ngày, hồ sơ đang ở bước nào và đã kết thúc (bấm
  vào mở danh sách hồ sơ đã lọc), biểu đồ của các gói; tự cập nhật trong vòng vài giây khi có thay đổi. Trước đây trang
  tải toàn bộ hồ sơ về trình duyệt để đếm, danh sách theo trạng thái, theo lĩnh vực hiển thị sai.
- Bảng quản trị, trang Tổng quan: hoạt động toàn hệ thống 30 ngày (biểu đồ theo ngày, đơn vị hoạt động nhiều nhất).
- Biểu đồ dùng chung (`packages/ui/TrendChart.vue`, `BarList.vue`, `ops-chart.ts`; SVG, không thêm thư viện), có bảng số
  liệu cho trình đọc màn hình; `packages/sync-shared.mjs` chép sang hai ứng dụng, `make test-architecture` kiểm tra các
  bản chép giống bản gốc. Kiểm thử: `make test-commune` (tính toán biểu đồ), `make test-platform`, `make test`,
  `make example-enterprise` (số liệu đúng đơn vị, khớp dữ liệu, không lộ sang đơn vị khác).

### Sửa lỗi (2026-11-28)

- Màn hình cán bộ không nhận cập nhật trực tiếp: plugin mở `EventSource('/api/live')` nhưng endpoint trả JSON nên trình
  duyệt hủy kết nối (lỗi trong console), chỉ còn tự tải lại mỗi 15–60 giây. Nay `/api/live` là luồng sự kiện thật:
  máy chủ của màn hình cán bộ hỏi lõi mỗi 5 giây dòng mới nhất của sổ ghi nhận và thông báo mới nhất (qua cổng API,
  bằng token của cán bộ, không nối thẳng cơ sở dữ liệu), có thay đổi thì báo trình duyệt tải lại dữ liệu đang xem;
  luồng tự đóng trước khi token hết hạn để phiên được làm mới.

### Thêm (bộ công cụ viết gói nghiệp vụ, 2026-11-28)

- `make module-create NAME=<tên-gói> [TITLE="..."]` (`core/sdk/module-sdk.mjs`): sinh khung gói chạy được ngay trên lõi:
  bảng trong schema riêng có RLS theo đơn vị, API tạo và xem, quy trình duyệt BPMN qua `/workflow/<gói>`, tệp đính kèm
  qua `/files/<gói>`, tài liệu tri thức cho trợ lý AI, sổ ghi nhận, `test.sh` kiểm thử qua cổng API. Không ghi đè gói
  đã có, từ chối tên không hợp lệ hoặc dành cho lõi.
- `make module-validate [NAME=<tên-gói>]`: kiểm tra `module.json` theo đúng quy tắc các dịch vụ lõi áp dụng khi nạp gói
  (db-setup, identity-setup, orchestrator, files, accounts, ai-gateway): mục không có trong hợp đồng, tệp khai báo không
  có, hàm hoặc bảng ảo khai báo mà SQL của gói không tạo, sơ đồ BPMN thiếu quy trình hoặc trạng thái kết thúc, tệp SQL
  thiếu SPDX, tên trùng giữa các gói (loại đối tượng, loại đính kèm, hàm công khai, đường dẫn tệp, client đăng ký).
- `make test-sdk`: kiểm thử bộ công cụ (gói có sẵn qua kiểm tra, khung mới qua kiểm tra, 21 kiểu khai báo sai bị bắt).
  CI chạy `make test-sdk`, `module-validate`; job "Chỉ lõi" sinh một gói mới, cài vào lõi đang chạy và chạy `test.sh`
  của gói đó.

### Thay đổi (cài trên máy chủ: HTTPS, Keycloak chạy thật, bí mật, 2026-11-28)

- Keycloak chạy chế độ chạy thật (`start` thay `start-dev`), nhận địa chỉ công khai qua proxy (`KC_PROXY_HEADERS`).
  `KEYCLOAK_PUBLIC_URL` để trống thì suy ra từ `COMMUNEOS_DOMAIN` (mới; localhost, IP mạng nội bộ hoặc tên miền).
- Proxy HTTPS tùy chọn (Caddy, `COMPOSE_PROFILES=https`, `core/ops/Caddyfile`): mỗi thành phần một cổng HTTPS trên cùng
  địa chỉ (443 Kênh người dân, 8443 cán bộ, 8444 quản trị, 8445 API, 8446 Keycloak); tên miền công khai tự xin chứng chỉ
  Let's Encrypt, địa chỉ IP hay tên nội bộ dùng CA nội bộ (`make https-ca` lấy chứng chỉ gốc cài vào máy cán bộ).
- `make secrets`: tạo `.env` và sinh ngẫu nhiên mọi mật khẩu, khóa bí mật còn để giá trị mẫu; máy đã cài thì giữ các
  bí mật chỉ dùng lúc khởi tạo; bật HTTPS thì tự đặt `KEYCLOAK_PUBLIC_URL` và `*_PORTAL_PUBLIC_ORIGIN` theo cổng của
  proxy. `make check-env` (`core/ops/check-env.sh`) từ chối bí mật mẫu khi máy chủ mở cho máy khác, kiểm tra địa chỉ
  công khai khi bật HTTPS.
- `PORTAL_BIND_ADDRESS` áp cho cả cổng API (9080) và Keycloak (8080); trước đây hai cổng này mở trên mọi địa chỉ.
  Bỏ biến `PUBLIC_URL` không dùng.
- Trang tài liệu API gửi lời gọi `/rest` về đúng địa chỉ đang mở; bảng quản trị suy ra địa chỉ màn hình cán bộ, Keycloak
  theo cấu hình. Hướng dẫn cài, chứng chỉ, đổi bí mật, cập nhật: `core/ops/README.md`.
- CI: tạo `.env` bằng `make secrets`; job "Chỉ lõi" cài như máy chủ (bật HTTPS) và kiểm tra truy cập, đăng nhập bảng
  quản trị qua HTTPS (cookie `Secure`, chặn Origin lạ).

### Sửa lỗi (2026-11-28)

- Kênh người dân, Hồ sơ cá nhân: lựa chọn "Gợi ý thủ tục dành cho bạn" đang sửa dở bị mất khi cập nhật trực tiếp tải lại
  dữ liệu ở nền, hoặc khi bấm trước lúc trang tải xong; nay giữ lựa chọn chưa lưu và chỉ bật ô nhập khi trang sẵn sàng.

### Thay đổi (lõi không còn mã, cấu hình nào của gói xã, 2026-11-27)

- Dịch vụ tệp: đường dẫn giấy tờ hồ sơ, giấy tờ cán bộ, giấy tờ trong mã chuyển hồ sơ chuyển thành khai báo `files`
  trong `modules/xa/module.json` (đường dẫn, tham số, hàm ghi, hàm đọc); mã dịch vụ chỉ còn bộ thực thi chung.
  Đường dẫn và hành vi giữ nguyên.
- Hàm công khai cho khách: gói khai báo `publicRpc`; lõi ghi `core_public_rpc` và `rest_pre_request` chặn khách gọi hàm
  khác ngay ở cơ sở dữ liệu (404). Cổng API dùng một luật chung `/public/rpc/*` thay cho danh sách tên hàm của gói xã.
- Người dùng bên ngoài tự đăng ký, tự đổi mật khẩu, hỏi trợ lý AI theo khai báo `registration` của gói (client, vai trò,
  hàm tạo/hủy hồ sơ, thuộc tính, claim); dịch vụ tài khoản và `ai-gateway` không còn viết sẵn "công dân".
- Realm Keycloak của lõi bỏ client `citizen-app`, vai trò `citizen`, thuộc tính công dân; chúng chuyển sang
  `modules/xa/identity/realm.json` (khai báo `identity`), `identity-setup` nạp khi gói được bật.
- Tài liệu API: đặc tả lõi chỉ còn đường dẫn của lõi; đường dẫn riêng của gói xã sang `modules/xa/api-docs.yaml`, trang
  `/docs/` tự hiện đặc tả của các gói đang bật.
- Kiểm thử của gói xã (`tenant-isolation.sh`, `portal-smoke.mjs`) chuyển sang `modules/xa/tests/`.
- Bảng quản trị: menu, trang tổng quan theo gói đã cài (danh mục thủ tục chỉ hiện khi có gói xã); "Kiểm tra hồ sơ đã ký"
  thành "Sổ ghi nhận" (ghi cả đơn, tệp đính kèm của mọi gói); kiểm tra sức khỏe bằng hàm công khai của lõi.
- Sao lưu, khôi phục: không liệt kê tên dịch vụ; thư mục tệp riêng của ứng dụng theo quy ước volume `/app/storage`
  (bản sao lưu cũ `citizen-uploads.tgz` vẫn khôi phục được).
- Thông báo của dịch vụ tài khoản, trợ lý AI gọi "đơn vị" thay cho "xã".
- `make test-architecture` thêm bài: mã các dịch vụ lõi, cấu hình cổng, realm, đặc tả API của lõi không nhắc tới gói xã.
- CI job "Chỉ lõi" dựng thêm bảng quản trị và kiểm tra: bảng quản trị chạy được, hàm công khai của gói xã trả 404, trang
  tài liệu không có đặc tả gói nào.
- Sổ ghi nhận: cột mã đối tượng `dossier_id` đổi thành `ref_id` (bảng `ledger_entries`, `GET /rest/ledger`); bản cài cũ
  tự đổi tên cột khi `make up`, công thức băm không đổi nên chuỗi cũ vẫn kiểm tra đúng.
- Vai trò `receptionist`, `supervisor` chuyển từ realm của lõi sang `modules/xa/identity/realm.json`; vai trò của lõi chỉ
  còn `sys_admin`, `leader`, `officer`. `require_staff()` nhận mọi người của đơn vị đang hoạt động (theo `tenant_id`), không
  liệt kê vai trò của gói; dịch vụ tài khoản chỉ tác động lên tài khoản có vai trò `officer`.
- Hợp đồng nguồn tri thức của AI: `procedureId` / `p_procedure_id` đổi thành `refId` / `p_ref_id` (mã đối tượng người
  hỏi đang xem); kết quả của kho tri thức lõi bỏ cột `procedure_id`. Giá trị mặc định `p_audience` của lõi là `public`;
  câu lệnh cho mô hình chọn trích dẫn không còn nói "thủ tục hành chính".
- `core/rest/README.md` chỉ còn API của lõi; API dữ liệu của gói xã chuyển sang `modules/xa/README.md`. Tài liệu của
  `core/` (tài khoản, định danh, AI, điều phối) gọi "đơn vị" thay cho "xã" khi nói về hành vi của lõi.
- `make test-architecture`: SQL của lõi không có cột, tham số, vai trò mang khái niệm của gói xã (`dossier`, `citizen`,
  `procedure`, `receptionist`, `supervisor`) và không nhắc "xã"; realm của lõi chỉ có ba vai trò của lõi.
- Lõi không còn lấy gói xã làm mặc định: các dịch vụ lõi, `migrate.sh`, trang tài liệu API coi `COMMUNEOS_MODULES` chưa
  đặt là không có gói nào. Đặt `COMMUNEOS_MODULES=` (rỗng) trong `.env` thì chỉ chạy lõi (docker compose dùng
  `${COMMUNEOS_MODULES-...}`, không thay giá trị rỗng bằng gói mẫu); thêm gói sau rồi `make up`. `make test-platform` chạy
  được khi không có gói nào. Keycloak của lõi không còn nhận `CITIZEN_KEYCLOAK_SECRET` (chỉ `identity-setup` cần, cho
  phần định danh của gói xã).
- CI job "Chỉ lõi": dựng lõi không có gói nào và kiểm thử, rồi cài thêm gói doanh nghiệp vào lõi đang chạy và kiểm thử lại.
- Đặc tả API của lõi dùng ví dụ trung lập (Công ty A) thay cho ví dụ của gói xã; sửa `matched` (`text`, `vector`, `both`)
  và `status` của quy trình (trạng thái do gói khai báo) cho đúng với mã.

### Sửa lỗi (2026-11-27)

- Đặc tả API còn hướng dẫn lấy token bằng mật khẩu `12345`.

### Thêm (vai trò theo gói nghiệp vụ, 2026-11-27)

- Gói khai báo vai trò riêng trong `module.json` (mục `roles`); `identity-setup` tạo vai trò `<gói>:<vai trò>` trong
  Keycloak; `core/db/init/11-vai-tro-goi.sql` ghi danh sách, `GET /rest/module_roles` cho biết vai trò gán được.
- Dịch vụ tài khoản: `PUT /accounts/staff/{id}/roles`, lãnh đạo gán vai trò của gói cho cán bộ xử lý, chỉ vai trò của
  gói đơn vị đã bật, không đụng vai trò của lõi; ghi nhật ký `set_roles`. Danh sách cán bộ trả thêm `moduleRoles`.
- Gói doanh nghiệp: vai trò `doanh-nghiep:truong-phong`; duyệt đơn nghỉ phép hai bước (trưởng phòng rồi giám đốc) theo
  sơ đồ BPMN, trưởng phòng xem được đơn của đơn vị; kiểm thử thêm 2 mục.

### Thêm (trợ lý AI dùng chung cho mọi gói, 2026-11-27)

- Kho tri thức dùng chung của lõi (`core/db/init/10-tri-thuc.sql`): gói mang tài liệu Markdown (mục `knowledge` của
  `module.json`, nạp khi cài gói, mỗi `## ...` là một đoạn); lãnh đạo đơn vị nạp, gỡ tài liệu riêng
  (`knowledge_add`, `knowledge_remove`); `GET /rest/knowledge_documents`. Tìm kiếm lai, tạo vector chỉ `ai-gateway` gọi.
- `ai-gateway` tìm song song trên mọi nguồn tri thức (kho của lõi và `knowledgeProvider` của các gói đang bật), gộp
  theo điểm; không còn gọi cứng hàm của gói xã. Phạm vi: chỉ gói đơn vị người hỏi đã bật; tài liệu nội bộ chỉ cho người
  của đơn vị. `GET /ai/status` báo chỉ mục của từng nguồn.
- Gói doanh nghiệp mang quy chế nghỉ phép mẫu; nhân viên Công ty A hỏi trợ lý thì được trích đúng quy chế.

### Sửa lỗi (2026-11-27)

- Trợ lý AI trích 36 thủ tục mô phỏng của `make demo` (nội dung "chưa xác minh" giống nhau lấn kết quả tìm kiếm, 2 bài
  kiểm thử AI lỗi): thủ tục có cột mới `ai_indexed`; danh mục mô phỏng đặt `false`, không vào kho tri thức.
- Đơn vị không bật gói xã vẫn nhận câu hỏi thường gặp, hướng dẫn nghiệp vụ của gói xã qua trợ lý.

### Thêm (tệp đính kèm dùng chung cho mọi gói, 2026-11-27)

- Dịch vụ tệp của lõi đính kèm được tệp cho đối tượng của bất kỳ gói nào: gói khai báo `attachments` trong
  `module.json` (loại đối tượng, bảng ảo, trạng thái còn nhận tệp); `POST`, `GET /files/<loại>/<mã>/attachments`,
  `GET /files/attachments/<id>`. Quyền xem lấy từ bảng ảo của gói bằng token người dùng (RLS của gói); đơn vị phải bật
  gói; kiểm tra định dạng, mã độc, mã băm như giấy tờ hồ sơ.
- `core/db/init/09-tep-dinh-kem.sql`: bảng `core_attachments`, hàm `attachment_register`, `attachment_list`,
  `attachment_object` (chỉ dịch vụ tệp gọi); mỗi tệp ghi một dòng vào sổ ghi nhận của đơn vị.
- Gói doanh nghiệp: đính kèm giấy tờ vào đơn nghỉ phép đang chờ duyệt; kiểm thử thêm 3 mục.

### Thêm (gói nghiệp vụ theo từng đơn vị, 2026-11-27)

- Mỗi đơn vị chỉ dùng các gói được bật cho mình (`core/db/init/08-goi-theo-don-vi.sql`): bảng `tenant_modules`,
  `GET /rest/tenant_modules`, `POST /rest/rpc/set_tenant_module` (chỉ quản trị hệ thống, chỉ gói đang được cài; tắt không
  xóa dữ liệu), `POST /rest/rpc/my_modules`; gói kiểm tra bằng `tenant_has_module()`, `require_module()`.
- Tạo đơn vị chọn gói: `POST /accounts/tenants` nhận `modules` (ví dụ `["xa"]`); lỗi thì hủy đơn vị vừa tạo.
- Gói xã chỉ phục vụ đơn vị bật gói xã: thủ tục, nộp hồ sơ, hồ sơ của cán bộ, danh sách xã khi công dân đăng ký;
  không mở được thủ tục cho đơn vị không dùng gói xã. Màn hình cán bộ từ chối đăng nhập của đơn vị không dùng gói xã.
  Gói doanh nghiệp cũng kiểm tra như vậy. Nâng cấp bản cài cũ: tự bật gói cho các đơn vị đang có dữ liệu của gói (một lần).
- Bảng quản trị: "Danh sách xã" thành "Đơn vị"; chọn gói khi thêm đơn vị; cột gói nghiệp vụ; bật, tắt gói ở trang chi
  tiết; thủ tục, số hồ sơ chỉ hiện với đơn vị dùng gói xã.
- `make demo` bật gói xã cho 2 xã mẫu; kiểm thử lõi và gói doanh nghiệp thêm các mục gói theo đơn vị.

### Sửa lỗi (2026-11-27)

- Trang đăng ký công dân liệt kê cả đơn vị không phải xã (ví dụ "Công ty A").
- Trang đăng ký công dân không cuộn được trên màn hình rộng (từ 1280px): `layouts/blank.vue` đặt khung cố định
  (`citizen-app-shell`, `overflow: clip`) và vùng cuộn trên cùng một thẻ nên `clip` đè `overflow-y-auto`; nay tách khung
  ngoài và vùng cuộn như layout mặc định.

### Thay đổi (tách lõi khỏi gói nghiệp vụ, 2026-11-27)

- Lõi không còn chứa nghiệp vụ nào: `core/db/init/` chỉ còn đơn vị, hàm đọc token, quy trình, sổ ghi nhận, nhật ký tài
  khoản, danh sách gói. Bảng, API, dữ liệu mẫu, kiểm thử SQL, quy trình hồ sơ, gói thủ tục của xã chuyển sang
  `modules/xa/`; ví dụ doanh nghiệp chuyển từ `examples/` sang `modules/doanh-nghiep/`.
- Gói nghiệp vụ khai báo trong `modules/<gói>/module.json`: tệp SQL theo thứ tự chạy, loại đối tượng có quy trình
  (thay `workflow.json`), việc định kỳ. `COMMUNEOS_MODULES` (mặc định `xa,doanh-nghiep`) chọn gói được nạp; `db-setup`
  chạy `core/db/migrate.sh` (lõi, rồi từng gói, ghi vào `core_modules`); `GET /rest/modules`,
  `/public/rpc/public_platform` cho biết gói đã cài.
- Dịch vụ điều phối không còn loại "hồ sơ" và việc định kỳ của Kênh người dân viết sẵn: tất cả lấy từ gói đang bật.
- `rest_pre_request` của lõi gọi các móc do gói ghi danh (`register_request_hook`); gói xã đặt biến RLS của công dân
  trong móc của mình. Vai trò khách `web_anon` tạo ở lõi. Cổng API kiểm tra sức khỏe bằng `public_platform`.
- Thông báo lỗi của hàm đơn vị, `require_staff`, `require_leader` gọi là "đơn vị" thay cho "xã".
- `make test-platform` (`core/tests/platform.sh`): kiểm thử lõi không phụ thuộc gói. CI thêm job "Chỉ lõi, không có gói
  xã" (`COMMUNEOS_MODULES=doanh-nghiep`); `make test-architecture` kiểm tra SQL của lõi không dùng bảng, hàm của gói xã.
- Bỏ `core/db/init/01-tao-database-keycloak.sql` (không dùng; `db-setup` tự tạo cơ sở dữ liệu Keycloak).

### Thêm (lõi dùng chung cho nhiều gói nghiệp vụ, ví dụ doanh nghiệp, 2026-11-27)

- Ví dụ doanh nghiệp chạy trên cùng lõi ([modules/doanh-nghiep](modules/doanh-nghiep/README.md), trước đây ở `examples/doanh-nghiep`): đơn vị
  "Công ty A", giám đốc, nhân viên tạo qua API tài khoản của lõi; quy trình BPMN duyệt đơn nghỉ phép; dữ liệu trong
  schema riêng, cách ly đơn vị bằng RLS; ghi sổ ghi nhận. `make example-enterprise` nạp gói và kiểm thử 8 mục qua cổng
  API; CI chạy bài này.
- Dịch vụ điều phối quy trình không còn gắn cứng với hồ sơ: mỗi loại đối tượng khai báo sơ đồ BPMN, bảng ảo, hàm đổi
  trạng thái (`workflow.json` trong thư mục gói, biến `MODULES_DIR`); API `/workflow/<loại>/<mã>/actions`. Hồ sơ thủ
  tục (`/workflow/dossiers/...`) giữ nguyên cách gọi. Trang tài liệu API mô tả và gọi thử được đường dẫn mới.
- Sổ ghi nhận: hàm dùng chung `public.ledger_record` cho mọi gói nghiệp vụ; cách ghi sổ hồ sơ và công thức băm không
  đổi, chuỗi cũ vẫn hợp lệ.
- `docs/LOI_DUNG_CHUNG.md`: ánh xạ H-P-D-I, ranh giới giữa lõi dùng chung và gói nghiệp vụ xã, các bước thêm nghiệp
  vụ mới, giới hạn hiện tại. README giới thiệu CommuneOS là lõi dùng chung, một cửa cấp xã là ứng dụng minh họa.

### Thay đổi (chuẩn hóa kiến trúc portal, 2026-11-26)

- Màn hình cán bộ gọi API lõi/Workflow qua APISIX thay cho truy vấn PostgreSQL trực tiếp; gỡ `pg` và `@types/pg` khỏi ứng dụng cán bộ.
- Bảng quản trị và màn hình cán bộ dùng cookie HttpOnly mã hóa, làm mới phiên qua Keycloak; API quản trị đi qua BFF. Sửa lỗi mất phiên và HTTP 503 khi tải lại màn hình cán bộ.
- Đồng bộ background, biến CSS dùng chung; cải thiện responsive của màn hình cán bộ. Chuẩn hóa healthcheck, Docker build bằng `npm ci` và kiểm thử kiến trúc.
- Đồng bộ secret của client `accounts-service` khi khởi tạo Keycloak; bổ sung migration kiểm tra trạng thái hồ sơ khi chuyển Workflow.
- Demo HTTP chỉ nới cookie khi bật `PORTAL_ALLOW_LOCAL_HTTP` cho loopback/IP nội bộ RFC1918; giữ `Secure` trên HTTPS và địa chỉ công cộng. Mặc định cổng portal chỉ bind loopback, có thể chọn IP LAN bằng `PORTAL_BIND_ADDRESS`.
- Hỗ trợ reverse proxy HTTPS bằng Origin công khai riêng của từng portal; kiểm tra chống yêu cầu ghi khác nguồn không tin header chuyển tiếp từ client.

### Thay đổi (dựng ổn định từ mã nguồn, CI kiểm thử toàn bộ, 2026-11-24)

- Healthcheck cho Keycloak (`/health/ready`), cổng API (gọi một API công khai tới PostgREST, PostgreSQL), Flowable,
  SeaweedFS, các dịch vụ Node của lõi, Ollama, trang tài liệu API và ba ứng dụng. Dịch vụ phụ thuộc chờ phía trước
  sẵn sàng (`condition: service_healthy`), không còn cảnh ứng dụng chạy trước khi Keycloak hay cổng sẵn sàng.
- `make up` chờ tới khi mọi dịch vụ sẵn sàng và báo dịch vụ nào lỗi (`core/tests/wait-ready.sh`); thêm `make ready`.
- CI dựng toàn bộ từ mã nguồn như `make up` (trừ mô hình AI), gồm build ba ứng dụng Nuxt, rồi chạy `make demo`,
  `make test`, `make test-sql` (mọi bài SQL), `make test-citizen` và `make e2e-citizen` (Playwright); lưu ảnh chụp,
  trace khi lỗi.
- `make e2e-citizen`: chạy kiểm thử giao diện trong ảnh Playwright chính thức, không cần cài trình duyệt.
  Sửa các bài e2e đã lỗi thời theo giao diện hiện tại; bài trợ lý AI tự bỏ qua khi chưa có mô hình.

### Sửa lỗi (2026-11-24)

- Cổng API trả 502 sau khi một dịch vụ khởi động lại (Docker cấp IP mới, APISIX giữ IP cũ theo TTL của DNS): chỉ giữ
  kết quả phân giải 5 giây (`dns_resolver_valid`).
- Kênh người dân: trang chi tiết nhóm hồ sơ (`/lien-thong/{id}`) và chi tiết yêu cầu hỗ trợ (`/yeu-cau-ho-tro/{id}`)
  không bao giờ hiện, luôn hiện trang danh sách (trang danh sách là route cha không có `<NuxtPage>`); chuyển trang danh
  sách thành `index.vue`.
- Kênh người dân: trang Hồ sơ cá nhân lỗi 500 với công dân chưa có số điện thoại hoặc địa chỉ (như công dân tự đăng
  ký bằng email).
- Kênh người dân: trang "Tìm thủ tục qua câu hỏi" (`/goi-y-thu-tuc`) chỉ dùng dữ liệu công khai nhưng bắt đăng nhập.
- Kênh người dân, màn hình cán bộ: đường dẫn `/api/...` không có trả về trang đăng nhập (200) thay vì 404.

### Thay đổi (khởi tạo tài khoản theo vai trò, tách dữ liệu mẫu, 2026-11-24)

- Cài mới không còn tài khoản mẫu: tệp realm chỉ còn tài khoản dịch vụ. Người cài đặt tài khoản quản trị hệ thống
  trong `.env` (`COMMUNEOS_ADMIN_USERNAME`, `COMMUNEOS_ADMIN_PASSWORD`); `make check-env` từ chối mật khẩu trống, mật
  khẩu mẫu hoặc dưới 10 ký tự (`core/identity/check-admin-env.sh`); `identity-setup` tạo tài khoản này và đồng bộ mật
  khẩu theo `.env` mỗi lần `make up`. Chính sách mật khẩu của realm: tối thiểu 8 ký tự, có chữ và số.
- Quản trị hệ thống tạo xã kèm tài khoản lãnh đạo xã trong một lần (`POST /accounts/tenants`, form "Thêm xã" của bảng
  quản trị), mật khẩu tạm hiện một lần; tạo tài khoản lỗi thì xã vừa tạo bị hủy (`api.remove_new_tenant`). Trang chi
  tiết xã có tab "Tài khoản quản lý": cấp lại mật khẩu tạm, khóa / mở, thêm lãnh đạo
  (`/accounts/tenants/{code}/leaders`). Lãnh đạo mới phải đổi mật khẩu tạm khi đăng nhập lần đầu, như cán bộ.
- Người dân tự đăng ký ở Kênh người dân (`/dang-ky`): họ tên, tên đăng nhập, email hoặc số điện thoại, xã cư trú đang
  hoạt động, mật khẩu, đồng ý xử lý dữ liệu cá nhân theo Nghị định 13/2023/NĐ-CP. Lõi tạo hồ sơ công dân
  (`api.system_register_citizen`, ghi `citizens.privacy_consent_at` và nhật ký sử dụng dữ liệu) và tài khoản Keycloak
  vai trò `citizen` gắn `citizen_id`; route công khai `/public/accounts/register` có giới hạn số lần gọi
  (`core/db/init/35-account-onboarding.sql`).
- Tách dữ liệu mẫu: `core/db/seed/seed.sql` chỉ còn danh mục thủ tục; `make demo` (`core/demo`) tạo 2 xã mẫu, lãnh
  đạo, cán bộ, công dân qua chính các API trên rồi nạp hồ sơ mẫu; chạy lại được, mật khẩu chung `DEMO_PASSWORD`
  (mặc định `Demo@2026!`). Bản cài cũ còn tài khoản mẫu mật khẩu `12345` được đặt lại về `DEMO_PASSWORD`.
- `make test` và các bài `make *-test` chạy `make demo` trước; bài kiểm thử SQL đọc mã xã, công dân mẫu theo mã xã và
  tên đăng nhập thay cho mã cố định. `make test` thêm kiểm tra tạo xã kèm lãnh đạo, hủy xã khi tạo tài khoản lỗi,
  quản lý lãnh đạo không vượt xã và đăng ký công dân. CI đặt mật khẩu quản trị ngẫu nhiên và chạy `make demo`.
- Mật khẩu tạm do dịch vụ tài khoản cấp luôn có cả chữ và số (trước đây có thể chỉ có chữ).

### Sửa lỗi (giao diện, 2026-11-24)

- Trang nộp hồ sơ (bước giấy tờ) và các trang có ô chọn tệp: sau khi chọn tệp, cả khung ứng dụng trượt lên làm lộ ảnh
  nền và mất phần dưới nội dung. Ô chọn tệp ẩn (`sr-only`, `position: absolute`) không có mốc vị trí nên kéo dài chiều
  cao trang, trình duyệt cuộn cả trang khi focus. Vùng nội dung cuộn nay là mốc vị trí, khung ngoài dùng
  `overflow: clip` (Kênh người dân và màn hình cán bộ).
- Màn hình cán bộ tự cập nhật khi người khác thay đổi dữ liệu (đề nghị mới chờ duyệt, kết quả phê duyệt trong hồ sơ cá
  nhân, danh sách nhân viên, việc được giao, thông báo), không cần F5: tải lại dữ liệu trang mỗi 15 giây khi tab đang mở
  và ngay khi quay lại tab (`apps/commune/composables/useAutoRefresh.ts`); biểu mẫu đang nhập không bị ghi đè.

### Thay đổi (Kênh người dân không còn quyền đọc ghi PostgreSQL trực tiếp, 2026-11-24)

- Mọi thao tác dữ liệu của Kênh người dân đi qua cổng APISIX tới API của lõi. Vai trò `communeos_app` bị thu hồi mọi
  quyền trên bảng, chuỗi số, hàm (`core/db/init/34-citizen-direct-access.sql`); chỉ còn kết nối nhận tín hiệu
  (LISTEN) cho thông báo thời gian thực. `utils/database.ts` chỉ còn kết nối này.
- Đăng nhập OIDC bên ngoài (tùy chọn) liên kết tài khoản, ghi địa phương cư trú và thông tin đã xác minh qua
  `api.citizen_service_oidc_link`, bằng tài khoản dịch vụ Keycloak của client `citizen-app` (bật `serviceAccountsEnabled`,
  dùng secret đã có, không thêm biến môi trường).
- Gửi nhắc việc và quét dữ liệu đến hạn rà soát lưu trữ chuyển từ plugin của Kênh người dân sang dịch vụ điều phối của
  lõi (`CITIZEN_REMINDERS_ENABLED`, `CITIZEN_RETENTION_SCAN_ENABLED` đặt cho `orchestrator`), gọi
  `api.system_*` bằng khóa nội bộ.
- `/api/health` của Kênh người dân kiểm tra lõi qua cổng thay cho truy vấn cơ sở dữ liệu.
- Các bộ kiểm thử RLS (`make *-test`) chạy bằng vai trò `citizen-app`, vai trò Kênh người dân thực sự dùng.
- Sửa README, `docs/CITIZEN_SETUP.md`, `core/db/README.md`, `core/rest/README.md`, `apps/citizen/README.md` và tài liệu
  trong `apps/citizen/docs` theo hiện trạng.

### Thay đổi (API công khai cho Kênh người dân qua lõi, 2026-11-24)

- Kho tri thức của trợ lý, phiên bản và nguồn văn bản thủ tục, hướng dẫn biểu mẫu, kênh thực hiện, gợi ý thủ tục, địa
  phương, phân tích tình huống, phiên chuẩn bị tại quầy (không đăng nhập) và tra cứu mã kiểm chứng kết quả gọi các hàm
  `api.public_*` của lõi (`core/db/init/33-citizen-api-public.sql`) qua `/public/rpc/*` cho khách hoặc `/rest/rpc/*`
  bằng token công dân. Hàm công khai chỉ trả dữ liệu đã công bố; với token công dân thì lọc theo xã của công dân.
  Phần riêng của công dân (lịch sử, tùy chọn, tuyến tiếp nhận) là hàm `citizen_*` chạy bằng quyền công dân.
- Cổng APISIX liệt kê từng hàm công khai được mở trên `/public/rpc/`; hàm khác không gọi được khi chưa đăng nhập.
  `make test` thêm kiểm tra này (48 kiểm tra).
- Bỏ `utils/citizen-preferences.ts` (tùy chọn, tuyến tiếp nhận đọc qua lõi).

### Thay đổi (cá nhân hóa của Kênh người dân qua lõi, 2026-11-24)

- 25 API quyền chia sẻ dữ liệu, nhật ký sử dụng dữ liệu cá nhân, lưu trữ và đề nghị về dữ liệu, đồng bộ thông tin tự
  khai, tùy chọn cá nhân hóa, lộ trình sự kiện cuộc sống, nhắc việc, sổ giao dịch, không gian làm việc, bước đang soạn và
  tín hiệu khó khăn ẩn danh gọi 26 hàm `api.*` của lõi (`core/db/init/32-citizen-api-personal.sql`) thay cho truy vấn
  PostgreSQL trực tiếp. Bỏ `utils/privacy-events.ts` (nhật ký sử dụng dữ liệu ghi trong lõi).

### Thay đổi (hỗ trợ, góp ý, lịch sử trò chuyện của Kênh người dân qua lõi, 2026-11-24)

- 11 API yêu cầu hỗ trợ, góp ý, tin nhắn hỗ trợ theo hồ sơ, lịch sử trò chuyện với trợ lý, cùng phần lưu câu hỏi / câu
  trả lời và phạm vi thủ tục của trợ lý, gọi 14 hàm `api.*` của lõi (`core/db/init/31-citizen-api-support.sql`) thay
  cho truy vấn PostgreSQL trực tiếp. Cán bộ trả lời yêu cầu hỗ trợ qua API cán bộ của lõi, công dân thấy ngay.

### Thay đổi (lịch hẹn một cửa, lịch tư vấn của Kênh người dân qua lõi, 2026-11-24)

- 8 API đặt lượt tại bộ phận một cửa và đặt lịch tư vấn gọi 8 hàm `api.*` của lõi
  (`core/db/init/30-citizen-api-appointment.sql`) thay cho truy vấn PostgreSQL trực tiếp; khung giờ vẫn chỉ do cán bộ
  công bố, số thứ tự cấp trong lõi.

### Thay đổi (đại diện nộp thay, gia đình, nhóm thủ tục của Kênh người dân qua lõi, 2026-11-24)

- 10 API đại diện nộp thay (đăng ký, minh chứng, thu hồi, nhật ký), trang gia đình và nhóm thủ tục nộp cùng lúc gọi
  10 hàm `api.*` của lõi (`core/db/init/29-citizen-api-representation.sql`) thay cho truy vấn PostgreSQL trực tiếp.
  Kiểm tra quyền đại diện, người kê khai dùng chung hàm của lõi; bỏ bản sao kiểm tra trong `utils/representations.ts`.
- Sửa tên tệp khi tải minh chứng đại diện (trước đây thừa dấu ngoặc kép: `minh-chung."pdf"`).
- `make guidance-batches-test` chỉ kiểm tra nhóm thủ tục do chính bài kiểm thử tạo, không còn lỗi khi công dân mẫu
  đã có nhóm thủ tục thật.

### Thay đổi (trang chi tiết hồ sơ của Kênh người dân qua lõi, 2026-11-24)

- 25 API của trang chi tiết hồ sơ (bổ sung theo yêu cầu, hạn giải quyết, công đoạn, lộ trình, nhận kết quả, mã chuyển
  hồ sơ tại quầy, đề nghị điều chỉnh / chuyển cơ quan, đánh giá giai đoạn, kiểm tra trước khi nộp, xem trước bộ hồ sơ,
  cập nhật phiên bản thủ tục, tạo lại hồ sơ, mã kiểm chứng kết quả, trợ lý hồ sơ) gọi 27 hàm `api.*` của lõi
  (`core/db/init/28-citizen-api-case.sql`) thay cho truy vấn PostgreSQL trực tiếp. Diễn giải trạng thái, gợi ý bước
  tiếp và kiểm tra biểu mẫu vẫn dùng mã dùng chung `shared/`.
- Tạo lại hồ sơ từ hồ sơ đã kết thúc dùng chung quy tắc với tạo bản nháp mới (`api.citizen_application_create`): ghim
  phiên bản thủ tục, kiểm tra xã đã mở thủ tục.
- Mã chuyển hồ sơ tại quầy và mã kiểm chứng kết quả: lõi chỉ nhận mã băm SHA-256, mã gốc chỉ trả cho công dân.

### Thay đổi (kho giấy tờ, tự điền biểu mẫu của Kênh người dân qua lõi, 2026-11-24)

- Kho giấy tờ cá nhân (xem, thêm giấy tờ và phiên bản, đổi tên, lưu trữ, đặt hạn, tải tệp), tự điền biểu mẫu và dùng
  giấy tờ trong kho cho hồ sơ gọi 9 hàm `api.*` của lõi qua cổng (`core/db/init/27-citizen-api-vault.sql`) thay cho
  truy vấn PostgreSQL trực tiếp. Mỗi giao dịch cũ là một hàm, chạy bằng quyền công dân nên RLS giữ nguyên; kiểm tra
  quyền tái sử dụng, hạn dùng, quyết định lưu trữ và nhật ký sử dụng dữ liệu cá nhân nằm trong lõi.
- Vai trò `citizen-app` của lõi nhận đúng các quyền vai trò `communeos_app` đang có (trừ hàm dành cho cán bộ), để các
  đợt sau chuyển tiếp mà không đổi chính sách RLS.
- Ngày hết hạn giấy tờ trả về dạng `YYYY-MM-DD` (trước đây kèm giờ), ô sửa hạn hiện đúng ngày.

### Thay đổi (chức năng cán bộ của Kênh người dân chuyển vào lõi, 2026-11-24)

- 22 API `/api/internal/*` của Kênh người dân (yêu cầu hỗ trợ, mã chuyển hồ sơ tại quầy, đề nghị điều chỉnh và chuyển
  cơ quan, giao nhận kết quả, yêu cầu về dữ liệu cá nhân, rà soát lưu trữ, đồng bộ, báo cáo tổng hợp, công bố phiên bản
  thủ tục, gửi nhắc việc) trở thành 24 hàm `api.*` của lõi (`core/db/init/26-citizen-staff-api.sql`), gọi qua cổng
  `/rest/rpc/*` bằng token Keycloak của cán bộ. Xã lấy từ claim `tenant_id`, mã cán bộ từ `sub`, vai trò từ token:
  lãnh đạo xã cho dữ liệu cá nhân, lưu trữ, đồng bộ, báo cáo; quản trị hệ thống cho công bố thủ tục, gửi nhắc việc.
  Kiểm tra dữ liệu đầu vào của ứng dụng cũ chuyển vào các hàm này.
- Dịch vụ tệp của lõi thêm `GET /files/handoffs/{id}/documents/{id}` để cán bộ xã tiếp nhận tải giấy tờ trong mã chuyển
  hồ sơ tại quầy.
- Bỏ khóa dùng chung `CITIZEN_STAFF_BRIDGE_TOKEN`, `CITIZEN_GOVERNANCE_TOKEN` và cơ chế truyền xã, mã cán bộ qua header.
- `make test` thêm kiểm tra phân quyền cho các API này (47 kiểm tra).

## [0.1.0] - 2026-11-24

Bản phát hành đầu tiên. Lõi headless đa xã (Keycloak, APISIX, PostgreSQL + PostgREST với RLS, Flowable, SeaweedFS,
sổ ghi nhận chống sửa, AI chạy cục bộ, trang tài liệu API) và ba ứng dụng: Kênh người dân, màn hình cán bộ xã, bảng
quản trị hệ thống. Kiểm thử: `make test` 46 kiểm tra qua cổng API, `make test-citizen` 124 kiểm tra, các bộ
`make *-test` (RLS, ROLLBACK), `reuse lint`.

### Thêm mới (quy trình phát hành, 2026-11-24)

- `.github/workflows/release.yml`: đẩy tag `v*.*.*` thì kiểm tra giấy phép, kiểm tra số phiên bản khớp tag, đóng gói
  mã nguồn, tạo SBOM (SPDX và CycloneDX), mã băm SHA-256 và bản nháp GitHub Release kèm các tệp đó.
- Số phiên bản ba ứng dụng và đặc tả API dịch vụ lõi thống nhất là 0.1.0.

### Thêm mới (trang tài liệu API của lõi, 2026-11-23)

- Trang tài liệu API (Swagger UI, dịch vụ `api-docs`) tại `/docs/` của cổng APISIX (mặc định
  http://localhost:9080/docs/): đặc tả viết tay cho `/workflow`, `/files`, `/accounts`, `/ai`, `/public` (tham số,
  phản hồi mẫu, mã lỗi) và đặc tả PostgREST tự sinh cho toàn bộ `/rest`. Nút **Authorize** đăng nhập Keycloak qua
  cổng, token được tự gắn vào lời gọi thử của cả hai đặc tả.
- `core/db/init/25-api-comments.sql`: mô tả tiếng Việt cho mọi hàm, bảng ảo của schema `api`, hiện trong tài liệu
  OpenAPI của PostgREST.
- PostgREST xuất tài liệu OpenAPI đầy đủ (`PGRST_OPENAPI_MODE=ignore-privileges`, chỉ cấu trúc, không có dữ liệu),
  kèm cơ chế xác thực JWT và địa chỉ cổng `/rest`.

### Sửa lỗi (đăng nhập sau khi cập nhật mã, kiểm thử, tài liệu, 2026-11-23)

- Máy đã cài từ trước, `git pull` rồi `make up` thì `orchestrator`, `accounts`, `files`, `ai-gateway` vẫn chạy mã cũ
  (mã nguồn gắn từ `core/` vào container, compose thấy cấu hình không đổi nên không khởi động lại): thiếu API mới, đăng
  nhập và nộp hồ sơ lỗi. `make up` nay khởi động lại các dịch vụ này cùng `gateway`. Đã kiểm tra nâng cấp từ bản `ceb241b`
  giữ nguyên dữ liệu: đăng nhập ba ứng dụng và `make test` đều đạt.
- `.env` tạo từ bản cũ thiếu biến mới (ví dụ `CITIZEN_KEYCLOAK_SECRET`) thì dịch vụ vẫn chạy nhưng đăng nhập công dân
  lỗi. `make up` nay chạy `make check-env` trước: thiếu hoặc để trống biến bắt buộc thì dừng và báo tên biến.
- Màn hình cán bộ và bảng quản trị báo "sai tên đăng nhập hoặc mật khẩu" cả khi Keycloak chưa khởi động xong; nay chỉ báo
  vậy khi Keycloak trả lỗi sai mật khẩu, còn lại báo hệ thống định danh đang khởi động hoặc cấu hình chưa đúng.
- Kiểm tra phạm vi trợ lý AI trong `make test` tự tắt thủ tục kết hôn ở xã A trong lúc kiểm tra rồi trả lại trạng thái cũ;
  trước đây chỉ đạt trên máy đã tắt thủ tục này bằng tay, lỗi trên bản cài mới.
- README: hướng dẫn sau `git pull`, đổi `POSTGRES_PORT` khi cổng 5432 đã dùng; bỏ dòng lặp ở mục Cấu hình; sửa
  "đa thuê ước" thành "đa xã", "sổ cái" thành "sổ ghi nhận" cho thống nhất; mục Kênh người dân đưa lên trước phần
  Đóng góp.
- `make vault-autofill-test` chỉ kiểm tra giấy tờ do chính bài kiểm thử tạo, không còn lỗi khi công dân mẫu đã có
  giấy tờ trong kho; kiểm tra thêm hai chiều: mỗi công dân không thấy giấy tờ, phiên bản giấy tờ của người khác.
- Sửa liên kết hỏng trong `apps/admin/README.md`; cập nhật `docs/QUAN_LY_NHAN_VIEN.md` theo mục "Việc được giao" mới.

### Thay đổi (làm mới giao diện ba ứng dụng, 2026-11-23)

- Cùng một hệ thống giao diện cho ba ứng dụng, mỗi ứng dụng một màu chủ đạo (người dân xanh dương, cán bộ xanh ngọc,
  quản trị chàm); phông Be Vietnam Pro đóng gói cùng ứng dụng (không tải từ máy chủ ngoài); chữ xám đậm hơn cho dễ đọc.
- Nội dung luôn nằm trên tấm nền đặc, ảnh nền chỉ lộ ra hai bên, chữ không còn chìm vào ảnh.
- Kênh người dân: bỏ cột trái, cột phải và chân trang; thanh tiêu đề nền xanh trơn, giống nhau ở mọi trang; bốn bước nộp hồ sơ chỉ hiện khi đang nộp;
  trang chủ có ô tìm thủ tục, ba việc chính và hồ sơ đang giải quyết; danh mục thủ tục lọc bằng nút chủ đề;
  trang chi tiết thủ tục có tóm tắt giấy tờ, lệ phí, thời hạn và nút nộp cố định trên điện thoại;
  trang mới `/tai-khoan` gom các chức năng phụ.
- Màn hình cán bộ: bỏ ảnh tiêu đề, cột hướng dẫn bên phải và chân trang; ô tìm hồ sơ theo mã ở đầu trang;
  trang tổng quan còn 4 ô số liệu bấm được và danh sách việc cần làm xếp theo hạn; danh sách hồ sơ lọc bằng nút trạng thái
  (có lọc "Quá hạn"), mở được bằng đường dẫn `/ho-so?status=...`.
- Màn hình cán bộ: "Việc được giao" tách khỏi Hồ sơ cá nhân thành mục riêng trên menu (`/viec-duoc-giao`), có số việc chưa
  xong; trang tổng quan hiện việc lãnh đạo giao, quá hạn lên đầu.
- Bảng quản trị: trang Tổng quan mới (xã, thủ tục, tình trạng sổ ghi nhận); thanh bên sáng; sổ ghi nhận hiện tên xã và
  tên tiếng Việt cho mọi loại thao tác.
- Trợ lý AI nổi: tiêu đề một dòng, câu hỏi gợi ý, mở toàn màn hình trên điện thoại.
- Gỡ hai logo cơ quan, tổ chức khỏi header và favicon vì không có quyền sử dụng; thay bằng biểu trưng CommuneOS do nhóm
  tự vẽ (`public/images/logo-communeos.svg`, mỗi ứng dụng một màu).
- Sửa lỗi trang bổ sung hồ sơ, xem kết quả, đánh giá, yêu cầu... của một hồ sơ chỉ hiện lại trang chi tiết: trang chi tiết
  chuyển thành `pages/ho-so/[id]/index.vue` ở cả Kênh người dân và màn hình cán bộ, để các trang con hiển thị đúng.
- Sửa lỗi trang Thông báo của cán bộ luôn trống dù có thông báo; trang làm gọn: khung gửi thông báo cho công dân thu gọn
  (chỉ lãnh đạo xã thấy), bấm vào thông báo là đánh dấu đã đọc và mở hồ sơ liên quan.
- Màn hình cán bộ, danh mục thủ tục: nút "Nộp thử" dẫn tới trang không tồn tại; bỏ nút này, thẻ thủ tục chỉ còn "Xem chi tiết"
  (cán bộ tra cứu thủ tục, không nộp hồ sơ). Bỏ nút "Thêm thủ tục mới" không làm gì (danh mục do bảng quản trị quản lý).

### Thêm mới (trợ lý AI cho hai kênh, 2026-11-22)

- Nút "Hỏi trợ lý AI" nổi trên mọi trang của Kênh người dân và màn hình cán bộ.
- Lõi giới hạn phạm vi trợ lý theo token đã ký: chỉ thủ tục xã của người hỏi đang mở; hướng dẫn nghiệp vụ nội bộ
  (`core/db/init/24-staff-guide.sql`) chỉ cán bộ thấy; hàm tìm kiếm không gọi thẳng được bằng token người dùng.
- Lõi từ chối câu hỏi tra cứu thông tin của người cụ thể hoặc mã hồ sơ; trợ lý không đọc hồ sơ hay dữ liệu cá nhân.
- `make test` thêm 1 kiểm tra AI, tổng 46.

### Thay đổi (giao diện, 2026-11-22)

- Hình nền trống đồng, hoa sen cho Kênh người dân, màn hình cán bộ và bảng quản trị (`public/images/nen-trong-dong.webp`,
  nén WebP 49 KB); khung nội dung giữ nền trắng, bỏ nền khi in.

### Sửa lỗi (thông báo cho cán bộ, 2026-11-22)

- Trang thông báo của cán bộ luôn trống vì đọc nhầm bảng thông báo của công dân (RLS chặn). Thay bằng thông báo riêng cho
  cán bộ (`core/db/init/23-staff-notifications.sql`), lõi tự sinh khi có hồ sơ mới, hồ sơ được giao, hồ sơ đã bổ sung,
  cán bộ gửi yêu cầu, lãnh đạo duyệt hoặc từ chối; đọc qua `/rest/staff_notifications`, trạng thái đã đọc riêng từng cán bộ.
- "Gửi thông báo chung" chèn thông báo không có người nhận và ai cũng gửi được: nay chỉ lãnh đạo xã gửi, tới từng công dân của xã.
- "Đọc tất cả" không đánh dấu gì; nay đánh dấu đã đọc thật.
- `make test` thêm 2 kiểm tra, tổng 45 (#73).

### Thêm mới (sao lưu và khôi phục, 2026-11-22)

- `make backup`: sao lưu ba cơ sở dữ liệu (`pg_dump`), kho đối tượng SeaweedFS và tệp cũ của Kênh người dân vào
  `backups/<ngày-giờ>/`, kèm `MANIFEST.txt` và `SHA256SUMS`; `backups/` có trong `.gitignore`.
- `make restore BACKUP=...`: kiểm tra mã băm, bắt xác nhận, khôi phục, chạy lại `db-setup` cho khớp lược đồ mới nhất.
- Hướng dẫn và kết quả diễn tập khôi phục trên máy chủ mới: `core/backup/README.md` (#72).

### Thêm mới (trang Tình trạng hệ thống, 2026-11-22)

- Bảng quản trị: trang `/tinh-trang` kiểm tra từng dịch vụ lõi qua cổng API (định danh, cổng API và dữ liệu, quy trình,
  lưu trữ tệp, tài khoản cán bộ, AI, sổ ghi nhận), kèm thời gian phản hồi, tự kiểm tra lại mỗi 30 giây; chỉ đọc.
- `/workflow/health`, `/files/health`, `/accounts/health` kiểm tra cả thành phần phía sau (Flowable, SeaweedFS, Keycloak Admin API)
  và trả 503 khi thành phần đó không trả lời.
- `make test` thêm 1 kiểm tra, tổng 43.

### Thêm mới (AI chạy cục bộ trong lõi, 2026-11-22)

- Dịch vụ AI của lõi, mô hình chạy trên máy chủ, không gọi API AI bên ngoài: `ai` (Ollama 0.12.6) chỉ nằm trong mạng
  `ai-internal` không ra được Internet; `ai-models` tự tải mô hình ở lần `make up` đầu tiên; `ai-gateway`
  (`core/ai/server.mjs`) sau APISIX tại `/ai/*` (cần token) và `/public/ai/*` (khách, giới hạn số lần gọi).
- Mô hình mặc định `qwen3:1.7b` (Apache-2.0) và `bge-m3` (MIT), đổi được qua `AI_CHAT_MODEL`, `AI_EMBED_MODEL`.
- Tìm kiếm lai toàn văn + vector (pgvector 0.8.1, `core/db/init/22-ai-knowledge-vectors.sql`); `ai-gateway` tự tạo vector
  cho đoạn tri thức mới hoặc đã sửa.
- Mô hình chỉ trả số thứ tự câu, trích dẫn chép nguyên văn từ nguồn; che số điện thoại, số định danh, email trước khi
  đưa vào mô hình; không lưu câu hỏi.
- Trợ lý `/tro-ly` dùng AI của lõi: câu hỏi diễn đạt khác từ ngữ trong thủ tục vẫn tìm đúng thủ tục; AI chưa sẵn sàng thì
  dùng tìm kiếm toàn văn. `GET /ai/status` cho quản trị hệ thống.
- `make test` thêm 4 kiểm tra AI (bỏ qua khi AI không chạy), tổng 42 (#68).

### Thay đổi (AI chạy cục bộ trong lõi, 2026-11-22)

- Ảnh `db` chuyển sang `pgvector/pgvector:0.8.1-pg17-trixie` (cùng PostgreSQL 17 và glibc với ảnh cũ, giữ nguyên dữ liệu).
- Bỏ cấu hình gọi mô hình bên ngoài `CITIZEN_AI_*`, `CITIZEN_RAG_*` và hai tệp `ai-classifier.ts`, `rag-answer.ts`;
  OCR chỉ nhận dịch vụ trong mạng nội bộ.
- Chỉ mục tri thức cập nhật tại chỗ thay cho xóa rồi chèn lại, giữ vector của đoạn không đổi.
- `make up` tạo lại container `gateway` để luôn nạp cấu hình cổng mới nhất sau khi `git pull`.

### Thay đổi (Kênh người dân gọi lõi qua cổng API, 2026-11-22)

- Luồng chính của Kênh người dân không còn truy vấn PostgreSQL trực tiếp: danh mục và chi tiết thủ tục, tạo, sửa,
  tự lưu bản nháp, nộp hồ sơ, đính kèm, tải và xóa giấy tờ, hồ sơ của tôi, thông báo, hồ sơ cá nhân gọi các hàm `api.*`
  của lõi qua cổng `/rest` (`core/db/init/21-citizen-api-core-flow.sql`).
- Lõi kiểm tra lại mọi ràng buộc trong cùng giao dịch khi ghi: trạng thái bản nháp, khóa thủ tục, phiên bản đã xác nhận,
  xã còn mở thủ tục, tuyến tiếp nhận, người kê khai hoặc quyền đại diện, đủ giấy tờ bắt buộc (Poka-yoke), bản nháp chưa đổi
  kể từ lúc kiểm tra biểu mẫu.
- Khách chưa đăng nhập xem danh mục thủ tục qua tuyến công khai `/public/rpc/*` (PostgREST vai trò `web_anon`, giới hạn số lần gọi).
- Client `citizen-app` chuyển thành client bí mật (biến mới `CITIZEN_KEYCLOAK_SECRET`): chỉ máy chủ Kênh người dân xin được
  token công dân; `identity-setup` tự chuyển trên realm đã có.
- `make test` thêm 5 kiểm tra (tổng 38); thêm `make citizen-api-test` (tạo, nộp hồ sơ, Poka-yoke, ROLLBACK) (#66).

### Sửa lỗi (Kênh người dân gọi lõi qua cổng API, 2026-11-22)

- Xóa giấy tờ của bản nháp báo lỗi do vai trò ứng dụng không có quyền xóa (#66).

### Sửa lỗi (nộp hồ sơ, 2026-11-22)

- Nộp hồ sơ và xác nhận phiên bản thủ tục mới ở Kênh người dân báo "Server Error" (`permission denied for table procedures`):
  khóa dòng thủ tục chuyển sang hàm `public.lock_procedure_shared`, không cấp thêm quyền sửa bảng `procedures` (#64).

### Thêm mới (đăng nhập công dân bằng Keycloak, 2026-11-22)

- Công dân đăng nhập bằng Keycloak: vai trò `citizen`, client `citizen-app`, thuộc tính `citizen_id`, `citizen_tenant`
  (chỉ quản trị xem và sửa); tài khoản mẫu `congdan.demo`, `congdan.khac` có trong tệp realm.
- Dịch vụ `identity-setup` bổ sung vai trò, client, người dùng mới của tệp realm vào realm đã có, không ghi đè.
- PostgREST nhận token công dân: vai trò `citizen-app`, hàm `rest_pre_request` đặt biến RLS từ token;
  API đầu tiên cho công dân `GET /rest/my_citizen_profile` (`core/db/init/19-citizen-rest-api.sql`).
- Kênh người dân: đăng nhập qua Keycloak, đọc hồ sơ công dân qua cổng `/rest`; token giữ trong cookie HttpOnly mã hóa,
  tự gia hạn; đăng xuất thu hồi phiên Keycloak; đổi mật khẩu qua `POST /accounts/me/password` của lõi.
- `make test` thêm 5 kiểm tra cho công dân, tổng 33 (#64).

### Thay đổi (đăng nhập công dân bằng Keycloak, 2026-11-22)

- Mật khẩu công dân lưu ở Keycloak; cột `citizens.password_hash` không còn dùng để đăng nhập.

### Sửa lỗi (vận hành, 2026-11-22)

- `identity` (Keycloak) và `gateway` (APISIX) tự khởi động lại sau khi máy chủ khởi động lại (`restart: unless-stopped`).
- Màn hình cán bộ xã kết nối được PostgreSQL khi chạy bằng Docker (thiếu biến `NUXT_DB_*`), chờ `db-setup` xong mới chạy.

### Tài liệu (rà soát hướng dẫn, 2026-11-22)

- Sửa tài liệu cho khớp mã nguồn: `README.md`, `docs/CITIZEN_SETUP.md`, `docs/README.md`, `core/ai`, `core/db`,
  `core/gateway`, `core/rest`, `core/tests`, `packs`, `apps/admin`, `apps/commune`, `DEPENDENCIES.md`.
- Nêu rõ Kênh người dân còn nối PostgreSQL trực tiếp, lõi chưa có dịch vụ AI và mô hình AI chỉ được chạy trên máy chủ nội bộ;
  bỏ các mô tả "chưa có APISIX, Flowable, ClamAV" đã cũ; số kiểm tra của `make test` là 28.

### Thêm mới (hồ sơ cá nhân và điều hành cán bộ, 2026-11-19)

- Hồ sơ cá nhân cho mọi cán bộ (`/ho-so-ca-nhan`): thông tin, giấy tờ, yêu cầu, việc được giao.
  Mọi thay đổi do cán bộ đề nghị chỉ áp dụng khi lãnh đạo duyệt.
- Khu Nhân viên cho lãnh đạo: hồ sơ nhân viên, hàng chờ duyệt, giao việc, giám sát khối lượng công việc.
- Phân công hồ sơ của dân cho cán bộ; hai cấp duyệt: cán bộ xử lý phải trình lãnh đạo trước khi trả kết quả,
  được ép bằng trigger trong cơ sở dữ liệu.
- Dịch vụ tệp thêm `/files/staff-documents` (giấy tờ cá nhân, có SHA-256).
- `core/db/init/17-nhan-vien.sql`; tài liệu `docs/QUAN_LY_NHAN_VIEN.md`; `make test` thêm 3 kiểm tra (#58).

### Thêm mới (quản lý cán bộ xã, 2026-11-16)

- Mỗi xã có hai vai trò: `leader` (lãnh đạo) và `officer` (cán bộ xử lý); thêm tài khoản thử `lanhdao.xa-a`, `lanhdao.xa-b`.
- Dịch vụ tài khoản của lõi `core/accounts` sau cổng `/accounts/*`: lãnh đạo tạo, sửa, khóa, mở, cấp lại mật khẩu, xóa
  cho cán bộ xử lý cùng xã qua Keycloak Admin API; xã và vai trò do lõi tự gán.
- Nhật ký `staff_audit` (chỉ thêm), xem qua `GET /rest/staff_audit`.
- Màn hình cán bộ: trang Nhân viên dùng dữ liệu thật, chỉ hiện với lãnh đạo.
- Cán bộ đổi mật khẩu tạm ngay trên trang đăng nhập (`POST /accounts/first-password`, không cần token, giới hạn số lần thử).
- Biến mới `KEYCLOAK_ACCOUNTS_SECRET`; `make test` thêm 4 kiểm tra (#57).

### Bảo mật (quản lý cán bộ xã, 2026-11-16)

- Người dùng không còn tự sửa được `tenant_id` ở trang tài khoản Keycloak (trước đây có thể tự chuyển sang xã khác).
- Bỏ bảng `staff` và dữ liệu giả ở `apps/commune`; tài khoản cán bộ chỉ nằm ở Keycloak.

### Thay đổi (lõi không giao diện, 2026-11-16)

- Chuyển bảng quản trị hệ thống từ `core/admin` sang `apps/admin`: thư mục `core/` chỉ còn dịch vụ và API.
- Đăng nhập bảng quản trị nhận mã xác thực hai lớp (OTP) khi tài khoản đã bật trong Keycloak;
  báo rõ khi tài khoản bị khóa hoặc chưa hoàn tất cài đặt.
- `DEPENDENCIES.md` liệt kê đủ thư viện của `apps/admin`, `apps/citizen`, `apps/commune`
  và nêu rõ kho mã không đi kèm mô hình AI (#52).

### Thêm mới (thủ tục theo xã, 2026-11-16)

- Thủ tục theo xã: danh mục thủ tục dùng chung, mỗi xã chỉ nhận hồ sơ cho thủ tục quản trị đã mở cho xã đó
  (bảng `tenant_procedures`); cơ sở dữ liệu tự chặn hồ sơ nộp vào xã chưa mở thủ tục.
- Nạp gói thủ tục từ `pack.yaml` (`api.import_procedure`), kiểm tra mã, tên, phiên bản; thêm gói mẫu `packs/dang-ky-tam-vang`.
- API lõi `api.set_tenant_procedure`, `api.set_tenant_procedures`, `api.set_procedure_tenants` (chỉ `sys_admin`);
  `GET /rest/procedures` với cán bộ chỉ trả thủ tục xã mình đang mở.
- Bảng quản trị lấy xã làm trung tâm: danh sách xã có tìm kiếm và số thủ tục đang mở; trang chi tiết xã
  (tổng quan, sổ ghi nhận, mở/tắt thủ tục theo lĩnh vực, mở/tắt hàng loạt); danh mục thủ tục và trang chi tiết thủ tục.
- Kênh người dân chỉ hiện thủ tục xã mình đang mở; mở thủ tục xã chưa mở thì báo ngay, không hiện biểu mẫu.
- `make test` thêm 2 kiểm tra.

### Thay đổi (thủ tục theo xã, 2026-11-16)

- Kênh cán bộ đọc danh mục thủ tục qua API lõi; bỏ nút công bố thủ tục của cán bộ xã.
- Bảng quản trị bỏ dữ liệu giả của trang gói thủ tục; đường dẫn cũ `/goi-thu-tuc` chuyển sang `/thu-tuc`.

### Sửa lỗi (thủ tục theo xã, 2026-11-16)

- Ràng buộc nghiệp vụ của cơ sở dữ liệu không còn hiện "Server Error" ở Kênh người dân mà báo lời nhắn rõ (422).

### Thêm mới (lưu trữ dữ liệu phi cấu trúc, 2026-11-15)

- Kho đối tượng chuẩn S3 SeaweedFS 4.53 (dịch vụ `storage`), không mở cổng ra ngoài.
- Dịch vụ tệp của lõi `core/files` sau cổng APISIX tại `/files/*`: đính kèm và tải giấy tờ của hồ sơ;
  chỉ nhận PDF, PNG, JPG tối đa 5 MB và kiểm tra nội dung đúng định dạng.
- Mỗi giấy tờ có mã băm SHA-256, được ghi vào sổ ghi nhận của xã. Tệp bị sửa trong kho bị từ chối khi tải (409).
- Quyền xem giấy tờ theo xã bằng RLS; hàm `api.register_document`, `api.document_object` chỉ dịch vụ tệp gọi được.
- Kênh người dân lưu giấy tờ và minh chứng đại diện vào kho đối tượng qua đường nội bộ của dịch vụ tệp;
  tệp cũ trên đĩa vẫn đọc được.
- Màn hình cán bộ xã: hiện mã SHA-256 của giấy tờ, thêm ô "Đính kèm kết quả giải quyết".
- Quét mã độc ClamAV 1.5.2, tùy chọn (`docker compose --profile antivirus`, biến `CLAMAV_HOST`).
- Biến mới trong `.env`: `S3_ACCESS_KEY`, `S3_SECRET_KEY`, `FILES_SERVICE_TOKEN`, `CLAMAV_HOST`.
- `make test` thêm 4 kiểm tra lưu trữ tệp.

### Sửa lỗi (lưu trữ dữ liệu phi cấu trúc, 2026-11-15)

- Cán bộ xã không thấy giấy tờ nào của hồ sơ do thiếu chính sách RLS.
- Nút tải giấy tờ của cán bộ trả dữ liệu giả; nút đính kèm giấy tờ báo lỗi.

### Thêm mới (động cơ quy trình, 2026-11-15)

- Động cơ quy trình BPMN Flowable 8.0.0 và dịch vụ điều phối `core/orchestrator` sau cổng tại `/workflow/*`.
- Sơ đồ `xu-ly-ho-so.bpmn20.xml` quyết định các bước xử lý hồ sơ; đổi quy trình bằng cách sửa sơ đồ, không sửa mã nguồn.
- `GET /workflow/dossiers/<mã>/actions` trả bước hiện tại và các bước được phép; `POST` thực hiện một bước.
- Màn hình cán bộ xã xử lý hồ sơ qua động cơ quy trình.

### Thay đổi (động cơ quy trình)

- Hàm `api.set_dossier_status` chỉ nhận lời gọi từ dịch vụ điều phối; gọi thẳng qua `/rest` bị từ chối (403).
- Bỏ bảng và view `dossier_transitions`.
- Biến mới bắt buộc trong `.env`: `FLOWABLE_ADMIN_PASSWORD`, `WORKFLOW_TOKEN`.
- `make test` tăng lên 15 kiểm tra; CI dựng thêm Flowable và dịch vụ điều phối.

### Thay đổi (chuẩn hóa kho mã, 2026-11-15)

- Mọi tệp có thông tin giấy phép theo chuẩn REUSE (`REUSE.toml`, `LICENSES/`); kiểm tra bằng `reuse lint`.
- Kiểm tra tự động trên mỗi PR bằng GitHub Actions: giấy phép, dựng từ mã nguồn, `make test`, `make test-citizen`.
- Bảng quản trị chạy bằng `docker compose` ở cổng 3001; tài khoản mẫu `quantri` có sẵn trong tệp realm.
- Thêm mẫu issue, mẫu PR, `SECURITY.md`, `CODE_OF_CONDUCT.md`.
- Chuyển ghi chú quá trình làm vào `docs/ghi-chu/`.
- `make test-citizen` chạy trong ảnh `node:22-alpine` để kết quả giống nhau trên mọi máy.

### Thay đổi (chạy và dọn dẹp, 2026-11-15)

- `docker compose up` chạy luôn màn hình cán bộ xã ở cổng 3002 (biến mới tùy chọn `COMMUNE_PORT`).
- Ảnh Docker của `apps/commune` dùng Node.js 22 cho thống nhất với `DEPENDENCIES.md`.
- Xóa tệp thừa `default.vue.bak`; sửa bảng kiến trúc bị lặp trong `README.md`.

### Thêm mới (sổ ghi nhận, 2026-11-15)

- Sổ ghi nhận nối chuỗi băm SHA-256 theo từng xã: mỗi sự kiện hồ sơ tự sinh một dòng, không lưu nội dung hồ sơ.
- Chặn sửa, xóa dòng sổ; hàm `api.verify_ledger` tính lại chuỗi và chỉ ra dòng bị sửa.
- View `api.ledger`: quản trị xem mọi xã, cán bộ chỉ xem xã mình.
- Bảng quản trị: màn hình "Kiểm tra hồ sơ đã ký" dùng dữ liệu thật.
- `make test` tăng lên 13 kiểm tra.

### Thêm mới (xử lý hồ sơ, 2026-11-15)

- Hàm `api.set_dossier_status`: cán bộ xã chuyển xử lý, yêu cầu bổ sung, hoàn thành, từ chối hồ sơ của xã mình; kiểm tra vai trò, bước chuyển hợp lệ và lý do bắt buộc ngay trong cơ sở dữ liệu.
- Mỗi lần đổi trạng thái tự ghi lịch sử và gửi thông báo cho người dân.
- View `api.dossier_transitions` liệt kê các bước chuyển được phép.
- `apps/commune`: nút Cập nhật trạng thái và Yêu cầu bổ sung gọi API lõi.
- `make test` tăng lên 12 kiểm tra.

### Thêm mới (màn hình cán bộ xã, 2026-11-15)

- `apps/commune` đăng nhập bằng Keycloak và đọc hồ sơ qua API lõi `/rest`; bỏ tài khoản cứng `canbo.demo`.
- API lọc hồ sơ theo xã tiếp nhận (`receiving_tenant_id`); thêm cột `home_tenant_code`, `category`, `description`, `form_data`, `result_note`, `updated_at` cho `dossiers`.
- Thêm view `dossier_documents`, `procedure_documents`.
- Token truy cập Keycloak có thời hạn 30 phút.

### Thêm mới (lõi, 2026-11-14)

- API dữ liệu PostgREST 16.5 sau cổng APISIX tại `/rest/*`; PostgREST tự kiểm tra lại chữ ký token Keycloak (JWKS).
- Schema `api`: `dossiers`, `dossier_events`, `procedures`, `tenants` (chỉ đọc, số điện thoại được che) và hàm `add_tenant`, `set_tenant_status` (chỉ vai trò `sys_admin`).
- Cách ly xã bằng RLS theo claim `tenant_id` của token; xã bị khóa thì cán bộ xã đó không đọc được hồ sơ nào.
- Bảng quản trị: đăng nhập Keycloak (chỉ `sys_admin`), màn hình Danh sách xã dùng dữ liệu thật (thêm, khóa/mở xã), nút đăng xuất.
- Kiểm thử `make test`: 9 kiểm tra cách ly xã và phân quyền qua gateway.

### Thay đổi

- Mã xã mẫu đổi `XA-DEMO`/`XA-TEST-2` thành `xa-a`/`xa-b` cho khớp tài khoản Keycloak; tự cập nhật trên dữ liệu cũ.
- Kiểm thử Kênh người dân chuyển sang `make test-citizen`.
- Biến mới bắt buộc trong `.env`: `POSTGRES_REST_PASSWORD`.

### Cải thiện cổng Công dân (2026-11-14)

- Sửa quyền UPDATE PostgreSQL cho luồng tạo/sửa bản nháp và nộp hồ sơ, không nới lỏng RLS.
- Phân biệt bản nháp chưa nộp với hồ sơ có thời hạn; chặn bỏ qua bước và khôi phục bản nháp qua SSR.
- Cải thiện kiểm tra upload, bổ sung hồ sơ, tìm kiếm tiếng Việt không dấu và xử lý lỗi API.
- Hiển thị bộ đếm thông báo chưa đọc theo SSE, làm gọn khối hỗ trợ và menu responsive.
- Cho phép in phiếu kết quả không cắt viewport; tăng bộ test tĩnh lên 20.
- Tài liệu triển khai, phạm vi/chức năng chưa hoàn thiện tại `docs/ghi-chu/UPDATE_2026-11-14.md`.

### Thêm mới

- Dịch vụ định danh Keycloak 26.8.2, dùng database riêng trên cùng máy chủ PostgreSQL.
- Realm `communeos` nạp tự động khi khởi động, gồm 5 vai người dùng và claim `tenant_id` trong JWT.
- Hai tài khoản thử thuộc hai xã mẫu.
- Khung kho mã: giấy phép Apache-2.0, README, tài liệu đóng góp.
- Cấu trúc thư mục `core/`, `apps/`, `packs/`, `docs/`.
- Tệp `.env.example` và `Makefile`.
- Cửa ngõ API Apache APISIX 3.20.0 chạy ở chế độ đọc cấu hình từ tệp, không cần etcd.
- Cửa ngõ kiểm chữ ký và nơi cấp của JWT do Keycloak phát hành trên tuyến `/api/*`.
- Biến `KEYCLOAK_PUBLIC_URL` và `GATEWAY_PORT` trong `.env`.
- Bảng quản trị lõi (`core/admin`): khung giao diện, màn hình quản lý xã và gói thủ tục, dùng dữ liệu giả lập.

### Sửa lỗi

- Bỏ khóa ký token khỏi tệp realm; mỗi nơi cài đặt tự sinh khóa riêng khi khởi động lần đầu.

### Thêm mới (Kênh người dân bản đầu, Nuxt + PostgreSQL, 2026-11-13)

- Giao diện Kênh người dân dùng chung hệ thống thiết kế theo bản phác thảo thống nhất.
- Bổ sung bảng, dữ liệu seed và RLS cho PostgreSQL 17.
- Bổ sung API đăng nhập demo ký cookie; danh mục thủ tục, hồ sơ, tệp, thông báo,
  phản hồi và hồ sơ cá nhân.
- Luồng bản nháp → tải giấy tờ → kiểm tra chống sai sót (Poka-yoke) → nộp hồ sơ.
- Docker Compose và tài liệu chạy thử (khi đó chưa có OIDC, AI, OTP thật).

### Sửa lỗi (kết nối cơ sở dữ liệu Kênh người dân, 2026-11-13)

- Chạy `db-setup` cho cả volume PostgreSQL cũ, tự tạo schema và seed thủ tục.
- Đồng bộ mật khẩu role `communeos_app` khi triển khai lại; giữ nguyên dữ liệu.
- Cải tiến `/api/health` để kiểm tra bảng, quyền và thủ tục đã được nạp.
- Thêm `make repair-db`, `make doctor` và thông báo lỗi dễ xử lý trên giao diện.

[Chưa phát hành]: https://github.com/trangtho/commune-os/compare/v0.3.0...HEAD
[0.3.0]: https://github.com/trangtho/commune-os/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/trangtho/commune-os/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/trangtho/commune-os/releases/tag/v0.1.0
