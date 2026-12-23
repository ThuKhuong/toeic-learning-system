from pathlib import Path

import numpy as np
import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
DATA_DIR = ROOT / "data"

# Đọc toàn bộ mẫu 2.000 người đã trích xuất.
# Không đọc trực tiếp file train.csv gốc.
sample = pd.read_csv(DATA_DIR / "train_users_v2.csv")

print("So dong lich su ban dau:", len(sample))
print("So nguoi hoc ban dau:", sample["user_id"].nunique())

questions = pd.read_csv(DATA_DIR / "questions.csv")

data = sample.loc[
    sample["content_type_id"].eq(0)
    & sample["answered_correctly"].isin([0, 1])
].copy()

data = data.merge(
    questions[["question_id", "part"]],
    left_on="content_id",
    right_on="question_id",
    how="left",
    validate="many_to_one",
)

assert data["row_id"].is_unique, "Có row_id trùng"
assert data["part"].notna().all(), "Có câu hỏi thiếu Part"

# Sắp xếp lịch sử từng người; row_id giải quyết các mốc thời gian bằng nhau.
data = data.sort_values(
    ["user_id", "timestamp", "row_id"],
    kind="stable",
).reset_index(drop=True)

# Nhóm là một lần xuất hiện liên tiếp của task_container_id.
# Không sắp xếp theo giá trị task_container_id.
new_group = (
    data["user_id"].ne(data["user_id"].shift())
    | data["task_container_id"].ne(data["task_container_id"].shift())
)

data["group_id"] = new_group.cumsum()

groups = data[["user_id", "group_id"]].drop_duplicates().copy()
groups["group_index"] = groups.groupby("user_id").cumcount()
groups["group_count"] = groups.groupby("user_id")["group_id"].transform("size")

# Bản thử nghiệm này chỉ dùng người có ít nhất 3 nhóm,
# để mỗi người có dữ liệu ở cả ba tập.
eligible = groups["group_count"].ge(3)
excluded_users = groups.loc[~eligible, "user_id"].nunique()
groups = groups.loc[eligible].copy()

n = groups["group_count"].to_numpy()
index = groups["group_index"].to_numpy()

# Chia gần 70/15/15 theo số nhóm; luôn chừa ít nhất một nhóm
# cho validation và test.
train_end = np.minimum(
    np.maximum(np.floor(n * 0.70).astype(int), 1),
    n - 2,
)

validation_end = np.minimum(
    np.maximum(np.floor(n * 0.85).astype(int), train_end + 1),
    n - 1,
)

groups["split"] = np.select(
    [index < train_end, index < validation_end],
    ["train", "validation"],
    default="test",
)

data = data.merge(
    groups[["user_id", "group_id", "split"]],
    on=["user_id", "group_id"],
    how="inner",
    validate="many_to_one",
)

# Một nhóm không được xuất hiện ở nhiều tập.
assert data.groupby("group_id")["split"].nunique().eq(1).all()

columns = [
    "row_id",
    "timestamp",
    "user_id",
    "content_id",
    "task_container_id",
    "group_id",
    "part",
    "prior_question_elapsed_time",
    "answered_correctly",
    "split",
]

output = DATA_DIR / "prepared_v2.csv"
data[columns].to_csv(output, index=False)

print("So nguoi bi loai vi co duoi 3 nhom:", excluded_users)

print("\nThong ke tung tap:")
print(
    data.groupby("split").agg(
        rows=("row_id", "size"),
        users=("user_id", "nunique"),
        groups=("group_id", "nunique"),
        correct_rate=("answered_correctly", "mean"),
    ).reindex(["train", "validation", "test"])
)

print("\nNhan trong tung tap:")
print(pd.crosstab(data["split"], data["answered_correctly"]))

print("\nDa luu:", output)