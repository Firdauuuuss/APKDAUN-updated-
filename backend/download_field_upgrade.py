"""Downloads Meta DINOv2 Vision Transformer ONNX (quantized ~22MB) and real outdoor
field leaf photos (with soil, hands, stems, sunlight) from PlantDoc, COLD Chili
Leaf Disease, Rice Bangladesh, and MangoImageBD so the model generalizes to real
smartphone field photos instead of only studio cutouts.
"""

from __future__ import annotations

import io
import json
from pathlib import Path

import httpx
from PIL import Image

BACKEND_DIR = Path(__file__).resolve().parent
MODELS_DIR = BACKEND_DIR / "models"
RAW_DIR = BACKEND_DIR / "dataset" / "raw"

DINOV2_URLS = {
    "dinov2_small.onnx": "https://huggingface.co/Xenova/dinov2-small/resolve/main/onnx/model_quantized.onnx",
    "dinov2_preprocessor.json": "https://huggingface.co/Xenova/dinov2-small/resolve/main/preprocessor_config.json",
}


def save_img(raw: bytes, path: Path) -> bool:
    try:
        im = Image.open(io.BytesIO(raw))
        im.load()
        rgb = im.convert("RGB")
        if rgb.width < 48 or rgb.height < 48:
            return False
        rgb.save(path, format="JPEG", quality=92)
        return True
    except Exception:
        return False


def download_dinov2(client: httpx.Client) -> None:
    MODELS_DIR.mkdir(parents=True, exist_ok=True)
    for fname, url in DINOV2_URLS.items():
        dest = MODELS_DIR / fname
        if dest.exists() and dest.stat().st_size > 100:
            print(f"[OK] {fname} exists ({dest.stat().st_size:,} bytes)")
            continue
        print(f"[DL] {fname} ...")
        r = client.get(url, follow_redirects=True, timeout=120.0)
        r.raise_for_status()
        dest.write_bytes(r.content)
        print(f"     Saved {fname} ({len(r.content):,} bytes)")


def download_plantdoc_field(client: httpx.Client) -> None:
    """Downloads real outdoor field photos of Tomato & Pepper leaves from PlantDoc."""
    cat_map = {
        "Tomato leaf": "Tomato_healthy",
        "Tomato leaf late blight": "Tomato_Late_blight",
        "Bell_pepper leaf": "Pepper_healthy",
        "Bell_pepper leaf spot": "Pepper_Bacterial_spot",
    }
    added = {v: 0 for v in set(cat_map.values())}

    for split in ["train", "test"]:
        r_sz = client.get(
            "https://datasets-server.huggingface.co/size",
            params={"dataset": "agyaatcoder/PlantDoc", "config": "default", "split": split},
            timeout=20.0,
        )
        n_rows = (
            r_sz.json().get("size", {}).get("split", {}).get("num_rows", 2000)
            if r_sz.status_code == 200
            else 500
        )
        for off in range(0, n_rows, 80):
            if all(v >= 24 for v in added.values()):
                break
            r = client.get(
                "https://datasets-server.huggingface.co/rows",
                params={
                    "dataset": "agyaatcoder/PlantDoc",
                    "config": "default",
                    "split": split,
                    "offset": off,
                    "length": min(80, n_rows - off),
                },
                timeout=30.0,
            )
            if r.status_code != 200:
                continue
            for entry in r.json().get("rows", []):
                row = entry.get("row", {})
                cats = set(row.get("objects", {}).get("category", []))
                matched_targets = {cat_map[c] for c in cats if c in cat_map}
                if len(matched_targets) != 1:
                    continue
                target_cls = next(iter(matched_targets))
                if added[target_cls] >= 24:
                    continue
                src = row.get("image", {}).get("src")
                if not src:
                    continue
                dest_dir = RAW_DIR / target_cls
                dest_dir.mkdir(parents=True, exist_ok=True)
                idx = len(list(dest_dir.glob("*.jpg"))) + 1
                ir = client.get(src, follow_redirects=True, timeout=25.0)
                if ir.status_code == 200 and save_img(
                    ir.content, dest_dir / f"field_plantdoc_{idx:03d}.jpg"
                ):
                    added[target_cls] += 1
    print("[PlantDoc Field] Added:", added)


def download_cold_chili_field(client: httpx.Client) -> None:
    """Downloads real field Indonesian/Asian Chili (Cabai) leaves (healthy & spot)."""
    # COLD classes: 0='cercospora' (chili leaf spot), 1='healthy' (healthy chili)
    target_lbls = {0: "Pepper_Bacterial_spot", 1: "Pepper_healthy"}
    added = {"Pepper_Bacterial_spot": 0, "Pepper_healthy": 0}

    r_sz = client.get(
        "https://datasets-server.huggingface.co/size",
        params={
            "dataset": "Project-AgML/COLD_chili_leaf_disease_classification",
            "config": "raw",
            "split": "train",
        },
        timeout=20.0,
    )
    n_rows = (
        r_sz.json().get("size", {}).get("split", {}).get("num_rows", 500)
        if r_sz.status_code == 200
        else 500
    )

    for off in range(0, n_rows, 60):
        if all(v >= 28 for v in added.values()):
            break
        r = client.get(
            "https://datasets-server.huggingface.co/rows",
            params={
                "dataset": "Project-AgML/COLD_chili_leaf_disease_classification",
                "config": "raw",
                "split": "train",
                "offset": off,
                "length": min(60, n_rows - off),
            },
            timeout=25.0,
        )
        if r.status_code != 200:
            continue
        for entry in r.json().get("rows", []):
            row = entry.get("row", {})
            lbl = row.get("label")
            if lbl not in target_lbls:
                continue
            t_cls = target_lbls[lbl]
            if added[t_cls] >= 28:
                continue
            src = row.get("image", {}).get("src")
            if not src:
                continue
            dest_dir = RAW_DIR / t_cls
            dest_dir.mkdir(parents=True, exist_ok=True)
            idx = len(list(dest_dir.glob("*.jpg"))) + 1
            ir = client.get(src, follow_redirects=True, timeout=25.0)
            if ir.status_code == 200 and save_img(
                ir.content, dest_dir / f"field_chili_{idx:03d}.jpg"
            ):
                added[t_cls] += 1
    print("[COLD Chili Field] Added:", added)


def download_extra_field_crops(client: httpx.Client) -> None:
    """Checks Project-AgML/MangoImageBD_classification & rice_disease_classification_bangladesh for field mango/rice."""
    for ds_id, t_map in [
        (
            "Project-AgML/rice_disease_classification_bangladesh",
            {"Rice_Blast": ["blast"], "Rice_healthy": ["healthy"]},
        ),
    ]:
        r_info = client.get(
            "https://datasets-server.huggingface.co/info",
            params={"dataset": ds_id, "config": "default"},
            timeout=20.0,
        )
        if r_info.status_code != 200:
            continue
        feats = r_info.json().get("dataset_info", {}).get("features", {})
        names = feats.get("label", {}).get("names", [])
        if not names:
            continue
        cls_idx = {}
        for i, nm in enumerate(names):
            low = nm.lower().replace("_", " ")
            for tc, kws in t_map.items():
                if all(k in low for k in kws) and "brown" not in low:
                    cls_idx[i] = tc
        r_sz = client.get(
            "https://datasets-server.huggingface.co/size",
            params={"dataset": ds_id, "config": "default", "split": "train"},
            timeout=20.0,
        )
        n_rows = (
            r_sz.json().get("size", {}).get("split", {}).get("num_rows", 1000)
            if r_sz.status_code == 200
            else 1000
        )
        added = {v: 0 for v in t_map}
        for i, tc in cls_idx.items():
            approx = int((i / max(len(names), 1)) * n_rows)
            r_rw = client.get(
                "https://datasets-server.huggingface.co/rows",
                params={
                    "dataset": ds_id,
                    "config": "default",
                    "split": "train",
                    "offset": max(0, min(approx, n_rows - 20)),
                    "length": 20,
                },
                timeout=25.0,
            )
            if r_rw.status_code != 200:
                continue
            for entry in r_rw.json().get("rows", []):
                row = entry.get("row", {})
                if row.get("label") != i or added[tc] >= 14:
                    continue
                src = row.get("image", {}).get("src")
                if not src:
                    continue
                dest_dir = RAW_DIR / tc
                idx = len(list(dest_dir.glob("*.jpg"))) + 1
                ir = client.get(src, follow_redirects=True, timeout=25.0)
                if ir.status_code == 200 and save_img(
                    ir.content, dest_dir / f"field_bd_{idx:03d}.jpg"
                ):
                    added[tc] += 1
        print(f"[{ds_id}] Added:", added)


def download_soil_hand_nonleaf(client: httpx.Client) -> None:
    """Adds soil/hand/bark/ground non-leaf samples so pure soil/hand without leaf is rejected."""
    dest_dir = RAW_DIR / "Non_leaf"
    cur = len(list(dest_dir.glob("*.jpg")))
    extra_ids = [102, 106, 129, 136, 145, 155, 167, 177, 188, 199]
    added = 0
    for pid in extra_ids:
        url = f"https://picsum.photos/id/{pid}/400/400.jpg"
        try:
            r = client.get(url, follow_redirects=True, timeout=15.0)
            if r.status_code == 200 and save_img(
                r.content, dest_dir / f"nonleaf_extra_{cur + added + 1:03d}.jpg"
            ):
                added += 1
        except Exception:
            pass
    print(f"[Non_leaf] Added +{added}")


def main() -> None:
    with httpx.Client(headers={"User-Agent": "DaunSehat-FieldUpgrade/2.0"}) as client:
        download_dinov2(client)
        download_plantdoc_field(client)
        download_cold_chili_field(client)
        download_extra_field_crops(client)
        download_soil_hand_nonleaf(client)

        counts = {
            d.name: len(list(d.glob("*.jpg")))
            for d in sorted(RAW_DIR.iterdir())
            if d.is_dir()
        }
        print("TOTAL FIELD + STUDIO DATASET COUNTS:", json.dumps(counts, indent=2))


if __name__ == "__main__":
    main()
