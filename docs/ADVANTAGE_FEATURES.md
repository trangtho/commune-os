<!--
SPDX-FileCopyrightText: 2026 CommuneOS Contributors
SPDX-License-Identifier: Apache-2.0
-->

# Năng lực khác biệt 9–14

Bản mở rộng nối tiếp `docs/COMPETITIVE_FEATURES.md`. Giữ ranh giới Core/Apps/Modules, không thêm dịch vụ hay dependency bắt buộc; migration chạy khi `make up`. Các giao diện mới dùng API qua BFF và token hiện có. Không cần sửa `.env` nếu đã bật gói thiết bị. Không sử dụng dữ liệu cá nhân để minh họa.

| Hạng mục | Hiện thực | Giới hạn |
| --- | --- | --- |
| 9. Hệ sinh thái module | `core/analytics/module_probe.py`: sinh gói ở thư mục tạm, kiểm tra mọi manifest, đối chiếu SHA-256 cây core trước/sau | Không cài hoặc gỡ gói trên máy đang chạy; kiểm thử tích hợp sinh gói có sẵn trong job `chi-loi` |
| 10. IT/OT | `api.iot_risk_priority`, tác tử `uu-tien-thiet-bi` mỗi 5 phút; lãnh đạo duyệt, kiểm tra lại rủi ro, dùng thông báo lõi | Điểm quy tắc, không dự đoán xác suất hỏng hoặc điều khiển thiết bị thật |
| 11. Process Mining | `api.analysis_process` từ ledger theo ngày đã khép; P90, trung bình, tần suất cạnh và chu kỳ đủ đầu/cuối; `process_model.py` sàng lọc cạnh BPMN ngoại tuyến | Ledger chứa sự kiện ngoài workflow, chưa có định danh phiên bản BPMN bất biến; không tuyên bố kiểm chứng conformance đầy đủ |
| 12. Điều phối tác tử | `api.analysis_agent_queue` nhóm ứng viên chồng lấn theo đơn vị + ref; quản trị thấy tổng hợp, lãnh đạo xem nhóm của mình và lọc các đề xuất đã tải | So sánh số nội dung hành động khác nhau; cùng ref không chứng minh mâu thuẫn; không tự duyệt hoặc tự hủy đề xuất. Danh sách hiện có giới hạn 100 đề xuất |
| 13. Mô phỏng tải | 28 ngày lịch đã khép, trung bình lượt gửi, so sánh 7 ngày hiện trạng và thêm 1 người | Nhập thủ công tồn ban đầu/năng suất; MAE kiểm tra 7 ngày cuối nếu có đủ lịch sử; chưa đo trên dữ liệu vận hành thực, không dự báo SLA hay nhân lực tối ưu |
| 14. Quality Center | `/kiem-dinh-he-thong` trên Admin Portal: API phân tích trực tiếp, nhập báo cáo JSON CI/cục bộ, liên kết công cụ hiện có | Báo cáo không ký, không xác minh nguồn, không coi các mục chưa chạy là đạt |

## Chạy kiểm thử cục bộ

Node theo `core/ops/.nvmrc`, Python 3.12. Từ gốc repo:

```sh
python3 core/analytics/module_probe.py
python3 -m unittest discover -s core/analytics -p 'test_*.py' -v
node --experimental-strip-types --test core/tests/workload.test.mjs
node core/sdk/module-sdk.mjs validate
make format
make format-check
python3 core/analytics/quality.py --output data/quality-report.json
```

Chọn tên báo cáo chưa tồn tại. Mục `passed` nghĩa là **lệnh kiểm tra có exit code 0**, không có nghĩa mọi bài test trong lệnh đều chạy; `not_run` là chưa có kết quả. Báo cáo có commit, trạng thái dirty và môi trường, không nhúng log/thông tin xác thực. CI xuất artifact `communeos-quality-report`. Mở Admin Portal `/kiem-dinh-he-thong`, chọn tệp JSON để xem; không tải tệp lên máy chủ.

## Nghiệm thu trên bản demo riêng

Không chạy SQL fixture trên cơ sở dữ liệu production. Bảo đảm Docker hoạt động, sao lưu trước khi cập nhật; không xóa volume.

```sh
make check-env
make up
make doctor
# Chỉ chạy khi DB là bản demo; test ROLLBACK các thay đổi fixture.
docker compose exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB"' < core/tests/analysis.sql
# Gói quan-ly-thiet-bi phải được cài.
docker compose exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB"' < modules/quan-ly-thiet-bi/tests/risk.sql
make test-platform
make iot-smoke
```

Tại Admin Portal, mở **Giám sát hệ thống → CommuneOS Quality Center**. Chọn đơn vị đã bật gói thiết bị. Màn hình cán bộ `/thiet-bi` và `/tac-tu` hiển thị ưu tiên và nhóm chồng lấn khi đăng nhập lãnh đạo. Nhấn làm mới để đọc số liệu mới. Thiết bị thiếu telemetry hiện lý do thiếu dữ liệu, không được coi là khỏe. Chạy kịch bản IT/OT hiện có trên demo, kiểm tra đề xuất tác tử, duyệt trên màn hình tác tử và kiểm tra thông báo/sổ ghi nhận. Không tự động đổi trạng thái quy trình.

### Công thức IT/OT

Điểm tối đa 100: vượt ngưỡng với dữ liệu mới +55, mất kết nối +45, xu hướng tăng dự kiến chạm ngưỡng theo chênh lệch hai cửa sổ 5 phút +25 (ít nhất 6 mẫu, có dữ liệu hai cửa sổ, ngưỡng lớn hơn giá trị chuẩn), sự cố mở +15, mở trên 30 phút +10. Tác tử đề xuất khi ≥45. Thao tác duyệt kiểm tra lại điểm, đơn vị, gói và quyền lãnh đạo; điểm không còn đủ thì từ chối. Không xem đây là dự báo xác suất hỏng.

### Minh chứng cắm module

Script kiểm tra SDK tạo gói nhưng không chứng minh chạy runtime. Job `chi-loi` trong CI hiện đã có kịch bản cài gói sinh từ SDK. Trên demo độc lập có thể chạy `make module-create NAME=minh-chung-thu TITLE="Gói thử nghiệm"`, `make module-validate`, khai báo gói mới trong `COMMUNEOS_MODULES`, `make up`, `make demo`, `sh modules/minh-chung-thu/test.sh`. Gỡ gói bằng cấu hình trên demo và chạy `make up`; lõi giữ dữ liệu nghiệp vụ. Không tự thay đổi `.env` trên môi trường đang dùng.

### So khớp BPMN ngoại tuyến

Chuẩn bị JSON mảng các trace của **cùng mô hình và phiên bản**, mỗi trace là danh sách ID trạng thái đã quan sát (không chứa mã hồ sơ hoặc tên người). Ví dụ tổng hợp mô phỏng:

```json
[["submitted", "acknowledged", "assigned", "resolved", "approved"], ["submitted", "approved"]]
```

Lưu vào `data/traces.json`, rồi chạy:

```sh
python3 core/analytics/process_model.py modules/quan-ly-thiet-bi/bpmn/quan-ly-thiet-bi.bpmn20.xml quan-ly-thiet-bi-duyet data/traces.json
```

Kết quả chỉ so cạnh quan sát với khả năng đi qua các node trung gian. Không kiểm tra điều kiện gateway, đồng thời, event/timer hay token replay. Không suy ra lỗi quy trình từ dữ liệu trộn phiên bản hoặc hành động không biết.

## Quyền và tính riêng tư

Các RPC phân tích chỉ mở cho `commune-app` có vai trò quản trị hoặc lãnh đạo đơn vị đang hoạt động. Lãnh đạo không được chọn đơn vị khác. Quản trị nhận số tổng hợp không có ID hồ sơ/actor/ghi chú. API rủi ro yêu cầu gói thiết bị được bật. Hàm phát hiện của tác tử không được cấp EXECUTE cho người dùng. Chỉ số tổng hợp có thể chứa lịch sử của gói đã gỡ (ledger giữ lịch sử), không phải số liệu trạng thái hiện tại. Giữ giới hạn 90 ngày và 50 cạnh phổ biến để giới hạn tải; kiểm thử SQL/hiệu năng trước production.

## Các phần cần nghiệm thu tiếp

Build ba portal, Prettier, REUSE, SQL và E2E thực tế, thử khóa/tắt gói và dữ liệu lỗi, benchmark trên thiết bị mục tiêu, xem xét từ điển đa ngôn ngữ của main. UI mới hiện dùng tiếng Việt; không thay thế từ điển i18n có sẵn. Không tuyên bố mô hình dự báo đã được huấn luyện hoặc 6 năng lực đã nghiệm thu production.
