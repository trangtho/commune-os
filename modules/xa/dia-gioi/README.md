<!-- SPDX-FileCopyrightText: 2026 CommuneOS Contributors -->
<!-- SPDX-License-Identifier: Apache-2.0 -->
# Danh mục địa giới hành chính Việt Nam / Administrative reference data

Dữ liệu tham chiếu tích hợp trong gói `xa`, tách biệt với danh sách tenant. Không tạo hàng nghìn tenant, không thay đổi RLS, Keycloak hoặc địa chỉ đã xác minh của công dân. Không cần dịch vụ/container mới.

## Nguồn và phạm vi

Nguồn: [Địa Chỉ Việt (diachiviet.com), dữ liệu mở đơn vị hành chính, CC BY 4.0](https://diachiviet.com/du-lieu-mo/). Snapshot dựng 02/11/2026, phản ánh các văn bản có hiệu lực đến 20/09/2026 **theo metadata của nguồn** (không phải xác nhận độc lập văn bản pháp luật). Dữ liệu cũ sử dụng [Thang Le Quoc, MIT](https://github.com/thanglequoc/vietnamese-provinces-database). Giữ thông báo [UPSTREAM-NOTICE](data/UPSTREAM-NOTICE), giấy phép [CC BY 4.0](../../../LICENSES/CC-BY-4.0.txt) và [MIT](../../../LICENSES/MIT.txt). Mã tích hợp Apache-2.0, dữ liệu giữ giấy phép nguồn.

Các tệp CSV và metadata nguyên gốc trong `data/`; `db/02-snapshot.sql` được sinh xác định từ chúng, chuyển mã hóa BOM/CSV thành lệnh COPY và thêm ID phiên bản. 34 tỉnh/thành, 3.321 đơn vị cấp xã, 10.618 dòng đối chiếu. 32 dòng thiếu mã xã cũ; 463 mã có nhiều đích. Giữ tất cả dòng, không tự suy diễn dữ liệu thiếu. Dữ liệu dân số là số liệu đề án sắp xếp, không phải điều tra dân số. Không dùng như chứng nhận pháp lý hoặc địa chỉ đã xác minh.

## Cài đặt

Gói `xa` có sẵn trong cấu hình mặc định. Cài mới bằng `make secrets && make up && make demo`; không cần bật thêm module địa giới. Với bản cài cũ, bỏ tên `dia-gioi-hanh-chinh` khỏi `COMMUNEOS_MODULES` trong `.env`, giữ `xa` và các gói khác đang dùng. Không ghi đè bí mật. `make up` giữ nguyên schema `dia_gioi`, snapshot và liên kết tenant; chuyển đăng ký RPC về gói xã.

- `make module-validate NAME=xa`, `make test-administrative-data`.
- Kênh người dân: `/dia-gioi-hanh-chinh` (trang chủ, Dữ liệu mở, Hồ sơ cá nhân).
- Bảng quản trị: **Gói nghiệp vụ → gói xã → Địa giới hành chính**, hoặc `/don-vi-hanh-chinh`.

Nếu chủ động không cài `xa`, danh mục không được mở qua API; chế độ chỉ lõi vẫn hoạt động. Không tạo tenant hoặc dữ liệu cá nhân tự động.

## API

Gọi JSON bằng `POST /public/rpc/<hàm>` qua APISIX (khách). Với quản trị, dùng `/rest/rpc/<hàm>` bằng token của `commune-app`.

| Hàm | Tham số | Nội dung |
| --- | --- | --- |
| `administrative_dataset_info` | `p_version` (tùy chọn) | Nguồn, giấy phép, SHA-256, số dòng, phiên bản và thống kê |
| `administrative_provinces` | `p_version` | Danh mục cấp tỉnh và số đơn vị cấp xã |
| `administrative_wards` | `p_province`, `p_query`, `p_limit`, `p_offset`, `p_version` | Tìm tên có/không dấu, mã xã hoặc bưu chính; tối đa 100 dòng/trang |
| `administrative_resolve_address` | `p_old_code`, `p_old_name`, `p_old_district`, `p_old_province`, `p_version` | Mã cũ hoặc tên đầy đủ chính xác sau chuẩn hóa, các ứng viên và phạm vi đối chiếu; luôn cần xác nhận |
| `administrative_tenant_links` | Không | Chỉ sys_admin, liên kết tham chiếu của các tenant |
| `administrative_link_tenant` | `p_tenant`, `p_ward`, `p_version` | Chỉ sys_admin, cập nhật liên kết tenant đang hoạt động; `p_ward: null` để gỡ. Ghi sổ ghi nhận |

Ví dụ tra cứu đơn vị mới từ mã cũ `00007`:

```sh
curl -fsS http://localhost:9080/public/rpc/administrative_resolve_address \
  -H 'Content-Type: application/json' -d '{"p_old_code":"00007"}'
```

Trả hai ứng viên `00008` và `00025`, `status: ambiguous`, `requires_confirmation: true`. Với mã bưu chính, gửi `{"p_query":"11120","p_province":"01"}` tới `administrative_wards`. Mã đều là chuỗi. Citizen BFF chỉ cho phép bốn loại truy vấn đã định, không cho chuyển tên RPC tùy ý. Thông tin số nhà/đường khi soạn địa chỉ nằm trên thiết bị cho đến khi công dân chủ động lưu qua API hồ sơ hiện có.

## Cập nhật snapshot

Thay CSV và metadata bằng phiên bản đã xem xét, giữ nguồn/giấy phép tương ứng. Chạy `python3 modules/xa/dia-gioi/scripts/snapshot.py`, xem diff và kiểm tra trước khi commit. Kiểm thử fixture hiện gắn với snapshot 02/11/2026; khi nâng cấp phải rà soát và cập nhật các kỳ vọng cùng PR. `make up` nạp phiên bản mới trong giao dịch, kiểm tra bản đã có khớp dữ liệu trước khi đặt active. Snapshot cũ vẫn còn, API cho truy vấn theo phiên bản. Liên kết cũ được đánh dấu cần xác nhận lại; không tự thay mã. Nếu triển khai mã nguồn cũ chứa snapshot khác, snapshot đóng gói trong mã được đặt lại active.

## Kiểm thử và giới hạn

- `make test-administrative-data`: kiểm tra nguồn, tính nhất quán mã, trường hợp một-nhiều, tạo SQL xác định.
- `make administrative-test`: trên môi trường demo đã cài gói; kiểm tra PostgreSQL bằng ROLLBACK, API công khai, quyền sys_admin, khóa phiên bản và sổ ghi nhận.
- `.github/workflows/administrative-data-tests.yml`: nạp các gói mặc định, thử chuyển đăng ký RPC cũ và chạy migration lần hai, kiểm thử SQL.
- Kiểm tra `make format-check`, Nuxt build và chuyển ngôn ngữ thực tế trên trình duyệt.

Chưa tích hợp tự động định tuyến hồ sơ, đăng ký địa chỉ đã xác minh, OCR hay sửa dữ liệu hồ sơ lịch sử. Admin chỉ thấy ứng viên tenant liên kết cùng địa giới; nghiệp vụ tiếp nhận vẫn tuân theo quy tắc hiện có. Không dùng thống kê dân số để tự động ra quyết định. Chỉ sử dụng theo mục đích tham khảo; nếu địa giới bị chia, dữ liệu không xác định được số nhà thuộc phần nào.
