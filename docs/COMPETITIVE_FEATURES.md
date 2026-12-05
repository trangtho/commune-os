<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->

# Tám năng lực mở rộng CommuneOS

Tám năng lực mở rộng được triển khai trên kiến trúc Core / Apps / Modules / Packages của CommuneOS. Các ứng dụng truy cập API qua gateway, dữ liệu được cách ly theo đơn vị. Các tích hợp thử nghiệm cần nghiệm thu trên môi trường demo độc lập với dữ liệu giả lập trước khi sử dụng thực tế.

## 1. BPMN và DMN theo thủ tục

`modules/xa/module.json` khai báo `workflows[].variants`, mỗi mục có `variable`, `value`, `processKey`, `decision` (tùy chọn). Orchestrator nạp sơ đồ BPMN theo tên riêng. Một hồ sơ vừa nộp có `procedure_id=dang-ky-tam-vang` dùng `xu-ly-tam-vang-v1`; hồ sơ khác dùng quy trình cũ. Instance đã có task giữ quy trình đang chạy. Sơ đồ mẫu vẫn dùng tập trạng thái nghiệp vụ hiện tại. Đặt tên process key và tệp mới cho phiên bản mới; chưa tự migrate instance hoặc pin phiên bản quyết định theo từng hồ sơ. Không triển khai editor kéo thả, FEEL đầy đủ, Flowable DMN engine, SLA riêng hay JSON Schema động.

Bảng quyết định demo chỉ hỗ trợ DMN FIRST gồm hai trường literal `action`, `role` và đầu ra boolean. Các action được quản lý bởi bảng chỉ mở khi role được cho phép; action còn lại vẫn qua BPMN và kiểm tra quyền SQL. Quyền leader mới được hoàn thành mẫu; không cấp quyền bổ sung ngoài quyền cũ.

```sh
python3 core/sdk/compile-decision.py modules/xa/packs/dang-ky-tam-vang/decision.dmn --check
make module-validate
make test-sdk
```

Nghiệm thu sau `make up` trên demo: Admin → thủ tục đăng ký tạm vắng xem cấu hình; nộp hồ sơ mới, kiểm tra process key trong Flowable; cán bộ thường không thấy hành động hoàn thành bị hạn chế, lãnh đạo vẫn phải qua luật trạng thái; hồ sơ thường và instance cũ không đổi. Kiểm tra cả trường hợp từ chối qua API.

## 2. Ký số kết quả PAdES (CA thử nghiệm)

Profile riêng `signed-results`, không mở host port. Chỉ chạy khi `DEMO_MODE=true`, chỉ lãnh đạo của đơn vị nhận hồ sơ mới có thể phát hành phiếu kết quả mô phỏng khi hồ sơ đã hoàn thành. Bộ ký xác minh JWT qua gateway và RPC lõi, không tin dữ liệu hồ sơ truyền từ trình duyệt. Tệp PDF bất biến sau phát hành; đọc lại xác minh toàn bộ byte và CA thử nghiệm. Citizen tiếp tục dùng API kết quả và kiểm chứng đang có. Không thay chữ ký mốc sổ ghi nhận, không phải dịch vụ chứng thực hợp pháp, chưa có timestamp TSA/LTV, quản lý thu hồi chứng thư hay audit ledger phát hành riêng.

**Chỉ kích hoạt trong bản demo độc lập, loopback hoặc HTTPS an toàn.** Sao lưu dữ liệu và khóa trước khi đổi. Giữ `.env` hiện có; chỉ bổ sung cấu hình sau khi kiểm tra không có provider thật đang dùng. Trong `.env` demo đặt `DEMO_MODE=true`, `RESULTS_ISSUE_ENABLED=true`, `CITIZEN_RESULTS_ENDPOINT=http://results-signer:3000`. Không dùng lại token provider thật.

Nếu chưa dùng OpenBao, tạo overlay riêng (không ghi đè file đã tồn tại):

```sh
umask 077
python3 - <<'PY'
import secrets
with open('.env.results', 'x') as f:
    f.write('CITIZEN_RESULTS_TOKEN=' + secrets.token_hex(32) + '\n')
    f.write('RESULTS_P12_PASSWORD=' + secrets.token_hex(24) + '\n')
PY
set -a
. ./.env.results
set +a
sh modules/xa/results/create-demo-keys.sh
```

Khóa được tạo ở `data/result-signing/` ngoài Git, script từ chối thay khóa đã có. CA tự ký, chứng thư lá demo có hạn. Đảm bảo UID/GID 10001 của container đọc được thư mục/PKCS#12/root.crt; trên Linux/WSL2 có thể đặt `sudo chown -R 10001:10001 data/result-signing` và `sudo chmod 700 data/result-signing`, `sudo chmod 600 data/result-signing/signer.p12`; trên Docker Desktop kiểm tra quyền mount thực tế. Không mở quyền đọc khóa cho mọi người. Không chia sẻ khóa và overlay.

```sh
# Trên cài đặt đã bật gói xa, giữ mọi profile đang dùng.
COMPOSE_PROFILES="${COMPOSE_PROFILES:+$COMPOSE_PROFILES,}signed-results" make up
# Chỉ xem trạng thái, không in secret:
docker compose --profile signed-results ps results-signer
```

Lưu ý: nếu profile được lưu trong `.env` mà không export, giữ nguyên các profile đó khi đặt `COMPOSE_PROFILES` (hoặc thêm `signed-results` vào danh sách trong `.env`). Các lần khởi động sau cần nạp lại `.env.results` (hoặc sử dụng Compose `--env-file .env --env-file .env.results`). Không xuất cấu hình đầy đủ chứa secret. Sau khi phát hành qua trang kết quả cán bộ, đăng nhập công dân đúng hồ sơ, tải PDF và kiểm tra kết quả. Kiểm thử hồ sơ chưa hoàn thành, cán bộ không phải lãnh đạo, đơn vị khác, PDF bị sửa, token sai, lần phát hành thứ hai phải giữ cùng nội dung. Không sửa PDF thật để thử.

**Sao lưu:** volume `result-pdfs` có nhãn bắt buộc. Khi dùng signer, đặt đúng hợp đồng extension backup `EXTRA_BACKUP_VOLUMES='results-signer:/data:result-pdfs.tgz'`, `BACKUP_QUIESCE_SERVICES='results-signer'`, COMPOSE có `--profile signed-results` và overlay; nếu dùng IoT đồng thời phải nối thêm cả hai volume/quiesce service của `iot-backup` trong Makefile. Chạy `make backup` với các biến môi trường này; backup guard từ chối nếu bỏ sót volume có nhãn. Bảo quản riêng khóa P12, root.crt và secret overlay, kiểm thử phục hồi trên máy riêng; chưa có tự động phục hồi khóa bind mount. Không chạy restore ghi đè môi trường làm việc.

## 3. OpenBao (pilot)

Dùng máy chủ OpenBao TLS đã được vận hành an toàn, không dev mode. Xem `core/ops/openbao/README.md`. Có policy riêng đọc/ghi, AppRole token ngắn hạn, kiểm tra TLS, CAS chống cập nhật đè, stage vào `.env.results` quyền 0600. Luân chuyển token provider và recreate citizen + results-signer cùng đợt bảo trì; không tự đổi mật khẩu P12, không tự luân chuyển secret PostgreSQL/Keycloak/S3, chưa triển khai OpenBao HA hoặc kết nối máy chủ thật.

## 4. Event Bus giao dịch

`core/db/init/19-su-kien.sql`: outbox lưu cùng transaction, registration trong manifest, mỗi subscriber theo đơn vị/gói đang bật, khóa chống trùng, dispatch SQL với SKIP LOCKED, retry exponential và dead sau 5 lần. Handler chỉ thực hiện side effect SQL trong cùng transaction, không gọi HTTP trực tiếp. `EVENT_BUS_ENABLED=false` dừng worker, không xóa hàng đợi; bật lại tiếp tục xử lý. Không có redrive UI, retention/cleanup hoặc external broker tổng quát; cần theo dõi dung lượng và xây chính sách lưu giữ trước production.

Admin → Giám sát hệ thống hiển thị số liệu từ `api.event_bus_overview` (admin-only), không lộ payload. Ví dụ cài `quan-ly-thiet-bi` và `xa` trên cùng tenant demo, chạy `make iot-scenario`, phát sinh sự cố từ thiết bị thì leader nhận thông báo. Gói hoặc tenant không được bật không nhận sự kiện. Kiểm thử `make event-bus-test` trên bản demo **riêng**, tất cả SQL test rollback, có thay đổi cấu hình token test bên trong transaction. Không chạy trên máy đang phục vụ người dùng.

## 5. OCR tiếng Việt

OCR vẫn chạy Tesseract nội bộ; khai báo `OCR_PSM=3`, `6`, `11` trong Compose; vùng chữ theo pixel, kiểm tra đối chiếu ảnh tại thiết bị, không tự ghi dữ liệu khi chưa xác nhận. Giữ contract nhận dạng cũ; không gửi ảnh tới nhà cung cấp ngoài. Ảnh xoay EXIF có thể không khớp vị trí, khi đó dùng đối chiếu thủ công.

Benchmark chạy trên máy có Tesseract `vie+eng`, Python Pillow, font Unicode:

```sh
mkdir -p data
python3 core/ocr/benchmark.py --out data/ocr-benchmark.json
```

Mặc định font DejaVu Linux, đổi `--font` trên macOS/Windows nếu cần. Đầu ra CER/WER và thời gian theo 3 chế độ, 4 biến thể của một mẫu giả lập. Chưa so sánh engine PaddleOCR/VietOCR, chưa đại diện giấy tờ hành chính thực tế. Nghiệm thu chọn ảnh giả lập khác nhau, focus trường nhận dạng xem vùng chữ, sửa/đối chiếu trước lưu; kiểm tra không có kết quả cũ khi đổi ảnh.

## 6. PWA Citizen

Manifest, icon, service worker, thông báo mất mạng và hướng dẫn cài đặt. Chỉ đăng ký trong build production trên secure context (HTTPS hoặc localhost). Cache allowlist trang offline, icon, manifest; không lưu API, HTML hồ sơ, token hay tệp cá nhân vào Cache Storage. Không tự gửi lại hồ sơ khi mất mạng; khôi phục bản nháp đã lưu trên server theo chức năng cũ. Chưa hỗ trợ offline hồ sơ, push, background sync. Thử trên Chrome/Android và Safari/iOS thật; DevTools offline phải hiển thị trang dự phòng, Cache Storage không có dữ liệu cá nhân.

## 7. Danh mục dữ liệu công khai

Citizen `/du-lieu-mo` (link từ Hướng dẫn và menu di động), API `/api/open-data/catalog`, `?format=csv`, `/api/open-data/schema`. Chỉ xuất trường cho phép từ thủ tục đã công bố và yêu cầu giấy tờ; JSON có tài liệu con, CSV dạng phẳng. Escape công thức CSV, mã phiên bản/schema và thời gian tạo. `license:null` nghĩa là **chưa được cấp phép tái sử dụng dữ liệu**, không tự gán CC-BY hay tuyên bố dữ liệu pháp lý chính thức. Chưa xuất thống kê cá nhân hoặc tập dữ liệu liên cơ quan. Kiểm thử khách chưa đăng nhập, bản ghi không công bố, tên có công thức CSV, truy vấn trái quyền, xác minh theo JSON Schema.

## 8. Developer Portal

Tài liệu `docs/developer/` với mục giới thiệu, quickstart, kiến trúc, tính năng, kiểm thử, English overview. Cài dependency trong virtualenv, không cần cài toàn hệ thống:

```sh
python3 -m venv .venv
. .venv/bin/activate
python -m pip install -r docs/requirements-docs.txt
make developer-docs
python -m mkdocs serve -f docs/mkdocs.yml
```

Workflow Developer documentation build strict và lưu artifact. Publish Pages chỉ khi quản trị cấu hình Pages, chạy thủ công từ main và bật `publish`. Chưa xuất bản website, chưa dịch toàn bộ tài liệu.

## Kiểm thử và điều kiện merge

```sh
make test-competitive        # Node/Python trên host, signing test skip nếu thiếu dependency
make format-check
make test-architecture
make test-sdk
make test-citizen
make test-commune
make test-extensions-architecture
make module-validate
```

Cần kiểm thử ký thật bằng `python3 -m pip install -r modules/xa/results/requirements.txt` trong venv, hoặc đối chiếu kết quả job CI tương ứng. Tiếp theo build sạch Docker, chạy migrations, `make test`, `make test-sql`, `make event-bus-test`, `make portal-smoke`, `make e2e-citizen`, `make iot-smoke` trên bản demo riêng. Nghiệm thu cả signer, OpenBao, backup với nhiều volume, quyền, UI và các trình duyệt trước merge. Không coi unit test hoặc cấu hình CI là bằng chứng build/runtime thành công. Không đưa dữ liệu hoặc bí mật thật vào báo cáo.

## Minh chứng và trạng thái kiểm thử

Kết quả kiểm tra cục bộ của bản mở rộng: Citizen 150/150, Commune 16/16, Core/SDK 33/33,
kiểm thử tính năng mới 6/6, OpenBao unit 3/3, signer unit 2 đạt và 1 bỏ qua (thiếu pyHanko).
OCR đã thực thi benchmark 12 lượt trên dữ liệu tổng hợp. Đây là số liệu của bản kiểm tra cục bộ ban đầu,
không phải kết quả của mọi commit sau khi tích hợp.

Theo kết quả kiểm tra được báo cáo trong PR, các bước Docker, SQL tích hợp và build Nuxt đã được thực thi trong CI.
Xem [kết quả CI theo commit](https://github.com/trangtho/commune-os/actions); ghi nhận trạng thái từng job,
không coi việc đã chạy là bằng chứng tất cả bài kiểm thử đều đạt. Đặc biệt, kết quả SQL Analytics đã ghi nhận
thành công; bài kiểm thử rủi ro IT/OT từng phát hiện lỗi kiểu JSON và cần xác nhận lại sau khi sửa.
Các job bị bỏ qua hoặc chưa có log xác nhận vẫn cần nghiệm thu. Kiểm thử OpenBao thật, thiết bị PWA thực tế
và giá trị pháp lý của ký số không được suy ra từ kết quả CI.
