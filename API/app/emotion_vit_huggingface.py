import os
import argparse
import time
import cv2
import numpy as np
from PIL import Image
from transformers import pipeline

# ──────────────────────────────────────────────
# Emotion → 3-class mapping
# ──────────────────────────────────────────────
def map_emotion(label: str) -> str:
    """
    Map any model label to one of: happy | neutral | frustrated
      - happy      → happy
      - sad/neutral → neutral
      - everything else (angry, fear, disgust, surprise, contempt, …) → frustrated
    """
    label = label.lower().strip()
    if label in ("happy", "happiness"):
        return "happy"
    if label in ("neutral", "sad", "sadness"):
        return "neutral"
    return "frustrated"


def top_mapped_emotion(results) -> str:
    """Return the 3-class label for the highest-scoring raw prediction."""
    if not results:
        return "neutral"
    top = max(results, key=lambda x: x.get("score", 0))
    return map_emotion(top.get("label", "neutral"))


def build_pipeline(model_id: str, token: str):
    print(f"Loading model: {model_id} …")
    kwargs = {"token": token} if token else {}
    return pipeline("image-classification", model=model_id, **kwargs)


def main():
    parser = argparse.ArgumentParser(description="5-second emotion capture → 3-class probability vector")
    #put the token here
    #parser.add_argument("--token",    default=os.environ.get("HF_TOKEN", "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"))
    parser.add_argument("--model",    default="trpakov/vit-face-expression")
    parser.add_argument("--camera",   default="0", help="Camera index or IP-camera URL")
    parser.add_argument("--width",    type=int, default=640)
    parser.add_argument("--height",   type=int, default=480)
    parser.add_argument("--duration", type=int, default=5,  help="Recording duration in seconds")
    args = parser.parse_args()

    # ── Face detector ──────────────────────────
    face_cascade = cv2.CascadeClassifier(
        cv2.data.haarcascades + "haarcascade_frontalface_default.xml"
    )

    # ── Emotion pipeline ───────────────────────
    pipe = build_pipeline(args.model, args.token)

    # ── Open camera (with interactive fallback) ─
    camera_source = args.camera
    while True:
        try:
            source = int(camera_source)
        except ValueError:
            source = camera_source

        print(f"Connecting to camera: {source} …")
        cap = cv2.VideoCapture(source)

        if cap.isOpened():
            print("Connected successfully!")
            break

        print(f"\n[ERROR] Could not open camera source: {source}")
        camera_source = input(
            "\nEnter new IP (e.g. http://192.168.1.5:8080/video) or camera index (e.g. 0): "
        ).strip()
        if not camera_source or camera_source.lower() == "q":
            print("Exiting …")
            return

    print(f"\nRecording for {args.duration} seconds – capturing every frame possible.")
    print("Camera will close automatically.\n")

    # ── Counters ───────────────────────────────
    counts = {"happy": 0, "neutral": 0, "frustrated": 0}
    total_frames_with_face = 0

    start_time = time.time()

    while (time.time() - start_time) < args.duration:
        ret, frame = cap.read()
        if not ret:
            break

        if args.width > 0 and args.height > 0:
            frame = cv2.resize(frame, (args.width, args.height))

        # Detect faces
        gray  = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY)
        faces = face_cascade.detectMultiScale(gray, 1.3, 5)

        if len(faces) == 0:
            continue  # skip frames with no detected face

        # Use the first (largest) detected face for the frame's emotion
        (x, y, w, h) = max(faces, key=lambda f: f[2] * f[3])
        face_crop = frame[y : y + h, x : x + w]

        if face_crop.size == 0:
            continue

        rgb_face = cv2.cvtColor(face_crop, cv2.COLOR_BGR2RGB)
        pil_face = Image.fromarray(rgb_face)

        try:
            results  = pipe(pil_face)
            emotion  = top_mapped_emotion(results)
            counts[emotion] += 1
            total_frames_with_face += 1
        except Exception as e:
            print(f"Inference error: {e}")

        # Optional: live visual feedback while recording
        elapsed = time.time() - start_time
        label_text = emotion if "emotion" in dir() else ""
        cv2.rectangle(frame, (x, y), (x + w, y + h), (0, 255, 0), 2)
        cv2.putText(frame, label_text, (x, y - 10),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.7, (0, 255, 0), 2)
        cv2.putText(frame, f"Recording: {args.duration - elapsed:.1f}s left",
                    (10, 30), cv2.FONT_HERSHEY_SIMPLEX, 0.8, (40, 160, 255), 2)
        cv2.imshow("Emotion Capture", frame)

        if cv2.waitKey(1) & 0xFF == ord("q"):
            print("Recording interrupted by user.")
            break

    # ── Shut down camera immediately ───────────
    cap.release()
    cv2.destroyAllWindows()

    # ── Build probability vector ───────────────
    if total_frames_with_face == 0:
        print("\n[WARNING] No faces were detected during the recording.")
        print("Result vector: happy=0.000  neutral=0.000  frustrated=0.000")
        return {"happy": 0.0, "neutral": 0.0, "frustrated": 0.0}

    vector = {
        emotion: round(count / total_frames_with_face, 4)
        for emotion, count in counts.items()
    }

    # ── Report ─────────────────────────────────
    print("\n" + "═" * 45)
    print("  EMOTION CAPTURE RESULT")
    print("═" * 45)
    print(f"  Total frames with face : {total_frames_with_face}")
    print(f"  Happy      count / prob: {counts['happy']:>4}  /  {vector['happy']:.4f}")
    print(f"  Neutral    count / prob: {counts['neutral']:>4}  /  {vector['neutral']:.4f}")
    print(f"  Frustrated count / prob: {counts['frustrated']:>4}  /  {vector['frustrated']:.4f}")
    print("═" * 45)
    print(f"\n  Vector → {vector}")

    return vector


if __name__ == "__main__":
    main()