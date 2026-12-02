"""Orchestrates the live end-to-end evaluation protocol (A08-K1):
1. Starts the real FastAPI + MobileNetV2 ONNX ML server on http://127.0.0.1:8000
2. Verifies /api/v1/health readiness
3. Executes the Flutter client 450-combination latency & network disruption suite
   (tool/protocol_evaluation_suite.dart)
4. Generates logs/LAPORAN_PENGUJIAN_REVISI.md
5. Shuts down the FastAPI server cleanly.
"""

from __future__ import annotations

import subprocess
import sys
import time
from pathlib import Path

import httpx

ROOT = Path(__file__).resolve().parent.parent
VENV_PY = ROOT / "backend" / ".venv" / "Scripts" / "python.exe"
FLUTTER_BAT = Path(r"C:\flutter\bin\flutter.bat")


def wait_for_server(url: str, timeout_s: float = 25.0) -> dict:
    deadline = time.time() + timeout_s
    while time.time() < deadline:
        try:
            r = httpx.get(url, timeout=2.0)
            if r.status_code == 200:
                return r.json()
        except Exception:
            pass
        time.sleep(0.5)
    raise RuntimeError(f"ML API server did not become ready at {url}")


def main() -> int:
    server_proc: subprocess.Popen | None = None
    already_running = False
    try:
        r = httpx.get("http://127.0.0.1:8000/api/v1/health", timeout=1.5)
        if r.status_code == 200 and r.json().get("model_version") == "2.0.0-dinov2-field-onnx":
            already_running = True
            print("[1/4] Detected active 2.0.0-dinov2-field-onnx server on 127.0.0.1:8000, reusing it.")
    except Exception:
        pass

    if not already_running:
        print("[1/4] Starting live FastAPI + DINOv2 ONNX server on 127.0.0.1:8000 ...")
        server_proc = subprocess.Popen(
            [
                str(VENV_PY),
                "-m",
                "uvicorn",
                "backend.app:app",
                "--host",
                "127.0.0.1",
                "--port",
                "8000",
                "--log-level",
                "warning",
            ],
            cwd=str(ROOT),
        )

    try:
        health = wait_for_server("http://127.0.0.1:8000/api/v1/health")
        print(f"[2/4] Server ready! Health: {health}")

        print("[3/4] Running Flutter end-to-end 450-combination latency & disruption suite...")
        res = subprocess.run(
            [
                str(FLUTTER_BAT),
                "--no-version-check",
                "test",
                "tool/protocol_evaluation_suite.dart",
                "--reporter",
                "expanded",
            ],
            cwd=str(ROOT),
            check=False,
        )
        if res.returncode != 0:
            print(f"[ERROR] Protocol evaluation exited with code {res.returncode}")
            return res.returncode

        print("[4/4] Generating Markdown revision report...")
        subprocess.run(
            [str(VENV_PY), "-m", "backend.generate_markdown_report"],
            cwd=str(ROOT),
            check=True,
        )
        print("ALL PROTOCOL EVALUATIONS COMPLETED SUCCESSFULLY!")
        return 0
    finally:
        if server_proc is not None:
            server_proc.terminate()
            try:
                server_proc.wait(timeout=5.0)
            except subprocess.TimeoutExpired:
                server_proc.kill()


if __name__ == "__main__":
    sys.exit(main())
