<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0
-->

# core/ops – cài và vận hành trên máy chủ

| Tệp            | Việc                                                                                                   |
| -------------- | ------------------------------------------------------------------------------------------------------ |
| `secrets.sh`   | `make secrets`: tạo `.env` (nếu chưa có) và sinh ngẫu nhiên mọi mật khẩu, khóa bí mật còn để giá trị mẫu |
| `check-env.sh` | `make check-env` (chạy trước `make up`): chặn bí mật mẫu khi máy chủ mở cho máy khác, kiểm tra cấu hình HTTPS |
| `Caddyfile`    | Proxy HTTPS (dịch vụ `https`, Caddy), bật bằng `COMPOSE_PROFILES=https`                                  |

## Ba cách chạy

| Cách                    | Ai truy cập                      | Cấu hình trong `.env`                                                    |
| ----------------------- | -------------------------------- | ------------------------------------------------------------------------ |
| Máy phát triển (mặc định) | Chỉ chính máy đó, qua `http://localhost` | Giữ nguyên `COMMUNEOS_DOMAIN=localhost`, `PORTAL_BIND_ADDRESS=127.0.0.1` |
| Mạng nội bộ, http       | Máy cán bộ cùng mạng LAN         | `COMMUNEOS_DOMAIN=<IP máy chủ>`, `PORTAL_BIND_ADDRESS=<IP máy chủ>`, `PORTAL_ALLOW_LOCAL_HTTP=true` |
| HTTPS (khuyên dùng)     | Máy cán bộ, người dân qua Internet | `COMMUNEOS_DOMAIN=<IP hoặc tên miền>`, `COMPOSE_PROFILES=https`, rồi `make secrets` |

Khi máy chủ mở cho máy khác (hai cách sau), `make check-env` dừng lại nếu `.env` còn mật khẩu, khóa bí mật mẫu.
Dữ liệu hồ sơ là dữ liệu cá nhân: chỉ dùng http trong mạng nội bộ tin cậy (`PORTAL_ALLOW_LOCAL_HTTP=true` chỉ nhận
localhost và IP nội bộ RFC1918), đưa ra Internet thì luôn dùng HTTPS.

## Cài mới trên máy chủ (HTTPS)

Cần Docker Engine, Docker Compose, GNU Make, Git; tối thiểu 4 nhân CPU, 8 GB RAM, 25 GB ổ đĩa trống (chi tiết: [README](../../README.md#yêu-cầu-hệ-thống)).

```bash
git clone https://github.com/trangtho/commune-os.git
cd commune-os
cp .env.example .env
# Sửa .env: COMMUNEOS_DOMAIN=192.168.1.10 (IP máy chủ) hoặc tên miền, bỏ dấu # ở dòng COMPOSE_PROFILES=https
make secrets     # sinh mọi bí mật; tự đặt KEYCLOAK_PUBLIC_URL, *_PORTAL_PUBLIC_ORIGIN; in mật khẩu quản trị hệ thống
make up          # dựng, khởi động, chờ tới khi mọi dịch vụ sẵn sàng
```

Không chạy `make demo` trên máy chủ thật (tài khoản mẫu dùng chung một mật khẩu công khai).

Sau khi chạy xong, người dùng mở:

| Địa chỉ                    | Dùng cho                                         |
| -------------------------- | ------------------------------------------------ |
| `https://<địa chỉ>`        | Kênh người dân của gói xã (`http://<địa chỉ>` tự chuyển sang) |
| `https://<địa chỉ>:8443`   | Màn hình cán bộ xã (gói xã)                       |
| `https://<địa chỉ>:8444`   | Bảng quản trị hệ thống: tạo đơn vị và lãnh đạo     |
| `https://<địa chỉ>:8445/docs/` | Tài liệu API của lõi                          |
| `https://<địa chỉ>:8446`   | Keycloak (trang quản trị định danh)               |

Tường lửa của máy chủ cần mở các cổng 80, 443, 8443–8446. Giữ `PORTAL_BIND_ADDRESS=127.0.0.1` để các cổng http
(3000–3002, 8080, 9080) chỉ dùng được trên chính máy chủ.

### Chứng chỉ

- **Tên miền công khai** trỏ về máy chủ, cổng 80 và 443 mở ra Internet: Caddy tự xin chứng chỉ Let's Encrypt và tự
  gia hạn; trình duyệt không cảnh báo.
- **Địa chỉ IP hoặc tên nội bộ** (mạng LAN): Caddy tự cấp chứng chỉ bằng CA nội bộ. Trình duyệt cảnh báo tới khi
  máy cán bộ tin CA này. Lấy chứng chỉ gốc: `make https-ca` (tạo tệp `communeos-https-ca.crt`), rồi trên mỗi máy:
  - Windows: bấm đúp tệp → Install Certificate → Local Machine → "Trusted Root Certification Authorities".
  - Ubuntu: `sudo cp communeos-https-ca.crt /usr/local/share/ca-certificates/ && sudo update-ca-certificates`.
  - Firefox dùng kho chứng chỉ riêng: Settings → Privacy & Security → Certificates → View Certificates → Import.

Chứng chỉ và CA nằm trong volume `https-data`; sao lưu volume này để không phải cài lại CA trên các máy cán bộ.

### Dùng reverse proxy HTTPS khác (nginx...)

Không bật profile `https`; giữ `PORTAL_ALLOW_LOCAL_HTTP=false`, `PORTAL_BIND_ADDRESS=127.0.0.1` nếu proxy chạy cùng máy,
và khai báo origin công khai của từng ứng dụng (mỗi ứng dụng một origin riêng, chỉ gồm scheme, host, port):

```dotenv
CITIZEN_PORTAL_PUBLIC_ORIGIN=https://congdan.example.org
COMMUNE_PORTAL_PUBLIC_ORIGIN=https://canbo.example.org
ADMIN_PORTAL_PUBLIC_ORIGIN=https://quantri.example.org
```

Proxy giữ `Host` công khai, ghi đè `X-Forwarded-Host`, `X-Forwarded-Proto` thay vì nhận từ client, chuyển HTTP sang
HTTPS; không mở thẳng backend ra Internet (proxy trong Docker thì dùng mạng Docker riêng). Ứng dụng kiểm tra `Origin`
theo origin đã khai báo, không theo header chuyển tiếp: yêu cầu ghi từ origin khác (kể cả localhost) bị từ chối (403).
Áp dụng: `docker compose up -d --build --no-deps citizen commune admin`, rồi đăng nhập lại.

## Bí mật trong `.env`

`make secrets` chỉ thay giá trị còn là mẫu (`doi-mat-khau-nay`, `THAY_BANG...`), trống hoặc quá ngắn; giá trị đã đặt
đúng được giữ nguyên, và tệp `.env` cũ được sao ra `.env.bak-<thời điểm>`.

| Loại                    | Biến                                                                                         | Đổi sau khi đã cài |
| ----------------------- | -------------------------------------------------------------------------------------------- | ------------------ |
| Áp lại mỗi lần `make up` | `POSTGRES_APP_PASSWORD`, `POSTGRES_REST_PASSWORD`, `WORKFLOW_TOKEN`, `FILES_SERVICE_TOKEN`, `KEYCLOAK_ACCOUNTS_SECRET`, `CITIZEN_KEYCLOAK_SECRET`, `SESSION_SECRET`, `COMMUNEOS_ADMIN_PASSWORD` | Sửa `.env` (hoặc `make secrets`), rồi `make up` |
| Chỉ dùng lúc khởi tạo    | `POSTGRES_PASSWORD`, `KEYCLOAK_ADMIN_PASSWORD`, `FLOWABLE_ADMIN_PASSWORD`, `S3_SECRET_KEY`   | Xem dưới đây       |

Đổi `SESSION_SECRET` làm mọi người phải đăng nhập lại. Bí mật chỉ dùng lúc khởi tạo đã ghi vào dữ liệu, nên
`make secrets` không tự đổi trên máy đã cài; đổi bằng tay (sao lưu trước: `make backup`):

- `POSTGRES_PASSWORD`: mở `docker compose exec db sh -c 'psql -U "$POSTGRES_USER" -d postgres'`, gõ `\password`
  và nhập mật khẩu mới hai lần, `\q` để thoát; sửa `POSTGRES_PASSWORD` trong `.env` cho khớp, rồi `make up`.
- `KEYCLOAK_ADMIN_PASSWORD`: đổi ở trang quản trị Keycloak (realm master → Users → admin → Credentials), rồi sửa `.env`.
- `FLOWABLE_ADMIN_PASSWORD`, `S3_SECRET_KEY`: cài mới thì để `make secrets` sinh; máy đang chạy với giá trị mẫu nên cài
  lại trên máy mới rồi khôi phục bản sao lưu (`make restore`).

## Cập nhật phiên bản

```bash
make backup      # nếu đã có kho IoT, dùng make iot-backup thay thế
git pull
make up          # check-env báo nếu .env thiếu biến mới; migration chạy lại được; chờ dịch vụ sẵn sàng
```

### Tự cập nhật theo Git (GitOps)

Máy chủ tự kéo phiên bản từ Git, không ai sửa tay trên máy chủ: phát hành tag mới (ví dụ `v0.2.0`) là máy chủ tự
cập nhật trong vòng 5 phút ([gitops.sh](gitops.sh)).

```bash
# Trên máy chủ, trong thư mục mã nguồn đã clone, .env đã cấu hình và make up chạy được:
#   GITOPS_ENABLED=true     (chỉ máy chủ; máy phát triển để false)
#   GITOPS_REF=v*           tag phát hành mới nhất; hoặc tên nhánh, ví dụ main
make gitops-install    # systemd timer 5 phút một lần (cần sudo, người dùng thuộc nhóm docker)
make gitops-status     # phiên bản đang chạy, kết quả lần đồng bộ cuối
make gitops-sync       # đồng bộ ngay
```

Mỗi lần đồng bộ: tệp do Git quản lý bị sửa tay thì dừng, báo lệch (`drift`); đang đúng phiên bản thì tự phục hồi
(`make heal`: dựng lại dịch vụ bị dừng hoặc mất, khởi động lại dịch vụ không đạt healthcheck); có phiên bản mới thì
`make backup`, chuyển
sang phiên bản đó, `make up`; `make up` lỗi thì tự quay về phiên bản trước và không thử lại bản lỗi đó (cho tới khi có
phiên bản mới, hoặc xóa `.gitops/failed`). Trạng thái ở `.gitops/status`, nhật ký ở `.gitops/sync.log`. Quay về bản cũ
có chủ đích: gắn tag mới trỏ vào commit cũ, hoặc revert trên Git. Gỡ: `make gitops-uninstall`.

## Giám sát hệ thống (tùy chọn)

Prometheus thu thập metrics APISIX, Keycloak, PostgreSQL và health probe của các dịch vụ lõi. Grafana cung cấp
năm dashboard (Infrastructure, Gateway, Database, IT/OT, Lifecycle); Alertmanager nhận cảnh báo nội bộ. Không
bật gửi cảnh báo ra ngoài mặc định. Các số liệu IT/OT và Node Exporter chỉ có khi dịch vụ tương ứng đang chạy.

Bật profile `monitoring` trong `COMPOSE_PROFILES` ở `.env` (giữ các profile khác, ví dụ `https,monitoring`), rồi:

```bash
make secrets          # bản cài mới hoặc khi thiếu bí mật
make check-env
make up
make monitoring-test  # kiểm tra cấu hình Prometheus và Alertmanager
make monitoring-status
sh core/monitoring/smoke.sh
```

Trên hệ thống đã chạy có thể dùng `make monitoring-up` để bật riêng các dịch vụ giám sát; lệnh kiểm tra bí mật
trước khi khởi động, không tự sửa `.env`. Cấu hình Keycloak và Admin Portal ổn định với mọi profile; cổng metrics
9000 của Keycloak chỉ ở mạng Docker. Trang `/giam-sat` của bảng quản trị cần quyền `sys_admin`, truy vấn Prometheus
nội bộ, phân biệt dịch vụ lỗi với dữ liệu chưa sẵn sàng. Mẫu probe quá 60 giây không được coi là còn hợp lệ.

Grafana mặc định ở `http://localhost:3300`, chỉ bind 127.0.0.1; tài khoản `monitoring-admin`, mật khẩu
`GRAFANA_ADMIN_PASSWORD` trong `.env`. Grafana không cho truy cập ẩn danh hay tự đăng ký, chưa dùng SSO Keycloak.
Mật khẩu từ biến môi trường chỉ áp dụng khi khởi tạo volume Grafana; đổi trên hệ thống đang chạy qua giao diện
quản trị Grafana và cập nhật `.env` tương ứng. Không mở cổng HTTP ra ngoài; nếu cần truy cập từ xa, dùng kênh
quản trị bảo mật và cấu hình `GRAFANA_PUBLIC_URL` phù hợp.

- `make monitoring-linux-up`: thêm Node Exporter; CPU/RAM là chỉ số Linux host/VM, không phải macOS trực tiếp.
- `make monitoring-down`: dừng dịch vụ giám sát và exporter Linux, giữ volume. Bỏ `monitoring` và `linux-metrics`
  khỏi `COMPOSE_PROFILES` nếu muốn lần `make up` sau không khởi động lại chúng.
- Khi cần kiểm tra cả metrics MQTT, chạy `MONITORING_EXPECT_IOT=1 sh core/monitoring/smoke.sh` sau `make iot-up`.
- Prometheus giữ metrics tối đa 7 ngày hoặc 1 GB. Không thu thập đầy đủ tài nguyên từng container mặc định.

### Bí mật của các profile

`make secrets` sinh cả tám bí mật bổ sung trong cùng `.env`: `GRAFANA_ADMIN_PASSWORD`, `MONITOR_DB_PASSWORD`,
`IOT_DB_PASSWORD`, `IOT_SIM_DB_PASSWORD`, `IOT_SIM_PASSWORD`, `IOT_INGEST_PASSWORD`, `IOT_ARCHIVE_ACCESS_KEY`,
`IOT_ARCHIVE_SECRET_KEY`. Mỗi giá trị phải ít nhất 32 ký tự khi bật profile tương ứng; `make check-env` chặn
bí mật thiếu hoặc yếu kể cả trên localhost. Không cần công cụ sinh bí mật riêng. Không cần các bí mật này khi chỉ
chạy lõi. Giá trị đủ mạnh đang dùng được giữ nguyên; trên bản cài đã có dữ liệu, bí mật mở rộng đã có nhưng yếu
cần được thay thủ công và đồng bộ với dịch vụ tương ứng (không tự xoay khóa). Giữ `.env` và bản sao ở quyền 0600.

Không xóa volume, không đổi tên Compose project khi nâng cấp. Nếu đã dùng kho lạnh IoT, dùng `make iot-backup`
và `make iot-restore` theo [README của gói](../../modules/quan-ly-thiet-bi/README.md). Không sao lưu mật khẩu
hay metrics Grafana/Prometheus bằng các lệnh sao lưu dữ liệu nghiệp vụ.
