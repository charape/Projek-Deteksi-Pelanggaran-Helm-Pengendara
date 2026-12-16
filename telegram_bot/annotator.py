"""Helper anotasi bounding box (tanpa persen %) dan ringkasan HTML blockquote untuk Bot Telegram."""

import html
import io
from pathlib import Path
from typing import Any, Dict, List

from PIL import Image, ImageDraw, ImageFont

LABEL_COLORS = {
    "rider": "#F59E0B",          # Amber
    "with_helmet": "#10B981",    # Emerald
    "without_helmet": "#EF4444", # Rose/Red
    "number_plate": "#2563EB",   # Sapphire Blue
    "spion": "#8B5CF6",          # Violet
}

LABEL_DISPLAY = {
    "rider": "Pengendara",
    "with_helmet": "Pakai Helm",
    "without_helmet": "Tanpa Helm",
    "number_plate": "Plat Nomor",
    "spion": "Spion",
}


def _load_clean_font(size: int) -> ImageFont.ImageFont:
    candidates = [
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf",
        "C:/Windows/Fonts/segoeui.ttf",
        "C:/Windows/Fonts/arialbd.ttf",
    ]
    for path in candidates:
        if Path(path).exists():
            try:
                return ImageFont.truetype(path, size=size)
            except Exception:
                continue
    return ImageFont.load_default()


def draw_detections_on_image(image_bytes: bytes, detections: List[Dict[str, Any]]) -> bytes:
    """Gambar bounding box tajam dan label bersih TANPA persentase (%) pada foto."""
    with Image.open(io.BytesIO(image_bytes)) as img:
        rgb_img = img.convert("RGB")

    w, h = rgb_img.size
    draw = ImageDraw.Draw(rgb_img)
    font_size = max(13, min(24, int(min(w, h) * 0.026)))
    font = _load_clean_font(font_size)
    stroke_w = max(2, min(5, int(min(w, h) * 0.0045)))

    counters: Dict[str, int] = {}

    for det in detections:
        label = str(det.get("label", "unknown"))
        bbox = det.get("bbox", {})
        x1 = float(bbox.get("x1", 0))
        y1 = float(bbox.get("y1", 0))
        x2 = float(bbox.get("x2", 0))
        y2 = float(bbox.get("y2", 0))
        plate_text = (det.get("plate_text") or "").strip()

        color = LABEL_COLORS.get(label, "#64748B")
        display_name = LABEL_DISPLAY.get(label, label)
        counters[label] = counters.get(label, 0) + 1

        if label == "number_plate" and plate_text:
            caption = f"Plat: {plate_text}"
        elif label == "rider":
            caption = f"{display_name} #{counters[label]}"
        elif label == "spion":
            caption = f"Spion #{counters[label]}"
        else:
            caption = display_name

        draw.rectangle([x1, y1, x2, y2], outline=color, width=stroke_w)

        text_bbox = draw.textbbox((x1, y1), caption, font=font)
        tw = text_bbox[2] - text_bbox[0]
        th = text_bbox[3] - text_bbox[1]
        pad_x = 8
        pad_y = 4
        bg_y1 = max(0.0, y1 - th - pad_y * 2)
        bg_x2 = min(float(w), x1 + tw + pad_x * 2)
        draw.rectangle([x1, bg_y1, bg_x2, bg_y1 + th + pad_y * 2], fill=color)
        draw.text((x1 + pad_x, bg_y1 + pad_y), caption, fill="#FFFFFF", font=font)

    out_buf = io.BytesIO()
    rgb_img.save(out_buf, format="JPEG", quality=92)
    return out_buf.getvalue()


def format_detection_summary(result: Dict[str, Any]) -> str:
    """Format ringkasan hasil deteksi HTML blockquote tanpa persentase (%) yang sinkron dengan Flutter."""
    helmet_status = result.get("helmet_status", "unknown")
    detections: List[Dict[str, Any]] = result.get("detections", []) or []
    riders: List[Dict[str, Any]] = result.get("riders", []) or []

    rider_count = int(result.get("rider_count", 0))
    helmet_count = int(result.get("helmet_count", 0))
    without_helmet_count = int(result.get("without_helmet_count", 0))
    violations_count = int(result.get("violations_count", without_helmet_count))
    vehicle_count = int(result.get("vehicle_count", 1 if rider_count > 0 else 0))
    is_pillion = bool(result.get("is_pillion", False))
    pillion_count = int(result.get("pillion_count", 0))
    mirror_count = int(result.get("mirror_count", 0))
    mirror_status = str(result.get("mirror_status") or "Tidak Terdeteksi")

    if rider_count == 0 and detections:
        helmet_count = sum(1 for d in detections if d.get("label") == "with_helmet")
        without_helmet_count = sum(1 for d in detections if d.get("label") == "without_helmet")
        rider_count = max(
            sum(1 for d in detections if d.get("label") == "rider"),
            helmet_count + without_helmet_count,
        )

    plate_number = (result.get("plate_number") or "").strip()
    if not plate_number:
        plate_numbers = [str(p).strip() for p in (result.get("plate_numbers") or []) if str(p).strip()]
        plate_number = ", ".join(plate_numbers)
    plate_region = (result.get("plate_region") or "").strip()

    if helmet_status == "without_helmet":
        status_badge = "🚨 Pelanggaran (Tanpa Helm)"
    elif helmet_status == "with_helmet":
        status_badge = "✅ Patuh (Memakai Helm)"
    else:
        status_badge = "⚠️ Status Helm Tidak Terdeteksi"

    if is_pillion:
        bonceng_text = f"Ya ({pillion_count} penumpang • total {rider_count} orang)"
    elif rider_count > 0:
        bonceng_text = "Tidak (Berkendara sendiri)"
    else:
        bonceng_text = "-"

    plate_display = html.escape(plate_number) if plate_number else "Tidak terbaca / tidak terdeteksi"
    if plate_number and plate_region and plate_region != "Wilayah Tidak Diketahui":
        plate_display = f"{plate_display} ({html.escape(plate_region)})"

    lines = [
        f"<blockquote><b>🛡️ HASIL ANALISIS CEKHELM</b>\n"
        f"Status: <b>{status_badge}</b></blockquote>",
        "",
        "<blockquote><b>📊 Ringkasan Hitungan Akurat</b>\n"
        f"• Jumlah Pengendara: <b>{rider_count} orang</b> ({vehicle_count} unit)\n"
        f"• Status Boncengan: <b>{html.escape(bonceng_text)}</b>\n"
        f"• Memakai Helm: <b>{helmet_count}</b> | Tanpa Helm: <b>{without_helmet_count}</b>\n"
        f"• Plat Nomor: <b>{plate_display}</b>\n"
        f"• Spion Motor: <b>{html.escape(mirror_status)}</b> ({mirror_count})\n"
        f"• Total Pelanggaran: <b>{violations_count}</b></blockquote>",
    ]

    if riders:
        detail_rows = []
        for idx, r in enumerate(riders, 1):
            st = r.get("helmet_status", "unknown")
            st_lbl = "Pakai Helm ✅" if st == "with_helmet" else ("Tanpa Helm 🚨" if st == "without_helmet" else "Tidak Terdeteksi ⚠️")
            role_lbl = "Pengemudi" if idx == 1 else f"Boncengan #{idx - 1}"
            p_info = r.get("plate") or {}
            p_txt = (p_info.get("text") or "").strip()
            p_suffix = f" • Plat: <code>{html.escape(p_txt)}</code>" if p_txt else ""
            detail_rows.append(f"{idx}. <b>{role_lbl}</b>: {st_lbl}{p_suffix}")
        lines.append("")
        lines.append(
            "<blockquote expandable><b>🔎 Rincian Per Pengendara</b>\n"
            + "\n".join(detail_rows)
            + "</blockquote>"
        )

    return "\n".join(lines)


def format_detection_rich_html(result: Dict[str, Any]) -> str:
    """Bangun tabel HTML Rich Message Bot API (<table bordered>) tanpa angka persen (%) untuk hasil deteksi."""
    helmet_status = result.get("helmet_status", "unknown")
    detections: List[Dict[str, Any]] = result.get("detections", []) or []
    riders: List[Dict[str, Any]] = result.get("riders", []) or []

    rider_count = int(result.get("rider_count", 0))
    helmet_count = int(result.get("helmet_count", 0))
    without_helmet_count = int(result.get("without_helmet_count", 0))
    violations_count = int(result.get("violations_count", without_helmet_count))
    vehicle_count = int(result.get("vehicle_count", 1 if rider_count > 0 else 0))
    is_pillion = bool(result.get("is_pillion", False))
    pillion_count = int(result.get("pillion_count", 0))
    mirror_count = int(result.get("mirror_count", 0))
    mirror_status = str(result.get("mirror_status") or "Tidak Terdeteksi")

    if rider_count == 0 and detections:
        helmet_count = sum(1 for d in detections if d.get("label") == "with_helmet")
        without_helmet_count = sum(1 for d in detections if d.get("label") == "without_helmet")
        rider_count = max(
            sum(1 for d in detections if d.get("label") == "rider"),
            helmet_count + without_helmet_count,
        )

    plate_number = (result.get("plate_number") or "").strip()
    if not plate_number:
        plate_numbers = [str(p).strip() for p in (result.get("plate_numbers") or []) if str(p).strip()]
        plate_number = ", ".join(plate_numbers)
    plate_region = (result.get("plate_region") or "").strip()

    if helmet_status == "without_helmet":
        status_badge = "🚨 Pelanggaran (Tanpa Helm)"
    elif helmet_status == "with_helmet":
        status_badge = "✅ Patuh (Memakai Helm)"
    else:
        status_badge = "⚠️ Status Helm Tidak Terdeteksi"

    if is_pillion:
        bonceng_text = f"Ya ({pillion_count} penumpang • total {rider_count} orang)"
    elif rider_count > 0:
        bonceng_text = "Tidak (Berkendara sendiri)"
    else:
        bonceng_text = "-"

    plate_display = html.escape(plate_number) if plate_number else "Tidak terbaca"
    if plate_number and plate_region and plate_region != "Wilayah Tidak Diketahui":
        plate_display = f"{plate_display} ({html.escape(plate_region)})"

    parts = [
        "<p><b>🛡️ HASIL ANALISIS CEKHELM</b></p>",
        "<table bordered>",
        "<tr><th>PARAMETER</th><th>HASIL DETEKSI</th></tr>",
        f"<tr><td><b>Status</b></td><td><b>{status_badge}</b></td></tr>",
        f"<tr><td><b>Pengendara</b></td><td>{rider_count} orang ({vehicle_count} unit motor)</td></tr>",
        f"<tr><td><b>Boncengan</b></td><td>{html.escape(bonceng_text)}</td></tr>",
        f"<tr><td><b>Pakai Helm</b></td><td>{helmet_count} orang</td></tr>",
        f"<tr><td><b>Tanpa Helm</b></td><td>{without_helmet_count} orang</td></tr>",
        f"<tr><td><b>Plat Nomor</b></td><td>{plate_display}</td></tr>",
        f"<tr><td><b>Spion Motor</b></td><td>{html.escape(mirror_status)} ({mirror_count})</td></tr>",
        f"<tr><td><b>Pelanggaran</b></td><td><b>{violations_count}</b></td></tr>",
        "</table>",
    ]

    if riders:
        parts.append("<table bordered>")
        parts.append("<tr><th>POSISI</th><th>HELM &amp; PLAT</th></tr>")
        for idx, r in enumerate(riders, 1):
            st = r.get("helmet_status", "unknown")
            st_lbl = (
                "Pakai Helm ✅"
                if st == "with_helmet"
                else ("Tanpa Helm 🚨" if st == "without_helmet" else "Tidak Terdeteksi ⚠️")
            )
            role_lbl = "Pengemudi" if idx == 1 else f"Boncengan #{idx - 1}"
            p_info = r.get("plate") or {}
            p_txt = (p_info.get("text") or "").strip()
            p_suffix = f" (Plat: <code>{html.escape(p_txt)}</code>)" if p_txt else ""
            parts.append(
                f"<tr><td><b>{html.escape(role_lbl)}</b></td><td>{st_lbl}{p_suffix}</td></tr>"
            )
        parts.append("</table>")

    return "".join(parts)
