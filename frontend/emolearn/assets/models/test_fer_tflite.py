"""Validate emotion_vit_int8.tflite on a static photo -- no Flutter, no camera.

Replicates exactly what the Dart app does:
  - resize face image to 224x224
  - normalize RGB to [-1, 1]  ((p/255 - 0.5) / 0.5)
  - feed NHWC [1, 224, 224, 3]
  - read logits, softmax
  - collapse the 7 raw labels into the app's 3 buckets:
        happy      = happy
        neutral    = neutral + sad
        frustrated = angry + disgust + fear + surprise
  - print to the console AND append to fer_test_result.txt

USAGE
-----
    pip install tensorflow pillow numpy
    python test_fer_tflite.py path/to/face.jpg

If the dominant bucket matches the expression in the photo, the model +
preprocessing are correct and the app will work once the .tflite is bundled.
Check fer_test_result.txt for the saved result.
"""

import sys
from pathlib import Path

import numpy as np
from PIL import Image

try:
    import tensorflow as tf  # TFLite interpreter ships with tensorflow
except ImportError:  # fallback to the standalone runtime
    import tflite_runtime.interpreter as tflite_rt

    tf = None

HERE = Path(__file__).resolve().parent
MODEL_PATH = HERE / "emotion_vit_int8.tflite"
LABELS_PATH = HERE / "emotion_labels.txt"
RESULT_PATH = HERE / "fer_test_result.txt"
INPUT_SIZE = 224

# Same 3-bucket mapping the Dart app uses (_mapEmotion).
BUCKET_OF = {
    "happy": "happy",
    "happiness": "happy",
    "neutral": "neutral",
    "sad": "neutral",
    "sadness": "neutral",
    # angry, disgust, fear, surprise, ... -> frustrated (default below)
}


def to_bucket(label: str) -> str:
    return BUCKET_OF.get(label.lower().strip(), "frustrated")


def load_labels() -> list[str]:
    return [
        line.strip()
        for line in LABELS_PATH.read_text(encoding="utf-8").splitlines()
        if line.strip()
    ]


def preprocess(image_path: str) -> np.ndarray:
    img = Image.open(image_path).convert("RGB").resize((INPUT_SIZE, INPUT_SIZE))
    arr = np.asarray(img, dtype=np.float32) / 255.0
    arr = (arr - 0.5) / 0.5  # -> [-1, 1], same as the Dart app
    return arr[np.newaxis, ...]  # NHWC [1, 224, 224, 3]


def softmax(x: np.ndarray) -> np.ndarray:
    e = np.exp(x - np.max(x))
    return e / e.sum()


def main() -> None:
    if len(sys.argv) < 2:
        print("usage: python test_fer_tflite.py path/to/face.jpg")
        sys.exit(1)
    if not MODEL_PATH.exists():
        print(f"ERROR: {MODEL_PATH.name} not found. Run convert_hf_to_tflite.py first.")
        sys.exit(1)

    labels = load_labels()
    inp = preprocess(sys.argv[1])

    if tf is not None:
        interp = tf.lite.Interpreter(model_path=str(MODEL_PATH))
    else:
        interp = tflite_rt.Interpreter(model_path=str(MODEL_PATH))
    interp.allocate_tensors()

    in_detail = interp.get_input_details()[0]
    out_detail = interp.get_output_details()[0]
    print(f"input  shape={in_detail['shape']} dtype={in_detail['dtype']}")
    print(f"output shape={out_detail['shape']} dtype={out_detail['dtype']}")

    interp.set_tensor(in_detail["index"], inp.astype(in_detail["dtype"]))
    interp.invoke()
    logits = interp.get_tensor(out_detail["index"])[0]

    probs = softmax(logits)
    ranked = sorted(zip(labels, probs), key=lambda kv: kv[1], reverse=True)

    # Collapse the 7 raw labels into the app's 3 buckets.
    buckets = {"happy": 0.0, "neutral": 0.0, "frustrated": 0.0}
    for label, p in zip(labels, probs):
        buckets[to_bucket(label)] += float(p)
    dominant = max(buckets, key=buckets.get)

    from datetime import datetime

    lines = [
        "=" * 60,
        f"time   : {datetime.now().isoformat(timespec='seconds')}",
        f"image  : {sys.argv[1]}",
        f"model  : {MODEL_PATH.name}",
        "raw 7-label scores:",
        *[f"  {label:10s} {p * 100:5.1f}%" for label, p in ranked],
        "3-bucket result (what the app uses):",
        f"  happy      {buckets['happy'] * 100:5.1f}%",
        f"  neutral    {buckets['neutral'] * 100:5.1f}%  (neutral + sad)",
        f"  frustrated {buckets['frustrated'] * 100:5.1f}%  (angry/disgust/fear/surprise)",
        f"DOMINANT: {dominant}",
        "=" * 60,
        "",
    ]
    report = "\n".join(lines)

    print("\n" + report)
    with RESULT_PATH.open("a", encoding="utf-8") as fh:
        fh.write(report)
    print(f"Saved -> {RESULT_PATH}")


if __name__ == "__main__":
    main()
