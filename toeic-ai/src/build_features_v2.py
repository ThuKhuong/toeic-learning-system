# Tạo 7 đặc trưng v2 từ lịch sử các nhóm câu trước nhóm đang dự đoán.
from pathlib import Path
import json

import numpy as np
import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
DATA_DIR = ROOT / "data"

data = pd.read_csv(DATA_DIR / "prepared_v2.csv")

# Xếp theo người học và thời gian trước khi cộng dồn lịch sử.
data = data.sort_values(
    ["user_id", "timestamp", "row_id"],
    kind="stable",
).reset_index(drop=True)

assert data["row_id"].is_unique
assert data.groupby("group_id")["split"].nunique().eq(1).all()

# Tính tổng số câu và số câu đúng trước nhóm hiện tại của mỗi người học.

groups = (
    data.groupby(["user_id", "group_id"], sort=False)
    .agg(
        group_count=("answered_correctly", "size"),
        group_correct=("answered_correctly", "sum"),
    )
    .reset_index()
)

# Trừ nhóm hiện tại khỏi tổng cộng dồn để không dùng đáp án đang dự đoán.
groups["attempt_count"] = (
    groups.groupby("user_id")["group_count"].cumsum()
    - groups["group_count"]
)

groups["correct_before"] = (
    groups.groupby("user_id")["group_correct"].cumsum()
    - groups["group_correct"]
)

# Làm trơn: chưa có lịch sử -> 0.5.
# Khi ít lịch sử, tránh tỷ lệ nhảy ngay lên 0 hoặc 1.
groups["user_acc"] = (
    (groups["correct_before"] + 1)
    / (groups["attempt_count"] + 2)
)

data = data.merge(
    groups[
        [
            "user_id",
            "group_id",
            "attempt_count",
            "user_acc",
        ]
    ],
    on=["user_id", "group_id"],
    how="left",
    validate="many_to_one",
)

# Tính tương tự nhưng tách riêng lịch sử của từng Part.

part_groups = (
    data.groupby(["user_id", "part", "group_id"], sort=False)
    .agg(
        part_group_count=("answered_correctly", "size"),
        part_group_correct=("answered_correctly", "sum"),
    )
    .reset_index()
)

part_groups["user_part_count"] = (
    part_groups.groupby(["user_id", "part"])["part_group_count"].cumsum()
    - part_groups["part_group_count"]
)

part_groups["part_correct_before"] = (
    part_groups.groupby(["user_id", "part"])["part_group_correct"].cumsum()
    - part_groups["part_group_correct"]
)

part_groups["user_part_acc"] = (
    (part_groups["part_correct_before"] + 1)
    / (part_groups["user_part_count"] + 2)
)

data = data.merge(
    part_groups[
        [
            "user_id",
            "part",
            "group_id",
            "user_part_count",
            "user_part_acc",
        ]
    ],
    on=["user_id", "part", "group_id"],
    how="left",
    validate="many_to_one",
)

# Xử lý thời gian nhóm trước, thêm cờ thiếu và điền median lấy từ train.

elapsed = pd.to_numeric(
    data["prior_question_elapsed_time"],
    errors="coerce",
)

# Giá trị âm hoặc vô hạn được xem như thiếu.
elapsed = elapsed.where(np.isfinite(elapsed) & elapsed.ge(0))

data["elapsed_time_missing"] = elapsed.isna().astype(int)

# Chỉ học median từ tập train.
median_ms = elapsed.loc[data["split"].eq("train")].median()

if pd.isna(median_ms):
    raise ValueError("Tập train không có thời gian hợp lệ để tính median.")

# Đổi milliseconds sang seconds.
data["prior_elapsed_seconds"] = elapsed.fillna(median_ms) / 1000.0

# Kiểm tra giá trị đầu vào và sự nhất quán giữa các câu trong cùng nhóm.

feature_columns = [
    "part",
    "user_acc",
    "user_part_acc",
    "attempt_count",
    "user_part_count",
    "prior_elapsed_seconds",
    "elapsed_time_missing",
]

assert data[feature_columns].notna().all().all()
assert np.isfinite(data[feature_columns].to_numpy(dtype=float)).all()
assert data["user_acc"].between(0, 1).all()
assert data["user_part_acc"].between(0, 1).all()

# Các câu cùng nhóm phải dùng cùng lịch sử người học.
assert (
    data.groupby(["user_id", "group_id"])[
        ["attempt_count", "user_acc"]
    ]
    .nunique()
    .le(1)
    .all()
    .all()
)

# Các câu cùng nhóm và cùng Part dùng cùng lịch sử Part.
assert (
    data.groupby(["user_id", "group_id", "part"])[
        ["user_part_count", "user_part_acc"]
    ]
    .nunique()
    .le(1)
    .all()
    .all()
)

# Nhóm đầu tiên của mỗi người chưa có lịch sử.
first_groups = groups.groupby("user_id", sort=False).head(1)
assert first_groups["attempt_count"].eq(0).all()
assert first_groups["user_acc"].eq(0.5).all()

# Xuất CSV đặc trưng v2 và cấu hình dùng chung cho train với dự đoán.

metadata_columns = [
    "row_id",
    "user_id",
    "content_id",
    "timestamp",
    "task_container_id",
    "group_id",
    "split",
]

output_columns = (
    metadata_columns
    + feature_columns
    + ["answered_correctly"]
)

output = DATA_DIR / "features_v2.csv"
data[output_columns].to_csv(output, index=False)

config = {
    "feature_version": "group_history_v1",
    "feature_columns": feature_columns,
    "elapsed_median_ms": float(median_ms),
    "history_policy": "update_after_each_completed_group",
    "smoothing": {
        "correct_pseudocount": 1,
        "total_pseudocount": 2,
    },
}

with open(
    DATA_DIR / "feature_config_v2.json",
    "w",
    encoding="utf-8",
) as file:
    json.dump(config, file, ensure_ascii=False, indent=2)

print("Kiem tra dac trung: PASS")

print("\nSo dong tung tap:")
print(data["split"].value_counts())

print("\nMedian thoi gian tu train (ms):", median_ms)

print("\n20 dong dau:")
print(
    data[
        [
            "user_id",
            "group_id",
            "part",
            "attempt_count",
            "user_acc",
            "user_part_count",
            "user_part_acc",
            "answered_correctly",
            "split",
        ]
    ].head(20).to_string(index=False)
)

print("\nDa luu:", output)
