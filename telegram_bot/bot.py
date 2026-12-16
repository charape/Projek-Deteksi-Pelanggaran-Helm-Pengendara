"""Bot Telegram Deteksi Pelanggar Helm & Plat Nomor berbasis menu tombol."""

import logging
import os
from pathlib import Path
from typing import Any, Dict, Optional

import httpx
from dotenv import load_dotenv
from telegram import MenuButtonCommands, Update
from telegram.ext import (
    Application,
    CallbackQueryHandler,
    CommandHandler,
    ContextTypes,
    MessageHandler,
    filters,
)

from annotator import draw_detections_on_image, format_detection_summary
from keyboards import (
    build_back_to_menu_keyboard,
    build_bot_commands,
    build_link_prompt_keyboard,
    build_main_menu_keyboard,
    build_settings_keyboard,
)

load_dotenv(Path(__file__).resolve().parent / ".env")

logging.basicConfig(
    format="%(asctime)s - %(name)s - %(levelname)s - %(message)s",
    level=logging.INFO,
)
logger = logging.getLogger(__name__)

TELEGRAM_BOT_TOKEN = os.getenv("TELEGRAM_BOT_TOKEN", "").strip()
BACKEND_BASE_URL = (
    os.getenv("BACKEND_BASE_URL") or os.getenv("BACKEND_URL") or "http://127.0.0.1:8000"
).rstrip("/")
BACKEND_API_KEY = os.getenv("BACKEND_API_KEY", "").strip()
REQUEST_TIMEOUT = float(os.getenv("REQUEST_TIMEOUT_SECONDS", "30"))
APP_DOWNLOAD_URL = os.getenv(
    "APP_DOWNLOAD_URL",
    "https://github.com/charape/Projek-Deteksi-Pelanggaran-Helm-Pengendara/releases",
).strip()

# State ringan in-memory per-chat untuk pengaturan & prompt tunggu foto
CHAT_SETTINGS: Dict[int, Dict[str, Any]] = {}


def _get_chat_settings(chat_id: int) -> Dict[str, Any]:
    return CHAT_SETTINGS.setdefault(
        chat_id,
        {"notifications": True, "language": "id"},
    )


def _main_menu_text() -> str:
    return (
        "🛡️ *CekHelm Bot — Deteksi Pelanggaran Helm & Plat Nomor*\n\n"
        "Pilih layanan melalui tombol di bawah ini, atau kirim langsung *foto pengendara motor* untuk diperiksa."
    )


def _help_text() -> str:
    return (
        "ℹ️ *Panduan Penggunaan CekHelm Bot*\n\n"
        "1. Tekan *📷 Deteksi Foto* lalu kirimkan foto pengendara motor.\n"
        "2. Untuk melihat riwayat, statistik, dan profil akun CekHelm Anda, "
        "hubungkan akun terlebih dahulu lewat *🔗 Hubungkan Akun*.\n"
        "3. Di aplikasi *CekHelm*, buka menu *Profil → Hubungkan Telegram* untuk "
        "mendapatkan kode 6 digit, lalu kirim:\n"
        "`/hubungkan 123456`\n\n"
        "*Perintah cepat:*\n"
        "• /start atau /menu — Tampilkan menu utama\n"
        "• /deteksi — Mulai pemeriksaan foto\n"
        "• /riwayat — 5 deteksi terakhir\n"
        "• /profil — Informasi akun tertaut\n"
        "• /bantuan — Bantuan penggunaan"
    )


def _link_instruction_text() -> str:
    return (
        "🔗 *Hubungkan Akun CekHelm*\n\n"
        "1. Buka aplikasi *CekHelm* di HP/Web dan masuk ke akun Anda.\n"
        "2. Buka tab *Profil* → ketuk *Hubungkan Telegram*.\n"
        "3. Salin kode OTP 6 digit (berlaku 5 menit).\n"
        "4. Kirim perintah berikut ke chat ini:\n"
        "`/hubungkan KODE_6_DIGIT`\n\n"
        "Contoh: `/hubungkan 482910`"
    )


async def _fetch_linked_session(chat_id: int) -> Optional[Dict[str, Any]]:
    """Ambil sesi & token akun tertaut dari backend via GET /api/v1/telegram/me/{chat_id}."""
    async with httpx.AsyncClient(timeout=REQUEST_TIMEOUT) as client:
        resp = await client.get(
            f"{BACKEND_BASE_URL}/api/v1/telegram/me/{chat_id}",
            headers={"X-API-Key": BACKEND_API_KEY},
        )
    if resp.status_code == 404:
        return None
    resp.raise_for_status()
    return resp.json()


async def _send_or_edit(
    update: Update,
    text: str,
    reply_markup: Any = None,
    parse_mode: str = "Markdown",
) -> None:
    if update.callback_query and update.callback_query.message:
        await update.callback_query.edit_message_text(
            text=text,
            reply_markup=reply_markup,
            parse_mode=parse_mode,
        )
    elif update.message:
        await update.message.reply_text(
            text=text,
            reply_markup=reply_markup,
            parse_mode=parse_mode,
        )


async def post_init(application: Application) -> None:
    """Daftarkan daftar perintah & tombol menu pojok kiri bawah saat startup."""
    await application.bot.set_my_commands(build_bot_commands())
    await application.bot.set_chat_menu_button(menu_button=MenuButtonCommands())
    logger.info("Command list dan Menu Button Telegram berhasil didaftarkan.")


async def start_or_menu_command(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    """Handler /start dan /menu: tampilkan grid tombol 2 kolom."""
    await _send_or_edit(
        update,
        _main_menu_text(),
        reply_markup=build_main_menu_keyboard(APP_DOWNLOAD_URL),
    )


async def detect_command(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    """Handler /deteksi: minta pengguna mengirim foto."""
    await _send_or_edit(
        update,
        "📷 *Deteksi Foto*\n\nSilakan kirimkan foto pengendara motor (JPG/PNG) ke chat ini untuk memeriksa penggunaan helm dan plat nomor.",
        reply_markup=build_back_to_menu_keyboard(),
    )


async def help_command(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    """Handler /bantuan dan /help."""
    await _send_or_edit(
        update,
        _help_text(),
        reply_markup=build_back_to_menu_keyboard(),
    )


async def history_handler(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    """Tampilkan 5 riwayat deteksi terakhir dari GET /api/v1/history milik akun tertaut."""
    chat = update.effective_chat
    if not chat:
        return

    try:
        session = await _fetch_linked_session(chat.id)
        if not session:
            await _send_or_edit(
                update,
                "🔒 *Akun Belum Terhubung*\n\nTautkan akun CekHelm Anda terlebih dahulu untuk melihat riwayat pemeriksaan.",
                reply_markup=build_link_prompt_keyboard(),
            )
            return

        access_token = session["access_token"]
        async with httpx.AsyncClient(timeout=REQUEST_TIMEOUT) as client:
            resp = await client.get(
                f"{BACKEND_BASE_URL}/api/v1/history",
                params={"limit": 5},
                headers={"Authorization": f"Bearer {access_token}"},
            )
        resp.raise_for_status()
        items = resp.json().get("items", [])

        if not items:
            await _send_or_edit(
                update,
                "🕘 *Riwayat Pemeriksaan*\n\nBelum ada riwayat deteksi pada akun Anda.",
                reply_markup=build_back_to_menu_keyboard(),
            )
            return

        lines = ["🕘 *5 Riwayat Pemeriksaan Terakhir*\n"]
        for idx, item in enumerate(items[:5], start=1):
            status_raw = item.get("helmet_status", "unknown")
            status_emoji = "🔴 Pelanggaran" if status_raw == "without_helmet" else (
                "🟢 Patuh Helm" if status_raw == "with_helmet" else "🟡 Tidak Terdeteksi"
            )
            plate = item.get("plate_number") or "-"
            created = str(item.get("created_at", ""))[:16].replace("T", " ")
            lines.append(f"{idx}. {status_emoji} | Plat: `{plate}`\n   🕒 {created}")

        await _send_or_edit(
            update,
            "\n".join(lines),
            reply_markup=build_back_to_menu_keyboard(),
        )
    except httpx.RequestError as exc:
        logger.error("Gagal mengambil riwayat dari backend: %s", exc)
        await _send_or_edit(
            update,
            "Gagal terhubung ke Backend API. Pastikan server aktif.",
            reply_markup=build_back_to_menu_keyboard(),
        )


async def stats_handler(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    """Tampilkan ringkasan statistik dari GET /api/v1/stats/summary milik akun tertaut."""
    chat = update.effective_chat
    if not chat:
        return

    try:
        session = await _fetch_linked_session(chat.id)
        if not session:
            await _send_or_edit(
                update,
                "🔒 *Akun Belum Terhubung*\n\nTautkan akun CekHelm Anda terlebih dahulu untuk melihat statistik.",
                reply_markup=build_link_prompt_keyboard(),
            )
            return

        access_token = session["access_token"]
        async with httpx.AsyncClient(timeout=REQUEST_TIMEOUT) as client:
            resp = await client.get(
                f"{BACKEND_BASE_URL}/api/v1/stats/summary",
                headers={"Authorization": f"Bearer {access_token}"},
            )
        resp.raise_for_status()
        stats = resp.json()

        text = (
            "📊 *Statistik Pemeriksaan Anda*\n\n"
            f"• Total Pemeriksaan: *{stats.get('total_inspections', 0)}*\n"
            f"• 🟢 Patuh Helm: *{stats.get('compliant_count', 0)}*\n"
            f"• 🔴 Pelanggaran: *{stats.get('violation_count', 0)}*\n\n"
            f"📅 *Hari Ini*\n"
            f"• Total: *{stats.get('today_total', 0)}* "
            f"(Patuh: {stats.get('today_compliant', 0)}, Pelanggaran: {stats.get('today_violation', 0)})"
        )
        await _send_or_edit(update, text, reply_markup=build_back_to_menu_keyboard())
    except httpx.RequestError as exc:
        logger.error("Gagal mengambil statistik dari backend: %s", exc)
        await _send_or_edit(
            update,
            "Gagal terhubung ke Backend API. Pastikan server aktif.",
            reply_markup=build_back_to_menu_keyboard(),
        )


async def profile_handler(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    """Tampilkan profil akun dari GET /api/v1/profile milik akun tertaut."""
    chat = update.effective_chat
    if not chat:
        return

    try:
        session = await _fetch_linked_session(chat.id)
        if not session:
            await _send_or_edit(
                update,
                "🔒 *Akun Belum Terhubung*\n\nTautkan akun CekHelm Anda terlebih dahulu untuk melihat profil.",
                reply_markup=build_link_prompt_keyboard(),
            )
            return

        access_token = session["access_token"]
        async with httpx.AsyncClient(timeout=REQUEST_TIMEOUT) as client:
            resp = await client.get(
                f"{BACKEND_BASE_URL}/api/v1/profile",
                headers={"Authorization": f"Bearer {access_token}"},
            )
        resp.raise_for_status()
        user = resp.json()

        text = (
            "👤 *Profil Akun CekHelm*\n\n"
            f"• Nama: *{user.get('name') or '-'}*\n"
            f"• Email: `{user.get('email') or '-'}`\n"
            f"• Jabatan: {user.get('role') or 'Petugas Lapangan'}\n"
            f"• Instansi / Lokasi: {user.get('location') or '-'}\n"
            f"• Total Pemeriksaan: *{user.get('total_inspections', 0)}*"
        )
        await _send_or_edit(update, text, reply_markup=build_back_to_menu_keyboard())
    except httpx.RequestError as exc:
        logger.error("Gagal mengambil profil dari backend: %s", exc)
        await _send_or_edit(
            update,
            "Gagal terhubung ke Backend API. Pastikan server aktif.",
            reply_markup=build_back_to_menu_keyboard(),
        )


async def link_command(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    """Handler /hubungkan <kode_6_digit> untuk menautkan chat_id ke akun backend."""
    if not update.message or not update.effective_chat:
        return

    args = context.args or []
    if not args:
        await update.message.reply_text(
            _link_instruction_text(),
            reply_markup=build_back_to_menu_keyboard(),
            parse_mode="Markdown",
        )
        return

    code = args[0].strip()
    if not code.isdigit() or len(code) != 6:
        await update.message.reply_text(
            "Format kode tidak valid. Masukkan 6 digit angka, contoh: `/hubungkan 123456`",
            parse_mode="Markdown",
        )
        return

    try:
        async with httpx.AsyncClient(timeout=REQUEST_TIMEOUT) as client:
            resp = await client.post(
                f"{BACKEND_BASE_URL}/api/v1/telegram/link",
                headers={"X-API-Key": BACKEND_API_KEY},
                json={"chat_id": str(update.effective_chat.id), "code": code},
            )

        if resp.status_code != 200:
            detail = "Kode tautan tidak valid atau sudah kedaluwarsa."
            try:
                detail = resp.json().get("detail", detail)
            except Exception:
                pass
            await update.message.reply_text(
                f"❌ Gagal menautkan akun: {detail}",
                reply_markup=build_back_to_menu_keyboard(),
            )
            return

        user = resp.json().get("user", {})
        await update.message.reply_text(
            f"✅ Akun Telegram berhasil dihubungkan dengan *{user.get('name', 'Petugas')}* (`{user.get('email', '-')}`).\n\n"
            "Sekarang Anda dapat melihat Riwayat, Statistik, dan Profil langsung dari menu bot.",
            reply_markup=build_main_menu_keyboard(APP_DOWNLOAD_URL),
            parse_mode="Markdown",
        )
    except httpx.RequestError as exc:
        logger.error("Gagal menghubungi backend saat /hubungkan: %s", exc)
        await update.message.reply_text(
            "Gagal terhubung ke Backend API. Pastikan server aktif.",
            reply_markup=build_back_to_menu_keyboard(),
        )


async def handle_callback_query(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    """Satu CallbackQueryHandler untuk seluruh tombol menu dan pengaturan."""
    query = update.callback_query
    if not query:
        return
    await query.answer()

    data = query.data or ""
    chat = update.effective_chat
    if not chat:
        return

    if data == "menu:main":
        await start_or_menu_command(update, context)
    elif data == "menu:detect":
        await detect_command(update, context)
    elif data == "menu:history":
        await history_handler(update, context)
    elif data == "menu:link":
        await _send_or_edit(
            update,
            _link_instruction_text(),
            reply_markup=build_back_to_menu_keyboard(),
        )
    elif data == "menu:stats":
        await stats_handler(update, context)
    elif data == "menu:help":
        await help_command(update, context)
    elif data == "menu:profile":
        await profile_handler(update, context)
    elif data == "menu:settings":
        st = _get_chat_settings(chat.id)
        await _send_or_edit(
            update,
            "⚙️ *Pengaturan Bot*\n\nSesuaikan preferensi notifikasi dan bahasa tampilan:",
            reply_markup=build_settings_keyboard(
                notifications_enabled=st["notifications"],
                language=st["language"],
            ),
        )
    elif data == "settings:toggle_notif":
        st = _get_chat_settings(chat.id)
        st["notifications"] = not st["notifications"]
        await _send_or_edit(
            update,
            "⚙️ *Pengaturan Bot*\n\nPreferensi notifikasi diperbarui.",
            reply_markup=build_settings_keyboard(
                notifications_enabled=st["notifications"],
                language=st["language"],
            ),
        )
    elif data == "settings:toggle_lang":
        st = _get_chat_settings(chat.id)
        st["language"] = "en" if st["language"] == "id" else "id"
        await _send_or_edit(
            update,
            "⚙️ *Pengaturan Bot*\n\nPreferensi bahasa diperbarui.",
            reply_markup=build_settings_keyboard(
                notifications_enabled=st["notifications"],
                language=st["language"],
            ),
        )


async def handle_photo(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    """Terima foto dari user, kirim ke backend (POST /api/v1/detect jika tertaut, atau POST /detect), lalu balas hasil."""
    if not update.message or not update.message.photo or not update.effective_chat:
        return

    status_msg = await update.message.reply_text("Memproses foto ke backend, mohon tunggu...")

    try:
        photo = update.message.photo[-1]
        tg_file = await context.bot.get_file(photo.file_id)
        image_bytes = bytes(await tg_file.download_as_bytearray())

        session = None
        try:
            session = await _fetch_linked_session(update.effective_chat.id)
        except httpx.RequestError:
            session = None

        async with httpx.AsyncClient(timeout=REQUEST_TIMEOUT) as client:
            if session and session.get("access_token"):
                resp = await client.post(
                    f"{BACKEND_BASE_URL}/api/v1/detect",
                    headers={"Authorization": f"Bearer {session['access_token']}"},
                    files={"file": ("telegram_photo.jpg", image_bytes, "image/jpeg")},
                    data={"notes": "Dikirim via Bot Telegram"},
                )
            else:
                resp = await client.post(
                    f"{BACKEND_BASE_URL}/detect",
                    headers={"X-API-Key": BACKEND_API_KEY},
                    files={"file": ("telegram_photo.jpg", image_bytes, "image/jpeg")},
                )

        if resp.status_code == 401:
            await status_msg.edit_text("Gagal: API Key atau sesi backend tidak valid.")
            return
        if resp.status_code == 400:
            detail = resp.json().get("detail", "Foto tidak valid.")
            await status_msg.edit_text(f"Foto ditolak backend: {detail}")
            return
        if resp.status_code != 200:
            await status_msg.edit_text(f"Error backend (HTTP {resp.status_code}). Coba lagi nanti.")
            return

        result = resp.json()
        summary_text = format_detection_summary(result)
        annotated_bytes = draw_detections_on_image(image_bytes, result.get("detections", []))

        await status_msg.delete()
        await update.message.reply_photo(
            photo=annotated_bytes,
            caption=summary_text[:1024],
            reply_markup=build_back_to_menu_keyboard(),
        )

    except httpx.TimeoutException:
        await status_msg.edit_text(
            "Timeout: Backend tidak merespon tepat waktu. Pastikan server aktif."
        )
    except httpx.RequestError as exc:
        logger.error("Koneksi ke backend gagal: %s", exc)
        await status_msg.edit_text(
            "Gagal terhubung ke Backend API. Pastikan server FastAPI sedang berjalan."
        )
    except Exception as exc:
        logger.exception("Kesalahan tidak terduga saat memproses foto: %s", exc)
        await status_msg.edit_text(f"Terjadi kesalahan saat memproses foto: {exc}")


async def handle_non_photo(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    """Beritahu user jika mengirim teks bukan perintah/foto dan tampilkan tombol menu."""
    if not update.message:
        return
    await update.message.reply_text(
        "Silakan kirimkan *foto* pengendara motor untuk dideteksi, atau pilih menu di bawah ini.",
        reply_markup=build_main_menu_keyboard(APP_DOWNLOAD_URL),
        parse_mode="Markdown",
    )


def validate_bot_config() -> None:
    """Pastikan token bot dan API key backend terisi dengan nilai yang valid."""
    if not TELEGRAM_BOT_TOKEN or "GANTI_DENGAN_TOKEN" in TELEGRAM_BOT_TOKEN:
        raise RuntimeError(
            "TELEGRAM_BOT_TOKEN belum dikonfigurasi pada telegram_bot/.env."
        )
    if not BACKEND_API_KEY or BACKEND_API_KEY in {
        "rahasia-deteksi-helm-2026",
        "ganti-dengan-api-key",
    }:
        raise RuntimeError(
            "BACKEND_API_KEY belum dikonfigurasi atau masih memakai nilai default berbahaya."
        )


def main() -> None:
    validate_bot_config()

    app = Application.builder().token(TELEGRAM_BOT_TOKEN).post_init(post_init).build()
    app.add_handler(CommandHandler(["start", "menu"], start_or_menu_command))
    app.add_handler(CommandHandler("deteksi", detect_command))
    app.add_handler(CommandHandler("riwayat", history_handler))
    app.add_handler(CommandHandler("profil", profile_handler))
    app.add_handler(CommandHandler(["bantuan", "help"], help_command))
    app.add_handler(CommandHandler("hubungkan", link_command))
    app.add_handler(CallbackQueryHandler(handle_callback_query))
    app.add_handler(MessageHandler(filters.PHOTO, handle_photo))
    app.add_handler(MessageHandler(~filters.PHOTO & ~filters.COMMAND, handle_non_photo))

    logger.info("Bot Telegram berjalan, terhubung ke backend: %s", BACKEND_BASE_URL)
    app.run_polling(allowed_updates=Update.ALL_TYPES)


if __name__ == "__main__":
    main()
