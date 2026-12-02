"""Pytest suite for DaunSehat real REST Machine Learning backend (/api/v1/predict)."""

from __future__ import annotations

import asyncio
import io
import json
from pathlib import Path

import pytest
from starlette.datastructures import UploadFile

from .app import health, predict
from .ml_engine import MlDomainError

BACKEND_DIR = Path(__file__).resolve().parent
BENCHMARK_30_DIR = BACKEND_DIR / "dataset" / "benchmark_30"
NON_LEAF_TEST_DIR = BACKEND_DIR / "dataset" / "non_leaf_test"


def _make_upload(filename: str, content: bytes) -> UploadFile:
    return UploadFile(filename=filename, file=io.BytesIO(content))


def test_health_endpoint():
    body = asyncio.run(health())
    assert body["status"] == "ok"
    assert "mock" not in body["model_version"].lower()
    assert len(body["classes"]) == 8


def test_predict_real_leaf_without_plant_filter():
    manifest = json.loads((BENCHMARK_30_DIR / "manifest.json").read_text(encoding="utf-8"))
    sample = manifest[0]
    img_bytes = (BENCHMARK_30_DIR / sample["filename"]).read_bytes()

    resp = asyncio.run(
        predict(image=_make_upload(sample["filename"], img_bytes), plant_id=None)
    )
    assert resp.status_code == 200
    body = json.loads(resp.body.decode("utf-8"))
    assert body["status"] == "success"
    assert body["prediction"]["label"] == sample["ground_truth_label"]
    assert 0.0 < body["prediction"]["confidence"] <= 1.0
    assert body["inference_ms"] > 0


def test_predict_matching_plant_id():
    manifest = json.loads((BENCHMARK_30_DIR / "manifest.json").read_text(encoding="utf-8"))
    sample = manifest[0]
    img_bytes = (BENCHMARK_30_DIR / sample["filename"]).read_bytes()

    resp = asyncio.run(
        predict(
            image=_make_upload(sample["filename"], img_bytes),
            plant_id=sample["plant_id"],
        )
    )
    assert resp.status_code == 200
    body = json.loads(resp.body.decode("utf-8"))
    assert body["status"] == "success"


def test_reject_non_leaf_image_e02():
    nl_files = sorted(NON_LEAF_TEST_DIR.glob("*"))
    assert len(nl_files) > 0
    rejected = 0
    for f in nl_files:
        try:
            asyncio.run(predict(image=_make_upload(f.name, f.read_bytes()), plant_id=None))
        except MlDomainError as exc:
            if exc.status_code == 400 and exc.code == "NOT_A_LEAF":
                rejected += 1
    assert rejected >= max(1, len(nl_files) // 2)


def test_reject_plant_mismatch_e02():
    manifest = json.loads((BENCHMARK_30_DIR / "manifest.json").read_text(encoding="utf-8"))
    tomato_sample = next(m for m in manifest if m["plant_id"] == "tomat")
    img_bytes = (BENCHMARK_30_DIR / tomato_sample["filename"]).read_bytes()

    with pytest.raises(MlDomainError) as exc_info:
        asyncio.run(
            predict(
                image=_make_upload(tomato_sample["filename"], img_bytes),
                plant_id="padi",
            )
        )
    assert exc_info.value.status_code == 400
    assert exc_info.value.code == "PLANT_MISMATCH"


def test_reject_unsupported_format_415():
    with pytest.raises(MlDomainError) as exc_info:
        asyncio.run(
            predict(
                image=_make_upload("dokumen.pdf", b"%PDF-1.4 fake pdf content"),
                plant_id=None,
            )
        )
    assert exc_info.value.status_code == 415
    assert exc_info.value.code == "UNSUPPORTED_MEDIA_TYPE"


def test_reject_corrupted_jpeg_400():
    with pytest.raises(MlDomainError) as exc_info:
        asyncio.run(
            predict(
                image=_make_upload("rusak.jpg", b"\xff\xd8\xffcorrupted_bytes_here"),
                plant_id=None,
            )
        )
    assert exc_info.value.status_code == 400
    assert exc_info.value.code == "INVALID_IMAGE"


def test_fault_injection_server_500_tc22():
    manifest = json.loads((BENCHMARK_30_DIR / "manifest.json").read_text(encoding="utf-8"))
    sample = manifest[0]
    img_bytes = (BENCHMARK_30_DIR / sample["filename"]).read_bytes()

    resp = asyncio.run(
        predict(
            image=_make_upload(sample["filename"], img_bytes),
            plant_id=None,
            x_fault_mode="server_error_500",
        )
    )
    assert resp.status_code == 500
    body = json.loads(resp.body.decode("utf-8"))
    assert body["error_code"] == "INTERNAL_SERVER_ERROR"
