"""Modul OCR TNKB dengan allowlist, pengurutan baris/kolom, normalisasi, dan koreksi posisi."""

import re
from dataclasses import dataclass
from typing import Any, List, Optional, Tuple

import cv2
import numpy as np

OCR_ALLOWLIST = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 "
MIN_OCR_TOKEN_CONFIDENCE = 0.30
TNKB_PATTERN = re.compile(r"^([A-Z]{1,2})\s?(\d{1,4})\s?([A-Z]{0,3})$")

_DIGIT_TO_LETTER = str.maketrans({"0": "O", "1": "I", "8": "B", "5": "S"})
_LETTER_TO_DIGIT = str.maketrans({"O": "0", "I": "1", "B": "8", "S": "5"})


@dataclass
class OCRPlateResult:
    text: str
    confidence: float
    valid: bool


def _fix_letter_segment(seg: str) -> str:
    return seg.translate(_DIGIT_TO_LETTER)


def _fix_digit_segment(seg: str) -> str:
    return seg.translate(_LETTER_TO_DIGIT)


def normalize_and_validate_tnkb(raw_text: str) -> Tuple[str, bool]:
    """Normalisasi teks OCR TNKB dengan koreksi karakter ambigu berdasarkan posisi segmen."""
    cleaned = re.sub(r"[^A-Za-z0-9 ]+", " ", raw_text or "").upper()
    cleaned = re.sub(r"\s+", " ", cleaned).strip()
    if not cleaned:
        return "", False

    tokens = cleaned.split(" ")

    # 1. Hormati batas spasi token bila format sudah terpisah 2 atau 3 segmen: [prefix, digits, (suffix)]
    if len(tokens) >= 2:
        p_tok = tokens[0]
        d_tok = tokens[1]
        s_tok = tokens[2] if len(tokens) >= 3 and re.match(r"^[A-Z0185]{1,3}$", tokens[2]) else ""
        if re.match(r"^[A-Z0185]{1,2}$", p_tok) and re.match(r"^[0-9OIBS]{1,4}$", d_tok):
            prefix = _fix_letter_segment(p_tok)
            digits = _fix_digit_segment(d_tok)
            suffix = _fix_letter_segment(s_tok) if s_tok else ""
            candidate = f"{prefix} {digits} {suffix}".strip() if suffix else f"{prefix} {digits}"
            if TNKB_PATTERN.match(candidate):
                return candidate, True

    # 2. Fallback untuk teks tanpa spasi (mis. "B1O85XYZ")
    compact = cleaned.replace(" ", "")
    m = re.match(r"^([A-Z]{1,2})([0-9OIBS]{1,4})([A-Z0185]{0,3})$", compact) or re.match(
        r"^([A-Z0185]{1,2})([0-9OIBS]{1,4})([A-Z0185]{0,3})$", compact
    )
    if m:
        prefix = _fix_letter_segment(m.group(1))
        digits = _fix_digit_segment(m.group(2))
        suffix = _fix_letter_segment(m.group(3))
        candidate = f"{prefix} {digits} {suffix}".strip() if suffix else f"{prefix} {digits}"
        if TNKB_PATTERN.match(candidate):
            return candidate, True

    is_valid = bool(TNKB_PATTERN.match(cleaned))
    return cleaned, is_valid


def sort_ocr_results_reading_order(results: List[Any]) -> List[Tuple[str, float]]:
    """Urutkan hasil EasyOCR berdasarkan baris (y) lalu kolom (x), buang confidence < 0.30."""
    parsed = []
    for item in results:
        if not item or len(item) < 3:
            continue
        box, text, conf = item[0], str(item[1] or ""), float(item[2] or 0.0)
        if conf < MIN_OCR_TOKEN_CONFIDENCE:
            continue
        cleaned = re.sub(r"[^A-Za-z0-9 ]+", "", text).strip().upper()
        if not cleaned:
            continue
        ys = [pt[1] for pt in box]
        xs = [pt[0] for pt in box]
        min_y, max_y = min(ys), max(ys)
        cy = (min_y + max_y) / 2.0
        cx = sum(xs) / max(len(xs), 1)
        height = max(1.0, max_y - min_y)
        parsed.append((cy, cx, height, cleaned, conf))

    if not parsed:
        return []

    median_h = sorted(p[2] for p in parsed)[len(parsed) // 2]
    row_tolerance = max(8.0, median_h * 0.55)

    # Kelompokkan ke baris berdasarkan kedekatan y, lalu urutkan tiap baris berdasarkan x
    parsed.sort(key=lambda p: p[0])
    rows: List[List[Tuple[float, float, float, str, float]]] = []
    for entry in parsed:
        if not rows or abs(entry[0] - rows[-1][0][0]) > row_tolerance:
            rows.append([entry])
        else:
            rows[-1].append(entry)

    ordered: List[Tuple[str, float]] = []
    for row in rows:
        row.sort(key=lambda p: p[1])
        for _, _, _, text, conf in row:
            ordered.append((text, conf))
    return ordered


class PlateOCRService:
    """Wrapper EasyOCR dengan prapemrosesan citra, allowlist, dan normalisasi TNKB."""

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
    def _deskew_plate(gray: np.ndarray) -> np.ndarray:
        """Luruskan kemiringan plat ringan (1–25 derajat) memakai minAreaRect pada kontur terbesar."""
        h, w = gray.shape[:2]
        if h < 16 or w < 32:
            return gray
        edges = cv2.Canny(gray, 50, 150)
        kernel = cv2.getStructuringElement(cv2.MORPH_RECT, (5, 3))
        closed = cv2.morphologyEx(edges, cv2.MORPH_CLOSE, kernel)
        contours, _ = cv2.findContours(closed, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
        if contours:
            largest = max(contours, key=cv2.contourArea)
            if cv2.contourArea(largest) >= max(40.0, 0.02 * w * h):
                rect = cv2.minAreaRect(largest)
            else:
                pts = np.column_stack(np.where(edges > 0))
                if len(pts) < 40:
                    return gray
                rect = cv2.minAreaRect(pts[:, ::-1].astype(np.float32))
        else:
            pts = np.column_stack(np.where(edges > 0))
            if len(pts) < 40:
                return gray
            rect = cv2.minAreaRect(pts[:, ::-1].astype(np.float32))
        angle = rect[-1]
        if angle < -45.0:
            angle = 90.0 + angle
        elif angle > 45.0:
            angle = angle - 90.0
        if not (1.0 <= abs(angle) <= 25.0):
            return gray
        center = (w / 2.0, h / 2.0)
        mat = cv2.getRotationMatrix2D(center, angle, 1.0)
        return cv2.warpAffine(
            gray,
            mat,
            (w, h),
            flags=cv2.INTER_CUBIC,
            borderMode=cv2.BORDER_REPLICATE,
        )

    @staticmethod
    def preprocess(crop_bgr: np.ndarray) -> np.ndarray:
        gray = cv2.cvtColor(crop_bgr, cv2.COLOR_BGR2GRAY)
        h, w = gray.shape[:2]
        if w < 320 or h < 64:
            scale = max(320.0 / max(w, 1), 64.0 / max(h, 1))
            gray = cv2.resize(
                gray,
                (max(1, int(w * scale)), max(1, int(h * scale))),
                interpolation=cv2.INTER_CUBIC,
            )
        gray = cv2.copyMakeBorder(gray, 6, 6, 6, 6, cv2.BORDER_REPLICATE)
        gray = PlateOCRService._deskew_plate(gray)
        clahe = cv2.createCLAHE(clipLimit=2.2, tileGridSize=(8, 8))
        enhanced = clahe.apply(gray)
        blurred = cv2.GaussianBlur(enhanced, (0, 0), sigmaX=1.0)
        return cv2.addWeighted(enhanced, 1.35, blurred, -0.35, 0)

    def read_plate_detailed(self, crop_bgr: np.ndarray) -> OCRPlateResult:
        """Baca teks plat nomor beserta confidence rata-rata dan status validasi TNKB."""
        if crop_bgr is None or crop_bgr.size == 0:
            return OCRPlateResult(text="", confidence=0.0, valid=False)
        self.load()
        processed = self.preprocess(crop_bgr)
        results = self._reader.readtext(
            processed,
            detail=1,
            allowlist=OCR_ALLOWLIST,
        )
        ordered = sort_ocr_results_reading_order(results)
        if not ordered:
            return OCRPlateResult(text="", confidence=0.0, valid=False)

        joined = " ".join(tok for tok, _ in ordered).strip()
        avg_conf = round(sum(conf for _, conf in ordered) / len(ordered), 4)
        normalized, is_valid = normalize_and_validate_tnkb(joined)
        return OCRPlateResult(text=normalized, confidence=avg_conf, valid=is_valid)

    def read_plate(self, crop_bgr: np.ndarray) -> str:
        """Baca teks plat nomor dari potongan gambar BGR (kompatibel API lama)."""
        return self.read_plate_detailed(crop_bgr).text
