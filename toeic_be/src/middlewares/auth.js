// ============================================================================
// PHÂN QUYỀN & XÁC THỰC JWT
// Middleware bảo vệ API: authMiddleware kiểm tra Bearer token,
// adminMiddleware chặn nếu role !== "ADMIN".
// ============================================================================
const jwt = require("jsonwebtoken");

// Xác thực JWT từ header Authorization: Bearer <token>
function authMiddleware(req, res, next) {
  const authHeader = req.headers["authorization"];
  const token = authHeader && authHeader.split(" ")[1];

  if (!token) return res.status(401).json({ error: "No token" });

  jwt.verify(token, process.env.JWT_SECRET || "secret123", (err, user) => {
    if (err) return res.status(403).json({ error: "Invalid token" });
    req.user = user; // { user_id, email, role }
    next();
  });
}

function adminMiddleware(req, res, next) {
  if (req.user.role !== "ADMIN") {
    return res.status(403).json({ error: "Admin only" });
  }
  next();
}

module.exports = { authMiddleware, adminMiddleware };
