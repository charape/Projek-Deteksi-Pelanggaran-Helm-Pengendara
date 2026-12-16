"""Builder keyboard inline Bot Telegram API v9.5 (tombol berwarna & grid 2 kolom) + daftar perintah."""

import inspect
from typing import Any, List, Optional

from telegram import BotCommand, InlineKeyboardButton, InlineKeyboardMarkup

_IKB_PARAMS = set(inspect.signature(InlineKeyboardButton.__init__).parameters.keys())


def styled_button(
    text: str,
    *,
    style: Optional[str] = None,
    icon_custom_emoji_id: Optional[str] = None,
    **kwargs: Any,
) -> InlineKeyboardButton:
    """Buat InlineKeyboardButton dengan dukungan warna Bot API 9.4/9.5 (`primary`, `success`, `danger`)."""
    api_kwargs = dict(kwargs.pop("api_kwargs", {}) or {})
    if style:
        if "style" in _IKB_PARAMS:
            kwargs["style"] = style
        else:
            api_kwargs["style"] = style
    if icon_custom_emoji_id:
        if "icon_custom_emoji_id" in _IKB_PARAMS:
            kwargs["icon_custom_emoji_id"] = icon_custom_emoji_id
        else:
            api_kwargs["icon_custom_emoji_id"] = icon_custom_emoji_id
    if api_kwargs:
        kwargs["api_kwargs"] = api_kwargs
    return InlineKeyboardButton(text, **kwargs)


def build_bot_commands() -> List[BotCommand]:
    """Daftar perintah resmi untuk Menu Button pojok kiri bawah Telegram."""
    return [
        BotCommand("start", "Mulai bot & tampilkan menu utama"),
        BotCommand("menu", "Tampilkan menu tombol utama"),
        BotCommand("deteksi", "Kirim foto untuk deteksi helm, plat & spion"),
        BotCommand("riwayat", "Lihat 5 riwayat pemeriksaan terakhir"),
        BotCommand("profil", "Lihat profil & status verifikasi akun"),
        BotCommand("bantuan", "Panduan penggunaan bot CekHelm"),
    ]


def build_main_menu_keyboard(
    app_download_url: str,
    *,
    is_linked: bool = False,
) -> InlineKeyboardMarkup:
    """Bangun menu utama grid 2 kolom dengan tombol berwarna Bot API v9.5."""
    link_btn = (
        styled_button("✅ Akun Terverifikasi", callback_data="menu:profile", style="success")
        if is_linked
        else styled_button("🔗 Hubungkan Akun", callback_data="menu:link", style="success")
    )
    keyboard = [
        [
            styled_button("📷 Deteksi Foto", callback_data="menu:detect", style="primary"),
            styled_button("🕘 Riwayat Saya", callback_data="menu:history", style="primary"),
        ],
        [
            styled_button("📱 Buka Aplikasi CekHelm", url=app_download_url, style="primary"),
            link_btn,
        ],
        [
            styled_button("📊 Statistik Saya", callback_data="menu:stats", style="primary"),
            styled_button("ℹ️ Bantuan", callback_data="menu:help", style="primary"),
        ],
        [
            styled_button(
                "👤 Profil Saya",
                callback_data="menu:profile",
                style="success" if is_linked else "primary",
            ),
            styled_button("⚙️ Pengaturan", callback_data="menu:settings", style="primary"),
        ],
    ]
    return InlineKeyboardMarkup(keyboard)


def build_settings_keyboard(
    notifications_enabled: bool = True,
    language: str = "id",
) -> InlineKeyboardMarkup:
    """Submenu pengaturan notifikasi dan bahasa dengan warna status v9.5."""
    notif_label = "🔔 Notifikasi: Aktif" if notifications_enabled else "🔕 Notifikasi: Mati"
    notif_style = "success" if notifications_enabled else "danger"
    lang_label = "🇮🇩 Bahasa: Indonesia" if language == "id" else "🇬🇧 Language: English"
    keyboard = [
        [
            styled_button(notif_label, callback_data="settings:toggle_notif", style=notif_style),
            styled_button(lang_label, callback_data="settings:toggle_lang", style="primary"),
        ],
        [
            styled_button("⬅️ Kembali ke Menu Utama", callback_data="menu:main", style="primary"),
        ],
    ]
    return InlineKeyboardMarkup(keyboard)


def build_profile_keyboard(is_linked: bool = True) -> InlineKeyboardMarkup:
    """Keyboard aksi pada halaman profil bot."""
    rows = []
    if is_linked:
        rows.append(
            [
                styled_button("🔄 Segarkan Profil", callback_data="menu:profile", style="primary"),
                styled_button("🔌 Putuskan Tautan", callback_data="profile:unlink", style="danger"),
            ]
        )
    else:
        rows.append([styled_button("🔗 Hubungkan Akun", callback_data="menu:link", style="success")])
    rows.append([styled_button("⬅️ Kembali ke Menu Utama", callback_data="menu:main", style="primary")])
    return InlineKeyboardMarkup(rows)


def build_link_prompt_keyboard() -> InlineKeyboardMarkup:
    """Tombol ajakan menautkan akun saat chat belum terhubung."""
    return InlineKeyboardMarkup(
        [
            [styled_button("🔗 Hubungkan Akun Sekarang", callback_data="menu:link", style="success")],
            [styled_button("⬅️ Kembali ke Menu Utama", callback_data="menu:main", style="primary")],
        ]
    )


def build_back_to_menu_keyboard() -> InlineKeyboardMarkup:
    """Tombol cepat kembali ke menu utama & deteksi lagi."""
    return InlineKeyboardMarkup(
        [
            [
                styled_button("⬅️ Menu Utama", callback_data="menu:main", style="primary"),
                styled_button("📷 Deteksi Lagi", callback_data="menu:detect", style="success"),
            ]
        ]
    )
