from typing import Literal, Optional

from pydantic import BaseModel, Field, model_validator


class EmotionVector(BaseModel):
    happy: float = Field(..., ge=0.0, le=1.0)
    neutral: float = Field(..., ge=0.0, le=1.0)
    frustrated: float = Field(..., ge=0.0, le=1.0)

    def total(self) -> float:
        return float(self.happy + self.neutral + self.frustrated)

    def to_dict(self) -> dict[str, float]:
        return {
            "happy": float(self.happy),
            "neutral": float(self.neutral),
            "frustrated": float(self.frustrated),
        }


class EmotionResultRequest(BaseModel):
    userId: str = Field(..., min_length=1)
    sessionId: str = Field(..., min_length=1)
    questionId: str = Field(
        ...,
        min_length=1,
        description="Question ID for per-question FER keying",
    )
    trigger: str = Field(
        ...,
        min_length=1,
        description="question_shown, result_shown_correct, or result_shown_incorrect",
    )
    captureId: Optional[str] = Field(None, description="Unique capture identifier")
    vector: EmotionVector
    dominantEmotion: Literal["happy", "neutral", "frustrated"]
    framesWithFace: int = Field(..., ge=0)
    totalFramesProcessed: int = Field(..., ge=0)
    noFaceDetected: bool
    durationSeconds: int = Field(..., ge=1)

    @model_validator(mode="after")
    def validate_counts(self) -> "EmotionResultRequest":
        if self.framesWithFace > self.totalFramesProcessed:
            raise ValueError("framesWithFace must be <= totalFramesProcessed")

        if self.noFaceDetected and self.framesWithFace != 0:
            raise ValueError("noFaceDetected=true requires framesWithFace=0")

        return self


class EmotionResultResponse(BaseModel):
    success: bool
    status: Literal["processed", "no_face"]
    dominantEmotion: Literal["happy", "neutral", "frustrated"]
    badgesUnlocked: list[str]
    sessionId: str
    captureId: Optional[str] = None
