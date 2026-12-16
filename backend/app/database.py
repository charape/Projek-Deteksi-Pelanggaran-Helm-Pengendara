"""Penyimpanan SQLite ringan untuk pengguna, riwayat pemeriksaan, dan reset kata sandi."""

import json
import sqlite3
import uuid
from contextlib import contextmanager
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, Generator, List, Optional

from .config import settings


def utc_now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def _db_path() -> Path:
    path = Path(settings.database_path)
    path.parent.mkdir(parents=True, exist_ok=True)
    return path


@contextmanager
def get_db() -> Generator[sqlite3.Connection, None, None]:
    conn = sqlite3.connect(str(_db_path()), check_same_thread=False)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON;")
    try:
        yield conn
        conn.commit()
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


def init_db() -> None:
    """Buat tabel SQLite dan folder upload jika belum ada."""
    settings.detections_upload_dir.mkdir(parents=True, exist_ok=True)
    settings.avatars_upload_dir.mkdir(parents=True, exist_ok=True)

    with get_db() as conn:
        conn.executescript(
            """
            CREATE TABLE IF NOT EXISTS users (
                id TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                email TEXT NOT NULL UNIQUE,
                password_hash TEXT,
                nip TEXT NOT NULL DEFAULT '',
                phone TEXT NOT NULL DEFAULT '',
                role TEXT NOT NULL DEFAULT 'Petugas Lapangan',
                location TEXT NOT NULL DEFAULT '',
                avatar_url TEXT NOT NULL DEFAULT '',
                auth_provider TEXT NOT NULL DEFAULT 'email',
                provider_sub TEXT DEFAULT '',
                is_verified INTEGER NOT NULL DEFAULT 1,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS detections (
                id TEXT PRIMARY KEY,
                user_id TEXT,
                source TEXT NOT NULL DEFAULT 'mobile',
                image_url TEXT NOT NULL DEFAULT '',
                image_width INTEGER NOT NULL DEFAULT 0,
                image_height INTEGER NOT NULL DEFAULT 0,
                helmet_status TEXT NOT NULL DEFAULT 'unknown',
                helmet_detected INTEGER NOT NULL DEFAULT 0,
                rider_count INTEGER NOT NULL DEFAULT 0,
                helmet_count INTEGER NOT NULL DEFAULT 0,
                without_helmet_count INTEGER NOT NULL DEFAULT 0,
                helmet_confidence REAL NOT NULL DEFAULT 0.0,
                plate_number TEXT NOT NULL DEFAULT '',
                plate_region TEXT NOT NULL DEFAULT '',
                plate_confidence REAL NOT NULL DEFAULT 0.0,
                plate_numbers_json TEXT NOT NULL DEFAULT '[]',
                boxes_json TEXT NOT NULL DEFAULT '[]',
                location TEXT NOT NULL DEFAULT '',
                notes TEXT NOT NULL DEFAULT '',
                processing_time_ms REAL NOT NULL DEFAULT 0.0,
                created_at TEXT NOT NULL,
                FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE SET NULL
            );

            CREATE INDEX IF NOT EXISTS idx_detections_user_created
                ON detections(user_id, created_at DESC);

            CREATE TABLE IF NOT EXISTS password_resets (
                id TEXT PRIMARY KEY,
                email TEXT NOT NULL,
                reset_code TEXT NOT NULL,
                expires_at TEXT NOT NULL,
                used INTEGER NOT NULL DEFAULT 0,
                created_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS telegram_links (
                chat_id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                linked_at TEXT NOT NULL,
                FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
            );

            CREATE TABLE IF NOT EXISTS telegram_link_codes (
                code TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                expires_at TEXT NOT NULL,
                used INTEGER NOT NULL DEFAULT 0,
                created_at TEXT NOT NULL,
                FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
            );
            """
        )


def _row_to_dict(row: Optional[sqlite3.Row]) -> Optional[Dict[str, Any]]:
    if row is None:
        return None
    return dict(row)


# --- User Operations ---

def get_user_by_email(email: str) -> Optional[Dict[str, Any]]:
    with get_db() as conn:
        row = conn.execute(
            "SELECT * FROM users WHERE lower(email) = lower(?)",
            (email.strip(),),
        ).fetchone()
    return _row_to_dict(row)


def get_user_by_id(user_id: str) -> Optional[Dict[str, Any]]:
    with get_db() as conn:
        row = conn.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    return _row_to_dict(row)


def create_user(
    *,
    name: str,
    email: str,
    password_hash: Optional[str] = None,
    nip: str = "",
    phone: str = "",
    role: str = "Petugas Lapangan",
    location: str = "",
    avatar_url: str = "",
    auth_provider: str = "email",
    provider_sub: str = "",
    is_verified: int = 1,
) -> Dict[str, Any]:
    now = utc_now_iso()
    user_id = str(uuid.uuid4())
    with get_db() as conn:
        conn.execute(
            """
            INSERT INTO users (
                id, name, email, password_hash, nip, phone, role, location,
                avatar_url, auth_provider, provider_sub, is_verified, created_at, updated_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                user_id,
                name.strip(),
                email.strip().lower(),
                password_hash,
                nip.strip(),
                phone.strip(),
                role.strip() or "Petugas Lapangan",
                location.strip(),
                avatar_url.strip(),
                auth_provider,
                provider_sub,
                is_verified,
                now,
                now,
            ),
        )
    created = get_user_by_id(user_id)
    assert created is not None
    return created


def update_user_profile(
    user_id: str,
    *,
    name: Optional[str] = None,
    nip: Optional[str] = None,
    phone: Optional[str] = None,
    role: Optional[str] = None,
    location: Optional[str] = None,
    avatar_url: Optional[str] = None,
    auth_provider: Optional[str] = None,
    provider_sub: Optional[str] = None,
    is_verified: Optional[int] = None,
) -> Optional[Dict[str, Any]]:
    fields: List[str] = []
    values: List[Any] = []
    mapping = {
        "name": name,
        "nip": nip,
        "phone": phone,
        "role": role,
        "location": location,
        "avatar_url": avatar_url,
        "auth_provider": auth_provider,
        "provider_sub": provider_sub,
        "is_verified": is_verified,
    }
    for col, val in mapping.items():
        if val is not None:
            fields.append(f"{col} = ?")
            values.append(val.strip() if isinstance(val, str) else val)

    if not fields:
        return get_user_by_id(user_id)

    fields.append("updated_at = ?")
    values.append(utc_now_iso())
    values.append(user_id)

    with get_db() as conn:
        conn.execute(f"UPDATE users SET {', '.join(fields)} WHERE id = ?", tuple(values))
    return get_user_by_id(user_id)


def create_password_reset(email: str, reset_code: str, expires_at: str) -> None:
    with get_db() as conn:
        conn.execute(
            """
            INSERT INTO password_resets (id, email, reset_code, expires_at, used, created_at)
            VALUES (?, ?, ?, ?, 0, ?)
            """,
            (str(uuid.uuid4()), email.strip().lower(), reset_code, expires_at, utc_now_iso()),
        )


# --- Detection & History Operations ---

def _hydrate_detection_row(row: Dict[str, Any]) -> Dict[str, Any]:
    row["helmet_detected"] = bool(row.get("helmet_detected", 0))
    try:
        row["plate_numbers"] = json.loads(row.pop("plate_numbers_json", "[]") or "[]")
    except json.JSONDecodeError:
        row["plate_numbers"] = []
    try:
        row["boxes"] = json.loads(row.pop("boxes_json", "[]") or "[]")
    except json.JSONDecodeError:
        row["boxes"] = []
    return row


def create_detection_record(
    *,
    user_id: Optional[str],
    source: str,
    image_url: str,
    image_width: int,
    image_height: int,
    helmet_status: str,
    helmet_detected: bool,
    rider_count: int,
    helmet_count: int,
    without_helmet_count: int,
    helmet_confidence: float,
    plate_number: str,
    plate_region: str,
    plate_confidence: float,
    plate_numbers: List[str],
    boxes: List[Dict[str, Any]],
    location: str,
    notes: str,
    processing_time_ms: float,
) -> Dict[str, Any]:
    record_id = str(uuid.uuid4())
    now = utc_now_iso()
    with get_db() as conn:
        conn.execute(
            """
            INSERT INTO detections (
                id, user_id, source, image_url, image_width, image_height,
                helmet_status, helmet_detected, rider_count, helmet_count, without_helmet_count,
                helmet_confidence, plate_number, plate_region, plate_confidence,
                plate_numbers_json, boxes_json, location, notes, processing_time_ms, created_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                record_id,
                user_id,
                source,
                image_url,
                image_width,
                image_height,
                helmet_status,
                1 if helmet_detected else 0,
                rider_count,
                helmet_count,
                without_helmet_count,
                helmet_confidence,
                plate_number,
                plate_region,
                plate_confidence,
                json.dumps(plate_numbers),
                json.dumps(boxes),
                location.strip(),
                notes.strip(),
                processing_time_ms,
                now,
            ),
        )
    rec = get_detection_by_id(record_id, user_id=user_id)
    assert rec is not None
    return rec


def get_detection_by_id(record_id: str, user_id: Optional[str] = None) -> Optional[Dict[str, Any]]:
    with get_db() as conn:
        if user_id is not None:
            row = conn.execute(
                "SELECT * FROM detections WHERE id = ? AND user_id = ?",
                (record_id, user_id),
            ).fetchone()
        else:
            row = conn.execute("SELECT * FROM detections WHERE id = ?", (record_id,)).fetchone()
    raw = _row_to_dict(row)
    return _hydrate_detection_row(raw) if raw else None


def list_detections(
    user_id: str,
    *,
    status_filter: Optional[str] = None,
    search: Optional[str] = None,
    limit: int = 50,
    offset: int = 0,
) -> List[Dict[str, Any]]:
    clauses = ["user_id = ?"]
    params: List[Any] = [user_id]

    if status_filter:
        norm = status_filter.strip().lower()
        if norm in ("patuh", "with_helmet"):
            clauses.append("helmet_status = 'with_helmet'")
        elif norm in ("pelanggaran", "without_helmet"):
            clauses.append("helmet_status = 'without_helmet'")

    if search and search.strip():
        like = f"%{search.strip()}%"
        clauses.append("(plate_number LIKE ? OR plate_region LIKE ? OR location LIKE ? OR notes LIKE ?)")
        params.extend([like, like, like, like])

    params.extend([limit, offset])
    sql = f"""
        SELECT * FROM detections
        WHERE {' AND '.join(clauses)}
        ORDER BY created_at DESC
        LIMIT ? OFFSET ?
    """
    with get_db() as conn:
        rows = conn.execute(sql, tuple(params)).fetchall()
    return [_hydrate_detection_row(dict(r)) for r in rows]


def update_detection_record(
    record_id: str,
    user_id: str,
    *,
    plate_number: Optional[str] = None,
    plate_region: Optional[str] = None,
    location: Optional[str] = None,
    notes: Optional[str] = None,
) -> Optional[Dict[str, Any]]:
    existing = get_detection_by_id(record_id, user_id=user_id)
    if not existing:
        return None

    fields: List[str] = []
    values: List[Any] = []
    if plate_number is not None:
        fields.append("plate_number = ?")
        values.append(plate_number)
        fields.append("plate_numbers_json = ?")
        values.append(json.dumps([plate_number] if plate_number else []))
    if plate_region is not None:
        fields.append("plate_region = ?")
        values.append(plate_region)
    if location is not None:
        fields.append("location = ?")
        values.append(location.strip())
    if notes is not None:
        fields.append("notes = ?")
        values.append(notes.strip())

    if not fields:
        return existing

    values.extend([record_id, user_id])
    with get_db() as conn:
        conn.execute(
            f"UPDATE detections SET {', '.join(fields)} WHERE id = ? AND user_id = ?",
            tuple(values),
        )
    return get_detection_by_id(record_id, user_id=user_id)


def delete_detection_record(record_id: str, user_id: str) -> bool:
    with get_db() as conn:
        cur = conn.execute(
            "DELETE FROM detections WHERE id = ? AND user_id = ?",
            (record_id, user_id),
        )
    return cur.rowcount > 0


def get_user_stats(user_id: str) -> Dict[str, int]:
    today_prefix = datetime.now(timezone.utc).strftime("%Y-%m-%d")
    with get_db() as conn:
        total_row = conn.execute(
            """
            SELECT
                COUNT(*) AS total_inspections,
                COALESCE(SUM(CASE WHEN helmet_status = 'with_helmet' THEN 1 ELSE 0 END), 0) AS compliant_count,
                COALESCE(SUM(CASE WHEN helmet_status = 'without_helmet' THEN 1 ELSE 0 END), 0) AS violation_count
            FROM detections
            WHERE user_id = ?
            """,
            (user_id,),
        ).fetchone()
        today_row = conn.execute(
            """
            SELECT
                COUNT(*) AS today_total,
                COALESCE(SUM(CASE WHEN helmet_status = 'with_helmet' THEN 1 ELSE 0 END), 0) AS today_compliant,
                COALESCE(SUM(CASE WHEN helmet_status = 'without_helmet' THEN 1 ELSE 0 END), 0) AS today_violation
            FROM detections
            WHERE user_id = ? AND created_at LIKE ?
            """,
            (user_id, f"{today_prefix}%"),
        ).fetchone()

    return {
        "total_inspections": int(total_row["total_inspections"] or 0),
        "compliant_count": int(total_row["compliant_count"] or 0),
        "violation_count": int(total_row["violation_count"] or 0),
        "today_total": int(today_row["today_total"] or 0),
        "today_compliant": int(today_row["today_compliant"] or 0),
        "today_violation": int(today_row["today_violation"] or 0),
    }


# --- Telegram Linking Operations ---

def create_telegram_link_code(user_id: str, code: str, expires_at_iso: str) -> None:
    now = utc_now_iso()
    with get_db() as conn:
        # Hapus kode lama yang belum terpakai milik user agar selalu 1 kode aktif terbaru
        conn.execute(
            "DELETE FROM telegram_link_codes WHERE user_id = ? AND used = 0",
            (user_id,),
        )
        conn.execute(
            """
            INSERT OR REPLACE INTO telegram_link_codes (code, user_id, expires_at, used, created_at)
            VALUES (?, ?, ?, 0, ?)
            """,
            (code.strip(), user_id, expires_at_iso, now),
        )


def consume_telegram_link_code(code: str, chat_id: str) -> Optional[Dict[str, Any]]:
    now = utc_now_iso()
    clean_code = code.strip()
    clean_chat_id = str(chat_id).strip()
    with get_db() as conn:
        row = conn.execute(
            """
            SELECT * FROM telegram_link_codes
            WHERE code = ? AND used = 0 AND expires_at > ?
            """,
            (clean_code, now),
        ).fetchone()
        if not row:
            return None

        user_id = row["user_id"]
        conn.execute(
            "UPDATE telegram_link_codes SET used = 1 WHERE code = ?",
            (clean_code,),
        )
        conn.execute(
            """
            INSERT INTO telegram_links (chat_id, user_id, linked_at)
            VALUES (?, ?, ?)
            ON CONFLICT(chat_id) DO UPDATE SET
                user_id = excluded.user_id,
                linked_at = excluded.linked_at
            """,
            (clean_chat_id, user_id, now),
        )
        user_row = conn.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    return _row_to_dict(user_row)


def get_telegram_link_by_chat_id(chat_id: str) -> Optional[Dict[str, Any]]:
    clean_chat_id = str(chat_id).strip()
    with get_db() as conn:
        row = conn.execute(
            """
            SELECT tl.chat_id, tl.linked_at, u.*
            FROM telegram_links tl
            JOIN users u ON u.id = tl.user_id
            WHERE tl.chat_id = ?
            """,
            (clean_chat_id,),
        ).fetchone()
    return _row_to_dict(row)
