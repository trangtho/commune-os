<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->

# Monitoring, IT/OT mô phỏng và dữ liệu lạnh — V3

Cấu trúc triển khai: tệp Compose lõi ở gốc; phần giám sát ở `core/monitoring/docker-compose.yml`; runtime mô phỏng và dữ liệu lạnh ở `modules/quan-ly-thiet-bi/docker-compose.yml`. Chạy Makefile từ thư mục gốc. Khi dùng Docker Compose trực tiếp, luôn đặt `-f docker-compose.yml` trước các tệp bổ sung để giữ đúng project, mạng, volume và cách phân giải đường dẫn tương đối. Không chạy riêng tệp bổ sung.

Baseline: `commune-os-main(4).zip`, GitHub commit `dcb2320c60347d0a9073c2239cf3ecdf87226f97`. V3 thay thế V1 và V2; áp dụng trực tiếp trên baseline, không chồng patch. Hai overlay tùy chọn cùng Compose project; không dùng `down -v`, `--remove-orphans`, không đổi project name. Giữ ba portal, SDK, module xã và doanh nghiệp. Không sử dụng phần cứng. Không đưa `.env`, bản sao lưu, token lên Git.

## 1. Cài đặt an toàn

1. Trước khi áp patch: `git status`, xác nhận nhánh sạch, `make backup` nếu có dữ liệu đang chạy. Tạo nhánh backup và feature. Chạy `git apply --check` trên patch V3; nếu báo lỗi dừng, không dùng force.
2. `make extensions-configure`: sinh các secret thiếu (Grafana, exporter, worker, simulator DB, MQTT và kho archive riêng), quyền `.env` 0600. Không ghi đè secret đã tồn tại. Nếu có biến rỗng phải thay riêng. Không dán secret vào chat/log.
3. Thêm `quan-ly-thiet-bi` vào **dòng duy nhất** `COMMUNEOS_MODULES` hiện tại. Ví dụ `COMMUNEOS_MODULES=xa,doanh-nghiep,quan-ly-thiet-bi`. `make module-validate`, `make up`. Để tiết kiệm RAM có thể dựng core + portal theo danh sách CI, không chạy AI models.
4. Tạo đơn vị mô phỏng `quan-ly-thiet-bi-thu` trong Admin Portal, chọn gói `quan-ly-thiet-bi` (dùng API độc lập) hoặc cả `xa` và `quan-ly-thiet-bi` (dùng Kênh cán bộ xã). Tạo tài khoản lãnh đạo/cán bộ riêng, đổi mật khẩu lần đầu. Hoặc `DEMO_PASSWORD='<mật khẩu demo riêng>' make iot-sdk-test` (chỉ sandbox; script SDK tạo tenant mặc định và test quy trình). Muốn xem `/thiet-bi`, dùng `DEMO_PASSWORD=... make iot-portal-demo` thay cho `iot-sdk-test`, sau khi đã cài cả hai gói. Không thay đổi login của main. `IOT_TENANT` phải khớp. Worker và simulator được ràng buộc một tenant duy nhất; setup không tự đổi binding đã tồn tại.
**Khôi phục tài khoản demo:** `make iot-portal-demo` tự tìm tenant/tài khoản đã có, tạo phần còn thiếu và kiểm tra HTTP khi đổi mật khẩu tạm. Nếu đúng tenant demo nhưng không còn nhớ mật khẩu của hai tài khoản thử, chạy `IOT_RESET_DEMO_PASSWORDS=1 make iot-portal-demo` (hoặc `iot-sdk-test` khi không có gói xã). Chỉ đặt lại tài khoản demo được xác định qua API quản lý của lõi, không tự mở khóa, không đổi tài khoản quản trị, không xóa dữ liệu. Dùng `DEMO_PASSWORD` nếu muốn mật khẩu demo riêng; cập nhật `IOT_WORKFLOW_PASSWORD` tương ứng trước `make iot-up`. Không chạy trên máy chủ thật.

5. Nếu cần worker tự khởi tạo BPMN, đặt `IOT_WORKFLOW_USER`, `IOT_WORKFLOW_PASSWORD` của cán bộ demo riêng. Không dùng sys_admin. V3 vẫn sử dụng password grant của main; nếu bỏ trống, Orchestrator khởi tạo BPMN khi người có quyền thao tác. Chưa có danh tính machine-to-machine mới, chưa bảo đảm xử lý race giữa worker và người dùng.
6. `make monitoring-test` (promtool/amtool), `make monitoring-up`, `make iot-up`. `make monitoring-status`, `make iot-status`. Chờ scrape thực tế; nếu không có mẫu thì UI hiển thị dấu —/Unknown. Lần đầu cần mạng tải image và wheel.

## 2. Monitoring

- Admin Portal `/giam-sat`: BFF dùng session sys_admin, chỉ gọi tập PromQL cố định, phân biệt thiếu mẫu/monitoring disabled. Danh mục 6 core probes có trạng thái từng dịch vụ; mẫu cũ hơn 60 giây là Unknown, mẫu số không giảm khi exporter mất dữ liệu. Hiển thị danh sách cảnh báo firing trực tiếp từ Prometheus. Có API requests/s, p95, hot/cold, alert count, Linux CPU/RAM tùy chọn. Không tự đo native macOS từ VM Docker.
- Prometheus scrape APISIX, Keycloak, PostgreSQL Exporter (role riêng INHERIT + pg_monitor; không superuser), Blackbox, worker. Port 9091/9090/exporters nội bộ. Alertmanager local receiver, chưa có webhook/email/chat. Alert rules phát hiện scrape/core probe, PostgreSQL, MQTT mất kết nối, lỗi ingestion/archive và tỷ lệ 5xx.
- Grafana 5 dashboard provision từ Git (hạ tầng, gateway, DB, IT/OT, lifecycle), nút mở tab mới từ admin. Mặc định `http://localhost:3300`, bind 127.0.0.1, user `monitoring-admin`, mật khẩu `GRAFANA_ADMIN_PASSWORD`. Không anonymous/sign-up. Mật khẩu biến môi trường chỉ thiết lập lần đầu volume mới. Chưa triển khai Keycloak SSO; không chuyển token CommuneOS sang Grafana. Với máy khác: SSH tunnel hoặc reverse proxy HTTPS được quản trị độc lập; cấu hình `GRAFANA_PUBLIC_URL` khớp URL browser. Không mở HTTP công khai.
- Tùy chọn Linux: `make monitoring-linux-up` (Node Exporter; CPU/RAM đọc Linux host/VM, không phải macOS). Không cài cAdvisor/host Docker socket mặc định; chưa đo đầy đủ disk/container. `make monitoring-down` dừng monitoring; `docker compose -f docker-compose.yml -f core/monitoring/docker-compose.yml --profile linux-metrics stop node-exporter` nếu đã bật Linux exporter.

## 3. IT/OT mô phỏng

Khung module sinh bằng SDK; mở rộng các file SQL, UI và Python runtime. MQTT có ACL theo topic tenant, simulator chỉ publish, worker subscribe, QoS1 và persistent session; worker health chỉ ready sau SUBACK + DB binding hợp lệ. Không ACK khi lỗi DB tạm thời; reconnect có thể phát lại, event UUID dedup. Broker queue có giới hạn; không cam kết zero loss khi queue tràn hoặc sự cố kéo dài.

- Device Config Registry: 4 thiết bị seed, tối đa 100 thiết bị/tenant; lãnh đạo thêm/sửa tên, vị trí, giá trị bình thường, ngưỡng, chu kỳ 2–60s, cooldown, bật/tắt, giá trị thủ công. Loại thiết bị không đổi sau tạo. Simulator có DB role riêng chỉ đọc config qua hàm tenant-bound, không có quyền ghi telemetry. Mọi sự kiện đi qua MQTT.
- Kênh cán bộ `/thiet-bi`: leader (auth role admin trong UI hiện tại) điều khiển thiết bị; cán bộ xem trạng thái số, telemetry aggregate, cảnh báo, xử lý theo quyền. `api.iot_device_config` kiểm tra quyền và module tại DB; không tin dữ liệu tenant từ client. Chọn thiết bị và đặt Manual 40°C (TEMP-001 ngưỡng 35) để demo. Chỉ là ngưỡng demo.
- Digital Twin giữ trạng thái đo mới nhất; backfill không ghi đè dữ liệu mới, không kích hoạt sự cố. Rule threshold >= cấu hình, cooldown và latch cho một đợt vượt ngưỡng; reset khi giá trị trở lại dưới ngưỡng. Heartbeat tạo cảnh báo offline khi thiết bị đã có mẫu trực tiếp, còn enabled và mất dữ liệu lâu hơn max(60s, 3 chu kỳ). Tắt thiết bị theo cấu hình không phải sự cố offline. Sự cố cùng thiết bị đang mở không tạo trùng. BPMN module: submitted → acknowledged → assigned → resolved → approved/rejected. Phân công đội kỹ thuật theo vai trò, chưa phân công một cá nhân. Lãnh đạo chỉ được xác minh hoàn tất khi thiết bị đã trở lại dưới ngưỡng, enabled và còn dữ liệu mới; từ chối phải ghi lý do. Hàng đợi khởi tạo Workflow lưu retry/lease trong DB; không phải transactional outbox toàn hệ thống, chưa giải quyết race của Orchestrator chung. Không điều khiển thiết bị vật lý, chưa NGSI-LD.
- CLI: `make iot-incident` dừng luồng thường rồi gửi nhiệt độ bất thường mặc định; `make iot-resume` chạy lại. `make iot-backfill` sinh 100 sự kiện cách đây 8 ngày (đủ tuổi với mặc định 7). Phân tích hiệu năng từ thiết bị thật sự đăng ký, không tuyên bố đã chạy 100 thiết bị. `make iot-down` giữ toàn bộ volume.

## 4. Hot / Warm / Cold

- Hot: telemetry PostgreSQL, retention mặc định 7 ngày (seed từ `IOT_HOT_DAYS`), leader thay đổi 1–365 ngày trong UI; policy mới áp dụng batch mới. Không dùng cho hồ sơ hành chính.
- Warm: tổng hợp theo giờ UTC (count, sum, min, max, avg); mỗi UUID duy nhất chỉ cộng một lần, kể cả dữ liệu đến muộn. Bảng aggregate vẫn nằm PostgreSQL, không phải lakehouse độc lập. UI hiển thị 200 nhóm mới nhất, không phải toàn lịch sử.
- Cold: SeaweedFS **riêng** (`iot-cold-storage`, volume `iot-cold-data`, network nội bộ riêng) với credential archive riêng, không cấp credential kho tài liệu công dân cho worker. Bucket `communeos-iot-archive`. Không expose port. Cần kiểm thử auth S3 và ACL thực tế trước production.
- Archive Job: claim batch ID và event UUID bền vững, cutoff rõ, retry cùng object key khi crash, trạng thái pending/failed/committed và attempts/error. Export Parquet + Zstd, SHA-256; đọc lại và so sánh bảng Arrow trước commit. Hàm DB owner kiểm tra đúng tenant/cutoff/danh sách UUID/số dòng, ghi catalog và xóa đúng batch trong cùng transaction. Batch được phân vùng theo ngày UTC; object key `tenant=<uuid>/dataset=telemetry/YYYY/MM/DD/job=<uuid>.parquet`. Worker không còn quyền DELETE telemetry hoặc INSERT archive trực tiếp. Vẫn tin worker khi xác nhận digest/verification; DB không độc lập đọc S3. Không có WORM, không cam kết chống kẻ có toàn quyền DB+S3. Không tự xóa object mồ côi ngoài job; cần đối soát trước khi dọn.
- Cold analytics: CLI `make iot-history START=2026-11-01T00:00:00Z END=2026-12-01T00:00:00Z` hoặc UI phân tích lạnh. Chọn UTC, cuối khoảng không bao gồm, web tối đa 31 ngày và một job active/tenant; backend kiểm tra module và bound tenant. DuckDB chỉ query tổng hợp cố định trên file đã kiểm checksum, tối đa 20 archive khớp; nếu nhiều hơn báo lỗi và thu hẹp khoảng, không âm thầm cắt kết quả. UI xem 10 query gần nhất và trạng thái job. CLI `make iot-verify-archives` kiểm checksum/count tuần tự toàn bộ catalog tenant. Không SQL tùy ý hoặc URL tùy ý. V3 xử lý từng archive, hợp nhất count/sum/min/max (không lấy trung bình của trung bình), giới hạn schema, 5.000 dòng/file, 32 MiB nén và 16 MiB dung lượng giải nén khai báo. Deadline 120 giây được kiểm tra giữa các file, không phải hard timeout. Archive và history chạy vòng lặp độc lập trong cùng process.
- Lineage/quality mức module: nguồn thiết bị mô phỏng, contract JSON, kiểm giá trị/timestamp/UUID, metrics accepted/invalid/duplicate, Warm formula, Archive Job IDs, nguồn dataset/schema/checksum. Chưa phải framework governance toàn hệ thống. Dedup IDs và job metadata chưa có retention riêng.

## 5. Sao lưu, phục hồi

Trước khi có cold volume: dùng backup main. Sau khi có volume được đánh dấu backup-required: dùng `make iot-backup`, không dùng base backup. Core backup mở rộng hợp đồng generic `EXTRA_BACKUP_VOLUMES` + `BACKUP_QUIESCE_SERVICES`; dừng simulator/worker/broker/cold store trong lúc sao lưu DB và hai volume. Không xóa volumes. Bản sao chứa `iot-cold-data.tgz`, `iot-mqtt-data.tgz` và manifest/hash.

`make iot-restore BACKUP=...` **ghi đè toàn bộ DB và volumes**; chỉ thử trên bản cài thử độc lập đã có cùng schema, vai trò DB, volume và secret; phải xác nhận trước khi chạy. Không restore một phần, không dùng trên production. Khi backup kết thúc, khởi động lại các extension đã chạy theo thứ tự đảo ngược của stop, kiểm tra health nếu có; nếu không hồi phục được thì trả lỗi. Không sao lưu secret/Grafana metrics. Cần giữ `.env` bí mật riêng, có phương án sao lưu role globals khi chuyển sang máy khác. Sau restore chạy `make iot-verify-archives`; diễn tập thực tế mới có thể công bố RTO/RPO. Không xác nhận đã DR-tested.

## 6. Nghiệm thu

```bash
make module-validate
make iot-test
make monitoring-test
make iot-sql-test
make iot-sdk-test
make iot-smoke
sh modules/quan-ly-thiet-bi/runtime/incident-smoke.sh
make iot-history
make iot-verify-archives
sh modules/quan-ly-thiet-bi/runtime/failure-smoke.sh
sh core/monitoring/smoke.sh
```

Chỉ chạy script SDK/incident-smoke/failure-smoke trên tenant/môi trường demo; failure-smoke chủ động dừng kho lạnh. CI có job integration riêng cài module, build portal, kiểm thử SQL, SDK, MQTT/Parquet/DuckDB, lỗi kho lạnh, Grafana provision và không anonymous. CI đã được cấu hình, **chưa có kết quả chạy trên GitHub Actions**. Khi chạy, kiểm tra thêm: quyền DB worker không DELETE/INSERT trực tiếp; cán bộ không sửa config; tenant khác không truy vấn lịch sử; tài khoản archive không đọc được kho hồ sơ; thay đổi manual qua UI và nhận sự kiện MQTT; mất broker/reconnect, offline alert, duplicate/out-of-order; kiểm thử BPMN thật; core-only không cần overlay; đo benchmark thực; backup/restore trên bản thử.

### Hai cấu hình kiểm thử tích hợp trong CI

- `COMMUNEOS_MODULES=quan-ly-thiet-bi`: dựng lõi và Admin Portal, không dựng Kênh công dân/Kênh cán bộ xã; kiểm tra Admin healthy, RPC `procedure_catalog` trả 404, rồi chạy `make iot-sdk-test` và các kiểm thử runtime.
- `COMMUNEOS_MODULES=xa,quan-ly-thiet-bi`: dựng cả ba portal, chạy `make iot-portal-demo` và `make iot-portal-smoke` cùng các kiểm thử runtime.

Hai portal xã phụ thuộc API `procedure_catalog` của gói `xa`. Không bỏ healthcheck hoặc kéo dài timeout để chạy portal khi thiếu gói. Job CI in thêm log lõi và portal khi thất bại. Đây là cách chọn dịch vụ cho môi trường CI mới, không dừng hoặc xóa container/volume trên máy người dùng.

## 7. Phạm vi đánh giá

Đáp ứng hướng thiết kế nguyên lý (i), (ii), hỗ trợ (iii) mức module và giám sát lớp 7. Không có điểm cố định cho mỗi công nghệ. Bốn nguyên lý đầy đủ, Zero Trust/GitOps toàn hệ thống, PoF, security hardening, dependency/SBOM và demo còn phải nghiệm thu. Không tuyên bố 10/10 hoặc production-ready khi chưa có bằng chứng runtime. V3 không sửa module xã/doanh nghiệp hoặc SDK gốc; vẫn giữ ba portal.

## 8. V3 — nghiệm thu nâng cao

- `make iot-scenario COUNT=36 SEED=42 INTERVAL=0.2` phát kịch bản có quy luật; muốn tránh luồng normal ghi đè trong demo, dừng simulator thường trước rồi chạy `make iot-resume` sau. `make iot-stress COUNT=1000 SEED=42 INTERVAL=0.05` gửi qua MQTT, báo số broker ACK và elapsed, không phải throughput ingestion đã đo. Chạy trên tenant demo.
- `sh modules/quan-ly-thiet-bi/runtime/incident-smoke.sh` tạo một sensor CI độc lập và kiểm tra từ sự kiện MQTT đến BPMN nhiều bước, từ chối xác nhận khi thiết bị chưa phục hồi. Tài khoản tenant demo mặc định được tạo bằng `make iot-sdk-test`; script giữ lịch sử và tắt sensor khi kết thúc. Không chạy trên production.
- Archive V3 chốt từng ngày UTC, giữ key cố định theo job, backoff 15–120 giây; lỗi một batch vẫn có thể chặn các batch mới cùng tenant (ưu tiên an toàn dữ liệu). Không tự xóa archive mồ côi.
- V3 vẫn chưa có SSO Grafana, machine-to-machine service account, cAdvisor, webhook ra ngoài, NGSI-LD, multi-tenant worker, WORM hoặc tracing. Không cam kết production hay 10/10. Chưa chạy Docker/runtime/benchmark tại nơi tạo patch.
