"""Tag-free v3 inference on server-built app statistics. Never loads Riiid catalog."""
from functools import lru_cache
import hashlib
import json
from pathlib import Path

import joblib
import numpy as np
import pandas as pd
from pydantic import BaseModel, ConfigDict, Field, model_validator

DIRECTORY = Path(__file__).resolve().parents[1] / 'models/v3_app_shadow'
COLUMNS = ['part', 'user_acc', 'attempt_count', 'user_part_acc', 'user_part_count',
           'question_acc', 'question_count', 'question_unseen']


class QuestionFeatures(BaseModel):
    model_config = ConfigDict(extra='forbid', allow_inf_nan=False)
    part: int = Field(strict=True, ge=1, le=7)
    user_acc: float = Field(strict=True, ge=0, le=1)
    attempt_count: int = Field(strict=True, ge=0, le=1_000_000_000)
    user_part_acc: float = Field(strict=True, ge=0, le=1)
    user_part_count: int = Field(strict=True, ge=0, le=1_000_000_000)
    question_acc: float = Field(strict=True, ge=0, le=1)
    question_count: int = Field(strict=True, ge=0, le=1_000_000_000)
    question_unseen: int = Field(strict=True, ge=0, le=1)

    @model_validator(mode='after')
    def consistent(self):
        if self.user_part_count > self.attempt_count:
            raise ValueError('Part count exceeds total count')
        if self.question_unseen != int(self.question_count == 0):
            raise ValueError('Unseen flag disagrees with question count')
        for count, rate in [(self.attempt_count, self.user_acc), (self.user_part_count, self.user_part_acc)]:
            lower, upper = 1 / (count + 2), (count + 1) / (count + 2)
            if rate < lower - 1e-12 or rate > upper + 1e-12:
                raise ValueError('History rate disagrees with smoothed count')
        return self


class QuestionInput(BaseModel):
    model_config = ConfigDict(extra='forbid')
    question_id: int = Field(strict=True, ge=1)
    features: QuestionFeatures


class QuestionBatchRequest(BaseModel):
    model_config = ConfigDict(extra='forbid')
    feature_version: str
    questions: list[QuestionInput] = Field(min_length=1, max_length=200)

    @model_validator(mode='after')
    def contract(self):
        if self.feature_version != 'app_question_catalog_v1':
            raise ValueError('Unknown feature version')
        if len({q.question_id for q in self.questions}) != len(self.questions):
            raise ValueError('Duplicate question IDs')
        return self


@lru_cache(maxsize=1)
def load_model():
    manifest = json.loads((DIRECTORY / 'manifest.json').read_text(encoding='utf-8'))
    path = DIRECTORY / 'model.joblib'
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    if (manifest['artifact_sha256'] != digest or manifest['feature_columns'] != COLUMNS
            or manifest['model'] != 'lightgbm_question_catalog_v3'
            or manifest['feature_version'] != 'app_question_catalog_v1'
            or manifest['mode'] != 'app_observation_only'):
        raise ValueError('Observation model manifest/hash mismatch')
    saved = joblib.load(path)
    if saved['feature_columns'] != COLUMNS:
        raise ValueError('Artifact feature contract mismatch')
    return saved['model'], manifest


def model_status():
    try:
        _, manifest = load_model()
        return {**{k: manifest[k] for k in ['model', 'mode', 'feature_version', 'artifact_sha256']}, 'status': 'ready'}
    except (OSError, ValueError, KeyError):
        return {'status': 'unavailable', 'mode': 'app_observation_only'}


def predict_questions(request: QuestionBatchRequest):
    model, manifest = load_model()
    frame = pd.DataFrame([q.features.model_dump() for q in request.questions], columns=COLUMNS)
    probabilities = model.predict_proba(frame)[:, list(model.classes_).index(1)]
    if not np.isfinite(probabilities).all() or not ((probabilities >= 0) & (probabilities <= 1)).all():
        raise ValueError('Invalid model probabilities')
    return {
        **{key: manifest[key] for key in ['model', 'mode', 'feature_version', 'artifact_sha256']},
        'questions': [{'question_id': q.question_id, 'probability': float(p)}
                      for q, p in zip(request.questions, probabilities)],
    }
