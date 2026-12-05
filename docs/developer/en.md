<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
# English quick start

CommuneOS is a multi-tenant open-core digital transformation platform. Shared services provide identity, authorization, workflow, data, storage, AI and monitoring. Business modules can be enabled per tenant without adding their code to the core.

Use Docker Compose, GNU Make, Git and Python 3. Windows users should use WSL2. On macOS use Docker Desktop.

```sh
git clone https://github.com/trangtho/commune-os.git
cd commune-os
make secrets
make up
make demo
```

Open the citizen, admin and staff portals on ports 3000, 3001 and 3002. Use synthetic demo data only. Preserve local environment configuration and volumes on upgrade.

To scaffold a business module, run `make module-create NAME=mua-sam`, validate with `make module-validate` and test with `make test-sdk`. See the [architecture overview](architecture.md), [feature guide](features.md) and [verification](verification.md). The full technical documentation is primarily Vietnamese; this English page is an entry point, not a full translation.
