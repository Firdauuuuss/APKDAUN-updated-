"""Trains v2.0 DINOv2 + MobileNetV2 field-robust classifiers on 440+ real field
& studio leaf photos (PlantDoc outdoor, COLD field Chili/Cabai, Rice Bangladesh,
MangoLeafBD, PlantVillage) plus realistic soil+hand field-composite augmentations.
"""

from __future__ import annotations

import json
import shutil
from pathlib import Path

import joblib
import numpy as np
from PIL import Image, ImageDraw, ImageEnhance
from sklearn.calibration import CalibratedClassifierCV
from sklearn.ensemble import VotingClassifier
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score, classification_report, confusion_matrix, f1_score
from sklearn.model_selection import train_test_split
from sklearn.neural_network import MLPClassifier
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import StandardScaler

from .feature_extractor import LeafFeatureExtractor, MODELS_DIR
from .ml_engine import CLASSIFIER_PATH, LABEL_TO_PLANT, MODEL_VERSION

BACKEND_DIR = Path(__file__).resolve().parent
RAW_DATASET_DIR = BACKEND_DIR / "dataset" / "raw"
BENCHMARK_30_DIR = BACKEND_DIR / "dataset" / "benchmark_30"
NON_LEAF_TEST_DIR = BACKEND_DIR / "dataset" / "non_leaf_test"
REPORT_PATH = MODELS_DIR / "training_report.json"

LEAF_CLASSES = [
    "Tomato_Late_blight",
    "Tomato_healthy",
    "Pepper_Bacterial_spot",
    "Pepper_healthy",
    "Rice_Blast",
    "Rice_healthy",
    "Mango_Anthracnose",
    "Mango_healthy",
]

PLANT_CLASSES = ["tomat", "cabai", "padi", "mangga"]


def _make_soil_and_hand_composite(img: Image.Image, rng: np.random.Generator) -> Image.Image:
    """Simulates a real farmer field photo: places the leaf at 45%-70% scale on
    textured brown wet/dry soil + optional human finger/hand region at the corner,
    teaching the classifier to NEVER confuse soil/fingers with Late Blight rot!
    """
    size = 256
    # Generate textured brown soil/mulch canvas
    base_r = rng.integers(75, 125, size=(size, size), dtype=np.int16)
    base_g = (base_r * rng.uniform(0.70, 0.84)).astype(np.int16)
    base_b = (base_r * rng.uniform(0.52, 0.68)).astype(np.int16)
    grain = rng.integers(-22, 23, size=(size, size, 1), dtype=np.int16)
    soil = np.clip(np.stack([base_r, base_g, base_b], axis=-1) + grain, 15, 220).astype(np.uint8)
    canvas = Image.fromarray(soil, mode="RGB")

    # Extract leaf from studio backdrop if studio backdrop exists, then paste at 52%-72% scale
    scale = float(rng.uniform(0.52, 0.74))
    lw = max(64, int(size * scale))
    lh = max(64, int(size * scale))
    leaf_resized = img.resize((lw, lh), Image.Resampling.BILINEAR)
    arr = np.asarray(leaf_resized, dtype=np.uint8)
    r, g, b = arr[:, :, 0].astype(np.int16), arr[:, :, 1].astype(np.int16), arr[:, :, 2].astype(np.int16)
    max_c = np.maximum(np.maximum(r, g), b)
    min_c = np.minimum(np.minimum(r, g), b)
    studio_bg = ((max_c - min_c) < 26) & (g <= (r + 8)) & (max_c > 95)
    alpha = np.where(studio_bg, 0, 255).astype(np.uint8)
    mask_im = Image.fromarray(alpha, mode="L")

    ox = int(rng.integers(10, max(12, size - lw - 10)))
    oy = int(rng.integers(10, max(12, size - lh - 10)))
    canvas.paste(leaf_resized, (ox, oy), mask=mask_im)

    # Optionally draw a warm skin-toned finger shape touching the edge of the frame (50% chance)
    if rng.random() < 0.55:
        draw = ImageDraw.Draw(canvas)
        skin_col = (
            int(rng.integers(185, 228)),
            int(rng.integers(135, 175)),
            int(rng.integers(115, 152)),
        )
        fx0 = int(rng.integers(int(size * 0.52), int(size * 0.75)))
        fy0 = int(rng.integers(int(size * 0.55), int(size * 0.78)))
        draw.rounded_rectangle([fx0, fy0, size - 4, fy0 + 36], radius=16, fill=skin_col)

    return canvas


def _augment_training_image(img: Image.Image, rng: np.random.Generator) -> list[Image.Image]:
    variants = [img]
    variants.append(img.transpose(Image.Transpose.FLIP_LEFT_RIGHT))
    variants.append(_make_soil_and_hand_composite(img, rng))
    bright = ImageEnhance.Brightness(img.rotate(float(rng.uniform(-16, 16)))).enhance(
        float(rng.uniform(0.86, 1.15))
    )
    variants.append(bright)
    return variants


def _build_ensemble() -> VotingClassifier:
    lr_clf = Pipeline(
        [
            ("scaler", StandardScaler()),
            (
                "clf",
                LogisticRegression(
                    C=0.25,
                    max_iter=1200,
                    class_weight="balanced",
                    random_state=42,
                ),
            ),
        ]
    )
    mlp_clf = Pipeline(
        [
            ("scaler", StandardScaler()),
            (
                "clf",
                MLPClassifier(
                    hidden_layer_sizes=(192, 96),
                    alpha=3e-2,
                    max_iter=500,
                    early_stopping=True,
                    validation_fraction=0.15,
                    random_state=42,
                ),
            ),
        ]
    )
    return VotingClassifier(
        estimators=[("lr", lr_clf), ("mlp", mlp_clf)],
        voting="soft",
        weights=[0.55, 0.45],
    )


def main() -> None:
    rng = np.random.default_rng(42)
    print("[1/5] Loading DINOv2 + MobileNetV2 ONNX feature extractors...")
    extractor = LeafFeatureExtractor()

    class_files: dict[str, list[Path]] = {}
    for cls in LEAF_CLASSES:
        cls_dir = RAW_DATASET_DIR / cls
        files = sorted(
            [p for p in cls_dir.glob("*") if p.suffix.lower() in (".jpg", ".jpeg", ".png")]
        )
        class_files[cls] = files
        print(f"  - {cls:24s}: {len(files)} real images (studio + outdoor field)")

    non_leaf_dir = RAW_DATASET_DIR / "Non_leaf"
    non_leaf_files = sorted(
        [p for p in non_leaf_dir.glob("*") if p.suffix.lower() in (".jpg", ".jpeg", ".png")]
    )

    train_items: list[tuple[Path, str]] = []
    test_items: list[tuple[Path, str]] = []
    for cls in LEAF_CLASSES:
        # Stratify studio vs field files within each class so both are in train & test!
        files = class_files[cls]
        field_f = [p for p in files if p.name.startswith("field_")]
        other_f = [p for p in files if not p.name.startswith("field_")]
        tr_o, te_o = train_test_split(other_f, test_size=0.25, random_state=42)
        train_items.extend((p, cls) for p in tr_o)
        test_items.extend((p, cls) for p in te_o)
        if len(field_f) >= 4:
            tr_f, te_f = train_test_split(field_f, test_size=0.25, random_state=42)
            train_items.extend((p, cls) for p in tr_f)
            test_items.extend((p, cls) for p in te_f)
        else:
            train_items.extend((p, cls) for p in field_f)

    nl_train, nl_test = train_test_split(non_leaf_files, test_size=0.25, random_state=42)

    if BENCHMARK_30_DIR.exists():
        shutil.rmtree(BENCHMARK_30_DIR)
    BENCHMARK_30_DIR.mkdir(parents=True, exist_ok=True)

    if NON_LEAF_TEST_DIR.exists():
        shutil.rmtree(NON_LEAF_TEST_DIR)
    NON_LEAF_TEST_DIR.mkdir(parents=True, exist_ok=True)

    quotas = [4, 4, 4, 4, 4, 4, 3, 3]
    manifest_entries = []
    photo_counter = 1
    by_cls_test: dict[str, list[Path]] = {c: [] for c in LEAF_CLASSES}
    for p, c in test_items:
        by_cls_test[c].append(p)

    for cls, quota in zip(LEAF_CLASSES, quotas):
        for src in by_cls_test[cls][:quota]:
            dst_name = f"leaf_{photo_counter:02d}_{cls}{src.suffix.lower()}"
            dst_path = BENCHMARK_30_DIR / dst_name
            shutil.copy2(src, dst_path)
            manifest_entries.append(
                {
                    "photo_id": f"P{photo_counter:02d}",
                    "filename": dst_name,
                    "ground_truth_label": cls,
                    "plant_id": LABEL_TO_PLANT[cls],
                    "original_size_bytes": dst_path.stat().st_size,
                }
            )
            photo_counter += 1

    with open(BENCHMARK_30_DIR / "manifest.json", "w", encoding="utf-8") as f:
        json.dump(manifest_entries, f, indent=2)

    for idx, nl_src in enumerate(nl_test[:8], start=1):
        shutil.copy2(nl_src, NON_LEAF_TEST_DIR / f"non_leaf_{idx:02d}{nl_src.suffix.lower()}")

    print("[2/5] Extracting DINOv2 ViT + isolated leaf embeddings...")
    X_train_leaf, y_train_leaf, y_train_plant = [], [], []
    for path, cls in train_items:
        base_img = Image.open(path).convert("RGB")
        p_idx = PLANT_CLASSES.index(LABEL_TO_PLANT[cls])
        for aug_img in _augment_training_image(base_img, rng):
            feat = extractor.extract_all(aug_img)["features"]
            X_train_leaf.append(feat)
            y_train_leaf.append(LEAF_CLASSES.index(cls))
            y_train_plant.append(p_idx)

    X_test_leaf, y_test_leaf, y_test_plant = [], [], []
    for path, cls in test_items:
        img = Image.open(path).convert("RGB")
        feat = extractor.extract_all(img)["features"]
        X_test_leaf.append(feat)
        y_test_leaf.append(LEAF_CLASSES.index(cls))
        y_test_plant.append(PLANT_CLASSES.index(LABEL_TO_PLANT[cls]))

    X_nl_train = []
    for path in nl_train:
        base_img = Image.open(path).convert("RGB")
        X_nl_train.append(extractor.extract_all(base_img)["features"])
        X_nl_train.append(
            extractor.extract_all(base_img.transpose(Image.Transpose.FLIP_LEFT_RIGHT))["features"]
        )

    X_nl_test = [
        extractor.extract_all(Image.open(p).convert("RGB"))["features"] for p in nl_test
    ]

    X_tr = np.asarray(X_train_leaf, dtype=np.float32)
    y_tr = np.asarray(y_train_leaf, dtype=np.int64)
    y_tr_pl = np.asarray(y_train_plant, dtype=np.int64)
    X_te = np.asarray(X_test_leaf, dtype=np.float32)
    y_te = np.asarray(y_test_leaf, dtype=np.int64)
    y_te_pl = np.asarray(y_test_plant, dtype=np.int64)

    print(f"  - Train vectors: {X_tr.shape}, Held-out Test vectors: {X_te.shape}")

    X_tr_leaf_only = X_tr[:, :886]
    X_te_leaf_only = X_te[:, :886]

    print("[3/5] Training 8-class disease classifier, 4-species verifier & OOD detector...")
    disease_clf = _build_ensemble()
    disease_clf.fit(X_tr_leaf_only, y_tr)

    plant_clf = _build_ensemble()
    plant_clf.fit(X_tr_leaf_only, y_tr_pl)

    X_ood_tr = np.vstack([X_tr, np.asarray(X_nl_train, dtype=np.float32)])
    y_ood_tr = np.concatenate(
        [np.ones(len(X_tr), dtype=np.int64), np.zeros(len(X_nl_train), dtype=np.int64)]
    )
    ood_base = Pipeline(
        [
            ("scaler", StandardScaler()),
            ("clf", LogisticRegression(C=0.4, max_iter=1000, class_weight="balanced", random_state=42)),
        ]
    )
    ood_clf = CalibratedClassifierCV(ood_base, cv=3)
    ood_clf.fit(X_ood_tr, y_ood_tr)

    print("[4/5] Evaluating on unseen held-out studio + outdoor field test split...")
    y_pred = disease_clf.predict(X_te_leaf_only)
    test_acc = float(accuracy_score(y_te, y_pred))
    macro_f1 = float(f1_score(y_te, y_pred, average="macro"))
    plant_acc = float(accuracy_score(y_te_pl, plant_clf.predict(X_te_leaf_only)))

    X_ood_te = np.vstack([X_te, np.asarray(X_nl_test, dtype=np.float32)])
    y_ood_te = np.concatenate(
        [np.ones(len(X_te), dtype=np.int64), np.zeros(len(X_nl_test), dtype=np.int64)]
    )
    ood_acc = float(accuracy_score(y_ood_te, ood_clf.predict(X_ood_te)))

    MODELS_DIR.mkdir(parents=True, exist_ok=True)
    joblib.dump(
        {
            "disease_classifier": disease_clf,
            "plant_classifier": plant_clf,
            "ood_classifier": ood_clf,
            "classes": LEAF_CLASSES,
            "plant_classes": PLANT_CLASSES,
            "model_version": MODEL_VERSION,
        },
        CLASSIFIER_PATH,
    )

    report = {
        "model_version": MODEL_VERSION,
        "backbone": [
            "Xenova/dinov2-small (ViT-S/14 masked patch pooling)",
            "onnx-community/mobilenet_v2_1.0_224-plant-disease-identification-ONNX (leaf-isolated)",
            "onnxmodelzoo/mobilenetv2-12",
        ],
        "classes": LEAF_CLASSES,
        "plant_classes": PLANT_CLASSES,
        "train_samples_raw": len(train_items),
        "train_samples_augmented": int(len(X_tr)),
        "test_samples_unseen": int(len(X_te)),
        "non_leaf_samples": len(non_leaf_files),
        "held_out_test_accuracy": round(test_acc, 4),
        "held_out_macro_f1": round(macro_f1, 4),
        "held_out_plant_species_accuracy": round(plant_acc, 4),
        "ood_leaf_vs_nonleaf_accuracy": round(ood_acc, 4),
        "classification_report": classification_report(
            y_te, y_pred, target_names=LEAF_CLASSES, output_dict=True
        ),
        "confusion_matrix": confusion_matrix(y_te, y_pred).tolist(),
    }
    with open(REPORT_PATH, "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)

    print(
        f"[5/5] SUCCESS! Disease Acc: {test_acc:.2%}, Macro-F1: {macro_f1:.2%}, "
        f"Plant Species Acc: {plant_acc:.2%}, OOD Acc: {ood_acc:.2%}"
    )


if __name__ == "__main__":
    main()
