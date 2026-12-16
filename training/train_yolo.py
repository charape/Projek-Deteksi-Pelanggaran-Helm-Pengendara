"""Script training dan evaluasi model YOLOv11 dengan kebijakan perlindungan best.pt."""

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
    parser.add_argument("--epochs", type=int, default=100, help="Jumlah epoch training")
    parser.add_argument("--imgsz", type=int, default=640, help="Ukuran gambar input")
    parser.add_argument("--batch", type=int, default=16, help="Ukuran batch")
    parser.add_argument("--patience", type=int, default=30, help="Early stopping patience")
    parser.add_argument("--seed", type=int, default=42, help="Random seed tetap untuk reproduksibilitas")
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
            "patience": args.patience,
            "seed": args.seed,
            "hsv_h": 0.02,
            "hsv_s": 0.7,
            "hsv_v": 0.45,
            "degrees": 10.0,
            "perspective": 0.0005,
            "mosaic": 1.0,
            "project": str(Path(__file__).resolve().parent / "runs"),
            "name": args.name,
            "exist_ok": True,
        }
        if args.device:
            train_kwargs["device"] = args.device

        results = model.train(**train_kwargs)

    print("\n[INFO] Menjalankan evaluasi kandidat model baru pada split validasi...")
    best_pt_src = Path(results.save_dir) / "weights" / "best.pt"
    eval_model = YOLO(str(best_pt_src)) if best_pt_src.exists() else model
    new_metrics = eval_model.val(data=str(args.data), imgsz=args.imgsz)
    new_map50_95 = float(new_metrics.box.map)

    print("\n=== HASIL EVALUASI MODEL BARU ===")
    print(f"  Precision (mp) : {new_metrics.box.mp:.4f}")
    print(f"  Recall    (mr) : {new_metrics.box.mr:.4f}")
    print(f"  mAP@0.50       : {new_metrics.box.map50:.4f}")
    print(f"  mAP@0.50:0.95  : {new_map50_95:.4f}")

    if not best_pt_src.exists():
        print("[WARN] File best.pt tidak ditemukan di direktori hasil training.")
        return

    WEIGHTS_OUT_DIR.mkdir(parents=True, exist_ok=True)
    existing_best = WEIGHTS_OUT_DIR / "best.pt"
    candidate_dst = WEIGHTS_OUT_DIR / "best_candidate.pt"
    shutil.copy2(best_pt_src, candidate_dst)
    print(f"[INFO] Kandidat model disimpan ke: {candidate_dst}")

    should_promote = not existing_best.exists()
    old_map50_95 = 0.0
    if existing_best.exists():
        old_metrics = YOLO(str(existing_best)).val(data=str(args.data), imgsz=args.imgsz)
        old_map50_95 = float(old_metrics.box.map)
        print(
            f"[COMPARE] mAP@0.50:0.95 lama={old_map50_95:.4f} vs baru={new_map50_95:.4f}"
        )
        should_promote = new_map50_95 > old_map50_95

    if should_promote:
        shutil.copy2(best_pt_src, existing_best)
        print(f"[OK] Model baru lebih unggul dan dipromosikan ke: {existing_best}")
    else:
        print(
            "[INFO] Model baru tidak melebihi mAP@0.50:0.95 model eksisting; "
            f"{existing_best} dipertahankan (kandidat tetap di {candidate_dst})."
        )


if __name__ == "__main__":
    main()
