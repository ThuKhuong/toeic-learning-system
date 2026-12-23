"""Compare question-aware v3, feature ablations and simple history baselines.

Development validation only: never evaluates test or changes the deployed model.
"""
from datetime import datetime, timezone
import json
from pathlib import Path
import platform
import shutil
import time
import uuid

import joblib
import lightgbm
import numpy as np
import pandas as pd
import sklearn

from train_experiment import ROOT, metrics, pipeline, sha256


def main():
    data_file = ROOT/'data/v3/features.csv'
    config_file = ROOT/'data/v3/feature_config.json'
    reference_file = ROOT/'models/v2/lightgbm_v2.joblib'
    catalog_file = ROOT/'data/v3/train_catalog.json'
    config = json.loads(config_file.read_text(encoding='utf-8'))
    columns = config['feature_columns']
    # Old test rows are excluded before any scoring or fitting.
    data = pd.read_csv(data_file)
    data = data.loc[data.split.isin(['train', 'validation'])].copy()
    if not data.row_id.is_unique or not data.answered_correctly.isin([0, 1]).all():
        raise ValueError('Duplicate row IDs or invalid labels')
    if data.groupby('group_id').split.nunique().gt(1).any():
        raise ValueError('Group crosses splits')
    if not np.isfinite(data[columns].to_numpy(dtype=float)).all():
        raise ValueError('Invalid features')
    train = data.loc[data.split.eq('train')].copy()
    validation = data.loc[data.split.eq('validation')].copy()
    if any(frame.empty or frame.answered_correctly.nunique() != 2 for frame in [train, validation]):
        raise ValueError('Train and validation must contain both classes')
    reference = joblib.load(reference_file)
    v2 = pd.read_csv(ROOT/'data/features_v2.csv')
    v2 = v2.loc[v2.split.eq('validation')].set_index('row_id')
    if set(validation.row_id) != set(v2.index):
        raise ValueError('Validation row sets differ between v2 and v3')
    v2 = v2.loc[validation.row_id]
    if not np.array_equal(validation.answered_correctly.to_numpy(), v2.answered_correctly.to_numpy()):
        raise ValueError('Reference labels differ')
    for name in ['user_acc', 'attempt_count', 'user_part_acc', 'user_part_count']:
        if not np.allclose(validation[name], v2[name]):
            raise ValueError(f'Reference history differs: {name}')
    run_id = 'v3_' + datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%SZ') + '_' + uuid.uuid4().hex[:8]
    output = ROOT/'experiments'/run_id
    output.mkdir(parents=True, exist_ok=False)
    (output/'models').mkdir()
    history = ['part', 'user_acc', 'attempt_count', 'user_part_acc', 'user_part_count']
    candidates = {
        'history_only': history,
        'history_question_catalog': history + ['question_acc', 'question_count', 'question_unseen'],
        'v3_full': columns,
    }
    parameters = dict(leaves=15, depth=5, trees=400, regularization=5.0, threads=4)
    manifest = {
        'run_id': run_id, 'status': 'running', 'feature_version': config['feature_version'],
        'selection_metric': 'validation_log_loss', 'classification_threshold': .5,
        'rows': {'train': len(train), 'validation': len(validation)},
        'candidates': candidates, 'parameters': parameters,
        'source_sha256': {p.relative_to(ROOT).as_posix(): sha256(p) for p in [data_file, config_file, catalog_file, reference_file, ROOT/'data/features_v2.csv', Path(__file__).resolve()]},
        'environment': {'python': platform.python_version(), 'numpy': np.__version__, 'pandas': pd.__version__, 'sklearn': sklearn.__version__, 'lightgbm': lightgbm.__version__, 'joblib': joblib.__version__},
        'test_evaluated': False, 'api_changed': False,
        'limitation': 'Previously used v2 validation; development comparison only, not independent test evidence or proof of improved learning recommendations.',
    }
    (output/'manifest.json').write_text(json.dumps(manifest, indent=2), encoding='utf-8')
    print(f'RUN_DIR={output}\nTrain={len(train)}, validation={len(validation)}; test excluded.', flush=True)
    y = validation.answered_correctly.astype(int)
    results, part_results, cohort_results, predictions = [], [], [], {}
    def score(name, probabilities, seconds=0):
        probabilities = np.asarray(probabilities)
        predictions[name] = probabilities
        result = {'model': name, **metrics(y, probabilities), 'training_seconds': seconds}
        results.append(result)
        for part in sorted(validation.part.unique()):
            mask = validation.part.eq(part).to_numpy()
            part_results.append({'model': name, 'part': int(part), **metrics(y.loc[mask], probabilities[mask])})
        for label, mask in {
            'question_unseen_in_train': validation.question_unseen.eq(1),
            'question_seen_in_train': validation.question_unseen.eq(0),
            'no_user_history': validation.attempt_count.eq(0),
            'first_encounter_for_user': validation.user_question_count.eq(0),
            'repeat_for_user': validation.user_question_count.gt(0),
        }.items():
            if mask.any():
                cohort_results.append({'model': name, 'cohort': label, **metrics(y.loc[mask], probabilities[mask.to_numpy()])})
        pd.DataFrame(results).sort_values('log_loss').to_csv(output/'validation_metrics.csv', index=False)
        print(f"{name}: log_loss={result['log_loss']:.6f}; AUC={result['roc_auc']:.6f}; Brier={result['brier_score']:.6f}", flush=True)

    prior = (train.answered_correctly.sum()+1)/(len(train)+2)
    score('global_rate', np.full(len(validation), prior))
    score('user_history_rate', validation.user_acc)
    score('user_part_history_rate', validation.user_part_acc)
    reference_model = reference['model']
    score('reference_v2', reference_model.predict_proba(v2[reference['feature_columns']])[:, list(reference_model.classes_).index(1)])
    for name, feature_columns in candidates.items():
        print(f'Training {name}...', flush=True)
        model = pipeline(feature_columns, **parameters)
        started = time.perf_counter()
        model.fit(train[feature_columns], train.answered_correctly.astype(int))
        seconds = time.perf_counter()-started
        artifact = {'model': model, 'feature_columns': feature_columns, 'feature_config': {**config, 'feature_columns': feature_columns}, 'classification_threshold': .5, 'run_id': run_id, 'training_rows': len(train), 'status': 'experimental_validation_only'}
        filename = output/'models'/f'{name}.joblib'
        joblib.dump(artifact, filename)
        # Verify persisted artifact, not just the in-memory estimator.
        loaded = joblib.load(filename)
        probabilities = loaded['model'].predict_proba(validation[loaded['feature_columns']])[:, list(loaded['model'].classes_).index(1)]
        score(name, probabilities, seconds)
    report = pd.DataFrame(results).sort_values(['log_loss', 'model'])
    selected = str(report.iloc[0]['model'])
    pd.DataFrame(part_results).to_csv(output/'validation_by_part.csv', index=False)
    pd.DataFrame(cohort_results).to_csv(output/'validation_cohorts.csv', index=False)
    saved_predictions = validation[['row_id', 'user_id', 'content_id', 'part', 'answered_correctly']].copy()
    for name, values in predictions.items():
        saved_predictions[name] = values
    saved_predictions.to_csv(output/'validation_predictions.csv', index=False)
    calibration_rows = []
    for name, probabilities in predictions.items():
        frame = pd.DataFrame({'probability': probabilities, 'actual': y.to_numpy()})
        frame['bin'] = pd.cut(frame.probability, np.linspace(0, 1, 11), include_lowest=True)
        stats = frame.groupby('bin', observed=True).agg(rows=('actual', 'size'), mean_probability=('probability', 'mean'), correct_rate=('actual', 'mean')).reset_index()
        stats['model'] = name
        calibration_rows.append(stats)
    pd.concat(calibration_rows).to_csv(output/'validation_calibration.csv', index=False)
    # Paired cluster bootstrap: resample learners, preserving all their rows.
    def row_loss(p):
        p = np.clip(p, 1e-15, 1-1e-15)
        return -(y.to_numpy()*np.log(p)+(1-y.to_numpy())*np.log(1-p))
    deltas = row_loss(predictions['v3_full'])-row_loss(predictions['reference_v2'])
    clusters = pd.DataFrame({'user': validation.user_id.to_numpy(), 'delta': deltas}).groupby('user').agg(delta=('delta', 'sum'), rows=('delta', 'size'))
    rng = np.random.default_rng(42)
    samples = []
    for _ in range(1000):
        indices = rng.integers(0, len(clusters), size=len(clusters))
        samples.append(clusters.delta.to_numpy()[indices].sum()/clusters.rows.to_numpy()[indices].sum())
    interval = {'comparison': 'v3_full_minus_reference_v2_log_loss', 'delta': float(deltas.mean()), 'learner_cluster_bootstrap_95_interval': np.quantile(samples, [.025, .975]).tolist(), 'replicates': 1000, 'note': 'Exploratory validation interval; not independent test evidence.'}
    (output/'validation_uncertainty.json').write_text(json.dumps(interval, indent=2), encoding='utf-8')
    shutil.copyfile(catalog_file, output/'train_catalog.json')
    if any(sha256(ROOT/name) != value for name, value in manifest['source_sha256'].items()):
        raise RuntimeError('Source or reference changed during training')
    manifest.update(status='complete', selected_by_validation=selected, deployed_model_unchanged=True)
    (output/'manifest.json').write_text(json.dumps(manifest, indent=2), encoding='utf-8')
    lines = ['# Kết quả train v3 (validation)', '', f'- Run: `{run_id}`', f'- Train: {len(train):,} dòng; validation: {len(validation):,} dòng.',
             f'- Thấp nhất theo validation log-loss: `{selected}`.', '- Không đánh giá lại test hoặc đổi API/mô hình triển khai.', '',
             '| Mô hình | Log-loss ↓ | AUC ↑ | Brier ↓ | Accuracy |', '|---|---:|---:|---:|---:|']
    for row in report.itertuples(index=False):
        lines.append(f'| {row.model} | {row.log_loss:.6f} | {row.roc_auc:.6f} | {row.brier_score:.6f} | {row.accuracy:.4f} |')
    lines += ['', '## Cách đọc', '',
              '`history_only` dùng 5 đặc trưng người/Part; `history_question_catalog` thêm thống kê câu; `v3_full` dùng cả 17 đặc trưng câu/tag/lịch sử gặp lại. Ba mô hình dùng cùng cấu hình LightGBM để đối chiếu đặc trưng; v2 là artifact cũ và có thời gian đầu vào khác.',
              'Baseline tỷ lệ lịch sử không cần train, là đối chứng trực tiếp cho câu hỏi AI có giúp hơn công thức hay không. Chỉ số này đo dự đoán đúng/sai, chưa đo việc gợi ý bài có giúp học tốt hơn.',
              'Validation này từng dùng ở v2. Kết quả là bằng chứng phát triển trên mẫu Riiid hiện có, chưa là kiểm định độc lập hoặc chất lượng trên app. Xem cohort câu mới (ít dòng), calibration và khoảng bất định theo người trong các báo cáo kèm theo. Chưa có cohort người hoàn toàn mới trong validation hiện tại.',
              'Bước tiếp: lấy holdout mới chưa dùng để chọn mô hình; kiểm tra replay/inference đặc trưng và ánh xạ nhãn câu trong app trước khi triển khai.']
    (output/'SUMMARY.md').write_text('\n'.join(lines)+'\n', encoding='utf-8')
    print(report.to_string(index=False), flush=True)
    print(f'COMPLETE={output}\nSELECTED={selected}', flush=True)


if __name__ == '__main__':
    main()
