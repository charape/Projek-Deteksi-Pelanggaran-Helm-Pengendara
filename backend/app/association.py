"""Asosiasi spasial pengendara (rider) <-> helm <-> plat nomor untuk akurasi pelanggaran & boncengan."""

import math
from typing import Dict, List, Optional, Tuple

from .plate_region import get_plate_region
from .schemas import BoundingBox, DetectionItem, RiderPlateInfo, RiderSummary


def _box_area(b: BoundingBox) -> float:
    return max(0.0, b.x2 - b.x1) * max(0.0, b.y2 - b.y1)


def _intersection_area(a: BoundingBox, b: BoundingBox) -> float:
    ix1 = max(a.x1, b.x1)
    iy1 = max(a.y1, b.y1)
    ix2 = min(a.x2, b.x2)
    iy2 = min(a.y2, b.y2)
    return max(0.0, ix2 - ix1) * max(0.0, iy2 - iy1)


def _center(b: BoundingBox) -> Tuple[float, float]:
    return ((b.x1 + b.x2) / 2.0, (b.y1 + b.y2) / 2.0)


def _build_plate_info(
    det: DetectionItem,
    ocr_meta: Optional[Dict[str, object]],
) -> RiderPlateInfo:
    text = (det.plate_text or "").strip()
    ocr_conf = float(ocr_meta.get("ocr_confidence", 0.0)) if ocr_meta else 0.0
    valid = bool(ocr_meta.get("valid", False)) if ocr_meta else False
    region = get_plate_region(text) if text else "Wilayah Tidak Diketahui"
    return RiderPlateInfo(
        bbox=det.bbox,
        text=text,
        ocr_confidence=ocr_conf,
        valid=valid,
        region=region,
    )


def associate_riders(
    detections: List[DetectionItem],
    ocr_meta_by_det_idx: Optional[Dict[int, Dict[str, object]]] = None,
) -> Tuple[List[RiderSummary], str, str, str, int]:
    """
    Pasangkan box rider, helm, dan plat nomor:
    Kembalikan (riders, overall_helmet_status, primary_plate, primary_region, violations_count).
    """
    ocr_meta_by_det_idx = ocr_meta_by_det_idx or {}

    rider_items = [d for d in detections if d.label == "rider"]
    helmet_items = [d for d in detections if d.label in ("with_helmet", "without_helmet")]
    plate_entries = [
        (idx, d) for idx, d in enumerate(detections) if d.label == "number_plate"
    ]

    riders: List[RiderSummary] = []
    used_plate_indices: set = set()

    if rider_items:
        # Siapkan kecocokan helm untuk setiap rider
        matched_helmets: List[Tuple[str, float]] = []
        candidate_plate_pairs: List[Tuple[float, int, int]] = []  # (distance, rider_idx, plate_det_idx)

        for r_idx, rider in enumerate(rider_items):
            rb = rider.bbox
            rh = max(1.0, rb.y2 - rb.y1)
            rw = max(1.0, rb.x2 - rb.x1)

            best_helmet: Optional[DetectionItem] = None
            for h_det in helmet_items:
                hb = h_det.bbox
                _, hcy = _center(hb)
                h_area = max(1e-6, _box_area(hb))
                overlap_ratio = _intersection_area(hb, rb) / h_area
                # Pusat box helm di bagian atas ±50% tinggi rider dan >=60% area beririsan
                if hcy <= rb.y1 + 0.50 * rh and overlap_ratio >= 0.60:
                    if best_helmet is None or h_det.confidence > best_helmet.confidence:
                        best_helmet = h_det

            if best_helmet is not None:
                matched_helmets.append((best_helmet.label, best_helmet.confidence))
            else:
                matched_helmets.append(("unknown", 0.0))

            # Area kendaraan rider: box rider diperluas ke bawah 60% tingginya (+margin horizontal kecil)
            veh_x1 = rb.x1 - 0.10 * rw
            veh_x2 = rb.x2 + 0.10 * rw
            veh_y1 = rb.y1
            veh_y2 = rb.y2 + 0.60 * rh
            bottom_cx, bottom_cy = (rb.x1 + rb.x2) / 2.0, rb.y2

            for p_det_idx, p_det in plate_entries:
                pcx, pcy = _center(p_det.bbox)
                if veh_x1 <= pcx <= veh_x2 and veh_y1 <= pcy <= veh_y2:
                    dist = math.hypot(pcx - bottom_cx, pcy - bottom_cy)
                    candidate_plate_pairs.append((dist, r_idx, p_det_idx))

        # Penugasan 1-ke-1 berdasarkan jarak terdekat ke pusat bawah rider box
        candidate_plate_pairs.sort(key=lambda item: item[0])
        assigned_plate_for_rider: Dict[int, Tuple[int, DetectionItem, str]] = {}
        plate_det_lookup = {idx: d for idx, d in plate_entries}

        # Cek apakah ada plat yang diperebutkan oleh lebih dari satu rider pada jarak hampir sama
        for dist, r_idx, p_det_idx in candidate_plate_pairs:
            if r_idx in assigned_plate_for_rider or p_det_idx in used_plate_indices:
                continue
            competing = [
                other_dist
                for other_dist, other_r, other_p in candidate_plate_pairs
                if other_p == p_det_idx and other_r != r_idx and abs(other_dist - dist) < 25.0
            ]
            assoc_status = "uncertain" if competing else "matched"
            assigned_plate_for_rider[r_idx] = (p_det_idx, plate_det_lookup[p_det_idx], assoc_status)
            used_plate_indices.add(p_det_idx)

        for r_idx, rider in enumerate(rider_items):
            h_status, h_conf = matched_helmets[r_idx]
            plate_match = assigned_plate_for_rider.get(r_idx)
            if plate_match is not None:
                p_det_idx, p_det, assoc_status = plate_match
                plate_info = _build_plate_info(p_det, ocr_meta_by_det_idx.get(p_det_idx))
            else:
                plate_info = None
                assoc_status = "uncertain" if plate_entries and len(used_plate_indices) < len(plate_entries) else "none"

            riders.append(
                RiderSummary(
                    rider_box=rider.bbox,
                    helmet_status=h_status,
                    helmet_confidence=round(h_conf, 4),
                    plate=plate_info,
                    plate_association=assoc_status,
                )
            )
    elif helmet_items:
        # Tidak ada box rider -> jadikan setiap box helm sebagai jangkar grup
        for h_det in helmet_items:
            hb = h_det.bbox
            hcx, hcy = _center(hb)
            best_plate: Optional[Tuple[int, DetectionItem, float]] = None
            for p_det_idx, p_det in plate_entries:
                if p_det_idx in used_plate_indices:
                    continue
                pcx, pcy = _center(p_det.bbox)
                if pcy >= hcy:
                    dist = math.hypot(pcx - hcx, pcy - hcy)
                    if best_plate is None or dist < best_plate[2]:
                        best_plate = (p_det_idx, p_det, dist)

            plate_info: Optional[RiderPlateInfo] = None
            assoc_status = "none"
            if best_plate is not None:
                p_det_idx, p_det, _ = best_plate
                used_plate_indices.add(p_det_idx)
                plate_info = _build_plate_info(p_det, ocr_meta_by_det_idx.get(p_det_idx))
                assoc_status = "uncertain"

            riders.append(
                RiderSummary(
                    rider_box=hb,
                    helmet_status=h_det.label,
                    helmet_confidence=round(h_det.confidence, 4),
                    plate=plate_info,
                    plate_association=assoc_status,
                )
            )

    # Ringkasan status keseluruhan: 'without_helmet' jika ADA rider yang melanggar
    has_violation = any(r.helmet_status == "without_helmet" for r in riders) or any(
        h.label == "without_helmet" for h in helmet_items
    )
    has_compliant = any(r.helmet_status == "with_helmet" for r in riders) or any(
        h.label == "with_helmet" for h in helmet_items
    )
    if has_violation:
        overall_status = "without_helmet"
    elif has_compliant:
        overall_status = "with_helmet"
    else:
        overall_status = "unknown"

    violations_count = sum(1 for r in riders if r.helmet_status == "without_helmet")
    if violations_count == 0 and overall_status == "without_helmet":
        violations_count = sum(1 for h in helmet_items if h.label == "without_helmet") or 1

    # Pilih plat utama: prioritaskan plat milik rider yang melanggar (without_helmet)
    primary_plate = ""
    primary_region = ""
    for r in riders:
        if r.helmet_status == "without_helmet" and r.plate and r.plate.text:
            primary_plate = r.plate.text
            primary_region = r.plate.region
            break

    if not primary_plate:
        for r in riders:
            if r.plate and r.plate.text:
                primary_plate = r.plate.text
                primary_region = r.plate.region
                break

    if not primary_plate:
        for _, p_det in plate_entries:
            if p_det.plate_text:
                primary_plate = p_det.plate_text
                primary_region = get_plate_region(primary_plate)
                break

    return riders, overall_status, primary_plate, primary_region, violations_count
