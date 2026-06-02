"""
app/schemas/affect_schema.py
────────────────────────────────────────────────────────────
Pydantic v2 schemas for the Affect Detection module.

SCHEMAS:
  ActionLog         — one learner interaction event (LSTM input)
  PredictRequest    — identifies learner for LSTM-only prediction
  AffectResponse    — LSTM-only prediction result
  FramesLog         — 5 base64 frames for one FER occasion
  FusionRequest     — triggers full fusion (LSTM + FER)
  FusionResponse    — fused state vector returned to RL engine
  LogResponse       — confirmation after logging an action
────────────────────────────────────────────────────────────
"""

from pydantic import BaseModel, Field


# ── LSTM schemas (unchanged) ──────────────────────────────────────────────────

class ActionLog(BaseModel):
    """
    A single learner interaction event sent from Flutter.
    Fields mirror the ASSISTments dataset format the LSTM was trained on.
    
    NOTE: skill is resolved from QuestionRegistry using question_id,
    not provided directly by Flutter.
    """
    user_id:           str   = Field(...,     description="Unique learner identifier")
    question_id:       str   = Field(...,     description="Question UUID (resolves skill via QuestionRegistry)")
    correct:           float = Field(0.0,     description="1.0 if correct, 0.0 if incorrect")
    hint_count:        float = Field(0.0,     description="Number of hints used on this action")
    attempt_count:     float = Field(1.0,     description="Number of attempts on this action")
    start_time:        str   = Field(...,     description="ISO 8601 timestamp — action start")
    end_time:          str   = Field(...,     description="ISO 8601 timestamp — action end")
    ms_first_response: float = Field(5000.0, description="Fallback response time in ms if timestamps unusable")
    fer_vector:        dict[str, float] | None = Field(
        default=None,
        description=(
            "Optional frontend-provided FER vector. Expected keys: nb_frames, frustrated, happy, neutral."
        ),
    )


class PredictRequest(BaseModel):
    """Identifies which learner to run LSTM-only prediction for."""
    user_id: str = Field(..., description="Unique learner identifier")


class AffectResponse(BaseModel):
    """
    LSTM-only prediction result.
    Returns soft probability vector over 4 affect classes.
    Used when FER is not involved.
    """
    user_id:         str              = Field(..., description="Learner identifier echoed back")
    sequence_length: int              = Field(..., description="Number of actions used for prediction")
    probabilities:   dict[str, float] = Field(..., description=(
        "Soft probability vector over affect classes. "
        "Keys: CONCENTRATING, BORED, FRUSTRATED, CONFUSED. "
        "Values sum to 1.0."
    ))


class LogResponse(BaseModel):
    """Confirmation returned after successfully logging an action."""
    status:        str = Field(..., description="Always 'logged'")
    buffer_length: int = Field(..., description="Total actions currently buffered for this user")
    xp_earned: int = Field(0, description="XP earned by this action")
    xp_total: int = Field(0, description="Total user XP after this action")
    level: int = Field(1, description="User level after this action")
    new_badges: list[str] = Field(default_factory=list, description="Badges unlocked by this action")
    course_completed: bool = Field(False, description="True when this answer completed the course")
    course_id: str | None = Field(None, description="Course updated by this action")


class HintUnlockRequest(BaseModel):
    user_id: str = Field(..., description="Unique learner identifier")
    session_id: str = Field(..., description="Session identifier")
    question_id: str = Field(..., description="Question identifier")


class HintUnlockResponse(BaseModel):
    question_id: str = Field(..., description="Question identifier")
    hint_2: str = Field(..., description="Unlocked secondary hint")
    remaining_hint_credits: int = Field(..., ge=0, description="Credits left after this request")
    already_unlocked: bool = Field(..., description="True if the hint was already unlocked earlier")


# ── FER schemas ───────────────────────────────────────────────────────────────

class FramesLog(BaseModel):
    """
    5 base64-encoded image frames for one FER occasion.

    Called twice per question episode:
      - Occasion 1: when the question is shown to the learner
      - Occasion 2: when the result is shown after the learner answers

    Flutter captures 5 frames and base64-encodes each one before sending.
    Images should be JPEG or PNG, ideally cropped to the face region.
    """
    user_id:   str       = Field(..., description="Unique learner identifier")
    occasion:  int       = Field(..., description="1 = question shown, 2 = result shown", ge=1, le=2)
    frames_b64: list[str] = Field(..., description=(
        "List of base64-encoded image frames (JPEG or PNG). "
        "Expected length: 5 frames per occasion."
    ), min_length=1, max_length=10)


class FerLogResponse(BaseModel):
    """Confirmation returned after FER frames are processed and stored."""
    status:        str              = Field(..., description="Always 'fer_logged'")
    user_id:       str              = Field(..., description="Learner identifier echoed back")
    occasion:      int              = Field(..., description="Occasion number that was stored")
    frames_processed: int           = Field(..., description="Number of frames successfully processed by FER API")
    top_emotion:   str              = Field(..., description="Dominant emotion detected in this occasion")
    fer_vector:    dict[str, float] = Field(..., description=(
        "Normalized FER probability vector for this occasion. "
        "Keys: happy, neutral, confused. "
        "Values sum to 1.0."
    ))


# ── Fusion schemas ────────────────────────────────────────────────────────────

class FusionRequest(BaseModel):
    """
    Triggers full LSTM + FER fusion for a learner.

    Called by Flutter right after:
      1. POST /affect/log/frames (occasion 2) — FER vector stored
      2. POST /affect/log/action              — LSTM buffer updated

    The backend retrieves the stored FER vectors (both occasions)
    and the LSTM sequence, runs both models, and returns the fused vector.
    """
    user_id: str = Field(..., description="Unique learner identifier")


class FusionResponse(BaseModel):
    """
    Fused state vector returned to Flutter and the RL engine.

    When FER is available (both occasions logged successfully):
      fused_vector = [LSTM(4) | FER_combined(3)] = 7 floats
      vector_dim   = 7

    When FER is unavailable (API failure, no camera):
      fused_vector = [LSTM(4)] = 4 floats
      vector_dim   = 4
      fer_available = False

    The RL engine checks fer_available and vector_dim to determine
    which input format to use.
    """
    user_id:       str                    = Field(..., description="Learner identifier echoed back")
    fused_vector:  list[float]            = Field(..., description=(
        "Fused state vector for the RL engine. "
        "7 floats when FER available [LSTM(4)|FER(3)], "
        "4 floats when FER unavailable [LSTM(4)]."
    ))
    lstm_vector:   dict[str, float]       = Field(..., description=(
        "Raw LSTM soft probability vector. "
        "Keys: CONCENTRATING, BORED, FRUSTRATED, CONFUSED."
    ))
    fer_vector:    dict[str, float] | None = Field(None, description=(
        "Combined FER probability vector (occasion 1 + 2 weighted). "
        "Keys: angry, disgust, fear, happy, neutral, sad, surprise. "
        "None if FER was unavailable."
    ))
    fer_available: bool = Field(..., description="False if FER was skipped due to API failure or missing frames")
    vector_dim:    int  = Field(..., description="11 with FER, 4 without FER")
    sequence_length: int = Field(..., description="Number of LSTM actions used for prediction")
