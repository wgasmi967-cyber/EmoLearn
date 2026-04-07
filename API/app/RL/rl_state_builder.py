"""
app/RL/rl_state_builder.py
────────────────────────────────────────────────────────────
RL State Builder — assembles the 11-dimensional state vector
and computes LSTM emotional deltas.

STATE VECTOR LAYOUT (11 floats):
  Index 0-3:    KS metrics (from SessionKnowledgeState.rl_vector)
    0: mastery_estimate
    1: recent_accuracy
    2: hint_rate_norm
    3: questions_completed_norm
  
  Index 4-7:    LSTM affect vector
    4: CONCENTRATING
    5: BORED
    6: FRUSTRATED
    7: CONFUSED
  
  Index 8-10:   FER emotion vector
    8: happy
    9: neutral
    10: confused

LSTM DELTAS:
  Computed by comparing current LSTM state with previous LSTM state.
  Used by the policy to detect state changes (e.g., increasing frustration).

MODULAR DESIGN:
  - Works with or without FER (fallback to 8-dim if FER unavailable)
  - Takes computed vectors as input (non-blocking)
  - Preserves existing KS, LSTM, FER computation logic
  - No modifications to existing services
────────────────────────────────────────────────────────────
"""

from typing import Optional, Dict
import numpy as np

from app.schemas.Knowledge_state import SessionKnowledgeState
from app.utils.logger import logger


# ────────────────────────────────────────────────────────────────────────────
# LSTM Delta Computation
# ────────────────────────────────────────────────────────────────────────────

def compute_lstm_deltas(
    lstm_now: Dict[str, float],
    lstm_prev: Optional[Dict[str, float]] = None,
) -> Dict[str, float]:
    """
    Compute change deltas for LSTM emotional states.
    
    Deltas indicate emotional trajectory (e.g., frustration increasing).
    Used by the policy to detect state transitions and apply modifiers.
    
    Args:
        lstm_now:  Current LSTM dict {"CONCENTRATING": f, "BORED": f, ...}
        lstm_prev: Previous LSTM dict (same structure), or None if first prediction
    
    Returns:
        Dict of deltas: {"Δconcentrated": f, "Δbored": f, ...}
        If lstm_prev is None, returns zero deltas.
    """
    lstm_classes = ["CONCENTRATING", "BORED", "FRUSTRATED", "CONFUSED"]
    delta_names = ["Δconcentrated", "Δbored", "Δfrustrated", "Δconfused"]
    
    if lstm_prev is None:
        # First prediction — no previous state
        logger.debug("compute_lstm_deltas: No previous LSTM state, returning zero deltas")
        return {name: 0.0 for name in delta_names}
    
    deltas = {}
    for cls, delta_name in zip(lstm_classes, delta_names):
        now = lstm_now.get(cls, 0.0)
        prev = lstm_prev.get(cls, 0.0)
        delta = now - prev
        deltas[delta_name] = round(delta, 4)
    
    logger.debug(f"LSTM deltas computed: {deltas}")
    return deltas


# ────────────────────────────────────────────────────────────────────────────
# State Vector Assembly
# ────────────────────────────────────────────────────────────────────────────

class RLStateBuilder:
    """
    Assembles the RL state vector from KS, LSTM, and FER components.
    Handles the complete transformation from session data to policy input.
    """
    
    def __init__(self):
        logger.info("RLStateBuilder initialized")
    
    def build_state_vector(
        self,
        ks: SessionKnowledgeState,
        lstm_vector: Dict[str, float],
        fer_vector: Optional[Dict[str, float]] = None,
        lstm_prev: Optional[Dict[str, float]] = None,
    ) -> Dict:
        """
        Assemble the complete RL state vector (11-dim or 8-dim).
        
        Pipeline:
        1. Extract KS metrics (4-dim)
        2. Extract LSTM vector (4-dim)
        3. Extract FER vector (3-dim) if available
        4. Compute LSTM deltas
        5. Return assembled state with metadata
        
        Args:
            ks:        SessionKnowledgeState object
            lstm_vector: Dict from LSTM model output
            fer_vector: Dict with {"happy": f, "neutral": f, "confused": f}
                       or None if FER unavailable
            lstm_prev:  Previous LSTM state for delta computation (optional)
        
        Returns:
            {
              "state_vector":     list[float]  — 11 floats (or 8 if FER unavailable)
              "ks_metrics":       dict  — KS fields
              "lstm_vector":      dict  — LSTM fields
              "lstm_deltas":      dict  — LSTM change deltas
              "fer_vector":       dict | None  — FER fields (if available)
              "fer_available":    bool  — Whether FER was included
              "vector_dim":       int   — 11 or 8
              "mastery_zone":     str   — "zone_1" | "zone_2" | "zone_3"
            }
        """
        # ── Step 1: Extract KS metrics (4-dim) ────────────────────────────────
        ks_vector = np.array(ks.rl_vector, dtype=np.float32)
        
        # ── Step 2: Extract LSTM vector (4-dim) ───────────────────────────────
        lstm_classes = ["CONCENTRATING", "BORED", "FRUSTRATED", "CONFUSED"]
        lstm_np = np.array(
            [lstm_vector.get(cls, 0.0) for cls in lstm_classes],
            dtype=np.float32,
        )
        
        # ── Step 3: Extract FER vector (3-dim, optional) ──────────────────────
        fer_available = fer_vector is not None
        
        if fer_available:
            fer_np = np.array(
                [fer_vector.get("happy", 0.0), fer_vector.get("neutral", 0.0), fer_vector.get("confused", 0.0)],
                dtype=np.float32,
            )
            # Concatenate: KS (4) + LSTM (4) + FER (3) = 11-dim
            state_vector_np = np.concatenate([ks_vector, lstm_np, fer_np])
            state_dim = 11
        else:
            # FER unavailable — use KS (4) + LSTM (4) = 8-dim
            logger.warning("FER unavailable — using 8-dim state vector (KS + LSTM only)")
            state_vector_np = np.concatenate([ks_vector, lstm_np])
            state_dim = 8
        
        # ── Step 4: Compute LSTM deltas ──────────────────────────────────────
        lstm_deltas = compute_lstm_deltas(lstm_vector, lstm_prev)
        
        # ── Step 5: Classify mastery zone ────────────────────────────────────
        mastery = ks.mastery_estimate
        if mastery < 0.3:
            mastery_zone = "zone_1"
        elif mastery <= 0.7:
            mastery_zone = "zone_2"
        else:
            mastery_zone = "zone_3"
        
        logger.info(
            f"State vector built | "
            f"dim={state_dim} | "
            f"mastery={mastery:.3f} | "
            f"zone={mastery_zone} | "
            f"fer_available={fer_available}"
        )
        
        return {
            "state_vector": state_vector_np.tolist(),
            "ks_metrics": {
                "mastery_estimate": round(ks.mastery_estimate, 4),
                "recent_accuracy": round(ks.recent_accuracy, 4),
                "hint_rate_norm": round(ks.hint_rate_norm, 4),
                "questions_completed": ks.questions_completed,
            },
            "lstm_vector": lstm_vector,
            "lstm_deltas": lstm_deltas,
            "fer_vector": fer_vector,
            "fer_available": fer_available,
            "vector_dim": state_dim,
            "mastery_zone": mastery_zone,
        }
    
    def extract_ks_metrics_for_policy(self, ks: SessionKnowledgeState) -> Dict[str, float]:
        """
        Extract KS metrics needed by the policy rule engine.
        Convenience method to get policy-relevant fields from KS.
        
        Args:
            ks: SessionKnowledgeState object
        
        Returns:
            Dict with policy-relevant KS fields
        """
        return {
            "mastery": ks.mastery_estimate,
            "recent_acc": ks.recent_accuracy,
            "hint_rate": ks.hint_rate_norm,
            "questions_completed": ks.questions_completed,
            "recent_correct": ks.recent_correct,
            "recent_hints": ks.recent_hints,
            "recent_attempts": ks.recent_attempts,
        }