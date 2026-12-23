# API Python nhận dữ liệu từ backend và trả xác suất dự đoán của mô hình.
import os

from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, Field

from predictor import predict_probability, ARTIFACT_SHA256

# Có thể tắt dự đoán theo câu trong khi API dự đoán theo Part vẫn chạy.
QUESTION_SHADOW_ENABLED = os.environ.get("AI_QUESTION_SHADOW_ENABLED", "1") != "0"
if QUESTION_SHADOW_ENABLED:
    from question_predictor import QuestionBatchRequest, predict_questions, model_status


app = FastAPI(
    title="TOEIC Internal Part Performance API",
    version="0.1.0",
)


# Kiểm tra Part và các số đếm ngay khi nhận yêu cầu.
class PredictionRequest(BaseModel):
    part: int = Field(strict=True, ge=1, le=7)
    answered_count: int = Field(strict=True, ge=0)
    correct_count: int = Field(strict=True, ge=0)
    part_answered_count: int = Field(strict=True, ge=0)
    part_correct_count: int = Field(strict=True, ge=0)


# Trả trạng thái dịch vụ và phiên bản mô hình đang nạp.
@app.get("/health")
def health():
    return {
        "status": "ok",
        "model": "lightgbm_v2",
        "artifact_sha256": ARTIFACT_SHA256,
        "primary_model": {
            "model": "lightgbm_v2",
            "role": "part_performance_candidate",
            "target": "answer_correctness_probability",
            "educational_validation": "not_established",
        },
        "question_model": {
            **(model_status() if QUESTION_SHADOW_ENABLED else {"status": "disabled"}),
            "enabled": QUESTION_SHADOW_ENABLED,
            "role": "experimental_shadow",
        },
    }


# Chuyển lịch sử sang hàm dự đoán; dữ liệu không hợp lệ trả mã 422.
@app.post("/predict")
def predict(request: PredictionRequest):
    try:
        return predict_probability(
            part=request.part,
            answered_count=request.answered_count,
            correct_count=request.correct_count,
            part_answered_count=request.part_answered_count,
            part_correct_count=request.part_correct_count,
        )
    except ValueError as error:
        raise HTTPException(
            status_code=422,
            detail=str(error),
        ) from error


# API riêng cho dự đoán theo câu ở chế độ quan sát.
if QUESTION_SHADOW_ENABLED:
    @app.post('/predict/questions')
    def question_prediction(request: QuestionBatchRequest):
        try:
            return predict_questions(request)
        except (OSError, ValueError, KeyError) as error:
            raise HTTPException(status_code=503, detail='Question observation model unavailable') from error
else:
    @app.post('/predict/questions')
    def question_prediction_disabled():
        raise HTTPException(status_code=503, detail='Question observation is disabled')
