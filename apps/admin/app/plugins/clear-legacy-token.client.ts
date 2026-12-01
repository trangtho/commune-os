// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
export default defineNuxtPlugin(() => {
  sessionStorage.removeItem('communeos-admin-token')
})
