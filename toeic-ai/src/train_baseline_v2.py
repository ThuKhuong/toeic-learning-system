# Huấn luyện các mô hình trên tập train và so sánh trên validation.
# Tập test được đánh giá ở file riêng.

# Thư viện đọc dữ liệu, lưu mô hình và tính các chỉ số đánh giá.
from pathlib import Path
import json

import joblib
import numpy as np
import pandas as pd

from sklearn.ensemble import RandomForestClassifier
from sklearn.base import clone
from sklearn.compose import ColumnTransformer
from sklearn.dummy import DummyClassifier
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import (
    accuracy_score,
    brier_score_loss,
    f1_score,
    log_loss,
    roc_auc_score,
)
from lightgbm import LGBMClassifier
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import OneHotEncoder, StandardScaler


# Các thư mục chứa dữ liệu, mô hình và báo cáo của bản v2.
ROOT = Path(__file__).resolve().parents[1]
DATA_DIR = ROOT / "data"

MODEL_DIR = ROOT / "models" / "v2"
REPORT_DIR = ROOT / "reports" / "v2"

MODEL_DIR.mkdir(parents=True, exist_ok=True)
REPORT_DIR.mkdir(parents=True, exist_ok=True)

# Đọc đặc trưng đã chuẩn bị sẵn và tên các cột đầu vào.

data = pd.read_csv(DATA_DIR / "features_v2.csv")

with open(
    DATA_DIR / "feature_config_v2.json",
    encoding="utf-8",
) as file:
    feature_config = json.load(file)

feature_columns = feature_config["feature_columns"]

# Dùng cách chia tập đã có trong CSV, không chia ngẫu nhiên lại ở đây.
train = data.loc[data["split"].eq("train")].copy()
validation = data.loc[data["split"].eq("validation")].copy()

# Kiểm tra đủ nhãn đúng/sai và không trùng nhóm giữa train với validation.
assert not train.empty
assert not validation.empty
assert train["answered_correctly"].nunique() == 2
assert validation["answered_correctly"].nunique() == 2

assert set(train["group_id"]).isdisjoint(
    set(validation["group_id"])
)

# X là các đặc trưng; y là nhãn trả lời đúng (1) hoặc sai (0).
X_train = train[feature_columns]
y_train = train["answered_correctly"].astype(int)

X_validation = validation[feature_columns]
y_validation = validation["answered_correctly"].astype(int)

# Dừng nếu đầu vào có giá trị thiếu hoặc vô hạn.
assert np.isfinite(X_train.to_numpy(dtype=float)).all()
assert np.isfinite(X_validation.to_numpy(dtype=float)).all()

print("So dong train:", len(train))
print("So dong validation:", len(validation))

# Chuẩn hóa cột số, mã hóa Part và giữ nguyên cờ thiếu thời gian.
# Bộ xử lý này được dùng cho cả Logistic Regression, Random Forest và LightGBM.

numeric_columns = [
    "user_acc",
    "user_part_acc",
    "attempt_count",
    "user_part_count",
    "prior_elapsed_seconds",
]

preprocessor = ColumnTransformer(
    transformers=[
        (
            "numeric",
            StandardScaler(),
            numeric_columns,
        ),
        (
            "part",
            OneHotEncoder(
                categories=[[1, 2, 3, 4, 5, 6, 7]],
                handle_unknown="ignore",
            ),
            ["part"],
        ),
        (
            "missing_flag",
            "passthrough",
            ["elapsed_time_missing"],
        ),
    ],
    remainder="drop",
)

# Mỗi Part là một nhóm riêng, số Part không thể hiện độ khó.

# Baseline chỉ dự đoán theo tỷ lệ nhãn của train để làm mốc so sánh.
models = {
    "baseline": DummyClassifier(strategy="prior"),
    # Pipeline ghép bước xử lý đầu vào với mô hình học.
    "logistic_regression": Pipeline(
        steps=[
            ("preprocessor", preprocessor),
            (
                "classifier",
                LogisticRegression(
                    C=1.0,
                    solver="lbfgs",
                    max_iter=2000,
                    random_state=42,
                ),
            ),
        ]
    ),
    # Random Forest dùng 300 cây, giới hạn độ sâu để giảm học thuộc train.
    "random_forest": Pipeline(
        steps=[
            ("preprocessor", clone(preprocessor)),
            (
                "classifier",
                RandomForestClassifier(
                    n_estimators=300,
                    max_depth=12,
                    min_samples_leaf=20,
                    max_features="sqrt",
                    random_state=42,
                    n_jobs=-1,
                ),
            ),
        ]
    ),
}
# LightGBM học lần lượt 200 cây với learning_rate = 0.05.
models["lightgbm"] = Pipeline(
    steps=[
        ("preprocessor", clone(preprocessor)),
        (
            "classifier",
            LGBMClassifier(
                objective="binary",
                n_estimators=200,
                learning_rate=0.05,
                num_leaves=15,
                max_depth=5,
                min_child_samples=50,
                reg_lambda=1.0,
                random_state=42,
                n_jobs=-1,
                verbosity=-1,
            ),
        ),
    ]
)
# Lưu chỉ số của từng mô hình để lập bảng so sánh.
results = []

for name, model in models.items():
    # Chỉ học từ train, kể cả bước chuẩn hóa dữ liệu.
    model.fit(X_train, y_train)

    # Lấy xác suất trả lời đúng trên validation.
    positive_index = list(model.classes_).index(1)
    probabilities = model.predict_proba(
        X_validation
    )[:, positive_index]

    # Ngưỡng 0.5 dùng để tính accuracy và F1.
    predictions = (probabilities >= 0.5).astype(int)

    # ROC-AUC, Log Loss và Brier dùng xác suất, accuracy và F1 dùng nhãn 0/1.
    result = {
        "model": name,
        "roc_auc": float(
            roc_auc_score(y_validation, probabilities)
        ),
        "log_loss": float(
            log_loss(y_validation, probabilities)
        ),
        "brier_score": float(
            brier_score_loss(y_validation, probabilities)
        ),
        "accuracy": float(
            accuracy_score(y_validation, predictions)
        ),
        "f1": float(
            f1_score(
                y_validation,
                predictions,
                zero_division=0,
            )
        ),
    }

    results.append(result)

    # Lưu từng mô hình cùng cách xử lý đầu vào và cấu hình đặc trưng.
    # Chạy file này không tự thay mô hình đang được dịch vụ Python nạp.
    joblib.dump(
        {
            "model": model,
            "feature_columns": feature_columns,
            "feature_config": feature_config,
            "training_rows": len(train),
            "classification_threshold": 0.5,
        },
        MODEL_DIR / f"{name}_v2.joblib",
    )

# Xếp theo Log Loss tăng dần và xuất bảng so sánh ra CSV.

report = pd.DataFrame(results).sort_values(
    "log_loss",
    ascending=True,
)

print("\n===== KET QUA VALIDATION =====")
print(
    report.to_string(
        index=False,
        float_format=lambda value: f"{value:.4f}",
    )
)

report.to_csv(
    REPORT_DIR / "baseline_validation.csv",
    index=False,
)

print("\nDa luu mo hinh thu nghiem trong:", MODEL_DIR)
print("Da luu bao cao trong:", REPORT_DIR)
print("Chua danh gia tren tap test.")
