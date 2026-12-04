// SPDX-FileCopyrightText: 2026 CommuneOS Contributors
// SPDX-License-Identifier: Apache-2.0
// Chỉ chuyển đổi tại thiết bị; API vẫn kiểm tra MIME, chữ ký tệp và giới hạn dung lượng.
// Giữ bộ lọc cũ để iOS có thể cung cấp JPEG qua bộ chọn ảnh.
// HEIC/HEIF vẫn được xử lý dự phòng nếu trình duyệt trả về định dạng gốc.
export const DOCUMENT_ACCEPT = '.pdf,.png,.jpg,.jpeg,application/pdf,image/png,image/jpeg'
const MAX_HEIC_PIXELS = 25_000_000
const MAX_BYTES = 5 * 1024 * 1024
const MIME_TYPES = ['application/pdf', 'image/png', 'image/jpeg']

export function isHeic(file: Pick<File, 'name' | 'type'>): boolean {
  return /^image\/hei[cf](?:-sequence)?$/i.test(file.type) || (!file.type && /\.hei[cf]$/i.test(file.name))
}

export function isSupportedHeicSize(width: number, height: number): boolean {
  return (
    Number.isSafeInteger(width) &&
    Number.isSafeInteger(height) &&
    width > 0 &&
    height > 0 &&
    width * height <= MAX_HEIC_PIXELS
  )
}

export async function prepareDocumentFile(file: File): Promise<File> {
  if (file.size < 1 || file.size > MAX_BYTES) throw new Error('Dung lượng giấy tờ phải từ 1 byte đến 5 MB.')
  if (MIME_TYPES.includes(file.type)) return file
  if (!isHeic(file)) throw new Error('Chỉ nhận PDF/JPG/PNG hoặc ảnh HEIC/HEIF có thể chuyển đổi sang JPEG.')
  if (typeof window === 'undefined')
    throw new Error('Cần chuyển ảnh HEIC/HEIF sang JPEG trên thiết bị trước khi tải lên.')
  if (!window.confirm('Ảnh HEIC/HEIF sẽ được chuyển sang JPEG trên thiết bị. Hãy giữ bản gốc. Bạn có đồng ý?'))
    throw new Error('Đã hủy chuyển đổi ảnh.')
  const url = URL.createObjectURL(file)
  try {
    const image = new Image()
    await new Promise<void>((resolve, reject) => {
      const timer = window.setTimeout(() => reject(new Error('Không đọc được ảnh trong thời gian cho phép.')), 15_000)
      image.onload = () => {
        window.clearTimeout(timer)
        resolve()
      }
      image.onerror = () => {
        window.clearTimeout(timer)
        reject(new Error('Trình duyệt không đọc được HEIC/HEIF. Hãy xuất ảnh JPEG trên thiết bị rồi tải lại.'))
      }
      image.src = url
    })
    const width = image.naturalWidth
    const height = image.naturalHeight
    if (!isSupportedHeicSize(width, height))
      throw new Error('Ảnh quá lớn để chuyển đổi an toàn. Hãy xuất JPEG trên thiết bị rồi tải lại.')
    const canvas = document.createElement('canvas')
    canvas.width = width
    canvas.height = height
    const ctx = canvas.getContext('2d')
    if (!ctx) throw new Error('Không thể chuyển đổi ảnh trên trình duyệt này.')
    ctx.fillStyle = '#fff'
    ctx.fillRect(0, 0, width, height)
    ctx.drawImage(image, 0, 0)
    const blob = await new Promise<Blob | null>((resolve) => canvas.toBlob(resolve, 'image/jpeg', 0.92))
    if (!blob || blob.type !== 'image/jpeg' || !blob.size || blob.size > MAX_BYTES)
      throw new Error('Ảnh JPEG sau chuyển đổi không hợp lệ hoặc quá 5 MB. Hãy xuất JPEG phù hợp trên thiết bị.')
    return new File([blob], `${file.name.replace(/\.[^.]+$/, '')}.jpg`, { type: 'image/jpeg' })
  } finally {
    URL.revokeObjectURL(url)
  }
}
