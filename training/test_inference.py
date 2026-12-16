"""Uji coba model YOLOv11 + OCR plat nomor pada gambar contoh sebelum masuk ke backend."""

import argparse
import re
from pathlib import Path
from typing import List, Tuple

import cv2
import numpy as np
from ultralytics import YOLO

IMAGE_EXTENSIONS = {".jpg", ".jpeg", ".png", ".bmp", ".webp"}
DEFAULT_WEIGHTS = Path(__file__).resolve().parent / "weights" / "best.pt"
DEFAULT_OUT_DIR = Path(__file__).resolve().parent / "outputs"

CLASS_COLORS = {
    "rider": (255, 165, 0),          # Oranye
    "with_helmet": (0, 200, 0),      # Hijau
    "without_helmet": (0, 0, 255),   # Merah
    "number_plate": (255, 255, 0),   # Cyan/Kuning
}


class PlateOCR:
    """Pembaca plat nomor berbasis EasyOCR dengan prapemrosesan citra."""

    def __init__(self, languages: List[str] = None) -> None:
        import easyocr

        self.reader = easyocr.Reader(languages or ["en"], gpu=False)

    @staticmethod
    def preprocess_plate(crop_bgr: np.ndarray) -> np.ndarray:
        """Perbesar dan tingkatkan kontras crop plat nomor untuk akurasi OCR."""
        gray = cv2.cvtColor(crop_bgr, cv2.COLOR_BGR2GRAY)
        h, w = gray.shape[:2]
        if w < 200:
            scale = 200.0 / max(w, 1)
            gray = cv2.resize(gray, (int(w * scale), int(h * scale)), interpolation=cv2.INTER_CUBIC)
        clahe = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8))
        enhanced = clahe.apply(gray)
        return enhanced

    def read_plate(self, crop_bgr: np.ndarray) -> Tuple[str, float]:
        """Kembalikan (teks_plat, rata_rata_confidence)."""
        if crop_bgr.size == 0:
            return "", 0.0
        processed = self.preprocess_plate(crop_bgr)
        results = self.reader.readtext(processed, detail=1)
        if not results:
            return "", 0.0

        texts: List[str] = []
        confs: List[float] = []
        for _, text, conf in results:
            cleaned = re.sub(r"[^A-Za-z0-9 ]+", "", text).strip().upper()
            if cleaned:
                texts.append(cleaned)
                confs.append(float(conf))

        joined = " ".join(texts).strip()
        avg_conf = sum(confs) / len(confs) if confs else 0.0
        return joined, avg_conf


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Test YOLOv11 + OCR pada gambar contoh")
    parser.add_argument("--weights", type=Path, default=DEFAULT_WEIGHTS, help="Path ke best.pt")
    parser.add_argument("--source", type=Path, required=True, help="Path file gambar atau folder gambar")
    parser.add_argument("--conf", type=float, default=0.25, help="Ambang confidence minimum")
    parser.add_argument("--save-dir", type=Path, default=DEFAULT_OUT_DIR, help="Folder simpan hasil")
    return parser.parse_args()


def collect_images(source: Path) -> List[Path]:
    if source.is_file():
        return [source]
    if source.is_dir():
        return sorted(p for p in source.iterdir() if p.is_file() and p.suffix.lower() in IMAGE_EXTENSIONS)
    raise FileNotFoundError(f"Source tidak ditemukan: {source}")


def main() -> None:
    args = parse_args()
    if not args.weights.exists():
        raise FileNotFoundError(
            f"Weights tidak ditemukan di {args.weights}. Jalankan train_yolo.py dulu atau tentukan --weights."
        )

    images = collect_images(args.source)
    if not images:
        print(f"[WARN] Tidak ada gambar ditemukan di {args.source}")
        return

    args.save_dir.mkdir(parents=True, exist_ok=True)
    model = YOLO(str(args.weights))
    ocr = PlateOCR()

    for img_path in images:
        img = cv2.imread(str(img_path))
        if img is None:
            print(f"[SKIP] Gagal membaca {img_path}")
            continue

        results = model.predict(source=img, conf=args.conf, verbose=False)[0]
        names = results.names
        plate_texts: List[str] = []

        print(f"\n=== Gambar: {img_path.name} ===")
        for box in results.boxes:
            cls_id = int(box.cls[0])
            label = names.get(cls_id, str(cls_id))
            conf = float(box.conf[0])
            x1, y1, x2, y2 = map(int, box.xyxy[0].tolist())

            display_label = f"{label} ({conf:.2f})"
            if label == "number_plate":
                crop = img[max(0, y1):max(0, y2), max(0, x1):max(0, x2)]
                plate_text, ocr_conf = ocr.read_plate(crop)
                if plate_text:
                    plate_texts.append(plate_text)
                    display_label = f"{label}: {plate_text} ({conf:.2f})"
                print(f"  - {label:15s} | conf={conf:.2f} | bbox=[{x1},{y1},{x2},{y2}] | OCR='{plate_text}' ({ocr_conf:.2f})")
            else:
                print(f"  - {label:15s} | conf={conf:.2f} | bbox=[{x1},{y1},{x2},{y2}]")

            color = CLASS_COLORS.get(label, (200, 200, 200))
            cv2.rectangle(img, (x1, y1), (x2, y2), color, 2)
            cv2.putText(
                img,
                display_label,
                (x1, max(20, y1 - 8)),
                cv2.FONT_HERSHEY_SIMPLEX,
                0.6,
                color,
                2,
                cv2.LINE_AA,
            )

        out_path = args.save_dir / f"pred_{img_path.name}"
        cv2.imwrite(str(out_path), img)
        print(f"  -> Hasil visual disimpan ke: {out_path}")
        if plate_texts:
            print(f"  -> Ringkasan Plat Nomor: {', '.join(plate_texts)}")


if __name__ == "__main__":
    main()
