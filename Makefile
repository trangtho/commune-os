# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
# Gói đang cài: biến môi trường COMMUNEOS_MODULES, không có thì đọc .env, không có dòng đó thì mặc định như
# docker-compose.yml (xa,doanh-nghiep). Mọi lệnh make dùng COMPOSE dưới đây, không lệnh nào ghi cứng tên gói:
#   - mỗi gói đang cài thành một --profile cùng tên: dịch vụ trong docker-compose.yml chỉ của một gói khai báo
#     profiles: [<gói>] (Kênh người dân, màn hình cán bộ: profile "xa");
#   - gói có modules/<gói>/compose.yml (dịch vụ riêng của gói: ứng dụng, worker) thì tệp đó được nạp thêm;
#   - make demo chạy modules/<gói>/demo.sh của từng gói đang cài (nếu có).
comma := ,
COMMUNEOS_MODULES ?= $(shell if grep -q '^COMMUNEOS_MODULES=' .env 2>/dev/null; then sed -n 's/^COMMUNEOS_MODULES=//p' .env | tail -1 | tr -d '"'"'"; else echo xa,doanh-nghiep; fi)
MODULE_LIST := $(subst $(comma), ,$(COMMUNEOS_MODULES))
MODULE_COMPOSE := $(strip $(foreach m,$(MODULE_LIST),$(wildcard modules/$(m)/compose.yml)))
# Có tệp -f thì Compose không tự đọc docker-compose.override.yml (cấu hình riêng của máy): nạp lại tường minh.
COMPOSE ?= docker compose $(if $(MODULE_COMPOSE),-f docker-compose.yml $(foreach f,$(wildcard docker-compose.override.yml) $(MODULE_COMPOSE),-f $(f))) $(foreach m,$(MODULE_LIST),--profile $(m))
.DEFAULT_GOAL := help
.PHONY: check-env secrets https-ca demo ready e2e-citizen test-sql backup restore citizen-api-test procedure-privacy-test help up down logs ps seed test test-citizen citizen-dev reset-demo rls-test rag-test chat-history-test personalization-test representation-test citizen-experience-test handoff-support-test guidance-batches-test preflight-counter-test repair-db doctor
help: ## Liệt kê lệnh
	@grep -E '^[a-z0-9-]+:.*## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*## "}; {printf "  make %-14s %s\n", $$1, $$2}'
.env:
	@echo "Thiếu .env. Chạy cp .env.example .env và đổi các mật khẩu trước." && exit 1
check-env: .env ## Kiểm tra .env có đủ biến bắt buộc (biến docker-compose.yml dùng mà không có giá trị mặc định)
	@# .env tạo từ bản cũ có thể thiếu biến mới thêm; để trống thì dịch vụ vẫn chạy nhưng đăng nhập, gọi API lỗi khó hiểu.
	@# Bỏ cặp dấu đô la escape trước khi tìm biến nội suy; shell trong container xử lý các biến đã escape.
	@missing=""; for k in $$(cat docker-compose.yml $(MODULE_COMPOSE) | sed 's/[$$][$$]/ /g' | grep -oE '[$$][{][A-Z_]+[}]' | tr -d '$$' | tr -d '{}' | sort -u); do \
	  grep -qE "^$$k=.+" .env || missing="$$missing $$k"; done; \
	if [ -n "$$missing" ]; then \
	  echo "Tệp .env thiếu hoặc để trống các biến bắt buộc:$$missing"; \
	  echo "Chép các dòng tương ứng từ .env.example sang .env (đổi giá trị bí mật), rồi chạy lại."; exit 1; fi
	@EXTRA_PROFILES="$(EXTRA_PROFILES)" sh core/ops/check-env.sh .env
up: check-env ## Dựng và khởi động toàn bộ dịch vụ, tự nạp schema, danh mục thủ tục và mô hình AI (lần đầu); dữ liệu mẫu: make demo
	@# Clone lại vào cùng đường dẫn có thể để lại container với bind mount Docker Desktop/WSL đã cũ; tạo lại container nhưng giữ nguyên volume dữ liệu.
	$(COMPOSE) up -d --build --force-recreate
	@# Cổng API và các dịch vụ Node của lõi chạy thẳng mã nguồn gắn từ core/ vào container: sau git pull, compose
	@# thấy cấu hình không đổi nên không khởi động lại, container vẫn chạy mã cũ (thiếu API mới, đăng nhập, nộp hồ sơ lỗi).
	$(COMPOSE) up -d --force-recreate --no-deps gateway orchestrator accounts files ai-gateway
	@COMPOSE="$(COMPOSE)" sh core/tests/wait-ready.sh 900

secrets: ## Sinh ngẫu nhiên mọi bí mật còn để giá trị mẫu trong .env (chưa có .env thì tạo từ .env.example); chạy trước make up
	@sh core/ops/secrets.sh .env

https-ca: ## Chép chứng chỉ gốc của proxy HTTPS (CA nội bộ, khi dùng địa chỉ IP hay tên nội bộ) ra communeos-https-ca.crt để cài vào máy cán bộ
	$(COMPOSE) cp https:/data/caddy/pki/authorities/local/root.crt communeos-https-ca.crt
	@echo "Đã chép communeos-https-ca.crt. Cài vào mục 'Trusted Root Certification Authorities' trên máy cán bộ (xem core/ops/README.md)."

ready: ## Chờ mọi dịch vụ sẵn sàng (healthcheck đạt, các bước khởi tạo đã xong); báo dịch vụ lỗi nếu có
	@COMPOSE="$(COMPOSE)" sh core/tests/wait-ready.sh 900

demo: check-env ## Dữ liệu mẫu của các gói đang cài: chạy modules/<gói>/demo.sh theo thứ tự COMMUNEOS_MODULES (mật khẩu DEMO_PASSWORD, mặc định Demo@2026!)
	@ran=""; for m in $(MODULE_LIST); do \
	  [ -f "modules/$$m/demo.sh" ] || continue; \
	  echo "== Dữ liệu mẫu của gói $$m"; COMPOSE="$(COMPOSE)" sh "modules/$$m/demo.sh" || exit 1; ran="$$ran $$m"; \
	done; \
	[ -n "$$ran" ] || echo "Các gói đang cài ($(COMMUNEOS_MODULES)) không có demo.sh: tạo đơn vị trong bảng quản trị (http://localhost:3001)."

down: ## Dừng dịch vụ nhưng không xóa dữ liệu
	$(COMPOSE) down

logs: ## Xem nhật ký dịch vụ
	$(COMPOSE) logs -f --tail=100

ps: ## Xem tình trạng dịch vụ
	$(COMPOSE) ps

seed: .env ## Nạp lại danh mục thủ tục mẫu (idempotent)
	$(COMPOSE) exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"' < modules/xa/db/seed.sql

test: demo ## Kiểm thử cách ly xã qua gateway (cần docker compose up; tự chạy make demo trước)
	sh modules/xa/tests/tenant-isolation.sh

.PHONY: test-architecture test-commune portal-smoke workflow-expected-status-test example-enterprise test-platform

test-architecture: ## Kiểm thử hợp đồng kiến trúc, mã hóa cookie, đọc kết quả OCR (Node 22)
	docker run --rm -v "$(CURDIR)":/w -w /w node:22.22.3-alpine3.22 node --experimental-strip-types --import ./core/tests/source-match.mjs --test core/tests/architecture.test.mjs core/tests/demo-login.test.mjs core/tests/ocr.test.mjs core/tests/source-match.test.mjs

workflow-expected-status-test: demo ## Kiểm thử điều kiện trạng thái trong RPC workflow (ROLLBACK)
	$(COMPOSE) exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"' < modules/xa/db/tests/workflow-expected-status.sql

test-commune: ## Kiểm thử đơn vị Kênh cán bộ
	docker run --rm -v "$(CURDIR)":/w -w /w/apps/commune node:22.22.3-alpine3.22 npm test

# Bộ công cụ viết gói (core/sdk/module-sdk.mjs) chạy trong Node 22 của Docker; tệp sinh ra thuộc người dùng hiện tại.
SDK = docker run --rm --user "$$(id -u):$$(id -g)" -v "$(CURDIR)":/w -w /w node:22.22.3-alpine3.22 node core/sdk/module-sdk.mjs
# Chỉ nhận NAME, TITLE ghi trên dòng lệnh (máy có thể sẵn biến môi trường NAME).
SDK_NAME = $(if $(filter command line,$(origin NAME)),$(NAME))
SDK_TITLE = $(if $(filter command line,$(origin TITLE)),$(TITLE))
SDK_KIND = $(if $(filter command line,$(origin KIND)),$(KIND))

# Định dạng mã bằng Prettier (MIT), chạy qua npx trong Node 22 của Docker, không thêm vào dependency của ứng dụng.
PRETTIER = docker run --rm --user "$$(id -u):$$(id -g)" -e npm_config_cache=/tmp/npm -v "$(CURDIR)":/w -w /w node:22.22.3-alpine3.22 npx -y prettier@3.3.3
FORMAT_GLOBS = "apps/*/{app,pages,components,layouts,composables,plugins,middleware,server,shared,utils,types,e2e,tests}/**/*.{vue,ts,mjs}" "apps/*/*.{vue,ts}" "core/**/*.mjs" "packages/**/*.{vue,ts,mjs}"

.PHONY: format format-check
format: ## Định dạng mã Vue, TypeScript, JavaScript theo .prettierrc.json
	$(PRETTIER) --write --log-level warn $(FORMAT_GLOBS)

format-check: ## Kiểm tra mã đã định dạng chưa (không sửa tệp)
	$(PRETTIER) --check --log-level warn $(FORMAT_GLOBS)

.PHONY: module-create module-validate test-sdk
module-create: ## Sinh khung gói nghiệp vụ mới chạy được ngay: make module-create NAME=ten-goi [TITLE="Tên hiển thị"] [KIND="Loại đơn vị"]
	@[ -n "$(SDK_NAME)" ] || { echo 'Dùng: make module-create NAME=ten-goi [TITLE="Tên hiển thị"] [KIND="Loại đơn vị"]'; exit 1; }
	$(SDK) create "$(SDK_NAME)" --title "$(SDK_TITLE)" --kind "$(SDK_KIND)"

module-validate: ## Kiểm tra module.json của mọi gói (hoặc NAME=ten-goi) theo hợp đồng lõi đọc khi nạp gói
	$(SDK) validate $(SDK_NAME)

test-sdk: ## Kiểm thử bộ công cụ viết gói (Node 22, không cần dựng hệ thống)
	docker run --rm -v "$(CURDIR)":/w -w /w node:22.22.3-alpine3.22 node --test core/tests/module-sdk.test.mjs

.PHONY: test-administrative-data administrative-test
test-administrative-data: ## Kiểm tra dữ liệu địa giới và khả năng tái tạo snapshot (không cần Docker)
	python3 modules/dia-gioi-hanh-chinh/scripts/snapshot.py --check
	python3 -m unittest discover -s modules/dia-gioi-hanh-chinh/tests -p 'test_*.py' -v

administrative-test: ## Kiểm thử PostgreSQL của gói địa giới (đã cài gói, chỉ trên môi trường demo)
	$(COMPOSE) exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"' < modules/dia-gioi-hanh-chinh/tests/administrative.sql

portal-smoke: ## Kiểm thử đăng nhập demo ba kênh (Node 22 trên máy chủ, make demo trước)
	node modules/xa/tests/portal-smoke.mjs

example-enterprise: ## Gói doanh nghiệp (modules/doanh-nghiep) trên cùng lõi: Công ty A duyệt đơn nghỉ phép qua cổng API
	sh modules/doanh-nghiep/test.sh

test-platform: ## Kiểm thử phần lõi dùng chung, chạy được cả khi không cài gói xã (đơn vị, gói, sổ ghi nhận, quy trình)
	sh core/tests/platform.sh

test-citizen: ## Kiểm thử đơn vị Kênh người dân (chạy trong Node 22 chính thức)
	docker run --rm -v "$(CURDIR)":/w -w /w/apps/citizen node:22.22.3-alpine3.22 npm test

e2e-citizen: demo ## Kiểm thử Playwright (Linux/WSL2: Docker, macOS: local; E2E_MODE=local để chọn local; chỉ dữ liệu mẫu)
	sh apps/citizen/e2e/run.sh

test-sql: workflow-expected-status-test rls-test rag-test chat-history-test personalization-test representation-test citizen-experience-test handoff-support-test guidance-batches-test preflight-counter-test case-actions-test vault-autofill-test procedure-privacy-test life-journey-test intelligent-services-test citizen-api-test ## Chạy mọi bài kiểm thử SQL (RLS, phân quyền; ROLLBACK)

citizen-dev: ## Chạy Nuxt dev; cần export PG*, SESSION_SECRET theo tài liệu
	cd apps/citizen && npm run dev

reset-demo: ## XÓA TOÀN BỘ dữ liệu PostgreSQL và tệp thử nghiệm (cần xác nhận khi sử dụng)
	@echo 'Lệnh này có thể XÓA toàn bộ dữ liệu. Hãy chạy thủ công: docker compose down -v'

rls-test: demo ## Thử RLS 2 công dân / 2 xã (cần PostgreSQL)
	$(COMPOSE) exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"' < modules/xa/db/tests/citizen-rls.sql

rag-test: .env ## Kiểm thử tự động cập nhật kho AI RAG (ROLLBACK; giữ nguyên dữ liệu)
	$(COMPOSE) exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"' < modules/xa/db/tests/citizen-rag.sql

chat-history-test: demo ## Kiểm thử RLS và xóa lịch sử 2 tài khoản (ROLLBACK)
	$(COMPOSE) exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"' < modules/xa/db/tests/citizen-chat-history.sql

personalization-test: demo ## Kiểm thử phân quyền và tuyến tiếp nhận công dân (ROLLBACK)
	$(COMPOSE) exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"' < modules/xa/db/tests/citizen-personalization.sql

representation-test: demo ## Kiểm thử phân quyền đại diện và phiên tại quầy (ROLLBACK)
	$(COMPOSE) exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"' < modules/xa/db/tests/citizen-representation-counter.sql

citizen-experience-test: demo ## Kiểm thử quyền truy cập lịch tư vấn và đánh giá (ROLLBACK)
	$(COMPOSE) exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"' < modules/xa/db/tests/citizen-access-family-consultation.sql

handoff-support-test: demo ## Kiểm tra mã chuyển tiếp dùng một lần và bảo vệ dữ liệu hỗ trợ (ROLLBACK)
	$(COMPOSE) exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"' < modules/xa/db/tests/citizen-handoff-support.sql

guidance-batches-test: demo ## Kiểm tra RLS nhóm hồ sơ và quyền cấu hình quy tắc gợi ý (ROLLBACK)
	$(COMPOSE) exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"' < modules/xa/db/tests/citizen-guidance-batches.sql

preflight-counter-test: demo ## Kiểm tra số thứ tự và phân quyền yêu cầu bổ sung (ROLLBACK)
	$(COMPOSE) exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"' < modules/xa/db/tests/citizen-preflight-counter-supplement.sql

case-actions-test: demo ## Kiểm tra quyền xem xét, nhận kết quả và chuyển cơ quan (ROLLBACK)
	$(COMPOSE) exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"' < modules/xa/db/tests/citizen-case-actions-delivery-routing.sql

vault-autofill-test: demo ## Kiểm thử RLS kho giấy tờ và tự điền (ROLLBACK)
	$(COMPOSE) exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"' < modules/xa/db/tests/citizen-vault-autofill.sql

procedure-privacy-test: demo ## Kiểm thử RLS, nhật ký và thay đổi phiên bản thủ tục (ROLLBACK)
	$(COMPOSE) exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"' < modules/xa/db/tests/citizen-procedure-privacy.sql

life-journey-test: demo ## Kiểm thử lộ trình, lịch và phân quyền (ROLLBACK)
	$(COMPOSE) exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"' < modules/xa/db/tests/citizen-life-journeys.sql

intelligent-services-test: demo ## Kiểm tra bảo vệ dữ liệu, mã kết quả và đồng bộ (ROLLBACK)
	$(COMPOSE) exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"' < modules/xa/db/tests/citizen-intelligent-services.sql

citizen-api-test: demo ## Kiểm thử API luồng chính của công dân trong lõi: nộp hồ sơ, Poka-yoke, RLS (ROLLBACK)
	$(COMPOSE) exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"' < modules/xa/db/tests/citizen-core-api.sql

lake-export: ## Hồ dữ liệu: chép ngay các ngày đã khép sổ sang Parquet (dịch vụ lake cũng tự chạy 10 phút một lần)
	$(COMPOSE) exec -T lake python service.py --once

backup: .env ## Sao lưu cơ sở dữ liệu và kho tệp vào backups/<ngày-giờ>/ (có mã băm SHA-256)
	sh core/backup/backup.sh

.PHONY: gitops-sync gitops-status gitops-install gitops-uninstall gitops-test
gitops-sync: ## GitOps: đồng bộ máy chủ với Git ngay một lần (theo GITOPS_REF trong .env, mặc định tag phát hành mới nhất)
	sh core/ops/gitops.sh

gitops-status: ## GitOps: phiên bản đang chạy, kết quả lần đồng bộ cuối, nhật ký gần nhất
	@cat .gitops/status 2>/dev/null || echo "Chưa đồng bộ lần nào (make gitops-sync)."
	@tail -n 5 .gitops/sync.log 2>/dev/null || true
	@systemctl list-timers communeos-gitops.timer --no-pager 2>/dev/null | head -2 || true

gitops-install: ## GitOps: cài systemd timer tự đồng bộ 5 phút một lần (máy chủ Linux, cần sudo)
	sh core/ops/gitops-install.sh install

gitops-uninstall: ## GitOps: gỡ systemd timer
	sh core/ops/gitops-install.sh uninstall

gitops-test: ## Kiểm thử GitOps trên repo Git giả lập (không cần Docker)
	sh core/tests/gitops.test.sh

heal: check-env ## Tự phục hồi: dựng lại dịch vụ bị dừng hoặc mất, khởi động lại dịch vụ không đạt healthcheck (GitOps tự gọi)
	@COMPOSE="$(COMPOSE)" sh core/ops/heal.sh

restore: .env ## Khôi phục từ bản sao lưu, GHI ĐÈ dữ liệu hiện tại: make restore BACKUP=backups/<ngày-giờ>
	sh core/backup/restore.sh "$(BACKUP)"

repair-db: .env ## Khởi tạo/sửa schema và seed trên volume hiện tại; không xóa dữ liệu
	$(COMPOSE) up -d db
	$(COMPOSE) run --rm db-setup
	$(COMPOSE) up -d --build citizen

doctor: .env ## Xem tình trạng kết nối, role, bảng và số lượng thủ tục
	@$(COMPOSE) ps
	@$(COMPOSE) exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"' < modules/xa/db/tests/diagnose.sql
	@echo 'API health: curl -i http://localhost:3000/api/health'

# Dịch vụ tùy chọn dùng profile; không xóa volume khi dừng.
MONITORING = $(COMPOSE) --profile monitoring
IOT = $(COMPOSE) --profile iot
.PHONY: monitoring-up monitoring-down monitoring-status iot-up iot-down iot-status iot-incident iot-resume iot-backfill iot-archive iot-history iot-test
monitoring-up: ## Bật Prometheus/Grafana (chạy make secrets trước)
	@$(MAKE) check-env EXTRA_PROFILES=monitoring
	$(MONITORING) up -d --build admin identity gateway prometheus grafana blackbox postgres-exporter alertmanager
	$(MONITORING) restart gateway
monitoring-down: ## Dừng monitoring, giữ volume và cấu hình lõi
	$(MONITORING) --profile linux-metrics stop grafana prometheus blackbox postgres-exporter alertmanager node-exporter
monitoring-status: ## Tình trạng dịch vụ monitoring
	$(MONITORING) ps grafana prometheus blackbox postgres-exporter alertmanager

# First install module with main and enable it for IOT_TENANT via Admin Portal.
iot-up: ## Bật broker MQTT, worker và thiết bị ảo (sau khi cài/bật gói và make secrets)
	@$(MAKE) check-env EXTRA_PROFILES=iot
	$(IOT) up -d --build iot-cold-storage iot-worker iot-simulator
	iot_status=$$($(IOT) ps -q iot-worker); test -n "$$iot_status"
iot-down: ## Dừng IT/OT, giữ dữ liệu và bản lưu trữ
	$(IOT) stop iot-simulator iot-worker mqtt iot-cold-storage
iot-status: ## Xem tình trạng IT/OT
	$(IOT) ps iot-worker iot-simulator mqtt iot-cold-storage
iot-incident: ## Tạm dừng luồng thường, gửi nhiệt độ bất thường từ thiết bị ảo
	$(IOT) stop iot-simulator
	$(IOT) run --rm --no-deps iot-simulator python simulator.py incident
	iot_status=$$($(IOT) ps -q iot-worker); test -n "$$iot_status"
iot-resume: ## Chạy lại mô phỏng thường
	$(IOT) start iot-simulator
iot-backfill: ## Gửi 100 sự kiện mô phỏng 8 ngày trước (chính sách mặc định 7 ngày)
	$(IOT) run --rm --no-deps iot-simulator python simulator.py backfill --count 100 --days 8
iot-archive: ## Thử chạy một batch chuyển lạnh (worker cũng tự chạy)
	$(IOT) exec -T iot-worker python service.py archive
iot-history: ## Truy vấn dữ liệu lạnh bằng DuckDB (START=... END=...; tối đa 20 archive khớp)
	$(IOT) exec -T iot-worker python service.py history $(if $(and $(START),$(END)),"$(START)" "$(END)",)
iot-test: ## Kiểm thử mô hình sự kiện mô phỏng không cần Docker
	python3 -m unittest discover -s modules/quan-ly-thiet-bi/runtime -p 'test_*.py' -v
.PHONY: iot-smoke iot-sql-test
iot-smoke: ## Kiểm thử runtime MQTT/Parquet/DuckDB trên tenant mô phỏng, cần iot-up
	COMPOSE="$(COMPOSE)" sh modules/quan-ly-thiet-bi/runtime/smoke.sh
iot-sql-test: ## Kiểm thử SQL cách ly tenant, chống trùng, twin (ROLLBACK)
	$(COMPOSE) exec -T db sh -c 'psql -U "$$POSTGRES_USER" -d "$$POSTGRES_DB" -v ON_ERROR_STOP=1' < modules/quan-ly-thiet-bi/runtime/test-db.sql

.PHONY: monitoring-test monitoring-linux-up
monitoring-test: ## Validate config Prometheus and Alertmanager with official binaries
	$(MONITORING) config -q
	$(MONITORING) run --rm --no-deps --entrypoint promtool prometheus check config /etc/prometheus/prometheus.yml
	$(MONITORING) run --rm --no-deps --entrypoint amtool alertmanager check-config /etc/alertmanager/alertmanager.yml
monitoring-linux-up: ## Optional Linux host/VM CPU/RAM, not native macOS
	$(MONITORING) --profile linux-metrics up -d node-exporter

.PHONY: iot-verify-archives iot-sdk-test
iot-verify-archives: ## Xác minh toàn bộ archive đã commit (chỉ đọc)
	$(IOT) exec -T iot-worker python service.py verify-archives
iot-sdk-test: ## Kiểm thử gói IT/OT qua API lõi (không yêu cầu gói xã)
	sh modules/quan-ly-thiet-bi/test.sh
.PHONY: iot-portal-demo iot-portal-smoke test-extensions-architecture
iot-portal-demo: ## Kiểm thử SDK và bật thêm gói xa cho đơn vị IT/OT thử (cần cài xa)
	IOT_WITH_XA=1 sh modules/quan-ly-thiet-bi/test.sh
iot-portal-smoke: ## Kiểm thử phiên, quyền và API IT/OT trên Kênh cán bộ xã demo
	node modules/quan-ly-thiet-bi/tests/portal-smoke.mjs
test-extensions-architecture: ## Kiểm tra ranh giới lõi, gói IT/OT và giao diện
	node --test core/tests/extensions-architecture.test.mjs

.PHONY: iot-backup iot-restore
iot-backup: .env ## Sao lưu nhất quán catalog + cold storage + hàng đợi MQTT; tạm dừng IoT
	COMPOSE="$(IOT)" BACKUP_QUIESCE_SERVICES="iot-simulator iot-worker mqtt iot-cold-storage" EXTRA_BACKUP_VOLUMES="iot-cold-storage:/data:iot-cold-data.tgz mqtt:/mosquitto/data:iot-mqtt-data.tgz" sh core/backup/backup.sh
iot-restore: .env ## GHI ĐÈ toàn bộ dữ liệu; chỉ trên bản cài cùng cấu hình, cần xác nhận
	COMPOSE="$(IOT)" EXTRA_BACKUP_VOLUMES="iot-cold-storage:/data:iot-cold-data.tgz mqtt:/mosquitto/data:iot-mqtt-data.tgz" sh core/backup/restore.sh "$(BACKUP)"

.PHONY: iot-scenario iot-stress heal lake-export
iot-scenario: ## Kịch bản có seed: bình thường, bất thường, phục hồi; chạy trên tenant demo
	$(IOT) run --rm --no-deps iot-simulator python simulator.py scenario --count $(or $(COUNT),36) --seed $(or $(SEED),42) --interval $(or $(INTERVAL),0.2)
iot-stress: ## Phát sự kiện có giới hạn, xuất số sự kiện broker ACK; không phải benchmark ingestion
	$(IOT) run --rm --no-deps iot-simulator python simulator.py stress --count $(or $(COUNT),100) --seed $(or $(SEED),42) --interval $(or $(INTERVAL),0.05)

.PHONY: check-images build-all test-backup
check-images: .env ## Kiểm tra manifest AMD64/ARM64 của các ảnh Compose và Dockerfile (không tải layer)
	python3 core/ops/check-images.py

build-all: check-env ## Build sạch mọi dịch vụ từ Dockerfile, không khởi động hay xóa volume
	$(COMPOSE) --profile '*' build --pull --no-cache

test-backup: ## Kiểm thử SHA256SUMS đa hệ điều hành, không cần Docker
	python3 -m unittest discover -s core/backup -p 'test_*.py' -v


.PHONY: test-competitive event-bus-test developer-docs
# Kiểm thử cục bộ bằng Node 22 và Python 3; PAdES thật cần requirements riêng.
test-competitive: ## Kiểm thử các năng lực bổ sung, không cần Docker
	node --test core/tests/competitive-features.test.mjs
	python3 core/sdk/compile-decision.py modules/xa/packs/dang-ky-tam-vang/decision.dmn --check
	python3 -m unittest discover -s core/ops/openbao -p 'test_*.py' -v
	python3 -m unittest discover -s modules/xa/results -p 'test_*.py' -v

event-bus-test: ## Kiểm thử SQL Event Bus trên bản demo độc lập (ROLLBACK)
	$(COMPOSE) exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"' < core/tests/event-bus.sql

developer-docs: ## Dựng cổng tài liệu (cài docs/requirements-docs.txt trước)
	python3 -m mkdocs build --strict -f docs/mkdocs.yml

.PHONY: test-advantages analysis-test quality-report
test-advantages: ## Kiểm thử các năng lực phân tích và minh chứng module, không cần Docker
	python3 core/analytics/module_probe.py
	python3 -m unittest discover -s core/analytics -p 'test_*.py' -v
	node --test core/tests/workload.test.mjs

analysis-test: ## Kiểm thử SQL phân tích trên DB demo độc lập (ROLLBACK)
	$(COMPOSE) exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"' < core/tests/analysis.sql
	$(COMPOSE) exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"' < modules/quan-ly-thiet-bi/tests/risk.sql

quality-report: ## Thu thập kết quả kiểm thử thật, không ghi đè báo cáo đã có
	python3 core/analytics/quality.py --output "data/quality-report-$$(date +%Y%m%d-%H%M%S).json"
