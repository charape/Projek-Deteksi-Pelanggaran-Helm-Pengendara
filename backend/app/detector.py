"""Layanan inferensi YOLOv11 dan orkestrasi OCR plat nomor."""

from pathlib import Path
from typing import List, Tuple

import cv2
import numpy as np

from .config import settings
from .ocr import PlateOCRService
from .schemas import BoundingBox, DetectionItem


class HelmetPlateDetector:
    """Menjalankan model YOLOv11 untuk deteksi helm, rider, dan plat nomor."""

    def __init__(self, ocr_service: PlateOCRService) -> None:
        self.ocr_service = ocr_service
        self._model = None
        self.model_source: str = "unloaded"

    def load(self) -> None:
        if self._model is not None:
            return
        from ultralytics import YOLO

        custom_path = Path(settings.model_path)
        if custom_path.exists():
            self._model = YOLO(str(custom_path))
            self.model_source = str(custom_path)
        else:
            # Fallback ke model dasar agar backend tetap bisa diuji sebelum training selesai
            self._model = YOLO(settings.fallback_model)
            self.model_source = f"fallback:{settings.fallback_model}"

    @property
    def is_loaded(self) -> bool:
        return self._model is not None

    def detect(self, image_bytes: bytes) -> Tuple[List[DetectionItem], List[str], str]:
        """Jalankan deteksi objek + OCR pada byte gambar, kembalikan (detections, plate_numbers, helmet_status)."""
        self.load()
        np_arr = np.frombuffer(image_bytes, np.uint8)
        img_bgr = cv2.imdecode(np_arr, cv2.IMREAD_COLOR)
        if img_bgr is None:
            raise ValueError("Gagal mendekode byte gambar menjadi array OpenCV.")

        results = self._model.predict(
            source=img_bgr,
            conf=settings.confidence_threshold,
            verbose=False,
        )[0]

        names = results.names
        detections: List[DetectionItem] = []
        plate_numbers: List[str] = []
        has_without_helmet = False
        has_with_helmet = False

        h, w = img_bgr.shape[:2]

        for box in results.boxes:
            cls_id = int(box.cls[0])
            label = str(names.get(cls_id, cls_id))
            conf = round(float(box.conf[0]), 4)
            x1, y1, x2, y2 = [round(float(v), 2) for v in box.xyxy[0].tolist()]

            plate_text = None
            if label == "number_plate":
                ix1, iy1 = max(0, int(x1)), max(0, int(y1))
                ix2, iy2 = min(w, int(x2)), min(h, int(y2))
                crop = img_bgr[iy1:iy2, ix1:ix2]
                read_text = self.ocr_service.read_plate(crop)
                if read_text:
                    plate_text = read_text
                    plate_numbers.append(read_text)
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

        if has_without_helmet:
            helmet_status = "without_helmet"
        elif has_with_helmet:
            helmet_status = "with_helmet"
        else:
            helmet_status = "unknown"

        return detections, plate_numbers, helmet_status
