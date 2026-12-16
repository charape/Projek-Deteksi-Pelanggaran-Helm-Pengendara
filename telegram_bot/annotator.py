"""Helper untuk menggambar bounding box dan ringkasan teks dari respon Backend API."""

import io
from typing import Any, Dict, List

from PIL import Image, ImageDraw, ImageFont

LABEL_COLORS = {
    "rider": "#FFA500",          # Oranye
    "with_helmet": "#16A34A",    # Hijau
    "without_helmet": "#DC2626", # Merah
    "number_plate": "#0284C7",   # Biru
}

LABEL_DISPLAY = {
    "rider": "Pengendara",
    "with_helmet": "Pakai Helm",
    "without_helmet": "Tanpa Helm",
    "number_plate": "Plat Nomor",
}


def draw_detections_on_image(image_bytes: bytes, detections: List[Dict[str, Any]]) -> bytes:
    """Gambar bounding box dan label di atas foto dan kembalikan bytes JPEG."""
    with Image.open(io.BytesIO(image_bytes)) as img:
        rgb_img = img.convert("RGB")

    draw = ImageDraw.Draw(rgb_img)
    font = ImageFont.load_default()

    for det in detections:
        label = det.get("label", "unknown")
        conf = float(det.get("confidence", 0.0))
        bbox = det.get("bbox", {})
        x1 = float(bbox.get("x1", 0))
        y1 = float(bbox.get("y1", 0))
        x2 = float(bbox.get("x2", 0))
        y2 = float(bbox.get("y2", 0))
        plate_text = det.get("plate_text")

        color = LABEL_COLORS.get(label, "#6B7280")
        display_name = LABEL_DISPLAY.get(label, label)
        caption = f"{display_name} ({conf * 100:.0f}%)"
        if plate_text:
            caption = f"{display_name}: {plate_text} ({conf * 100:.0f}%)"

        draw.rectangle([x1, y1, x2, y2], outline=color, width=3)

        text_bbox = draw.textbbox((x1, y1), caption, font=font)
        tw = text_bbox[2] - text_bbox[0]
        th = text_bbox[3] - text_bbox[1]
        bg_y1 = max(0.0, y1 - th - 6)
        draw.rectangle([x1, bg_y1, x1 + tw + 8, bg_y1 + th + 6], fill=color)
        draw.text((x1 + 4, bg_y1 + 3), caption, fill="#FFFFFF", font=font)

    out_buf = io.BytesIO()
    rgb_img.save(out_buf, format="JPEG", quality=92)
    return out_buf.getvalue()


def format_detection_summary(result: Dict[str, Any]) -> str:
    """Format teks ringkasan hasil deteksi untuk balasan Telegram."""
    helmet_status = result.get("helmet_status", "unknown")
    plate_numbers: List[str] = result.get("plate_numbers", [])
    detections: List[Dict[str, Any]] = result.get("detections", [])
    proc_ms = result.get("processing_time_ms", 0)

    if helmet_status == "without_helmet":
        status_text = "Tanpa Helm (Pelanggaran)"
    elif helmet_status == "with_helmet":
        status_text = "Pakai Helm (Patuh)"
    else:
        status_text = "Status Helm Tidak Terdeteksi"

    plate_text = ", ".join(plate_numbers) if plate_numbers else "Tidak terbaca / tidak terdeteksi"

    lines = [
        f"Terdeteksi: {status_text}",
        f"Plat: {plate_text}",
        f"Total Objek: {len(detections)}",
        f"Waktu Proses Backend: {proc_ms} ms",
    ]
    if detections:
        lines.append("\nDetail Objek:")
        for det in detections:
            lbl = LABEL_DISPLAY.get(det.get("label", ""), det.get("label", ""))
            conf = float(det.get("confidence", 0.0)) * 100
            extra = f" -> {det['plate_text']}" if det.get("plate_text") else ""
            lines.append(f"- {lbl}: {conf:.1f}%{extra}")

    return "\n".join(lines)
