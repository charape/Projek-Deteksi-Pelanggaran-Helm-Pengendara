"""Unit test ringan untuk builder keyboard & daftar perintah Bot Telegram."""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from keyboards import (  # noqa: E402
    build_back_to_menu_keyboard,
    build_bot_commands,
    build_link_prompt_keyboard,
    build_main_menu_keyboard,
    build_settings_keyboard,
)


def test_main_menu_keyboard_is_2_column_grid_with_expected_callbacks() -> None:
    url = "https://example.com/cekhelm"
    markup = build_main_menu_keyboard(url)
    rows = markup.inline_keyboard

    assert len(rows) == 4
    for row in rows:
        assert len(row) == 2

    assert rows[0][0].callback_data == "menu:detect"
    assert rows[0][1].callback_data == "menu:history"
    assert rows[1][0].url == url
    assert rows[1][1].callback_data == "menu:link"
    assert rows[2][0].callback_data == "menu:stats"
    assert rows[2][1].callback_data == "menu:help"
    assert rows[3][0].callback_data == "menu:profile"
    assert rows[3][1].callback_data == "menu:settings"


def test_settings_and_helper_keyboards() -> None:
    settings_markup = build_settings_keyboard(notifications_enabled=False, language="en")
    assert settings_markup.inline_keyboard[0][0].callback_data == "settings:toggle_notif"
    assert "Mati" in settings_markup.inline_keyboard[0][0].text
    assert settings_markup.inline_keyboard[0][1].callback_data == "settings:toggle_lang"
    assert settings_markup.inline_keyboard[1][0].callback_data == "menu:main"

    link_markup = build_link_prompt_keyboard()
    assert link_markup.inline_keyboard[0][0].callback_data == "menu:link"
    assert link_markup.inline_keyboard[1][0].callback_data == "menu:main"

    back_markup = build_back_to_menu_keyboard()
    assert back_markup.inline_keyboard[0][0].callback_data == "menu:main"


def test_bot_commands_list() -> None:
    cmds = build_bot_commands()
    names = [c.command for c in cmds]
    assert names == ["start", "menu", "deteksi", "riwayat", "profil", "bantuan"]
