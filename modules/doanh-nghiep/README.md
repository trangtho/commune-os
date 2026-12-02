<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0
-->

# modules/doanh-nghiep – Ví dụ doanh nghiệp: duyệt đơn nghỉ phép

Gói nghiệp vụ nhỏ chạy trên cùng lõi CommuneOS với gói nghiệp vụ xã (hoặc chạy một mình, không cần gói xã), để cho
thấy lõi dùng chung được cho tổ chức khác: đơn vị "Công ty A", giám đốc, trưởng phòng và nhân viên, quy trình duyệt nghỉ phép hai bước theo sơ đồ BPMN. Không sửa mã của lõi,
không dùng bảng nào của gói nghiệp vụ xã. Chưa có giao diện; mọi thao tác gọi qua cổng API.

| Tệp | Nội dung |
| --- | --- |
| [`db/nghi-phep.sql`](db/nghi-phep.sql) | Bảng đơn nghỉ phép (schema `nghi_phep`), RLS theo đơn vị, API `api.leave_requests`, `api.leave_request_create` (ghi loại đơn `leave_type` nếu có), `api.set_leave_request_status`; danh mục loại đơn (`api.leave_types`, `api.leave_type_save`, `api.leave_type_set_tenant`); tác tử ưu tiên đơn sắp đến ngày nghỉ |
| [`bpmn/duyet-nghi-phep.bpmn20.xml`](bpmn/duyet-nghi-phep.bpmn20.xml) | Quy trình: nhân viên nộp đơn → trưởng phòng duyệt → giám đốc duyệt; không đồng ý ở bước nào cũng bắt buộc lý do |
| [`module.json`](module.json) | Khai báo gói: tệp SQL, loại đơn vị "Doanh nghiệp" (`tenantKind`), vai trò riêng `truong-phong`, loại đối tượng `leave-requests` cho dịch vụ điều phối và dịch vụ tệp của lõi, tài liệu tri thức, biểu đồ ngày nghỉ theo tháng (`stats`), danh mục "Loại đơn nghỉ phép" trong bảng quản trị (`catalogs`), tác tử (`agents`) |
| [`kb/quy-che-nghi-phep.md`](kb/quy-che-nghi-phep.md) | Quy chế nghỉ phép mẫu, nạp vào kho tri thức của lõi khi cài gói; trợ lý AI trả lời nhân viên theo tài liệu này |
| [`test.sh`](test.sh) | Kiểm thử qua cổng API |
| [`demo.sh`](demo.sh) | Dữ liệu mẫu cho `make demo`: Công ty A, giám đốc, nhân viên, trưởng phòng |

## Chạy

```bash
make up                   # có doanh-nghiep trong COMMUNEOS_MODULES (mặc định có): db-setup nạp db/nghi-phep.sql
make example-enterprise
```

`make example-enterprise` chạy `test.sh`. Lần đầu,
bài kiểm thử tạo qua API của lõi đơn vị `cong-ty-a` ("Công ty A"), giám đốc `giamdoc.cong-ty-a`, nhân viên
`nhanvien.cong-ty-a` và trưởng phòng `truongphong.cong-ty-a` (vai trò `doanh-nghiep:truong-phong`), mật khẩu `DEMO_PASSWORD` (mặc định `Demo@2026!`); các lần sau dùng lại. Kết quả đúng: 18 dòng
`ĐẠT` và dòng cuối `KẾT QUẢ: ĐẠT`. Khi không cài gói xã, hoặc chưa `make demo`, mục cách ly với xã A báo `BỎ QUA`.
Công ty A được tạo với `"modules": ["doanh-nghiep"]`: chỉ dùng gói này, không dùng chức năng của gói xã.

Chạy gói này **không có gói xã** (chỉ lõi): đặt `COMMUNEOS_MODULES=doanh-nghiep` trong `.env` rồi `make up`. Lệnh
không dựng Kênh người dân và màn hình cán bộ xã (ứng dụng của gói xã, profile `xa`). `make demo` chạy
[`demo.sh`](demo.sh) của gói: tạo Công ty A, giám đốc, nhân viên, trưởng phòng. Tài khoản Công ty A không đăng nhập màn hình cán bộ xã
(http://localhost:3002); dùng trang tài liệu API và bảng quản trị như mục dưới.

Bài kiểm thử đi đường thật Keycloak → APISIX → dịch vụ điều phối → Flowable → PostgREST → PostgreSQL:

- tạo đơn vị, giám đốc, nhân viên bằng API tài khoản của lõi; token mang đúng đơn vị;
- giám đốc gán vai trò của gói `doanh-nghiep:truong-phong` cho trưởng phòng, token mang vai trò; vai trò của gói khác bị
  từ chối; nhân viên không gán được;
- nhân viên nộp đơn qua `/rest/rpc/leave_request_create`;
- sơ đồ BPMN trả đúng bước "Chờ trưởng phòng duyệt" và hai nhánh qua `/workflow/leave-requests/<mã>/actions`;
- trưởng phòng duyệt bước đầu; giám đốc không bỏ qua được bước này; trưởng phòng không duyệt thay giám đốc;
- nhân viên không tự duyệt được; gọi thẳng hàm đổi trạng thái (bỏ qua quy trình) bị chặn;
- cán bộ xã A không thấy đơn của Công ty A, Công ty A không thấy hồ sơ của xã nào (khi có gói xã);
- nhân viên đính kèm giấy tờ vào đơn qua dịch vụ tệp của lõi (`/files/leave-requests/<mã>/attachments`); giám đốc tải
  về đúng nội dung; tệp giả định dạng bị từ chối; cán bộ xã A không xem được; đơn đã duyệt không nhận thêm tệp;
- giám đốc duyệt qua quy trình; không đồng ý mà thiếu lý do bị chặn; đơn đã kết thúc không xử lý lại được;
- sổ ghi nhận của lõi ghi đủ các bước (nộp, đính kèm tệp, duyệt), chuỗi băm riêng của Công ty A nguyên vẹn;
- Công ty A chỉ dùng gói doanh nghiệp: không có trong danh sách đăng ký công dân, không thấy thủ tục, không mở được
  thủ tục xã;
- tắt gói cho Công ty A thì không thấy đơn, không nộp được; bật lại thấy lại đơn; không bật được gói chưa cài;
- kho tri thức của lõi: quy chế của gói và tài liệu giám đốc nạp; nhân viên không nạp được; xã A không thấy;
- Trung tâm điều hành của lõi (`/rest/rpc/ops_summary`): giám đốc thấy đơn nghỉ phép theo trạng thái; biểu đồ ngày nghỉ
  đã duyệt của gói (`/rest/rpc/leave_stats_days_by_month`); cán bộ xã A không thấy của Công ty A;
- trợ lý AI (khi có mô hình, không thì báo `BỎ QUA`): nhân viên hỏi quy chế thì trích quy chế của gói, hỏi quy định
  riêng thì trích tài liệu của Công ty A; cán bộ xã A không thấy.

## Xem trên giao diện

Ví dụ chưa có ứng dụng riêng; dùng các giao diện sẵn có của lõi và bảng quản trị.

1. **Trang tài liệu API** http://localhost:9080/docs/:
   - **Authorize** → mục `keycloak`, đăng nhập `nhanvien.cong-ty-a`;
   - chọn đặc tả **Dữ liệu – PostgREST (/rest)** → `POST /rpc/leave_request_create` → Try it out, gửi
     `{"from_date":"2026-12-21","to_date":"2026-12-23","reason":"Về quê"}`, chép mã đơn trả về;
   - `GET /leave_requests`: thấy đơn của mình;
   - **Logout**, Authorize lại bằng `truongphong.cong-ty-a`; chọn đặc tả **Dịch vụ lõi** →
     `POST /workflow/{resource}/{id}/actions` với `resource` = `leave-requests`, `id` = mã đơn,
     thân `{"action":"dept_approved"}`;
   - **Logout**, Authorize lại bằng `giamdoc.cong-ty-a`, gửi `{"action":"approved"}`. Gửi lại lần nữa thì nhận 409;
   - đăng nhập `canbo.xa-a` rồi `GET /leave_requests`: danh sách rỗng (cách ly đơn vị).
2. **Bảng quản trị** http://localhost:3001 (tài khoản quản trị trong `.env`):
   - Đơn vị: có "Công ty A" (`cong-ty-a`) với gói `doanh-nghiep`, cạnh các xã dùng gói `xa`; mở chi tiết để tắt,
     bật gói;
   - Sổ ghi nhận: kiểm tra chuỗi, Công ty A nguyên vẹn; các dòng có mã đơn `NP-...` với bước `submitted`, `dept_approved`, `approved`.
3. **Màn hình cán bộ xã** http://localhost:3002: đăng nhập `giamdoc.cong-ty-a` bị từ chối ("Đơn vị của bạn không dùng
   gói nghiệp vụ xã"), vì màn hình này là ứng dụng của gói xã.

## Gọi thử bằng tay

```bash
NV=$(curl -s -d grant_type=password -d client_id=commune-app -d username=nhanvien.cong-ty-a \
  --data-urlencode 'password=Demo@2026!' http://localhost:8080/realms/communeos/protocol/openid-connect/token |
  python3 -c 'import json,sys; print(json.load(sys.stdin)["access_token"])')
curl -s -H "Authorization: Bearer $NV" -H 'Content-Type: application/json' \
  -d '{"from_date":"2026-12-21","to_date":"2026-12-23","reason":"Về quê"}' http://localhost:9080/rest/rpc/leave_request_create
curl -s -H "Authorization: Bearer $NV" http://localhost:9080/rest/leave_requests
```

Trưởng phòng (`truongphong.cong-ty-a`) rồi giám đốc (`giamdoc.cong-ty-a`) lấy token tương tự và duyệt:
`POST http://localhost:9080/workflow/leave-requests/<mã đơn>/actions` với `{"action":"dept_approved"}` (trưởng phòng),
`{"action":"approved"}` (giám đốc), hoặc `{"action":"rejected","note":"lý do"}` ở bước nào cũng được.

Gán vai trò trưởng phòng cho một nhân viên (giám đốc gọi):
`PUT http://localhost:9080/accounts/staff/<id nhân viên>/roles` với `{"roles":["doanh-nghiep:truong-phong"]}`;
vai trò gán được ở `GET http://localhost:9080/rest/module_roles`.

## Viết gói nghiệp vụ khác

Xem [docs/LOI_DUNG_CHUNG.md](../../docs/LOI_DUNG_CHUNG.md#thêm-nghiệp-vụ-mới).
