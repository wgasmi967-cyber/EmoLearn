# 🎭 Emotion Capture Module — `emotion_vit_huggingface.py`

> Part of the **EmoLearn** project  
> Records 5 seconds of video, detects facial emotions frame by frame, and returns a 3-class probability vector.

---

## 📌 What Does This File Do?

`emotion_capture.py` is a Python script that:

1. **Opens your camera** (webcam or phone IP camera)
2. **Records for exactly 5 seconds** — no manual stop needed
3. **Detects a face** in every single frame using OpenCV
4. **Classifies the emotion** on each detected face using a HuggingFace AI model
5. **Maps all emotions** into 3 simplified classes: `happy`, `neutral`, `frustrated`
6. **Calculates a probability vector** — how often each emotion appeared across all frames
7. **Closes the camera automatically** and prints the result

---

## 🧠 HuggingFace Model

| Field        | Value |
|--------------|-------|
| **Model ID** | `trpakov/vit-face-expression` |
| **Architecture** | Vision Transformer (ViT) |
| **Task** | Image Classification |
| **HuggingFace URL** | https://huggingface.co/trpakov/vit-face-expression |
| **License** | Apache 2.0 |

### Original Model Labels (7 classes) → Mapped to 3 classes

| Raw Label | Mapped To |
|-----------|-----------|
| `happy` / `happiness` | ✅ **happy** |
| `neutral` | ✅ **neutral** |
| `sad` / `sadness` | ✅ **neutral** |
| `angry` | ➡️ **frustrated** |
| `fear` | ➡️ **frustrated** |
| `disgust` | ➡️ **frustrated** |
| `surprise` | ➡️ **frustrated** |

---

## 📥 Input

| Input | Description |
|-------|-------------|
| **Camera feed** | Webcam (default: index `0`) or IP camera stream URL |
| **Duration** | 5 seconds of video (configurable via `--duration`) |
| **Frame content** | Any frame containing a human face |

The script processes **every frame** it can capture in 5 seconds — no frame skipping.  
Frames with **no face detected are ignored** and do not count toward the total.

---

## 📤 Output

### Terminal Output (example)
```
═════════════════════════════════════════════
  EMOTION CAPTURE RESULT
═════════════════════════════════════════════
  Total frames with face :   20
  Happy      count / prob:    4  /  0.2000
  Neutral    count / prob:   10  /  0.5000
  Frustrated count / prob:    6  /  0.3000
═════════════════════════════════════════════

  Vector → {'happy': 0.2, 'neutral': 0.5, 'frustrated': 0.3}
```

### Python Return Value
The `main()` function returns a **Python dictionary**:
```python
{
    "happy":      0.2,    # 4 out of 20 frames
    "neutral":    0.5,    # 10 out of 20 frames
    "frustrated": 0.3     # 6 out of 20 frames
}
```

> ✅ The three values always **sum to 1.0**  
> ✅ Each value = `count of frames for that class / total frames with a face detected`

---

## ⚙️ Installation

### Requirements
```bash
pip install opencv-python pillow transformers torch torchvision
```

### Full requirements list

| Package | Purpose |
|---------|---------|
| `opencv-python` | Camera access + face detection |
| `pillow` | Image conversion for the model |
| `transformers` | HuggingFace pipeline |
| `torch` + `torchvision` | PyTorch backend for the ViT model |

---

## 🚀 Commands

### Basic usage (default webcam, 5 seconds)
```bash
python emotion_capture.py
```

### Use a different webcam (e.g. second camera)
```bash
python emotion_capture.py --camera 1
```

### Use a phone as IP camera
```bash
python emotion_capture.py --camera http://192.168.1.5:8080/video
```
> 📱 Install **IP Webcam** app (Android) or **EpocCam** (iOS) on your phone first

### Change recording duration
```bash
python emotion_capture.py --duration 10
```

### Change resolution (lower = faster processing)
```bash
python emotion_capture.py --width 320 --height 240
```

### Use a custom HuggingFace model
```bash
python emotion_capture.py --model your-username/your-model
```

### Provide a HuggingFace token (for private models)
```bash
python emotion_capture.py --token hf_xxxxxxxxxxxxxxxx
```
> Or set it as an environment variable:
> ```bash
> set HF_TOKEN=hf_xxxxxxxxxxxxxxxx        # Windows
> export HF_TOKEN=hf_xxxxxxxxxxxxxxxx     # Linux/Mac
> ```

---

## 🔢 All Arguments

| Argument | Default | Description |
|----------|---------|-------------|
| `--camera` | `0` | Camera index (0, 1, …) or IP stream URL |
| `--model` | `trpakov/vit-face-expression` | HuggingFace model ID |
| `--token` | env `HF_TOKEN` | HuggingFace auth token |
| `--width` | `640` | Frame width in pixels |
| `--height` | `480` | Frame height in pixels |
| `--duration` | `5` | Recording duration in seconds |

---

## 🔌 Using the Output in Another Script

```python
from emotion_capture import main

# Run capture and get the vector
result = main()

print(result["happy"])       # e.g. 0.2
print(result["neutral"])     # e.g. 0.5
print(result["frustrated"])  # e.g. 0.3
```



## ⚠️ Common Errors

| Error | Cause | Fix |
|-------|-------|-----|
| `Could not open camera source: 0` | No webcam detected | Try `--camera 1` or check USB connection |
| `Inference error: ...` | Model failed on a frame | Usually a bad crop — script skips it automatically |
| `No faces were detected` | Bad lighting or no face in frame | Improve lighting, sit closer to camera |
| `ModuleNotFoundError` | Missing package | Run `pip install transformers torch opencv-python pillow` |
| `OSError: Can't load model` | Wrong model ID or no internet | Check model name on HuggingFace |

---

## 👤 Authors

- **Emotion capture script** — EmoLearn team  
- **ViT model** — [trpakov](https://huggingface.co/trpakov) on HuggingFace
