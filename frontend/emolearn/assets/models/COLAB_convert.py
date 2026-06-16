"""
================================================================================
  NOTEBOOK -- convert dima806/facial_emotions_image_detection to TFLite
  using ai-edge-torch (the converter that handles Vision Transformers correctly).
  Runs on Kaggle or Google Colab (Linux; CPU runtime is fine).
  Paste each "# %% CELL" block into its own cell and run top to bottom.

  KAGGLE SETUP (do this first):
    1. New Notebook -> right panel "Settings":
         - Internet: ON   (needs a phone-verified Kaggle account)
         - Accelerator: None/CPU is fine
    2. Run the cells. The .tflite is written to /kaggle/working/ and appears in
       the right-side "Output" panel -- download it from there (Cell 4 shows how).
================================================================================

Why a Linux notebook: ai-edge-torch is Linux-only, so it cannot run on the
Windows dev box. onnx2tf (the Windows option) miscompiles this ViT
(verified: 5/25 agreement), so do NOT use it.

The produced model matches the Flutter app exactly:
  - input : NHWC [1, 224, 224, 3], pixels normalized to [-1, 1] (mean/std = 0.5)
  - output: [1, 7] logits in this label order (already in emotion_labels.txt):
        0 sad, 1 disgust, 2 angry, 3 neutral, 4 fear, 5 surprise, 6 happy
"""

# %% CELL 1 -- install, then DO A FRESH RESTART of the kernel before Cell 2.
# Do NOT pin numpy here -- downgrading numpy corrupts transformers/scipy in this
# session ("numpy has no attribute '_no_nep50_warning'"). Validate the .tflite
# locally on the PC instead (test_fer_tflite.py), not in Cell 3.
!pip install -q ai-edge-torch transformers


# %% CELL 2 -- load model, wrap for NHWC input, convert to TFLite (float32)
# Plain float32 convert: guaranteed to work on any ai-edge-torch version.
# Produces a correct but large (~330 MB) model. Shrink it later with Cell 5.
import torch
from transformers import AutoModelForImageClassification

# ai-edge-torch was renamed to litert-torch; use whichever exposes convert().
try:
    import litert_torch as aet
    assert hasattr(aet, "convert")
except (ImportError, AssertionError):
    import ai_edge_torch as aet

MODEL_ID = "dima806/facial_emotions_image_detection"

hf = AutoModelForImageClassification.from_pretrained(MODEL_ID).eval()
print("LABEL ORDER (must match emotion_labels.txt):")
for i in sorted(hf.config.id2label):
    print(" ", i, hf.config.id2label[i])


class NHWCLogits(torch.nn.Module):
    """Accepts channel-LAST (NHWC) input like the Dart app, transposes to NCHW
    internally for the ViT, returns logits. (Replaces the removed
    ai_edge_torch.to_channel_last_io helper.)"""

    def __init__(self, m):
        super().__init__()
        self.m = m

    def forward(self, pixel_values):  # NHWC [1,224,224,3] in
        x = pixel_values.permute(0, 3, 1, 2).contiguous()  # -> NCHW
        return self.m(pixel_values=x).logits


model_nhwc = NHWCLogits(hf).eval()

# Sample is NHWC [1, 224, 224, 3] (the converted model's input layout).
sample = (torch.randn(1, 224, 224, 3),)

# --- dynamic int8 weight quantization (~87 MB, ~3-4x faster, no calibration) ---
from litert_torch.quantize.pt2e_quantizer import (
    PT2EQuantizer,
    get_symmetric_quantization_config,
)
from litert_torch.quantize.quant_config import QuantConfig
from torch.ao.quantization.quantize_pt2e import prepare_pt2e, convert_pt2e

quantizer = PT2EQuantizer().set_global(
    get_symmetric_quantization_config(is_per_channel=True, is_dynamic=True)
)
exported = torch.export.export_for_training(model_nhwc, sample).module()
prepared = prepare_pt2e(exported, quantizer)
quantized = convert_pt2e(prepared)

edge_model = aet.convert(
    quantized, sample, quant_config=QuantConfig(pt2e_quantizer=quantizer)
)
edge_model.export("emotion_vit_int8.tflite")

import os
print("exported emotion_vit_int8.tflite",
      round(os.path.getsize("emotion_vit_int8.tflite") / 1e6, 1), "MB")


# %% CELL 3 -- validate the TFLite matches the original model (should be ~24-25/25)
import numpy as np
import tensorflow as tf

interp = tf.lite.Interpreter(model_path="emotion_vit_int8.tflite")
interp.allocate_tensors()
ind = interp.get_input_details()[0]
outd = interp.get_output_details()[0]
print("input shape:", ind["shape"], "dtype:", ind["dtype"])

agree = 0
N = 25
for s in range(N):
    rng = np.random.default_rng(s)
    img = rng.uniform(-1, 1, size=(1, 224, 224, 3)).astype(np.float32)  # NHWC [-1,1]
    with torch.no_grad():
        pt = hf(pixel_values=torch.from_numpy(img.transpose(0, 3, 1, 2))).logits.numpy()[0]
    interp.set_tensor(ind["index"], img.astype(ind["dtype"]))
    interp.invoke()
    tl = interp.get_tensor(outd["index"])[0]
    agree += int(pt.argmax() == tl.argmax())
print(f"TFLite vs PyTorch argmax agreement: {agree}/{N}")


# %% CELL 4 -- make the file downloadable
import os, shutil

# KAGGLE: copy into /kaggle/working so it shows in the right-side "Output" panel.
# Then click the file there -> the "..." menu -> Download.
if os.path.isdir("/kaggle/working"):
    dst = "/kaggle/working/emotion_vit_int8.tflite"
    if os.path.abspath("emotion_vit_int8.tflite") != dst:
        shutil.copyfile("emotion_vit_int8.tflite", dst)
    print("Saved to", dst, "-", round(os.path.getsize(dst) / 1e6, 1), "MB")
    print("Download it from the right-side 'Output' panel.")
else:
    # COLAB fallback:
    from google.colab import files
    files.download("emotion_vit_int8.tflite")

# ============================================================================
# AFTER DOWNLOAD (on your Windows PC):
#   1. Put emotion_vit_int8.tflite into:
#        frontend/emolearn/assets/models/emotion_vit_int8.tflite
#   2. (optional) validate locally:
#        cd frontend/emolearn/assets/models
#        python test_fer_tflite.py C:\path\to\a_face.jpg
#   3. Rebuild so the asset is bundled:
#        cd frontend/emolearn
#        flutter clean && flutter pub get && flutter run
#
# FALLBACK: if CELL 2's quantization errors out (ai-edge-torch API drift),
# replace the quant block with a plain float32 convert (larger ~330 MB file):
#     edge_model = ai_edge_torch.convert(model_nhwc, sample)
#     edge_model.export("emotion_vit_int8.tflite")
# The Dart code auto-detects float32 vs int8, so either works -- int8 is just
# smaller. Prefer int8 for a shippable app size.
# ============================================================================
