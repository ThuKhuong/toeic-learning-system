"""Read-only data audit before designing question-aware features. Never trains a model."""
from pathlib import Path
import hashlib
import json

import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'reports' / 'question_data_audit'


def digest(path):
    result = hashlib.sha256()
    with path.open('rb') as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b''):
            result.update(block)
    return result.hexdigest()


def audit(data, questions):
    if not questions.question_id.is_unique or not data.row_id.is_unique:
        raise ValueError('Duplicate metadata question_id or event row_id')
    if not data.answered_correctly.isin([0, 1]).all():
        raise ValueError('Invalid answer labels')
    merged = data.merge(questions, left_on='content_id', right_on='question_id',
                        how='left', validate='many_to_one', suffixes=('', '_metadata'))
    train = data.loc[data.split.eq('train')]
    train_ids = set(train.content_id)
    splits = {}
    for split, group in data.groupby('split', sort=True):
        missing = ~group.content_id.isin(train_ids)
        splits[split] = {
            'rows': len(group), 'users': int(group.user_id.nunique()),
            'questions': int(group.content_id.nunique()),
            'questions_unseen_in_train': int(group.loc[missing, 'content_id'].nunique()),
            'rows_unseen_in_train': int(missing.sum()),
        }
    tags = questions.tags.fillna('').astype(str).str.split()
    tokens = tags.explode().dropna()
    ordered = data.sort_values(['user_id', 'timestamp', 'row_id'], kind='stable')
    # A repeat means a previous completed group, excluding same-group duplicates.
    exposures = ordered.drop_duplicates(['user_id', 'group_id', 'content_id']).copy()
    exposures['seen_before'] = exposures.duplicated(['user_id', 'content_id'])
    history = ordered.merge(exposures[['user_id', 'group_id', 'content_id', 'seen_before']],
                            on=['user_id', 'group_id', 'content_id'], validate='many_to_one')
    train_counts = train.groupby('content_id').size()
    history_order = ordered.groupby(['user_id', 'split']).timestamp.agg(['min', 'max']).unstack('split')
    chronological = bool((history_order[('max', 'train')] <= history_order[('min', 'validation')]).all()
                         and (history_order[('max', 'validation')] <= history_order[('min', 'test')]).all())
    return {
        'scope': 'metadata_and_coverage_only; no test predictions or tuning',
        'rows': len(data), 'users': int(data.user_id.nunique()), 'splits': splits,
        'metadata': {
            'questions': len(questions), 'columns': list(questions.columns),
            'missing_question_metadata_rows': int(merged.question_id.isna().sum()),
            'part_mismatch_rows': int((merged.part != merged.part_metadata).sum()),
            'missing_tags_questions': int(tags.map(len).eq(0).sum()),
            'tag_ids': int(tokens.nunique()),
            'all_tag_ids_numeric': bool(tokens.str.fullmatch(r'\d+').all()),
            'bundles': int(questions.bundle_id.nunique()),
            'has_question_text': 'question_text' in questions.columns,
            'has_tag_definitions': False,
        },
        'history': {
            'groups_crossing_splits': int((data.groupby('group_id').split.nunique() > 1).sum()),
            'per_user_chronological': chronological,
            'repeat_rows_by_split': {str(k): int(v) for k, v in history.groupby('split').seen_before.sum().items()},
            'train_question_evidence_quantiles': {str(k): float(v) for k, v in train_counts.quantile([0, .25, .5, .75, 1]).items()},
            'train_questions_with_fewer_than_5_answers': int(train_counts.lt(5).sum()),
            'train_questions_observed_by_one_user': int(train.groupby('content_id').user_id.nunique().eq(1).sum()),
        },
    }


def main():
    data_path = ROOT / 'data/prepared_v2.csv'
    metadata_path = ROOT / 'data/questions.csv'
    data = pd.read_csv(data_path)
    questions = pd.read_csv(metadata_path)
    report = audit(data, questions)
    raw = pd.read_csv(ROOT / 'data/train_users_v2.csv', usecols=[
        'row_id', 'user_id', 'timestamp', 'task_container_id', 'content_type_id'])
    raw = raw.sort_values(['user_id', 'timestamp', 'row_id'], kind='stable')
    boundaries = raw.user_id.ne(raw.user_id.shift()) | raw.task_container_id.ne(raw.task_container_id.shift()) | raw.content_type_id.ne(raw.content_type_id.shift())
    raw['raw_run'] = boundaries.cumsum()
    aligned = data[['row_id', 'group_id']].merge(raw[['row_id', 'raw_run']], on='row_id', validate='one_to_one')
    report['history']['groups_spanning_raw_event_boundaries'] = int(aligned.groupby('group_id').raw_run.nunique().gt(1).sum())
    report['source_sha256'] = {p.relative_to(ROOT).as_posix(): digest(p) for p in [data_path, metadata_path]}
    app_file = OUT / 'app_inventory.json'
    if app_file.exists():
        report['app_inventory'] = json.loads(app_file.read_text(encoding='utf-8'))
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / 'audit.json').write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding='utf-8')
    lines = ['# Kiểm tra dữ liệu cho mô hình theo câu hỏi', '',
             'Ngày 05/11/2026. Chỉ kiểm tra metadata, lịch sử và độ phủ; chưa train, chưa tính lại chỉ số test, chưa đổi mô hình/API.', '',
             f"- {report['rows']:,} lượt trả lời; {report['users']:,} người học.",
             f"- {len(questions):,} câu trong metadata; {report['metadata']['tag_ids']} mã tag; không có văn bản câu hỏi hay bảng giải nghĩa tag.",
             f"- Thiếu metadata: {report['metadata']['missing_question_metadata_rows']} dòng; lệch Part: {report['metadata']['part_mismatch_rows']} dòng.",
             f"- Nhóm chéo split: {report['history']['groups_crossing_splits']}; lịch sử theo người đúng thứ tự: {report['history']['per_user_chronological']}.",
             f"- Nhóm v2 gộp qua ranh giới sự kiện gốc: {report['history']['groups_spanning_raw_event_boundaries']}. Phải kiểm tra lại quy tắc nhóm khi dựng dữ liệu mới.", '',
             '| Tập | Số dòng | Câu khác nhau | Câu chưa có trong train | Dòng thuộc câu mới |',
             '|---|---:|---:|---:|---:|']
    for name, s in report['splits'].items():
        lines.append(f"| {name} | {s['rows']:,} | {s['questions']:,} | {s['questions_unseen_in_train']:,} | {s['rows_unseen_in_train']:,} |")
    lines += ['', '## Kết luận và đặc trưng đề xuất', '',
        'Có đủ metadata để nghiên cứu dự đoán có xét câu hỏi trong Riiid. Chưa đủ bằng chứng gán tên kỹ năng TOEIC cho các mã tags hoặc ánh xạ question_id/bundle_id sang ngân hàng app.', '',
        '| Đặc trưng | Quy tắc tạo trước khi nhận đáp án | Dùng trong app |',
        '|---|---|---|',
        '| Part; số tag; kích thước bundle | Metadata có trước lượt trả lời | Part dùng được; tags/bundle cần nhãn thống nhất |',
        '| user_acc, user_part_acc, số câu đã làm | Chỉ cập nhật sau khi hoàn tất cả nhóm | Đã có lịch sử, cần replay kiểm tra |',
        '| question_acc, question_count | Thống kê nhãn chỉ từ train; làm trơn về tỷ lệ train. Dòng train dùng out-of-fold theo user, không tự lấy nhãn của người đó | Cần lịch sử riêng của câu trong app; không chuyển tỷ lệ Riiid theo ID |',
        '| tag_acc, tag_count | Thống kê train với cùng quy tắc out-of-fold theo user | Cần nhãn tương ứng, chưa có ánh xạ từ Riiid |',
        '| user_question_count, user_question_acc | Chỉ các lần gặp câu ở nhóm đã hoàn tất trước đó | Tính trên snapshot/lịch sử của app |',
        '| user_tag_count, user_tag_acc | Cập nhật cả nhóm một lần; tách tag trùng; không dùng nhãn trong nhóm đang dự đoán | Chỉ triển khai khi đã gắn nhãn nhất quán |', '',
        'Không dùng user_answer, answered_correctly, correct_answer, độ đúng của nhóm hiện tại hoặc thời gian hoàn thành câu hiện tại làm đầu vào. Tags chỉ là mã danh mục, không tự suy diễn thành “suy luận”, “từ vựng”…', '',
        '## Giao thức cho lượt train kế tiếp', '',
        '1. Tạo phiên bản dữ liệu/feature riêng. Giữ v2 làm mốc và không ghi đè. Khi lấy mẫu mới, loại người đã dùng ở v1/v2 và lưu manifest.',
        '2. Chia train/validation/test theo thứ tự nhóm của mỗi người, giữ nguyên nhóm. Xác định rõ ranh giới câu hỏi/bài giảng trước khi lọc.',
        '3. Thống kê câu/tag từ nhãn: dùng out-of-fold theo người cho dòng train; validation/test dùng thống kê train cố định. Không giả lập thời gian chung giữa người bằng user_id hoặc timestamp tương đối.',
        '4. Lịch sử người học được cập nhật sau khi nhóm thực sự hoàn tất, kể cả khi đánh giá tuần tự. Viết test nhóm nhiều câu, lặp mã nhóm, bài giảng xen giữa, câu/tag chưa gặp và nhãn nhóm hiện tại không ảnh hưởng đặc trưng cùng nhóm.',
        '5. So sánh baseline tỷ lệ chung, tỷ lệ lịch sử người/Part có làm trơn, v2 và mô hình mới. Chọn theo validation log-loss; báo cáo thêm AUC, Brier, calibration, cold-start câu/người và số bằng chứng.',
        '6. Test v2 đã được xem: chỉ dùng đối chiếu phát triển. Cần tập đánh giá mới trước khi kết luận cải thiện độc lập. Không tối ưu dựa trên test mới.',
        '7. Dự đoán tốt hơn chưa chứng minh chọn bài học tốt hơn. Chỉ nối chọn nhóm bài sau khi có kiểm thử và dữ liệu kỹ năng phù hợp của app.', '',
        '## Trạng thái', '', 'Đã xong kiểm tra dữ liệu và thiết kế đặc trưng. Chưa dựng feature mới, chưa train mô hình theo câu hỏi và chưa triển khai gợi ý bài cá nhân hóa.']
    if 'app_inventory' in report:
        lines += ['', '## Độ phủ nhãn trong app (truy vấn chỉ đọc)', '', '```json', json.dumps(report['app_inventory'], ensure_ascii=False, indent=2), '```']
    (OUT / 'REPORT.md').write_text('\n'.join(lines)+'\n', encoding='utf-8')
    print(json.dumps(report, indent=2, ensure_ascii=True))
    print('REPORT=' + str(OUT / 'REPORT.md'))


if __name__ == '__main__':
    main()
