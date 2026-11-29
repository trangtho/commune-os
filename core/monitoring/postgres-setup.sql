-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors
-- SPDX-License-Identifier: Apache-2.0
\getenv exporter_password MONITOR_DB_PASSWORD
SELECT 'CREATE ROLE communeos_metrics LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE INHERIT' WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='communeos_metrics') \gexec
ALTER ROLE communeos_metrics INHERIT PASSWORD :'exporter_password';
GRANT pg_monitor TO communeos_metrics;
