# NPC 옷 그림 4종 (2026-12-10 사용자 결정 — 할머니·여자·남자·아이): Kenney Animated Characters Retro(CC0)의
# 사람 옷 그림(humanMaleA·humanFemaleA, 256×256)을 칸별로 다시 칠한다. 원래 그림의 명암(주름)은 살리고 색만 바꾼다.
# 모습은 관계인 진술 장면의 시민 초상(art/portraits/citizen_*.png, 2026-11-27 사용자 제공)에 맞춘다.
# 실행: python tools/blender/make_npc_skins.py  →  tools/blender/skins/npc_*.png (bake.py 가 Kenney Skins 대신 이 폴더에서도 찾는다)
import os
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.abspath(os.path.join(HERE, "..", ".."))
SRC = os.path.join(PROJECT, "art_source", "kenney", "animated-characters-retro", "Skins")
OUT = os.path.join(HERE, "skins")

# 옷 그림의 칸 (256×256 좌표, 왼쪽 위·오른쪽 아래 끝 제외) — 두 그림이 같은 몸(characterMedium)의 같은 펼침
HEAD = (0, 0, 160, 122)       # 머리카락·얼굴·목
TOP = (0, 122, 160, 256)      # 윗옷 (남자 그림은 팔까지 소매, 여자 그림은 x 0~29·125~160 이 맨팔)
PANTS = {"humanFemaleA": (153, 191, 256, 256), "humanMaleA": (153, 191, 256, 256)}  # 바지 — 여자 그림은 7부(정강이 맨살)라 겨울옷답게 발목까지 칠한다
SHOES = (160, 33, 206, 131)   # 신발
BEARD = (55, 60, 106, 96)     # 남자 그림의 수염 (여자 그림의 같은 자리 맨 턱으로 덮는다)

# 4종: base 원래 그림, hair 머리색(None = 그대로), top 윗옷(패딩), quilt 누빔 줄, pants, shoes
LOOKS = {
    "npc_grandma": {"base": "humanFemaleA", "hair": "#9a948d", "top": "#6e6457", "quilt": True, "pants": "#3b3b3e", "shoes": "#4a3a2e",
                    "note": "할머니: 회색 머리, 회갈색 누빔 패딩, 짙은 회색 바지, 갈색 신"},
    "npc_man": {"base": "humanMaleA", "hair": "#241f1c", "top": "#1f2a3c", "quilt": True, "pants": "#24262b", "shoes": "#1e1e20",
                "shave": True, "note": "남자: 검은 머리(수염 없음), 남색 누빔 패딩, 검은 바지·신"},
    "npc_woman": {"base": "humanFemaleA", "hair": "#2e2420", "top": "#1d1f25", "quilt": True, "pants": "#2a2c32", "shoes": "#2a2a2c",
                  "note": "여자: 짙은 갈색 머리, 검은 롱패딩(바지도 어둡게 — 무릎까지 덮은 것처럼), 짙은 신"},
    "npc_child": {"base": "humanFemaleA", "hair": "#1b1919", "top": "#e7b3c3", "quilt": True, "pants": "#8296b6", "shoes": "#e9e9ec",
                  "note": "아이: 검은 머리, 분홍 누빔 패딩, 연청 바지, 흰 운동화 (굽기에서 작게)"},
}


def _hex(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def _lum(p):
    return 0.299 * p[0] + 0.587 * p[1] + 0.114 * p[2]


def _recolor(im, box, color, keep=None, strength=1.0):
    """box 칸의 화소를 color 로 칠하되 원래 명암(칸 평균 대비 밝기)을 곱한다. keep(px) 가 참인 화소는 그대로"""
    x0, y0, x1, y1 = box
    px = im.load()
    cells = [(x, y) for y in range(y0, y1) for x in range(x0, x1) if keep is None or not keep(px[x, y])]
    if not cells:
        return
    mean = sum(_lum(px[x, y]) for x, y in cells) / len(cells)
    c = _hex(color)
    for x, y in cells:
        k = 1.0 + (_lum(px[x, y]) / max(1.0, mean) - 1.0) * strength
        px[x, y] = tuple(max(0, min(255, round(ch * k))) for ch in c) + (255,)


def _is_skin(p):
    r, g, b = p[0], p[1], p[2]
    return r > 150 and r > g + 12 and g > b and r - b > 30


def _is_hair(p):
    # 짙은 갈색 (머리카락) — 얼굴·귀(밝은 살색)는 빼고
    return _lum(p) < 105 and not _is_skin(p)


def make(name, look):
    im = Image.open(os.path.join(SRC, look["base"] + ".png")).convert("RGBA")
    if look.get("shave"):
        fem = Image.open(os.path.join(SRC, "humanFemaleA.png")).convert("RGBA")
        im.paste(fem.crop(BEARD), BEARD[:2])
    if look.get("hair"):
        _recolor_where(im, HEAD, look["hair"], _is_hair)
    # 윗옷: 소매까지 (맨팔 칸도 덮는다 — 겨울 패딩)
    _recolor(im, TOP, look["top"], strength=0.4)
    if look.get("quilt"):
        d = ImageDraw.Draw(im)
        dark = tuple(round(ch * 0.62) for ch in _hex(look["top"])) + (255,)
        for y in range(TOP[1] + 9, TOP[3], 13):
            d.line([(TOP[0], y), (TOP[2] - 1, y)], fill=dark, width=1)
    _recolor(im, PANTS[look["base"]], look["pants"], strength=0.8)
    _recolor(im, SHOES, look["shoes"], strength=0.7)
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".png")
    im.convert("RGB").save(path)
    print("저장", path)


def _recolor_where(im, box, color, pick):
    """box 안에서 pick(px) 이 참인 화소만 color 로 (명암 유지)"""
    _recolor(im, box, color, keep=lambda p: not pick(p), strength=0.45)


if __name__ == "__main__":
    for n, lk in LOOKS.items():
        make(n, lk)
