"""Ekspor eksperimental model YOLOv11 ke format ONNX / TFLite untuk inferensi on-device."""

import argparse
from pathlib import Path

from ultralytics import YOLO

DEFAULT_WEIGHTS = Path(__file__).resolve().parent / "weights" / "best.pt"


def main() -> None:
    parser = argparse.ArgumentParser(description="Ekspor YOLOv11 best.pt ke ONNX atau TFLite")
    parser.add_argument("--weights", type=Path, default=DEFAULT_WEIGHTS)
    parser.add_argument("--format", type=str, default="onnx", choices=["onnx", "tflite"])
    parser.add_argument("--imgsz", type=int, default=416)
    args = parser.parse_args()

    if not args.weights.exists():
        raise FileNotFoundError(f"Bobot model tidak ditemukan: {args.weights}")

    model = YOLO(str(args.weights))
    exported = model.export(format=args.format, imgsz=args.imgsz)
    print(f"[OK] Model diekspor ke: {exported}")


if __name__ == "__main__":
    main()
