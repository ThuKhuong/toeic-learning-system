// Axios dùng chung cho web quản trị: địa chỉ API, token và thông báo lỗi.
import axios from "axios";
import { alignAdminSession } from './adminSessionRealm';

const API_URL = (import.meta.env.VITE_API_URL || "http://localhost:3000/api").replace(/\/+$/, '');
for (const storage of [localStorage, sessionStorage]) alignAdminSession(storage, API_URL);

// Khởi tạo kết nối dùng địa chỉ từ cấu hình Vite hoặc localhost.
const api = axios.create({
  baseURL: API_URL,
  headers: {
    "Content-Type": "application/json",
  },
});

// Gắn token quản trị vào header trước mỗi yêu cầu.
api.interceptors.request.use(
  (config) => {
    for (const storage of [localStorage, sessionStorage]) alignAdminSession(storage, API_URL);
    const token =
      localStorage.getItem("adminToken") ||
      sessionStorage.getItem("adminToken");
    if (token) {
      config.headers.Authorization = `Bearer ${token}`;
    }
    return config;
  },
  (error) => Promise.reject(error),
);

// Lấy nội dung phản hồi và chuyển lỗi API thành thông báo cho trang gọi.
api.interceptors.response.use(
  (response) => {
    // Với tệp tải xuống, Axios đã chuyển phần data thành Blob.
    if (response.config?.responseType === "blob") {
      return response.data;
    }
    return response.data;
  },
  (error) => {
    const status = error.response?.status;
    const data = error.response?.data;
    if (status === 401) {
      // Phiên quản trị không còn hợp lệ thì xóa token ở cả hai nơi lưu.
      localStorage.removeItem("adminToken");
      sessionStorage.removeItem("adminToken");
    }
    const message =
      typeof data === "string"
        ? data
        : data?.error || data?.message || "Request error";
    error.message = message;
    return Promise.reject(error);
  },
);

export default api;
