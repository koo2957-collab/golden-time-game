"""외장재 사진 텍스처 한 장 만들기 (2026-12-12 사용자 결정: 실사 느낌).

data/ui/facades.json 재질마다 texture(벽)·roof_texture(지붕)의 src(ambientCG 자료 이름)를 (둘레 집은 surroundings.json wall_textures)
art_source/ambientcg/<src>/<src>_1K-JPG_Color.jpg 에서 읽어
  1) shade 가 ao 면 그늘 그림(AmbientOcclusion)을 곱하고, relief 면 높이 그림(Displacement)의 기울기로 왼쪽에서 빛을 받은 골 음영을 더한다
  2) 평균 색을 재질 색(wall·roof)에 맞춘다 (무늬·얼룩은 그대로, 색 기준은 facades.json 하나)
  3) TILE px 로 줄이고 둘레에 PAD px 만큼 반대편 그림을 이어 붙인다 (밉맵·선형 필터에서 이음매가 보이지 않게)
art/textures/surfaces.png (맨 앞은 흰 칸 — 색만 칠하는 삼각형용) 와 surfaces.json (칸 위치·tile_m) 을 만든다.

python tools/prep_surfaces.py   (자료는 https://ambientcg.com/get?file=<src>_1K-JPG.zip 에서 받아 art_source/ambientcg/<src>/ 에 푼다)
"""
import json
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "art_source", "ambientcg")
OUT = os.path.join(ROOT, "art", "textures")
TILE = 256
PAD = 16


def hexcol(h: str) -> np.ndarray:
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], dtype=np.float64) / 255.0


def load(src: str, kind: str) -> np.ndarray | None:
    path = os.path.join(SRC, src, "%s_1K-JPG_%s.jpg" % (src, kind))
    if not os.path.exists(path):
        return None
    return np.asarray(Image.open(path).convert("RGB"), dtype=np.float64) / 255.0


def make_tile(spec: dict, color: str) -> np.ndarray:
    src = spec["src"]
    img = load(src, "Color")
    if img is None:
        sys.exit("텍스처가 없습니다: %s (art_source/ambientcg/%s)" % (src, src))
    shade = spec.get("shade", "")
    if shade == "ao":
        ao = load(src, "AmbientOcclusion")
        if ao is not None:
            img = img * (0.35 + 0.65 * ao)
    elif shade == "relief":
        d = load(src, "Displacement")
        if d is not None:
            h = d[..., 0]
            gx = np.roll(h, -2, axis=1) - np.roll(h, 2, axis=1)
            gx = gx / max(1e-6, np.abs(gx).max())
            img = img * np.clip(1.0 - 0.45 * gx, 0.4, 1.4)[..., None]
            ao = load(src, "AmbientOcclusion")
            if ao is not None:
                img = img * (0.55 + 0.45 * ao)
    # 평균 색을 재질 색에 (밝기 차이는 그대로)
    mean = img.reshape(-1, 3).mean(axis=0)
    img = img * (hexcol(color) / np.maximum(mean, 1e-3))
    img = np.clip(img, 0.0, 1.0)
    tile = Image.fromarray((img * 255.0 + 0.5).astype(np.uint8)).resize((TILE, TILE), Image.LANCZOS)
    return np.asarray(tile)


def main() -> None:
    facades = json.load(open(os.path.join(ROOT, "data", "ui", "facades.json"), encoding="utf-8"))
    wanted = []  # (이름, spec, 색)
    for mat, m in facades["materials"].items():
        if "texture" in m:
            wanted.append(("wall:" + mat, m["texture"], m["wall"]))
        if "roof_texture" in m:
            wanted.append(("roof:" + mat, m["roof_texture"], m["roof"]))
    # 둘레 집 (data/ui/surroundings.json wall_textures × colors.walls)
    sur = json.load(open(os.path.join(ROOT, "data", "ui", "surroundings.json"), encoding="utf-8"))
    tex_list = sur.get("wall_textures", {}).get("value", [])
    for i, color in enumerate(sur.get("colors", {}).get("walls", []) if tex_list else []):
        wanted.append(("surround:%d" % i, tex_list[i % len(tex_list)], color))
    for key, spec in sur.get("ground_textures", {}).get("value", {}).items():
        wanted.append(("ground:" + key, spec, sur["colors"][key]))
    cell = TILE + PAD * 2
    atlas = np.zeros((cell, cell * (len(wanted) + 1), 3), dtype=np.uint8)
    atlas[:, :cell] = 255  # 흰 칸
    entries = {}
    made = {}  # 같은 그림·색·음영이면 한 칸을 같이 쓴다
    col = 1
    for name, spec, color in wanted:
        key = (spec["src"], spec.get("shade", ""), color)
        if key not in made:
            tile = make_tile(spec, color)
            x0 = col * cell
            atlas[:, x0:x0 + cell] = np.pad(tile, ((PAD, PAD), (PAD, PAD), (0, 0)), mode="wrap")
            made[key] = [x0 + PAD, PAD, TILE, TILE]
            col += 1
        entries[name] = {"rect": made[key], "tile_m": float(spec["tile_m"]), "src": spec["src"]}
    atlas = atlas[:, :col * cell]
    os.makedirs(OUT, exist_ok=True)
    Image.fromarray(atlas).save(os.path.join(OUT, "surfaces.png"), optimize=True)
    meta = {"note": "tools/prep_surfaces.py 가 만든다 — 직접 고치지 않는다", "source": "ambientCG (ambientcg.com), CC0",
            "white": [PAD, PAD, TILE, TILE], "entries": entries}
    with open(os.path.join(OUT, "surfaces.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
    print("칸 %d개 (재질 %d), %dx%d px" % (col, len(entries), atlas.shape[1], atlas.shape[0]))
    ground_details()


def ground_details() -> None:
    """현장 지도 땅(차도·마당·보도) 반복 무늬: 사진의 밝기만 (평균 = base), 색은 게임의 땅 색이 정한다"""
    gp = json.load(open(os.path.join(ROOT, "data", "ui", "ground_pattern.json"), encoding="utf-8"))
    base = float(gp.get("base", {}).get("value", 0.94))
    for kind in ("road", "ground", "sidewalk"):
        photo = gp.get(kind, {}).get("value", {}).get("photo")
        if not photo:
            continue
        img = load(photo["src"], "Color")
        if img is None:
            sys.exit("텍스처가 없습니다: %s" % photo["src"])
        ao = load(photo["src"], "AmbientOcclusion")
        if ao is not None:
            img = img * (0.5 + 0.5 * ao)
        lum = img @ np.array([0.299, 0.587, 0.114])
        rel = lum / max(1e-3, lum.mean()) - 1.0
        v = np.clip(base * (1.0 + float(photo.get("contrast", 1.0)) * rel), 0.0, 1.0)
        tile = Image.fromarray((v * 255.0 + 0.5).astype(np.uint8), "L").resize((TILE, TILE), Image.LANCZOS)
        tile.convert("RGB").save(os.path.join(OUT, "ground_%s.png" % kind), optimize=True)
        print("땅 무늬 %s ← %s" % (kind, photo["src"]))


if __name__ == "__main__":
    main()
