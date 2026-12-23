"""Question-aware experimental features. No training or API changes."""
from collections import defaultdict
from itertools import groupby
import hashlib
import json
from pathlib import Path

import numpy as np
import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
FEATURES = ['part', 'tag_count', 'bundle_size', 'user_acc', 'attempt_count',
            'user_part_acc', 'user_part_count', 'question_acc', 'question_count',
            'tag_acc', 'tag_evidence_mean', 'user_question_acc', 'user_question_count',
            'user_tag_acc', 'user_tag_evidence_mean', 'question_unseen', 'tags_missing']


def fold_of(user):
    return int.from_bytes(hashlib.sha256(str(int(user)).encode()).digest()[:4], 'big') % 5


def tags_of(value):
    if pd.isna(value):
        return ()
    return tuple(sorted(set(int(t) for t in str(value).split())))


def build_features(data, metadata, progress=False, frozen_catalog=None):
    data = data.sort_values(['user_id', 'timestamp', 'row_id'], kind='stable').copy()
    if not data.row_id.is_unique or not metadata.question_id.is_unique:
        raise ValueError('Duplicate row/question IDs')
    if not data.answered_correctly.isin([0, 1]).all():
        raise ValueError('Labels must be binary')
    if not data.split.isin(['train', 'validation', 'test']).all():
        raise ValueError('Unknown split')
    if data.groupby('group_id').split.nunique().gt(1).any():
        raise ValueError('A group crosses split boundaries')
    if data.groupby('group_id').user_id.nunique().gt(1).any():
        raise ValueError('A group belongs to multiple users')
    # Group IDs must identify contiguous episodes, including repeated containers.
    episodes = data.group_id.ne(data.group_id.shift()).cumsum()
    if pd.DataFrame({'group': data.group_id, 'episode': episodes}).groupby('group').episode.nunique().gt(1).any():
        raise ValueError('A group is not contiguous')
    split_order = data.split.map({'train': 0, 'validation': 1, 'test': 2})
    if split_order.groupby(data.user_id).diff().lt(0).any():
        raise ValueError('Non-chronological splits')
    bundle_sizes = metadata.groupby('bundle_id').size().to_dict()
    questions = {int(r.question_id): (int(r.part), tags_of(r.tags), int(bundle_sizes[r.bundle_id]))
                 for r in metadata.itertuples(index=False)}
    if not data.content_id.isin(questions).all():
        raise ValueError('Missing question metadata')
    for r in data[['content_id', 'part']].drop_duplicates().itertuples(index=False):
        if questions[r.content_id][0] != r.part:
            raise ValueError('Part does not match metadata')

    # Catalog totals are learned from train only. Exclude the entire held-out
    # user fold for train rows, including the prior used in smoothing.
    q_total, t_total = defaultdict(lambda: [0, 0]), defaultdict(lambda: [0, 0])
    q_folds = [defaultdict(lambda: [0, 0]) for _ in range(5)]
    t_folds = [defaultdict(lambda: [0, 0]) for _ in range(5)]
    totals, fold_totals = [0, 0], [[0, 0] for _ in range(5)]
    def add(store, key, label):
        store[key][0] += 1
        store[key][1] += label
    if frozen_catalog is not None and data.split.eq('train').any():
        raise ValueError('Frozen replay cannot contain train rows')
    for r in data.loc[data.split.eq('train')].itertuples(index=False):
        fold, label = fold_of(r.user_id), int(r.answered_correctly)
        for total in (totals, fold_totals[fold]):
            total[0] += 1
            total[1] += label
        add(q_total, r.content_id, label)
        add(q_folds[fold], r.content_id, label)
        for tag in questions[r.content_id][1]:
            add(t_total, tag, label)
            add(t_folds[fold], tag, label)
    if frozen_catalog is not None:
        q_total = {int(k): list(v) for k, v in frozen_catalog['question'].items()}
        t_total = {int(k): list(v) for k, v in frozen_catalog['tag'].items()}
        totals = [frozen_catalog['train_count'], frozen_catalog['train_correct']]
    if not totals[0]:
        raise ValueError('No train rows')
    def catalog(store, excluded, key, prior):
        n, correct = store.get(key, (0, 0))
        if excluded is not None:
            fn, fc = excluded.get(key, (0, 0))
            n, correct = n-fn, correct-fc
        return (correct + 20*prior)/(n+20), n
    def historical(store, key):
        n, correct = store.get(key, (0, 0))
        return (correct+1)/(n+2), n
    output = []
    # Histories are scoped to each learner, never ordered across learners using
    # their relative timestamps. Commit all answers after the complete group.
    for user_index, (user, user_rows) in enumerate(data.groupby('user_id', sort=False), start=1):
        history, part_history, question_history, tag_history = {}, {}, {}, {}
        fold = fold_of(user)
        for _, group_rows in groupby(user_rows.itertuples(index=False), key=lambda row: row.group_id):
            group = list(group_rows)
            for r in group:
                part, tags, bundle_size = questions[r.content_id]
                held_out = fold if r.split == 'train' else None
                n, correct = totals
                if held_out is not None:
                    fn, fc = fold_totals[held_out]
                    n, correct = n-fn, correct-fc
                prior = (correct+1)/(n+2)
                question_acc, question_count = catalog(q_total, q_folds[held_out] if held_out is not None else None, r.content_id, prior)
                tag_catalog = [catalog(t_total, t_folds[held_out] if held_out is not None else None, t, prior) for t in tags]
                user_acc, count = historical(history, 'all')
                part_acc, part_count = historical(part_history, part)
                uq_acc, uq_count = historical(question_history, r.content_id)
                ut = [historical(tag_history, t) for t in tags]
                values = [part, len(tags), bundle_size, user_acc, count, part_acc, part_count,
                          question_acc, question_count,
                          float(np.mean([x[0] for x in tag_catalog])) if tags else prior,
                          float(np.mean([x[1] for x in tag_catalog])) if tags else 0,
                          uq_acc, uq_count, float(np.mean([x[0] for x in ut])) if tags else .5,
                          float(np.mean([x[1] for x in ut])) if tags else 0,
                          int(question_count == 0), int(not tags)]
                output.append({'row_id': r.row_id, **dict(zip(FEATURES, values))})
            for r in group:
                part, tags, _ = questions[r.content_id]
                label = int(r.answered_correctly)
                for store, key in [(history, 'all'), (part_history, part), (question_history, r.content_id), *[(tag_history, t) for t in tags]]:
                    n, c = store.get(key, (0, 0))
                    store[key] = (n+1, c+label)
        if progress and user_index % 250 == 0:
            print(f'Processed {user_index} users; {len(output)} rows', flush=True)
    result = data.drop(columns=['part']).merge(pd.DataFrame(output), on='row_id', validate='one_to_one')
    if not np.isfinite(result[FEATURES].to_numpy(dtype=float)).all():
        raise ValueError('Non-finite features')
    catalogs = {'question': dict(q_total), 'tag': dict(t_total), 'train_count': totals[0], 'train_correct': totals[1]}
    return result, catalogs


def main():
    out = ROOT / 'data/v3'
    if out.exists():
        raise FileExistsError('data/v3 already exists; inspect it rather than overwriting')
    prepared, metadata = ROOT/'data/prepared_v2.csv', ROOT/'data/questions.csv'
    result, catalog = build_features(pd.read_csv(prepared), pd.read_csv(metadata), progress=True)
    out.mkdir()
    result.to_csv(out/'features.csv', index=False)
    config = {'feature_version': 'question_history_v3', 'feature_columns': FEATURES,
              'catalog_policy': 'train_only; 5 deterministic user folds for out-of-fold train rows; validation/test use full train catalog',
              'history_policy': 'update_after_completed_group; sequential feedback allowed across splits',
              'catalog_smoothing_strength': 20, 'user_history_smoothing': [1, 2],
              'tag_policy': 'deduplicate numeric IDs; no semantic skill mapping',
              'timing_features': False,
              'evaluation_status': 'development reuse of v2 sample; test has been inspected; no independent test claims',
              'source_sha256': {p.relative_to(ROOT).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest() for p in [prepared, metadata]}}
    (out/'feature_config.json').write_text(json.dumps(config, indent=2), encoding='utf-8')
    (out/'train_catalog.json').write_text(json.dumps(catalog), encoding='utf-8')
    report = result.groupby('split').agg(rows=('row_id', 'size'), users=('user_id', 'nunique'), unseen_questions=('question_unseen', 'sum'))
    report.to_csv(out/'coverage.csv')
    print(report.to_string(), flush=True)
    print(f'Saved {len(result)} rows, {len(FEATURES)} features to {out}. No model training/API changes.', flush=True)


if __name__ == '__main__':
    main()
