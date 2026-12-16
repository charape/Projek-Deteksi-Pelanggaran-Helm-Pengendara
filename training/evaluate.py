"""Evaluasi model YOLOv11 (training/weights/best.pt) pada split valid dan test per kelas."""

import argparse
from pathlib import Path
from typing import Any, Dict, List

from ultralytics import YOLO

ROOT_DIR = Path(__file__).resolve().parent.parent
DEFAULT_WEIGHTS = Path(__file__).resolve().parent / "weights" / "best.pt"
DEFAULT_DATA_YAML = ROOT_DIR / "dataset" / "data.yaml"
DEFAULT_EVAL_MD = Path(__file__).resolve().parent / "EVALUATION.md"
DEFAULT_OUT_PROJECT = Path(__file__).resolve().parent / "runs" / "eval"


def _extract_split_metrics(model: YOLO, data_yaml: Path, split: str, imgsz: int) -> Dict[str, Any]:
    metrics = model.val(
        data=str(data_yaml),
        split=split,
        imgsz=imgsz,
        project=str(DEFAULT_OUT_PROJECT),
        name=split,
        exist_ok=True,
        plots=True,
    )
    names = metrics.names
    per_class: List[Dict[str, Any]] = []
    for idx, cls_id in enumerate(metrics.box.ap_class_index):
        p, r, ap50, ap = metrics.box.class_result(idx)
        per_class.append(
            {
                "id": int(cls_id),
                "name": str(names.get(int(cls_id), cls_id)),
                "precision": float(p),
                "recall": float(r),
                "map50": float(ap50),
                "map50_95": float(ap),
            }
        )

    return {
        "split": split,
        "overall": {
            "precision": float(metrics.box.mp),
            "recall": float(metrics.box.mr),
            "map50": float(metrics.box.map50),
            "map50_95": float(metrics.box.map),
        },
        "per_class": per_class,
        "save_dir": str(metrics.save_dir),
    }


def _format_table(res: Dict[str, Any]) -> List[str]:
    ov = res["overall"]
    lines = [
        f"### Split `{res['split']}`",
        "",
        f"- **Hasil tersimpan (confusion matrix & plot)**: `{Path(res['save_dir']).as_posix()}`",
        "",
        "| Kelas | Precision | Recall | mAP@0.50 | mAP@0.50:0.95 |",
        "|---|---:|---:|---:|---:|",
        (
            f"| **Semua (Mean)** | {ov['precision']:.4f} | {ov['recall']:.4f} | "
            f"{ov['map50']:.4f} | {ov['map50_95']:.4f} |"
        ),
    ]
    for c in res["per_class"]:
        lines.append(
            f"| `{c['name']}` | {c['precision']:.4f} | {c['recall']:.4f} | "
            f"{c['map50']:.4f} | {c['map50_95']:.4f} |"
        )
    lines.append("")
    return lines


def main() -> None:
    parser = argparse.ArgumentParser(description="Evaluasi YOLOv11 per kelas pada split valid dan test")
    parser.add_argument("--weights", type=Path, default=DEFAULT_WEIGHTS)
    parser.add_argument("--data", type=Path, default=DEFAULT_DATA_YAML)
    parser.add_argument("--imgsz", type=int, default=416)
    parser.add_argument("--out", type=Path, default=DEFAULT_EVAL_MD)
    args = parser.parse_args()

    if not args.weights.exists():
        raise FileNotFoundError(f"Bobot model tidak ditemukan: {args.weights}")
    if not args.data.exists():
        raise FileNotFoundError(f"data.yaml tidak ditemukan: {args.data}")

    model = YOLO(str(args.weights))
    valid_res = _extract_split_metrics(model, args.data, "val", args.imgsz)
    test_res = _extract_split_metrics(model, args.data, "test", args.imgsz)

    md_lines = [
        "# Laporan Evaluasi Model YOLOv11 (`training/weights/best.pt`)",
        "",
        f"- **Model**: `{args.weights.name}` (YOLOv11n)",
        f"- **Resolusi Evaluasi (`imgsz`)**: `{args.imgsz}`",
        "- **Dataset**: 124 gambar total (`86` train / `24` valid / `14` test)",
        "",
        "> **Catatan Penting Keterbatasan Dataset:**",
        "> Ukuran dataset validasi (`24` gambar) dan uji (`14` gambar) sangat kecil, sehingga angka `mAP@0.50` yang tinggi bersifat optimistis dan belum sepenuhnya mencerminkan keragaman kondisi lapangan di Indonesia (malam hari, hujan, kemacetan, maupun sudut kamera bervariasi).",
        "",
    ]
    md_lines.extend(_format_table(valid_res))
    md_lines.extend(_format_table(test_res))

    args.out.write_text("\n".join(md_lines), encoding="utf-8")
    print(f"[OK] Laporan evaluasi ditulis ke: {args.out}")


if __name__ == "__main__":
    main()
