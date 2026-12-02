// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import { defineConfig, devices } from '@playwright/test'
export default defineConfig({
  testDir: './e2e',
  timeout: 90_000,
  expect: { timeout: 15_000 },
  fullyParallel: false,
  retries: 0,
  reporter: 'list',
  use: {
    baseURL: process.env.E2E_BASE_URL || 'http://localhost:3000',
    trace: 'retain-on-failure',
    screenshot: 'only-on-failure',
  },
  // Only the desktop project executes scenarios that mutate shared demo data.
  workers: 1,
  projects: [
    { name: 'desktop-chrome', use: { ...devices['Desktop Chrome'] } },
    { name: 'desktop-firefox', testMatch: '**/compatibility.spec.ts', use: { ...devices['Desktop Firefox'] } },
    { name: 'desktop-webkit', testMatch: '**/compatibility.spec.ts', use: { ...devices['Desktop Safari'] } },
    { name: 'android', testMatch: '**/compatibility.spec.ts', use: { ...devices['Pixel 7'] } },
    { name: 'iphone', testMatch: '**/compatibility.spec.ts', use: { ...devices['iPhone 13'] } },
    { name: 'tablet', testMatch: '**/compatibility.spec.ts', use: { ...devices['iPad Pro 11'] } },
    {
      name: 'small-phone',
      testMatch: '**/compatibility.spec.ts',
      use: { ...devices['Pixel 7'], viewport: { width: 320, height: 568 } },
    },
    {
      name: '4k',
      testMatch: '**/compatibility.spec.ts',
      use: { ...devices['Desktop Chrome'], viewport: { width: 3840, height: 2160 } },
    },
  ],
  // E2E runs against an already running Docker/nuxt stack with seeded demo data.
})
