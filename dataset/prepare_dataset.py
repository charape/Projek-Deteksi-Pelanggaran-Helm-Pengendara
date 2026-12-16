"""Inspeksi struktur dataset, konversi anotasi ke YOLO, buat split train/valid/test, dan tulis data.yaml."""

import random
import shutil
import xml.etree.ElementTree as ET
from collections import Counter
from pathlib import Path
from typing import Dict, List, Optional, Tuple

import yaml
from PIL import Image

BASE_DIR = Path(__file__).resolve().parent
RAW_DIR = BASE_DIR / "raw"
PROCESSED_DIR = BASE_DIR / "processed"
DATA_YAML_PATH = BASE_DIR / "data.yaml"

IMAGE_EXTENSIONS = {".jpg", ".jpeg", ".png", ".bmp", ".webp"}
TARGET_CLASSES = ["rider", "with_helmet", "without_helmet", "number_plate"]

CLASS_ALIASES: Dict[str, str] = {
    "rider": "rider",
    "motorcyclist": "rider",
    "with helmet": "with_helmet",
    "with_helmet": "with_helmet",
    "helmet": "with_helmet",
    "without helmet": "without_helmet",
    "without_helmet": "without_helmet",
    "no helmet": "without_helmet",
    "no_helmet": "without_helmet",
    "number plate": "number_plate",
    "number_plate": "number_plate",
    "license plate": "number_plate",
    "license_plate": "number_plate",
    "plate": "number_plate",
}


def normalize_class_name(raw_name: str) -> Optional[str]:
    """Petakan variasi nama kelas ke 4 kelas standar."""
    cleaned = raw_name.strip().lower().replace("-", " ")
    return CLASS_ALIASES.get(cleaned)


def convert_voc_xml_to_yolo(xml_path: Path) -> List[str]:
    """Konversi anotasi Pascal VOC (.xml) ke baris format YOLO."""
    tree = ET.parse(xml_path)
    root = tree.getroot()

    size_node = root.find("size")
    if size_node is None:
        return []
    width = float(size_node.findtext("width", default="0"))
    height = float(size_node.findtext("height", default="0"))
    if width <= 0 or height <= 0:
        return []

    lines: List[str] = []
    for obj in root.findall("object"):
        raw_name = obj.findtext("name", default="")
        mapped = normalize_class_name(raw_name)
        if mapped is None:
            continue
        class_id = TARGET_CLASSES.index(mapped)
        bndbox = obj.find("bndbox")
        if bndbox is None:
            continue
        xmin = float(bndbox.findtext("xmin", default="0"))
        ymin = float(bndbox.findtext("ymin", default="0"))
        xmax = float(bndbox.findtext("xmax", default="0"))
        ymax = float(bndbox.findtext("ymax", default="0"))

        x_center = max(0.0, min(1.0, ((xmin + xmax) / 2.0) / width))
        y_center = max(0.0, min(1.0, ((ymin + ymax) / 2.0) / height))
        box_w = max(0.0, min(1.0, (xmax - xmin) / width))
        box_h = max(0.0, min(1.0, (ymax - ymin) / height))

        if box_w > 0 and box_h > 0:
            lines.append(f"{class_id} {x_center:.6f} {y_center:.6f} {box_w:.6f} {box_h:.6f}")

    return lines


def detect_existing_splits(root: Path) -> bool:
    """Cek apakah dataset mentah sudah memiliki struktur train/valid/test."""
    has_train = any((root / name).is_dir() for name in ("train", "Train"))
    has_val = any((root / name).is_dir() for name in ("val", "valid", "Valid"))
    return has_train and has_val


def collect_image_label_pairs(root: Path) -> Tuple[List[Tuple[Path, Optional[Path], str]], str]:
    """Kumpulkan pasangan (gambar, anotasi, jenis_anotasi) dari folder raw."""
    images = [p for p in root.rglob("*") if p.is_file() and p.suffix.lower() in IMAGE_EXTENSIONS]
    txt_files = {p.stem: p for p in root.rglob("*.txt") if p.name.lower() != "classes.txt"}
    xml_files = {p.stem: p for p in root.rglob("*.xml")}

    pairs: List[Tuple[Path, Optional[Path], str]] = []
    detected_format = "unknown"

    if txt_files and len(txt_files) >= len(xml_files):
        detected_format = "yolo_txt"
        for img in images:
            lbl = img.with_suffix(".txt")
            if not lbl.exists():
                # Cek di folder labels paralel (images/x.jpg -> labels/x.txt)
                parts = list(img.parts)
                if "images" in parts:
                    idx = parts.index("images")
                    parts[idx] = "labels"
                    candidate = Path(*parts).with_suffix(".txt")
                    if candidate.exists():
                        lbl = candidate
                    else:
                        lbl = txt_files.get(img.stem)
                else:
                    lbl = txt_files.get(img.stem)
            pairs.append((img, lbl if lbl and lbl.exists() else None, "txt"))
    elif xml_files:
        detected_format = "pascal_voc_xml"
        for img in images:
            lbl = img.with_suffix(".xml")
            if not lbl.exists():
                lbl = xml_files.get(img.stem)
            pairs.append((img, lbl if lbl and lbl.exists() else None, "xml"))
    else:
        for img in images:
            pairs.append((img, None, "none"))

    return pairs, detected_format


def load_raw_yolo_id_map(root: Path) -> Dict[int, int]:
    """Bangun pemetaan class_id mentah -> TARGET_CLASSES berdasarkan classes.txt atau file YAML di raw."""
    raw_names: List[str] = []
    classes_files = sorted(root.rglob("classes.txt"))
    if classes_files:
        raw_names = [
            ln.strip()
            for ln in classes_files[0].read_text(encoding="utf-8", errors="ignore").splitlines()
            if ln.strip()
        ]
    else:
        for yaml_file in sorted(root.rglob("*.yaml")):
            cfg = yaml.safe_load(yaml_file.read_text(encoding="utf-8", errors="ignore")) or {}
            names = cfg.get("names")
            if isinstance(names, list):
                raw_names = [str(n) for n in names]
                break
            if isinstance(names, dict):
                raw_names = [str(names[k]) for k in sorted(names.keys())]
                break

    id_map: Dict[int, int] = {}
    for raw_id, raw_name in enumerate(raw_names):
        mapped = normalize_class_name(raw_name)
        if mapped is not None:
            id_map[raw_id] = TARGET_CLASSES.index(mapped)
    return id_map


def remap_yolo_txt_lines(lbl_path: Path, id_map: Dict[int, int]) -> List[str]:
    """Baca baris label YOLO txt dan petakan class_id ke indeks TARGET_CLASSES."""
    remapped: List[str] = []
    for raw_ln in lbl_path.read_text(encoding="utf-8", errors="ignore").splitlines():
        ln = raw_ln.strip()
        if not ln:
            continue
        parts = ln.split()
        if parts[0].isdigit() and id_map:
            raw_id = int(parts[0])
            if raw_id not in id_map:
                continue
            parts[0] = str(id_map[raw_id])
        remapped.append(" ".join(parts))
    return remapped


def write_data_yaml(dataset_root: Path) -> None:
    """Buat file data.yaml untuk YOLOv11."""
    data_cfg = {
        "path": str(dataset_root.resolve()),
        "train": "train/images",
        "val": "valid/images",
        "test": "test/images",
        "nc": len(TARGET_CLASSES),
        "names": {idx: name for idx, name in enumerate(TARGET_CLASSES)},
    }
    with open(DATA_YAML_PATH, "w", encoding="utf-8") as f:
        yaml.safe_dump(data_cfg, f, sort_keys=False, allow_unicode=True)
    print(f"[OK] File konfigurasi YOLO ditulis ke: {DATA_YAML_PATH}")


def prepare_dataset(seed: int = 42, train_ratio: float = 0.7, val_ratio: float = 0.2) -> None:
    """Siapkan dataset terstruktur (train/valid/test) beserta data.yaml."""
    if not RAW_DIR.exists() or not any(RAW_DIR.iterdir()):
        print(
            f"[ERROR] Folder {RAW_DIR} kosong atau belum ada.\n"
            "Jalankan 'python dataset/download_dataset.py' terlebih dahulu."
        )
        return

    print(f"[INFO] Memindai dataset di {RAW_DIR} ...")
    pairs, fmt = collect_image_label_pairs(RAW_DIR)
    print(f"[INFO] Total gambar ditemukan: {len(pairs)} | Format anotasi terdeteksi: {fmt}")
    print(f"[INFO] Split bawaan terdeteksi: {detect_existing_splits(RAW_DIR)}")

    if not pairs:
        print("[ERROR] Tidak ada gambar ditemukan di dataset/raw.")
        return

    # Bersihkan output sebelumnya
    if PROCESSED_DIR.exists():
        shutil.rmtree(PROCESSED_DIR)

    for split in ("train", "valid", "test"):
        (PROCESSED_DIR / split / "images").mkdir(parents=True, exist_ok=True)
        (PROCESSED_DIR / split / "labels").mkdir(parents=True, exist_ok=True)

    random.seed(seed)
    shuffled = list(pairs)
    random.shuffle(shuffled)

    total = len(shuffled)
    train_end = int(total * train_ratio)
    val_end = train_end + int(total * val_ratio)

    splits = {
        "train": shuffled[:train_end],
        "valid": shuffled[train_end:val_end],
        "test": shuffled[val_end:],
    }

    class_counts: Counter = Counter()
    missing_labels = 0
    raw_id_map = load_raw_yolo_id_map(RAW_DIR) if fmt == "yolo_txt" else {}
    if raw_id_map:
        print(f"[INFO] Pemetaan class_id YOLO txt -> TARGET_CLASSES: {raw_id_map}")

    for split_name, items in splits.items():
        for idx, (img_path, lbl_path, lbl_type) in enumerate(items):
            dest_stem = f"{split_name}_{idx:05d}"
            dest_img = PROCESSED_DIR / split_name / "images" / f"{dest_stem}{img_path.suffix.lower()}"
            dest_lbl = PROCESSED_DIR / split_name / "labels" / f"{dest_stem}.txt"

            with Image.open(img_path) as im:
                fmt_name = (im.format or "").upper()
                if fmt_name in {"JPEG", "PNG", "WEBP", "BMP"}:
                    shutil.copy2(img_path, dest_img)
                else:
                    dest_img = PROCESSED_DIR / split_name / "images" / f"{dest_stem}.jpg"
                    im.convert("RGB").save(dest_img, format="JPEG", quality=95)

            yolo_lines: List[str] = []
            if lbl_path and lbl_path.exists():
                if lbl_type == "xml":
                    yolo_lines = convert_voc_xml_to_yolo(lbl_path)
                elif lbl_type == "txt":
                    yolo_lines = remap_yolo_txt_lines(lbl_path, raw_id_map)
            else:
                missing_labels += 1

            dest_lbl.write_text("\n".join(yolo_lines) + ("\n" if yolo_lines else ""), encoding="utf-8")

            for ln in yolo_lines:
                parts = ln.split()
                if parts and parts[0].isdigit():
                    cid = int(parts[0])
                    if 0 <= cid < len(TARGET_CLASSES):
                        class_counts[TARGET_CLASSES[cid]] += 1

    write_data_yaml(PROCESSED_DIR)

    print("\n=== RINGKASAN DATASET ===")
    for split_name, items in splits.items():
        print(f"  - {split_name:5s}: {len(items)} gambar")
    print(f"  - Gambar tanpa file anotasi: {missing_labels}")
    print("  - Distribusi anotasi per kelas:")
    for cls_name in TARGET_CLASSES:
        print(f"      * {cls_name}: {class_counts[cls_name]}")


if __name__ == "__main__":
    prepare_dataset()
