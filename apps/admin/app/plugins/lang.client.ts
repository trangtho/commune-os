// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
// Đặt <html lang> theo ngôn ngữ đã chọn ngay khi bảng quản trị mở.
export default defineNuxtPlugin(() => {
  const { lang } = useLang()
  document.documentElement.lang = lang.value
})
