# Hệ thống Luyện thi TOEIC ứng dụng AI đánh giá năng lực người học

Khóa luận tốt nghiệp ngành Công nghệ Thông tin — Trường Đại học Tài nguyên và Môi trường TP.HCM.

- **Sinh viên thực hiện:** Lê Thu Khương (MSSV: 1150080142 — Lớp: 11_ĐH_CNPM2)
- **Giảng viên hướng dẫn:** ThS. Đặng Đức Trung

---

## Cấu trúc mã nguồn (4 thành phần)

| Thư mục | Công nghệ | Vai trò |
| :--- | :--- | :--- |
| `toeic_be/` | Node.js · Express · PostgreSQL | REST API trung tâm, quản lý đề thi 7 Part, ngân hàng câu hỏi, lịch sử thi (`question_snapshot` JSONB), từ vựng, xác thực JWT/Bcrypt và kết nối dịch vụ AI. |
| `toeic_admin_vite/` | React 19 · Vite · Ant Design 5 | Website quản trị: nhập nhanh câu hỏi Excel + ZIP (7 Part), tạo nhanh Full Test 200 câu / Mini Test, quản lý từ vựng, người dùng và báo cáo học tập AI. |
| `toeic_app/` | Flutter · GetX | Ứng dụng học viên (Android / Web): luyện thi 7 Part, Mini Test, Full Test (chế độ phòng thi nghe 1 lần), lưu bài làm tiếp, Sổ từ cá nhân (Flashcard & Quiz) và Đánh giá năng lực AI. |
| `toeic-ai/` | Python · FastAPI · LightGBM | Dịch vụ AI đánh giá năng lực theo 7 Part (huấn luyện trên dữ liệu Riiid TOEIC, kết hợp luật nghiệp vụ để xếp hạng ưu tiên ôn tập). |

---

## Hướng dẫn khởi chạy nhanh

### 1. Cơ sở dữ liệu PostgreSQL
- Tạo database `toeic_learning_system` và import schema trong `toeic_be/database/toeic_learning_system.schema.sql`.
- Tạo file `toeic_be/.env` với thông tin kết nối PostgreSQL, `JWT_SECRET`, `PORT=3000`.

### 2. Dịch vụ AI (`toeic-ai`) & Backend (`toeic_be`)
```bash
cd toeic-ai
python -m venv .venv
# Windows: .venv\Scripts\activate
pip install -r requirements.txt
```
Sau đó khởi chạy đồng thời Backend (cổng `3000`) và AI FastAPI (cổng `8000`):
```bash
cd toeic_be
npm install
npm run start:ai
```

### 3. Website Quản trị (`toeic_admin_vite`)
```bash
cd toeic_admin_vite
npm install
npm run dev
# Truy cập http://localhost:5173
```

### 4. Ứng dụng Người học (`toeic_app`)
```bash
cd toeic_app
flutter pub get
flutter run
```
