"""Production ML Inference Engine v2.0 for DaunSehat REST API (DINOv2 + MobileNetV2)."""

from __future__ import annotations

import time
from pathlib import Path
from typing import Any

import joblib
import numpy as np
from PIL import UnidentifiedImageError

from .feature_extractor import LeafFeatureExtractor, MODELS_DIR

CLASSIFIER_PATH = MODELS_DIR / "leaf_disease_classifier.joblib"
MODEL_VERSION = "2.0.0-dinov2-field-onnx"

LABEL_TO_PLANT: dict[str, str] = {
    "Tomato_Late_blight": "tomat",
    "Tomato_healthy": "tomat",
    "Pepper_Bacterial_spot": "cabai",
    "Pepper_healthy": "cabai",
    "Rice_Blast": "padi",
    "Rice_healthy": "padi",
    "Mango_Anthracnose": "mangga",
    "Mango_healthy": "mangga",
}

PLANT_NAMES_ID: dict[str, str] = {
    "tomat": "Tomat",
    "cabai": "Cabai",
    "padi": "Padi",
    "mangga": "Mangga",
}


class MlDomainError(Exception):
    """Base domain exception for ML input validation errors (HTTP 400/415)."""

    def __init__(self, code: str, message: str, status_code: int = 400) -> None:
        super().__init__(message)
        self.code = code
        self.message = message
        self.status_code = status_code


class DaunSehatMlEngine:
    """Field-robust ML inference engine v2.0 combining Meta DINOv2 ViT-S/14
    (foreground-masked patch pooling), leaf-isolated MobileNetV2 ONNX, and
    interior-only leaf lesion analysis.
    """

    def __init__(
        self,
        extractor: LeafFeatureExtractor | None = None,
        bundle_path: Path = CLASSIFIER_PATH,
    ) -> None:
        self.extractor = extractor or LeafFeatureExtractor()
        if not bundle_path.exists():
            raise FileNotFoundError(
                f"Trained classifier bundle not found at {bundle_path}. Run train_model.py first."
            )
        bundle: dict[str, Any] = joblib.load(bundle_path)
        self.disease_clf = bundle["disease_classifier"]
        self.plant_clf = bundle.get("plant_classifier")
        self.ood_clf = bundle["ood_classifier"]
        self.classes: list[str] = list(bundle["classes"])
        self.plant_classes: list[str] = list(
            bundle.get("plant_classes", ["tomat", "cabai", "padi", "mangga"])
        )
        self.model_version: str = bundle.get("model_version", MODEL_VERSION)

    def predict(
        self,
        image_bytes: bytes,
        filename: str = "upload.jpg",
        plant_id: str | None = None,
    ) -> dict[str, Any]:
        t0 = time.perf_counter()

        if not image_bytes:
            raise MlDomainError(
                "EMPTY_IMAGE",
                "Berkas gambar kosong atau tidak dapat dibaca.",
                status_code=400,
            )

        ext = filename.lower().rsplit(".", 1)[-1] if "." in filename else ""
        is_png = image_bytes[:8] == b"\x89PNG\r\n\x1a\n"
        is_jpg = image_bytes[:3] == b"\xff\xd8\xff"
        if not (is_png or is_jpg) and ext not in ("jpg", "jpeg", "png"):
            raise MlDomainError(
                "UNSUPPORTED_MEDIA_TYPE",
                "Format gambar tidak didukung. Gunakan berkas JPG atau PNG.",
                status_code=415,
            )

        try:
            img = self.extractor.load_rgb_image(image_bytes)
        except (UnidentifiedImageError, OSError, ValueError) as exc:
            raise MlDomainError(
                "INVALID_IMAGE",
                "Berkas bukan gambar yang valid atau rusak.",
                status_code=400,
            ) from exc

        if img.width < 32 or img.height < 32:
            raise MlDomainError(
                "IMAGE_TOO_SMALL",
                "Resolusi foto terlalu kecil untuk dianalisis (minimal 32x32 piksel).",
                status_code=400,
            )

        extracted = self.extractor.extract_all(img)
        full_feat = extracted["features"].reshape(1, -1)
        leaf_feat = full_feat[:, :886]

        # Step 1: Out-of-Distribution / Non-Leaf check (Defect E-02)
        leaf_prob = float(self.ood_clf.predict_proba(full_feat)[0, 1])
        green_ratio = extracted["green_ratio"]
        veg_ratio = extracted["veg_ratio"]

        if leaf_prob < 0.40 or (green_ratio < 0.015 and veg_ratio < 0.05 and leaf_prob < 0.70):
            raise MlDomainError(
                "NOT_A_LEAF",
                "Objek pada foto tidak terdeteksi sebagai daun tanaman. "
                "Pastikan daun terlihat jelas di dalam bingkai.",
                status_code=400,
            )

        # Step 2: 8-Class Supervised Disease Classification + 4-Species Plant Verification
        probs = self.disease_clf.predict_proba(leaf_feat)[0].astype(np.float64)
        probs = probs / np.sum(probs)

        plant_masses: dict[str, float] = {"tomat": 0.0, "cabai": 0.0, "padi": 0.0, "mangga": 0.0}
        for idx, cls_name in enumerate(self.classes):
            p_id = LABEL_TO_PLANT[cls_name]
            plant_masses[p_id] += float(probs[idx])

        if self.plant_clf is not None:
            sp_probs = self.plant_clf.predict_proba(leaf_feat)[0]
            for idx, p_id in enumerate(self.plant_classes):
                plant_masses[p_id] = 0.45 * plant_masses[p_id] + 0.55 * float(sp_probs[idx])

        total_pm = sum(plant_masses.values()) or 1.0
        for k in plant_masses:
            plant_masses[k] /= total_pm

        best_plant = max(plant_masses, key=plant_masses.get)  # type: ignore[arg-type]
        best_plant_mass = plant_masses[best_plant]

        # Step 3: STRICT Plant-Species Mismatch Blocking (Defect E-02)
        if plant_id and plant_id in PLANT_NAMES_ID:
            selected_mass = plant_masses.get(plant_id, 0.0)
            if best_plant != plant_id or selected_mass < 0.48:
                pred_name = PLANT_NAMES_ID[best_plant]
                sel_name = PLANT_NAMES_ID[plant_id]
                raise MlDomainError(
                    "PLANT_MISMATCH",
                    f"Foto daun terdeteksi sebagai daun {pred_name} "
                    f"(kecocokan {(best_plant_mass * 100):.0f}%), tidak sesuai dengan "
                    f"pilihan {sel_name} ({(selected_mass * 100):.0f}%). "
                    f"Proses dihentikan agar diagnosis tidak salah tanaman. "
                    f"Silakan pilih tanaman '{pred_name}' atau ambil ulang foto daun {sel_name}.",
                    status_code=400,
                )

            masked = np.array(
                [
                    probs[i] if LABEL_TO_PLANT[c] == plant_id else 0.0
                    for i, c in enumerate(self.classes)
                ],
                dtype=np.float64,
            )
            if np.sum(masked) > 0:
                probs = masked / np.sum(masked)
        else:
            # When plant_id is NOT selected by user, align 8-class disease probabilities
            # with the dedicated 4-species plant classifier so species identification
            # (e.g. Cabai vs Tomat in outdoor field photos) stays consistent!
            aligned = np.array(
                [
                    probs[i] * (0.5 + plant_masses[LABEL_TO_PLANT[c]])
                    for i, c in enumerate(self.classes)
                ],
                dtype=np.float64,
            )
            probs = aligned / np.sum(aligned)

        top_idx = int(np.argmax(probs))
        top_label = self.classes[top_idx]
        confidence = round(float(np.clip(probs[top_idx], 0.01, 0.99)), 4)
        inference_ms = round((time.perf_counter() - t0) * 1000.0, 2)

        return {
            "status": "success",
            "prediction": {
                "label": top_label,
                "confidence": confidence,
                "plant_id": LABEL_TO_PLANT[top_label],
                "leaf_probability": round(leaf_prob, 4),
            },
            "model_version": self.model_version,
            "inference_ms": inference_ms,
        }
