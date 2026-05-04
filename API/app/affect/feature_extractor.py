"""
app/affect/feature_extractor.py
────────────────────────────────────────────────────────────
Converts a raw ActionLog dict into a numeric feature vector
suitable for the LSTM model input.

FEATURE VECTOR LAYOUT:
  Index 0:       log_time          — log1p(time_spent_ms)
  Index 1:       correct           — binarised 0.0 / 1.0
  Index 2:       hint_count        — raw float
  Index 3:       attempt_count     — raw float
  Index 4:       action_idx_norm   — normalised action position in session
  Index 5..end:  skill_ohe         — one-hot encoded skill label

This layout must exactly match the feature engineering used during
LSTM training. Do NOT change field order without retraining the model.

DEPENDENCIES:
  scikit-learn OneHotEncoder — loaded and passed in from AffectModelLoader
  numpy — for array construction
────────────────────────────────────────────────────────────
"""

from datetime import datetime

import numpy as np


def extract_action_features(
    action:     dict,
    ohe,
    action_idx: int,
    max_idx:    int,
) -> np.ndarray:
    """
    Convert a raw action dict into a float32 feature vector.

    Args:
        action:     dict from ActionLog (already .model_dump()'d)
        ohe:        fitted sklearn OneHotEncoder (handle_unknown="ignore")
        action_idx: position of this action in the session (0-based)
        max_idx:    total actions logged so far — used for normalisation

    Returns:
        1-D np.ndarray of shape (5 + n_skill_categories,) dtype float32
    """
    # ── Feature 1: log-scaled time spent ─────────────────────────────────────
    # Prefer computing from ISO timestamps; fall back to ms_first_response.
    try:
        start = datetime.fromisoformat(action["start_time"])
        end   = datetime.fromisoformat(action["end_time"])
        time_spent_ms = max((end - start).total_seconds() * 1000.0, 0.0)
    except Exception:
        # Malformed or missing timestamps — use the explicit fallback field
        time_spent_ms = float(action.get("ms_first_response", 5000.0))

    log_time = float(np.log1p(time_spent_ms))

    # ── Feature 2: correctness — binarise ────────────────────────────────────
    # Training used 1.0 for correct, 0.0 for anything else.
    correct = 1.0 if float(action.get("correct", 0.0)) >= 1.0 else 0.0

    # ── Feature 3 & 4: hint and attempt counts ────────────────────────────────
    hint_count    = float(action.get("hint_count",    0.0))
    attempt_count = float(action.get("attempt_count", 1.0))

    # ── Feature 5: normalised action index ───────────────────────────────────
    # Captures position-in-session context (early vs late in session).
    # Use explicit ternary for the denominator — avoids any ambiguity with
    # Python's builtin max() when max_idx is 0 on the very first action.
    denom           = max_idx if max_idx > 0 else 1
    action_idx_norm = float(action_idx) / float(denom)

    # ── Feature 6+: one-hot encoded skill ────────────────────────────────────
    skill = action.get("skill", "UNK")
    # ohe.transform() returns a scipy sparse matrix in sklearn >= 1.2.
    # toarray() converts it to a dense numpy array before concatenation.
    # handle_unknown="ignore" means unseen skills produce an all-zero row
    # instead of raising an error — safe for production.
    raw_ohe   = ohe.transform([[skill]])
    skill_ohe = raw_ohe.toarray()[0] if hasattr(raw_ohe, "toarray") else raw_ohe[0]

    # ── Concatenate all features into one flat float32 vector ─────────────────
    feature_vector = np.concatenate([
        [log_time, correct, hint_count, attempt_count, action_idx_norm],
        skill_ohe,
    ]).astype(np.float32)

    return feature_vector