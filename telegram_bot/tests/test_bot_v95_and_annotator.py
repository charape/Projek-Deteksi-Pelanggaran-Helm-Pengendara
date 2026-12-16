"""Pengujian Bot Telegram API v9.5 (tombol berwarna, HTML blockquote, anotasi tanpa %, deep-link)."""

import io
import sys
from pathlib import Path

from PIL import Image

BOT_DIR = Path(__file__).resolve().parent.parent
if str(BOT_DIR) not in sys.path:
    sys.path.insert(0, str(BOT_DIR))

from annotator import (  # noqa: E402
    draw_detections_on_image,
    format_detection_rich_html,
    format_detection_summary,
)
from keyboards import (  # noqa: E402
    build_back_to_menu_keyboard,
    build_link_prompt_keyboard,
    build_main_menu_keyboard,
    build_profile_keyboard,
    build_settings_keyboard,
)


def test_keyboards_emit_bot_api_v95_colored_styles():
    kb = build_main_menu_keyboard("https://example.com/releases", is_linked=False)
    flat = [btn.to_dict() for row in kb.inline_keyboard for btn in row]
    styles = {b["text"]: b.get("style") for b in flat}
    assert all(b.get("style") in {"primary", "success", "danger"} for b in flat), styles
    assert styles["📷 Deteksi Foto"] == "primary"
    assert styles["📱 Buka Aplikasi CekHelm"] == "success"
    assert styles["🔗 Hubungkan Akun"] == "primary"
    assert styles["📊 Statistik Saya"] == "primary"
    assert styles["ℹ️ Bantuan"] == "success"
    assert styles["👤 Profil Saya"] == "success"
    assert styles["⚙️ Pengaturan"] == "primary"

    kb_linked = build_main_menu_keyboard("https://example.com/releases", is_linked=True)
    flat_linked = [btn.to_dict() for row in kb_linked.inline_keyboard for btn in row]
    assert all(b.get("style") in {"primary", "success", "danger"} for b in flat_linked)
    assert any(b["text"] == "✅ Akun Terverifikasi" and b.get("style") == "success" for b in flat_linked)

    prof_kb = build_profile_keyboard(is_linked=True)
    prof_flat = [btn.to_dict() for row in prof_kb.inline_keyboard for btn in row]
    assert any(b.get("style") == "danger" and "Putuskan" in b["text"] for b in prof_flat)
    assert any(b.get("style") == "danger" and "Kembali" in b["text"] for b in prof_flat)

    link_kb = build_link_prompt_keyboard()
    link_flat = [btn.to_dict() for row in link_kb.inline_keyboard for btn in row]
    assert link_flat[-1].get("style") == "danger"

    settings_off = build_settings_keyboard(notifications_enabled=False, language="en")
    set_flat = [btn.to_dict() for row in settings_off.inline_keyboard for btn in row]
    assert set_flat[0].get("style") == "danger"
    assert set_flat[-1].get("style") == "danger"

    back_kb = build_back_to_menu_keyboard()
    back_flat = [btn.to_dict() for row in back_kb.inline_keyboard for btn in row]
    assert back_flat[0].get("style") == "danger"
    assert back_flat[1].get("style") == "success"


def test_format_detection_summary_uses_html_blockquote_and_no_percent_signs():
    sample_result = {
        "helmet_status": "with_helmet",
        "rider_count": 2,
        "vehicle_count": 1,
        "is_pillion": True,
        "pillion_count": 1,
        "helmet_count": 2,
        "without_helmet_count": 0,
        "plate_number": "B 1234 XYZ",
        "plate_region": "DKI Jakarta, Depok, Bekasi, Tangerang",
        "mirror_count": 2,
        "mirror_status": "Lengkap (2 Spion)",
        "violations_count": 0,
        "riders": [
            {"helmet_status": "with_helmet", "plate": {"text": "B 1234 XYZ"}},
            {"helmet_status": "with_helmet", "plate": {"text": "B 1234 XYZ"}},
        ],
    }
    html_text = format_detection_summary(sample_result)
    assert "<blockquote><b>" in html_text
    assert "<blockquote expandable>" in html_text
    assert "%" not in html_text
    assert "2 orang" in html_text
    assert "Boncengan" in html_text
    assert "Lengkap (2 Spion)" in html_text
    assert "B 1234 XYZ" in html_text

    rich_html = format_detection_rich_html(sample_result)
    assert "<table bordered>" in rich_html
    assert "<tr><th>PARAMETER</th><th>HASIL DETEKSI</th></tr>" in rich_html
    assert "%" not in rich_html
    assert "B 1234 XYZ" in rich_html


def test_bot_rich_tables_and_escape():
    import bot  # noqa: E402

    menu_html = bot._main_menu_rich_html(is_linked=True, user_name="Ilham <Admin>")
    assert "<table bordered>" in menu_html
    assert "Ilham &lt;Admin&gt;" in menu_html
    assert "%" not in menu_html

    help_html = bot._help_rich_html()
    assert "<table bordered>" in help_html

    link_html = bot._link_instruction_rich_html()
    assert "<table bordered>" in link_html


def test_draw_detections_on_image_renders_valid_jpeg_with_spion():
    img = Image.new("RGB", (640, 480), color=(210, 220, 235))
    buf = io.BytesIO()
    img.save(buf, format="JPEG")
    out = draw_detections_on_image(
        buf.getvalue(),
        [
            {"label": "rider", "confidence": 0.91, "bbox": {"x1": 100, "y1": 80, "x2": 450, "y2": 440}},
            {"label": "with_helmet", "confidence": 0.88, "bbox": {"x1": 210, "y1": 90, "x2": 290, "y2": 165}},
            {"label": "number_plate", "confidence": 0.90, "bbox": {"x1": 220, "y1": 340, "x2": 340, "y2": 385}, "plate_text": "B 1234 XYZ"},
            {"label": "spion", "confidence": 0.72, "bbox": {"x1": 120, "y1": 180, "x2": 160, "y2": 210}},
        ],
    )
    assert len(out) > 1000
    with Image.open(io.BytesIO(out)) as verified:
        assert verified.size == (640, 480)
