"""
app/affect/fusion.py
────────────────────────────────────────────────────────────
Fusion layer — combines LSTM affect vector and FER emotion vector
into a single fused state vector for the RL engine.

FUSION STRATEGY:
  Step 1 — Temporal weighting of FER occasions:
    occasion_1 (question shown)  → weight 0.3  (anticipation, weak signal)
    occasion_2 (result shown)    → weight 0.7  (real reaction, strong signal)
    fer_combined = 0.7 * fer_2 + 0.3 * fer_1  then renormalize

  Step 2 — Concatenation:
    fused = [lstm_vector(4,) | fer_combined(7,)] → (11,)

  The RL engine receives the full 11-dimensional vector directly.
  No further transformation is applied here — the RL agent learns
  the relationship between the two signal spaces during training.

FUSED VECTOR LAYOUT (11 floats):
  Index 0:  CONCENTRATING   (LSTM)
  Index 1:  BORED           (LSTM)
  Index 2:  FRUSTRATED      (LSTM)
  Index 3:  CONFUSED        (LSTM)
  Index 4:  angry           (FER)
  Index 5:  disgust         (FER)
  Index 6:  fear            (FER)
  Index 7:  happy           (FER)
  Index 8:  neutral         (FER)
  Index 9:  sad             (FER)
  Index 10: surprise        (FER)

FER IS OPTIONAL:
  If FER is unavailable (API failure, no camera), fuse() returns
  only the LSTM vector (4,) with fer_available=False in the response.
  The RL engine handles both shapes — this is flagged in the response
  so the RL engine can decide how to handle the missing modality.
────────────────────────────────────────────────────────────
"""

import numpy as np

from app.utils.logger import logger


# ── Temporal weighting constants ──────────────────────────────────────────────
# Occasion 2 (result shown) carries more weight because the learner's
# emotional reaction to seeing their result is more diagnostically
# informative than their anticipatory state when the question appears.
OCCASION_1_WEIGHT: float = 0.3   # question shown — anticipation
OCCASION_2_WEIGHT: float = 0.7   # result shown  — real reaction


def combine_fer_occasions(
    fer_vector_1: np.ndarray,
    fer_vector_2: np.ndarray,
) -> np.ndarray:
    """
    Combine two FER occasion vectors into one using temporal weighting.

    Occasion 2 (result shown) is weighted more heavily because the
    learner's reaction to seeing their result is the primary emotional
    signal. Occasion 1 provides pre-question baseline context.

    Args:
        fer_vector_1: FER vector (7,) from occasion 1 (question shown)
        fer_vector_2: FER vector (7,) from occasion 2 (result shown)

    Returns:
        Combined FER vector (7,) normalized to sum to 1.0
    """
    # ── Weighted average ──────────────────────────────────────────────────────
    combined = OCCASION_2_WEIGHT * fer_vector_2 + OCCASION_1_WEIGHT * fer_vector_1

    # ── Renormalize to ensure sum = 1.0 ──────────────────────────────────────
    # Weighted average of two normalized vectors is already normalized,
    # but floating point arithmetic can introduce tiny errors — fix them.
    total = combined.sum()
    if total > 0:
        combined = combined / total

    return combined.astype(np.float32)


def fuse(
    lstm_vector:  dict[str, float],
    fer_vector_1: np.ndarray | None,
    fer_vector_2: np.ndarray | None,
) -> dict:
    """
    Fuse LSTM affect vector with FER emotion vectors into the RL state vector.

    FER is optional — if either or both FER vectors are None (API failure,
    no camera), the function returns only the LSTM vector with a flag
    indicating FER was unavailable.

    Args:
        lstm_vector:  dict from affect_model.predict()
                      {"CONCENTRATING": f, "BORED": f, "FRUSTRATED": f, "CONFUSED": f}
        fer_vector_1: np.ndarray (7,) from occasion 1, or None if unavailable
        fer_vector_2: np.ndarray (7,) from occasion 2, or None if unavailable

    Returns:
        {
          "fused_vector":   list[float]  — 11 floats (or 4 if FER unavailable)
          "lstm_vector":    dict[str, float]  — raw LSTM output
          "fer_vector":     dict[str, float] | None  — combined FER output
          "fer_available":  bool  — False if FER was skipped
          "vector_dim":     int   — 11 (with FER) or 4 (without FER)
        }
    """
    # ── Convert LSTM dict → numpy array (fixed class order) ──────────────────
    lstm_classes = ["CONCENTRATING", "BORED", "FRUSTRATED", "CONFUSED"]
    lstm_np = np.array(
        [lstm_vector[cls] for cls in lstm_classes],
        dtype=np.float32,
    )

    # ── Handle FER availability ───────────────────────────────────────────────
    fer_available = fer_vector_1 is not None and fer_vector_2 is not None

    if not fer_available:
        # FER unavailable — return LSTM-only vector
        # Log which occasion was missing for debugging
        if fer_vector_1 is None and fer_vector_2 is None:
            logger.warning("Fusion: both FER occasions unavailable — LSTM only")
        elif fer_vector_1 is None:
            logger.warning("Fusion: FER occasion 1 unavailable — LSTM only")
        else:
            logger.warning("Fusion: FER occasion 2 unavailable — LSTM only")

        return {
            "fused_vector":  lstm_np.tolist(),
            "lstm_vector":   lstm_vector,
            "fer_vector":    None,
            "fer_available": False,
            "vector_dim":    4,
        }

    # ── Combine two FER occasions → single FER vector ────────────────────────
    fer_combined = combine_fer_occasions(fer_vector_1, fer_vector_2)

    # ── Concatenate LSTM (4,) + FER (7,) → fused (11,) ───────────────────────
    fused_np = np.concatenate([lstm_np, fer_combined])

    # ── Build FER class dict for response readability ─────────────────────────
    fer_classes = ["angry", "disgust", "fear", "happy", "neutral", "sad", "surprise"]
    fer_dict    = {cls: float(fer_combined[i]) for i, cls in enumerate(fer_classes)}

    logger.info(
        f"Fusion complete | "
        f"lstm=[{', '.join(f'{v:.3f}' for v in lstm_np)}] | "
        f"fer=[{', '.join(f'{v:.3f}' for v in fer_combined)}] | "
        f"fused_dim={len(fused_np)}"
    )

    return {
        "fused_vector":  fused_np.tolist(),   # 11 floats for RL engine
        "lstm_vector":   lstm_vector,          # raw LSTM dict for debugging
        "fer_vector":    fer_dict,             # combined FER dict for debugging
        "fer_available": True,
        "vector_dim":    11,
    }