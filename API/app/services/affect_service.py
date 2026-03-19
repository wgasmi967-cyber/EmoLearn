"""
app/services/affect_service.py
────────────────────────────────────────────────────────────
Singleton loader and inference wrapper for the LSTM affect model.

LOADS (all from app/affect/model/):
  affect_lstm_model.keras  — Keras 3 native format
  affect_ohe.pkl           — OneHotEncoder fitted on skill labels
  affect_output_norm.pkl   — Baker & Botelho output normalization dict
                             {"min": np.ndarray(4,), "max": np.ndarray(4,)}

NOTE ON SCALING:
  No StandardScaler or any other input scaler is applied.
  The training pipeline used raw feature vectors from feature_extractor.py.

OUTPUT:
  predict() returns ONLY the soft probability vector — a dict of 4 floats
  that sum to 1.0. No argmax, no predicted_state, no confidence field.
  The RL engine and Flutter consume the full distribution directly.

TEMPERATURE SCALING:
  A temperature parameter T is applied after the LSTM softmax to flatten
  the overconfident output distribution. T=1.0 = no change. T>1.0 = flatter
  distribution = minority classes (BORED, FRUSTRATED, CONFUSED) get more
  relative probability mass. Tune TEMPERATURE constant to calibrate.

AFFECT CLASSES (index order must match training label encoding):
  0 → CONCENTRATING
  1 → BORED
  2 → FRUSTRATED
  3 → CONFUSED
────────────────────────────────────────────────────────────
"""

import os
import pickle

import numpy as np

from app.utils.logger import logger


# ── Path constants ─────────────────────────────────────────────────────────────

MODEL_DIR        = os.path.join("app", "affect", "model")
LSTM_MODEL_PATH  = os.path.join(MODEL_DIR, "affect_lstm_model.keras")
OHE_PATH         = os.path.join(MODEL_DIR, "affect_ohe.pkl")
OUTPUT_NORM_PATH = os.path.join(MODEL_DIR, "affect_output_norm.pkl")

# Index order must exactly match training label encoding.
AFFECT_CLASSES = ["CONCENTRATING", "BORED", "FRUSTRATED", "CONFUSED"]

# Truncate sequences longer than this to prevent memory overflow.
MAX_SEQUENCE_LEN = 400

# ── Temperature scaling constant ──────────────────────────────────────────────
# WHY THIS EXISTS:
# The LSTM was trained on ASSISTments data where ~65-70% of labels are
# CONCENTRATING. This class imbalance causes the softmax output to be
# overconfident toward CONCENTRATING even when behavioral signals clearly
# indicate BORED, FRUSTRATED, or CONFUSED.
#
# Temperature scaling flattens the raw softmax distribution BEFORE Baker &
# Botelho normalization runs, giving minority classes a fair chance to
# accumulate probability mass.
#
# Formula: prob[i] = prob[i] ^ (1/T) then renormalize
#   T = 1.0 → no change (original softmax)
#   T = 2.0 → moderately flatter (recommended starting point)
#   T = 3.0 → significantly flatter
#   T > 5.0 → approaches uniform distribution (too aggressive)
#
# Tune this value by observing prediction diversity on real student sequences.
# Increase T if CONCENTRATING still dominates. Decrease T if predictions
# become too uniform and lose discriminative power.
TEMPERATURE: float = 2.0


# ── Model loader class ─────────────────────────────────────────────────────────

class AffectModelLoader:
    """
    Loads all three LSTM affect model artefacts on instantiation and
    exposes a predict() method that returns the raw soft probability vector.

    Inference pipeline:
      float32 cast → truncate → batch dim → LSTM softmax →
      temperature scaling → Baker & Botelho normalization →
      soft probability vector (4 values summing to 1.0)

    No argmax, no confidence, no predicted_state is computed here.
    The caller (affect_router.py, RL engine, Flutter) decides how to
    interpret the distribution.
    """

    def __init__(self):
        logger.info("AffectModelLoader: loading artefacts...")

        self._model     = self._load_keras_model()
        self._ohe       = self._load_pickle(OHE_PATH,         "affect_ohe.pkl")
        self._out_norm  = self._load_pickle(OUTPUT_NORM_PATH, "affect_output_norm.pkl")

        logger.info("AffectModelLoader: all artefacts loaded successfully")
        logger.info(f"Temperature scaling: T={TEMPERATURE}")

    # ── Private loaders ───────────────────────────────────────────────────────

    def _load_keras_model(self):
        """
        Load the Keras 3 LSTM model from .keras native format.
        TensorFlow imported inside method to defer its slow startup cost.
        """
        if not os.path.isfile(LSTM_MODEL_PATH):
            raise RuntimeError(
                f"LSTM model file not found at: '{LSTM_MODEL_PATH}'\n"
                f"Expected file : affect_lstm_model.keras\n"
                f"Expected path : app/affect/model/affect_lstm_model.keras"
            )

        try:
            import tensorflow as tf
        except ImportError:
            raise RuntimeError(
                "TensorFlow is not installed. Run: pip install tensorflow==2.16.1"
            )

        logger.info(f"Loading Keras model from: {LSTM_MODEL_PATH}")
        model = tf.keras.models.load_model(LSTM_MODEL_PATH)
        logger.info("Keras LSTM model loaded successfully")
        return model

    def _load_pickle(self, path: str, filename: str):
        """Load a pickle artefact — raises RuntimeError if file missing."""
        if not os.path.isfile(path):
            raise RuntimeError(
                f"Required artefact not found at: '{path}'\n"
                f"Place '{filename}' inside: app/affect/model/"
            )

        logger.info(f"Loading pickle artefact: {path}")
        with open(path, "rb") as f:
            obj = pickle.load(f)
        logger.info(f"Loaded: {filename}")
        return obj

    # ── Public properties ─────────────────────────────────────────────────────

    @property
    def ohe(self):
        """
        Expose the OHE encoder so affect_router can pass it to
        extract_action_features() without importing service internals.
        """
        return self._ohe

    # ── Inference ─────────────────────────────────────────────────────────────

    def predict(self, sequence_np: np.ndarray) -> dict[str, float]:
        """
        Run affect inference and return the raw soft probability vector.

        Pipeline (6 steps):
          1. float32 cast        — no input scaling, match training format
          2. truncate            — keep last MAX_SEQUENCE_LEN timesteps
          3. batch dimension     — (T,F) → (1,T,F) for Keras
          4. LSTM forward pass   — raw softmax probabilities shape (4,)
          5. temperature scaling — flatten overconfident distribution
          6. Baker & Botelho     — rescale using per-class min/max
          7. return vector       — 4 floats summing to 1.0

        Args:
            sequence_np: np.ndarray shape (T, F), dtype float32.

        Returns:
            dict[str, float] — 4 keys summing to 1.0:
            {
              "CONCENTRATING": float,
              "BORED":         float,
              "FRUSTRATED":    float,
              "CONFUSED":      float,
            }
        """

        # ── Step 1: Ensure float32, no scaling ───────────────────────────────
        # Training used raw features directly — no scaler was fitted.
        features = sequence_np.astype(np.float32, copy=False)

        # ── Step 2: Truncate to last MAX_SEQUENCE_LEN timesteps ───────────────
        # Keep only the most recent actions — recent behavior is more
        # predictive of current affect state than older behavior.
        if features.shape[0] > MAX_SEQUENCE_LEN:
            features = features[-MAX_SEQUENCE_LEN:]

        # ── Step 3: Add batch dimension ───────────────────────────────────────
        # Keras expects (batch_size, T, F) — single sample so batch_size=1.
        batch = np.expand_dims(features, axis=0)

        # ── Step 4: LSTM forward pass ─────────────────────────────────────────
        # Returns shape (1, 4) softmax probabilities — [0] gives shape (4,).
        raw_probs = self._model.predict(batch, verbose=0)[0]

        # ── Step 5: Temperature scaling ───────────────────────────────────────
        # Flattens the overconfident softmax distribution before normalization.
        # Raises each probability to the power (1/T) then renormalizes.
        #
        # Mathematical effect:
        #   T=1.0: [0.72, 0.18, 0.06, 0.04] → unchanged
        #   T=2.0: [0.85, 0.43, 0.24, 0.20] ^ 0.5 → [0.92, 0.66, 0.49, 0.45]
        #          after renorm → [0.36, 0.26, 0.19, 0.18]  ← minority classes viable
        #   T=3.0: even flatter
        #
        # Note: we apply this to probabilities directly (not logits) because
        # we don't have access to pre-softmax logits from the Keras model.
        # prob^(1/T) is a valid approximation when working post-softmax.
        if TEMPERATURE != 1.0:
            scaled_probs = np.power(raw_probs, 1.0 / TEMPERATURE)
            raw_probs    = scaled_probs / scaled_probs.sum()  # renormalize

        # ── Step 6: Baker & Botelho output normalization ──────────────────────
        # Rescales per-class probabilities using training-set min/max so
        # minority classes (BORED, FRUSTRATED, CONFUSED) reach usable ranges.
        # Applied AFTER temperature scaling for compounded effect.
        mins = self._out_norm["min"]
        maxs = self._out_norm["max"]

        probs_norm = (raw_probs - mins) / (maxs - mins + 1e-8)
        probs_norm = np.clip(probs_norm, 0.0, 1.0)
        probs_norm = probs_norm / probs_norm.sum()  # renormalize → sums to 1.0

        # ── Step 7: Return soft probability vector ────────────────────────────
        # No argmax, no confidence, no predicted_state.
        # The full distribution is the output — callers interpret it themselves.
        return {
            cls: float(probs_norm[i])
            for i, cls in enumerate(AFFECT_CLASSES)
        }


# ── Global singleton ──────────────────────────────────────────────────────────
# Instantiated at import time — loads artefacts as soon as FastAPI starts.
# If any required file is missing, raises RuntimeError before first request.
affect_model = AffectModelLoader()