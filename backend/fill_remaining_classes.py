"""Fetches the remaining 3 leaf classes (Rice_healthy, Mango_Anthracnose, Mango_healthy)
from Hugging Face Datasets Server (`Project-AgML/rice_leaf_disease_classification`,
`Project-AgML/rice_leaf_disease_classification_bd`, `AfiqN/mango-leaf-disease`,
`Project-AgML/MangoLeafBD_disease_classification`).
"""

from __future__ import annotations

import io
import json
from pathlib import Path

import httpx
from PIL import Image

RAW_DIR = Path(__file__).resolve().parent / "dataset" / "raw"
TARGET = 20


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


def pull_from_hf(
    client: httpx.Client,
    dataset_ids: list[str],
    target_map: dict[str, list[str]],
) -> None:
    for ds_id in dataset_ids:
        needed = {
            cls: TARGET - len(list((RAW_DIR / cls).glob("*.jpg")))
            for cls in target_map
        }
        if all(v <= 0 for v in needed.values()):
            return

        r_sp = client.get(
            "https://datasets-server.huggingface.co/splits",
            params={"dataset": ds_id},
            timeout=20.0,
        )
        if r_sp.status_code != 200:
            continue
        splits = r_sp.json().get("splits", [])
        if not splits:
            continue

        cfg = splits[0]["config"]
        r_info = client.get(
            "https://datasets-server.huggingface.co/info",
            params={"dataset": ds_id, "config": cfg},
            timeout=20.0,
        )
        if r_info.status_code != 200:
            continue

        feats = r_info.json().get("dataset_info", {}).get("features", {})
        img_col, lbl_col, names = None, None, []
        for k, v in feats.items():
            if isinstance(v, dict):
                if v.get("_type") == "Image" or (
                    isinstance(v.get("src"), str) or "image" in k.lower()
                ):
                    if img_col is None:
                        img_col = k
                if "names" in v and isinstance(v["names"], list):
                    lbl_col = k
                    names = v["names"]

        if not img_col or not lbl_col or not names:
            print(f"[SKIP] {ds_id}: cols={list(feats.keys())}")
            continue

        # Map target class -> label integer index
        cls_to_idx: dict[str, int] = {}
        for idx, nm in enumerate(names):
            low = nm.lower().replace("_", " ").replace("-", " ")
            for t_cls, kws in target_map.items():
                if all(kw in low for kw in kws) and t_cls not in cls_to_idx:
                    cls_to_idx[t_cls] = idx

        print(f"[TRY] {ds_id} (cfg={cfg}, img={img_col}, lbl={lbl_col}): {cls_to_idx}")
        if not cls_to_idx:
            continue

        for sp in splits:
            sp_name = sp["split"]
            for t_cls, lbl_idx in cls_to_idx.items():
                dest = RAW_DIR / t_cls
                dest.mkdir(parents=True, exist_ok=True)
                cur = len(list(dest.glob("*.jpg")))
                if cur >= TARGET:
                    continue

                # Use /filter endpoint to jump straight to rows with label == lbl_idx!
                r_flt = client.get(
                    "https://datasets-server.huggingface.co/filter",
                    params={
                        "dataset": ds_id,
                        "config": sp["config"],
                        "split": sp_name,
                        "where": f'"{lbl_col}"={lbl_idx}',
                        "offset": 0,
                        "length": 30,
                    },
                    timeout=30.0,
                )
                rows = []
                if r_flt.status_code == 200:
                    rows = r_flt.json().get("rows", [])
                else:
                    print(f"  /filter status {r_flt.status_code} on {ds_id}: {r_flt.text[:140]}")
                    # Fallback: binary/step scan with length=25
                    r_sz = client.get(
                        "https://datasets-server.huggingface.co/size",
                        params={"dataset": ds_id, "config": sp["config"], "split": sp_name},
                        timeout=20.0,
                    )
                    n_rows = (
                        r_sz.json().get("size", {}).get("split", {}).get("num_rows", 1600)
                        if r_sz.status_code == 200
                        else 1600
                    )
                    approx_start = int((lbl_idx / max(len(names), 1)) * n_rows)
                    for cand_off in [
                        approx_start,
                        max(0, approx_start - 40),
                        min(max(0, n_rows - 25), approx_start + 40),
                        0,
                    ]:
                        r_rw = client.get(
                            "https://datasets-server.huggingface.co/rows",
                            params={
                                "dataset": ds_id,
                                "config": sp["config"],
                                "split": sp_name,
                                "offset": cand_off,
                                "length": 25,
                            },
                            timeout=25.0,
                        )
                        if r_rw.status_code == 200:
                            rows.extend(r_rw.json().get("rows", []))

                for entry in rows:
                    if cur >= TARGET:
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
                        ir.content, dest / f"img_{cur + 1:03d}.jpg"
                    ):
                        cur += 1
                print(f"  -> {t_cls}: now {cur}/{TARGET}")


def main() -> None:
    with httpx.Client(headers={"User-Agent": "DaunSehat-Downloader/1.0"}) as client:
        pull_from_hf(
            client,
            [
                "Project-AgML/rice_leaf_disease_classification_bd",
                "Project-AgML/rice_leaf_disease_classification",
                "sharmin3/Rice-Leaf-Disease",
                "amdmqd/rice_leaf_disease_dataset",
            ],
            {"Rice_healthy": ["healthy"]},
        )
        pull_from_hf(
            client,
            [
                "Project-AgML/MangoLeafBD_disease_classification",
                "Project-AgML/mango_leaf_disease_classification",
                "AfiqN/mango-leaf-disease",
                "AfiqN/mango-leaf-disease-test",
                "kishan7022/MangoLeafBD_disease_classification",
            ],
            {
                "Mango_Anthracnose": ["anthracnose"],
                "Mango_healthy": ["healthy"],
            },
        )

        counts = {
            d.name: len(list(d.glob("*.jpg")))
            for d in sorted(RAW_DIR.iterdir())
            if d.is_dir()
        }
        print("FINAL COUNTS:", json.dumps(counts, indent=2))


if __name__ == "__main__":
    main()
