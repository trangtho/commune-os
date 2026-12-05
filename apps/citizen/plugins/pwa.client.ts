// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
export default defineNuxtPlugin(() => {
  if (!window.isSecureContext || !('serviceWorker' in navigator)) return
  // Explicitly disable in Nuxt dev so a cached worker cannot interfere with HMR.
  if (import.meta.dev) return
  const state = useState('pwa-available', () => false)
  void navigator.serviceWorker
    .register('/sw.js', { scope: '/', updateViaCache: 'none' })
    .then(() => {
      state.value = true
    })
    .catch(() => {
      state.value = false
    })
})
