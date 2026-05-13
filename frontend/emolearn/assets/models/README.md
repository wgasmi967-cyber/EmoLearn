# Emotion Model Assets

Place generated model files in this directory:

- `emotion_vit_int8.tflite`
- `emotion_labels.txt`

## Conversion workflow

Run `convert_hf_to_tflite.py` to export `trpakov/vit-face-expression` from Hugging Face to ONNX, then convert to an int8 TFLite model.

The Flutter runtime expects:

- input: `224x224x3` RGB face crop
- output: logits or probabilities over 7 classes

If the model file is missing, the app will log an error and return a zero vector for that session.
