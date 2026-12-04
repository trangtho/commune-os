# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
#
# Dịch vụ nhận dạng chữ (OCR) của lõi: Tesseract (Apache-2.0) với dữ liệu tiếng Việt, tiếng Anh từ kho gói Alpine.
# Chạy trong mạng ai-internal (không ra Internet), không lưu tệp: ảnh chỉ nằm trong thư mục tạm tới khi nhận dạng xong.
FROM node:22.22.3-alpine3.22
RUN apk add --no-cache tesseract-ocr tesseract-ocr-data-vie tesseract-ocr-data-eng \
 && tesseract --version | head -1
WORKDIR /app
COPY server.mjs .
USER node
EXPOSE 3000
CMD ["node", "server.mjs"]
