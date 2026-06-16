"""Convert dima806/facial_emotions_image_detection (PyTorch ViT, Hugging Face)
into a TensorFlow Lite model the Flutter app can run.

Pipeline (Windows-friendly, no ai-edge-torch / no WSL needed):
    PyTorch  --torch.onnx-->  ONNX  --onnx2tf-->  TFLite (float32, NHWC)

Output: emotion_vit_int8.tflite  (the Dart code auto-detects float32 vs int8,
so a float32 model works and is far more reliable for a ViT.)

The exported TFLite takes NHWC input [1, 224, 224, 3] with pixels normalized to
[-1, 1] (mean=0.5, std=0.5) -- exactly what the Flutter app feeds. onnx2tf
auto-converts the ONNX NCHW layout to NHWC.

Label order (must match emotion_labels.txt):
    0 sad, 1 disgust, 2 angry, 3 neutral, 4 fear, 5 surprise, 6 happy

USAGE
-----
    pip install -U onnx2tf tensorflow onnx onnxruntime onnxsim onnx_graphsurgeon sng4onnx
    python convert_hf_to_tflite.py
"""

import shutil
import subprocess
import sys
from pathlib import Path

import torch
from transformers import AutoModelForImageClassification

MODEL_ID = "dima806/facial_emotions_image_detection"
HERE = Path(__file__).resolve().parent
ONNX_PATH = HERE / "emotion_vit.onnx"
TF_OUT_DIR = HERE / "_onnx2tf_out"
FINAL_TFLITE = HERE / "emotion_vit_int8.tflite"
INPUT_SIZE = 224


class LogitsOnly(torch.nn.Module):
    """HF returns an object; ONNX export needs a plain tensor -> return logits."""

    def __init__(self, model: torch.nn.Module) -> None:
        super().__init__()
        self.model = model

    def forward(self, pixel_values: torch.Tensor) -> torch.Tensor:
        return self.model(pixel_values=pixel_values).logits


def main() -> None:
    print(f"Loading {MODEL_ID} ...")
    hf_model = AutoModelForImageClassification.from_pretrained(MODEL_ID).eval()
    print("Model label order (index -> label):")
    for idx in sorted(hf_model.config.id2label):
        print(f"  {idx}: {hf_model.config.id2label[idx]}")

    wrapped = LogitsOnly(hf_model).eval()

    # NCHW dummy input; onnx2tf converts the layout to NHWC for TFLite.
    dummy = torch.zeros(1, 3, INPUT_SIZE, INPUT_SIZE)

    print(f"Exporting ONNX -> {ONNX_PATH.name} ...")
    torch.onnx.export(
        wrapped,
        (dummy,),
        str(ONNX_PATH),
        input_names=["pixel_values"],
        output_names=["logits"],
        opset_version=17,
        dynamic_axes=None,  # fixed batch=1 for a static, delegate-friendly graph
    )

    print("Converting ONNX -> TFLite via onnx2tf ...")
    if TF_OUT_DIR.exists():
        shutil.rmtree(TF_OUT_DIR)
    subprocess.run(
        [
            sys.executable, "-m", "onnx2tf",
            "-i", str(ONNX_PATH),
            "-o", str(TF_OUT_DIR),
            "-osd",            # output signaturedefs
            "-cotof",          # check accuracy vs onnx (float)
        ],
        check=True,
    )

    # onnx2tf writes several variants; prefer the plain float32 one.
    candidates = sorted(TF_OUT_DIR.glob("*_float32.tflite")) or sorted(
        TF_OUT_DIR.glob("*.tflite")
    )
    if not candidates:
        raise SystemExit("onnx2tf produced no .tflite file; check its output above.")
    chosen = candidates[0]
    shutil.copyfile(chosen, FINAL_TFLITE)

    print(f"\nDone -> {FINAL_TFLITE}  (from {chosen.name})")
    print("Verify emotion_labels.txt order matches the list printed above, then:")
    print("  cd ../../ && flutter clean && flutter pub get && flutter run")


if __name__ == "__main__":
    main()
