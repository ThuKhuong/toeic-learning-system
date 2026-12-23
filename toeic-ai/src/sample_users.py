from pathlib import Path
import json
import random

import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "data"

SOURCE = DATA / "train.csv"
OUTPUT = DATA / "train_users_v2.csv"
TEMP = DATA / "train_users_v2.csv.tmp"
MANIFEST = DATA / "sample_users_v2.json"

SEED = 42
SAMPLE_SIZE = 2000
CHUNK_SIZE = 500_000

# Tránh vô tình ghi đè mẫu đã tạo.
if OUTPUT.exists() or TEMP.exists() or MANIFEST.exists():
    raise FileExistsError(
        "Đã có file mẫu v2 hoặc file tạm. "
        "Hãy kiểm tra trước khi chạy lại."
    )

# Loại người học đã dùng trong vòng thử nghiệm đầu.
old_users = set(
    pd.read_csv(
        DATA / "prepared_sample.csv",
        usecols=["user_id"],
    )["user_id"]
)

# Lượt quét 1: chỉ đọc cột user_id để tìm ứng viên.
all_users = set()

print("Luot 1: dang thu thap danh sach nguoi hoc...")

for number, chunk in enumerate(
    pd.read_csv(
        SOURCE,
        usecols=["user_id"],
        dtype={"user_id": "int64"},
        chunksize=CHUNK_SIZE,
    ),
    start=1,
):
    all_users.update(chunk["user_id"].unique())

    if number % 10 == 0:
        print(f"Da doc {number} khoi du lieu", flush=True)

candidates = sorted(int(user_id) for user_id in all_users - old_users)

if len(candidates) < SAMPLE_SIZE:
    raise ValueError("Không đủ 2.000 người học mới.")

selected = random.Random(SEED).sample(
    candidates,
    SAMPLE_SIZE,
)
selected_set = set(selected)

print("So nguoi duoc chon:", len(selected_set))

# Lượt quét 2: giữ toàn bộ lịch sử của người được chọn.
# Đọc dạng chuỗi để giữ nguyên giá trị CSV gốc khi xuất.
print("Luot 2: dang trich xuat lich su...")

first_write = True
total_rows = 0
found_users = set()

for number, chunk in enumerate(
    pd.read_csv(
        SOURCE,
        dtype=str,
        keep_default_na=False,
        chunksize=CHUNK_SIZE,
    ),
    start=1,
):
    user_ids = pd.to_numeric(chunk["user_id"])
    mask = user_ids.isin(selected_set)
    selected_rows = chunk.loc[mask]

    if not selected_rows.empty:
        selected_rows.to_csv(
            TEMP,
            mode="w" if first_write else "a",
            header=first_write,
            index=False,
        )

        first_write = False
        total_rows += len(selected_rows)
        found_users.update(user_ids.loc[mask].astype(int))

    if number % 10 == 0:
        print(
            f"Da doc {number} khoi; "
            f"da lay {total_rows:,} dong",
            flush=True,
        )

assert found_users == selected_set
assert selected_set.isdisjoint(old_users)

# Chỉ đặt tên file chính thức sau khi quét hoàn tất.
TEMP.rename(OUTPUT)

manifest_text = json.dumps(
        {
            "seed": SEED,
            "sample_size": SAMPLE_SIZE,
            "total_rows": total_rows,
            "excluded_user_count": len(old_users),
            "selected_user_ids": sorted(int(user_id) for user_id in selected_set),
        },
        ensure_ascii=False,
        indent=2,
    )
manifest_temp = MANIFEST.with_suffix('.json.tmp')
manifest_temp.write_text(manifest_text, encoding='utf-8')
manifest_temp.replace(MANIFEST)

print("\nHOAN THANH")
print("So nguoi hoc:", len(found_users))
print("So dong lich su:", total_rows)
print("File du lieu:", OUTPUT)
print("File ghi nhan cach lay mau:", MANIFEST)
