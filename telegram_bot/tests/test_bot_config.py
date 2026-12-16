"""Unit test untuk memastikan konfigurasi bot Telegram aman dan membaca env dengan benar."""

import ast
import sys
from pathlib import Path

import pytest

BOT_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BOT_DIR))

import bot  # noqa: E402


def test_bot_source_reads_exact_telegram_bot_token_env() -> None:
    src = (BOT_DIR / "bot.py").read_text(encoding="utf-8")
    tree = ast.parse(src)
    found_call = False
    for node in ast.walk(tree):
        if (
            isinstance(node, ast.Call)
            and isinstance(node.func, ast.Attribute)
            and node.func.attr == "getenv"
            and node.args
            and isinstance(node.args[0], ast.Constant)
            and node.args[0].value == "TELEGRAM_BOT_TOKEN"
        ):
            found_call = True
            break
    assert found_call, "bot.py harus memanggil os.getenv('TELEGRAM_BOT_TOKEN', ...)"


def test_bot_rejects_missing_or_default_api_key(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(bot, "TELEGRAM_BOT_TOKEN", "123456:valid_dummy_token")
    monkeypatch.setattr(bot, "BACKEND_API_KEY", "")
    with pytest.raises(RuntimeError, match="BACKEND_API_KEY"):
        bot.validate_bot_config()

    monkeypatch.setattr(bot, "BACKEND_API_KEY", "rahasia-deteksi-helm-2026")
    with pytest.raises(RuntimeError, match="BACKEND_API_KEY"):
        bot.validate_bot_config()

    monkeypatch.setattr(bot, "BACKEND_API_KEY", "kunci-acak-valid-untuk-pengujian-123")
    bot.validate_bot_config()


def test_app_download_url_points_to_github_releases() -> None:
    src = (BOT_DIR / "bot.py").read_text(encoding="utf-8")
    assert "https://github.com/charape/Projek-Deteksi-Pelanggaran-Helm-Pengendara/releases" in src
