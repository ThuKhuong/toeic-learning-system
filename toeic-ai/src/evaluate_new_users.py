"""One fixed evaluation on new Riiid learners, without fitting any model."""
from datetime import datetime, timezone
import json
from pathlib import Path
import random
import uuid

import joblib
import numpy as np
import pandas as pd

from build_features_v3 import build_features
from train_experiment import ROOT, metrics, sha256

TRAIN_RUN = ROOT/'experiments/v3_20261105T080309Z_19311015'
SEED = 20261105
SAMPLE_SIZE = 500
CHUNK = 1_000_000


def prepare(raw, metadata):
    raw = raw.sort_values(['user_id', 'timestamp', 'row_id'], kind='stable').copy()
    boundary = raw.user_id.ne(raw.user_id.shift()) | raw.task_container_id.ne(raw.task_container_id.shift()) | raw.content_type_id.ne(raw.content_type_id.shift())
    raw['group_id'] = boundary.cumsum()
    data = raw.loc[raw.content_type_id.eq(0) & raw.answered_correctly.isin([0, 1])].copy()
    data = data.merge(metadata[['question_id', 'part']], left_on='content_id', right_on='question_id', how='left', validate='many_to_one')
    if data.part.isna().any():
        raise ValueError('Missing holdout question metadata')
    groups = data[['user_id', 'group_id']].drop_duplicates().copy()
    groups['index'] = groups.groupby('user_id').cumcount()
    groups['count'] = groups.groupby('user_id').group_id.transform('size')
    excluded = int(groups.loc[groups['count'].lt(2), 'user_id'].nunique())
    groups = groups.loc[groups['count'].ge(2)].copy()
    cutoff = np.minimum(np.maximum(np.floor(groups['count']*.8).astype(int), 1), groups['count']-1)
    groups['evaluate_tail'] = groups['index'].ge(cutoff)
    groups['evaluate_first_group'] = groups['index'].eq(0)
    data = data.merge(groups[['user_id', 'group_id', 'evaluate_tail', 'evaluate_first_group']], on=['user_id', 'group_id'], validate='many_to_one')
    data['split'] = 'test'  # All users are external to training, including warmup.
    return data, excluded


def main():
    run = ROOT/'experiments'/('new_users_'+datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'_'+uuid.uuid4().hex[:8])
    run.mkdir(parents=True, exist_ok=False)
    source = ROOT/'data/train.csv'
    models = {'reference_v2': ROOT/'models/v2/lightgbm_v2.joblib',
              'v3_full': TRAIN_RUN/'models/v3_full.joblib'}
    catalog_path = TRAIN_RUN/'train_catalog.json'
    excluded = set(pd.read_csv(ROOT/'data/prepared_sample.csv', usecols=['user_id']).user_id)
    excluded.update(json.loads((ROOT/'data/sample_users_v2.json').read_text())['selected_user_ids'])
    protocol = {
        'status': 'sampling', 'seed': SEED, 'sample_size': SAMPLE_SIZE,
        'model_sha256': {k: sha256(v) for k, v in models.items()}, 'catalog_sha256': sha256(catalog_path),
        'metadata_sha256': sha256(ROOT/'data/questions.csv'),
        'source': {'path': 'data/train.csv', 'bytes': source.stat().st_size, 'mtime_ns': source.stat().st_mtime_ns},
        'protocol': 'exclude all v1/v2 learners; fixed models/catalog; first 80% groups personal-history warmup; final 20% groups primary evaluation; group labels committed only after complete group',
        'primary_metric': 'tail_log_loss_difference_v3_minus_v2',
        'baselines': ['global_train_rate', 'user_history_rate', 'user_part_history_rate'],
        'threshold': .5, 'train_or_tune': False, 'api_changed': False,
        'limitation': 'New learners in same Riiid source, not independent app data or a randomized study of learning improvement.',
    }
    manifest_file = run/'manifest.json'
    def save(): manifest_file.write_text(json.dumps(protocol, indent=2), encoding='utf-8')
    save()
    print(f'RUN_DIR={run}\nPass 1: scanning learner IDs, excluding v1/v2 users.', flush=True)
    users = set()
    for i, chunk in enumerate(pd.read_csv(source, usecols=['user_id'], dtype={'user_id': 'int64'}, chunksize=CHUNK), 1):
        users.update(map(int, chunk.user_id.unique()))
        if i % 20 == 0: print(f'Pass 1: {i:,} million rows scanned', flush=True)
    candidates = sorted(users-excluded)
    selected = set(random.Random(SEED).sample(candidates, SAMPLE_SIZE))
    protocol.update(selected_user_ids=sorted(selected), excluded_user_count=len(excluded), candidate_count=len(candidates))
    save()  # Selection fixed before looking at outcomes.
    print('Pass 2: extracting complete histories for 500 new learners.', flush=True)
    cols = ['row_id', 'user_id', 'timestamp', 'content_id', 'content_type_id', 'task_container_id', 'answered_correctly', 'prior_question_elapsed_time']
    dtypes = {name: 'int64' for name in cols if name != 'prior_question_elapsed_time'}
    pieces = []
    for i, chunk in enumerate(pd.read_csv(source, usecols=cols, dtype=dtypes, chunksize=CHUNK), 1):
        picked = chunk.loc[chunk.user_id.isin(selected)]
        if not picked.empty: pieces.append(picked)
        if i % 20 == 0: print(f'Pass 2: {i:,} million rows scanned', flush=True)
    raw = pd.concat(pieces, ignore_index=True)
    if set(raw.user_id) != selected or not selected.isdisjoint(excluded):
        raise ValueError('Selected learners missing or overlapping previous samples')
    raw.to_csv(run/'raw_histories.csv', index=False)
    metadata = pd.read_csv(ROOT/'data/questions.csv')
    data, excluded_short = prepare(raw, metadata)
    if not data.row_id.is_unique:
        raise ValueError('Duplicate evaluation row IDs')
    catalog = json.loads(catalog_path.read_text())
    features, returned_catalog = build_features(data, metadata, progress=True, frozen_catalog=catalog)
    if returned_catalog['train_count'] != catalog['train_count']:
        raise ValueError('Catalog was modified')
    features.to_csv(run/'features.csv', index=False)
    protocol.update(status='evaluating', eligible_users=int(features.user_id.nunique()), excluded_short_users=excluded_short, history_rows=len(features), tail_rows=int(features.evaluate_tail.sum()))
    save()
    predictions = {}
    for name, file in models.items():
        saved = joblib.load(file)
        frame = features.copy()
        if name == 'reference_v2':
            elapsed = pd.to_numeric(frame.prior_question_elapsed_time, errors='coerce')
            elapsed = elapsed.where(np.isfinite(elapsed) & elapsed.ge(0))
            frame['elapsed_time_missing'] = elapsed.isna().astype(int)
            frame['prior_elapsed_seconds'] = elapsed.fillna(saved['feature_config']['elapsed_median_ms'])/1000
        predictions[name] = saved['model'].predict_proba(frame[saved['feature_columns']])[:, list(saved['model'].classes_).index(1)]
    prior = (catalog['train_correct']+1)/(catalog['train_count']+2)
    predictions.update(global_train_rate=np.full(len(features), prior), user_history_rate=features.user_acc.to_numpy(), user_part_history_rate=features.user_part_acc.to_numpy())
    results, by_part = [], []
    cohorts = {'tail_primary': features.evaluate_tail, 'first_group_cold_start': features.evaluate_first_group,
               'tail_new_question': features.evaluate_tail & features.question_unseen.eq(1),
               'tail_known_question': features.evaluate_tail & features.question_unseen.eq(0)}
    y = features.answered_correctly.astype(int)
    for cohort, mask in cohorts.items():
        if not mask.any(): continue
        for name, p in predictions.items():
            results.append({'cohort': cohort, 'model': name, **metrics(y.loc[mask], p[mask.to_numpy()])})
    for part in sorted(features.part.unique()):
        mask = features.evaluate_tail & features.part.eq(part)
        for name, p in predictions.items():
            if mask.any(): by_part.append({'part': int(part), 'model': name, **metrics(y.loc[mask], p[mask.to_numpy()])})
    pd.DataFrame(results).to_csv(run/'metrics.csv', index=False)
    pd.DataFrame(by_part).to_csv(run/'by_part.csv', index=False)
    stored = features[['row_id', 'user_id', 'content_id', 'part', 'answered_correctly', 'evaluate_tail', 'evaluate_first_group']].copy()
    for name, p in predictions.items(): stored[name] = p
    stored.to_csv(run/'predictions.csv', index=False)
    mask = features.evaluate_tail
    def loss(p):
        p = np.clip(p[mask.to_numpy()], 1e-15, 1-1e-15)
        labels = y.loc[mask].to_numpy()
        return -(labels*np.log(p)+(1-labels)*np.log(1-p))
    delta = loss(predictions['v3_full'])-loss(predictions['reference_v2'])
    clusters = pd.DataFrame({'user': features.loc[mask, 'user_id'].to_numpy(), 'delta': delta}).groupby('user').agg(total=('delta', 'sum'), rows=('delta', 'size'))
    rng = np.random.default_rng(SEED)
    draws = rng.integers(0, len(clusters), size=(1000, len(clusters)))
    differences = clusters.total.to_numpy()[draws].sum(axis=1)/clusters.rows.to_numpy()[draws].sum(axis=1)
    uncertainty = {'delta_v3_minus_v2_log_loss': float(delta.mean()), 'learner_bootstrap_95_interval': np.quantile(differences, [.025, .975]).tolist(), 'replicates': 1000}
    (run/'uncertainty.json').write_text(json.dumps(uncertainty, indent=2), encoding='utf-8')
    if any(sha256(file) != protocol['model_sha256'][name] for name, file in models.items()) or sha256(catalog_path) != protocol['catalog_sha256']:
        raise RuntimeError('Frozen artifacts changed')
    protocol.update(status='complete', raw_rows=len(raw), zero_overlap_with_v1_v2=True)
    save()
    table = pd.DataFrame(results).query("cohort == 'tail_primary'").sort_values('log_loss')
    lines = ['# Đánh giá trên người học mới', '', f'- Người được lấy mẫu: {SAMPLE_SIZE}; đủ điều kiện: {features.user_id.nunique()}.',
             f'- Chấm {int(mask.sum()):,} lượt ở 20% nhóm cuối; các nhóm trước chỉ cập nhật lịch sử cá nhân.',
             '- Không có người trùng mẫu v1/v2; không fit hoặc chọn lại mô hình trên mẫu này.', '',
             '| Mô hình | AUC ↑ | Log-loss ↓ | Brier ↓ | Accuracy |', '|---|---:|---:|---:|---:|']
    for r in table.itertuples(): lines.append(f'| {r.model} | {r.roc_auc:.6f} | {r.log_loss:.6f} | {r.brier_score:.6f} | {r.accuracy:.4f} |')
    lines += ['', '## Giới hạn', '', 'Mẫu người mới vẫn thuộc cùng nguồn Riiid, không chứng minh chất lượng trên câu riêng của app hoặc hiệu quả học tập. Xem cohort câu mới và cold-start trong metrics.csv. Sau khi xem kết quả, mẫu này phải được coi là đã sử dụng; không dùng nó để tối ưu rồi gọi lại là test độc lập.', '', json.dumps(uncertainty, indent=2)]
    (run/'SUMMARY.md').write_text('\n'.join(lines)+'\n', encoding='utf-8')
    print(table.to_string(index=False), flush=True)
    print(f'COMPLETE={run}', flush=True)


if __name__ == '__main__':
    main()
