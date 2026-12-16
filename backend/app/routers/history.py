"""Router riwayat pemeriksaan, koreksi plat nomor, penghapusan, dan statistik Beranda."""

from typing import Any, Dict, Optional

from fastapi import APIRouter, Depends, HTTPException, Query, status

from ..auth_utils import get_current_user
from ..config import settings
from ..database import (
    delete_detection_record,
    get_detection_by_id,
    get_user_stats,
    list_detections,
    update_detection_record,
)
from ..plate_region import get_plate_region, normalize_plate_number
from ..schemas import (
    DashboardSummaryResponse,
    HistoryItemResponse,
    HistoryListResponse,
    HistoryUpdateRequest,
)

router = APIRouter(prefix="/api/v1", tags=["History & Stats"])


def _to_history_response(rec: Dict[str, Any]) -> HistoryItemResponse:
    return HistoryItemResponse(
        id=rec["id"],
        source=rec.get("source", "mobile"),
        image_url=rec.get("image_url", ""),
        image_width=int(rec.get("image_width", 0)),
        image_height=int(rec.get("image_height", 0)),
        helmet_status=rec.get("helmet_status", "unknown"),
        helmet_detected=bool(rec.get("helmet_detected", False)),
        rider_count=int(rec.get("rider_count", 0)),
        helmet_count=int(rec.get("helmet_count", 0)),
        without_helmet_count=int(rec.get("without_helmet_count", 0)),
        helmet_confidence=float(rec.get("helmet_confidence", 0.0)),
        plate_number=rec.get("plate_number", ""),
        plate_region=rec.get("plate_region", ""),
        plate_confidence=float(rec.get("plate_confidence", 0.0)),
        plate_numbers=rec.get("plate_numbers", []),
        boxes=rec.get("boxes", []),
        location=rec.get("location", ""),
        notes=rec.get("notes", ""),
        processing_time_ms=float(rec.get("processing_time_ms", 0.0)),
        created_at=rec["created_at"],
    )


@router.get("/history", response_model=HistoryListResponse)
def get_history(
    status_filter: Optional[str] = Query(
        default=None,
        alias="status",
        description="Filter status: patuh | pelanggaran",
    ),
    search: Optional[str] = Query(
        default=None,
        description="Pencarian plat nomor, wilayah, atau lokasi",
    ),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    current_user: Dict[str, Any] = Depends(get_current_user),
) -> HistoryListResponse:
    """Ambil daftar riwayat pemeriksaan milik pengguna yang sedang login."""
    rows = list_detections(
        current_user["id"],
        status_filter=status_filter,
        search=search,
        limit=limit,
        offset=offset,
    )
    items = [_to_history_response(r) for r in rows]
    return HistoryListResponse(total=len(items), items=items)


@router.get("/history/{record_id}", response_model=HistoryItemResponse)
def get_history_detail(
    record_id: str,
    current_user: Dict[str, Any] = Depends(get_current_user),
) -> HistoryItemResponse:
    """Ambil detail satu riwayat pemeriksaan."""
    rec = get_detection_by_id(record_id, user_id=current_user["id"])
    if not rec:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Data riwayat tidak ditemukan.",
        )
    return _to_history_response(rec)


@router.patch("/history/{record_id}", response_model=HistoryItemResponse)
def patch_history(
    record_id: str,
    payload: HistoryUpdateRequest,
    current_user: Dict[str, Any] = Depends(get_current_user),
) -> HistoryItemResponse:
    """Koreksi nomor plat atau lokasi pada riwayat pemeriksaan."""
    plate_number: Optional[str] = None
    plate_region: Optional[str] = None
    if payload.plate_number is not None:
        plate_number = normalize_plate_number(payload.plate_number)
        plate_region = get_plate_region(plate_number) if plate_number else ""

    updated = update_detection_record(
        record_id,
        current_user["id"],
        plate_number=plate_number,
        plate_region=plate_region,
        location=payload.location,
        notes=payload.notes,
    )
    if not updated:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Data riwayat tidak ditemukan.",
        )
    return _to_history_response(updated)


@router.delete("/history/{record_id}")
def delete_history(
    record_id: str,
    current_user: Dict[str, Any] = Depends(get_current_user),
) -> Dict[str, str]:
    """Hapus satu catatan riwayat pemeriksaan."""
    existing = get_detection_by_id(record_id, user_id=current_user["id"])
    if not existing:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Data riwayat tidak ditemukan.",
        )

    deleted = delete_detection_record(record_id, current_user["id"])
    if not deleted:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Gagal menghapus data riwayat.",
        )

    image_url = existing.get("image_url", "")
    if image_url.startswith("/uploads/detections/"):
        file_path = settings.detections_upload_dir / image_url.rsplit("/", 1)[-1]
        if file_path.exists():
            file_path.unlink(missing_ok=True)

    return {"status": "deleted", "id": record_id}


@router.get("/stats/summary", response_model=DashboardSummaryResponse)
def get_stats_summary(
    current_user: Dict[str, Any] = Depends(get_current_user),
) -> DashboardSummaryResponse:
    """Ringkasan pemeriksaan untuk halaman Beranda (hari ini, total, dan 4 terbaru)."""
    stats = get_user_stats(current_user["id"])
    recent_rows = list_detections(current_user["id"], limit=4, offset=0)
    return DashboardSummaryResponse(
        total_inspections=stats["total_inspections"],
        compliant_count=stats["compliant_count"],
        violation_count=stats["violation_count"],
        today_total=stats["today_total"],
        today_compliant=stats["today_compliant"],
        today_violation=stats["today_violation"],
        recent_items=[_to_history_response(r) for r in recent_rows],
    )
