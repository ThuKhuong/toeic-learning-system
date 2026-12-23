# Đánh giá các mô hình đã lưu trên test, không huấn luyện lại ở đây.
from pathlib import Path

import joblib
import numpy as np
import pandas as pd

from sklearn.metrics import (
    accuracy_score,
    brier_score_loss,
    confusion_matrix,
    f1_score,
    log_loss,
    roc_auc_score,
)


ROOT = Path(__file__).resolve().parents[1]
DATA_DIR = ROOT / "data"
MODEL_DIR = ROOT / "models" / "v2"
REPORT_DIR = ROOT / "reports" / "v2"

REPORT_DIR.mkdir(parents=True, exist_ok=True)

# Đã chọn bằng validation, không chọn lại bằng kết quả test.
SELECTED_MODEL = "lightgbm"

MODEL_NAMES = [
    "baseline",
    "logistic_regression",
    "random_forest",
    "lightgbm",
]


# Tính chỉ số từ xác suất và nhãn dự đoán ở ngưỡng 0.5.
def calculate_metrics(y_true, probabilities):
    predictions = (probabilities >= 0.5).astype(int)

    # Một Part có thể chỉ có một lớp trong mẫu nhỏ.
    auc = (
        roc_auc_score(y_true, probabilities)
        if pd.Series(y_true).nunique() == 2
        else np.nan
    )

    return {
        "rows": len(y_true),
        "roc_auc": auc,
        "log_loss": log_loss(
            y_true,
            probabilities,
            labels=[0, 1],
        ),
        "brier_score": brier_score_loss(
            y_true,
            probabilities,
        ),
        "accuracy": accuracy_score(
            y_true,
            predictions,
        ),
        "f1": f1_score(
            y_true,
            predictions,
            zero_division=0,
        ),
    }


# Chỉ đọc các dòng thuộc tập test và kiểm tra nhãn, mã dòng.

data = pd.read_csv(DATA_DIR / "features_v2.csv")
test = (
    data.loc[data["split"].eq("test")]
    .copy()
    .reset_index(drop=True)
)

if test.empty:
    raise ValueError("Không tìm thấy dữ liệu split=test.")

if not test["answered_correctly"].isin([0, 1]).all():
    raise ValueError("Tập test có nhãn không hợp lệ.")

if not test["row_id"].is_unique:
    raise ValueError("Tập test có row_id trùng.")

y_test = test["answered_correctly"].astype(int)

print("So dong test:", len(test))
print("So nguoi hoc:", test["user_id"].nunique())
print("Mo hinh da chon tu validation:", SELECTED_MODEL)

# Nạp từng pipeline đã train và lấy xác suất trên cùng tập test.

results = []
selected_probabilities = None

for name in MODEL_NAMES:
    model_path = MODEL_DIR / f"{name}_v2.joblib"

    if not model_path.exists():
        raise FileNotFoundError(
            f"Thiếu file mô hình: {model_path}"
        )

    # Chỉ nạp các file do chính bạn tạo ở bước huấn luyện.
    saved = joblib.load(model_path)

    model = saved["model"]
    feature_columns = saved["feature_columns"]

    X_test = test[feature_columns]

    if not np.isfinite(
        X_test.to_numpy(dtype=float)
    ).all():
        raise ValueError(
            f"Dữ liệu đầu vào của {name} có giá trị thiếu/vô hạn."
        )

    positive_index = list(model.classes_).index(1)

    # Không gọi fit(): chỉ dùng mô hình đã học.
    probabilities = model.predict_proba(
        X_test
    )[:, positive_index]

    if not (
        np.isfinite(probabilities).all()
        and ((probabilities >= 0) & (probabilities <= 1)).all()
    ):
        raise ValueError(f"Xác suất của {name} không hợp lệ.")

    results.append({
        "model": name,
        **calculate_metrics(y_test, probabilities),
    })

    if name == SELECTED_MODEL:
        selected_probabilities = probabilities

# Giữ thứ tự báo cáo; không chọn mô hình bằng test.
report = pd.DataFrame(results)

print("\n===== KET QUA TEST =====")
print(
    report.to_string(
        index=False,
        float_format=lambda value: f"{value:.4f}",
    )
)

report.to_csv(
    REPORT_DIR / "test_metrics.csv",
    index=False,
)

# Lập ma trận nhầm lẫn cho LightGBM đã được chọn từ validation.

selected_predictions = (
    selected_probabilities >= 0.5
).astype(int)

matrix = confusion_matrix(
    y_test,
    selected_predictions,
    labels=[0, 1],
)

matrix_table = pd.DataFrame(
    matrix,
    index=["Thuc te sai (0)", "Thuc te dung (1)"],
    columns=["Du doan sai (0)", "Du doan dung (1)"],
)

print(f"\n===== MA TRAN NHAM LAN: {SELECTED_MODEL} =====")
print(matrix_table)

matrix_table.to_csv(
    REPORT_DIR / f"{SELECTED_MODEL}_test_confusion_matrix.csv",
    encoding="utf-8-sig",
)

# Tách chỉ số theo Part để xem kết quả riêng từng phần thi.

test["predicted_probability"] = selected_probabilities
test["predicted_label"] = selected_predictions

part_results = []

for part, group in test.groupby("part", sort=True):
    part_results.append({
        "part": int(part),
        "actual_correct_rate": group["answered_correctly"].mean(),
        **calculate_metrics(
            group["answered_correctly"],
            group["predicted_probability"].to_numpy(),
        ),
    })

part_report = pd.DataFrame(part_results)

print(f"\n===== {SELECTED_MODEL} THEO PART =====")
print(
    part_report.to_string(
        index=False,
        float_format=lambda value: f"{value:.4f}",
    )
)

part_report.to_csv(
    REPORT_DIR / f"{SELECTED_MODEL}_test_by_part.csv",
    index=False,
)

# Lưu từng dự đoán để kiểm tra lỗi sau này.
test[
    [
        "row_id",
        "user_id",
        "content_id",
        "part",
        "answered_correctly",
        "predicted_probability",
        "predicted_label",
    ]
].to_csv(
    REPORT_DIR / f"{SELECTED_MODEL}_test_predictions.csv",
    index=False,
)

print("\nDa luu ket qua trong:", REPORT_DIR)
print("Khong huan luyen lai. Khong chon lai mo hinh bang test.")
