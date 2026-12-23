# toeic_app

## Chạy ứng dụng với backend của dự án

Backend Express mặc định chạy ở cổng **3000**. Từ thư mục `toeic_app`, chạy bản web:

```powershell
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:3000/api
```

Sau khi đổi cấu hình API, dừng phiên Flutter cũ và chạy lại lệnh trên. `API_BASE_URL` được ưu tiên hơn địa chỉ đã lưu trên trình duyệt.

Khi không chỉ định URL, bản web dùng tên máy chủ của trang đang mở và cổng 3000; Android native dùng `10.0.2.2:3000` cho giả lập. Điện thoại thật chạy ứng dụng native cần chỉ định IP LAN của máy chạy backend bằng `API_BASE_URL`.

Môi trường thử nghiệm riêng ở cổng 3001 vẫn phải chọn rõ bằng `--dart-define=API_BASE_URL=http://localhost:3001/api`; ứng dụng không tự chuyển giữa các môi trường dữ liệu.

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
