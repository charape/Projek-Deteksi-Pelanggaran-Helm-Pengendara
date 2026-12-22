"""Layanan inferensi YOLOv11, deduplikasi konflik kepala, verifikasi helm open-face, spion, & OCR."""

import logging
import math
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


def bbox_iou(a: BoundingBox, b: BoundingBox) -> float:
    ix1 = max(a.x1, b.x1)
    iy1 = max(a.y1, b.y1)
    ix2 = min(a.x2, b.x2)
    iy2 = min(a.y2, b.y2)
    inter = max(0.0, ix2 - ix1) * max(0.0, iy2 - iy1)
    if inter <= 0.0:
        return 0.0
    area_a = max(0.0, a.x2 - a.x1) * max(0.0, a.y2 - a.y1)
    area_b = max(0.0, b.x2 - b.x1) * max(0.0, b.y2 - b.y1)
    union = area_a + area_b - inter
    return inter / union if union > 0.0 else 0.0


def _bbox_overlap_min(a: BoundingBox, b: BoundingBox) -> float:
    ix1 = max(a.x1, b.x1)
    iy1 = max(a.y1, b.y1)
    ix2 = min(a.x2, b.x2)
    iy2 = min(a.y2, b.y2)
    inter = max(0.0, ix2 - ix1) * max(0.0, iy2 - iy1)
    if inter <= 0.0:
        return 0.0
    area_a = max(1e-6, (a.x2 - a.x1) * (a.y2 - a.y1))
    area_b = max(1e-6, (b.x2 - b.x1) * (b.y2 - b.y1))
    return inter / min(area_a, area_b)


def _bbox_center_distance(a: BoundingBox, b: BoundingBox) -> float:
    acx, acy = (a.x1 + a.x2) / 2.0, (a.y1 + a.y2) / 2.0
    bcx, bcy = (b.x1 + b.x2) / 2.0, (b.y1 + b.y2) / 2.0
    return math.hypot(acx - bcx, acy - bcy)


def _dedup_same_class(items: List[DetectionItem], iou_thresh: float) -> List[DetectionItem]:
    ordered = sorted(items, key=lambda d: d.confidence, reverse=True)
    kept: List[DetectionItem] = []
    for cand in ordered:
        if any(bbox_iou(cand.bbox, k.bbox) >= iou_thresh for k in kept):
            continue
        kept.append(cand)
    return kept


def _is_plausible_rider(
    rider: DetectionItem,
    motorcycles: List[DetectionItem],
) -> bool:
    """Tolak kandidat rider menyerupai pejalan kaki tegak (atau tanpa asosiasi motor bila kelas motorcycle ada)."""
    rb = rider.bbox
    rw = max(1.0, rb.x2 - rb.x1)
    rh = max(1.0, rb.y2 - rb.y1)

    if motorcycles:
        for moto in motorcycles:
            mb = moto.bbox
            mw = max(1.0, mb.x2 - mb.x1)
            mh = max(1.0, mb.y2 - mb.y1)
            expanded = BoundingBox(
                x1=mb.x1 - 0.15 * mw,
                y1=mb.y1 - 0.45 * mh,
                x2=mb.x2 + 0.15 * mw,
                y2=mb.y2 + 0.10 * mh,
            )
            if _bbox_overlap_min(rb, expanded) >= 0.30:
                return True
        return False

    # shortcut: filter rasio tinggi/lebar saat model belum punya kelas motorcycle; ganti penuh setelah retraining 10.B.
    if settings.enable_pedestrian_geometry_filter:
        aspect_hw = rh / rw
        if aspect_hw > settings.rider_max_aspect_ratio and rw < 90.0:
            return False
    return True


def filter_and_dedup_detections(items: List[DetectionItem]) -> List[DetectionItem]:
    """
    Saring deteksi memakai threshold per-kelas, deduplikasi duplikat kelas sama,
    verifikasi geometri rider, dan selesaikan konflik kepala secara netral.
    """
    riders: List[DetectionItem] = []
    heads: List[DetectionItem] = []
    plates: List[DetectionItem] = []
    mirrors: List[DetectionItem] = []
    motorcycles: List[DetectionItem] = []
    others: List[DetectionItem] = []

    for det in items:
        lbl = det.label
        if lbl in ("mirror", "rearview_mirror", "spion"):
            lbl = "spion"
            det = det.model_copy(update={"label": "spion"})
        elif lbl in ("motorcycle", "motorbike", "sepeda_motor"):
            lbl = "motorcycle"
            det = det.model_copy(update={"label": "motorcycle"})

        if lbl == "rider":
            if det.confidence >= settings.rider_min_conf:
                riders.append(det)
        elif lbl == "with_helmet":
            if det.confidence >= settings.helmet_min_conf:
                heads.append(det)
        elif lbl == "without_helmet":
            if det.confidence >= settings.without_helmet_min_conf:
                heads.append(det)
        elif lbl == "number_plate":
            if det.confidence >= settings.plate_min_conf:
                plates.append(det)
        elif lbl == "spion":
            if det.confidence >= 0.30:
                mirrors.append(det)
        elif lbl == "motorcycle":
            if det.confidence >= settings.confidence_threshold:
                motorcycles.append(det)
        else:
            if det.confidence >= settings.confidence_threshold:
                others.append(det)

    kept_motorcycles = _dedup_same_class(motorcycles, 0.50)
    valid_riders = [r for r in riders if _is_plausible_rider(r, kept_motorcycles)]
    kept_riders = _dedup_same_class(valid_riders, settings.rider_dedup_iou)
    kept_plates = _dedup_same_class(plates, 0.45)
    kept_mirrors = _dedup_same_class(mirrors, 0.40)

    # Class-agnostic head suppression netral: pilih confidence tertinggi tanpa bias label.
    head_ranked = sorted(heads, key=lambda d: d.confidence, reverse=True)
    kept_heads: List[DetectionItem] = []
    for cand in head_ranked:
        conflict = False
        cw = max(1.0, cand.bbox.x2 - cand.bbox.x1)
        ch = max(1.0, cand.bbox.y2 - cand.bbox.y1)
        for existing in kept_heads:
            ew = max(1.0, existing.bbox.x2 - existing.bbox.x1)
            eh = max(1.0, existing.bbox.y2 - existing.bbox.y1)
            min_dim = min(cw, ch, ew, eh)
            if (
                bbox_iou(cand.bbox, existing.bbox) >= settings.head_conflict_iou
                or _bbox_overlap_min(cand.bbox, existing.bbox) >= 0.50
                or _bbox_center_distance(cand.bbox, existing.bbox) < 0.55 * min_dim
            ):
                conflict = True
                break
        if not conflict:
            kept_heads.append(cand)

    return kept_riders + kept_heads + kept_plates + kept_mirrors + kept_motorcycles + others


def verify_open_face_helmet_crop(img_bgr: np.ndarray, head_det: DetectionItem) -> bool:
    """
    Verifikasi visual crop kepala untuk mencegah helm open-face/half-face (tampak depan dengan wajah terlihat)
    salah diklasifikasikan sebagai `without_helmet`.

    Mengembalikan True jika ditemukan bukti kuat cangkang helm mulus melingkupi mahkota kepala
    di atas area wajah (bukan rambut alami).
    """
    if head_det.label != "without_helmet" or img_bgr is None or img_bgr.size == 0:
        return False

    h_img, w_img = img_bgr.shape[:2]
    b = head_det.bbox
    bw = b.x2 - b.x1
    bh = b.y2 - b.y1
    if bw < 26 or bh < 26:
        return False

    # Perluas sedikit ke atas dan samping untuk menangkap kubah cangkang helm
    ex1 = max(0, int(b.x1 - 0.14 * bw))
    ey1 = max(0, int(b.y1 - 0.24 * bh))
    ex2 = min(w_img, int(b.x2 + 0.14 * bw))
    ey2 = min(h_img, int(b.y2 + 0.06 * bh))
    crop = img_bgr[ey1:ey2, ex1:ex2]
    ch, cw = crop.shape[:2]
    if ch < 28 or cw < 24:
        return False

    # Zona mahkota atas (top 30%) dan zona wajah bawah-tengah (40%..85% tinggi, 22%..78% lebar)
    crown = crop[int(0.05 * ch): max(int(0.34 * ch), 6), int(0.15 * cw): max(int(0.85 * cw), 6)]
    face = crop[int(0.38 * ch): max(int(0.86 * ch), 8), int(0.22 * cw): max(int(0.78 * cw), 8)]
    if crown.size == 0 or face.size == 0:
        return False

    # Cek skin-tone di area wajah (YCrCb) dan mahkota
    face_ycrcb = cv2.cvtColor(face, cv2.COLOR_BGR2YCrCb)
    face_skin = (
        (face_ycrcb[:, :, 1] >= 133)
        & (face_ycrcb[:, :, 1] <= 173)
        & (face_ycrcb[:, :, 2] >= 77)
        & (face_ycrcb[:, :, 2] <= 127)
    )
    face_skin_ratio = float(np.mean(face_skin))

    crown_ycrcb = cv2.cvtColor(crown, cv2.COLOR_BGR2YCrCb)
    crown_skin = (
        (crown_ycrcb[:, :, 1] >= 133)
        & (crown_ycrcb[:, :, 1] <= 173)
        & (crown_ycrcb[:, :, 2] >= 77)
        & (crown_ycrcb[:, :, 2] <= 127)
    )
    crown_skin_ratio = float(np.mean(crown_skin))

    # Evaluasi kecerahan & kehalusan cangkang helm di mahkota atas
    crown_hsv = cv2.cvtColor(crown, cv2.COLOR_BGR2HSV)
    crown_v = crown_hsv[:, :, 2].astype(np.float32)
    crown_s = crown_hsv[:, :, 1].astype(np.float32)
    mean_v = float(np.mean(crown_v))
    p95_v = float(np.percentile(crown_v, 95))
    median_v = float(np.median(crown_v))
    mean_s = float(np.mean(crown_s))

    crown_gray = cv2.cvtColor(crown, cv2.COLOR_BGR2GRAY)
    lap_var = float(cv2.Laplacian(crown_gray, cv2.CV_64F).var())

    # Tepi horizontal batas visor/bibir helm di atas dahi (22%..48% tinggi)
    brow_band = cv2.cvtColor(crop[int(0.22 * ch): max(int(0.48 * ch), 8), int(0.18 * cw): max(int(0.82 * cw), 8)], cv2.COLOR_BGR2GRAY)
    sobel_y = np.abs(cv2.Sobel(brow_band, cv2.CV_64F, 0, 1, ksize=3))
    brow_edge_strength = float(np.percentile(sobel_y, 90)) if sobel_y.size > 0 else 0.0

    # Ciri kuat helm open-face (wajib ada pantulan spekular agar topi kain/jilbab matte tidak lolos):
    # 1) Ada wajah terlihat (face_skin >= 0.12) & mahkota bebas kulit (<= 0.06)
    # 2) Mahkota bukan rambut hitam gelap (mean_v >= 74) atau berwarna jelas (mean_s >= 55 & mean_v >= 58)
    # 3) Permukaan cangkang mulus DAN ada kilau spekular khas plastik/fiber (p95 - median >= 48) + garis batas visor
    is_non_dark_shell = (mean_v >= 74.0) or (mean_s >= 55.0 and mean_v >= 58.0)
    has_specular_gloss = (p95_v - median_v) >= 48.0
    is_smooth_shell = lap_var < 680.0
    has_shell_rim = brow_edge_strength >= 52.0

    if (
        face_skin_ratio >= 0.12
        and crown_skin_ratio <= 0.06
        and is_non_dark_shell
        and is_smooth_shell
        and has_specular_gloss
        and has_shell_rim
    ):
        return True
    return False


def detect_rearview_mirrors(
    img_bgr: np.ndarray,
    rider_boxes: List[DetectionItem],
) -> List[DetectionItem]:
    """
    Deteksi heuristik spion motor kiri & kanan setang memakai normalisasi CLAHE.
    shortcut: heuristik OpenCV rapuh pada lalu lintas padat; ganti dengan kelas YOLO `spion` setelah retraining 10.B.
    """
    if img_bgr is None or img_bgr.size == 0 or not rider_boxes:
        return []

    h_img, w_img = img_bgr.shape[:2]
    mirrors: List[DetectionItem] = []
    clahe = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(4, 4))

    for rider in rider_boxes:
        rb = rider.bbox
        rw = rb.x2 - rb.x1
        rh = rb.y2 - rb.y1
        if rw < 50 or rh < 65:
            continue

        # Area zona setang kiri & kanan pengendara
        y1 = max(0, int(rb.y1 + 0.24 * rh))
        y2 = min(h_img, int(rb.y1 + 0.62 * rh))
        if y2 - y1 < 18:
            continue

        left_zone = (max(0, int(rb.x1 - 0.12 * rw)), min(w_img, int(rb.x1 + 0.32 * rw)))
        right_zone = (max(0, int(rb.x2 - 0.32 * rw)), min(w_img, int(rb.x2 + 0.12 * rw)))

        for zx1, zx2 in (left_zone, right_zone):
            if zx2 - zx1 < 16:
                continue
            roi = img_bgr[y1:y2, zx1:zx2]
            gray = clahe.apply(cv2.cvtColor(roi, cv2.COLOR_BGR2GRAY))
            bg_med = float(np.median(gray))
            if bg_med < 60.0:
                continue
            dark_thresh = max(25, int(bg_med * 0.58))
            _, mask = cv2.threshold(gray, dark_thresh, 255, cv2.THRESH_BINARY_INV)
            kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3))
            mask = cv2.morphologyEx(mask, cv2.MORPH_OPEN, kernel)

            contours, _ = cv2.findContours(mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
            best_box: Optional[Tuple[float, BoundingBox]] = None
            roi_area = float((zx2 - zx1) * (y2 - y1))

            for cnt in contours:
                area = cv2.contourArea(cnt)
                if area < max(45.0, roi_area * 0.015) or area > roi_area * 0.22:
                    continue
                cx, cy, cw, ch = cv2.boundingRect(cnt)
                # Hindari blob menempel di tepi bawah (biasanya bodi motor / stang)
                if cy + ch >= (y2 - y1) - 2:
                    continue
                aspect = cw / max(1.0, float(ch))
                if not (0.55 <= aspect <= 2.4):
                    continue
                hull = cv2.convexHull(cnt)
                hull_area = max(1.0, cv2.contourArea(hull))
                solidity = area / hull_area
                if solidity < 0.72:
                    continue
                score = round(min(0.85, 0.45 + 0.35 * solidity), 4)
                cand_box = BoundingBox(
                    x1=round(float(zx1 + cx), 2),
                    y1=round(float(y1 + cy), 2),
                    x2=round(float(zx1 + cx + cw), 2),
                    y2=round(float(y1 + cy + ch), 2),
                )
                if best_box is None or score > best_box[0]:
                    best_box = (score, cand_box)

            if best_box is not None:
                mirrors.append(
                    DetectionItem(
                        label="spion",
                        confidence=best_box[0],
                        bbox=best_box[1],
                        plate_text=None,
                    )
                )

    return _dedup_same_class(mirrors, 0.40)


class HelmetPlateDetector:
    """Menjalankan model YOLOv11 untuk deteksi helm, rider, plat nomor, & spion."""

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
        """Jalankan deteksi objek + penyaringan konflik + OCR, kembalikan (detections, plate_numbers, helmet_status)."""
        self.load()
        np_arr = np.frombuffer(image_bytes, np.uint8)
        img_bgr = cv2.imdecode(np_arr, cv2.IMREAD_COLOR)
        if img_bgr is None:
            raise ValueError("Gagal mendekode byte gambar menjadi array OpenCV.")

        imgsz = max(settings.inference_imgsz, self.inference_imgsz, 640)
        predictions = self._model.predict(
            source=img_bgr,
            conf=settings.confidence_threshold,
            imgsz=imgsz,
            verbose=False,
        )
        if not predictions:
            self.last_ocr_meta = {}
            return [], [], "unknown"

        results = predictions[0]
        names = results.names if isinstance(results.names, dict) else {}
        raw_detections: List[DetectionItem] = []

        if results.boxes is not None:
            for box in results.boxes:
                if len(box.cls) == 0 or len(box.conf) == 0 or len(box.xyxy) == 0:
                    continue
                cls_id = int(box.cls[0])
                label = str(names.get(cls_id, cls_id))
                conf = round(float(box.conf[0]), 4)
                x1, y1, x2, y2 = [round(float(v), 2) for v in box.xyxy[0].tolist()]
                raw_detections.append(
                    DetectionItem(
                        label=label,
                        confidence=conf,
                        bbox=BoundingBox(x1=x1, y1=y1, x2=x2, y2=y2),
                        plate_text=None,
                    )
                )

        # 1. Verifikasi crop helm open-face hanya bila diaktifkan secara eksplisit (default nonaktif sejak Fase 10)
        refined_raw: List[DetectionItem] = []
        for det in raw_detections:
            if (
                settings.enable_open_face_helmet_override
                and det.label == "without_helmet"
                and verify_open_face_helmet_crop(img_bgr, det)
            ):
                logger.info(
                    "Head-crop verifier merevisi deteksi open-face helmet (conf=%.2f) -> with_helmet",
                    det.confidence,
                )
                det = det.model_copy(update={"label": "with_helmet"})
            refined_raw.append(det)

        # 2. Penyaringan threshold per kelas & penghapusan konflik/duplikasi
        detections = filter_and_dedup_detections(refined_raw)

        # 3. Deteksi spion bila model belum mengeluarkan label spion secara native
        if not any(d.label == "spion" for d in detections):
            rider_boxes = [d for d in detections if d.label == "rider"]
            mirror_dets = detect_rearview_mirrors(img_bgr, rider_boxes)
            detections.extend(mirror_dets)

        # 4. Jalankan OCR khusus pada kotak plat nomor yang lolos filter
        h, w = img_bgr.shape[:2]
        plate_numbers: List[str] = []
        ocr_meta: Dict[int, Dict[str, object]] = {}
        has_without_helmet = False
        has_with_helmet = False

        final_detections: List[DetectionItem] = []
        for det_idx, det in enumerate(detections):
            if det.label == "number_plate":
                ix1, iy1 = max(0, int(det.bbox.x1)), max(0, int(det.bbox.y1))
                ix2, iy2 = min(w, int(det.bbox.x2)), min(h, int(det.bbox.y2))
                crop = img_bgr[iy1:iy2, ix1:ix2]
                ocr_res = self.ocr_service.read_plate_detailed(crop)
                ocr_meta[det_idx] = {
                    "ocr_confidence": ocr_res.confidence,
                    "valid": ocr_res.valid,
                }
                if ocr_res.text:
                    det = det.model_copy(update={"plate_text": ocr_res.text})
                    plate_numbers.append(ocr_res.text)
            elif det.label == "without_helmet":
                has_without_helmet = True
            elif det.label == "with_helmet":
                has_with_helmet = True
            final_detections.append(det)

        self.last_ocr_meta = ocr_meta

        if has_without_helmet:
            helmet_status = "without_helmet"
        elif has_with_helmet:
            helmet_status = "with_helmet"
        else:
            helmet_status = "unknown"

        return final_detections, plate_numbers, helmet_status
