"""Layanan inferensi YOLOv11 dan orkestrasi OCR plat nomor."""

import logging
from pathlib import Path
from typing import Dict, List, Optional, Tuple

import cv2
import numpy as np
import yaml

from .config import BACKEND_DIR, settings
from .ocr import PlateOCRService
from .schemas import BoundingBox, DetectionItem

logger = logging.getLogger(__name__)


def resolve_inference_imgsz() -> int:
    """Baca imgsz dari metadata args.yaml training terbaru bila ada, jika tidak pakai settings."""
    runs_dir = BACKEND_DIR.parent / "training" / "runs"
    if runs_dir.exists():
        args_files = sorted(
            runs_dir.glob("*/args.yaml"),
            key=lambda p: p.stat().st_mtime,
            reverse=True,
        )
        for args_file in args_files:
            try:
                cfg = yaml.safe_load(args_file.read_text(encoding="utf-8")) or {}
                imgsz = int(cfg.get("imgsz", 0))
                if imgsz > 0:
                    return imgsz
            except Exception:
                continue
    return settings.inference_imgsz


class HelmetPlateDetector:
    """Menjalankan model YOLOv11 untuk deteksi helm, rider, dan plat nomor."""

    def __init__(self, ocr_service: PlateOCRService) -> None:
        self.ocr_service = ocr_service
        self._model = None
        self.model_source: str = "unloaded"
        self.inference_imgsz: int = resolve_inference_imgsz()
        self.last_ocr_meta: Dict[int, Dict[str, object]] = {}

    def load(self) -> None:
        if self._model is not None:
            return
        from ultralytics import YOLO

        custom_path = Path(settings.model_path)
        if custom_path.exists():
            self._model = YOLO(str(custom_path))
            self.model_source = str(custom_path)
        else:
            logger.warning(
                "PERINGATAN KERAS: Bobot model terlatih '%s' tidak ditemukan! "
                "Backend berjalan dalam mode DEGRADED menggunakan fallback '%s'.",
                custom_path,
                settings.fallback_model,
            )
            self._model = YOLO(settings.fallback_model)
            self.model_source = f"fallback:{settings.fallback_model}"

    @property
    def is_loaded(self) -> bool:
        return self._model is not None

    @property
    def using_fallback_model(self) -> bool:
        return self.model_source.startswith("fallback:")

    def detect(self, image_bytes: bytes) -> Tuple[List[DetectionItem], List[str], str]:
        """Jalankan deteksi objek + OCR pada byte gambar, kembalikan (detections, plate_numbers, helmet_status)."""
        self.load()
        np_arr = np.frombuffer(image_bytes, np.uint8)
        img_bgr = cv2.imdecode(np_arr, cv2.IMREAD_COLOR)
        if img_bgr is None:
            raise ValueError("Gagal mendekode byte gambar menjadi array OpenCV.")

        imgsz = settings.inference_imgsz or self.inference_imgsz
        results = self._model.predict(
            source=img_bgr,
            conf=settings.confidence_threshold,
            imgsz=imgsz,
            verbose=False,
        )[0]

        names = results.names
        detections: List[DetectionItem] = []
        plate_numbers: List[str] = []
        ocr_meta: Dict[int, Dict[str, object]] = {}
        has_without_helmet = False
        has_with_helmet = False

        h, w = img_bgr.shape[:2]

        for det_idx, box in enumerate(results.boxes):
            cls_id = int(box.cls[0])
            label = str(names.get(cls_id, cls_id))
            conf = round(float(box.conf[0]), 4)
            x1, y1, x2, y2 = [round(float(v), 2) for v in box.xyxy[0].tolist()]

            plate_text: Optional[str] = None
            if label == "number_plate":
                ix1, iy1 = max(0, int(x1)), max(0, int(y1))
                ix2, iy2 = min(w, int(x2)), min(h, int(y2))
                crop = img_bgr[iy1:iy2, ix1:ix2]
                ocr_res = self.ocr_service.read_plate_detailed(crop)
                ocr_meta[det_idx] = {
                    "ocr_confidence": ocr_res.confidence,
                    "valid": ocr_res.valid,
                }
                if ocr_res.text:
                    plate_text = ocr_res.text
                    plate_numbers.append(ocr_res.text)
            elif label == "without_helmet":
                has_without_helmet = True
            elif label == "with_helmet":
                has_with_helmet = True

            detections.append(
                DetectionItem(
                    label=label,
                    confidence=conf,
                    bbox=BoundingBox(x1=x1, y1=y1, x2=x2, y2=y2),
                    plate_text=plate_text,
                )
            )

        self.last_ocr_meta = ocr_meta

        if has_without_helmet:
            helmet_status = "without_helmet"
        elif has_with_helmet:
            helmet_status = "with_helmet"
        else:
            helmet_status = "unknown"

        return detections, plate_numbers, helmet_status
