<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0
-->

# Build và kiểm thử đa nền tảng

## Môi trường chuẩn

- Linux: Docker Engine/Compose v2, Buildx, GNU Make, Git, Python 3 (khuyến nghị 3.12).
- macOS Intel/Apple Silicon: Docker Desktop (Linux containers), Command Line Tools, Make, Git, Python 3.
- Windows: Docker Desktop dùng WSL2, bật integration cho distro Ubuntu; chạy các lệnh Make/Unix trong WSL.
  Nên clone mã nguồn trong hệ thống tệp Linux của WSL (`~/src/commune-os`), không tái sử dụng `node_modules`
  cài từ Windows trong WSL hay Docker. PowerShell/CMD không phải môi trường vận hành toàn bộ Makefile.
- Node.js 22.22.3 theo `core/ops/.nvmrc` cho build trực tiếp. Docker dùng `node:22.22.3-alpine3.22`.
  Cần cập nhật đồng bộ `core/ops/.nvmrc`, image và CI khi nâng bản vá bảo mật; tag cố định không phải digest bất biến.
- Linux/amd64 và Linux/arm64 là hai kiến trúc mục tiêu. Hỗ trợ mỗi image bên thứ ba phụ thuộc manifest thực tế.
  Không ép tất cả image sang AMD64 trên máy ARM64. Nếu image thiếu ARM64, ưu tiên đổi sang tag tương thích đã
  kiểm thử, hoặc chạy dịch vụ đó bằng mô phỏng có chủ đích (cần đánh giá hiệu năng).

## Kiểm tra an toàn trước khi chạy

Nếu đã có `.env`, giữ nguyên và sao lưu riêng (tệp chứa bí mật). Đối chiếu `.env.example` và thêm những biến mới
cần thiết. Không ghi đè `.env`, không thay mật khẩu cơ sở dữ liệu đã khởi tạo chỉ để qua kiểm tra.

```sh
docker info
docker compose version
docker buildx version
make check-env
make check-images
make build-all
```

`make check-images` đọc Compose với mọi profile, bỏ ảnh local do Compose build, thêm base image từ Dockerfile,
kiểm tra manifest của AMD64 và ARM64 mà không tải layer. `MISSING` là thiếu kiến trúc; `UNKNOWN` là lỗi kiểm tra
registry/CLI, không được coi là đạt. Có thể kiểm tra một kiến trúc bằng:

```sh
python3 core/ops/check-images.py --platform linux/arm64
```

`make build-all` build sạch các service có Dockerfile, không khởi động hay xóa volume. Bước này cần mạng để tải
image, npm và Python dependencies. Build thành công không đảm bảo migration hay API runtime thành công.

```sh
make up
make doctor
make test-architecture
make test-citizen
make test-commune
make test-sdk
make test-backup
make iot-test
```

Chỉ trên môi trường demo, chạy thêm `make demo`, `make test`, `make test-sql`, `make portal-smoke`,
`make e2e-citizen`. Không chạy các kiểm thử ghi dữ liệu trên máy chủ thật. Profile monitoring/IoT cần cấu hình
bí mật tương ứng và gói IT/OT được cài, xem `core/ops/README.md`.

## Build Nuxt native

Chạy riêng trong từng thư mục `apps/citizen`, `apps/commune`, `apps/admin`:

```sh
node --version
npm ci --no-audit --no-fund
npm run build
```

Citizen và Commune có `npm test`. Native build chỉ kiểm tra đầu ra Nuxt, không thay thế triển khai lõi bằng Docker.
Không sao chép `node_modules` giữa hệ điều hành, CPU hoặc Alpine/Debian. `.dockerignore` loại trừ bí mật và
các artifact cục bộ khi build ảnh. `npm ci` dùng lockfile hiện có, không tự nâng phiên bản dependency.

## Playwright

Desktop Chromium chạy đầy đủ kịch bản nghiệp vụ. Các project Firefox/WebKit/Android/iPhone/iPad/320px/4K
chạy `compatibility.spec.ts` (đọc trang công khai/đăng nhập, không sửa dữ liệu demo). Mô phỏng không thay
việc kiểm thử trên điện thoại thật. Chạy tuần tự để tránh đụng dữ liệu demo giữa các kịch bản.

- Linux và WSL2: `make e2e-citizen` mặc định dùng container Playwright với host network như trước.
- macOS: mặc định dùng Playwright local để giữ đúng origin `localhost`.
- Trên Linux/WSL2, nếu muốn dùng Playwright local, đặt `E2E_MODE=local`. Khi dùng local, cài Node chuẩn và browser trước:

```sh
cd apps/citizen
npm ci
npx playwright install
cd ../..
E2E_MODE=local E2E_ADMIN_URL=http://localhost:3001 E2E_COMMUNE_URL=http://localhost:3002 make e2e-citizen
```

Trên Windows native, có thể chạy `npm run test:e2e` từ `apps/citizen` sau khi cài browser; stack chạy trong Docker
Desktop/WSL2. Đặt biến môi trường bằng cú pháp PowerShell nếu cần URL khác mặc định. Trên Linux/WSL có thể cần
`npx playwright install --with-deps` (cài dependency hệ thống theo hướng dẫn Playwright).

Chỉ chạy smoke test trên các browser đã cài:

```sh
sh apps/citizen/e2e/run.sh compatibility --project=desktop-webkit
```

`E2E_BASE_URL` phải khớp origin ứng dụng. `E2E_ADMIN_URL`/`E2E_COMMUNE_URL` cho phép kiểm tra thêm hai cổng
(nếu không đặt, hai bài tương ứng được bỏ qua). Nếu chủ động dùng Docker network khác host, đặt
`E2E_MODE=docker`, `E2E_DOCKER_NETWORK` và `E2E_BASE_URL_OVERRIDE` đúng URL công khai truy cập được từ container.
Không tắt kiểm tra CSRF hoặc cookie Secure để chạy test.

## Thiết bị thật, bảo mật và giới hạn

- Mặc định chỉ bind `127.0.0.1`; điều này có chủ đích. Để thử điện thoại trong LAN, cấu hình HTTPS theo
  [hướng dẫn vận hành](../core/ops/README.md), tên miền/IP đúng và chứng chỉ tin cậy trên thiết bị.
  Không tự mở tất cả cổng hay tắt bảo mật.
- HEIC/HEIF: chỉ chuyển sang JPEG tại thiết bị nếu browser có decoder và người dùng xác nhận. Giữ bản gốc;
  kiểm tra nội dung sau chuyển đổi. Browser không giải mã được thì xuất JPEG thủ công. API vẫn kiểm tra
  chữ ký tệp, MIME và giới hạn 5 MB; không gửi ảnh ra dịch vụ chuyển đổi bên ngoài.
- Clipboard: nếu trình duyệt từ chối quyền hoặc không có API, hiển thị cách sao chép thủ công.
- GitOps timer `systemd` chỉ cho Linux; không tự kích hoạt cron trên máy phát triển. Node Exporter thuộc
  `linux-metrics`, trên Docker Desktop phản ánh VM Linux chứ không phải tài nguyên host macOS/Windows.
- Sao lưu dùng Python SHA-256; thử `make test-backup` trước. Diễn tập restore trên stack tách biệt,
  không dùng restore làm phép thử trên dữ liệu đang vận hành.

## Điều kiện xác nhận tương thích

Workflow `.github/workflows/cross-platform.yml` chạy build native 3 portal trên Linux/macOS/Windows và build
container trên runner Linux AMD64/ARM64, kiểm tra manifest trước build. Workflow CI chính kiểm thử tích hợp
và smoke trình duyệt. Phải có kết quả CI thực tế, kiểm thử runtime và thiết bị thật trước khi tuyên bố
hỗ trợ chính thức từng nền tảng. Không tuyên bố hỗ trợ mọi phiên bản hệ điều hành, CPU hoặc trình duyệt cũ.
