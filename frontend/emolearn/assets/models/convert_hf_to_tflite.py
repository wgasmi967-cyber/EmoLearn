import argparse
from pathlib import Path


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Convert trpakov/vit-face-expression -> ONNX -> int8 TFLite"
    )
    parser.add_argument(
        "--model-id",
        default="trpakov/vit-face-expression",
        help="Hugging Face model id",
    )
    parser.add_argument(
        "--out-dir",
        default=".",
        help="Output directory for ONNX and TFLite files",
    )
    args = parser.parse_args()

    out_dir = Path(args.out_dir).resolve()
    out_dir.mkdir(parents=True, exist_ok=True)

    print("1) Install conversion dependencies:")
    print(
        "   pip install torch transformers optimum onnx onnxruntime tf2onnx tensorflow"
    )
    print("2) Export to ONNX (example):")
    print(
        f"   python -m optimum.exporters.onnx --model {args.model_id} --task image-classification {out_dir / 'onnx_export'}"
    )
    print("3) Convert ONNX to TensorFlow SavedModel (example):")
    print(
        f"   python -m tf2onnx.convert --opset 13 --onnx {out_dir / 'onnx_export' / 'model.onnx'} --output {out_dir / 'model_tf.pb'}"
    )
    print("4) Convert to int8 TFLite using representative dataset in TensorFlow:")
    print("   - Use tf.lite.TFLiteConverter")
    print("   - Set converter.optimizations = [tf.lite.Optimize.DEFAULT]")
    print("   - Provide representative_dataset for int8 calibration")
    print("   - Save final model as emotion_vit_int8.tflite")
    print()
    print(
        f"Expected destination: {out_dir / 'emotion_vit_int8.tflite'}"
    )


if __name__ == "__main__":
    main()
