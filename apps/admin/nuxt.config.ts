// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import { readFileSync } from 'node:fs'

// Phiên bản hiện ở chân trang lấy từ package.json (đổi khi phát hành), mã nguồn công khai theo giấy phép Apache-2.0.
const appVersion = JSON.parse(readFileSync(new URL('./package.json', import.meta.url), 'utf8')).version as string
const sourceUrl = 'https://github.com/trangtho/commune-os'

// Địa chỉ cổng APISIX và Keycloak (đổi bằng biến môi trường nếu chạy máy khác).
const gatewayUrl = process.env.GATEWAY_URL || 'http://localhost:9080'

export default defineNuxtConfig({
  compatibilityDate: '2025-07-15',
  devtools: { enabled: true },
  modules: ['@nuxtjs/tailwindcss'],
  // Phông Be Vietnam Pro (OFL-1.1) đóng gói cùng ứng dụng, không tải từ máy chủ ngoài lúc chạy.
  css: [
    '@fontsource/be-vietnam-pro/400.css',
    '@fontsource/be-vietnam-pro/500.css',
    '@fontsource/be-vietnam-pro/600.css',
    '@fontsource/be-vietnam-pro/700.css',
    '~/assets/css/shared-tokens.css',
    '~/assets/css/main.css',
  ],
  // Bảng quản trị chạy hoàn toàn trên trình duyệt (không cần SEO), đơn giản hơn.
  ssr: false,
  app: {
    head: {
      title: 'CommuneOS – Quản trị hệ thống',
      link: [{ rel: 'icon', type: 'image/svg+xml', href: '/images/logo-communeos.svg' }],
    },
  },
  runtimeConfig: {
    // Chỉ dùng phía máy chủ Nuxt (server/api/dang-nhap.post.ts).
    keycloakUrl: process.env.KEYCLOAK_URL || 'http://localhost:8080',
    gatewayUrl,
    monitoringUrl: '',
    sessionSecret: process.env.SESSION_SECRET || '',
    public: {
      // Địa chỉ trình duyệt mở được: màn hình cán bộ xã và trang quản trị Keycloak.
      // Ghi đè lúc chạy bằng NUXT_PUBLIC_COMMUNE_URL, NUXT_PUBLIC_KEYCLOAK_PUBLIC_URL (docker-compose.yml). communeUrl để
      // trống thì trang tự suy ra từ địa chỉ đang mở (useCommuneUrl).
      communeUrl: '',
      grafanaUrl: '',
      keycloakPublicUrl: 'http://localhost:8080',
      appVersion,
      sourceUrl,
    },
  },
})
