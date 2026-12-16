"""Modul OCR untuk membaca teks pada area crop plat nomor."""

import re
from typing import List, Optional

import cv2
import numpy as np


class PlateOCRService:
    """Wrapper EasyOCR dengan prapemrosesan citra plat nomor."""

    def __init__(self, languages: Optional[List[str]] = None) -> None:
        self._languages = languages or ["en"]
        self._reader = None

    def load(self) -> None:
        if self._reader is None:
            import easyocr

            self._reader = easyocr.Reader(self._languages, gpu=False)

    @property
    def is_loaded(self) -> bool:
        return self._reader is not None

    @staticmethod
    def preprocess(crop_bgr: np.ndarray) -> np.ndarray:
        gray = cv2.cvtColor(crop_bgr, cv2.COLOR_BGR2GRAY)
        h, w = gray.shape[:2]
        if w < 200:
            scale = 200.0 / max(w, 1)
            gray = cv2.resize(gray, (int(w * scale), int(h * scale)), interpolation=cv2.INTER_CUBIC)
        clahe = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8))
        return clahe.apply(gray)

    def read_plate(self, crop_bgr: np.ndarray) -> str:
        """Baca teks plat nomor dari potongan gambar BGR."""
        if crop_bgr is None or crop_bgr.size == 0:
            return ""
        self.load()
        processed = self.preprocess(crop_bgr)
        results = self._reader.readtext(processed, detail=1)
        tokens: List[str] = []
        for _, text, _ in results:
            cleaned = re.sub(r"[^A-Za-z0-9 ]+", "", text).strip().upper()
            if cleaned:
                tokens.append(cleaned)
        return " ".join(tokens).strip()
