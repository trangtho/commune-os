// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import { test, expect, type Page } from '@playwright/test'

async function noHorizontalPageOverflow(page: Page) {
  await expect.poll(() => page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth + 1)).toBe(true)
}

test('Citizen public pages fit the viewport and compact navigation works', async ({ page }) => {
  const response = await page.goto('/')
  expect(response?.ok()).toBeTruthy()
  await expect(page.locator('#citizen-main')).toBeVisible()
  await noHorizontalPageOverflow(page)
  const menu = page.getByRole('button', { name: 'Mở menu', exact: true })
  if (await menu.isVisible()) {
    await menu.click()
    await expect(page.locator('#citizen-mobile-menu')).toBeVisible()
    await page.getByRole('button', { name: 'Đóng menu', exact: true }).click()
    await expect(page.locator('#citizen-mobile-menu')).toHaveCount(0)
  }
  await page.goto('/thu-tuc')
  await expect(page.locator('#citizen-main')).toBeVisible()
  await noHorizontalPageOverflow(page)
  await page.goto('/dang-nhap')
  await expect(page.getByRole('button', { name: 'Đăng nhập', exact: true })).toBeVisible()
  await noHorizontalPageOverflow(page)
})

for (const [name, url] of [
  ['Admin', process.env.E2E_ADMIN_URL],
  ['Commune', process.env.E2E_COMMUNE_URL],
]) {
  test(`${name} login page is usable at this viewport`, async ({ page }) => {
    test.skip(!url, `Set E2E_${name.toUpperCase()}_URL to test the portal`)
    const response = await page.goto(new URL('/dang-nhap', url!).href)
    expect(response?.ok()).toBeTruthy()
    await expect(page.locator('input[type=password]').first()).toBeVisible()
    await noHorizontalPageOverflow(page)
  })
}
