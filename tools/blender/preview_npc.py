# NPC 옷 4종 미리보기 (굽기 전 사용자 확인용): Kenney 사람 모델에 tools/blender/skins/npc_*.png 를 입혀
# 서 있는 자세로 나란히 세우고, 게임처럼 비스듬히 위에서 한 장 + 앞에서 한 장을 찍어 붙인다. 장면은 저장하지 않는다.
# 실행: blender -b --factory-startup -P tools/blender/preview_npc.py -- <결과.png>
import bpy, sys, os, math, mathutils

args = sys.argv[sys.argv.index("--") + 1:]
OUT = os.path.abspath(args[0])
HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.abspath(os.path.join(HERE, "..", ".."))
CHAR = os.path.join(PROJECT, "art_source", "kenney", "animated-characters-retro")
# (옷 그림, 키 배율, 머리 배율) — 머리 배율은 bake_config head_scale 과 같은 뜻 (민간인 0.62, 아이는 머리가 몸에 비해 크다)
LOOKS = [("npc_grandma", 0.93, 0.62), ("npc_man", 1.0, 0.62), ("npc_woman", 0.95, 0.62), ("npc_child", 0.68, 0.8)]
HUMAN_H = 1.75

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
    try:
        sc.render.engine = eng
        break
    except TypeError:
        continue
sc.view_settings.view_transform = "Standard"
sc.world = bpy.data.worlds.new("w")
sc.world.use_nodes = True
sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.42, 0.44, 0.47, 1.0)
sc.world.node_tree.nodes["Background"].inputs[1].default_value = 1.2
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3.0
sun.rotation_euler = (math.radians(40), 0, math.radians(30))
sc.collection.objects.link(sun)


def skin_mat(png):
    m = bpy.data.materials.new(os.path.basename(png))
    m.use_nodes = True
    nt = m.node_tree
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(png)
    tex.interpolation = "Closest"
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.85
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return m


idle = None
for i, (name, k, head) in enumerate(LOOKS):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=os.path.join(CHAR, "Model", "characterMedium.fbx"))
    new = set(bpy.data.objects) - before
    arm = [o for o in new if o.type == "ARMATURE"][0]
    mesh = [o for o in new if o.type == "MESH"][0]
    s = HUMAN_H / 3.77 * k
    arm.scale = (s, s, s)
    arm.location = ((i - 1.5) * 1.0, 0, 0)
    mesh.data.materials.clear()
    mesh.data.materials.append(skin_mat(os.path.join(HERE, "skins", name + ".png")))
    hb = arm.pose.bones.get("Head")
    if hb:
        hb.scale = (head, head, head)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.type = "ORTHO"
cam.data.ortho_scale = 4.6
sc.collection.objects.link(cam)
sc.camera = cam
sc.render.resolution_x = 900
sc.render.resolution_y = 520
shots = []
for tag, elev in (("iso", 48.6), ("front", 8.0)):
    d = 12.0
    e = math.radians(elev)
    cam.location = (0, -d * math.cos(e), 0.85 + d * math.sin(e))
    cam.rotation_euler = (math.radians(90 - elev), 0, 0)
    path = OUT.replace(".png", "_" + tag + ".png")
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    shots.append(path)
print("저장", shots)
