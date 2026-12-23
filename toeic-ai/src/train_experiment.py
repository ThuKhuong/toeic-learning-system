"""Train isolated candidates against v2 using train/validation only.

This script never evaluates the previously inspected test split or updates the API.
Run from any directory: .venv/Scripts/python.exe src/train_experiment.py
"""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import platform
import time
import uuid

import joblib
import lightgbm
import numpy as np
import pandas as pd
import sklearn
from lightgbm import LGBMClassifier
from sklearn.compose import ColumnTransformer
from sklearn.dummy import DummyClassifier
from sklearn.metrics import (
    accuracy_score, brier_score_loss, f1_score, log_loss, roc_auc_score,
)
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import OneHotEncoder, StandardScaler

ROOT = Path(__file__).resolve().parents[1]


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open('rb') as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b''):
            digest.update(block)
    return digest.hexdigest()


def metrics(labels, probabilities) -> dict:
    probabilities = np.asarray(probabilities)
    if not np.isfinite(probabilities).all() or not ((probabilities >= 0) & (probabilities <= 1)).all():
        raise ValueError('Invalid predicted probabilities')
    predicted = (probabilities >= 0.5).astype(int)
    return {
        'rows': int(len(labels)),
        'roc_auc': float(roc_auc_score(labels, probabilities)) if labels.nunique() == 2 else None,
        'log_loss': float(log_loss(labels, probabilities, labels=[0, 1])),
        'brier_score': float(brier_score_loss(labels, probabilities)),
        'accuracy': float(accuracy_score(labels, predicted)),
        'f1_correct': float(f1_score(labels, predicted, zero_division=0)),
        'f1_incorrect': float(f1_score(labels, predicted, pos_label=0, zero_division=0)),
    }


def pipeline(columns: list[str], *, leaves: int, depth: int, trees: int, regularization: float, threads: int) -> Pipeline:
    numeric = [column for column in columns if column not in ('part', 'elapsed_time_missing')]
    transformations = [
        ('numeric', StandardScaler(), numeric),
        ('part', OneHotEncoder(categories=[[1, 2, 3, 4, 5, 6, 7]], handle_unknown='ignore'), ['part']),
    ]
    if 'elapsed_time_missing' in columns:
        transformations.append(('missing_flag', 'passthrough', ['elapsed_time_missing']))
    return Pipeline([
        ('preprocessor', ColumnTransformer(transformations, remainder='drop')),
        ('classifier', LGBMClassifier(
            objective='binary', n_estimators=trees, learning_rate=0.03,
            num_leaves=leaves, max_depth=depth, min_child_samples=100,
            reg_lambda=regularization, random_state=42, n_jobs=threads, verbosity=-1,
        )),
    ])


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--threads', type=int, default=4)
    args = parser.parse_args()
    if args.threads < 1:
        parser.error('--threads must be positive')
    feature_file = ROOT / 'data/features_v2.csv'
    config_file = ROOT / 'data/feature_config_v2.json'
    reference_file = ROOT / 'models/v2/lightgbm_v2.joblib'
    config = json.loads(config_file.read_text(encoding='utf-8'))
    columns = config['feature_columns']
    # Filter out test immediately. No predictions or model selection use test rows.
    data = pd.read_csv(feature_file)
    data = data.loc[data['split'].isin(['train', 'validation'])].copy()
    if not data['row_id'].is_unique:
        raise ValueError('Duplicate row_id')
    if not data['answered_correctly'].isin([0, 1]).all():
        raise ValueError('Invalid labels')
    if not np.isfinite(data[columns].to_numpy(dtype=float)).all():
        raise ValueError('Non-finite features')
    train = data.loc[data['split'].eq('train')].copy()
    validation = data.loc[data['split'].eq('validation')].copy()
    if train.empty or validation.empty or train['answered_correctly'].nunique() != 2 or validation['answered_correctly'].nunique() != 2:
        raise ValueError('Train and validation must each contain both classes')
    if not set(train['group_id']).isdisjoint(validation['group_id']):
        raise ValueError('Groups cross split boundaries')
    # Every user's training observations must precede validation observations.
    order = data.groupby(['user_id', 'split'])['timestamp'].agg(['min', 'max']).unstack('split')
    if (order[('max', 'train')] > order[('min', 'validation')]).any():
        raise ValueError('User chronology crosses split boundaries')
    y_train = train['answered_correctly'].astype(int)
    y_validation = validation['answered_correctly'].astype(int)
    run_id = datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%SZ') + '_' + uuid.uuid4().hex[:8]
    output = ROOT / 'experiments' / ('training_' + run_id)
    output.mkdir(parents=True, exist_ok=False)
    (output / 'models').mkdir()
    no_time = [column for column in columns if column not in ('prior_elapsed_seconds', 'elapsed_time_missing')]
    candidates = {
        'lgbm_regularized': (columns, dict(leaves=15, depth=5, trees=400, regularization=5.0)),
        'lgbm_depth6': (columns, dict(leaves=31, depth=6, trees=400, regularization=5.0)),
        'lgbm_without_time': (no_time, dict(leaves=15, depth=5, trees=400, regularization=5.0)),
    }
    manifest = {
        'run_id': run_id, 'seed': 42,
        'status': 'running',
        'data': {p.relative_to(ROOT).as_posix(): sha256(p) for p in (feature_file, config_file, reference_file)},
        'environment': {'python': platform.python_version(), 'pandas': pd.__version__, 'numpy': np.__version__, 'sklearn': sklearn.__version__, 'lightgbm': lightgbm.__version__, 'joblib': joblib.__version__},
        'rows': {'train': len(train), 'validation': len(validation)},
        'users': {'train': int(train.user_id.nunique()), 'validation': int(validation.user_id.nunique())},
        'selection_metric': 'validation_log_loss',
        'candidates': {name: {'features': cols, **parameters} for name, (cols, parameters) in candidates.items()},
        'history_policy': config['history_policy'],
        'test_evaluated': False, 'api_model_changed': False,
        'limits': 'Same v2 sample and previously used validation; this is development comparison, not independent test evidence. Riiid evaluation does not establish app accuracy.',
    }
    (output / 'manifest.json').write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding='utf-8')
    print(f'RUN_DIR={output}', flush=True)
    print(f'Train: {len(train)}; validation: {len(validation)}. Test excluded.', flush=True)
    reference = joblib.load(reference_file)
    if reference['feature_columns'] != columns or reference['feature_config'] != config:
        raise ValueError('Reference feature configuration differs from current data configuration')
    results, part_results, probabilities_by_model = [], [], {}

    def evaluate(name, model, feature_columns, seconds):
        index = list(model.classes_).index(1)
        probabilities = model.predict_proba(validation[feature_columns])[:, index]
        probabilities_by_model[name] = probabilities
        result = {'model': name, **metrics(y_validation, probabilities), 'training_seconds': seconds}
        results.append(result)
        for part in sorted(validation['part'].unique()):
            mask = validation['part'].eq(part)
            part_results.append({'model': name, 'part': int(part), **metrics(y_validation.loc[mask], probabilities[mask.to_numpy()])})
        pd.DataFrame(results).sort_values('log_loss').to_csv(output / 'validation_metrics.csv', index=False)
        print(f"{name}: log_loss={result['log_loss']:.6f}, AUC={result['roc_auc']:.6f}, F1_wrong={result['f1_incorrect']:.6f}", flush=True)

    evaluate('reference_v2', reference['model'], columns, 0)
    baseline = DummyClassifier(strategy='prior').fit(train[columns], y_train)
    evaluate('baseline', baseline, columns, 0)
    for name, (feature_columns, parameters) in candidates.items():
        print(f'Training {name}...', flush=True)
        model = pipeline(feature_columns, threads=args.threads, **parameters)
        started = time.perf_counter()
        model.fit(train[feature_columns], y_train)
        seconds = time.perf_counter() - started
        joblib.dump({'model': model, 'feature_columns': feature_columns, 'feature_config': {**config, 'feature_columns': feature_columns}, 'training_rows': len(train), 'classification_threshold': 0.5, 'run_id': run_id, 'status': 'experimental_validation_only'}, output / 'models' / f'{name}.joblib')
        evaluate(name, model, feature_columns, seconds)
    report = pd.DataFrame(results).sort_values(['log_loss', 'model'])
    selected = report.iloc[0]['model']
    pd.DataFrame(part_results).to_csv(output / 'validation_by_part.csv', index=False)
    probabilities = probabilities_by_model[selected]
    prediction_rows = validation[['row_id', 'user_id', 'content_id', 'part', 'answered_correctly']].copy()
    prediction_rows['probability'] = probabilities
    prediction_rows.to_csv(output / 'selected_validation_predictions.csv', index=False)
    # Calibration bins describe held-out validation predictions, not test claims.
    calibration = pd.DataFrame({'probability': probabilities, 'label': y_validation.to_numpy()})
    calibration['bin'] = pd.cut(calibration.probability, bins=np.linspace(0, 1, 11), include_lowest=True)
    calibration.groupby('bin', observed=True).agg(rows=('label', 'size'), mean_probability=('probability', 'mean'), actual_correct_rate=('label', 'mean')).to_csv(output / 'validation_calibration.csv')
    manifest.update({'status': 'complete', 'selected_by_validation': selected, 'reference_sha256_unchanged': sha256(reference_file) == manifest['data']['models/v2/lightgbm_v2.joblib']})
    if not manifest['reference_sha256_unchanged']:
        raise RuntimeError('Reference artifact changed while training')
    (output / 'manifest.json').write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding='utf-8')
    summary = '# Lượt train thử tiếp theo\n\n'
    summary += f'- Run: `{run_id}`\n- Chọn theo validation log-loss: `{selected}`\n- Train: {len(train):,} dòng; validation: {len(validation):,} dòng.\n- Không đánh giá lại test; chưa đổi API hoặc artifact v2.\n\n'
    summary += report.to_csv(index=False) + '\n'
    summary += '\nValidation đã được sử dụng ở v2 nên kết quả này chỉ dùng phát triển mô hình. Cần một tập đánh giá mới trước khi kết luận cải thiện độc lập. Không quy đổi xác suất thành điểm TOEIC hoặc gọi là năng lực thực tế của người dùng app.\n'
    (output / 'SUMMARY.md').write_text(summary, encoding='utf-8')
    print(report.to_string(index=False), flush=True)
    print(f'SELECTED_BY_VALIDATION={selected}\nCOMPLETE={output}', flush=True)


if __name__ == '__main__':
    main()
