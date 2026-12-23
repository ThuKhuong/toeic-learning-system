# Nạp mô hình v2 và dự đoán xác suất trả lời đúng lượt tiếp theo theo Part.
from pathlib import Path
import hashlib

import joblib
import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
MODEL_PATH = ROOT / "models" / "v2" / "lightgbm_v2.joblib"

# Nạp một lần khi module được sử dụng.
saved = joblib.load(MODEL_PATH)
model = saved["model"]
feature_columns = saved["feature_columns"]
config = saved["feature_config"]
ARTIFACT_SHA256 = hashlib.sha256(MODEL_PATH.read_bytes()).hexdigest()


def predict_probability(
    part,
    answered_count,
    correct_count,
    part_answered_count,
    part_correct_count,
):
    # Kiểm tra số liệu tổng và theo Part có hợp lệ, khớp nhau hay không.
    values = [
        part,
        answered_count,
        correct_count,
        part_answered_count,
        part_correct_count,
    ]

    if any(type(value) is not int for value in values):
        raise ValueError("Part và các số đếm phải là số nguyên.")

    if not 1 <= part <= 7:
        raise ValueError("Part phải từ 1 đến 7.")

    if not 0 <= correct_count <= answered_count:
        raise ValueError("Số câu đúng hoặc tổng số câu không hợp lệ.")

    if not 0 <= part_correct_count <= part_answered_count:
        raise ValueError("Số câu của Part không hợp lệ.")

    if part_answered_count > answered_count:
        raise ValueError("Số câu của Part vượt tổng số câu.")

    if part_correct_count > correct_count:
        raise ValueError("Số câu đúng của Part vượt tổng số câu đúng.")

    other_count = answered_count - part_answered_count
    other_correct = correct_count - part_correct_count

    if other_correct > other_count:
        raise ValueError("Thống kê tổng và thống kê theo Part không khớp.")

    # Dựng 7 đặc trưng; tỷ lệ đúng được làm trơn bằng (đúng + 1)/(đã làm + 2).
    # Chưa có thời gian phù hợp từ app nên dùng median lúc train và cờ thiếu.
    features = {
        "part": part,
        "user_acc": (correct_count + 1) / (answered_count + 2),
        "user_part_acc": (
            (part_correct_count + 1) / (part_answered_count + 2)
        ),
        "attempt_count": answered_count,
        "user_part_count": part_answered_count,
        "prior_elapsed_seconds": config["elapsed_median_ms"] / 1000.0,
        "elapsed_time_missing": 1,
    }

    # Giữ đúng thứ tự cột lúc train rồi lấy xác suất của nhãn đúng (1).
    X = pd.DataFrame([features], columns=feature_columns)

    positive_index = list(model.classes_).index(1)
    probability = float(
        model.predict_proba(X)[0, positive_index]
    )

    return {
        "model": "lightgbm_v2",
        "artifact_sha256": ARTIFACT_SHA256,
        "part": part,
        "probability": probability,
        "features": features,
    }
