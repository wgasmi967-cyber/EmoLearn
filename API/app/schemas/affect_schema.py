"""
app/schemas/affect_schema.py
────────────────────────────────────────────────────────────
Pydantic v2 schemas for the Affect Detection module.
────────────────────────────────────────────────────────────
"""

from pydantic import BaseModel, Field


class ActionLog(BaseModel):
    """
    A single learner interaction event sent from Flutter.
    Fields mirror the ASSISTments dataset format the LSTM was trained on.
    """
    user_id:           str   = Field(...,     description="Unique learner identifier")
    skill:             str   = Field("UNK",   description="Skill or topic tag for this action")
    correct:           float = Field(0.0,     description="1.0 if correct, 0.0 if incorrect")
    hint_count:        float = Field(0.0,     description="Number of hints used on this action")
    attempt_count:     float = Field(1.0,     description="Number of attempts on this action")
    start_time:        str   = Field(...,     description="ISO 8601 timestamp — action start")
    end_time:          str   = Field(...,     description="ISO 8601 timestamp — action end")
    ms_first_response: float = Field(5000.0, description="Fallback response time in ms if timestamps unusable")


class PredictRequest(BaseModel):
    """Identifies which learner to predict affect state for."""
    user_id: str = Field(..., description="Unique learner identifier")


class AffectResponse(BaseModel):
    """
    Affect prediction result returned to Flutter and the RL engine.

    Contains ONLY the soft probability vector — the normalized distribution
    over the 4 affect classes after Baker & Botelho output normalization.

    No argmax, no confidence, no predicted_state, no intervention.
    The RL engine and Flutter consume the full vector as-is and decide
    how to act on it.
    """
    user_id:         str              = Field(..., description="Learner identifier echoed back")
    sequence_length: int              = Field(..., description="Number of actions used for prediction")
    probabilities:   dict[str, float] = Field(..., description=(
        "Soft probability vector over affect classes. "
        "Keys: CONCENTRATING, BORED, FRUSTRATED, CONFUSED. "
        "All 4 values sum to 1.0."
    ))


class LogResponse(BaseModel):
    """Confirmation returned after successfully logging an action."""
    status:        str = Field(..., description="Always 'logged'")
    buffer_length: int = Field(..., description="Total actions currently buffered for this user")