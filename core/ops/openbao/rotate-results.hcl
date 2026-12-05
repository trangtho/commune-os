# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
path "secret/data/communeos/results" {
  capabilities = ["read", "update"]
}
path "auth/token/revoke-self" {
  capabilities = ["update"]
}
