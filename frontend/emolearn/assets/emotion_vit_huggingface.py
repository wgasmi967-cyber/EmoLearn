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


def top_mapped_emotion(results, threshold=0.4) -> str:
    """Return the 3-class label for the highest-scoring raw prediction."""
    if not results:
        print("DEBUG: Pipeline returned empty results list.")
        return "neutral"
    
    # Sort to see the second best too
    sorted_results = sorted(results, key=lambda x: x.get("score", 0), reverse=True)
    top = sorted_results[0]
    score = top.get("score", 0)
    label = top.get("label", "neutral")
    
    print(f"DEBUG: Top AI prediction: {label} ({score:.4f})")
    if len(sorted_results) > 1:
        next_best = sorted_results[1]
        print(f"DEBUG: Second best: {next_best.get('label')} ({next_best.get('score', 0):.4f})")
    
    if score < threshold:
        print(f"DEBUG: Confidence {score:.4f} is below threshold {threshold}. Defaulting to neutral.")
        return "neutral"
        
    return map_emotion(label)


def build_pipeline(model_id: str, token: str):
    print(f"Loading model: {model_id} …")
    kwargs = {"token": token} if token else {}
    return pipeline("image-classification", model=model_id, **kwargs)


def main():
    parser = argparse.ArgumentParser(description="5-second emotion capture → 3-class probability vector")
    parser.add_argument("--token",    default=os.environ.get("HF_TOKEN", ""))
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
            print("\n" + "★" * 45)
            print("  CAMERA INITIALIZED SUCCESSFULLY!")
            print(f"  Source: {source}")
            print(f"  Resolution: {cap.get(cv2.CAP_PROP_FRAME_WIDTH)}x{cap.get(cv2.CAP_PROP_FRAME_HEIGHT)}")
            print("★" * 45 + "\n")
            break

        print(f"\n[ERROR] Could not open camera source: {source}")
        camera_source = input(
            "\nEnter new IP (e.g. http://192.168.1.5:8080/video) or camera index (e.g. 0): "
        ).strip()
        if not camera_source or camera_source.lower() == "q":
            print("Exiting …")
            return

    print(f"\nRecording for {args.duration} seconds – capturing every frame possible.")
    print(f"Camera source: {camera_source}")
    print("Camera will close automatically.\n")

    # ── Counters ───────────────────────────────
    counts = {"happy": 0, "neutral": 0, "frustrated": 0}
    total_frames_with_face = 0
    total_frames_processed = 0
    last_frame_gray = None

    start_time = time.time()

    while (time.time() - start_time) < args.duration:
        ret, frame = cap.read()
        total_frames_processed += 1
        
        if not ret:
            print(f"DEBUG: Failed to grab frame {total_frames_processed} at {time.time() - start_time:.2f}s")
            time.sleep(0.1) # Avoid tight loop if camera is failing
            if total_frames_processed > 100 and total_frames_with_face == 0:
                print("DEBUG: Too many failed frames, breaking.")
                break
            continue

        if args.width > 0 and args.height > 0:
            frame = cv2.resize(frame, (args.width, args.height))

        # Check for frozen camera
        gray  = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY)
        if last_frame_gray is not None:
            diff = cv2.absdiff(gray, last_frame_gray)
            if np.mean(diff) < 0.1:
                if total_frames_processed % 30 == 0:
                    print(f"DEBUG: Camera might be frozen. No movement detected in frame {total_frames_processed}")
        last_frame_gray = gray.copy()

        # Check if frame is empty/black
        if np.mean(frame) < 1.0:
            if total_frames_processed % 10 == 0:
                print(f"DEBUG: Frame {total_frames_processed} is almost completely black (mean brightness: {np.mean(frame):.2f})")
            
        # Detect faces
        gray  = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY)
        faces = face_cascade.detectMultiScale(gray, 1.1, 5, minSize=(30, 30))

        if len(faces) == 0:
            if total_frames_processed % 20 == 0:
                print(f"DEBUG: No faces detected. Total processed: {total_frames_processed}, Time: {time.time() - start_time:.1f}s")
            continue  # skip frames with no detected face

        print(f"DEBUG: {len(faces)} face(s) detected at {time.time() - start_time:.2f}s.")
        # Use the first (largest) detected face for the frame's emotion
        (x, y, w, h) = max(faces, key=lambda f: f[2] * f[3])
        face_crop = frame[y : y + h, x : x + w]

        if face_crop.size == 0:
            print("DEBUG: Face crop is empty.")
            continue

        rgb_face = cv2.cvtColor(face_crop, cv2.COLOR_BGR2RGB)
        pil_face = Image.fromarray(rgb_face)

        try:
            results  = pipe(pil_face)
            print(f"DEBUG: Raw Pipeline results: {results}")
            emotion  = top_mapped_emotion(results)
            score    = results[0].get("score", 0.0) if results else 0.0
            print(f"DEBUG: Mapped emotion: {emotion} (score: {score:.4f})")
            
            # This is the line that the Flutter side parses
            print(f"{{'emotion': '{emotion}', 'score': {score:.4f}}}")
            
            counts[emotion] += 1
            total_frames_with_face += 1
        except Exception as e:
            print(f"Inference error: {e}")

        # Optional: live visual feedback while recording
        elapsed = time.time() - start_time
        label_text = f"{emotion} ({score:.2f})" if 'emotion' in locals() else ""
        cv2.rectangle(frame, (x, y), (x + w, y + h), (0, 255, 0), 2)
        cv2.putText(frame, label_text, (x, y - 10),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.7, (0, 255, 0), 2)
        cv2.putText(frame, f"Recording: {args.duration - elapsed:.1f}s left",
                    (10, 30), cv2.FONT_HERSHEY_SIMPLEX, 0.8, (40, 160, 255), 2)
        
        # We wrap imshow in a try-except because it fails in headless/mobile environments
        try:
            cv2.imshow("Emotion CapSSture", frame)
            if cv2.waitKey(1) & 0xFF == ord("q"):
                print("Recording interrupted by user.")
                break
        except Exception:
            # Headless environment, skip imshow
            pass

    # ── Shut down camera immediately ───────────
    cap.release()
    try:
        cv2.destroyAllWindows()
    except Exception:
        pass

    # ── Build probability vector ───────────────
    print(f"\nDEBUG: Recording finished. Total frames: {total_frames_processed}, With faces: {total_frames_with_face}")
    if total_frames_with_face == 0:
        print("\n" + "!" * 45)
        print("  [CRITICAL WARNING] NO FACES DETECTED")
        print(f"  Processed {total_frames_processed} total frames.")
        print("  Possible reasons:")
        print("  1. User is not in front of camera")
        print("  2. Lighting is too dark")
        print("  3. Camera is blocked or low resolution")
        print("!" * 45 + "\n")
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