// ============================================================================
// ĐĂNG NHẬP & ĐĂNG KÝ TÀI KHOẢN
// Xử lý nghiệp vụ đăng nhập (kiểm tra mật khẩu bcrypt), đăng ký (băm mật khẩu)
// và cấp JWT token có hạn 7 ngày chứa { user_id, email, role }.
// ============================================================================
const bcrypt = require("bcrypt");
const jwt = require("jsonwebtoken");
const AuthModel = require("./authModel");

// Đăng nhập: đối chiếu mật khẩu hash bằng bcrypt rồi ký JWT trả về client
async function login(email, password) {
  const user = await AuthModel.getUserByEmail(email);
  if (!user) return null;
  const ok = await bcrypt.compare(password, user.password_hash);
  if (!ok) return null;
  const token = jwt.sign(
    { user_id: user.user_id, email: user.email, role: user.role },
    process.env.JWT_SECRET || "secret123",
    { expiresIn: "7d" }
  );
  const { password_hash, ...safe } = user;
  return { token, user: safe };
}

async function register({ email, password, full_name, role }) {
  const exists = await AuthModel.getUserByEmail(email);
  if (exists) throw new Error("EMAIL_EXISTS");
  const hash = await bcrypt.hash(password, 10);
  const newUser = await AuthModel.createUser({
    email,
    password_hash: hash,
    full_name,
    role,
  });
  const token = jwt.sign(
    { user_id: newUser.user_id, email: newUser.email, role: newUser.role },
    process.env.JWT_SECRET || "secret123",
    { expiresIn: "7d" }
  );
  return { token, user: newUser };
}

async function forgotPassword(email, newPassword) {
  const user = await AuthModel.getUserByEmail(email);
  if (!user) throw new Error("USER_NOT_FOUND");
  const hash = await bcrypt.hash(newPassword, 10);
  const updated = await AuthModel.updatePasswordByEmail(user.email, hash);
  if (!updated) throw new Error("USER_NOT_FOUND");
  return { success: true, message: "Đặt lại mật khẩu thành công" };
}

module.exports = { login, register, forgotPassword };
