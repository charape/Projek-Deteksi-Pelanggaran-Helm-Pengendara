"""Bot Telegram Deteksi Pelanggar Helm, Plat Nomor & Spion — Bot API v9.5 + HTML Blockquote."""

import html
import logging
import os
from pathlib import Path
from typing import Any, Dict, Optional

import httpx
from dotenv import load_dotenv
from telegram import MenuButtonCommands, Update
from telegram.error import BadRequest
from telegram.ext import (
    Application,
    CallbackQueryHandler,
    CommandHandler,
    ContextTypes,
    MessageHandler,
    filters,
)

from annotator import (
    draw_detections_on_image,
    format_detection_rich_html,
    format_detection_summary,
)
from keyboards import (
    build_back_to_menu_keyboard,
    build_bot_commands,
    build_link_prompt_keyboard,
    build_main_menu_keyboard,
    build_profile_keyboard,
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
).strip().rstrip("/")
BACKEND_API_KEY = os.getenv("BACKEND_API_KEY", "").strip()
REQUEST_TIMEOUT = float(os.getenv("REQUEST_TIMEOUT_SECONDS", "30"))
APP_DOWNLOAD_URL = os.getenv(
    "APP_DOWNLOAD_URL",
    "https://github.com/charape/Projek-Deteksi-Pelanggaran-Helm-Pengendara/releases",
).strip()

CHAT_SETTINGS: Dict[int, Dict[str, Any]] = {}
_HTTP_CLIENT: Optional[httpx.AsyncClient] = None


def _get_http_client() -> httpx.AsyncClient:
    """Reusable AsyncClient untuk koneksi cepat (keep-alive) ke backend."""
    global _HTTP_CLIENT
    if _HTTP_CLIENT is None or _HTTP_CLIENT.is_closed:
        _HTTP_CLIENT = httpx.AsyncClient(
            timeout=httpx.Timeout(REQUEST_TIMEOUT, connect=10.0),
            limits=httpx.Limits(max_connections=20, max_keepalive_connections=10),
        )
    return _HTTP_CLIENT


def _get_chat_settings(chat_id: int) -> Dict[str, Any]:
    return CHAT_SETTINGS.setdefault(
        chat_id,
        {"notifications": True, "language": "id"},
    )


def _main_menu_text(is_linked: bool = False, user_name: str = "") -> str:
    status_line = (
        f"Status Akun: <b>✅ Terverifikasi ({html.escape(user_name)})</b>"
        if is_linked and user_name
        else ("Status Akun: <b>✅ Terverifikasi</b>" if is_linked else "Status Akun: <i>Belum ditautkan</i>")
    )
    return (
        "<blockquote><b>🛡️ CEKHELM BOT — ANALISIS PELANGGARAN LALU LINTAS</b>\n"
        f"{status_line}</blockquote>\n\n"
        "Pilih layanan melalui tombol berwarna di bawah ini, atau langsung kirimkan "
        "<b>foto pengendara sepeda motor</b> untuk menganalisis helm, jumlah pengendara, "
        "boncengan, plat nomor, dan spion."
    )


def _help_text() -> str:
    return (
        "<blockquote><b>ℹ️ PANDUAN PENGGUNAAN CEKHELM BOT</b>\n"
        "1. Tekan <b>📷 Deteksi Foto</b> lalu kirimkan foto pengendara motor.\n"
        "2. Hasil menampilkan hitungan akurat <b>pengendara, boncengan, helm, plat nomor, dan spion</b>.\n"
        "3. Tautkan akun lewat <b>Profil → Hubungkan Telegram</b> di aplikasi CekHelm "
        "(1 klik tautan langsung atau <code>/hubungkan KODE</code>).</blockquote>\n\n"
        "<blockquote expandable><b>⚡ Daftar Perintah Cepat</b>\n"
        "• <code>/start</code> atau <code>/menu</code> — Tampilkan menu utama\n"
        "• <code>/deteksi</code> — Mulai pemeriksaan foto\n"
        "• <code>/riwayat</code> — 5 pemeriksaan terakhir\n"
        "• <code>/profil</code> — Identitas &amp; status verifikasi akun\n"
        "• <code>/hubungkan KODE</code> — Tautkan akun via OTP 6 digit\n"
        "• <code>/bantuan</code> — Panduan lengkap</blockquote>"
    )


def _link_instruction_text() -> str:
    return (
        "<blockquote><b>🔗 HUBUNGKAN &amp; VERIFIKASI AKUN CEKHELM</b>\n"
        "1. Buka aplikasi <b>CekHelm</b> di HP/Web lalu masuk ke akun Anda.\n"
        "2. Buka tab <b>Profil → Hubungkan Telegram</b>.\n"
        "3. Ketuk <b>Buka &amp; Verifikasi di Telegram</b> (otomatis 1 klik), <i>atau</i> salin kode OTP 6 digit dan kirim:\n"
        "<code>/hubungkan 482910</code></blockquote>\n\n"
        "Setelah terhubung, lencana <b>✅ Terverifikasi</b> akan otomatis aktif di profil aplikasi Anda."
    )


def _main_menu_rich_html(is_linked: bool = False, user_name: str = "") -> str:
    status_cell = (
        f"<b>✅ Terverifikasi</b> ({html.escape(user_name)})"
        if is_linked and user_name
        else ("<b>✅ Terverifikasi</b>" if is_linked else "<i>Belum ditautkan</i>")
    )
    return (
        "<p><b>🛡️ CEKHELM BOT — ANALISIS PELANGGARAN LALU LINTAS</b></p>"
        "<table bordered>"
        "<tr><th>LAYANAN</th><th>FUNGSI &amp; AKSES</th></tr>"
        f"<tr><td><b>Status Akun</b></td><td>{status_cell}</td></tr>"
        "<tr><td><b>📷 Deteksi Foto</b></td><td>Analisis helm, jumlah pengendara, boncengan, plat nomor &amp; spion</td></tr>"
        "<tr><td><b>🕘 Riwayat &amp; Stats</b></td><td>Lihat 5 pemeriksaan terakhir &amp; ringkasan kepatuhan harian</td></tr>"
        "<tr><td><b>📱 Aplikasi &amp; Tautan</b></td><td>Sinkron otomatis dengan aplikasi CekHelm Android/Web</td></tr>"
        "</table>"
        "<p>Pilih layanan melalui tombol berwarna di bawah, atau kirim langsung <b>foto pengendara sepeda motor</b> untuk diperiksa.</p>"
    )


def _help_rich_html() -> str:
    return (
        "<p><b>ℹ️ PANDUAN &amp; PERINTAH CEKHELM BOT</b></p>"
        "<table bordered>"
        "<tr><th>PERINTAH</th><th>KEGUNAAN</th></tr>"
        "<tr><td><b>/start</b> / <b>/menu</b></td><td>Tampilkan menu utama tombol berwarna</td></tr>"
        "<tr><td><b>/deteksi</b></td><td>Kirim foto motor untuk cek helm, plat, boncengan &amp; spion</td></tr>"
        "<tr><td><b>/riwayat</b></td><td>Tampilkan 5 riwayat pemeriksaan terakhir akun Anda</td></tr>"
        "<tr><td><b>/profil</b></td><td>Lihat identitas petugas &amp; status verifikasi Telegram</td></tr>"
        "<tr><td><b>/hubungkan KODE</b></td><td>Tautkan akun via kode OTP 6 digit dari aplikasi</td></tr>"
        "<tr><td><b>/bantuan</b></td><td>Tampilkan tabel panduan penggunaan bot ini</td></tr>"
        "</table>"
        "<p>Atau kirimkan foto langsung ke chat tanpa perintah untuk memulai pemeriksaan cepat.</p>"
    )


def _link_instruction_rich_html() -> str:
    return (
        "<p><b>🔗 HUBUNGKAN &amp; VERIFIKASI AKUN CEKHELM</b></p>"
        "<table bordered>"
        "<tr><th>LANGKAH</th><th>PANDUAN</th></tr>"
        "<tr><td><b>1. Buka Aplikasi</b></td><td>Masuk ke aplikasi <b>CekHelm</b> di HP atau Web</td></tr>"
        "<tr><td><b>2. Menu Profil</b></td><td>Buka tab <b>Profil</b> lalu ketuk <b>Hubungkan Telegram</b></td></tr>"
        "<tr><td><b>3. Verifikasi Cepat</b></td><td>Ketuk <b>Buka Bot Telegram</b> untuk tautan 1-klik, atau kirim <code>/hubungkan KODE</code> (contoh: <code>/hubungkan 482910</code>)</td></tr>"
        "</table>"
        "<p>Setelah berhasil, lencana <b>✅ Terverifikasi</b> otomatis aktif di profil aplikasi Anda.</p>"
    )


async def _send_rich_api(
    chat_id: int,
    rich_html: str,
    reply_markup: Any = None,
    *,
    message_id: Optional[int] = None,
) -> tuple[bool, str]:
    """Kirim atau perbarui Rich Message Bot API (<table bordered>) via httpx keep-alive."""
    if not TELEGRAM_BOT_TOKEN:
        return False, "missing token"
    payload: Dict[str, Any] = {
        "chat_id": chat_id,
        "rich_message": {"html": rich_html},
    }
    if message_id is not None:
        payload["message_id"] = message_id
    if reply_markup is not None:
        payload["reply_markup"] = reply_markup.to_dict() if hasattr(reply_markup, "to_dict") else reply_markup

    method = "editMessageText" if message_id is not None else "sendRichMessage"
    try:
        client = _get_http_client()
        resp = await client.post(
            f"https://api.telegram.org/bot{TELEGRAM_BOT_TOKEN}/{method}",
            json=payload,
        )
        data = resp.json()
        if resp.status_code == 200 and data.get("ok"):
            return True, ""
        return False, str(data.get("description") or f"HTTP {resp.status_code}")
    except Exception as exc:
        return False, str(exc)


async def _fetch_linked_session(chat_id: int) -> Optional[Dict[str, Any]]:
    """Ambil sesi & token akun tertaut dari backend via GET /api/v1/telegram/me/{chat_id}."""
    client = _get_http_client()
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
    parse_mode: str = "HTML",
    rich_html: Optional[str] = None,
) -> None:
    chat = update.effective_chat
    if rich_html and chat:
        if update.callback_query and update.callback_query.message:
            ok, err = await _send_rich_api(
                chat.id,
                rich_html,
                reply_markup=reply_markup,
                message_id=update.callback_query.message.message_id,
            )
            if ok or "message is not modified" in err.lower():
                return
            ok_new, err_new = await _send_rich_api(chat.id, rich_html, reply_markup=reply_markup)
            if ok_new:
                return
            logger.warning("Fallback dari Rich API (callback): %s / %s", err, err_new)
        else:
            ok_new, err_new = await _send_rich_api(chat.id, rich_html, reply_markup=reply_markup)
            if ok_new:
                return
            logger.warning("Fallback dari Rich API (send): %s", err_new)

    if update.callback_query and update.callback_query.message:
        try:
            await update.callback_query.edit_message_text(
                text=text,
                reply_markup=reply_markup,
                parse_mode=parse_mode,
            )
        except BadRequest as exc:
            if "message is not modified" in str(exc).lower():
                return
            await update.callback_query.message.reply_text(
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


async def _perform_account_link(update: Update, code: str) -> None:
    """Jalankan proses penautan OTP 6 digit dari /hubungkan maupun deep-link /start <kode>."""
    chat = update.effective_chat
    tg_user = update.effective_user
    if not chat:
        return

    clean_code = code.strip()
    if not clean_code.isdigit() or len(clean_code) != 6:
        await _send_or_edit(
            update,
            "<blockquote><b>⚠️ Format Kode Tidak Valid</b>\n"
            "Masukkan tepat 6 digit angka OTP, contoh: <code>/hubungkan 123456</code></blockquote>",
            reply_markup=build_back_to_menu_keyboard(),
        )
        return

    username = (tg_user.username or "") if tg_user else ""
    try:
        client = _get_http_client()
        resp = await client.post(
            f"{BACKEND_BASE_URL}/api/v1/telegram/link",
            headers={"X-API-Key": BACKEND_API_KEY},
            json={
                "chat_id": str(chat.id),
                "code": clean_code,
                "telegram_username": username,
            },
        )

        if resp.status_code != 200:
            detail = "Kode tautan tidak valid, sudah dipakai, atau telah kedaluwarsa."
            try:
                detail = resp.json().get("detail", detail)
            except Exception:
                pass
            await _send_or_edit(
                update,
                f"<blockquote><b>❌ Gagal Menautkan Akun</b>\n{html.escape(str(detail))}</blockquote>",
                reply_markup=build_link_prompt_keyboard(),
            )
            return

        user = resp.json().get("user", {})
        user_name = html.escape(str(user.get("name") or "Petugas"))
        user_email = html.escape(str(user.get("email") or "-"))
        await _send_or_edit(
            update,
            f"<blockquote><b>✅ AKUN TELEGRAM TERVERIFIKASI</b>\n"
            f"Terhubung ke: <b>{user_name}</b>\n"
            f"Email: <code>{user_email}</code></blockquote>\n\n"
            "Riwayat deteksi foto, statistik, dan profil Anda kini tersinkronisasi penuh dengan aplikasi CekHelm.",
            reply_markup=build_main_menu_keyboard(APP_DOWNLOAD_URL, is_linked=True),
            rich_html=(
                "<p><b>✅ AKUN TELEGRAM TERVERIFIKASI</b></p>"
                "<table bordered>"
                "<tr><th>DATA AKUN</th><th>STATUS TAUTAN</th></tr>"
                f"<tr><td><b>Nama Petugas</b></td><td>{user_name}</td></tr>"
                f"<tr><td><b>Email</b></td><td><code>{user_email}</code></td></tr>"
                "<tr><td><b>Sinkronisasi</b></td><td>Aktif penuh dengan aplikasi CekHelm</td></tr>"
                "</table>"
                "<p>Silakan gunakan tombol berwarna di bawah atau kirim langsung foto untuk pemeriksaan.</p>"
            ),
        )
    except (httpx.RequestError, httpx.HTTPStatusError) as exc:
        logger.error("Gagal menghubungi backend saat penautan akun: %s", exc)
        await _send_or_edit(
            update,
            "<blockquote><b>⚠️ Koneksi Backend Bermasalah</b>\n"
            "Tidak dapat terhubung ke server CekHelm saat ini. Coba lagi beberapa saat.</blockquote>",
            reply_markup=build_back_to_menu_keyboard(),
        )


async def post_init(application: Application) -> None:
    """Daftarkan daftar perintah & tombol menu pojok kiri bawah saat startup."""
    await application.bot.set_my_commands(build_bot_commands())
    await application.bot.set_chat_menu_button(menu_button=MenuButtonCommands())
    logger.info("Command list dan Menu Button Telegram berhasil didaftarkan.")


async def post_shutdown(application: Application) -> None:
    """Tutup AsyncClient secara bersih saat bot berhenti."""
    global _HTTP_CLIENT
    if _HTTP_CLIENT and not _HTTP_CLIENT.is_closed:
        await _HTTP_CLIENT.aclose()
        _HTTP_CLIENT = None


async def start_or_menu_command(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    """Handler /start dan /menu: dukung deep-link /start <6_digit_otp> dan tampilkan menu utama v9.5."""
    args = getattr(context, "args", None) or []
    if update.message and args:
        arg0 = args[0].strip()
        if arg0.startswith("link_"):
            arg0 = arg0[5:]
        if arg0.isdigit() and len(arg0) == 6:
            await _perform_account_link(update, arg0)
            return

    is_linked = False
    user_name = ""
    chat = update.effective_chat
    if chat:
        try:
            session = await _fetch_linked_session(chat.id)
            if session:
                is_linked = True
                user_name = str((session.get("user") or {}).get("name") or "")
        except Exception:
            pass

    await _send_or_edit(
        update,
        _main_menu_text(is_linked=is_linked, user_name=user_name),
        reply_markup=build_main_menu_keyboard(APP_DOWNLOAD_URL, is_linked=is_linked),
        rich_html=_main_menu_rich_html(is_linked=is_linked, user_name=user_name),
    )


async def detect_command(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    """Handler /deteksi: minta pengguna mengirim foto."""
    await _send_or_edit(
        update,
        "<blockquote><b>📷 DETEKSI FOTO CEKHELM</b>\n"
        "Kirimkan foto pengendara sepeda motor (JPG/PNG) langsung ke chat ini untuk analisis rinci "
        "helm, jumlah pengendara, boncengan, plat nomor, dan spion.</blockquote>",
        reply_markup=build_back_to_menu_keyboard(),
        rich_html=(
            "<p><b>📷 DETEKSI FOTO CEKHELM</b></p>"
            "<table bordered>"
            "<tr><th>OBJEK DETEKSI</th><th>YANG DIPERIKSA AI</th></tr>"
            "<tr><td><b>Helm</b></td><td>Pakai helm vs tanpa helm (termasuk open-face)</td></tr>"
            "<tr><td><b>Pengendara</b></td><td>Jumlah orang &amp; deteksi boncengan</td></tr>"
            "<tr><td><b>Plat &amp; Spion</b></td><td>Pembacaan plat TNKB + kelengkapan spion</td></tr>"
            "</table>"
            "<p>Kirimkan foto pengendara sepeda motor (JPG/PNG) langsung ke chat ini sekarang.</p>"
        ),
    )


async def help_command(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    """Handler /bantuan dan /help."""
    await _send_or_edit(
        update,
        _help_text(),
        reply_markup=build_back_to_menu_keyboard(),
        rich_html=_help_rich_html(),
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
                "<blockquote><b>🔒 Akun Belum Terhubung</b>\n"
                "Tautkan akun CekHelm Anda terlebih dahulu untuk melihat riwayat pemeriksaan.</blockquote>",
                reply_markup=build_link_prompt_keyboard(),
            )
            return

        access_token = session["access_token"]
        client = _get_http_client()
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
                "<blockquote><b>🕘 Riwayat Pemeriksaan</b>\n"
                "Belum ada catatan deteksi yang tersimpan pada akun Anda.</blockquote>",
                reply_markup=build_back_to_menu_keyboard(),
            )
            return

        rows = []
        table_rows = []
        for idx, item in enumerate(items[:5], 1):
            st = item.get("helmet_status", "unknown")
            icon = "🚨 Pelanggaran" if st == "without_helmet" else ("✅ Patuh" if st == "with_helmet" else "⚠️ Tidak Terdeteksi")
            plate = html.escape(str(item.get("plate_number") or "Plat belum terbaca"))
            riders = int(item.get("rider_count", 0))
            helm = int(item.get("helmet_count", 0))
            no_helm = int(item.get("without_helmet_count", 0))
            created = html.escape(str(item.get("created_at", ""))[:16].replace("T", " "))
            rows.append(
                f"{idx}. <b>{icon}</b> • <code>{plate}</code>\n"
                f"   Pengendara: {riders} (Helm: {helm} | Tanpa: {no_helm}) • <i>{created}</i>"
            )
            table_rows.append(
                f"<tr><td><b>#{idx} {icon}</b></td><td>Plat: <code>{plate}</code><br/>Pengendara: {riders} (Helm: {helm} | Tanpa: {no_helm})<br/><i>{created}</i></td></tr>"
            )

        text = (
            "<blockquote><b>🕘 5 RIWAYAT PEMERIKSAAN TERAKHIR</b></blockquote>\n\n"
            "<blockquote expandable>" + "\n\n".join(rows) + "</blockquote>"
        )
        rich_table = (
            "<p><b>🕘 5 RIWAYAT PEMERIKSAAN TERAKHIR</b></p>"
            "<table bordered>"
            "<tr><th>NO &amp; STATUS</th><th>DETAIL PEMERIKSAAN</th></tr>"
            + "".join(table_rows)
            + "</table>"
        )
        await _send_or_edit(
            update,
            text,
            reply_markup=build_back_to_menu_keyboard(),
            rich_html=rich_table,
        )
    except (httpx.RequestError, httpx.HTTPStatusError) as exc:
        logger.error("Gagal mengambil riwayat dari backend: %s", exc)
        await _send_or_edit(
            update,
            "<blockquote><b>⚠️ Gagal Memuat Riwayat</b>\n"
            "Server backend sedang tidak dapat dijangkau atau sesi bermasalah. Coba beberapa saat lagi.</blockquote>",
            reply_markup=build_back_to_menu_keyboard(),
        )


async def stats_handler(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    """Tampilkan statistik pemeriksaan dari GET /api/v1/stats/summary milik akun tertaut."""
    chat = update.effective_chat
    if not chat:
        return

    try:
        session = await _fetch_linked_session(chat.id)
        if not session:
            await _send_or_edit(
                update,
                "<blockquote><b>🔒 Akun Belum Terhubung</b>\n"
                "Tautkan akun CekHelm Anda terlebih dahulu untuk melihat statistik pemeriksaan.</blockquote>",
                reply_markup=build_link_prompt_keyboard(),
            )
            return

        access_token = session["access_token"]
        client = _get_http_client()
        resp = await client.get(
            f"{BACKEND_BASE_URL}/api/v1/stats/summary",
            headers={"Authorization": f"Bearer {access_token}"},
        )
        resp.raise_for_status()
        stats = resp.json()

        text = (
            "<blockquote><b>📊 STATISTIK PEMERIKSAAN ANDA</b>\n"
            f"• Total Pemeriksaan: <b>{stats.get('total_inspections', 0)}</b>\n"
            f"• ✅ Patuh Helm: <b>{stats.get('compliant_count', 0)}</b>\n"
            f"• 🚨 Pelanggaran: <b>{stats.get('violation_count', 0)}</b></blockquote>\n\n"
            "<blockquote><b>📅 Ringkasan Hari Ini</b>\n"
            f"• Total Hari Ini: <b>{stats.get('today_total', 0)}</b>\n"
            f"• Patuh: <b>{stats.get('today_compliant', 0)}</b> | Pelanggaran: <b>{stats.get('today_violation', 0)}</b></blockquote>"
        )
        rich_stats = (
            "<p><b>📊 STATISTIK PEMERIKSAAN ANDA</b></p>"
            "<table bordered>"
            "<tr><th>METRIK</th><th>JUMLAH</th></tr>"
            f"<tr><td><b>Total Pemeriksaan</b></td><td>{stats.get('total_inspections', 0)}</td></tr>"
            f"<tr><td><b>✅ Patuh Helm</b></td><td>{stats.get('compliant_count', 0)}</td></tr>"
            f"<tr><td><b>🚨 Pelanggaran</b></td><td>{stats.get('violation_count', 0)}</td></tr>"
            f"<tr><td><b>📅 Hari Ini (Total)</b></td><td>{stats.get('today_total', 0)} (Patuh: {stats.get('today_compliant', 0)} | Langgar: {stats.get('today_violation', 0)})</td></tr>"
            "</table>"
        )
        await _send_or_edit(
            update,
            text,
            reply_markup=build_back_to_menu_keyboard(),
            rich_html=rich_stats,
        )
    except (httpx.RequestError, httpx.HTTPStatusError) as exc:
        logger.error("Gagal mengambil statistik dari backend: %s", exc)
        await _send_or_edit(
            update,
            "<blockquote><b>⚠️ Gagal Memuat Statistik</b>\n"
            "Tidak dapat terhubung ke Backend API. Coba lagi beberapa saat.</blockquote>",
            reply_markup=build_back_to_menu_keyboard(),
        )


async def profile_handler(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    """Tampilkan profil akun & status verifikasi Telegram dari GET /api/v1/profile."""
    chat = update.effective_chat
    if not chat:
        return

    try:
        session = await _fetch_linked_session(chat.id)
        if not session:
            await _send_or_edit(
                update,
                "<blockquote><b>🔒 Akun Belum Terhubung</b>\n"
                "Tautkan akun CekHelm Anda terlebih dahulu untuk melihat profil.</blockquote>",
                reply_markup=build_link_prompt_keyboard(),
            )
            return

        access_token = session["access_token"]
        client = _get_http_client()
        resp = await client.get(
            f"{BACKEND_BASE_URL}/api/v1/profile",
            headers={"Authorization": f"Bearer {access_token}"},
        )
        resp.raise_for_status()
        user = resp.json()

        tg_user = str(user.get("telegram_username") or "").strip()
        tg_badge = f"✅ Terverifikasi (@{html.escape(tg_user)})" if tg_user else "✅ Terverifikasi"

        text = (
            "<blockquote><b>👤 PROFIL AKUN CEKHELM</b>\n"
            f"• Status Telegram: <b>{tg_badge}</b>\n"
            f"• Nama: <b>{html.escape(str(user.get('name') or '-'))}</b>\n"
            f"• Email: <code>{html.escape(str(user.get('email') or '-'))}</code>\n"
            f"• Jabatan: {html.escape(str(user.get('role') or 'Petugas Lapangan'))}\n"
            f"• Lokasi Tugas: {html.escape(str(user.get('location') or '-'))}\n"
            f"• Total Pemeriksaan: <b>{user.get('total_inspections', 0)}</b></blockquote>"
        )
        rich_prof = (
            "<p><b>👤 PROFIL AKUN CEKHELM</b></p>"
            "<table bordered>"
            "<tr><th>DATA PROFIL</th><th>KETERANGAN</th></tr>"
            f"<tr><td><b>Status Telegram</b></td><td><b>{tg_badge}</b></td></tr>"
            f"<tr><td><b>Nama</b></td><td>{html.escape(str(user.get('name') or '-'))}</td></tr>"
            f"<tr><td><b>Email</b></td><td><code>{html.escape(str(user.get('email') or '-'))}</code></td></tr>"
            f"<tr><td><b>Jabatan</b></td><td>{html.escape(str(user.get('role') or 'Petugas Lapangan'))}</td></tr>"
            f"<tr><td><b>Lokasi Tugas</b></td><td>{html.escape(str(user.get('location') or '-'))}</td></tr>"
            f"<tr><td><b>Total Pemeriksaan</b></td><td>{user.get('total_inspections', 0)}</td></tr>"
            "</table>"
        )
        await _send_or_edit(
            update,
            text,
            reply_markup=build_profile_keyboard(is_linked=True),
            rich_html=rich_prof,
        )
    except (httpx.RequestError, httpx.HTTPStatusError) as exc:
        logger.error("Gagal mengambil profil dari backend: %s", exc)
        await _send_or_edit(
            update,
            "<blockquote><b>⚠️ Gagal Memuat Profil</b>\n"
            "Tidak dapat terhubung ke Backend API. Coba lagi beberapa saat.</blockquote>",
            reply_markup=build_back_to_menu_keyboard(),
        )


async def link_command(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    """Handler /hubungkan <kode_6_digit> untuk menautkan chat_id ke akun backend."""
    if not update.message or not update.effective_chat:
        return

    args = context.args or []
    if not args:
        await _send_or_edit(
            update,
            _link_instruction_text(),
            reply_markup=build_back_to_menu_keyboard(),
            rich_html=_link_instruction_rich_html(),
        )
        return

    await _perform_account_link(update, args[0])


async def handle_callback_query(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    """Satu CallbackQueryHandler untuk seluruh tombol menu, profil, dan pengaturan."""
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
            rich_html=_link_instruction_rich_html(),
        )
    elif data == "menu:stats":
        await stats_handler(update, context)
    elif data == "menu:help":
        await help_command(update, context)
    elif data == "menu:profile":
        await profile_handler(update, context)
    elif data == "profile:unlink":
        try:
            client = _get_http_client()
            await client.post(
                f"{BACKEND_BASE_URL}/api/v1/telegram/unlink-chat",
                headers={"X-API-Key": BACKEND_API_KEY},
                json={"chat_id": str(chat.id)},
            )
            await _send_or_edit(
                update,
                "<blockquote><b>🔌 Tautan Akun Diputuskan</b>\n"
                "Akun Telegram Anda telah diputus dari CekHelm. Anda dapat menautkan ulang kapan saja.</blockquote>",
                reply_markup=build_main_menu_keyboard(APP_DOWNLOAD_URL, is_linked=False),
                rich_html=_main_menu_rich_html(is_linked=False),
            )
        except Exception as exc:
            logger.error("Gagal memutuskan tautan akun: %s", exc)
            await _send_or_edit(
                update,
                "<blockquote><b>⚠️ Gagal Memutuskan Tautan</b>\nSilakan coba lagi beberapa saat.</blockquote>",
                reply_markup=build_back_to_menu_keyboard(),
            )
    elif data == "menu:settings":
        st = _get_chat_settings(chat.id)
        await _send_or_edit(
            update,
            "<blockquote><b>⚙️ PENGATURAN BOT</b>\nSesuaikan preferensi notifikasi dan bahasa tampilan Anda:</blockquote>",
            reply_markup=build_settings_keyboard(
                notifications_enabled=st["notifications"],
                language=st["language"],
            ),
            rich_html=(
                "<p><b>⚙️ PENGATURAN BOT CEKHELM</b></p>"
                "<table bordered>"
                "<tr><th>OPSI</th><th>STATUS SAAT INI</th></tr>"
                f"<tr><td><b>Notifikasi</b></td><td>{'Aktif 🔔' if st['notifications'] else 'Mati 🔕'}</td></tr>"
                f"<tr><td><b>Bahasa</b></td><td>{'Indonesia 🇮🇩' if st['language'] == 'id' else 'English 🇬🇧'}</td></tr>"
                "</table>"
                "<p>Ketuk tombol di bawah untuk mengubah pengaturan.</p>"
            ),
        )
    elif data == "settings:toggle_notif":
        st = _get_chat_settings(chat.id)
        st["notifications"] = not st["notifications"]
        await _send_or_edit(
            update,
            "<blockquote><b>⚙️ PENGATURAN BOT</b>\nPreferensi notifikasi berhasil diperbarui.</blockquote>",
            reply_markup=build_settings_keyboard(
                notifications_enabled=st["notifications"],
                language=st["language"],
            ),
            rich_html=(
                "<p><b>⚙️ PENGATURAN BOT CEKHELM</b></p>"
                "<table bordered>"
                "<tr><th>OPSI</th><th>STATUS TERBARU</th></tr>"
                f"<tr><td><b>Notifikasi</b></td><td>{'Aktif 🔔' if st['notifications'] else 'Mati 🔕'}</td></tr>"
                f"<tr><td><b>Bahasa</b></td><td>{'Indonesia 🇮🇩' if st['language'] == 'id' else 'English 🇬🇧'}</td></tr>"
                "</table>"
                "<p>Preferensi notifikasi berhasil diperbarui.</p>"
            ),
        )
    elif data == "settings:toggle_lang":
        st = _get_chat_settings(chat.id)
        st["language"] = "en" if st["language"] == "id" else "id"
        await _send_or_edit(
            update,
            "<blockquote><b>⚙️ PENGATURAN BOT</b>\nPreferensi bahasa berhasil diperbarui.</blockquote>",
            reply_markup=build_settings_keyboard(
                notifications_enabled=st["notifications"],
                language=st["language"],
            ),
            rich_html=(
                "<p><b>⚙️ PENGATURAN BOT CEKHELM</b></p>"
                "<table bordered>"
                "<tr><th>OPSI</th><th>STATUS TERBARU</th></tr>"
                f"<tr><td><b>Notifikasi</b></td><td>{'Aktif 🔔' if st['notifications'] else 'Mati 🔕'}</td></tr>"
                f"<tr><td><b>Bahasa</b></td><td>{'Indonesia 🇮🇩' if st['language'] == 'id' else 'English 🇬🇧'}</td></tr>"
                "</table>"
                "<p>Preferensi bahasa berhasil diperbarui.</p>"
            ),
        )


async def handle_photo(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    """Terima foto, kirim ke backend (POST /api/v1/detect bila tertaut, atau POST /detect), balas hasil HTML blockquote."""
    if not update.message or not update.message.photo or not update.effective_chat:
        return

    status_msg = await update.message.reply_text(
        "<blockquote><b>⏳ Menganalisis Foto...</b>\n"
        "Sedang memeriksa helm, jumlah pengendara, boncengan, plat nomor, dan spion.</blockquote>",
        parse_mode="HTML",
    )

    try:
        photo = update.message.photo[-1]
        tg_file = await context.bot.get_file(photo.file_id)
        image_bytes = bytes(await tg_file.download_as_bytearray())

        session = None
        try:
            session = await _fetch_linked_session(update.effective_chat.id)
        except Exception:
            session = None

        client = _get_http_client()
        if session and session.get("access_token"):
            resp = await client.post(
                f"{BACKEND_BASE_URL}/api/v1/detect",
                headers={"Authorization": f"Bearer {session['access_token']}"},
                files={"file": ("telegram_photo.jpg", image_bytes, "image/jpeg")},
                data={"notes": "Dikirim via Bot Telegram", "source": "telegram"},
            )
        else:
            resp = await client.post(
                f"{BACKEND_BASE_URL}/detect",
                headers={"X-API-Key": BACKEND_API_KEY},
                files={"file": ("telegram_photo.jpg", image_bytes, "image/jpeg")},
            )

        if resp.status_code == 401:
            await status_msg.edit_text(
                "<blockquote><b>⚠️ Sesi atau API Key Tidak Valid</b>\nSilakan tautkan ulang akun Anda.</blockquote>",
                parse_mode="HTML",
                reply_markup=build_link_prompt_keyboard(),
            )
            return
        if resp.status_code == 400:
            detail = html.escape(str(resp.json().get("detail", "Foto tidak valid.")))
            await status_msg.edit_text(
                f"<blockquote><b>❌ Foto Ditolak</b>\n{detail}</blockquote>",
                parse_mode="HTML",
                reply_markup=build_back_to_menu_keyboard(),
            )
            return
        if resp.status_code != 200:
            await status_msg.edit_text(
                f"<blockquote><b>⚠️ Gangguan Server (HTTP {resp.status_code})</b>\nSilakan coba lagi beberapa saat.</blockquote>",
                parse_mode="HTML",
                reply_markup=build_back_to_menu_keyboard(),
            )
            return

        result = resp.json()
        summary_html = format_detection_summary(result)
        rich_summary_html = format_detection_rich_html(result)
        annotated_bytes = draw_detections_on_image(image_bytes, result.get("detections", []))
        menu_kb = build_back_to_menu_keyboard()

        await status_msg.delete()
        if TELEGRAM_BOT_TOKEN:
            await update.message.reply_photo(
                photo=annotated_bytes,
                caption="<b>🖼️ Visualisasi Deteksi CekHelm</b>",
                parse_mode="HTML",
            )
            ok_rich, _ = await _send_rich_api(
                update.effective_chat.id,
                rich_summary_html,
                reply_markup=menu_kb,
            )
            if not ok_rich:
                await update.message.reply_text(
                    summary_html,
                    parse_mode="HTML",
                    reply_markup=menu_kb,
                )
        else:
            await update.message.reply_photo(
                photo=annotated_bytes,
                caption=summary_html[:1024],
                parse_mode="HTML",
                reply_markup=menu_kb,
            )

    except httpx.TimeoutException:
        await status_msg.edit_text(
            "<blockquote><b>⏱️ Waktu Koneksi Habis</b>\nServer backend membutuhkan waktu terlalu lama. Coba kirim ulang foto.</blockquote>",
            parse_mode="HTML",
            reply_markup=build_back_to_menu_keyboard(),
        )
    except httpx.RequestError as exc:
        logger.error("Koneksi ke backend gagal: %s", exc)
        await status_msg.edit_text(
            "<blockquote><b>⚠️ Gagal Terhubung ke Backend</b>\nPastikan server API CekHelm sedang aktif.</blockquote>",
            parse_mode="HTML",
            reply_markup=build_back_to_menu_keyboard(),
        )
    except Exception as exc:
        logger.exception("Kesalahan tidak terduga saat memproses foto: %s", exc)
        await status_msg.edit_text(
            f"<blockquote><b>❌ Gagal Memproses Foto</b>\n{html.escape(str(exc))}</blockquote>",
            parse_mode="HTML",
            reply_markup=build_back_to_menu_keyboard(),
        )


async def handle_non_photo(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    """Beritahu user jika mengirim teks bukan perintah/foto dan tampilkan tombol menu."""
    if not update.message:
        return
    await update.message.reply_text(
        "<blockquote><b>📷 Kirim Foto Pengendara Motor</b>\n"
        "Silakan kirimkan foto pengendara motor untuk dideteksi, atau pilih layanan melalui tombol di bawah ini.</blockquote>",
        reply_markup=build_main_menu_keyboard(APP_DOWNLOAD_URL),
        parse_mode="HTML",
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

    app = (
        Application.builder()
        .token(TELEGRAM_BOT_TOKEN)
        .post_init(post_init)
        .post_shutdown(post_shutdown)
        .build()
    )
    app.add_handler(CommandHandler(["start", "menu"], start_or_menu_command))
    app.add_handler(CommandHandler("deteksi", detect_command))
    app.add_handler(CommandHandler("riwayat", history_handler))
    app.add_handler(CommandHandler("profil", profile_handler))
    app.add_handler(CommandHandler(["bantuan", "help"], help_command))
    app.add_handler(CommandHandler("hubungkan", link_command))
    app.add_handler(CallbackQueryHandler(handle_callback_query))
    app.add_handler(MessageHandler(filters.PHOTO, handle_photo))
    app.add_handler(MessageHandler(~filters.PHOTO & ~filters.COMMAND, handle_non_photo))

    logger.info("Bot Telegram v9.5 berjalan, terhubung ke backend: %s", BACKEND_BASE_URL)
    app.run_polling(allowed_updates=Update.ALL_TYPES)


if __name__ == "__main__":
    main()
