"""API-role and optional-shadow tests; injected predictors never load artifacts."""
import importlib.util
import os
from pathlib import Path
import sys
from types import ModuleType
import unittest
from unittest.mock import Mock, patch

from fastapi import HTTPException
from pydantic import BaseModel, ValidationError


def load_api(shadow=True, unavailable=False):
    predictor = ModuleType("predictor")
    predictor.ARTIFACT_SHA256 = "fixture-v2-hash"
    predictor.predict_probability = Mock(return_value={"model": "lightgbm_v2", "probability": 0.6})
    question = ModuleType("question_predictor")
    question.QuestionBatchRequest = type("QuestionBatchRequest", (BaseModel,), {"__annotations__": {}})
    question.model_status = Mock(return_value={"status": "unavailable" if unavailable else "ready", "artifact_sha256": "fixture-v3-hash"})
    question.predict_questions = Mock(return_value={"fixture": True})
    spec = importlib.util.spec_from_file_location("api_runtime_fixture", Path(__file__).with_name("api.py"))
    module = importlib.util.module_from_spec(spec)
    # A blocked shadow import proves that disabled v3 does not load its module.
    with patch.dict(os.environ, {"AI_QUESTION_SHADOW_ENABLED": "1" if shadow else "0"}), \
         patch.dict(sys.modules, {"predictor": predictor, "question_predictor": question if shadow else None}):
        spec.loader.exec_module(module)
    return module, predictor, question


class APIRuntimeTests(unittest.TestCase):
    def test_health_distinguishes_candidate_from_validated_ability(self):
        api, predictor, question = load_api()
        data = api.health()
        self.assertEqual(data["artifact_sha256"], "fixture-v2-hash")
        self.assertEqual(data["model"], "lightgbm_v2")
        self.assertEqual(data["primary_model"]["target"], "answer_correctness_probability")
        self.assertEqual(data["primary_model"]["educational_validation"], "not_established")
        self.assertEqual(data["question_model"]["role"], "experimental_shadow")
        self.assertEqual(data["question_model"]["artifact_sha256"], "fixture-v3-hash")
        predictor.predict_probability.assert_not_called()
        question.predict_questions.assert_not_called()

    def test_disabled_shadow_import_is_not_required_and_endpoint_fails_closed(self):
        api, predictor, question = load_api(shadow=False)
        self.assertEqual(api.health()["question_model"]["status"], "disabled")
        self.assertEqual(api.health()["model"], "lightgbm_v2")
        with self.assertRaises(HTTPException) as raised:
            api.question_prediction_disabled()
        self.assertEqual(raised.exception.status_code, 503)
        question.model_status.assert_not_called()
        predictor.predict_probability.assert_not_called()

    def test_unavailable_shadow_does_not_change_primary_status(self):
        api, _, _ = load_api(unavailable=True)
        self.assertEqual(api.health()["status"], "ok")
        self.assertEqual(api.health()["question_model"]["status"], "unavailable")

    def test_primary_request_and_prediction_mapping_stays_unchanged(self):
        api, predictor, _ = load_api()
        values = dict(part=5, answered_count=30, correct_count=20,
                      part_answered_count=30, part_correct_count=20)
        output = api.predict(api.PredictionRequest(**values))
        self.assertEqual(output["probability"], 0.6)
        predictor.predict_probability.assert_called_once_with(**values)
        with self.assertRaises(ValidationError):
            api.PredictionRequest(**{**values, "part": True})
        with self.assertRaises(ValidationError):
            api.PredictionRequest(**{**values, "part": 8})

    def test_shadow_keeps_existing_route_and_error_contract(self):
        api, _, question = load_api()
        self.assertIn("/predict/questions", [route.path for route in api.app.routes])
        request = question.QuestionBatchRequest()
        self.assertEqual(api.question_prediction(request), {"fixture": True})
        question.predict_questions.side_effect = ValueError("fixture invalid model")
        with self.assertRaises(HTTPException) as raised:
            api.question_prediction(request)
        self.assertEqual(raised.exception.status_code, 503)


if __name__ == "__main__":
    unittest.main()
