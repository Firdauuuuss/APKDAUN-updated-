"""Downloads real pretrained MobileNetV2 ONNX models and real agricultural leaf
disease photographs (PlantVillage Tomato & Pepper, Rice Leaf Disease, Mango LeafBD,
plus real non-leaf OOD photographs) from Hugging Face & GitHub.
"""

from __future__ import annotations

import io
import json
from pathlib import Path
from typing import Any

import httpx
from PIL import Image

BACKEND_DIR = Path(__file__).resolve().parent
MODELS_DIR = BACKEND_DIR / "models"
RAW_DATASET_DIR = BACKEND_DIR / "dataset" / "raw"

TARGET_PER_CLASS = 20

MODEL_URLS = {
    "plant_mobilenetv2.onnx": "https://huggingface.co/onnx-community/mobilenet_v2_1.0_224-plant-disease-identification-ONNX/resolve/main/onnx/model.onnx",
    "plant_config.json": "https://huggingface.co/onnx-community/mobilenet_v2_1.0_224-plant-disease-identification-ONNX/resolve/main/config.json",
    "plant_preprocessor.json": "https://huggingface.co/onnx-community/mobilenet_v2_1.0_224-plant-disease-identification-ONNX/resolve/main/preprocessor_config.json",
    "imagenet_mobilenetv2.onnx": "https://huggingface.co/onnxmodelzoo/mobilenetv2-12/resolve/main/mobilenetv2-12.onnx",
}


def download_models(client: httpx.Client) -> None:
    MODELS_DIR.mkdir(parents=True, exist_ok=True)
    for filename, url in MODEL_URLS.items():
        dest = MODELS_DIR / filename
        if dest.exists() and dest.stat().st_size > 100:
            print(f"[OK] Model file already exists: {filename} ({dest.stat().st_size:,} bytes)")
            continue
        print(f"[DL] Downloading {filename} from {url} ...")
        resp = client.get(url, follow_redirects=True, timeout=120.0)
        resp.raise_for_status()
        dest.write_bytes(resp.content)
        print(f"     Saved {filename} ({len(resp.content):,} bytes)")


def _save_valid_image(raw_bytes: bytes, dest_path: Path) -> bool:
    try:
        img = Image.open(io.BytesIO(raw_bytes))
        img.load()
        rgb = img.convert("RGB")
        if rgb.width < 48 or rgb.height < 48:
            return False
        rgb.save(dest_path, format="JPEG", quality=92)
        return True
    except Exception:
        return False


def download_github_folder_images(
    client: httpx.Client,
    repo: str,
    folder_path: str,
    dest_dir: Path,
    target_count: int = TARGET_PER_CLASS,
) -> int:
    dest_dir.mkdir(parents=True, exist_ok=True)
    existing = list(dest_dir.glob("*.jpg"))
    if len(existing) >= target_count:
        return len(existing)

    api_url = f"https://api.github.com/repos/{repo}/contents/{folder_path}"
    resp = client.get(api_url, follow_redirects=True, timeout=30.0)
    if resp.status_code != 200:
        print(f"[WARN] GitHub folder {repo}/{folder_path} returned {resp.status_code}")
        return len(existing)

    items = resp.json()
    if not isinstance(items, list):
        return len(existing)

    saved = len(existing)
    for item in items:
        if saved >= target_count:
            break
        name = item.get("name", "").lower()
        dl_url = item.get("download_url")
        if not dl_url or not name.endswith((".jpg", ".jpeg", ".png")):
            continue
        out_path = dest_dir / f"img_{saved + 1:03d}.jpg"
        try:
            r = client.get(dl_url, follow_redirects=True, timeout=30.0)
            if r.status_code == 200 and _save_valid_image(r.content, out_path):
                saved += 1
        except Exception:
            continue
    return saved


def download_hf_dataset_by_class(
    client: httpx.Client,
    dataset_candidates: list[str],
    class_matcher: dict[str, list[str]],
    target_count: int = TARGET_PER_CLASS,
) -> dict[str, int]:
    """Downloads real images per class from Hugging Face Datasets Server REST API."""
    counts = {
        ds_cls: len(list((RAW_DATASET_DIR / ds_cls).glob("*.jpg")))
        for ds_cls in class_matcher
    }
    if all(c >= target_count for c in counts.values()):
        return counts

    for dataset_id in dataset_candidates:
        if all(c >= target_count for c in counts.values()):
            break
        try:
            sp_resp = client.get(
                "https://datasets-server.huggingface.co/splits",
                params={"dataset": dataset_id},
                timeout=25.0,
            )
            if sp_resp.status_code != 200:
                continue
            splits = sp_resp.json().get("splits", [])
            if not splits:
                continue

            config = splits[0]["config"]
            info_resp = client.get(
                "https://datasets-server.huggingface.co/info",
                params={"dataset": dataset_id, "config": config},
                timeout=25.0,
            )
            label_names: list[str] = []
            label_col = "label"
            img_col = "image"
            if info_resp.status_code == 200:
                features: dict[str, Any] = (
                    info_resp.json().get("dataset_info", {}).get("features", {})
                )
                for col_name, col_meta in features.items():
                    if isinstance(col_meta, dict):
                        if col_meta.get("_type") == "Image":
                            img_col = col_name
                        if "names" in col_meta and isinstance(col_meta["names"], list):
                            label_col = col_name
                            label_names = col_meta["names"]

            if not label_names:
                continue

            print(f"[HF] Inspecting {dataset_id} ({len(label_names)} classes): {label_names}")

            # Map dataset label index -> DaunSehat target class
            idx_to_target: dict[int, str] = {}
            for idx, raw_lbl in enumerate(label_names):
                low = raw_lbl.lower().replace("_", " ").replace("-", " ")
                for target_cls, keywords in class_matcher.items():
                    if all(kw in low for kw in keywords):
                        idx_to_target[idx] = target_cls

            if not idx_to_target:
                continue

            for sp in splits:
                split_name = sp["split"]
                # Probe multiple offsets across the dataset because imagefolder splits are often sorted by class!
                first_resp = client.get(
                    "https://datasets-server.huggingface.co/size",
                    params={"dataset": dataset_id, "config": sp["config"], "split": split_name},
                    timeout=20.0,
                )
                num_rows = 2000
                if first_resp.status_code == 200:
                    num_rows = (
                        first_resp.json()
                        .get("size", {})
                        .get("split", {})
                        .get("num_rows", 2000)
                    )

                step = max(50, num_rows // max(len(label_names) * 2, 4))
                offsets = list(range(0, num_rows, step))
                for offset in offsets:
                    if all(c >= target_count for c in counts.values()):
                        break
                    rows_resp = client.get(
                        "https://datasets-server.huggingface.co/rows",
                        params={
                            "dataset": dataset_id,
                            "config": sp["config"],
                            "split": split_name,
                            "offset": offset,
                            "length": min(80, max(1, num_rows - offset)),
                        },
                        timeout=30.0,
                    )
                    if rows_resp.status_code != 200:
                        continue
                    for r_entry in rows_resp.json().get("rows", []):
                        row = r_entry.get("row", {})
                        lbl_val = row.get(label_col)
                        if not isinstance(lbl_val, int) or lbl_val not in idx_to_target:
                            continue
                        target_cls = idx_to_target[lbl_val]
                        if counts[target_cls] >= target_count:
                            continue
                        img_obj = row.get(img_col)
                        src_url = img_obj.get("src") if isinstance(img_obj, dict) else None
                        if not src_url:
                            continue
                        dest_dir = RAW_DATASET_DIR / target_cls
                        dest_dir.mkdir(parents=True, exist_ok=True)
                        out_path = dest_dir / f"img_{counts[target_cls] + 1:03d}.jpg"
                        img_r = client.get(src_url, follow_redirects=True, timeout=25.0)
                        if img_r.status_code == 200 and _save_valid_image(img_r.content, out_path):
                            counts[target_cls] += 1
        except Exception as exc:
            print(f"[WARN] HF dataset {dataset_id} error: {exc}")
            continue
    return counts


def search_hf_datasets(client: httpx.Client, query: str) -> list[str]:
    try:
        r = client.get(
            "https://huggingface.co/api/datasets",
            params={"search": query, "limit": 15},
            timeout=20.0,
        )
        if r.status_code == 200:
            return [item["id"] for item in r.json() if "id" in item]
    except Exception:
        pass
    return []


def download_non_leaf_images(client: httpx.Client, target_count: int = 28) -> int:
    """Downloads real non-leaf everyday object photos (cars, cats, dogs, buildings,
    furniture, laptops, food, streets) for training/testing E-02 OOD rejection.
    """
    dest_dir = RAW_DATASET_DIR / "Non_leaf"
    dest_dir.mkdir(parents=True, exist_ok=True)
    saved = len(list(dest_dir.glob("*.jpg")))
    if saved >= target_count:
        return saved

    # Use CIFAR-10 / Food-101 / ImageNet / Picsum real non-botanical photographs
    curated_urls = [
        "https://huggingface.co/datasets/huggingface/documentation-images/resolve/main/cats.png",
        "https://huggingface.co/datasets/huggingface/documentation-images/resolve/main/coco_sample.png",
        "https://raw.githubusercontent.com/pytorch/hub/master/images/dog.jpg",
        "https://raw.githubusercontent.com/onnx/models/main/validated/vision/classification/mobilenet/dependencies/kitten.jpg",
    ]
    for url in curated_urls:
        if saved >= target_count:
            break
        try:
            r = client.get(url, follow_redirects=True, timeout=20.0)
            if r.status_code == 200 and _save_valid_image(
                r.content, dest_dir / f"nonleaf_{saved + 1:03d}.jpg"
            ):
                saved += 1
        except Exception:
            pass

    # Pull diverse real everyday object/scene photos from HuggingFace beans/cifar/food/cats_vs_dogs or picsum IDs (non-nature urban/object IDs)
    urban_object_picsum_ids = [
        1, 2, 3, 7, 9, 20, 21, 24, 26, 30, 36, 39, 42, 48, 60,
        96, 111, 119, 133, 160, 175, 180, 201, 211, 225, 250, 274, 319, 366, 367,
    ]
    for pid in urban_object_picsum_ids:
        if saved >= target_count:
            break
        url = f"https://picsum.photos/id/{pid}/400/400.jpg"
        try:
            r = client.get(url, follow_redirects=True, timeout=20.0)
            if r.status_code == 200 and _save_valid_image(
                r.content, dest_dir / f"nonleaf_{saved + 1:03d}.jpg"
            ):
                saved += 1
        except Exception:
            continue

    return saved


def main() -> None:
    headers = {"User-Agent": "DaunSehat-Research-Downloader/1.0"}
    with httpx.Client(headers=headers) as client:
        print("=== Step 1: Downloading Pretrained MobileNetV2 ONNX Models ===")
        download_models(client)

        print("\n=== Step 2: Downloading Tomato & Pepper Real Leaf Photos (PlantVillage) ===")
        pv_folders = {
            "Tomato_Late_blight": "raw/color/Tomato___Late_blight",
            "Tomato_healthy": "raw/color/Tomato___healthy",
            "Pepper_Bacterial_spot": "raw/color/Pepper,_bell___Bacterial_spot",
            "Pepper_healthy": "raw/color/Pepper,_bell___healthy",
        }
        for cls_name, gh_folder in pv_folders.items():
            n = download_github_folder_images(
                client,
                repo="spMohanty/PlantVillage-Dataset",
                folder_path=gh_folder,
                dest_dir=RAW_DATASET_DIR / cls_name,
                target_count=TARGET_PER_CLASS,
            )
            print(f"  - {cls_name}: {n} images")

        # Fallback via HF if any PlantVillage class < TARGET_PER_CLASS
        pv_hf_candidates = [
            "BrandonFors/Plant-Diseases-PlantVillage-Dataset",
            "GVJahnavi/PlantVillage_dataset",
        ] + search_hf_datasets(client, "PlantVillage")
        pv_counts = download_hf_dataset_by_class(
            client,
            pv_hf_candidates,
            {
                "Tomato_Late_blight": ["tomato", "late", "blight"],
                "Tomato_healthy": ["tomato", "healthy"],
                "Pepper_Bacterial_spot": ["pepper", "bacterial", "spot"],
                "Pepper_healthy": ["pepper", "healthy"],
            },
            target_count=TARGET_PER_CLASS,
        )
        print("  PlantVillage totals:", pv_counts)

        print("\n=== Step 3: Downloading Rice Leaf Photos (Blast & Healthy) ===")
        rice_candidates = [
            "LeafNet75/Rice-Disease-Classification-Dataset",
            "Project-AgML/rice_leaf_disease_classification_2",
            "Subhajit01/Rice_Leaf_Disease",
            "cvmil/rice-leaf-disease-dataset",
        ] + search_hf_datasets(client, "rice leaf disease")
        rice_counts = download_hf_dataset_by_class(
            client,
            rice_candidates,
            {
                "Rice_Blast": ["blast"],
                "Rice_healthy": ["healthy"],
            },
            target_count=TARGET_PER_CLASS,
        )
        print("  Rice totals:", rice_counts)

        print("\n=== Step 4: Downloading Mango Leaf Photos (Anthracnose & Healthy) ===")
        mango_candidates = [
            "AfiqN/mango-leaf-disease",
            "AfiqN/mango-leaf-disease-test",
        ] + search_hf_datasets(client, "mango leaf")
        mango_counts = download_hf_dataset_by_class(
            client,
            mango_candidates,
            {
                "Mango_Anthracnose": ["anthracnose"],
                "Mango_healthy": ["healthy"],
            },
            target_count=TARGET_PER_CLASS,
        )
        # Also try GitHub mango repos if needed
        if mango_counts["Mango_Anthracnose"] < TARGET_PER_CLASS:
            for repo, folder in [
                ("gbiamgaurav/mango-leaf-disease", "dataset/Anthracnose"),
                ("gbiamgaurav/mango-leaf-disease", "Anthracnose"),
            ]:
                mango_counts["Mango_Anthracnose"] = download_github_folder_images(
                    client,
                    repo,
                    folder,
                    RAW_DATASET_DIR / "Mango_Anthracnose",
                    TARGET_PER_CLASS,
                )
        if mango_counts["Mango_healthy"] < TARGET_PER_CLASS:
            for repo, folder in [
                ("gbiamgaurav/mango-leaf-disease", "dataset/Healthy"),
                ("gbiamgaurav/mango-leaf-disease", "Healthy"),
            ]:
                mango_counts["Mango_healthy"] = download_github_folder_images(
                    client,
                    repo,
                    folder,
                    RAW_DATASET_DIR / "Mango_healthy",
                    TARGET_PER_CLASS,
                )
        print("  Mango totals:", mango_counts)

        print("\n=== Step 5: Downloading Real Non-Leaf OOD Images (E-02) ===")
        nl_count = download_non_leaf_images(client, target_count=28)
        print(f"  Non_leaf total: {nl_count}")

        summary = {
            cls: len(list((RAW_DATASET_DIR / cls).glob("*.jpg")))
            for cls in [
                "Tomato_Late_blight",
                "Tomato_healthy",
                "Pepper_Bacterial_spot",
                "Pepper_healthy",
                "Rice_Blast",
                "Rice_healthy",
                "Mango_Anthracnose",
                "Mango_healthy",
                "Non_leaf",
            ]
        }
        print("\n=== Final Dataset Summary ===")
        print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
