// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
//
// Đa ngôn ngữ của bảng quản trị, không dùng thư viện ngoài: từ điển trong app/locales, lựa chọn lưu trong
// localStorage (khóa communeos-lang). Mặc định tiếng Việt, kể cả khi trình duyệt dùng tiếng Anh: người dùng tự chọn.
// Đổi ngôn ngữ cập nhật <html lang> để trình đọc màn hình đọc đúng giọng.
import { vi, type MessageKey } from '~/locales/vi'
import { en } from '~/locales/en'

export type Lang = 'vi' | 'en'
export const LANGS: Lang[] = ['vi', 'en']
const STORAGE_KEY = 'communeos-lang'
const dictionaries = { vi, en }

function initial(): Lang {
  if (!import.meta.client) return 'vi'
  try {
    const saved = localStorage.getItem(STORAGE_KEY)
    if (saved === 'vi' || saved === 'en') return saved
  } catch {
    // Trình duyệt chặn localStorage: dùng mặc định.
  }
  return 'vi'
}

export function useLang() {
  const lang = useState<Lang>('admin-lang', initial)

  function setLang(next: Lang) {
    lang.value = next
    if (!import.meta.client) return
    document.documentElement.lang = next
    try {
      localStorage.setItem(STORAGE_KEY, next)
    } catch {
      // Không lưu được thì lựa chọn chỉ giữ trong phiên này.
    }
  }

  // t('khoa') hoặc t('khoa', { ten: 'giá trị' }); khóa thiếu trong bản dịch thì dùng tiếng Việt.
  // Số ít, số nhiều (tiếng Anh): {n|organization|organizations} chọn chữ theo tham số n (1 thì số ít).
  function t(key: MessageKey, params: Record<string, string | number> = {}): string {
    const text = dictionaries[lang.value][key] ?? vi[key] ?? key
    return text
      .replace(/\{(\w+)\|([^|}]*)\|([^}]*)\}/g, (_, name: string, one: string, other: string) =>
        Number(params[name]) === 1 ? one : other,
      )
      .replace(/\{(\w+)\}/g, (_, name: string) => (name in params ? String(params[name]) : `{${name}}`))
  }

  return { lang, setLang, t }
}
