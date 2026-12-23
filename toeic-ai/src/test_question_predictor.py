import unittest
from unittest.mock import patch

import numpy as np
from pydantic import ValidationError

from question_predictor import QuestionBatchRequest, predict_questions, load_model, model_status


def payload():
    return {'feature_version': 'app_question_catalog_v1', 'questions': [
        {'question_id': 1, 'features': {'part': 5, 'user_acc': .5, 'attempt_count': 0,
         'user_part_acc': .5, 'user_part_count': 0, 'question_acc': .5,
         'question_count': 0, 'question_unseen': 1}}]}


class QuestionPredictorTests(unittest.TestCase):
    def test_real_packaged_artifact_and_batch_predictions(self):
        data = payload()
        data['questions'].append({'question_id': 999999, 'features': dict(data['questions'][0]['features'])})
        result = predict_questions(QuestionBatchRequest.model_validate(data))
        self.assertEqual(result['mode'], 'app_observation_only')
        self.assertEqual(result['model'], 'lightgbm_question_catalog_v3')
        self.assertEqual([q['question_id'] for q in result['questions']], [1, 999999])
        # IDs are correlation keys, never features or Riiid catalog lookups.
        self.assertEqual(result['questions'][0]['probability'], result['questions'][1]['probability'])
        self.assertTrue(all(0 <= q['probability'] <= 1 for q in result['questions']))
        self.assertEqual(model_status()['status'], 'ready')

    def test_invalid_features_versions_and_duplicate_ids_rejected(self):
        for key, value in [('part', True), ('part', 8), ('attempt_count', -1),
                           ('user_acc', np.nan), ('question_acc', float('inf')),
                           ('question_unseen', 0), ('user_acc', .8), ('user_part_count', 1)]:
            data = payload(); data['questions'][0]['features'][key] = value
            with self.subTest(key=key, value=value), self.assertRaises(ValidationError):
                QuestionBatchRequest.model_validate(data)
        for mutate in [lambda d: d.update(feature_version='unknown'),
                       lambda d: d['questions'].append(d['questions'][0]),
                       lambda d: d['questions'][0]['features'].update(tag_acc=.5),
                       lambda d: d.update(questions=[]),
                       lambda d: d.update(questions=d['questions'] * 201)]:
            data = payload(); mutate(data)
            with self.assertRaises(ValidationError): QuestionBatchRequest.model_validate(data)

    def test_hash_mismatch_fails_closed(self):
        load_model.cache_clear()
        with patch('question_predictor.hashlib.sha256') as digest:
            digest.return_value.hexdigest.return_value = '0' * 64
            with self.assertRaisesRegex(ValueError, 'mismatch'): load_model()
        load_model.cache_clear()
        self.assertEqual(model_status()['status'], 'ready')


if __name__ == '__main__': unittest.main()
