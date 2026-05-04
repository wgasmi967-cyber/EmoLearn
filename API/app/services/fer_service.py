"""
app/affect/fer_service.py
────────────────────────────────────────────────────────────
FER (Facial Emotion Recognition) service.

MODEL:
  dima806/facial_emotions_image_detection
  - ViT-based, 85.8M params, 91% accuracy on FER2013
  - 7 classes: angry, disgust, fear, happy, neutral, sad, surprise
  - Hosted on HuggingFace hf-inference provider

HF API FORMAT (image-classification):
  URL:     https://router.huggingface.co/hf-inference/models/{model_id}
  Method:  POST
  Headers: Authorization: Bearer {token}
           Content-Type: application/octet-stream
  Body:    raw image bytes (JPEG or PNG)
  Response: [{"label": "angry", "score": 0.912}, ...]
            sorted by score descending, all 7 classes returned

AGGREGATION:
  For each frame → top class + confidence score
  accumulator[top_class] += confidence
  After all frames → normalize → probability vector (7,)

  Confidence-weighted frequency means high-confidence frames
  (clear frontal face) contribute more than low-confidence frames
  (blurry, partial face, bad lighting).

ERROR HANDLING:
  - Single frame fails → skip, continue
  - All frames fail   → raise FerServiceError
  - FER is optional   → caller handles missing gracefully
────────────────────────────────────────────────────────────
"""

import base64

import httpx
import numpy as np

from app.utils.config import settings
from app.utils.logger import logger


# ── Constants ──────────────────────────────────────────────────────────────────

# HF router URL for image-classification (hf-inference provider)
#
# IMPORTANT — why no ":fastest" suffix here:
# The ":fastest" / ":featherless-ai" suffix applies ONLY to the
# OpenAI-compatible chat completions endpoint (router.huggingface.co/v1/...).
# For non-LLM tasks like image-classification, the correct format is the
# hf-inference path below — no provider suffix in the URL or body.
# The LLM uses: POST /v1/chat/completions  body: {"model": "...:featherless-ai"}
# The FER uses: POST /hf-inference/models/{model_id}  body: raw image bytes
FER_MODEL_ID = "dima806/facial_emotions_image_detection"
FER_API_URL  = f"https://router.huggingface.co/hf-inference/models/{FER_MODEL_ID}"

# FER class names — fixed alphabetical order matching what the HF API returns
# This order determines the layout of the FER probability vector (7,)
FER_CLASSES = ["angry", "disgust", "fear", "happy", "neutral", "sad", "surprise"]

# ── Aggregation to 3 classes ────────────────────────────────────────────────
# Target classes: happy, neutral, confused
# confused = angry + disgust + fear + sad + surprise
AGG_CLASSES = ["happy", "neutral", "confused"]


def _aggregate_to_3(fer_vec_7: np.ndarray) -> np.ndarray:
    """
    Aggregate 7-dim FER vector to 3 classes: [happy, neutral, confused].

    Input order (7): [angry, disgust, fear, happy, neutral, sad, surprise]
    Output order (3): [happy, neutral, confused]
    """
    angry, disgust, fear, happy, neutral, sad, surprise = fer_vec_7.tolist()

    confused = angry + disgust + fear + sad + surprise

    vec3 = np.array([happy, neutral, confused], dtype=np.float32)

    total = vec3.sum()
    if total > 0:
        vec3 = vec3 / total

    return vec3

# Timeout per frame — ViT inference on hf-inference can be slow on cold start
FRAME_TIMEOUT = 30.0


# ── Custom exception ──────────────────────────────────────────────────────────

class FerServiceError(Exception):
    """Raised when all frames fail — no FER signal could be produced."""
    pass


# ── Internal: single frame API call ──────────────────────────────────────────

async def _call_fer_api_single_frame(
    image_bytes: bytes,
    client:      httpx.AsyncClient,
) -> dict[str, float] | None:
    """
    Call the HuggingFace hf-inference API for one image frame.

    Sends raw image bytes as application/octet-stream.
    The HF image-classification API accepts raw bytes directly —
    no base64 encoding needed at the HTTP level (we decode it from
    the Flutter base64 string first, then send the raw bytes).

    Args:
        image_bytes: Raw JPEG or PNG bytes for one frame
        client:      Shared async HTTP client (connection reuse across frames)

    Returns:
        dict mapping each FER class name to its probability score,
        or None if this frame failed for any reason.
    """
    headers = {
        "Authorization": f"Bearer {settings.HUGGINGFACE_TOKEN}",
        "Content-Type":  "application/octet-stream",
    }

    try:
        response = await client.post(
            FER_API_URL,
            content=image_bytes,
            headers=headers,
            timeout=FRAME_TIMEOUT,
        )

        # ── Handle known non-200 responses ────────────────────────────────────
        if response.status_code == 503:
            logger.warning("FER API 503 — model loading (cold start), skipping frame")
            return None

        if response.status_code == 429:
            logger.warning("FER API 429 — rate limited, skipping frame")
            return None

        if response.status_code == 401:
            # Token issue — log clearly, this affects all frames
            logger.error("FER API 401 — invalid or missing HuggingFace token")
            return None

        if response.status_code != 200:
            logger.warning(f"FER API {response.status_code} — unexpected, skipping frame")
            return None

        # ── Parse response ────────────────────────────────────────────────────
        # HF image-classification returns a list sorted by score descending:
        # [
        #   {"label": "angry",   "score": 0.9124},
        #   {"label": "neutral", "score": 0.0431},
        #   {"label": "sad",     "score": 0.0201},
        #   ...all 7 classes...
        # ]
        data = response.json()

        if not isinstance(data, list) or len(data) == 0:
            logger.warning(f"FER API unexpected response format: {data} — skipping frame")
            return None

        # Build complete dict with all 7 classes
        # Lowercase label to match FER_CLASSES
        scores = {item["label"].lower(): float(item["score"]) for item in data}

        # Ensure all 7 classes present — default 0.0 for any missing
        result = {cls: scores.get(cls, 0.0) for cls in FER_CLASSES}

        return result

    except httpx.TimeoutException:
        logger.warning("FER API timeout — skipping frame")
        return None
    except Exception as exc:
        logger.warning(f"FER API unexpected error — skipping frame | {exc}")
        return None


# ── Public: process a full set of frames ─────────────────────────────────────

async def process_frames(frames_b64: list[str]) -> np.ndarray:
    """
    Process a list of base64-encoded image frames through the FER API.

    Pipeline per frame:
      1. Decode base64 string → raw bytes
      2. POST raw bytes to HF image-classification API
      3. Get top predicted class + its confidence score
      4. Add confidence score to that class's accumulator

    After all frames:
      5. Normalize accumulator → probability vector (7,) summing to 1.0

    This is confidence-weighted frequency aggregation:
      - Each frame casts a "vote" for its top emotion
      - The vote weight equals the model's confidence for that prediction
      - High-confidence frames (clear face) outweigh low-confidence ones
      - Result: one normalized FER vector per occasion

    Args:
        frames_b64: List of base64-encoded image strings (JPEG or PNG)
                    Expected: 5 frames per occasion

    Returns:
        np.ndarray shape (3,) dtype float32, values sum to 1.0
        Order: [happy, neutral, confused]

    Raises:
        FerServiceError: if every single frame failed to process
    """
    # ── Confidence-weighted accumulator ───────────────────────────────────────
    # Each class accumulates the sum of confidence scores from frames
    # where it was the top predicted emotion
    accumulator      = {cls: 0.0 for cls in FER_CLASSES}
    successful_frames = 0

    # ── Process all frames sharing one HTTP client ────────────────────────────
    # Single AsyncClient = TCP connection pooling = lower per-frame latency
    async with httpx.AsyncClient() as client:
        for i, frame_b64 in enumerate(frames_b64):

            # ── Decode base64 → raw bytes ─────────────────────────────────────
            # Flutter sends base64-encoded JPEG frames
            # We decode them here and send raw bytes to the HF API
            try:
                image_bytes = base64.b64decode(frame_b64)
            except Exception as exc:
                logger.warning(f"FER frame {i+1}: base64 decode failed — skipping | {exc}")
                continue

            # ── Call FER API for this frame ───────────────────────────────────
            scores = await _call_fer_api_single_frame(image_bytes, client)

            if scores is None:
                # API call failed for this frame — skip it silently
                continue

            # ── Confidence-weighted vote ──────────────────────────────────────
            # Find the emotion the model is most confident about
            top_class      = max(scores, key=scores.get)
            top_confidence = scores[top_class]

            # Add confidence to accumulator — not a binary vote but weighted
            # Frame confidence 0.91 contributes ~3x more than 0.30
            accumulator[top_class] += top_confidence
            successful_frames += 1

            logger.debug(
                f"FER frame {i+1}/{len(frames_b64)} | "
                f"top={top_class} ({top_confidence:.3f})"
            )

    # ── Guard: all frames failed ──────────────────────────────────────────────
    if successful_frames == 0:
        raise FerServiceError(
            f"FER: 0/{len(frames_b64)} frames processed successfully. "
            f"Check HuggingFace token, model availability, and image format. "
            f"Model: {FER_MODEL_ID}"
        )

    logger.info(
        f"FER: {successful_frames}/{len(frames_b64)} frames processed | "
        f"accumulator: { {k: f'{v:.3f}' for k, v in accumulator.items()} }"
    )

    # ── Normalize → probability vector ────────────────────────────────────────
    raw_vector = np.array(
        [accumulator[cls] for cls in FER_CLASSES],
        dtype=np.float32,
    )

    total = raw_vector.sum()

    if total == 0.0:
        # Return uniform over 3 classes as safe fallback
        logger.warning("FER: all confidence scores were 0.0 — returning uniform distribution (3 classes)")
        return np.ones(len(AGG_CLASSES), dtype=np.float32) / len(AGG_CLASSES)

    normalized = raw_vector / total

    # ── Aggregate 7 → 3 ─────────────────────────────────────────────────────
    agg_vec = _aggregate_to_3(normalized)

    return agg_vec

    logger.info(
        "FER vector: " +
        " | ".join(f"{cls}={normalized[i]:.3f}" for i, cls in enumerate(FER_CLASSES))
    )

    return normalized
