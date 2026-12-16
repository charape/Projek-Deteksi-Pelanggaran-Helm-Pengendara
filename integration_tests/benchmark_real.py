"""
Benchmark latensi end-to-end nyata menggunakan model YOLOv11 (training/weights/best.pt)
dan EasyOCR pada gambar split test (`dataset/processed/test/images`).

Jalankan manual:
    python integration_tests/benchmark_real.py --limit 5
"""

import argparse
import os
import sys
import time
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent.parent
BACKEND_DIR = ROOT_DIR / "backend"
sys.path.insert(0, str(BACKEND_DIR))

os.environ.setdefault("API_KEY", "benchmark-local-api-key-2026")
os.environ.setdefault("JWT_SECRET_KEY", "benchmark-local-jwt-secret-key-minimal-32-chars")


def main() -> None:
    parser = argparse.ArgumentParser(description="Benchmark latensi nyata Backend YOLOv11 + OCR")
    parser.add_argument(
        "--source",
        type=str,
        default=str(ROOT_DIR / "dataset" / "processed" / "test" / "images"),
        help="Folder gambar uji.",
    )
    parser.add_argument(
        "--limit",
        type=int,
        default=5,
        help="Jumlah maksimum gambar yang diuji.",
    )
    args = parser.parse_args()

    source_dir = Path(args.source)
    if not source_dir.exists():
        print(f"[ERROR] Folder gambar uji tidak ditemukan: {source_dir}")
        sys.exit(1)

    images = sorted(
        p for p in source_dir.iterdir()
        if p.suffix.lower() in {".jpg", ".jpeg", ".png", ".webp"}
    )[: max(1, args.limit)]

    if not images:
        print(f"[ERROR] Tidak ada gambar ditemukan di {source_dir}")
        sys.exit(1)

    from fastapi.testclient import TestClient
    from app.main import app, settings

    latencies_ms = []
    with TestClient(app) as client:
        headers = {"X-API-Key": settings.api_key}
        health = client.get("/health").json()
        print(f"[INFO] /health -> status={health.get('status')}, weights_loaded={health.get('weights_loaded')}")

        for img_path in images:
            t0 = time.perf_counter()
            with img_path.open("rb") as f:
                resp = client.post(
                    "/detect",
                    headers=headers,
                    files={"file": (img_path.name, f, "image/jpeg")},
                )
            elapsed_ms = (time.perf_counter() - t0) * 1000.0
            latencies_ms.append(elapsed_ms)
            payload = resp.json()
            print(
                f"- {img_path.name}: status={resp.status_code} "
                f"time={elapsed_ms:.1f}ms det_status={payload.get('status')} "
                f"plate={payload.get('plate_number')!r} riders={len(payload.get('riders') or [])}"
            )

    avg_ms = sum(latencies_ms) / len(latencies_ms)
    print(f"\n[SUMMARY] {len(latencies_ms)} gambar, rata-rata latensi end-to-end: {avg_ms:.1f} ms")


if __name__ == "__main__":
    main()
