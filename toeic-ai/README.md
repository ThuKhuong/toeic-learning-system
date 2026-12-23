# TOEIC AI — hiện trạng và bàn giao để tiếp tục phát triển

**Ứng dụng thực tế 08/11/2026:** Hồ sơ đã chuyển sang “Kết quả & hướng luyện tập”: kết quả thật theo Part, tách lượt làm lại, gợi ý ôn bằng quy tắc trên tối đa 20 câu mới gần nhất, so sánh hai nhóm câu mới và kỹ năng có nhãn thật. Không gọi đây là dự đoán ML. Python LightGBM vẫn giữ ở mục thử nghiệm; xác suất theo câu bị ẩn nếu thiếu bằng chứng câu, prior 0,5 không hiện như tỷ lệ lịch sử thật. Xem `AI_CURRENT_STATE.md` để phân biệt mô hình, quy tắc, API, giới hạn và cách kiểm tra. Không train lại hoặc thay artifact trong cập nhật này.

**Dự đoán theo câu 05/11/2026:** đã thêm luồng quan sát dùng bản v3 `history_question_catalog` không có tags: đóng gói artifact/hash, FastAPI batch, tạo đặc trưng từ lịch sử app của người khác, lưu dự đoán trước khi mở bài trong transaction, đối chiếu sau nộp và hiển thị Flutter. Không dùng catalog/ID Riiid cho câu app, không thay dự đoán v2 theo Part, chưa dùng xác suất chọn bài. Xem `APP_QUESTION_PREDICTION.md`. Mô hình v3_full 17 đặc trưng vẫn chưa triển khai trên app; chỉ số 500 người mới không phải chỉ số của bản quan sát này. Các bảng hiện trạng cũ bên dưới cần đọc theo mốc cập nhật của từng phần.

**Tích hợp mô hình 05/11/2026:** Backend complete/results đã gọi Python LightGBM v2 thật sau khi lưu bài, lưu xác suất/đầu vào/hash mô hình theo lượt và hiển thị trong Flutter, có thử lại khi lỗi. Chạy chung bằng `npm run start:ai` từ `toeic_be`; migration `npm run migrate:attempt-ai` đã áp dụng trên DB hiện tại. Xem `../toeic_be/database/ATTEMPT_MODEL_INTEGRATION.md`. Đã kiểm thử HTTP/backend/DB với mô hình Python thật trong schema fixture riêng; chưa xác nhận trực tiếp trên thiết bị và chưa kiểm định chất lượng dự đoán trên người dùng app.

**Bổ sung 05/11/2026:** Đã triển khai nhận xét sau nộp bài theo số liệu, lưu trong `grading_result.feedback` và hiển thị trên Flutter/lịch sử, kèm nút luyện tiếp theo Part. Đây là nhận xét quy tắc mô tả bài vừa nộp, chưa kết hợp dự đoán LightGBM. Không cần migration và không gọi Python trong luồng nộp. Xem `../toeic_be/database/ATTEMPT_FEEDBACK.md`. Các mục trạng thái dưới đây là bản bàn giao ngày 24/10 trừ phần bổ sung.

Cập nhật: **24/10/2026**. Đối chiếu code và báo cáo trong workspace tại thời điểm viết. Đây là tài liệu bàn giao; trước khi sửa tiếp phải kiểm tra trạng thái thực tế, không mặc định dịch vụ còn chạy hoặc database chưa đổi.

## 1. Đề tài và mục tiêu người dùng

**XÂY DỰNG HỆ THỐNG LUYỆN THI TOEIC ỨNG DỤNG AI ĐÁNH GIÁ NĂNG LỰC NGƯỜI HỌC.**

Hệ thống có Flutter dành cho người học, web admin React/Vite, backend Node.js/Express và PostgreSQL. Phần AI dùng **học máy có giám sát**, tự huấn luyện trên Riiid; không dùng chatbot, LLM hoặc Deep Learning.

Người dùng muốn hai chức năng liên quan nhưng khác nhau:

1. Sau khi làm và nộp bài, được nhận xét có căn cứ: Part nào cần luyện thêm, dựa trên bao nhiêu câu và lịch sử nào; có nút luyện tiếp. Không chỉ hiển thị một con số xác suất.
2. Dự đoán khả năng trả lời đúng **câu hỏi tiếp theo cụ thể**, trước khi người học trả lời.

**Hiện đã có v2 dự đoán theo Part sau nộp bài, nhận xét quy tắc theo kết quả thật, v3_full đã train/đánh giá Riiid và bản v3 không tags đã nối vào app ở chế độ quan sát theo câu trước bài.** Chưa kiểm định chất lượng dự đoán trên người dùng app hoặc hiệu quả chọn bài cá nhân hóa. Người dùng cần vừa triển khai vừa được giải thích bằng tiếng Việt, từng bước, dễ hiểu. Không tuyên bố đã hoàn thành đánh giá năng lực chỉ vì API chạy được.

## 2. Tóm tắt trạng thái

| Hạng mục | Trạng thái thực tế |
|---|---|
| Khám phá dữ liệu, thử nghiệm v1 | Đã chạy; giữ bản lưu trong `experiments/sample_v1/` |
| Lấy mẫu 2.000 người mới, chuẩn bị v2 | Đã chạy, còn 1.999 người đủ điều kiện |
| Huấn luyện baseline, Logistic Regression, Random Forest, LightGBM | Đã chạy bằng Python |
| Chọn mô hình theo validation | LightGBM có log-loss thấp nhất ở v2 |
| Đánh giá test v2 | Đã xem và báo cáo; không còn là tập test chưa sử dụng |
| Nạp mô hình, hàm dự đoán, FastAPI | Đã chạy thành công |
| Node.js lấy lịch sử PostgreSQL và gọi Python | Đã kiểm tra thực tế và qua Postman |
| Flutter gọi endpoint Python qua Node.js | Đã sửa code, Dart analyze không có lỗi; chưa có xác nhận kiểm thử trực tiếp trên điện thoại sau lần sửa |
| Lưu dự đoán LightGBM vào DB | Đã có ai_prediction theo Part và question_predictions theo câu trước bài mới |
| Tự đánh giá sau khi nộp bài | Đã nối v2 và nhận xét quy tắc; chưa kiểm định năng lực thực tế |
| Nhận xét “cần luyện thêm Part…” | Đã có nhận xét quy tắc theo kết quả thật; chưa dùng v3 chọn bài |
| Dự đoán phân biệt từng câu hỏi cụ thể | V3_full đã train/đánh giá Riiid; bản không tags chạy quan sát app, cần bằng chứng thống kê câu từ người khác |
| Đánh giá khả năng chuyển từ Riiid sang app | Chưa có thực nghiệm đủ để kết luận |
| Huấn luyện lại tự động | Chưa, hiện chạy script thủ công |

## 3. Bản đồ source và file quan trọng

Các đường dẫn trong phần này tính từ `toeic-ai/`:

| File/thư mục | Vai trò |
|---|---|
| `data/train.csv` | Dữ liệu Riiid gốc, khoảng 5,85 GB; không nạp toàn bộ tùy tiện |
| `data/questions.csv` | Metadata câu hỏi Riiid |
| `src/explore_data.py` | Khám phá 50.000 dòng đầu |
| `src/create_features.py`, `src/train_model.py` | Code thử ban đầu, không phải pipeline v2 hiện hành |
| `src/prepare_data.py`, `src/build_features.py`, `src/train_baseline.py`, `src/evaluate_test.py` | Pipeline mẫu v1 |
| `src/sample_users.py` | Quét CSV hai lần theo chunk, chọn người và lấy toàn bộ lịch sử |
| `src/recover_sample_manifest.py` | Sửa metadata sau lỗi JSON int64 từng xảy ra; không phải bước cần chạy thường xuyên |
| `data/sample_users_v2.json` | Seed, ID người được chọn, tổng dòng; giữ để tái lập mẫu |
| `data/sample_users_v2.json.broken` | Bản metadata lỗi đã giữ để đối chiếu, không dùng làm cấu hình |
| `data/train_users_v2.csv` | Mẫu lịch sử 2.000 người, gồm cả sự kiện bài giảng |
| `src/prepare_data_v2.py` | Lọc câu hỏi, ghép Part, tạo nhóm và chia tập |
| `data/prepared_v2.csv` | Dữ liệu có `group_id` và `split` |
| `src/build_features_v2.py` | Tạo lịch sử trước nhóm, làm trơn, xử lý thời gian thiếu |
| `data/features_v2.csv`, `data/feature_config_v2.json` | Đặc trưng và cấu hình v2 |
| `src/train_baseline_v2.py` | Huấn luyện bốn phương pháp; so sánh trên validation |
| `models/v2/*_v2.joblib` | Pipeline mô hình + tên đặc trưng + cấu hình; không chỉ có trọng số |
| `src/evaluate_test_v2.py` | Nạp mô hình, đánh giá test; `SELECTED_MODEL = "lightgbm"` |
| `reports/v2/` | Báo cáo validation/test, ma trận nhầm lẫn, dự đoán từng dòng và theo Part |
| `src/predictor.py` | Hàm `predict_probability()`, nạp LightGBM một lần khi import |
| `src/predict.py` | Script gọi thử hàm, không tự đọc PostgreSQL |
| `src/api.py` | FastAPI `/health`, `/predict` |

Các file liên quan ở project khác:

- `../toeic_be/src/modules/ai/pythonPrediction.js`: truy vấn lịch sử chủ JWT, gọi Python, kiểm tra phản hồi.
- `../toeic_be/src/modules/ai/routes.js`: đăng ký endpoint mới và các endpoint JS cũ.
- `../toeic_be/server.js`: mount `/api/ai`.
- `../toeic_be/src/modules/tests/attemptService.js`: snapshot câu hỏi, lưu tiến độ, chấm và hoàn tất lượt làm.
- `../toeic_app/lib/ui/ai_assessment_page.dart`: chọn Part và gọi `/ai/me/predict`.
- `../toeic_app/lib/screens/profile_screen.dart`: đường vào màn hình đánh giá từ hồ sơ.
- `../toeic_app/lib/core/api_client.dart`: base URL và đính kèm token.
- `../toeic_be/scripts/testPythonPrediction.js`: kiểm thử client Node → Python bằng mock.

## 4. Dữ liệu và cách chia tập

Nguồn: https://www.kaggle.com/c/riiid-test-answer-prediction/data

### Vòng v1

Đọc 50.000 dòng đầu, lọc ra 49.057 lượt trả lời; khi chuẩn bị bỏ 3 dòng nhóm cuối bị cắt, còn 49.054. Có 216 người. Logistic Regression được chọn theo validation. Đây là vòng kiểm tra quy trình, không đại diện toàn bộ Riiid.

### Vòng v2

- Seed 42, chọn ngẫu nhiên 2.000 người từ tập ứng viên sau khi loại 216 người của v1.
- Quét dữ liệu theo chunk 500.000 dòng, giữ lịch sử của người được chọn.
- Mẫu xuất có 523.291 dòng lịch sử.
- Chỉ giữ `content_type_id == 0`, nhãn `answered_correctly` bằng 0 hoặc 1.
- Ghép `content_id` với `questions.question_id` để lấy Part.
- Sắp lịch sử theo `user_id`, `timestamp`, `row_id`.
- Nhóm là một lần xuất hiện liên tiếp của `task_container_id` trong lịch sử đã sắp; không coi ID nhóm là timestamp hoặc mã duy nhất toàn hệ thống.
- Loại 1 người có dưới 3 nhóm, còn 1.999 người.
- Chia gần 70/15/15 **theo nhóm của từng người**, không cắt một nhóm giữa hai tập.

| Tập | Lượt trả lời | Người học | Nhóm | Tỷ lệ đúng |
|---|---:|---:|---:|---:|
| Train | 353.814 | 1.999 | 278.473 | 0,653767 |
| Validation | 77.385 | 1.999 | 59.757 | 0,671771 |
| Test | 81.922 | 1.999 | 60.851 | 0,655123 |

Tổng 513.121 lượt trả lời đủ điều kiện. Cùng người xuất hiện ở ba tập là chủ ý: đánh giá lượt tiếp theo của người đã có lịch sử. **Không phải đánh giá cold-start trên người hoàn toàn mới.** Timestamp Riiid tương đối theo mỗi người, không là đồng hồ chung giữa người dùng.

Nhóm được xác định sau lọc câu hỏi. Trước nghiên cứu tiếp cần bổ sung test cho nhóm nhiều câu, nhóm lặp ID, timestamp bằng nhau và sự kiện bài giảng xen giữa; các assert hiện tại không chứng minh hết mọi trường hợp không rò rỉ dữ liệu.

## 5. Đặc trưng và giao thức đánh giá

Phiên bản đặc trưng: `group_history_v1` (tên này vẫn dùng trong vòng dữ liệu v2).

| Đặc trưng | Ý nghĩa |
|---|---|
| `part` | 1–7, one-hot trong pipeline |
| `user_acc` | `(correct_before + 1) / (answered_before + 2)` |
| `user_part_acc` | Công thức tương tự cho lịch sử riêng Part |
| `attempt_count` | Số **câu** đã trả lời trước nhóm, không phải số lượt thi |
| `user_part_count` | Số câu đã trả lời ở Part trước nhóm |
| `prior_elapsed_seconds` | Thời gian trung bình nhóm trước, chuyển ms → giây |
| `elapsed_time_missing` | 1 nếu thiếu thời gian, 0 nếu có |

Median train v2 = 21.000 ms, tức 21 giây. Median không tính từ validation/test. StandardScaler chỉ fit trên train; Part one-hot, cờ thiếu giữ nguyên. Các pipeline cây hiện cũng dùng bộ tiền xử lý này.

Đặc trưng lịch sử được tính **trước cả nhóm**, sau đó cập nhật nhãn cả nhóm. Validation/test được đánh giá tuần tự: trọng số cố định, nhưng kết quả nhóm trước đã hoàn thành trong validation/test được dùng cho nhóm tiếp theo. Không có nghĩa mô hình được fit trên test.

Không sử dụng `question_acc`, `user_answer`, đáp án đúng, nội dung câu hỏi, ID câu như đặc trưng, hay cột độ khó do admin gán. Không tự thêm lại `difficulty_level` chỉ để phục vụ AI.

**Giới hạn cốt lõi:** hai câu cùng Part với cùng lịch sử sẽ có cùng vector và cùng xác suất. V2 là dự đoán dựa trên trạng thái người học và Part, chưa dự đoán khác nhau cho từng câu cụ thể.

## 6. Mô hình và kết quả đã có

Các cấu hình trong `train_baseline_v2.py` là nguồn chuẩn:

- Baseline: `DummyClassifier(strategy="prior")`.
- Logistic Regression: C=1, lbfgs, max_iter=2000, seed=42.
- Random Forest: 300 cây, max_depth=12, min_samples_leaf=20, max_features=sqrt, seed=42.
- LightGBM: binary, 200 cây, learning_rate=0.05, num_leaves=15, max_depth=5, min_child_samples=50, reg_lambda=1, seed=42.
- Chọn mô hình theo **log-loss validation thấp nhất**. Không chọn lại theo test.
- Ngưỡng nhãn dùng trong báo cáo: 0,5. Đầu ra dùng cho tích hợp vẫn là xác suất.

### Validation v2

| Mô hình | ROC-AUC | Log-loss | Brier | Accuracy | F1 lớp đúng |
|---|---:|---:|---:|---:|---:|
| LightGBM | 0,6401 | 0,6030 | 0,2076 | 0,6834 | 0,8021 |
| Random Forest | 0,6396 | 0,6032 | 0,2076 | 0,6846 | 0,8038 |
| Logistic Regression | 0,6355 | 0,6066 | 0,2089 | 0,6829 | 0,8025 |
| Baseline | 0,5000 | 0,6336 | 0,2208 | 0,6718 | 0,8037 |

LightGBM và Random Forest rất sát nhau; chưa kiểm tra ý nghĩa thống kê của chênh lệch.

### Test v2 — đã sử dụng

| Mô hình | ROC-AUC | Log-loss | Brier | Accuracy | F1 lớp đúng |
|---|---:|---:|---:|---:|---:|
| Baseline | 0,5000 | 0,6442 | 0,2259 | 0,6551 | 0,7916 |
| Logistic Regression | 0,6423 | 0,6140 | 0,2123 | 0,6749 | 0,7940 |
| Random Forest | 0,6460 | 0,6108 | 0,2111 | 0,6760 | 0,7942 |
| LightGBM | 0,6491 | 0,6095 | 0,2105 | 0,6766 | 0,7937 |

Ma trận LightGBM (hàng là thực tế, cột là dự đoán; thứ tự sai/đúng): `[[4469,23784],[2708,50961]]`. Nhận diện khoảng 15,8% trường hợp sai ở ngưỡng 0,5, nên không coi F1 lớp đúng cao là bằng chứng phát hiện tốt điểm yếu.

ROC-AUC từng Part: P1=0,6800; P2=0,6049; P3=0,6309; P4=0,6597; P5=0,6084; P6=0,6852; P7=0,7333. Đây là chất lượng mô hình theo Part của tập dữ liệu, **không phải điểm năng lực của một người**.

File CSV trong `reports/v2/` lưu số đầy đủ. Không chỉnh mô hình dựa trên test này rồi báo cáo lại như một lần đánh giá độc lập. Vòng nghiên cứu mới cần tập test mới và giao thức chọn cấu hình chốt trước.

## 7. Luồng tích hợp đang chạy

```text
Flutter / Postman
  POST Node.js /api/ai/me/predict + JWT + {part}
    → xác định user_id từ JWT
    → PostgreSQL: đếm lịch sử câu đã trả lời trong lượt đã nộp
    → POST Python /predict với 5 số đếm/Part
    → predictor.py tạo 7 đặc trưng, gọi predict_proba()
    → trả JSON experimental (chưa ghi DB)
```

### Python

- `GET /health`: kiểm tra dịch vụ, trả tên `lightgbm_v2`.
- `POST /predict`: nhận `part`, `answered_count`, `correct_count`, `part_answered_count`, `part_correct_count`.
- Pydantic kiểm tra số nguyên và giới hạn; predictor kiểm tra thống kê tổng/Part nhất quán; sai trả 422.
- Nạp `models/v2/lightgbm_v2.joblib` khi import; artifact chứa model, danh sách đặc trưng và config.
- `prior_elapsed_seconds` hiện luôn lấy median config và `elapsed_time_missing=1`.
- Tên phiên bản hiện là nhãn cứng `lightgbm_v2`, chưa có hash artifact/registry triển khai.
- Không có xác thực riêng ở Python; hiện chỉ bind loopback trên máy backend. Nếu triển khai khác máy phải bổ sung mạng nội bộ/xác thực, không mở public trực tiếp như API người học.

### Node.js

- Endpoint mới: `POST /api/ai/me/predict`, bắt buộc JWT.
- Body chỉ cần `{"part":1}`. Không lấy `user_id` hoặc thống kê từ client.
- Chỉ lấy `a.is_completed=true`, có end_time, đã chọn đáp án, is_correct khác null và snapshot Part hợp lệ.
- Tổng số câu tính qua các Part 1–7. Part lấy từ snapshot, không lấy nội dung câu hiện tại có thể đã sửa.
- Không có lịch sử ở Part yêu cầu: trả 200, `status=insufficient_data`, probability=null, không gọi Python.
- Có ít nhất một câu ở Part: hiện cho dự đoán thử nghiệm; **không có ngưỡng đủ bằng chứng để kết luận năng lực**.
- URL Python lấy `AI_SERVICE_URL`, mặc định `http://127.0.0.1:8000`; timeout 10 giây.
- Không kết nối được Python: 503; phản hồi Python lỗi/không hợp lệ: 502; Part không hợp lệ: 400.
- Kiểm tra tên model, Part và xác suất hữu hạn trong [0,1].
- Không gọi fit; không thay đổi câu trả lời, không ghi `ai_assessments` trong endpoint mới.

### Flutter

Màn hình Hồ sơ → Đánh giá năng lực: chọn Part 1–7, bấm Xem dự đoán; hiển thị xác suất và số câu lịch sử, thông báo thử nghiệm/thiếu thời gian. Đổi Part xóa kết quả cũ; đang tải thì khóa chọn và nút. Xử lý thiếu dữ liệu, lỗi API và phiên đăng nhập.

Điện thoại chỉ gọi backend cổng 3000, không gọi Python 8000 trực tiếp. Base URL và JWT do `ApiClient` quản lý.

## 8. Phần AI JavaScript cũ — dễ bị nhầm

**Chưa xóa hoặc chuyển đổi hoàn toàn.** Trước khi có pipeline Python, đã viết thử:

- `../toeic_be/src/modules/ai/engine.js`: thuật toán JavaScript riêng.
- `../toeic_be/src/modules/ai/service.js`: train JS, đọc artifact private/ai, lưu đánh giá JS.
- `GET /api/ai/admin/status`, `POST /api/ai/admin/train`, `GET /api/ai/me`, `POST /api/ai/me`: vẫn gọi service cũ.
- `../toeic_admin_vite/src/pages/AIAssessment.jsx`: vẫn quản lý huấn luyện JS cũ, chưa phản ánh mô hình Python.
- `../toeic_be/database/AI_GUIDE.md`: tài liệu luồng JS cũ; không dùng làm mô tả pipeline Python v2.
- `npm run test:ai` và `test:ai:integration`: chủ yếu kiểm thử luồng JS; không phải bằng chứng chất lượng LightGBM.

Không bấm nút train trên admin rồi cho rằng đang train LightGBM Python. Sau khi thống nhất luồng chính cần thay/retire các route, UI và tài liệu cũ có kiểm soát. Giữ lịch sử dữ liệu, không tự xóa bảng hoặc bản ghi.

## 9. Cách chạy lại để phát triển

Workspace Windows: `D:\hoctaphk1nam4\DOANCHUYENNGANH\TOEIC`.

### Terminal 1: Python API

```powershell
cd D:\hoctaphk1nam4\DOANCHUYENNGANH\TOEIC\toeic-ai
.\.venv\Scripts\python.exe .\src\predict.py
.\.venv\Scripts\python.exe -m uvicorn api:app --app-dir src --host 127.0.0.1 --port 8000
```

Swagger: `http://127.0.0.1:8000/docs`. Môi trường hiện có pandas, numpy, scikit-learn, lightgbm, joblib, fastapi, uvicorn. Đã dùng Python 3.14 trong quá trình thực hiện; chưa có requirements khóa phiên bản trong project tại lúc bàn giao. Cần ghi lại môi trường trước nâng cấp; joblib phụ thuộc môi trường và chỉ nạp artifact tin cậy.

### Terminal 2: backend

```powershell
cd D:\hoctaphk1nam4\DOANCHUYENNGANH\TOEIC\toeic_be
npm run dev
```

Cần PostgreSQL và `.env` đúng; không đưa mật khẩu, token, nội dung `.env` vào README/log. Database có thể khác nếu khởi động từ sai thư mục vì dotenv hiện đọc theo cwd. Chạy từ `toeic_be`.

### Terminal 3: app qua USB (thiết bị đã dùng trước đây)

```powershell
adb devices
adb -s QV7208KU26 reverse tcp:3000 tcp:3000
cd D:\hoctaphk1nam4\DOANCHUYENNGANH\TOEIC\toeic_app
D:\flutter\bin\flutter.bat run -d QV7208KU26 --dart-define=API_BASE_URL=http://127.0.0.1:3000/api
```

Kiểm tra serial thực tế; reverse có thể mất sau khi rút USB. Nếu app đang chạy, hot restart bằng R để nhận thay đổi màn hình.

### Postman

1. POST `http://localhost:3000/api/auth/login`, body email/password của tài khoản người dùng, lấy token; không ghi token vào tài liệu.
2. POST `http://localhost:3000/api/ai/me/predict`, Authorization Bearer Token, body `{"part":1}`.
3. Nếu insufficient_data, kiểm tra chủ token qua GET `/api/users/me`, chọn Part có lịch sử hoặc làm và nộp bài.

Ví dụ kiểm thử đã thực hiện (không phải tài khoản/dữ liệu cố định để hardcode): tổng 5 câu đúng 4, riêng Part 1 có 4 câu đúng 3 → xác suất 0,7259149174. Tổng và Part 2 cùng 5 câu đúng 4 → 0,6227304957. Cả hai dùng thời gian thiếu; không phải bằng chứng kiểm định trên dữ liệu app.

## 10. Tái lập thực nghiệm và kiểm thử

Các file đã có sẵn; không chạy lại hàng loạt nếu chỉ muốn dùng API. Script train/evaluate có thể ghi đè mô hình/báo cáo cùng đường dẫn.

Thứ tự pipeline v2, để tham khảo/tái lập có chủ đích:

```text
sample_users.py
→ prepare_data_v2.py
→ build_features_v2.py
→ train_baseline_v2.py
→ evaluate_test_v2.py
```

`sample_users.py` từ chối nếu output đã tồn tại. Lỗi numpy.int64 khi ghi JSON từng xảy ra ở cuối lượt lấy mẫu; đã chuyển ID sang int Python và ghi manifest qua file tạm. Đã khôi phục manifest từ CSV hoàn tất; không cần quét lại nguồn hoặc chạy recovery lần nữa.

Kiểm thử backend mới (cwd `toeic_be`):

```powershell
node --test scripts/testPythonPrediction.js
npm test
```

Đã kiểm tra: tổng/Part gửi Python đúng; thiếu lịch sử không gọi Python; Part không hợp lệ; Python mất kết nối; xác suất không hợp lệ. Đã gọi thật PostgreSQL → Python và người dùng xác nhận qua Postman. Chưa có bộ test tự động đầy đủ cho FastAPI, phân quyền endpoint mới qua HTTP, replay đặc trưng, và UI Flutter.

Kiểm tra Flutter đã chạy: Dart analyze `lib/ui/ai_assessment_page.dart` không có lỗi. Chưa xác nhận trực quan/end-to-end màn hình mới trên thiết bị.

## 11. Những điểm chưa hoàn thành và giới hạn cần giữ rõ

1. **Thiếu đặc trưng riêng câu hỏi:** Part là metadata câu duy nhất được dùng. Nhận thêm question_id vào API mà không đổi đặc trưng không giải quyết vấn đề.
2. **Khác biệt nguồn dữ liệu:** mã câu/người/tags của Riiid không ánh xạ tự động sang app. Không lấy question_id trùng số để coi là cùng câu.
3. **Thời gian:** `user_answers.time_spent` là giây theo thời gian app hiển thị câu; `user_test_attempts.time_spent` là phút cả bài. Chưa xác nhận phép chuyển sang trung bình nhóm trước của Riiid. Hiện luôn dùng missing, không giả vờ 21 giây là thời gian đo thật.
4. **Thời điểm biết nhãn:** train cập nhật sau nhóm; backend chỉ dùng bài đã nộp. Cần chọn rõ dự đoán đầu bài, đầu nhóm hay sau từng câu và kiểm thử/đánh giá tương ứng. Không đưa đáp án hiện tại vào đặc trưng.
5. **Đánh giá sau nộp:** chưa tự gọi Python, chưa lưu đánh giá theo attempt, chưa có cơ chế thử lại độc lập khi AI lỗi.
6. **Gợi ý luyện tập:** chưa có chính sách đủ bằng chứng, cửa sổ lịch sử, chuẩn so sánh hoặc ngưỡng được kiểm chứng. Không tự đặt “<60% là yếu” rồi gọi là chuẩn khoa học.
7. **Giới hạn mô hình:** F1 đang là lớp đúng; lớp sai nhận diện còn thấp tại ngưỡng 0,5. Chưa có calibration plot, khoảng tin cậy theo người học, nhiều seed/split hoặc nghiên cứu cold-start.
8. **Không dự đoán điểm TOEIC 990.** Xác suất 70% không phải “năng lực 70%”. Part chưa làm/ít câu phải thể hiện giới hạn thay vì gắn nhãn yếu.
9. **Vận hành:** chưa khóa dependency, chưa registry artifact/hash, chưa job huấn luyện định kỳ, chưa kiểm thử triển khai nhiều process/máy.
10. **Luồng cũ còn tồn tại:** admin huấn luyện JS và schema AI đã có không có nghĩa LightGBM đã được quản lý/lưu lịch sử đầy đủ.

## 12. Kế hoạch tiếp tục — thứ tự đề xuất

### A. Chốt định nghĩa bài toán trước khi thay model

- Phân biệt “dự đoán trước câu hỏi” với “nhận xét sau nộp”. Sau nộp đã biết đúng/sai, không dùng AI để đoán lại kết quả đó.
- Xác định mốc quan sát và kết quả nào được phép dùng; nếu trước câu thì lưu dự đoán trước khi nhận đáp án.
- Kiểm tra ngân hàng câu hỏi, `question_skills`, groups, dữ liệu trả lời và thời gian trong backend. Đọc schema thực tế, không suy đoán tên cột.
- Chốt đặc trưng có cùng ý nghĩa ở Riiid và app. Tags không có ánh xạ thì chưa dùng làm kỹ năng cụ thể.

### B. Nghiên cứu mô hình cho từng câu cụ thể

- Xem xét lịch sử gặp lại câu, tỷ lệ đúng câu có làm trơn và số bằng chứng, kỹ năng/nội dung nếu có nhãn thống nhất; xử lý câu mới chưa có lịch sử.
- Thống kê câu từ nhãn phải xây đúng giao thức train/validation/test, không tính trên toàn dataset rồi chia. Timestamp theo user không cho phép tùy tiện sắp người theo user_id thành thời gian chung.
- Giữ v2 làm mốc; tạo thư mục v3 riêng, tập kiểm thử mới, tiêu chí chọn trước khi xem test. Không chỉ tăng số mẫu và hứa chắc chỉ số sẽ tăng.
- Thêm test đặc trưng theo nhóm và replay Python/backend; lưu feature config/version và môi trường.

### C. Tích hợp và lưu dự đoán câu

- Endpoint nhận question_id/attempt_id phù hợp, kiểm tra quyền sở hữu và câu thực sự có trong snapshot lượt làm.
- Backend tự tạo đặc trưng, không tin thống kê client.
- Thiết kế migration lưu question_id, attempt_id, user_id, xác suất, model/feature version, snapshot đầu vào, thời điểm dự đoán, thời điểm nhãn được biết; tránh lặp khi retry.
- Đo chất lượng trên kết quả trả lời thực tế sau đó. Lưu lịch sử không đồng nghĩa tự train lại.

### D. Nhận xét sau khi nộp bài

- Chấm và lưu kết quả trước; AI lỗi không được làm mất bài nộp.
- Hiển thị số đúng/sai/bỏ trống từng Part, số bằng chứng và phạm vi lịch sử.
- Kết hợp xác suất cho lượt tương lai với kết quả thật; nhận xét có thể dùng template/rule minh bạch, không cần LLM.
- Lưu đánh giá gắn attempt và phiên bản, cho xem lại trong lịch sử. Có thể tận dụng `ai_assessments`, `assessment_attempts` sau khi kiểm tra schema; không nhầm bản ghi JS cũ.
- Nút luyện Part cần cải thiện, trạng thái thiếu dữ liệu, retry AI và kiểm thử đồng thời/idempotency.

### E. Hoàn thiện giao diện và bàn giao

- Thay trang AI admin để xem metadata/báo cáo Python, retire endpoint train JS khi không còn dùng.
- Kiểm thử điện thoại, ownership, bài chưa nộp, câu bỏ trống, mất Python, response lỗi, lịch sử ít dữ liệu.
- Viết báo cáo đồ án phân biệt thực nghiệm Riiid với kiểm thử tích hợp và kiểm định trên người học thực tế.

## 13. Ghi chú cho AI/người tiếp quản

### Cập nhật ngoài phạm vi AI: nhập nhanh Listening

Đã thêm luồng nhập nhanh Part 3–4: ghép số câu với tên audio dạng `71-73.mp3`, sheet `groups` tùy chọn, chọn ZIP hoặc Excel/media rời, preview trước commit. Xem `../toeic_be/database/QUICK_LISTENING_IMPORT.md` để biết cấu trúc và giới hạn. Test mới dùng mock persistence, không ghi dữ liệu thật. Chức năng này độc lập với pipeline ML, không thay đổi mô hình v2.

- Đọc README này, sau đó các file predictor, API, pythonPrediction, routes, attemptService và schema trước khi đề xuất sửa.
- Chỉ báo cáo điều đã kiểm tra; API trả 200 không chứng minh dự đoán chính xác hoặc đánh giá năng lực đã hoàn tất.
- Giải thích ngắn bằng tiếng Việt trước và sau mỗi bước; người dùng đang học và muốn hiểu quá trình.
- Không in `.env`, JWT, mật khẩu hoặc hash mật khẩu. Thông tin đăng nhập không thuộc tài liệu bàn giao.
- Không tự sửa/xóa dữ liệu thật để thử nghiệm. Dùng môi trường/schema test riêng cho kiểm thử có ghi dữ liệu.
- Không ghi đè v1/v2, đổi nhãn báo cáo cũ thành mô hình mới, hoặc dùng test đã xem để tối ưu rồi tuyên bố độc lập.
- Luôn xác minh process/port khi lỗi kết nối: từng có backend 3000 chưa chạy nhưng web báo nhầm sai mật khẩu. `Login.jsx` đã được sửa để phân biệt lỗi mạng và 401.
- README này ghi hiện trạng, không yêu cầu tự triển khai tất cả mục còn thiếu trong một lần. Tiếp tục theo yêu cầu người dùng và cập nhật tài liệu khi một hạng mục thực sự hoàn thành.


## Lượt train bổ sung 05/11/2026

Đã chạy `src/train_experiment.py`: ba cấu hình LightGBM trên train/validation hiện có, đối chiếu artifact v2 và baseline. Kết quả lưu riêng trong `experiments/training_20261105T064403Z_1765d04e/`; xem `SUMMARY.md` và `manifest.json`. Cấu hình depth6 có validation log-loss 0,602763 so với v2 0,602976, chênh lệch nhỏ; AUC thấp hơn v2 nên chưa kết luận tốt hơn tổng thể. Validation đã được dùng trước đây; không đánh giá lại test và chưa có kiểm định độc lập. Không sửa mô hình API hoặc artifact v2. Kiểm tra nạp lại artifact và dự đoán đã thành công. Lượt trước `training_20261105T064335Z_b114575d` bị lỗi kết thúc báo cáo do dấu phân cách đường dẫn Windows, đã ghi trạng thái và thay bằng lượt hoàn tất trên.


## Kiểm tra dữ liệu mô hình theo câu hỏi — 05/11/2026

Đã chạy `src/audit_question_data.py` trên prepared_v2 và questions.csv; xem `reports/question_data_audit/REPORT.md` và `audit.json`. Không train hoặc thay API trong bước này. Metadata có 13.523 câu, 188 mã tag, không có văn bản câu/bảng giải nghĩa tag; 1 câu thiếu tags. Mẫu hiện có 513.121 lượt của 1.999 người, không thiếu metadata/chéo nhóm. Validation có 160 câu chưa gặp trong train (183 lượt). Train có 2.072 câu dưới 5 lượt trả lời, cần làm trơn và fallback. Kiểm tra chỉ đọc DB app bằng `../toeic_be/scripts/auditQuestionInventory.js`: 201 câu, 13 định nghĩa kỹ năng, 0 câu đã gắn kỹ năng. Báo cáo chốt đặc trưng câu/tag, lịch sử trước nhóm, out-of-fold theo user cho thống kê nhãn train và kế hoạch baseline. Bước tiếp theo: dựng feature v3 riêng cùng test tránh rò rỉ, sau đó mới train/so sánh; chưa triển khai chọn nhóm bài cá nhân hóa.


## Dựng đặc trưng v3 — 05/11/2026

Đã tạo `data/v3/features.csv`: 513.121 dòng, 17 đặc trưng theo câu/tag/lần gặp lại. Xem `FEATURES_V3.md`, `src/build_features_v3.py` và `data/v3/feature_config.json`. Catalog câu/tag chỉ dùng train, dòng train loại toàn bộ user fold hiện tại, kể cả prior; lịch sử cá nhân cập nhật sau cả nhóm. 6 test chống rò rỉ đã đạt; đối chiếu toàn bộ số đếm/tỷ lệ lịch sử người/Part với v2 khớp, split và hash nguồn/mô hình v2 giữ nguyên. Output riêng và từ chối ghi đè. Đã tối ưu duyệt nhóm bằng itertools để tránh tạo DataFrame/namedtuple class cho từng nhóm. Đây là bộ dữ liệu phát triển tái dùng mẫu v2, không phải holdout mới. Chưa train v3, chưa thay API hoặc triển khai chọn bài cá nhân hóa. Bước tiếp: train ablation/baseline trên train/validation; cần holdout mới để kết luận cải thiện độc lập.


## Train v3 — 05/11/2026

Đã chạy `src/train_v3.py`, kết quả riêng tại `experiments/v3_20261105T080309Z_19311015/`. Train 353.814 dòng, validation 77.385 dòng khớp row_id/nhãn v2; không đánh giá test. V3 đầy đủ đạt validation log-loss 0,547295, AUC 0,742488, accuracy 0,724313; v2 tương ứng 0,602976 / 0,640075 / 0,683388. Baseline tỷ lệ lịch sử theo Part: 0,608201 / 0,635158. Bản chỉ thêm catalog câu: 0,555834 / 0,730977. Đã lưu mô hình, catalog/config, metrics theo Part/cohort, calibration, dự đoán từng dòng và khoảng bootstrap theo người. Đã nạp lại artifact để chấm validation, kiểm tra hash nguồn và mô hình triển khai giữ nguyên. Đây là validation đã từng dùng, không phải kết luận độc lập hoặc chất lượng trên app. Chưa thay API v2. Bước tiếp: holdout người/dữ liệu mới chưa dùng để chọn mô hình và chuẩn bị ánh xạ/replay đặc trưng trước tích hợp.


## Đánh giá người học mới — 05/11/2026

Đã chạy `src/evaluate_new_users.py`, lấy ngẫu nhiên 500 người chưa có ở v1/v2 (seed 20261105), cố định artifact v2/v3 và catalog trước khi lấy mẫu. Thư mục `experiments/new_users_20261105T082014Z_70cb25fe/` lưu protocol, selected IDs, raw histories, feature/prediction/metric và kiểm chứng hash. 129.673 câu lịch sử; đánh giá chính 28.684 câu ở khoảng 20% nhóm cuối, nhóm trước chỉ warmup lịch sử cá nhân. Không train/tune hoặc cập nhật catalog bằng dữ liệu mới. V3 AUC 0,735114, log-loss 0,557515, accuracy 0,715974; v2 0,626608 / 0,614031 / 0,677416. Baseline lịch sử theo Part: 0,631316 / 0,616057. Khoảng bootstrap 95% chênh log-loss v3-v2 theo người: [-0,062793; -0,050851]. Cold-start người: 505 lượt; câu mới trong tail: chỉ 122 lượt. Không trùng người/row với mẫu cũ; nhóm giữ nguyên, model/catalog hash không đổi. 7 test feature và 3 test protocol đạt. Xem `NEW_USER_EVALUATION.md`. Đây là bằng chứng trên người mới của cùng nguồn Riiid, không chứng minh chất lượng/hiệu quả luyện tập trên app. Holdout này đã được xem, không dùng lại để tối ưu rồi gọi test mới. Chưa thay API.


## Chuẩn bị đặc trưng app — 05/11/2026

Đã thêm bộ chuyển `../toeic_be/src/modules/ai/appQuestionFeatures.js` (chưa gọi model) và script chỉ đọc DB `../toeic_be/scripts/prepareAppAI.js`. Snapshot hiện có 201 câu, 44 sự kiện trả lời thuộc 1 người, 37 câu có lịch sử, chưa câu nào có bằng chứng từ nhiều người. File Excel duyệt nhãn `reports/app_feature_readiness/skill_labels_review.xlsx` gồm 201 dòng pending, sheet skills và HUONG_DAN; chưa ghi nhãn vào DB. Đặc trưng chỉ dùng bài đã hoàn tất trước mốc dự đoán, tách lịch sử riêng khỏi catalog người khác, kiểm tra phiên bản câu bằng fingerprint nội dung/URL. Bảy đặc trưng tags/bundle còn thiếu, không giả định nhãn app tương ứng tags Riiid. 4 test adapter đạt; kiểm tra backend đạt. Xem `APP_AI_GUIDE.md` cho hướng dẫn người mới. API v2 không đổi; chưa triển khai v3 lên ngân hàng app.
