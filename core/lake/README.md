<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->

# Hồ dữ liệu (`core/lake`)

Dịch vụ của lõi cho nguyên lý phân tách theo vòng đời dữ liệu. PostgreSQL giữ dữ liệu nóng cho giao dịch tác nghiệp.
Dữ liệu của các ngày đã khép sổ được tự chép sang tệp Parquet trong kho S3 của lõi. Phân tích lịch sử đọc các tệp đó
bằng DuckDB, không chạy truy vấn dài hạn trên cơ sở dữ liệu nghiệp vụ.

## Cách chạy

- Mỗi `LAKE_INTERVAL` giây (mặc định 600), dịch vụ hỏi lõi các phân vùng (tập dữ liệu, đơn vị, ngày) cần chép
  (`api.system_lake_pending`). Một phân vùng cần chép khi chưa có trong hồ, hoặc cơ sở dữ liệu nay có nhiều dòng hơn
  bản đã chép (dữ liệu nạp lùi).
- Với mỗi phân vùng: đọc dòng, ghi Parquet nén zstd, lưu vào bucket `communeos-lake` với khóa
  `tenant=<mã đơn vị>/dataset=<tập>/day=<ngày>/<16 ký tự đầu SHA-256>.parquet`, đọc lại để kiểm SHA-256, rồi ghi
  nhận (`api.system_lake_commit`). Lõi từ chối ghi nhận nếu số dòng trong tệp khác số dòng trong cơ sở dữ liệu.
- Dịch vụ gọi lõi qua PostgREST bằng khóa nội bộ `WORKFLOW_TOKEN`, như dịch vụ điều phối. Dịch vụ không có quyền đọc
  thẳng cơ sở dữ liệu.
- Chép ngay một lượt: `make lake-export`.

## Tập dữ liệu

| Tập | Của | Nội dung | Chiều phân tích |
| --- | --- | --- | --- |
| `so_ghi_nhan` | Lõi | Sổ ghi nhận: các bước của mọi gói, kèm mã băm | `action` |
| `xa_ho_so_su_kien` | Gói xã | Các bước của hồ sơ theo thủ tục, lĩnh vực | `event_type` |

Gói thêm tập riêng bằng mục `lake` trong `module.json`:

```json
"lake": [{ "name": "ten_tap", "title": "Tiêu đề", "view": "ten_bang_ao", "dimension": "ten_cot" }]
```

SQL của gói tạo bảng ảo `lake.<view>` có cột `tenant_id uuid` và `ts timestamptz` (thời điểm phát sinh). Không đưa
dữ liệu cá nhân vào tập dữ liệu. Gỡ gói thì tập của gói ngừng chép mới, phân vùng đã chép vẫn tra được.

## API (qua cổng, cần token)

| Đường dẫn | Trả |
| --- | --- |
| `GET /lake/datasets` | Tập dữ liệu, số phân vùng, số dòng, ngày đầu, ngày cuối mà người gọi được xem |
| `GET /lake/<tập>/daily?from=YYYY-MM-DD&to=YYYY-MM-DD` | Số dòng theo ngày, theo đơn vị, theo chiều phân tích (tối đa 400 ngày) |
| `GET /lake/health` | Lần chép gần nhất, lỗi nếu có |

Dịch vụ đọc danh mục phân vùng `api.lake_partitions` bằng chính token của người gọi. Lõi lọc theo đơn vị như sổ ghi
nhận: người của đơn vị chỉ thấy đơn vị mình, quản trị hệ thống thấy mọi đơn vị. Dịch vụ chỉ tải đúng các tệp đó và
kiểm lại SHA-256 với bản ghi của lõi; tệp bị sửa trong kho thì trả 409.

Trang Báo cáo của cán bộ có mục "Lịch sử dài hạn từ hồ dữ liệu" đọc từ API này.

## Kiểm thử

`make test-platform` chép rồi đối chiếu số dòng trong hồ với cơ sở dữ liệu, chạy lại để chắc không chép trùng, kiểm
phân quyền theo đơn vị và sửa thử một tệp để chắc phân tích từ chối.

## Biến môi trường

`REST_URL`, `WORKFLOW_TOKEN`, `S3_ENDPOINT`, `S3_ACCESS_KEY`, `S3_SECRET_KEY`, `LAKE_BUCKET` (mặc định
`communeos-lake`), `LAKE_INTERVAL` (giây, mặc định 600), `LAKE_BATCH` (phân vùng mỗi lượt hỏi, mặc định 100).
