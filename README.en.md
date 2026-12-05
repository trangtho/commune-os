<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0
-->

# CommuneOS

[![CI](https://github.com/trangtho/commune-os/actions/workflows/ci.yml/badge.svg)](https://github.com/trangtho/commune-os/actions/workflows/ci.yml)
[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue)](LICENSE)
[![REUSE](https://img.shields.io/badge/REUSE-3.3-green)](REUSE.toml)
[![Release](https://img.shields.io/github/v/release/trangtho/commune-os?label=release)](https://github.com/trangtho/commune-os/releases/latest)

[Tiếng Việt](README.md) · **English**

**A DX-OS open core for multi-organization institutions, with plug-in business modules. Main showcase application:
commune-level public administration services.**

CommuneOS is a headless, multi-tenant platform. The core provides identity, an API gateway, data isolated per
organization, BPMN workflows, file storage, a signed tamper-evident ledger, notifications, and AI that runs on the
organization's own server (RAG assistant, text recognition, agents with human approval). Business logic lives in
modules, enabled through the `COMMUNEOS_MODULES` variable without changing core code:

| Module | Contents |
| --- | --- |
| [`xa`](modules/xa/README.md) | Commune administration: citizen portal, staff screens, procedure catalog, cases, AI assistant, administrative units data |
| [`doanh-nghiep`](modules/doanh-nghiep/README.md) | Enterprise example: "Company A" approves leave requests on the same core |
| [`quan-ly-thiet-bi`](modules/quan-ly-thiet-bi/README.md) | Simulated IT/OT convergence: virtual devices over MQTT, digital twin, hot/warm/cold data (PostgreSQL → Parquet, DuckDB) |

Entry for the Open Source Software track of the 35th Vietnam Student Informatics Olympiad (OLP'26), theme "Building a
Digital Transformation Operating System with Open-Source Core Technology (DX-OS Open-Core)".

**Team:** ASET_1, Học viện Kỹ thuật và Công nghệ an ninh.

User interfaces, documentation and commit messages are written in Vietnamese, the language of the target users. The
system administration portal can switch to English, and the core serves translations for every module (see
[Translation and localization](#highlights)).

### For the judges

| What | Where |
| --- | --- |
| Install and try it (first run about 20 minutes, mostly downloading AI models) | `make secrets && make up && make demo`, details in [Quick start](#quick-start) |
| Administrative data (included in the default xa package) | [Citizen lookup](http://localhost:3000/dia-gioi-hanh-chinh) · [Admin portal](http://localhost:3001/don-vi-hanh-chinh) |
| Which source code meets each requirement, and the command that checks it | [Requirements mapping](#requirements-mapping), including the four technical principles |
| Sample accounts for each role | [Accounts](#accounts) |
| All tests (CI runs them on every pull request) | `make test`, `make test-platform`, `make example-enterprise`, see [Tests](#tests) |
| Releases with SBOM (SPDX, CycloneDX) and `SHA256SUMS` | [Releases](https://github.com/trangtho/commune-os/releases/latest) |
| Add a new business domain on the same core | `make module-create`, see [Extending](#extending) |

### Extended capabilities

- [Eight extended capabilities](docs/COMPETITIVE_FEATURES.md): procedure-specific BPMN/DMN variants, demonstration PAdES PDF signing,
  an OpenBao pilot, a transactional Event Bus, Vietnamese OCR enhancements, Citizen Portal PWA, a public procedure catalog
  (JSON/CSV/JSON Schema), and a MkDocs Developer Portal.
- [Six additional capabilities](docs/ADVANTAGE_FEATURES.md): module independence checks, IT/OT risk ranking, Process Mining,
  AI agent coordination, workload simulation, and the Quality Center with test evidence.

The signing and OpenBao integrations are pilots. Workload simulation and risk scores are not guarantees;
check the documented limitations and the CI results for the relevant commit before deployment.

### Administrative reference data

Administrative reference data integrated into [`xa`](modules/xa/dia-gioi/README.md): national administrative units, postal codes, old-to-new address candidates and versioned data, with citizen lookup and admin reference linking. Data from Địa Chỉ Việt (CC BY 4.0; legacy data attribution MIT). Existing organizations and verified addresses are not automatically changed.

## Contents

- [Extended capabilities](#extended-capabilities)
- [Highlights](#highlights)
- [Screenshots](#screenshots)
- [Architecture](#architecture)
- [Requirements mapping](#requirements-mapping)
- [Quick start](#quick-start)
- [Tests](#tests)
- [Configuration and deployment](#configuration-and-deployment)
- [Extending](#extending)
- [Roadmap](#roadmap)
- [Documentation](#documentation)
- [Contributing](#contributing)
- [License](#license)

## Highlights

- **One core, many business domains.** Communes, enterprises and device monitoring run on the same core. A new domain
  is a new module folder with a `module.json` manifest, with no change to core code; `make module-create` generates a
  module skeleton that runs right away.
- **Data isolated per organization inside the database.** PostgreSQL row-level security filters every row by the
  organization in the token; bypassing the user interface still cannot read another organization's data. System
  administrators cannot read case contents.
- **No silent edits or deletions.** Every action is written to a SHA-256 hash-chained ledger whose head is signed with
  Ed25519 using a key kept outside the database; the Ledger page points to the altered entry.
- **AI runs on the organization's server.** The assistant answers with cited sources, recognizes text on documents, and
  agents propose tasks that run only after staff approve them; no external AI service is called, and personal data is
  masked before it reaches the model.
- **Numbers with provenance.** The operations center computes figures from the ledger, with data lineage and automated
  quality checks; older data moves to a Parquet data lake for historical analysis.
- **Multilingual at the core.** The core keeps translations for every module (`api.i18n_bundle`); modules declare
  translation files in `module.json`, and the module SDK reports missing keys. The administration portal switches
  between Vietnamese and English.
- **Automated operations.** One `make up` builds everything; GitOps updates to the latest release tag, backs up before
  updating, rolls back on failure; every uploaded file goes through malware scanning.
- **Open data and the new administrative units.** The commune package ships 34 provinces, 3,321 communes/wards/special
  zones, old-to-new address mapping and postal codes (Địa Chỉ Việt, CC BY 4.0); the procedure catalog is published as
  JSON/CSV.
- **Analysis and quality assurance.** The Quality Center in the administration portal: process analysis from the
  ledger, workload simulation, coordination of AI agent proposals, equipment inspection priority, test evidence.

## Screenshots

Captured from a running system with the sample data of `make demo` (simulated data).

| Citizen portal (http://localhost:3000) | Commune staff screen (http://localhost:3002) |
| --- | --- |
| ![Citizen portal home: find a procedure, submit a case, track cases](docs/images/citizen-home.jpg) | ![Staff overview: new, in-progress and overdue cases](docs/images/commune-home.jpg) |
| Find procedures, submit cases online, ask the AI assistant | Cases to handle, assigned tasks, notifications |
| ![My cases: counts by status, due dates](docs/images/citizen-ho-so.jpg) | ![Operations center: daily figures from the ledger](docs/images/commune-bao-cao.jpg) |
| Track progress and due dates, add missing documents | Operations center: figures per day, per step, overdue |

| System administration portal (http://localhost:3001) | |
| --- | --- |
| ![Administration overview: organizations, system-wide activity, data sources and quality](docs/images/admin-tong-quan.jpg) | ![System status: each core service checks itself](docs/images/admin-tinh-trang.jpg) |
| Organizations, system-wide activity, data sources and quality | Status of each core service, rechecked every 30 seconds |
| ![Business modules in English: module names, organization types and catalogs from the core translations](docs/images/admin-goi-en.jpg) | ![AI agents in English: core and module agents](docs/images/admin-tac-tu-en.jpg) |
| Business modules (English): module texts come from the core translations | AI agents with human approval, from the core and from each module |
| ![Quality center: process analysis from the ledger, mean time and P90](docs/images/admin-kiem-dinh.jpg) | ![Administrative units catalog: 34 provinces, 3,321 communes, lookup and mapping](docs/images/admin-dia-gioi.jpg) |
| Quality center: observed process, workload simulation, agents, equipment, test evidence | Administrative units: lookup, old-address mapping, organization links |

| Open data and software information (citizen portal) | |
| --- | --- |
| ![Administrative units and postal code lookup on the citizen portal, with data attribution](docs/images/citizen-dia-gioi.jpg) | ![Footer: version, Apache-2.0 license, source code, team, data source](docs/images/citizen-chan-trang.jpg) |
| New administrative units, postal codes, old-to-new address mapping | Footer: version, license, source code link, team ASET_1 |

## Architecture

```mermaid
flowchart LR
  subgraph T2["Tier 2 · apps/"]
    citizen["Citizen portal"]
    commune["Staff screen"]
    admin["Admin portal"]
  end
  subgraph T1["Tier 1 · core/"]
    gw["API gateway<br/>APISIX"]
    idp["Identity<br/>Keycloak"]
    rest["Data API<br/>PostgREST"]
    orch["Orchestration<br/>orchestrator"]
    files["File service"]
    av["ClamAV<br/>malware scan"]
    lake["Data lake<br/>Parquet, DuckDB"]
    ai["AI gateway"]
    acc["Accounts<br/>accounts"]
    db[("PostgreSQL<br/>RLS, ledger")]
    flow["Flowable<br/>BPMN"]
    s3[("SeaweedFS<br/>S3")]
    llm["Ollama<br/>internal network"]
    ocr["OCR<br/>Tesseract"]
  end
  subgraph T3["modules/"]
    m["xa · doanh-nghiep · quan-ly-thiet-bi<br/>SQL, BPMN, roles, knowledge, translations"]
  end
  T2 -->|JWT| gw
  gw -. checks token .-> idp
  gw --> rest & orch & files & lake & ai & acc
  orch & files & lake & ai --> rest --> db
  orch --> flow
  files --> av
  files & lake --> s3
  ai --> llm & ocr
  acc --> idp
  m -. loaded at startup .-> T1
```

| Folder | Contents |
| --- | --- |
| `core/` | Tier 1: services and APIs, no user interface |
| `apps/citizen` | Citizen portal (Nuxt 3): procedure lookup, submitting and tracking cases, document wallet, AI assistant ([README](apps/citizen/README.md)) |
| `apps/commune` | Staff screen (Nuxt 3): case handling, task assignment, operations center; device pages when the organization uses the `quan-ly-thiet-bi` module |
| `apps/admin` | System administration portal (Nuxt 4, Vietnamese / English): organizations by type, modules, ledger, agents, monitoring; each module's configuration catalogs (commune module: administrative procedures; enterprise module: leave types) built from the module's manifest |
| `modules/` | Business modules; each declares SQL, BPMN, scheduled jobs, roles, knowledge and translations in `module.json` |
| `packages/` | User interface and authentication code shared by the applications |

Applications live in `apps/`, outside module folders, because one application can serve several modules.
Applications call the core only through the API gateway; per-organization permissions are decided by RLS in
PostgreSQL, so bypassing the interface still cannot read another organization's data. System administrators configure
organizations and procedures but cannot read case contents. Core and module boundaries:
[docs/LOI_DUNG_CHUNG.md](docs/LOI_DUNG_CHUNG.md) (Vietnamese).

### Core services

| Compose service | Component | Role |
| --- | --- | --- |
| `identity`, `identity-setup` | Keycloak | SSO, MFA (TOTP), accounts per organization and role |
| `gateway` | Apache APISIX | `/rest`, `/workflow`, `/files`, `/lake`, `/accounts`, `/ai` (JWT checked), `/public` (anonymous), `/docs` |
| `db`, `rest` | PostgreSQL 17 + pgvector, PostgREST | Structured data, generated API, per-organization RLS, translations (`api.i18n_bundle`) |
| `workflow-engine`, `orchestrator` | Flowable, Node.js | BPMN workflows, scheduled jobs for every module |
| `storage`, `files` | SeaweedFS, Node.js | S3 storage for documents; format checks, SHA-256 ([core/files](core/files/README.md)) |
| `antivirus` | ClamAV | Scans every upload for malware before storing it; if scanning is unavailable, the upload is rejected |
| `lake` | Python, DuckDB | Data lake: copies closed days to Parquet, historical analysis ([core/lake](core/lake/README.md)) |
| `accounts` | Node.js | Staff account management through Keycloak ([core/accounts](core/accounts/README.md)) |
| `ai`, `ai-gateway`, `ai-models` | Ollama, Node.js | Hybrid full-text + vector search, citation selection, explanations for agents ([core/ai](core/ai/README.md)) |
| `ocr` | Tesseract | Text recognition on document images (Vietnamese), internal network only |
| `api-docs` | Swagger UI | Core API documentation with try-it-out ([core/api-docs](core/api-docs/README.md)) |

AI runs in a Docker network with no route to the Internet; no external AI API is called. The default models
`qwen3:1.7b` and `bge-m3` (Apache-2.0 and MIT licenses) are not stored in the repository; `make up` downloads them on
the first run (about 2.6 GB).

## Requirements mapping

**Tier 1 – Headless core (PaaS)**

| Capability | How it is met | Source code | Check |
| --- | --- | --- | --- |
| Identity and security | SSO, MFA with TOTP (Keycloak); `make secrets` generates random secrets; malware scanning of uploads; Ed25519 signatures on ledger checkpoints, with the key outside the database. No HSM yet | `core/identity`, `core/ops`, `core/files`, `core/db/init/15-ky-so-so-ghi-nhan.sql` | `make test` |
| Network edge and multi-tenancy | APISIX checks JWT on every route; RLS isolates organizations; ID numbers, phone numbers and e-mail addresses are masked before reaching the AI | `core/gateway`, `core/db/init`, `core/ai` | `make test`, `make test-sql` |
| Translation and localization | Shared translation service in the core: supported languages (Vietnamese by default, English), per-module translations loaded from the `i18n` key of `module.json`, `/public/rpc/i18n_bundle` for every application, unknown languages fall back to Vietnamese; the module SDK reports missing keys; bilingual administration portal. The citizen portal and staff screen are still Vietnamese only | `core/db/init/18-ban-dia-hoa.sql`, `modules/*/i18n`, `core/sdk`, `apps/admin/app/locales` | `make test-platform`, `make test-sdk` |
| Structured data | PostgREST generates APIs with row-level RLS; procedure versioning; device time series; operations figures `api.ops_summary` | `core/db`, `core/rest`, `modules/*/db` | `make test-platform` |
| Unstructured data | S3 storage, file service with SHA-256; full-text and vector indexes; forms generated from procedure packs | `core/files`, `core/db/init/10-tri-thuc.sql`, `modules/xa/packs` | `make test` |
| Workflow and automation | Flowable BPMN for every module; scheduled jobs declared in `module.json`; bulk import of procedure packs | `core/orchestrator`, `modules/*/bpmn` | `make example-enterprise` |
| Operations and monitoring | Hash-chained ledger with signed checkpoints; `X-Request-Id` trace IDs set at the gateway and logged with errors in every service; Prometheus, Grafana, Alertmanager; CI rebuilds from source; backup and restore; GitOps pulls from Git and self-heals services | `core/db/init/05-so-ghi-nhan.sql`, `core/gateway`, `core/monitoring`, `core/backup`, `core/ops` | `make test`, `make monitoring-test`, `make gitops-test` |
| Communication | In-app notifications shared by the core (per organization, role, recipient); real time (LISTEN/NOTIFY → SSE); MQTT for devices | `core/db/init/13-thong-bao.sql`, `apps/*/server/api/live.get.ts`, `modules/quan-ly-thiet-bi` | `make test-platform`, `make iot-test` |

**Tier 2 – H-P-D-I spaces, and Tier 3**

| Space | How it is met | Source code |
| --- | --- | --- |
| H – Digital people | Citizen portal, staff screen, task assignment, appointments, internal knowledge | `apps/citizen`, `apps/commune` |
| P – Digital processes | Administrative procedures, leave requests, device incident handling with BPMN; forms that check for mistakes | `modules/*/bpmn`, `modules/xa/packs` |
| D – Digital data | Operations center (core figures + per-module charts) with data sources and quality; long-term history from the data lake; verifiable ledger | `apps/commune/pages/bao-cao`, `core/db/init/12-dieu-hanh.sql`, `core/lake` |
| I – Digital intelligence | Full-text and vector search, RAG assistant that always cites sources; AI agents with human approval (the core has a built-in progress-tracking agent for every module, modules add their own; administration and monitoring page for agents); document OCR; locally run models | `core/ai`, `core/ocr`, `core/db/init/14-tac-tu.sql`, `apps/admin/app/pages/tac-tu.vue` |
| Tier 3 | Plug-in business modules: commune, enterprise, device management; modules define their own organization types, configuration catalogs and translations, and the administration portal builds their pages; module SDK | `modules/`, `core/sdk`, `core/db/init/16-danh-muc.sql` |

**The four design principles of the contest**

| Principle | Approach | Check |
| --- | --- | --- |
| (i) Separate functions by data lifecycle and velocity | Transactions run on PostgreSQL; the core copies data of closed days to Parquet in S3 storage (data lake, with SHA-256 and row-count reconciliation) and analyzes history with DuckDB on that storage ([core/lake](core/lake/README.md)); modules declare their own datasets with the `lake` key. The device module also moves expired sensor events out of PostgreSQL | `make test-platform`, `make lake-export`, staff Reports page |
| (ii) Converge administrative (IT) and operational (OT) data | Virtual sensors → MQTT → digital twin → anomalies open a BPMN workflow for staff (`make iot-scenario`) | `make iot-test`, `make iot-sql-test`, `make iot-smoke` |
| (iii) Data governance: lineage, provenance, quality | The hash-chained ledger records where each change came from, and signed checkpoints prevent rewriting the whole chain; every aggregate report carries its ledger basis, data lineage (source and filters) and automated quality checks; personal data access log; retention periods | `make test-platform`, "Data sources and quality" on the Reports page |
| (iv) Zero-Trust security tied to GitOps | JWT at the gateway, RLS in the database; every file enters through a single core entry point and is scanned for malware (ClamAV, always on, uploads rejected if scanning fails); infrastructure declared in `docker-compose.yml`, CI checks every pull request; the server pulls versions from Git (release tags), backs up before updating, rolls back on failure, reports manual edits, and restarts stopped or unhealthy services every 5 minutes (`make gitops-install`, [core/ops](core/ops/README.md#tự-cập-nhật-theo-git-gitops)) | `make test` (EICAR file blocked), `make gitops-test`, `make heal` |

## Quick start

### System requirements

Docker Engine and Docker Compose (or Podman with a compatible Compose), GNU Make, Git, Python 3 (3.12 recommended).
An x86-64 or ARM64 machine; no GPU needed.

- **Linux:** Docker Engine and Docker Compose.
- **macOS:** Docker Desktop and `make` from the Xcode Command Line Tools.
- **Windows:** Docker Desktop with WSL2 (Ubuntu) integration; run the Makefile in a Linux terminal.

When building Nuxt directly, use Node.js 22.22.3 as pinned in `core/ops/.nvmrc`. CI checks native builds and container
images separately. See the [cross-platform build guide](docs/CROSS_PLATFORM.md) (Vietnamese) for manifest checks,
clean builds and known limits.

| | Minimum | Recommended |
| --- | --- | --- |
| CPU | 4 cores (AI answers in about 5 seconds) | 8 cores (about 3 seconds) |
| RAM | 8 GB | 16 GB (with monitoring and IT/OT enabled) |
| Free disk | 25 GB | 40 GB |

Measured while running `make test`: services use about 6.3 GB of RAM (AI 3.2 GB, ClamAV 1 GB, Keycloak 0.8 GB,
Flowable 0.4 GB). Monitoring adds 0.5 GB. Docker Desktop (Windows, macOS): give Docker at least 8 GB of memory.

### Installation

```bash
git clone https://github.com/trangtho/commune-os.git
cd commune-os
make secrets   # create .env, generate every secret randomly, print the system administrator password
make up        # build from source, start, run migrations, wait for every service (first run about 20 minutes)
make demo      # (optional) simulated data for the installed modules: 2 communes, Company A, accounts, sample cases
```

The first `make up` pulls container images, builds the three applications and downloads the AI models (about
2.6 GB); later runs take a few minutes. The command prints the services it is waiting for, then "Các dịch vụ đã sẵn
sàng." ("All services are ready.").

| Interface | Address |
| --- | --- |
| Citizen portal | http://localhost:3000 |
| System administration portal | http://localhost:3001 |
| Staff screen | http://localhost:3002 |
| Core API documentation | http://localhost:9080/docs/ |
| Keycloak | http://localhost:8080 |

After every `git pull`, run `make up` again: it stops if `.env` lacks a new variable (`make check-env` names it) and
restarts the services that run straight from source. If port 5432 is taken, change `POSTGRES_PORT` in `.env`. If
signing in right after boot reports that the identity system is starting, wait about a minute for Keycloak.

### Accounts

A fresh install has only the **system administrator** account (`COMMUNEOS_ADMIN_USERNAME`, `COMMUNEOS_ADMIN_PASSWORD`
in `.env`). The administrator creates organizations together with their leaders; leaders create staff accounts;
citizens register themselves at `/dang-ky`. New accounts must change their temporary password at first sign-in. Guide:
[docs/QUAN_LY_NHAN_VIEN.md](docs/QUAN_LY_NHAN_VIEN.md) (Vietnamese).

`make demo` creates the following accounts through that same process, with the shared password `DEMO_PASSWORD`
(default `Demo@2026!`), for development machines only:

| Username | Organization | Role | Used in |
| --- | --- | --- | --- |
| `lanhdao.xa-a`, `lanhdao.xa-b` | `xa-a`, `xa-b` | Leader | Staff screen, managing the commune's staff |
| `canbo.xa-a`, `canbo.xa-b` | `xa-a`, `xa-b` | Officer | Staff screen |
| `congdan.demo` | `xa-a` | Citizen | Citizen portal |
| `congdan.khac` | `xa-b` | Citizen | Citizen portal, data isolation test |
| `giamdoc.cong-ty-a`, `truongphong.cong-ty-a`, `nhanvien.cong-ty-a` | `cong-ty-a` | Director, head of department, employee | Enterprise module through the API documentation page (http://localhost:9080/docs/, Authorize button), administration portal |

## Tests

| Command | Scope |
| --- | --- |
| `make test` | 62 checks through the API gateway: organization isolation, workflows, files, accounts, citizen portal, operations center, AI, agents, OCR, signatures (runs `make demo` first) |
| `make test-platform` | The core without the commune module: organizations, installed modules, translations, ledger, workflows, reports with lineage, data lake |
| `make example-enterprise` | The enterprise module on the same core, through the API gateway |
| `make test-sql` | Every RLS and permission test in SQL (ROLLBACK) |
| `make test-citizen`, `make test-commune` | Unit tests of the two applications |
| `make e2e-citizen` | User interface tests with Playwright, run in Docker |
| `make test-architecture` | Architecture contract: applications call the core only through the gateway, shared code stays in sync, module texts come from the core translations |
| `make test-competitive`, `make test-advantages` | Extended capabilities, analysis and quality assurance (no Docker needed) |
| `make test-administrative-data` | Administrative units data: sources, consistent codes, identical SQL regeneration |
| `make test-sdk`, `make module-validate` | Module SDK, `module.json` of every module (including translations) |
| `make monitoring-test`, `make iot-test`, `make iot-sql-test` | Monitoring configuration; IT/OT module |
| `make gitops-test` | GitOps: updates by tag, rollback on failure, detection of manual edits (simulated Git repository) |
| `make format-check` | Code formatted according to `.prettierrc.json` (`make format` to format) |
| `reuse lint` | License headers of every file |

CI rebuilds everything from source (except AI models) and runs the commands above on every pull request. `make help`
lists every command.

## Configuration and deployment

All configuration lives in `.env`, with every variable explained in [.env.example](.env.example); no source code
changes are needed.

| Task | How |
| --- | --- |
| Local network, HTTPS (Caddy obtains certificates automatically), another reverse proxy | [core/ops](core/ops/README.md) |
| Rotate secrets, update versions | [core/ops](core/ops/README.md#bí-mật-trong-env) |
| Backup and restore | `make backup`, `make restore BACKUP=...` ([core/backup](core/backup/README.md)) |
| Self-healing | `make heal`: recreates stopped or missing services, restarts services failing their healthcheck |
| Automatic updates from Git (GitOps) | `make gitops-install` on the server ([core/ops](core/ops/README.md#tự-cập-nhật-theo-git-gitops)) |
| System monitoring | `make monitoring-up`: Prometheus, Grafana (http://localhost:3300), Alertmanager. Grafana listens on 127.0.0.1 only; from another machine use an SSH tunnel and set `GRAFANA_PUBLIC_URL` |
| Simulated IT/OT | `make iot-up`: MQTT broker, worker, virtual devices ([device management module](modules/quan-ly-thiet-bi/README.md)) |
| Choose business modules | `COMMUNEOS_MODULES=xa,doanh-nghiep`; leave it empty to run the core only |

By default the HTTP ports listen only on `127.0.0.1`, and sign-in cookies are `Secure` and `HttpOnly`. The demo build
(`DEMO_MODE=true`, simulated data) must not be exposed to the Internet; a real deployment sets `DEMO_MODE=false`, uses
HTTPS and does not run `make demo`. Do not enter real personal data into the demo.

## Extending

- **Add a procedure:** copy `modules/xa/packs/_template/`, edit `pack.yaml`, import it in the administration portal
  (Business modules → Administrative procedures), then open it for each commune.
- **Add a business module:** `make module-create NAME=module-name [KIND="School"]` generates a skeleton that runs
  right away (SQL with RLS, BPMN, a sample catalog, `module.json`, an English translation `i18n/en.json`, tests,
  `demo.sh` sample data; `KIND` if the module defines its own organization type). Add the module name to
  `COMMUNEOS_MODULES`, check it with `make module-validate NAME=module-name`, then run `make up` and `make demo`.
  Services specific to the module (if any) go in `modules/module-name/compose.yml` and are built only when the module
  is installed. Example: [modules/doanh-nghiep](modules/doanh-nghiep/README.md); guide:
  [docs/LOI_DUNG_CHUNG.md](docs/LOI_DUNG_CHUNG.md#thêm-nghiệp-vụ-mới) (Vietnamese).
- **Translate a module:** list the translation files in the `i18n` key of `module.json`
  (`{ "en": "i18n/en.json" }`). Keys follow the manifest structure (`title`, `catalogs.<name>.title`,
  `agents.<name>.title`...), plus free keys `ledger.<action>`, `status.<code>`, `ui.<...>`. `make module-validate`
  reports misspelled and missing keys; the core serves them at `/public/rpc/i18n_bundle`.
- **Build a new application:** add a folder in `apps/` and call the API through the gateway; the API list is at
  http://localhost:9080/docs/.

## Roadmap

| Area | Next steps |
| --- | --- |
| Security | Ledger signing key in an HSM (PKCS#11, SoftHSM on servers without hardware); dedicated service accounts for IT/OT workers |
| Operations | OpenTelemetry distributed tracing continuing the `X-Request-Id` trace ID; GitOps status in the administration portal |
| Network edge | Move the citizen portal, staff screen and core error messages to the core translation service (the administration portal and the module contract already use it) |
| H-P-D-I spaces | Kanban board and calendar for staff; mobile app (PWA) for field staff; WebGIS maps; digital twins following NGSI-LD |
| Tier 3 | More domain modules (health, education, manufacturing) with `make module-create`; a community module registry sharing the `module.json` contract |
| Community | Semantic versioning, an SBOM with every release; contributions through pull requests ([CONTRIBUTING.md](CONTRIBUTING.md)) |

## Documentation

Most documents are in Vietnamese.

| Document | Contents |
| --- | --- |
| [docs/](docs/README.md) | Documentation index |
| [docs/LOI_DUNG_CHUNG.md](docs/LOI_DUNG_CHUNG.md) | Core and module boundaries, the `module.json` contract |
| [docs/PORTAL_ARCHITECTURE.md](docs/PORTAL_ARCHITECTURE.md) | Architecture of the three applications: sessions, calling the core through the gateway |
| [core/README.md](core/README.md) | Core services |
| [apps/citizen/README.md](apps/citizen/README.md) | Citizen portal: features, AI assistant, optional integrations |
| [core/ops/README.md](core/ops/README.md) | Server installation, HTTPS, secrets, monitoring |
| [DEPENDENCIES.md](DEPENDENCIES.md) | Third-party components, versions, licenses |

## Contributing

- Bug reports and proposals: [Issues](https://github.com/trangtho/commune-os/issues)
- Contribution process: [CONTRIBUTING.md](CONTRIBUTING.md) · Code of conduct: [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)
- Reporting security vulnerabilities: [SECURITY.md](SECURITY.md)
- Change history: [CHANGELOG.md](CHANGELOG.md)
- Contributors: [Contributors](https://github.com/trangtho/commune-os/graphs/contributors)

## License

Released under the [Apache License 2.0](LICENSE): you may use, modify and redistribute it, including for commercial
purposes, provided you keep the copyright and license notices. Every file carries an SPDX header; files that cannot
hold comments (JSON, images) are declared in [REUSE.toml](REUSE.toml). Third-party components are obtained through
official container images or package managers, with pinned versions and unmodified source code:
[DEPENDENCIES.md](DEPENDENCIES.md).
