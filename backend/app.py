"""FastAPI REST Service for DaunSehat Leaf Disease Detection (/api/v1/predict)."""

from __future__ import annotations

import asyncio
from contextlib import asynccontextmanager
from typing import Annotated

from fastapi import FastAPI, File, Form, Header, Request, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from .ml_engine import CLASSIFIER_PATH, DaunSehatMlEngine, MlDomainError

_engine: DaunSehatMlEngine | None = None
_engine_mtime: float = 0.0


def get_engine() -> DaunSehatMlEngine:
    global _engine, _engine_mtime
    current_mtime = CLASSIFIER_PATH.stat().st_mtime if CLASSIFIER_PATH.exists() else 0.0
    if _engine is None or current_mtime != _engine_mtime:
        _engine = DaunSehatMlEngine()
        _engine_mtime = current_mtime
    return _engine


@asynccontextmanager
async def lifespan(app: FastAPI):
    get_engine()
    yield


app = FastAPI(
    title="DaunSehat ML Inference API",
    description="REST Machine Learning API untuk deteksi penyakit daun tanaman pada aplikasi Flutter DaunSehat.",
    version="1.0.0",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.exception_handler(MlDomainError)
async def ml_domain_error_handler(_request: Request, exc: MlDomainError) -> JSONResponse:
    return JSONResponse(
        status_code=exc.status_code,
        content={
            "status": "error",
            "error_code": exc.code,
            "message": exc.message,
        },
    )


@app.get("/api/v1/health")
async def health() -> dict:
    engine = get_engine()
    return {
        "status": "ok",
        "model_version": engine.model_version,
        "classes": engine.classes,
    }


@app.post("/api/v1/predict")
async def predict(
    image: Annotated[UploadFile | None, File()] = None,
    plant_id: Annotated[str | None, Form()] = None,
    x_fault_mode: Annotated[str | None, Header()] = None,
) -> JSONResponse:
    """Endpoint utama prediksi penyakit daun (`POST /api/v1/predict`).
    Header opsional `X-Fault-Mode` hanya aktif bila diminta oleh skrip
    pengujian gangguan jaringan (TC-22 server 500, TC-23 timeout).
    """
    if x_fault_mode == "server_error_500":
        return JSONResponse(
            status_code=500,
            content={
                "status": "error",
                "error_code": "INTERNAL_SERVER_ERROR",
                "message": "Server sedang bermasalah. Coba lagi beberapa saat.",
            },
        )
    if x_fault_mode == "timeout_hang":
        await asyncio.sleep(32.0)

    if image is None:
        raise MlDomainError(
            "MISSING_IMAGE",
            "Berkas foto daun wajib disertakan pada field 'image'.",
            status_code=400,
        )

    raw_bytes = await image.read()
    engine = get_engine()
    result = await asyncio.to_thread(
        engine.predict,
        image_bytes=raw_bytes,
        filename=image.filename or "upload.jpg",
        plant_id=plant_id.strip() if plant_id else None,
    )
    return JSONResponse(status_code=200, content=result)
