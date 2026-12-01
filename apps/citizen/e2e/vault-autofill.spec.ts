// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
import { test, expect, type Page } from '@playwright/test'
async function signIn(page: Page) {
  await page.goto('/dang-nhap')
  const methods = await (await page.request.get('/api/auth/methods')).json()
  test.skip(!methods.demo, 'Cần tài khoản demo của môi trường test')
  await page.getByLabel('Tên đăng nhập').fill(process.env.E2E_USERNAME || 'congdan.demo')
  await page.getByLabel('Mật khẩu').fill(process.env.E2E_PASSWORD || 'Demo@2026!')
  await page.getByRole('button', { name: 'Đăng nhập', exact: true }).click()
  await expect(page).not.toHaveURL(/dang-nhap/)
}
const png = Buffer.from(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jYOcAAAAASUVORK5CYII=',
  'base64',
)
test('Kho giấy tờ số: tải, tìm kiếm, quản lý phiên bản, lưu trữ và khôi phục', async ({ page }) => {
  await signIn(page)
  await page.goto('/kho-giay-to')
  await expect(page.getByRole('main').getByRole('heading', { name: 'Kho giấy tờ số cá nhân' })).toBeVisible()
  await page.getByRole('button', { name: 'Thêm giấy tờ' }).first().click()
  const name = `Giấy tờ thử nghiệm ${Date.now()}`
  await page.locator('#vault-title').fill(name)
  await page.locator('#vault-category').selectOption('identity')
  await page.locator('#vault-file').setInputFiles({ name: 'kiem-thu.png', mimeType: 'image/png', buffer: png })
  await page.getByRole('button', { name: 'Lưu vào kho' }).click()
  await expect(page.getByRole('status').filter({ hasText: 'Giấy tờ đã lưu thành công' })).toBeVisible()
  await page.getByLabel('Tìm giấy tờ').fill(name)
  const card = page.getByRole('article').filter({ hasText: name })
  await expect(card.getByText('Phiên bản 1')).toBeVisible()
  await card.getByRole('button', { name: 'Lưu trữ' }).click()
  await page.getByLabel('Hiện cả giấy tờ đã lưu trữ').check()
  await expect(card.getByText(/Đã lưu trữ/)).toBeVisible()
  await card.getByRole('button', { name: 'Khôi phục' }).click()
  await expect(card.getByRole('button', { name: 'Phiên bản mới' })).toBeVisible()
})
test('Tự điền chỉ áp dụng khi công dân chọn và xác nhận rà soát', async ({ page }) => {
  await signIn(page)
  await page.goto('/ho-so-ca-nhan')
  await page.locator('#fact-birth-date').fill('1999-04-12')
  await page.locator('#fact-identifier').fill('012345678901')
  await page.getByRole('button', { name: 'Lưu dữ liệu tự khai' }).click()
  await expect(page.getByText('Đã lưu thông tin tự khai.')).toBeVisible()
  await page.goto('/nop-ho-so/ho-kinh-doanh')
  await expect(page.getByText('Gợi ý điền từ hồ sơ cá nhân')).toBeVisible()
  const suggestion = page.getByRole('region', { name: 'Trợ lý tự điền biểu mẫu' })
  await suggestion
    .locator('label')
    .filter({ hasText: 'Số định danh cá nhân người đại diện' })
    .getByRole('checkbox')
    .check()
  await suggestion.getByRole('button', { name: /Áp dụng 1 trường/ }).click()
  await expect(page.locator('#citizen-field-ownerIdentifier')).toHaveValue('012345678901')
  await expect(suggestion.getByText(/Tôi đã kiểm tra lại từng giá trị/)).toBeVisible()
  await expect(suggestion.getByText(/Dữ liệu công dân tự khai/).first()).toBeVisible()
})
