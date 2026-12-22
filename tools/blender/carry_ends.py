# 호스 끼고 걷는 대원이 안은 묶음의 앞 끝·뒤 끝 자리를 장마다 재서 data/ui/carry_ends.json 에 적는다 (2026-12-22).
#   실행: blender -b --factory-startup -P tools/blender/carry_ends.py
# 왜 (2026-12-22 사용자: 호스를 전개하며 걸을 때 호스가 끊겼다 이어진다): 사람 사이를 잇는 호스(hc_link_*)·바닥으로 떨어지는 호스(hc_drop_*)를
#   그림에서 빼고 굽고, 게임이 펌프차 → 바닥 → 맨 뒤 묶음 → 사람 사이 → 앞 묶음을 줄 하나로 그린다. 그러려면 장마다 묶음 끝이 어디인지 알아야 한다
#   (걸으면 묶음이 흔들린다). 묶음(hc_bundle_A/B/C)은 길을 따라 만든 띠 — 첫 고리 = 맨 위 겹 앞 끝(관창 쪽), 마지막 고리 = 맨 아래 겹 뒤 끝(펌프차 쪽).
# 적는 값: 동작마다 front·back = 장마다 [앞으로 fwd_m, 오른쪽으로 right_m, 높이 h_m] (그 사람 발밑·보는 방향 기준), front_dir·back_dir = 끝에서 호스가 나가는 방향
import json
import os

import bpy
import mathutils

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(PROJECT, "data", "ui", "carry_ends.json")
CFG = json.load(open(os.path.join(HERE, "bake_config.json"), encoding="utf-8"))
SCENES = ("hose_carry", "hose_carry3")


def rel(p, rig):
    """월드 좌표 p 를 그 사람 기준 [앞, 오른쪽, 높이]로 (모델 앞 = -Y, 오른쪽 = -X)"""
    o = rig.matrix_world.translation
    return [round(-(p.y - o.y), 4), round(-(p.x - o.x), 4), round(max(0.0, p.z), 4)]


def rel_dir(d):
    v = mathutils.Vector((-d.y, -d.x, d.z))
    return [round(c, 3) for c in (v.normalized() if v.length > 1e-6 else v)]


def ring_center(ob, idx):
    me = ob.data
    pts = [ob.matrix_world @ me.vertices[i].co for i in idx]
    c = mathutils.Vector((0, 0, 0))
    for p in pts:
        c += p
    return c / len(pts)


out = {"note": "호스 끼고 걷는 대원 묶음 끝 자리 (장마다). tools/blender/carry_ends.py 가 장면 파일에서 잰다 — 손으로 고치지 않는다",
       "source": "tools/blender/carry_ends.py (장면 tools/blender/scenes/hose_carry*.blend)", "anims": {}}
for spec in CFG.get("scenes", []):
    if spec.get("name") not in SCENES:
        continue
    bpy.ops.wm.open_mainfile(filepath=os.path.join(PROJECT, spec["blend"]))
    sc = bpy.context.scene
    frames = int(spec["frames"])
    start = int(spec.get("frame_start", 1))
    for anim, actor in spec["actors"].items():
        rig_name = actor if isinstance(actor, str) else actor["rig"]
        rig = bpy.data.objects[rig_name]
        bundle = bpy.data.objects.get("hc_bundle_" + rig_name[-1])
        if bundle is None:
            continue
        n = len(bundle.data.vertices)
        first = [0, 1, 2, 3]
        second = [4, 5, 6, 7]
        last = [n - 4, n - 3, n - 2, n - 1]
        before = [n - 8, n - 7, n - 6, n - 5]
        rec = {"front": [], "back": [], "front_dir": [], "back_dir": []}
        for f in range(frames):
            sc.frame_set(start + f)
            bpy.context.view_layer.update()
            a = ring_center(bundle, first)
            a2 = ring_center(bundle, second)
            b = ring_center(bundle, last)
            b2 = ring_center(bundle, before)
            rec["front"].append(rel(a, rig))
            rec["back"].append(rel(b, rig))
            rec["front_dir"].append(rel_dir(a - a2))
            rec["back_dir"].append(rel_dir(b - b2))
        out["anims"][anim] = rec
        print("CARRY_ENDS", anim, rec["front"][0], rec["back"][0])
with open(OUT, "w", encoding="utf-8") as fh:
    json.dump(out, fh, ensure_ascii=False, indent=1)
print("CARRY_ENDS_SAVED", OUT)
