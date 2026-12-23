import React, { useState } from "react";
import { Form, Input, Button, Checkbox, Alert } from "antd";
import { UserOutlined, LockOutlined } from "@ant-design/icons";
import { useNavigate } from "react-router-dom";
import { authService } from "../services";
import "./Login.css";

const Login = () => {
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState("");
  const [remember, setRemember] = useState(true);
  const navigate = useNavigate();

  const onFinish = async (values) => {
    setLoading(true);
    setError("");

    try {
      const response = await authService.login(values.email, values.password);
      if (response.token) {
        if (response.user?.role !== "ADMIN") {
          setError("Bạn không có quyền truy cập trang quản trị. Chỉ dành cho ADMIN.");
          return;
        }
        for (const previous of [localStorage, sessionStorage]) {
          previous.removeItem("adminToken");
          previous.removeItem("adminUser");
        }
        const storage = remember ? localStorage : sessionStorage;
        storage.setItem("adminToken", response.token);
        if (response.user) {
          storage.setItem("adminUser", JSON.stringify(response.user));
        }
        navigate("/");
      } else {
        setError("Email hoặc mật khẩu không đúng");
      }
    } catch (err) {
      if (!err.response) {
        setError("Không kết nối được máy chủ. Kiểm tra backend đang chạy ở cổng 3000.");
      } else if (err.response.status === 401) {
        setError("Email hoặc mật khẩu không đúng");
      } else {
        setError(err.response?.data?.error || "Không thể đăng nhập lúc này. Vui lòng thử lại.");
      }
    } finally {
      setLoading(false);
    }
  };

  return (
    <main className="admin-login">
      <section className="admin-login-card" aria-labelledby="login-title">
        <div className="admin-login-brand">
          <span className="brand-symbol">T</span>
          <span>TOEIC Admin · Hệ thống quản trị học liệu</span>
        </div>
        <h1 id="login-title">Đăng nhập quản trị</h1>
        {error && <Alert message={error} type="error" showIcon closable onClose={() => setError("")} />}
        <Form name="login" layout="vertical" size="large" onFinish={onFinish}>
          <Form.Item
            name="email"
            label="Email"
            rules={[
              { required: true, message: "Vui lòng nhập email." },
              { type: "email", message: "Email không hợp lệ." },
            ]}
          >
            <Input prefix={<UserOutlined />} placeholder="admin@example.com" autoComplete="username" />
          </Form.Item>
          <Form.Item
            name="password"
            label="Mật khẩu"
            rules={[{ required: true, message: "Vui lòng nhập mật khẩu." }]}
          >
            <Input.Password prefix={<LockOutlined />} placeholder="Mật khẩu" autoComplete="current-password" />
          </Form.Item>
          <Form.Item style={{ marginBottom: 16 }}>
            <Checkbox checked={remember} onChange={(e) => setRemember(e.target.checked)}>
              Ghi nhớ đăng nhập
            </Checkbox>
          </Form.Item>
          <Button type="primary" htmlType="submit" loading={loading} block>
            Đăng nhập
          </Button>
        </Form>
      </section>
    </main>
  );
};

export default Login;
