"""Package the existing tag-free ablation for app observation, without training."""
import json
from pathlib import Path
import shutil

import joblib

from train_experiment import sha256

ROOT = Path(__file__).resolve().parents[1]
RUN = ROOT / 'experiments/v3_20261105T080309Z_19311015'
COLUMNS = ['part', 'user_acc', 'attempt_count', 'user_part_acc', 'user_part_count',
           'question_acc', 'question_count', 'question_unseen']


def main():
    source = RUN / 'models/history_question_catalog.joblib'
    artifact = joblib.load(source)
    if artifact['feature_columns'] != COLUMNS:
        raise ValueError('Unexpected feature contract')
    output = ROOT / 'models/v3_app_shadow'
    output.mkdir(exist_ok=False)
    shutil.copyfile(source, output / 'model.joblib')
    manifest = {
        'model': 'lightgbm_question_catalog_v3',
        'mode': 'app_observation_only',
        'feature_version': 'app_question_catalog_v1',
        'training_feature_version': artifact['feature_config']['feature_version'],
        'feature_columns': COLUMNS,
        'artifact_sha256': sha256(output / 'model.joblib'),
        'source_run': artifact['run_id'],
        'source_sha256': sha256(source),
        'training_rows': artifact['training_rows'],
        'limitation': 'Riiid-trained tag-free ablation; app catalog is built only from other app learners. App quality is unverified. No Riiid question IDs or catalog are used for app questions.',
    }
    (output / 'manifest.json').write_text(json.dumps(manifest, indent=2), encoding='utf-8')
    print(f'Packaged observation model: {output}; v2 unchanged; no training.')


if __name__ == '__main__':
    main()
