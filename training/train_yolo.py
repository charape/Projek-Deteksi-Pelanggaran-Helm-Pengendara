"""Script training dan evaluasi model YOLOv11 untuk deteksi helm & plat nomor."""

import argparse
import shutil
from pathlib import Path

from ultralytics import YOLO

ROOT_DIR = Path(__file__).resolve().parent.parent
DEFAULT_DATA_YAML = ROOT_DIR / "dataset" / "data.yaml"
WEIGHTS_OUT_DIR = Path(__file__).resolve().parent / "weights"


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Train YOLOv11 Helmet & Number Plate Detector")
    parser.add_argument("--data", type=Path, default=DEFAULT_DATA_YAML, help="Path ke data.yaml")
    parser.add_argument("--model", type=str, default="yolo11n.pt", help="Model dasar YOLOv11 (misal yolo11n.pt)")
    parser.add_argument("--epochs", type=int, default=50, help="Jumlah epoch training")
    parser.add_argument("--imgsz", type=int, default=640, help="Ukuran gambar input")
    parser.add_argument("--batch", type=int, default=16, help="Ukuran batch")
    parser.add_argument("--device", type=str, default="", help="Device: '' (auto), 'cpu', atau '0' (GPU)")
    parser.add_argument("--name", type=str, default="helmet_plate_yolo11n", help="Nama eksperimen")
    parser.add_argument("--resume", action="store_true", help="Lanjutkan training dari last.pt di runs/<name>")
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    if not args.data.exists():
        raise FileNotFoundError(
            f"File data.yaml tidak ditemukan di {args.data}. Jalankan dataset/prepare_dataset.py dulu."
        )

    if args.resume:
        last_pt = Path(__file__).resolve().parent / "runs" / args.name / "weights" / "last.pt"
        if not last_pt.exists():
            raise FileNotFoundError(f"Checkpoint resume tidak ditemukan di {last_pt}")
        print(f"[INFO] Melanjutkan training dari checkpoint: {last_pt}")
        model = YOLO(str(last_pt))
        results = model.train(resume=True)
    else:
        print(f"[INFO] Memulai training dengan model dasar: {args.model}")
        model = YOLO(args.model)

        train_kwargs = {
            "data": str(args.data),
            "epochs": args.epochs,
            "imgsz": args.imgsz,
            "batch": args.batch,
            "project": str(Path(__file__).resolve().parent / "runs"),
            "name": args.name,
            "exist_ok": True,
        }
        if args.device:
            train_kwargs["device"] = args.device

        results = model.train(**train_kwargs)

    # Evaluasi pada split validasi
    print("\n[INFO] Menjalankan evaluasi model terbaik pada split validasi...")
    best_pt_src = Path(results.save_dir) / "weights" / "best.pt"
    eval_model = YOLO(str(best_pt_src)) if best_pt_src.exists() else model
    metrics = eval_model.val(data=str(args.data), imgsz=args.imgsz)

    print("\n=== HASIL EVALUASI MODEL ===")
    print(f"  Precision (mp) : {metrics.box.mp:.4f}")
    print(f"  Recall    (mr) : {metrics.box.mr:.4f}")
    print(f"  mAP@0.50       : {metrics.box.map50:.4f}")
    print(f"  mAP@0.50:0.95  : {metrics.box.map:.4f}")

    if best_pt_src.exists():
        WEIGHTS_OUT_DIR.mkdir(parents=True, exist_ok=True)
        best_pt_dst = WEIGHTS_OUT_DIR / "best.pt"
        shutil.copy2(best_pt_src, best_pt_dst)
        print(f"\n[OK] Model terbaik disimpan ke: {best_pt_dst}")
    else:
        print("[WARN] File best.pt tidak ditemukan di direktori hasil training.")


if __name__ == "__main__":
    main()
