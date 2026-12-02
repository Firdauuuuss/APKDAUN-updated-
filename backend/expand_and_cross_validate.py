"""Downloads additional multi-source real leaf images (cross-dataset Rice Blast &
Rice Healthy so both classes share the same camera/dataset domains, plus additional
PlantVillage & MangoLeafBD samples) to eliminate any single-dataset camera bias!
"""

from __future__ import annotations

import io
import json
from pathlib import Path

import httpx
from PIL import Image

RAW_DIR = Path(__file__).resolve().parent / "dataset" / "raw"
TARGET_TOTAL = 36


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


def fetch_hf_rows(
    client: httpx.Client,
    ds_id: str,
    target_map: dict[str, list[str]],
    max_add: int = 18,
) -> None:
    r_sp = client.get(
        "https://datasets-server.huggingface.co/splits",
        params={"dataset": ds_id},
        timeout=20.0,
    )
    if r_sp.status_code != 200:
        return
    splits = r_sp.json().get("splits", [])
    if not splits:
        return
    cfg = splits[0]["config"]
    r_info = client.get(
        "https://datasets-server.huggingface.co/info",
        params={"dataset": ds_id, "config": cfg},
        timeout=20.0,
    )
    if r_info.status_code != 200:
        return
    feats = r_info.json().get("dataset_info", {}).get("features", {})
    img_col, lbl_col, names = None, None, []
    for k, v in feats.items():
        if isinstance(v, dict):
            if v.get("_type") == "Image" and img_col is None:
                img_col = k
            if "names" in v and isinstance(v["names"], list):
                lbl_col = k
                names = v["names"]
    if not img_col or not lbl_col or not names:
        return

    cls_to_idx: dict[str, int] = {}
    for idx, nm in enumerate(names):
        low = nm.lower().replace("_", " ").replace("-", " ")
        for t_cls, kws in target_map.items():
            if all(kw in low for kw in kws) and t_cls not in cls_to_idx:
                cls_to_idx[t_cls] = idx

    for sp in splits:
        sp_name = sp["split"]
        r_sz = client.get(
            "https://datasets-server.huggingface.co/size",
            params={"dataset": ds_id, "config": sp["config"], "split": sp_name},
            timeout=20.0,
        )
        n_rows = (
            r_sz.json().get("size", {}).get("split", {}).get("num_rows", 1500)
            if r_sz.status_code == 200
            else 1500
        )

        for t_cls, lbl_idx in cls_to_idx.items():
            dest = RAW_DIR / t_cls
            dest.mkdir(parents=True, exist_ok=True)
            cur = len(list(dest.glob("*.jpg")))
            if cur >= TARGET_TOTAL:
                continue
            added = 0
            approx_start = int((lbl_idx / max(len(names), 1)) * n_rows)
            offsets = [
                approx_start + 25,
                approx_start,
                max(0, approx_start - 35),
                min(max(0, n_rows - 30), approx_start + 60),
                0,
            ]
            for off in offsets:
                if added >= max_add or cur >= TARGET_TOTAL:
                    break
                r_rw = client.get(
                    "https://datasets-server.huggingface.co/rows",
                    params={
                        "dataset": ds_id,
                        "config": sp["config"],
                        "split": sp_name,
                        "offset": max(0, min(off, max(0, n_rows - 1))),
                        "length": 30,
                    },
                    timeout=25.0,
                )
                if r_rw.status_code != 200:
                    continue
                for entry in r_rw.json().get("rows", []):
                    if added >= max_add or cur >= TARGET_TOTAL:
                        break
                    row = entry.get("row", {})
                    if row.get(lbl_col) != lbl_idx:
                        continue
                    im_val = row.get(img_col)
                    src = im_val.get("src") if isinstance(im_val, dict) else None
                    if not src:
                        continue
                    ir = client.get(src, follow_redirects=True, timeout=25.0)
                    if ir.status_code == 200 and save_img(
                        ir.content, dest / f"multi_{ds_id.split('/')[-1][:10]}_{cur + 1:03d}.jpg"
                    ):
                        cur += 1
                        added += 1
            print(f"[{ds_id}] {t_cls}: +{added} (total={cur})")


def main() -> None:
    with httpx.Client(headers={"User-Agent": "DaunSehat-MultiSource/1.0"}) as client:
        # Ensure BOTH Rice_Blast and Rice_healthy share BOTH Bangladesh & AgML datasets!
        for ds in [
            "Project-AgML/rice_leaf_disease_classification_bd",
            "Project-AgML/rice_leaf_disease_classification",
            "sharmin3/Rice-Leaf-Disease",
        ]:
            fetch_hf_rows(
                client,
                ds,
                {"Rice_Blast": ["blast"], "Rice_healthy": ["healthy"]},
                max_add=16,
            )

        # Ensure BOTH Mango_Anthracnose and Mango_healthy share multiple Mango datasets!
        for ds in [
            "AfiqN/mango-leaf-disease",
            "AfiqN/mango-leaf-disease-test",
            "Project-AgML/MangoLeafBD_disease_classification",
        ]:
            fetch_hf_rows(
                client,
                ds,
                {"Mango_Anthracnose": ["anthracnose"], "Mango_healthy": ["healthy"]},
                max_add=16,
            )

        # Also add extra Tomato & Pepper samples from GitHub PlantVillage (indices 20..36)
        pv_folders = {
            "Tomato_Late_blight": "raw/color/Tomato___Late_blight",
            "Tomato_healthy": "raw/color/Tomato___healthy",
            "Pepper_Bacterial_spot": "raw/color/Pepper,_bell___Bacterial_spot",
            "Pepper_healthy": "raw/color/Pepper,_bell___healthy",
        }
        for cls_name, gh_folder in pv_folders.items():
            dest = RAW_DIR / cls_name
            cur = len(list(dest.glob("*.jpg")))
            if cur >= TARGET_TOTAL:
                continue
            r = client.get(
                f"https://api.github.com/repos/spMohanty/PlantVillage-Dataset/contents/{gh_folder}",
                timeout=25.0,
            )
            if r.status_code == 200 and isinstance(r.json(), list):
                for item in r.json()[20:45]:
                    if cur >= TARGET_TOTAL:
                        break
                    dl = item.get("download_url")
                    if not dl:
                        continue
                    ir = client.get(dl, follow_redirects=True, timeout=25.0)
                    if ir.status_code == 200 and save_img(
                        ir.content, dest / f"img_{cur + 1:03d}.jpg"
                    ):
                        cur += 1
            print(f"[PlantVillage] {cls_name}: total={cur}")

        counts = {
            d.name: len(list(d.glob("*.jpg")))
            for d in sorted(RAW_DIR.iterdir())
            if d.is_dir()
        }
        print("EXPANDED MULTI-SOURCE COUNTS:", json.dumps(counts, indent=2))


if __name__ == "__main__":
    main()
