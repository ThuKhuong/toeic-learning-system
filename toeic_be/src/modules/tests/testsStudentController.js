// Nhận yêu cầu làm bài từ ứng dụng và trả kết quả dạng JSON.
const TestsService = require("./testsService");
// Gọi dự đoán sau khi bài đã được lưu; lỗi AI không làm mất kết quả bài làm.
async function prediction(attemptId,userId) {
  try { const result=await require('../ai/attemptPrediction').predictAttempt(attemptId,userId); const {token,...safe}=result;return safe; }
  catch { return {status:'failed',parts:[],message:'Bài làm đã được lưu. Chưa lấy được dự đoán AI; hãy thử lại.'}; }
}

// Lấy danh sách đề, chỉ nhận bộ lọc Part từ 1 đến 7.
exports.getAllTests = async (req, res) => {
  try {
    // Đọc Part từ tham số trên URL.
    let part = null;
    if (req.query.part !== undefined && req.query.part !== null) {
      // Chuyển chuỗi nhận từ query sang số.
      const partValue = req.query.part;
      const parsedPart =
        typeof partValue === "string" ? parseInt(partValue, 10) : partValue;

      if (!isNaN(parsedPart) && parsedPart >= 1 && parsedPart <= 7) {
        part = parsedPart;
      }
    }

    const tests = await TestsService.listTests(part);
    res.json(tests);
  } catch (err) {
    console.error("Error getting tests:", err);
    res.status(err.status || 500).json({ error: err.status ? err.message : "Server error" });
  }
};

// Trả nội dung đề cho người học, chưa kèm đáp án đúng.
exports.getTest = async (req, res) => {
  try {
    const includeAns = false;
    const test = await TestsService.getFullTestForStudent(
      req.params.id,
      includeAns
    );

    if (!test) return res.status(404).json({ error: "Test not found" });

    res.json(test);
  } catch (err) {
    res.status(err.status || 500).json({ error: err.status ? err.message : "Server error" });
  }
};

// Tạo lượt làm bài theo tài khoản đã được middleware xác thực.
exports.startAttempt = async (req, res) => {
  try {
    const user_id = req.user.user_id;
    const attempt = await TestsService.startAttempt(user_id, req.params.id, req.body || {});

    if (!attempt) return res.status(404).json({ error: "Test not found" });

    res.json(attempt);
  } catch (err) {
    res.status(err.status || 500).json({ error: err.status ? err.message : "Server error" });
  }
};

// Nhận và lưu đáp án của một câu trong lượt làm bài.
exports.submitAnswer = async (req, res) => {
  try {
    const { question_id, user_answer, time_spent } = req.body;

    const result = await TestsService.submitAnswer(
      req.params.attempt_id,
      question_id,
      user_answer,
      time_spent,
      req.user.user_id
    );

    res.json(result);
  } catch (err) {
    res.status(err.status || 500).json({ error: err.status ? err.message : "Server error" });
  }
};

// Hoàn tất và chấm bài trước, sau đó mới gọi phần dự đoán AI.
exports.finishAttempt = async (req, res) => {
  try {
    const result = await TestsService.finishAttempt(req.params.attempt_id, req.user.user_id);
    result.ai_prediction = await prediction(req.params.attempt_id, req.user.user_id);
    res.json(result);
  } catch (err) {
    res.status(err.status || 500).json({ error: err.status ? err.message : "Server error" });
  }
};

exports.getResults = async (req, res) => {
  try {
    const result = await TestsService.getAttemptResults(req.params.attempt_id, req.user.user_id);
    // Xem kết quả chỉ đọc dự đoán đã lưu, không chạy lại mô hình.
    result.ai_prediction = result.attempt?.ai_prediction || null;
    res.json(result);
  } catch (err) {
    res.status(err.status || 500).json({ error: err.status ? err.message : "Server error" });
  }
};

// Chỉ cho người học lấy lịch sử của chính tài khoản đang đăng nhập.
exports.getUserAttempts = async (req, res) => {
  try {
    const { user_id } = req.params;
    if (String(user_id) !== String(req.user.user_id)) return res.status(403).json({ error: "Forbidden" });
    const attempts = await TestsService.getUserAttempts(user_id);
    res.json(attempts);
  } catch (err) {
    res.status(err.status || 500).json({ error: err.status ? err.message : "Server error" });
  }
};
