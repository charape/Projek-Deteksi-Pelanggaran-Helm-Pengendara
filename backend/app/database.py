"""Penyimpanan SQLite dengan migrasi skema berurutan, refresh token, dan riwayat."""

import json
import logging
import sqlite3
import uuid
from contextlib import contextmanager
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Dict, Generator, List, Optional

from .config import settings

logger = logging.getLogger(__name__)

LATEST_SCHEMA_VERSION = 2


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


def _table_columns(conn: sqlite3.Connection, table_name: str) -> set:
    rows = conn.execute(f"PRAGMA table_info({table_name})").fetchall()
    return {r["name"] for r in rows}


def _apply_migrations(conn: sqlite3.Connection) -> None:
    conn.execute(
        """
        CREATE TABLE IF NOT EXISTS schema_version (
            version INTEGER PRIMARY KEY,
            applied_at TEXT NOT NULL
        );
        """
    )
    row = conn.execute("SELECT COALESCE(MAX(version), 0) AS v FROM schema_version").fetchone()
    current_version = int(row["v"] or 0)

    if current_version < 1:
        conn.executescript(
            """
            CREATE TABLE IF NOT EXISTS refresh_tokens (
                jti TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                expires_at TEXT NOT NULL,
                revoked_at TEXT DEFAULT NULL,
                created_at TEXT NOT NULL,
                FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
            );

            CREATE INDEX IF NOT EXISTS idx_refresh_tokens_user
                ON refresh_tokens(user_id);
            """
        )
        reset_cols = _table_columns(conn, "password_resets")
        if "code_hash" not in reset_cols:
            conn.execute("ALTER TABLE password_resets ADD COLUMN code_hash TEXT NOT NULL DEFAULT '';")
        if "attempts" not in reset_cols:
            conn.execute("ALTER TABLE password_resets ADD COLUMN attempts INTEGER NOT NULL DEFAULT 0;")

        conn.execute(
            "INSERT OR IGNORE INTO schema_version (version, applied_at) VALUES (1, ?)",
            (utc_now_iso(),),
        )
        current_version = 1

    if current_version < 2:
        det_cols = _table_columns(conn, "detections")
        if "image_filename" not in det_cols:
            conn.execute("ALTER TABLE detections ADD COLUMN image_filename TEXT NOT NULL DEFAULT '';")
        if "riders_json" not in det_cols:
            conn.execute("ALTER TABLE detections ADD COLUMN riders_json TEXT NOT NULL DEFAULT '[]';")
        if "violations_count" not in det_cols:
            conn.execute("ALTER TABLE detections ADD COLUMN violations_count INTEGER NOT NULL DEFAULT 0;")

        conn.execute(
            "INSERT OR IGNORE INTO schema_version (version, applied_at) VALUES (2, ?)",
            (utc_now_iso(),),
        )
        current_version = 2

    if current_version < 3:
        tl_cols = _table_columns(conn, "telegram_links")
        if "telegram_username" not in tl_cols:
            conn.execute(
                "ALTER TABLE telegram_links ADD COLUMN telegram_username TEXT NOT NULL DEFAULT '';"
            )
        det_cols = _table_columns(conn, "detections")
        for col_name, col_ddl in (
            ("vehicle_count", "INTEGER NOT NULL DEFAULT 0"),
            ("is_pillion", "INTEGER NOT NULL DEFAULT 0"),
            ("pillion_count", "INTEGER NOT NULL DEFAULT 0"),
            ("plate_count", "INTEGER NOT NULL DEFAULT 0"),
            ("mirror_count", "INTEGER NOT NULL DEFAULT 0"),
            ("mirror_status", "TEXT NOT NULL DEFAULT 'Tidak Terdeteksi'"),
        ):
            if col_name not in det_cols:
                conn.execute(f"ALTER TABLE detections ADD COLUMN {col_name} {col_ddl};")

        conn.execute(
            "INSERT OR IGNORE INTO schema_version (version, applied_at) VALUES (3, ?)",
            (utc_now_iso(),),
        )


def init_db() -> None:
    """Buat tabel SQLite, jalankan migrasi, dan buat folder upload."""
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
                image_filename TEXT NOT NULL DEFAULT '',
                image_width INTEGER NOT NULL DEFAULT 0,
                image_height INTEGER NOT NULL DEFAULT 0,
                helmet_status TEXT NOT NULL DEFAULT 'unknown',
                helmet_detected INTEGER NOT NULL DEFAULT 0,
                rider_count INTEGER NOT NULL DEFAULT 0,
                helmet_count INTEGER NOT NULL DEFAULT 0,
                without_helmet_count INTEGER NOT NULL DEFAULT 0,
                violations_count INTEGER NOT NULL DEFAULT 0,
                helmet_confidence REAL NOT NULL DEFAULT 0.0,
                plate_number TEXT NOT NULL DEFAULT '',
                plate_region TEXT NOT NULL DEFAULT '',
                plate_confidence REAL NOT NULL DEFAULT 0.0,
                plate_numbers_json TEXT NOT NULL DEFAULT '[]',
                boxes_json TEXT NOT NULL DEFAULT '[]',
                riders_json TEXT NOT NULL DEFAULT '[]',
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
                reset_code TEXT NOT NULL DEFAULT '',
                code_hash TEXT NOT NULL DEFAULT '',
                attempts INTEGER NOT NULL DEFAULT 0,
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
        _apply_migrations(conn)
    ensure_default_admin()


def ensure_default_admin() -> Optional[Dict[str, Any]]:
    """Pastikan akun Administrator bawaan tersedia (idempoten)."""
    admin_email = (settings.admin_email or "").strip().lower()
    admin_password = (settings.admin_password or "").strip()
    if not admin_email or not admin_password:
        return None
    existing = get_user_by_email(admin_email)
    if existing is not None:
        return existing
    from .auth_utils import hash_password

    logger.info("Membuat akun Administrator bawaan (%s).", admin_email)
    return create_user(
        name="Administrator",
        email=admin_email,
        password_hash=hash_password(admin_password),
        nip="ADMIN-001",
        phone="-",
        role="Administrator",
        location="Pusat Kontrol CekHelm",
        auth_provider="email",
        is_verified=1,
    )


def cleanup_expired_detections(retention_days: int) -> int:
    """Hapus rekaman dan file foto deteksi yang melebihi masa retensi."""
    if retention_days <= 0:
        return 0
    cutoff = (datetime.now(timezone.utc) - timedelta(days=retention_days)).isoformat()
    with get_db() as conn:
        rows = conn.execute(
            "SELECT id, image_url, image_filename FROM detections WHERE created_at < ?",
            (cutoff,),
        ).fetchall()
        if not rows:
            return 0
        conn.execute("DELETE FROM detections WHERE created_at < ?", (cutoff,))

    deleted_count = len(rows)
    for row in rows:
        fname = (row["image_filename"] or "").strip()
        if not fname and (row["image_url"] or "").startswith("/uploads/detections/"):
            fname = row["image_url"].rsplit("/", 1)[-1]
        if fname:
            target = settings.detections_upload_dir / fname
            if target.exists():
                target.unlink(missing_ok=True)
    logger.info("Membersihkan %d rekaman deteksi kedaluwarsa (>%d hari).", deleted_count, retention_days)
    return deleted_count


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


def get_user_by_provider_sub(provider: str, provider_sub: str) -> Optional[Dict[str, Any]]:
    sub = provider_sub.strip()
    if not sub:
        return None
    with get_db() as conn:
        row = conn.execute(
            "SELECT * FROM users WHERE auth_provider = ? AND provider_sub = ?",
            (provider, sub),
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
    password_hash: Optional[str] = None,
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
        "password_hash": password_hash,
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


# --- Refresh Token Operations ---

def save_refresh_token(jti: str, user_id: str, expires_at: str) -> None:
    with get_db() as conn:
        conn.execute(
            """
            INSERT INTO refresh_tokens (jti, user_id, expires_at, revoked_at, created_at)
            VALUES (?, ?, ?, NULL, ?)
            """,
            (jti, user_id, expires_at, utc_now_iso()),
        )


def get_refresh_token_record(jti: str) -> Optional[Dict[str, Any]]:
    with get_db() as conn:
        row = conn.execute(
            "SELECT * FROM refresh_tokens WHERE jti = ?",
            (jti,),
        ).fetchone()
    return _row_to_dict(row)


def revoke_refresh_token(jti: str) -> None:
    with get_db() as conn:
        conn.execute(
            "UPDATE refresh_tokens SET revoked_at = ? WHERE jti = ? AND revoked_at IS NULL",
            (utc_now_iso(), jti),
        )


def revoke_all_user_refresh_tokens(user_id: str) -> None:
    with get_db() as conn:
        conn.execute(
            "UPDATE refresh_tokens SET revoked_at = ? WHERE user_id = ? AND revoked_at IS NULL",
            (utc_now_iso(), user_id),
        )


# --- Password Reset Operations ---

def create_password_reset(email: str, code_hash: str, expires_at: str) -> str:
    clean_email = email.strip().lower()
    reset_id = str(uuid.uuid4())
    with get_db() as conn:
        conn.execute(
            "UPDATE password_resets SET used = 1 WHERE lower(email) = ? AND used = 0",
            (clean_email,),
        )
        conn.execute(
            """
            INSERT INTO password_resets (id, email, reset_code, code_hash, attempts, expires_at, used, created_at)
            VALUES (?, ?, '', ?, 0, ?, 0, ?)
            """,
            (reset_id, clean_email, code_hash, expires_at, utc_now_iso()),
        )
    return reset_id


def get_latest_active_password_reset(email: str) -> Optional[Dict[str, Any]]:
    with get_db() as conn:
        row = conn.execute(
            """
            SELECT * FROM password_resets
            WHERE lower(email) = lower(?) AND used = 0
            ORDER BY created_at DESC
            LIMIT 1
            """,
            (email.strip(),),
        ).fetchone()
    return _row_to_dict(row)


def increment_password_reset_attempts(reset_id: str) -> int:
    with get_db() as conn:
        conn.execute(
            "UPDATE password_resets SET attempts = attempts + 1 WHERE id = ?",
            (reset_id,),
        )
        row = conn.execute(
            "SELECT attempts FROM password_resets WHERE id = ?",
            (reset_id,),
        ).fetchone()
        attempts = int(row["attempts"]) if row else 0
        if attempts >= 5:
            conn.execute("UPDATE password_resets SET used = 1 WHERE id = ?", (reset_id,))
    return attempts


def mark_password_reset_used(reset_id: str) -> None:
    with get_db() as conn:
        conn.execute("UPDATE password_resets SET used = 1 WHERE id = ?", (reset_id,))


# --- Detection & History Operations ---

def _hydrate_detection_row(row: Dict[str, Any]) -> Dict[str, Any]:
    row["helmet_detected"] = bool(row.get("helmet_detected", 0))
    row["is_pillion"] = bool(row.get("is_pillion", 0))
    for col, key in (
        ("plate_numbers_json", "plate_numbers"),
        ("boxes_json", "boxes"),
        ("riders_json", "riders"),
    ):
        try:
            row[key] = json.loads(row.pop(col, "[]") or "[]")
        except json.JSONDecodeError:
            row[key] = []
    return row


def create_detection_record(
    *,
    record_id: Optional[str] = None,
    user_id: Optional[str],
    source: str,
    image_url: str,
    image_filename: str = "",
    image_width: int,
    image_height: int,
    helmet_status: str,
    helmet_detected: bool,
    rider_count: int,
    vehicle_count: int = 0,
    is_pillion: bool = False,
    pillion_count: int = 0,
    helmet_count: int,
    without_helmet_count: int,
    plate_count: int = 0,
    mirror_count: int = 0,
    mirror_status: str = "Tidak Terdeteksi",
    violations_count: int = 0,
    helmet_confidence: float,
    plate_number: str,
    plate_region: str,
    plate_confidence: float,
    plate_numbers: List[str],
    boxes: List[Dict[str, Any]],
    riders: Optional[List[Dict[str, Any]]] = None,
    location: str,
    notes: str,
    processing_time_ms: float,
) -> Dict[str, Any]:
    rec_id = record_id or str(uuid.uuid4())
    now = utc_now_iso()
    with get_db() as conn:
        conn.execute(
            """
            INSERT INTO detections (
                id, user_id, source, image_url, image_filename, image_width, image_height,
                helmet_status, helmet_detected, rider_count, vehicle_count, is_pillion, pillion_count,
                helmet_count, without_helmet_count, plate_count, mirror_count, mirror_status,
                violations_count, helmet_confidence, plate_number, plate_region, plate_confidence,
                plate_numbers_json, boxes_json, riders_json, location, notes, processing_time_ms, created_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                rec_id,
                user_id,
                source,
                image_url,
                image_filename,
                image_width,
                image_height,
                helmet_status,
                1 if helmet_detected else 0,
                rider_count,
                vehicle_count,
                1 if is_pillion else 0,
                pillion_count,
                helmet_count,
                without_helmet_count,
                plate_count,
                mirror_count,
                mirror_status,
                violations_count,
                helmet_confidence,
                plate_number,
                plate_region,
                plate_confidence,
                json.dumps(plate_numbers),
                json.dumps(boxes),
                json.dumps(riders or []),
                location.strip(),
                notes.strip(),
                processing_time_ms,
                now,
            ),
        )
    rec = get_detection_by_id(rec_id, user_id=user_id)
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


def consume_telegram_link_code(
    code: str,
    chat_id: str,
    telegram_username: str = "",
) -> Optional[Dict[str, Any]]:
    now = utc_now_iso()
    clean_code = code.strip()
    clean_chat_id = str(chat_id).strip()
    clean_username = telegram_username.strip().lstrip("@")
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
        # Hapus link lama untuk user_id ini agar 1 akun terhubung bersih ke 1 chat Telegram terbaru
        conn.execute("DELETE FROM telegram_links WHERE user_id = ? AND chat_id != ?", (user_id, clean_chat_id))
        conn.execute(
            """
            INSERT INTO telegram_links (chat_id, user_id, telegram_username, linked_at)
            VALUES (?, ?, ?, ?)
            ON CONFLICT(chat_id) DO UPDATE SET
                user_id = excluded.user_id,
                telegram_username = excluded.telegram_username,
                linked_at = excluded.linked_at
            """,
            (clean_chat_id, user_id, clean_username, now),
        )
        user_row = conn.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    return _row_to_dict(user_row)


def get_telegram_link_by_chat_id(chat_id: str) -> Optional[Dict[str, Any]]:
    clean_chat_id = str(chat_id).strip()
    with get_db() as conn:
        row = conn.execute(
            """
            SELECT tl.chat_id, tl.telegram_username, tl.linked_at, u.*
            FROM telegram_links tl
            JOIN users u ON u.id = tl.user_id
            WHERE tl.chat_id = ?
            """,
            (clean_chat_id,),
        ).fetchone()
    return _row_to_dict(row)


def get_telegram_link_by_user_id(user_id: str) -> Optional[Dict[str, Any]]:
    with get_db() as conn:
        row = conn.execute(
            """
            SELECT chat_id, telegram_username, linked_at
            FROM telegram_links
            WHERE user_id = ?
            ORDER BY linked_at DESC
            LIMIT 1
            """,
            (user_id,),
        ).fetchone()
    return _row_to_dict(row)


def unlink_telegram_by_user_id(user_id: str) -> bool:
    with get_db() as conn:
        cur = conn.execute("DELETE FROM telegram_links WHERE user_id = ?", (user_id,))
    return cur.rowcount > 0


def unlink_telegram_by_chat_id(chat_id: str) -> bool:
    with get_db() as conn:
        cur = conn.execute("DELETE FROM telegram_links WHERE chat_id = ?", (str(chat_id).strip(),))
    return cur.rowcount > 0
