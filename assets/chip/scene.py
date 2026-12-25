"""The chip diagram's 3D part, without words: blender -b -P assets/chip/scene.py -- out.png [scale percent] [samples]
A schematic of our own, not the layout of any real chip. Labels are added by label.py, which reads the points saved here."""
import bpy, json, math, sys
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view
A = sys.argv[sys.argv.index("--") + 1:]; OUT, PCT, SAM = A[0], int(A[1]) if len(A) > 1 else 100, int(A[2]) if len(A) > 2 else 96
bpy.ops.wm.read_factory_settings(use_empty=True); S = bpy.context.scene
def lin(h): return tuple(((c / 255 + .055) / 1.055) ** 2.4 if c > 10 else c / 255 / 12.92 for c in bytes.fromhex(h)) + (1,)
def mat(n, h, rough=.5, metal=0):
    m = bpy.data.materials.new(n); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value = lin(h); b.inputs["Roughness"].default_value = rough; b.inputs["Metallic"].default_value = metal; return m
BOARD, METAL, DIE, PLAIN, HOT, PAPER, MEM = mat("board", "2B2A31", .6), mat("metal", "B9B7BD", .32, 1), mat("die", "45434D", .38), mat("plain", "8C8994", .45), mat("hot", "F0521D", .42), mat("paper", "E9E6E0", .55), mat("mem", "1C1B20", .4)
def box(x, y, z, w, d, h, m, r=.05):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(x, y, z + h / 2)); o = bpy.context.object; o.scale = (w, d, h); bpy.ops.object.transform_apply(location=False, scale=True); o.data.materials.append(m)
    b = o.modifiers.new("b", "BEVEL"); b.width = min(r, h * .45, w * .45, d * .45); b.segments = 4; b.harden_normals = True; bpy.ops.object.shade_smooth(); return o
box(0, 0, 0, 8.4, 6.0, .28, BOARD, .12)                         # package
for i in range(26):                                             # contacts along the two edges in view
    box(-3.95 + i * .316, -2.86, .28, .17, .12, .03, METAL, .01)
box(-2.95, 0, .28, 1.75, 4.9, .42, MEM, .06)                    # memory, beside the chip
for y in (-1.22, 1.22): box(-2.95, y, .70, 1.5, 2.2, .1, mat(f"m{y}", "34323B", .35), .04)
box(1.1, 0, .28, 5.5, 4.9, .22, METAL, .06); box(1.1, 0, .50, 5.3, 4.7, .06, DIE, .03)
Z = .56
for i in range(4):                                              # GPU: the large part, doing the work
    for j in range(3): box(.62 + i * .82, -1.42 + j * .82, Z, .72, .72, .62, HOT, .06)
for i in range(4): box(-.78 + i * 0, -1.5 + i * .62, Z, .52, .5, .2, PLAIN, .04)   # processor cores
for i in range(5): box(-.72 + i * .78, 1.72, Z, .66, .62, .1, PLAIN, .03)           # the rest of the chip, not lit
def frames(xs, y, every):
    for k, x in enumerate(xs): box(x, y, .0, .09, 3.0, 1.7, HOT if every and k % 2 else PAPER, .03)
frames([-8.9, -7.7, -6.5], 0, False); frames([5.9 + k * .6 for k in range(6)], 0, True)
S.render.film_transparent = True
bpy.ops.mesh.primitive_plane_add(size=80); g = bpy.context.object; g.is_shadow_catcher = True
def area(loc, size, power, aim=(0, 0, 0)):
    l = bpy.data.lights.new("l", "AREA"); l.shape = "DISK"; l.size = size; l.energy = power; o = bpy.data.objects.new("l", l); S.collection.objects.link(o); o.location = loc; o.rotation_euler = (Vector(aim) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
area((-6, -9, 13), 7, 1500); area((10, 4, 9), 6, 500); area((0, 12, 6), 8, 350)
w = bpy.data.worlds.new("w"); S.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.9, .9, .92, 1); w.node_tree.nodes["Background"].inputs[1].default_value = .45
c = bpy.data.cameras.new("c"); cam = bpy.data.objects.new("c", c); S.collection.objects.link(cam); S.camera = cam; c.type = "ORTHO"; c.ortho_scale = 21.5
at = Vector((.05, 0, .4)); d = Vector((.42, -1, .92)).normalized(); cam.location = at + d * 40; cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
S.render.resolution_x, S.render.resolution_y, S.render.resolution_percentage = 2000, 1000, PCT
S.render.engine = "CYCLES"; S.cycles.device = "CPU"; S.cycles.samples = SAM; S.cycles.use_denoising = True; S.cycles.max_bounces = 5; S.view_settings.view_transform = "Standard"
S.render.image_settings.file_format = "PNG"; S.render.image_settings.color_mode = "RGBA"; S.render.filepath = OUT
bpy.context.view_layer.update()
P = {"in": (-7.7, 0, 1.7), "memory": (-2.95, 1.6, .8), "gpu": (1.85, .3, 1.18), "cpu": (-.78, -1.5, .76), "out": (7.4, 0, 1.7)}
json.dump({k: [(q := world_to_camera_view(S, cam, Vector(v))).x, 1 - q.y] for k, v in P.items()}, open(OUT + ".json", "w")); bpy.ops.render.render(write_still=True)
