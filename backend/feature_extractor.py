"""v2.0 Field-Robust Feature Extractor for DaunSehat:
Combines Meta DINOv2 Vision Transformer (with foreground-leaf-masked patch token
pooling) + MobileNetV2 ONNX + Automatic Leaf ROI Segmentation & Soil/Skin Removal
so real outdoor smartphone photos (with soil, mulch, hands, stems) are diagnosed
accurately without mistaking brown soil/fingers for necrotic leaf blight.
"""

from __future__ import annotations

import io
import json
from pathlib import Path
from typing import Any

import numpy as np
import onnxruntime as ort
from PIL import Image
from scipy import ndimage

MODELS_DIR = Path(__file__).resolve().parent / "models"

DINOV2_ONNX_PATH = MODELS_DIR / "dinov2_small.onnx"
PLANT_ONNX_PATH = MODELS_DIR / "plant_mobilenetv2.onnx"
PLANT_CONFIG_PATH = MODELS_DIR / "plant_config.json"
PLANT_PREPROC_PATH = MODELS_DIR / "plant_preprocessor.json"
IMAGENET_ONNX_PATH = MODELS_DIR / "imagenet_mobilenetv2.onnx"


def _softmax(logits: np.ndarray) -> np.ndarray:
    shifted = logits - np.max(logits, axis=-1, keepdims=True)
    exp = np.exp(shifted)
    return exp / np.sum(exp, axis=-1, keepdims=True)


class LeafFeatureExtractor:
    """Extracts field-robust botanical representations using:
    1. Automatic Green-Leaf ROI Detection & Zoom (ignores surrounding soil & fingers)
    2. DINOv2 ViT-S/14 CLS + Leaf-Masked Spatial Patch Token Pooling (768-dim)
    3. Leaf-Isolated Studio-Neutralized MobileNetV2 PlantVillage CNN features
    4. Strictly Interior Leaf Lamina Lesion & Chlorophyll Descriptors
    """

    def __init__(
        self,
        dinov2_onnx_path: Path = DINOV2_ONNX_PATH,
        plant_onnx_path: Path = PLANT_ONNX_PATH,
        plant_config_path: Path = PLANT_CONFIG_PATH,
        plant_preproc_path: Path = PLANT_PREPROC_PATH,
        imagenet_onnx_path: Path = IMAGENET_ONNX_PATH,
    ) -> None:
        sess_opts = ort.SessionOptions()
        sess_opts.intra_op_num_threads = 2
        sess_opts.inter_op_num_threads = 1

        self.dinov2_session = ort.InferenceSession(
            str(dinov2_onnx_path),
            sess_options=sess_opts,
            providers=["CPUExecutionProvider"],
        )
        self.dinov2_input_name = self.dinov2_session.get_inputs()[0].name

        self.plant_session = ort.InferenceSession(
            str(plant_onnx_path),
            sess_options=sess_opts,
            providers=["CPUExecutionProvider"],
        )
        self.plant_input_name = self.plant_session.get_inputs()[0].name

        with open(plant_config_path, "r", encoding="utf-8") as f:
            self.plant_config: dict[str, Any] = json.load(f)
        self.id2label: dict[int, str] = {
            int(k): v for k, v in self.plant_config.get("id2label", {}).items()
        }

        if plant_preproc_path.exists():
            with open(plant_preproc_path, "r", encoding="utf-8") as f:
                preproc = json.load(f)
        else:
            preproc = {}

        self.plant_mean = np.array(
            preproc.get("image_mean", [0.5, 0.5, 0.5]), dtype=np.float32
        )
        self.plant_std = np.array(
            preproc.get("image_std", [0.5, 0.5, 0.5]), dtype=np.float32
        )

        self.imagenet_session = ort.InferenceSession(
            str(imagenet_onnx_path),
            sess_options=sess_opts,
            providers=["CPUExecutionProvider"],
        )
        self.imagenet_input_name = self.imagenet_session.get_inputs()[0].name
        self.imagenet_mean = np.array([0.485, 0.456, 0.406], dtype=np.float32)
        self.imagenet_std = np.array([0.229, 0.224, 0.225], dtype=np.float32)

    @staticmethod
    def load_rgb_image(image_bytes: bytes) -> Image.Image:
        img = Image.open(io.BytesIO(image_bytes))
        img.load()
        return img.convert("RGB")

    @staticmethod
    def _compute_leaf_and_skin_masks(rgb_01: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
        """Separates true green/chlorotic leaf tissue from soil, bark, and human skin/fingers.
        Returns (green_mask, closed_leaf_hull, skin_or_soil_bg_mask).
        """
        r, g, b = rgb_01[:, :, 0], rgb_01[:, :, 1], rgb_01[:, :, 2]
        exg = 2.0 * g - r - b

        # Human skin / fingers & warm brown soil have R > G and ExG <= 0.02
        skin_mask = (
            (r > 0.30)
            & (g > 0.18)
            & (r > g * 1.08)
            & (r > b * 1.12)
            & (exg < 0.02)
        )
        soil_mask = (exg < 0.01) & (r >= g * 0.98) & (g < 0.55) & ((r - b) > 0.03)

        # Botanical chlorophyll mask (green & yellow-green leaf tissue)
        green_mask = ((exg > 0.045) | ((g > r * 1.03) & (g > b * 1.10))) & (g > 0.11) & (~skin_mask)

        # Keep major connected leaf components so stray background grass specks don't pull bbox
        labeled, num_comp = ndimage.label(green_mask)
        if num_comp > 0:
            sizes = ndimage.sum(green_mask, labeled, range(1, num_comp + 1))
            max_sz = float(np.max(sizes))
            if max_sz >= 35:
                keep = np.isin(labeled, np.where(sizes >= max(25.0, max_sz * 0.12))[0] + 1)
                green_mask = keep

        # Close internal necrotic/lesion holes INSIDE the leaf blade while blocking exterior soil/skin
        closed = ndimage.binary_closing(green_mask, structure=np.ones((9, 9)))
        leaf_hull = ndimage.binary_fill_holes(closed)
        # Dilate slightly (3px) for marginal lesions, but subtract obvious skin
        leaf_hull = ndimage.binary_dilation(leaf_hull, iterations=2) & (~skin_mask)

        return green_mask, leaf_hull, (skin_mask | soil_mask)

    @classmethod
    def extract_leaf_focus_and_isolated(cls, img: Image.Image) -> tuple[Image.Image, Image.Image, np.ndarray, float]:
        """1) Finds tight bounding box around main green leaf in field photos (zooming past
              background soil & fingers).
           2) Produces both the natural leaf-focused crop (for DINOv2) and a background-neutralized
              leaf cutout on mid-grey (for studio-trained PlantVillage MobileNetV2).
        """
        w, h = img.size
        # Work at 256px resolution for fast mask finding
        small = img.resize((256, 256), Image.Resampling.BILINEAR)
        rgb_small = np.asarray(small, dtype=np.float32) / 255.0
        green_s, hull_s, _ = cls._compute_leaf_and_skin_masks(rgb_small)
        raw_green_ratio = float(np.mean(green_s))

        if np.sum(hull_s) >= 120:
            ys, xs = np.where(hull_s)
            y0, y1 = int(ys.min()), int(ys.max())
            x0, x1 = int(xs.min()), int(xs.max())
            bw, bh = max(1, x1 - x0), max(1, y1 - y0)
            # Make crop roughly square with 14% context margin around the leaf
            side = int(max(bw, bh) * 1.24)
            cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
            sx0 = max(0, cx - side // 2)
            sy0 = max(0, cy - side // 2)
            sx1 = min(256, sx0 + side)
            sy1 = min(256, sy0 + side)
            sx0 = max(0, sx1 - side)
            sy0 = max(0, sy1 - side)

            # Map back to original image coordinates
            ox0 = int(sx0 * w / 256.0)
            oy0 = int(sy0 * h / 256.0)
            ox1 = max(ox0 + 16, int(sx1 * w / 256.0))
            oy1 = max(oy0 + 16, int(sy1 * h / 256.0))
            focused = img.crop((ox0, oy0, min(w, ox1), min(h, oy1)))
        else:
            short = min(w, h)
            focused = img.crop(((w - short) // 2, (h - short) // 2, (w + short) // 2, (h + short) // 2))

        focused_224 = focused.resize((224, 224), Image.Resampling.BILINEAR)
        rgb_224 = np.asarray(focused_224, dtype=np.float32) / 255.0
        _, hull_224, skin_soil_224 = cls._compute_leaf_and_skin_masks(rgb_224)

        # Create neutral studio-like cutout for PlantVillage CNN so soil/skin never trigger Late Blight!
        isolated_arr = (rgb_224 * 255.0).astype(np.uint8).copy()
        if np.sum(hull_224) >= 250:
            bg_outside = (~hull_224) | (skin_soil_224 & (~ndimage.binary_erosion(hull_224, iterations=3)))
            isolated_arr[bg_outside] = (128, 128, 128)
        isolated_224 = Image.fromarray(isolated_arr, mode="RGB")

        return focused_224, isolated_224, hull_224, raw_green_ratio

    @staticmethod
    def _to_nchw(img_224: Image.Image, mean: np.ndarray, std: np.ndarray) -> np.ndarray:
        arr = np.asarray(img_224, dtype=np.float32) / 255.0
        arr = (arr - mean) / std
        return np.transpose(arr, (2, 0, 1))[np.newaxis, ...].astype(np.float32)

    def _extract_dinov2_features(self, focused_224: Image.Image, hull_224: np.ndarray) -> np.ndarray:
        """Runs DINOv2 ViT-S/14 and extracts BOTH global CLS token (384-d) and
        Foreground-Leaf-Masked Spatial Patch Token Pooling (384-d) = 768-d L2-normalized.
        """
        tensor = self._to_nchw(focused_224, self.imagenet_mean, self.imagenet_std)
        hidden = self.dinov2_session.run(None, {self.dinov2_input_name: tensor})[0][0]
        # hidden shape: (257, 384) -> [0] is CLS, [1:257] is 16x16 patches (14x14 px each)
        cls_tok = hidden[0]
        patch_toks = hidden[1:257]  # (256, 384)

        # Compute leaf weight per 14x14 patch on 224x224 mask
        patch_grid = hull_224.reshape(16, 14, 16, 14).mean(axis=(1, 3)).reshape(256).astype(np.float32)
        if float(np.sum(patch_grid)) > 0.5:
            weights = patch_grid / np.sum(patch_grid)
            fg_pool = np.sum(patch_toks * weights[:, np.newaxis], axis=0)
        else:
            fg_pool = np.mean(patch_toks, axis=0)

        cls_norm = cls_tok / (np.linalg.norm(cls_tok) + 1e-6)
        fg_norm = fg_pool / (np.linalg.norm(fg_pool) + 1e-6)
        return np.concatenate([cls_norm, fg_norm]).astype(np.float32)

    @classmethod
    def _extract_interior_leaf_descriptors(
        cls, focused_224: Image.Image, hull_224: np.ndarray, raw_green_ratio: float
    ) -> np.ndarray:
        """Measures healthy chlorophyll vs true interior leaf lesions STRICTLY inside
        the segmented leaf hull (excluding soil & human skin).
        """
        rgb = np.asarray(focused_224, dtype=np.float32) / 255.0
        r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]
        exg = 2.0 * g - r - b
        exr = 1.4 * r - g
        ndi = (g - r) / (g + r + 1e-5)

        green_px = ((exg > 0.045) | ((g > r * 1.03) & (g > b * 1.08))) & (g > 0.11)
        # Interior hull eroded by 2px so soil right at the leaf boundary isn't counted as rot!
        interior_hull = ndimage.binary_erosion(hull_224, iterations=2)
        if np.sum(interior_hull) < 100:
            interior_hull = hull_224

        skin_like = (r > 0.32) & (r > g * 1.10) & (r > b * 1.14) & (exg < 0.0)
        valid_leaf = interior_hull & (~skin_like)
        leaf_area = float(max(np.sum(valid_leaf), 1))

        lesion_brown = valid_leaf & (~green_px) & (r > g * 1.02) & (r < 0.78) & (r > 0.12)
        lesion_yellow = valid_leaf & (r > 0.34) & (g > 0.34) & (b < 0.28) & (np.abs(r - g) < 0.16)
        lesion_dark = valid_leaf & (r < 0.24) & (g < 0.22) & (b < 0.20)
        healthy_green = valid_leaf & green_px

        rel_green = float(np.sum(healthy_green)) / leaf_area
        rel_brown = float(np.sum(lesion_brown)) / leaf_area
        rel_yellow = float(np.sum(lesion_yellow)) / leaf_area
        rel_dark = float(np.sum(lesion_dark)) / leaf_area
        hull_coverage = float(np.mean(hull_224))
        center_hull = float(np.mean(hull_224[40:184, 40:184]))

        if np.sum(hull_224) > 60:
            ys, xs = np.where(hull_224)
            coords = np.column_stack([ys.astype(np.float32), xs.astype(np.float32)])
            cov = np.cov(coords, rowvar=False)
            eigvals = np.linalg.eigvalsh(cov)
            elongation = min(float(np.sqrt(max(eigvals[-1], 1e-5) / max(eigvals[0], 1e-5))), 15.0) / 15.0
        else:
            elongation = 0.0

        hsv = np.asarray(focused_224.convert("HSV"), dtype=np.float32) / 255.0
        fg = valid_leaf if np.sum(valid_leaf) >= 150 else np.ones((224, 224), dtype=bool)
        fg_n = float(np.sum(fg))
        h_hist, _ = np.histogram(hsv[:, :, 0][fg], bins=12, range=(0.0, 1.0))
        s_hist, _ = np.histogram(hsv[:, :, 1][fg], bins=6, range=(0.0, 1.0))
        v_hist, _ = np.histogram(hsv[:, :, 2][fg], bins=6, range=(0.0, 1.0))

        gray = 0.299 * r + 0.587 * g + 0.114 * b
        gx = np.abs(np.diff(gray, axis=1))
        gy = np.abs(np.diff(gray, axis=0))

        scalars = np.array(
            [
                raw_green_ratio,
                hull_coverage,
                center_hull,
                rel_green,
                rel_brown,
                rel_yellow,
                rel_dark,
                elongation,
                float(np.mean(exg[fg])),
                float(np.std(exg[fg])),
                float(np.mean(exr[fg])),
                float(np.std(exr[fg])),
                float(np.mean(ndi[fg])),
                float(np.std(ndi[fg])),
                float(np.mean(gx)),
                float(np.std(gx)),
                float(np.mean(gy)),
                float(np.std(gy)),
            ],
            dtype=np.float32,
        )

        return np.concatenate(
            [
                scalars,
                h_hist.astype(np.float32) / fg_n,
                s_hist.astype(np.float32) / fg_n,
                v_hist.astype(np.float32) / fg_n,
            ]
        )

    def extract_all(self, img: Image.Image) -> dict[str, Any]:
        focused_224, isolated_224, hull_224, raw_green_ratio = self.extract_leaf_focus_and_isolated(img)

        # 1. DINOv2 ViT-S/14 (CLS + Leaf-Masked Patch Pooling = 768-dim) on natural leaf-focused crop
        dinov2_feat = self._extract_dinov2_features(focused_224, hull_224)

        # 2. PlantVillage CNN on background-isolated leaf cutout (prevents soil/skin -> Late Blight bug!)
        plant_tensor = self._to_nchw(isolated_224, self.plant_mean, self.plant_std)
        plant_logits = self.plant_session.run(None, {self.plant_input_name: plant_tensor})[0][0]
        plant_probs = _softmax(plant_logits)
        plant_logits_norm = plant_logits / (np.linalg.norm(plant_logits) + 1e-6)

        # 3. ImageNet MobileNetV2 on full resized image (for OOD non-leaf scene check)
        full_224 = img.resize((224, 224), Image.Resampling.BILINEAR)
        inet_tensor = self._to_nchw(full_224, self.imagenet_mean, self.imagenet_std)
        inet_logits = self.imagenet_session.run(None, {self.imagenet_input_name: inet_tensor})[0][0]
        inet_probs = _softmax(inet_logits)
        inet_logits_norm = inet_logits / (np.linalg.norm(inet_logits) + 1e-6)

        # 4. Interior-only leaf pathology descriptors (42-dim)
        botanical = self._extract_interior_leaf_descriptors(focused_224, hull_224, raw_green_ratio)

        # First 886 dims = pure leaf-focused features (768 DINOv2 + 76 isolated PlantVillage + 42 interior leaf).
        # Last 1000 dims = full-frame ImageNet logits (used ONLY by OOD non-leaf detector!).
        feature_vector = np.concatenate(
            [
                dinov2_feat,
                plant_probs.astype(np.float32),
                plant_logits_norm.astype(np.float32),
                botanical.astype(np.float32),
                inet_logits_norm.astype(np.float32),
            ]
        )

        top_plant_idx = int(np.argmax(plant_probs))
        return {
            "features": feature_vector,
            "plant_probs": plant_probs,
            "plant_top_idx": top_plant_idx,
            "plant_top_label": self.id2label.get(top_plant_idx, str(top_plant_idx)),
            "plant_top_conf": float(plant_probs[top_plant_idx]),
            "imagenet_top_conf": float(np.max(inet_probs)),
            "veg_ratio": float(botanical[1]),
            "green_ratio": float(botanical[0]),
            "center_veg": float(botanical[2]),
        }
