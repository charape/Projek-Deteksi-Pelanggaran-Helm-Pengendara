"""Builder keyboard inline (grid 2 kolom) dan daftar perintah Bot Telegram CekHelm."""

from typing import List

from telegram import BotCommand, InlineKeyboardButton, InlineKeyboardMarkup


def build_bot_commands() -> List[BotCommand]:
    """Daftar perintah resmi untuk Menu Button pojok kiri bawah Telegram."""
    return [
        BotCommand("start", "Mulai bot & tampilkan menu utama"),
        BotCommand("menu", "Tampilkan menu tombol utama"),
        BotCommand("deteksi", "Kirim foto untuk deteksi helm & plat"),
        BotCommand("riwayat", "Lihat 5 riwayat pemeriksaan terakhir"),
        BotCommand("profil", "Lihat profil & statistik akun tertaut"),
        BotCommand("bantuan", "Panduan penggunaan bot CekHelm"),
    ]


def build_main_menu_keyboard(app_download_url: str) -> InlineKeyboardMarkup:
    """Bangun menu utama grid 2 kolom dengan awalan emoji berwarna."""
    keyboard = [
        [
            InlineKeyboardButton("📷 Deteksi Foto", callback_data="menu:detect"),
            InlineKeyboardButton("🕘 Riwayat Saya", callback_data="menu:history"),
        ],
        [
            InlineKeyboardButton("📱 Buka Aplikasi CekHelm", url=app_download_url),
            InlineKeyboardButton("🔗 Hubungkan Akun", callback_data="menu:link"),
        ],
        [
            InlineKeyboardButton("📊 Statistik Saya", callback_data="menu:stats"),
            InlineKeyboardButton("ℹ️ Bantuan", callback_data="menu:help"),
        ],
        [
            InlineKeyboardButton("👤 Profil Saya", callback_data="menu:profile"),
            InlineKeyboardButton("⚙️ Pengaturan", callback_data="menu:settings"),
        ],
    ]
    return InlineKeyboardMarkup(keyboard)


def build_settings_keyboard(
    notifications_enabled: bool = True,
    language: str = "id",
) -> InlineKeyboardMarkup:
    """Submenu pengaturan sederhana untuk notifikasi dan bahasa."""
    notif_label = "🔔 Notifikasi: Aktif" if notifications_enabled else "🔕 Notifikasi: Mati"
    lang_label = "🇮🇩 Bahasa: Indonesia" if language == "id" else "🇬🇧 Language: English"
    keyboard = [
        [
            InlineKeyboardButton(notif_label, callback_data="settings:toggle_notif"),
            InlineKeyboardButton(lang_label, callback_data="settings:toggle_lang"),
        ],
        [
            InlineKeyboardButton("⬅️ Kembali ke Menu Utama", callback_data="menu:main"),
        ],
    ]
    return InlineKeyboardMarkup(keyboard)


def build_link_prompt_keyboard() -> InlineKeyboardMarkup:
    """Tombol ajakan menautkan akun saat chat belum terhubung."""
    return InlineKeyboardMarkup(
        [
            [InlineKeyboardButton("🔗 Hubungkan Akun", callback_data="menu:link")],
            [InlineKeyboardButton("⬅️ Kembali ke Menu Utama", callback_data="menu:main")],
        ]
    )


def build_back_to_menu_keyboard() -> InlineKeyboardMarkup:
    """Tombol kembali ke menu utama."""
    return InlineKeyboardMarkup(
        [[InlineKeyboardButton("⬅️ Kembali ke Menu Utama", callback_data="menu:main")]]
    )
