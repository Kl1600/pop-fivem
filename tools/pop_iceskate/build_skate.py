"""pop_iceskate : patin de location réaliste (style GTA V) + export natif Sollumz, en un clic.

Dans Blender (Sollumz installé) : Fichier > Nouveau > Général, onglet Scripting > Ouvrir ce
fichier > bouton ▶. Le script :
  1. construit le patin (chausson cuir noir, languette, lacets, embout, support plastique, lame acier) ;
  2. peint sa texture 512x512 et l'enregistre en DDS (format GTA) ;
  3. en fait un drawable Sollumz + un ytyp ;
  4. exporte en natif dans <dossier du script>/export (rapport dans export/rapport.txt).

Repère du modèle : origine = dessous de la semelle du chausson, au centre ;
+Y = pointe du pied ; +Z = haut ; lame sous l'origine.
"""
import math
import os
import struct
import sys
import traceback

import bmesh
import bpy
import numpy as np

NAME = 'pop_iceskate_skate'
TEX = 512
def _script_dir():
    # Dans l'éditeur de texte de Blender, __file__ ne pointe pas sur le vrai fichier :
    # on prend le chemin du texte ouvert.
    for t in bpy.data.texts:
        if t.filepath and os.path.basename(t.filepath).startswith('build_skate'):
            return os.path.dirname(bpy.path.abspath(t.filepath))
    if '__file__' in globals() and os.path.isfile(__file__):
        return os.path.dirname(os.path.abspath(__file__))
    return None


HERE = _script_dir()
LINES = []


def log(*a):
    msg = ' '.join(str(x) for x in a)
    print('[pop_iceskate]', msg)
    LINES.append(msg)


# ---------------------------------------------------------------------------------------------
# Texture (atlas 512x512)
#   u 0.00-0.75 : chausson, dépliage cylindrique (u = tour du pied depuis le dessous, v = talon->pointe)
#   u 0.75-1.00 : 4 cases en v : semelle (0-.25), support plastique (.25-.5), acier (.5-.75), mousse (.75-1)
# ---------------------------------------------------------------------------------------------
BOOT_U = 0.75
CELLS = {'sole': 0, 'holder': 1, 'steel': 2, 'padding': 3}


def cell_uv(cell, t=0.5):
    """UV dans une case de la colonne de droite ; t (0..1) = position verticale dans la case."""
    i = CELLS[cell]
    return (BOOT_U + (1 - BOOT_U) * 0.5, (i + 0.1 + 0.8 * t) / 4.0)


def paint_texture():
    rng = np.random.default_rng(7)
    h = w = TEX
    img = np.zeros((h, w, 3), np.float32)
    rows_, cols_ = np.mgrid[0:h, 0:w].astype(np.float32)
    v = (rows_ + 0.5) / h          # ligne 0 = v 0 (bas de l'image Blender)
    u = (cols_ + 0.5) / w

    def noise(scale, amp):
        n = rng.standard_normal((h // scale + 2, w // scale + 2)).astype(np.float32)
        n = np.kron(n, np.ones((scale, scale), np.float32))[:h, :w]
        return n * amp

    # --- Chausson : cuir noir mat, grain fin ---
    boot = (u < BOOT_U)
    f = u / BOOT_U                 # 0..1 autour du pied, 0.5 = dessus
    leather = 0.055 + noise(2, 0.010) + noise(8, 0.008)
    base = np.stack([leather, leather, leather * 1.08], -1)
    img[boot] = base[boot]

    toe = boot & (v > 0.86)
    img[toe] = np.array([0.10, 0.10, 0.11])
    heel = boot & (v < 0.16)
    img[heel] *= 1.35

    def stitch(mask):
        dash = (np.floor(v * 160) % 2 == 0) | (np.floor(u * 160) % 2 == 0)
        img[mask & dash] = np.array([0.42, 0.42, 0.44])
    stitch(boot & (np.abs(v - 0.855) < 0.004))
    stitch(boot & ((np.abs(f - 0.08) < 0.003) | (np.abs(f - 0.92) < 0.003)))

    for c in (0.27, 0.73):
        band = boot & (np.abs(f - c) < 0.035) & (v > 0.28) & (v < 0.70)
        img[band] = np.array([0.30, 0.31, 0.33])
        edge = boot & (np.abs(np.abs(f - c) - 0.035) < 0.003) & (v > 0.28) & (v < 0.70)
        img[edge] = np.array([0.55, 0.55, 0.57])

    tongue = boot & (np.abs(f - 0.5) < 0.085) & (v > 0.30) & (v < 0.84)
    img[tongue] = (np.array([0.16, 0.16, 0.17]) + noise(1, 0.012)[..., None])[tongue]
    rows = 9
    for k in range(rows):
        vk = 0.34 + k * (0.46 / (rows - 1))
        for side in (-1, 1):
            eye = boot & ((f - (0.5 + side * 0.075)) ** 2 * 9 + (v - vk) ** 2 < 0.008 ** 2)
            img[eye] = np.array([0.75, 0.75, 0.78])
        if k < rows - 1:
            vn = vk + 0.46 / (rows - 1)
            for a, b in ((-1, 1), (1, -1)):
                x0, x1 = 0.5 + a * 0.075, 0.5 + b * 0.075
                t = np.clip((f - x0) / (x1 - x0), 0, 1)
                vy = vk + t * (vn - vk)
                lace = boot & (np.abs(v - vy) < 0.0045) & (f > min(x0, x1)) & (f < max(x0, x1))
                img[lace] = np.array([0.88, 0.88, 0.86])

    right = ~boot
    cell = np.clip((v * 4).astype(int), 0, 3)
    tv = (v * 4) % 1.0
    sole = right & (cell == 0)
    img[sole] = (np.array([0.035, 0.035, 0.035]) + noise(1, 0.006)[..., None])[sole]
    holder = right & (cell == 1)
    img[holder] = np.stack([0.05 + tv * 0.05] * 3, -1)[holder]
    steel = right & (cell == 2)
    g = 0.45 + 0.40 * tv + noise(1, 0.01)
    img[steel] = np.stack([g, g * 1.01, g * 1.05], -1)[steel]
    pad = right & (cell == 3)
    img[pad] = (np.array([0.12, 0.12, 0.13]) + noise(1, 0.01)[..., None])[pad]

    return np.clip(img, 0, 1)   # ligne 0 = bas (v=0), comme les pixels Blender


def write_dds_bgra(path, rgb):
    """DDS non compressé A8R8G8B8 avec mipmaps (format accepté par GTA V)."""
    h, w = rgb.shape[:2]
    levels = []
    cur = rgb
    while True:
        levels.append(cur)
        if cur.shape[0] <= 4 or cur.shape[1] <= 4:
            break
        cur = cur.reshape(cur.shape[0] // 2, 2, cur.shape[1] // 2, 2, 3).mean((1, 3))
    flags = 0x1 | 0x2 | 0x4 | 0x8 | 0x1000 | 0x20000
    pf = struct.pack('<II4sIIIII', 32, 0x41, b'\0\0\0\0', 32, 0x00FF0000, 0x0000FF00, 0x000000FF, 0xFF000000)
    caps = 0x1000 | 0x8 | 0x400000
    header = struct.pack('<4sIIIIIII', b'DDS ', 124, flags, h, w, w * 4, 0, len(levels))
    header += b'\0' * 44 + pf + struct.pack('<IIIII', caps, 0, 0, 0, 0)
    with open(path, 'wb') as fh:
        fh.write(header)
        for lv in levels:
            img = np.flipud(lv)  # DDS : première ligne = haut de l'image
            a = np.ones(img.shape[:2], np.float32)
            bgra = np.stack([img[..., 2], img[..., 1], img[..., 0], a], -1)
            fh.write((bgra * 255 + 0.5).astype(np.uint8).tobytes())


def make_texture(out_dir):
    rgb = paint_texture()
    dds = os.path.join(out_dir, NAME + '.dds')
    write_dds_bgra(dds, rgb)
    png = os.path.join(out_dir, NAME + '_apercu.png')
    img = bpy.data.images.new(NAME + '_apercu', TEX, TEX, alpha=False)
    rgba = np.concatenate([rgb, np.ones((TEX, TEX, 1), np.float32)], -1)
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = png
    img.file_format = 'PNG'
    img.save()
    bpy.data.images.remove(img)
    old = bpy.data.images.get(NAME)
    if old:
        bpy.data.images.remove(old)
    tex = bpy.data.images.load(dds)
    tex.name = NAME
    return tex


# ---------------------------------------------------------------------------------------------
# Géométrie
# ---------------------------------------------------------------------------------------------
class Builder:
    def __init__(self):
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new('UVMap')
        self.flat = self.bm.faces.layers.int.new('flat')

    def face(self, verts, uvs, flat=False):
        try:
            f = self.bm.faces.new(verts)
        except ValueError:
            return None
        for loop, uv in zip(f.loops, uvs):
            loop[self.uv].uv = uv
        f[self.flat] = 1 if flat else 0
        return f

    def loft(self, rings_pts, uv_fn, flat=False, cap_uv=None):
        rings = [[self.bm.verts.new(p) for p in r] for r in rings_pts]
        n = len(rings[0])
        for i in range(len(rings) - 1):
            a, b = rings[i], rings[i + 1]
            for j in range(n):
                k = (j + 1) % n
                self.face([a[j], a[k], b[k], b[j]],
                          [uv_fn(i, j), uv_fn(i, j + 1), uv_fn(i + 1, j + 1), uv_fn(i + 1, j)], flat)
        if cap_uv:
            self.face(list(reversed(rings[0])), [cap_uv] * n, flat)
            self.face(rings[-1], [cap_uv] * n, flat)


def ring(cx, cz, hw, hh, y, n, p=3.0, start=-math.pi / 2):
    pts = []
    for j in range(n):
        t = start + 2 * math.pi * j / n
        c, s = math.cos(t), math.sin(t)
        x = hw * math.copysign(abs(c) ** (2 / p), c)
        z = hh * math.copysign(abs(s) ** (2 / p), s)
        pts.append((cx + x, y, cz + z))
    return pts


HEEL, TOE = -0.150, 0.160


def boot_shape(t):
    hw = 0.047 + 0.012 * math.sin(math.pi * min(t / 0.72, 1.0))
    if t > 0.78:
        hw *= 1 - 0.55 * ((t - 0.78) / 0.22) ** 2
    if t < 0.10:
        hw *= 0.78 + 0.22 * (t / 0.10)
    if t < 0.36:
        top = 0.215 - 0.02 * (1 - t / 0.36) ** 2
    else:
        top = 0.215 - 0.14 * ((t - 0.36) / 0.64) ** 0.9
    if t > 0.86:
        top -= 0.03 * ((t - 0.86) / 0.14) ** 2
    bottom = 0.012 * ((t - 0.9) / 0.1) ** 2 if t > 0.9 else 0.0
    return hw, bottom, top


def build_mesh():
    b = Builder()
    NS, NR = 30, 32

    sections = []
    for i in range(NS):
        t = i / (NS - 1)
        y = HEEL + (TOE - HEEL) * t
        hw, bottom, top = boot_shape(t)
        k = 0.55 if i in (0, NS - 1) else 1.0
        sections.append(ring(0.0, (bottom + top) / 2, hw * k, (top - bottom) / 2 * (0.85 if k < 1 else 1), y, NR))
    b.loft(sections, lambda i, j: (BOOT_U * j / NR, i / (NS - 1)), cap_uv=(BOOT_U * 0.5, 0.95))

    col = []
    for i in range(10):
        t = i / 9 * 0.34
        y = HEEL + (TOE - HEEL) * t
        hw, _bot, top = boot_shape(t)
        col.append(ring(0.0, top - 0.004, hw + 0.006, 0.012, y, 12))
    b.loft(col, lambda i, j: cell_uv('padding', i / 9), cap_uv=cell_uv('padding'))

    sole = []
    for i in range(14):
        t = 0.02 + 0.96 * i / 13
        y = HEEL + (TOE - HEEL) * t
        hw, bottom, _top = boot_shape(t)
        sole.append(ring(0.0, bottom - 0.002, hw * 1.03, 0.009, y, 12))
    b.loft(sole, lambda i, j: cell_uv('sole', i / 13), cap_uv=cell_uv('sole'))

    hold = []
    for i in range(16):
        t = i / 15
        y = -0.130 + 0.270 * t
        arch = 0.016 * math.sin(math.pi * min(max((t - 0.30) / 0.40, 0), 1))
        hold.append([(-0.007, y, -0.046 + arch), (0.007, y, -0.046 + arch), (0.026, y, -0.002), (-0.026, y, -0.002)])
    b.loft(hold, lambda i, j: cell_uv('holder', 1.0 if j in (2, 3) else 0.1), flat=True, cap_uv=cell_uv('holder'))

    half = 0.0018
    blade = []
    for i in range(22):
        t = i / 21
        y = -0.150 + 0.330 * t
        bottom = -0.066 + 0.008 * (2 * t - 1) ** 4
        top = -0.044
        if t > 0.88:
            r = (t - 0.88) / 0.12
            bottom += 0.020 * r ** 2
            top += 0.004 * r
        if t < 0.04:
            bottom += 0.006 * (1 - t / 0.04)
        blade.append([(-half, y, bottom), (half, y, bottom), (half, y, top), (-half, y, top)])
    b.loft(blade, lambda i, j: cell_uv('steel', 0.95 if j in (0, 1) else 0.3), flat=True, cap_uv=cell_uv('steel', 0.8))

    bmesh.ops.remove_doubles(b.bm, verts=b.bm.verts, dist=1e-6)
    bmesh.ops.recalc_face_normals(b.bm, faces=b.bm.faces)
    flats = [f[b.flat] == 1 for f in b.bm.faces]
    me = bpy.data.meshes.new(NAME)
    b.bm.to_mesh(me)
    b.bm.free()
    for poly, fl in zip(me.polygons, flats):
        poly.use_smooth = not fl
    if 'flat' in me.attributes:
        me.attributes.remove(me.attributes['flat'])
    return me


# ---------------------------------------------------------------------------------------------
# Sollumz
# ---------------------------------------------------------------------------------------------
def sollumz_modules():
    import addon_utils
    name = next((m for m in sys.modules if m.lower().endswith('sollumz') and m + '.sollumz_preferences' in sys.modules), None)
    if name is None:
        for mod in addon_utils.modules():
            if mod.__name__.lower().endswith('sollumz'):
                addon_utils.enable(mod.__name__, default_set=True, persistent=True)
                name = mod.__name__
                break
    return name, sys.modules.get(name + '.sollumz_preferences'), sys.modules.get(name + '.dependencies')


def build(out_dir):
    for o in list(bpy.data.objects):
        if o.name.startswith(NAME):
            bpy.data.objects.remove(o, do_unlink=True)
    os.makedirs(out_dir, exist_ok=True)
    tex = make_texture(out_dir)

    mat = bpy.data.materials.new(NAME)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes.get('Principled BSDF')
    node = nodes.new('ShaderNodeTexImage')
    node.image = tex
    mat.node_tree.links.new(node.outputs['Color'], bsdf.inputs['Base Color'])

    me = build_mesh()
    me.materials.append(mat)
    obj = bpy.data.objects.new(NAME + '_mesh', me)
    bpy.context.scene.collection.objects.link(obj)
    log('triangles :', sum(len(p.vertices) - 2 for p in me.polygons))

    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.sollumz.converttodrawable()
    drawable = obj.parent or bpy.context.view_layer.objects.active
    drawable.name = NAME
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.sollumz.autoconvertmaterials()
    for m in obj.data.materials:
        for n in m.node_tree.nodes:
            if n.bl_idname == 'ShaderNodeTexImage' and n.image:
                n.texture_properties.embedded = True
                log('texture intégrée :', n.image.filepath)

    scene = bpy.context.scene
    for i in range(len(scene.ytyps) - 1, -1, -1):
        if scene.ytyps[i].name == 'pop_iceskate':
            scene.ytyps.remove(i)
    bpy.ops.sollumz.createytyp()
    ytyp = scene.ytyps[getattr(scene, 'ytyp_index', len(scene.ytyps) - 1)]
    ytyp.name = 'pop_iceskate'
    bpy.ops.object.select_all(action='DESELECT')
    drawable.select_set(True)
    bpy.context.view_layer.objects.active = drawable
    bpy.ops.sollumz.createarchetypefromselected()
    arch = ytyp.archetypes.active_item
    arch.name = NAME
    arch.texture_dictionary = ''
    arch.lod_dist = 60.0
    return drawable


def export(drawable, out_dir, formats=None):
    _name, prefs, deps = sollumz_modules()
    native = getattr(deps, 'IS_SZIO_NATIVE_AVAILABLE', False)
    log('Native (PyMateria) :', native)
    s = prefs.get_addon_preferences(bpy.context).export_settings
    s.target_formats = formats or ({'NATIVE'} if native else {'CWXML'})
    s.limit_to_selected = True
    bpy.ops.object.select_all(action='DESELECT')
    drawable.select_set(True)
    bpy.context.view_layer.objects.active = drawable
    log('export drawable :', bpy.ops.sollumz.export_assets(directory=out_dir, direct_export=True))
    log('export ytyp :', bpy.ops.sollumz.export_ytyp_io(directory=out_dir))


def main(base_dir=None, formats=None):
    base = base_dir or HERE or os.path.dirname(bpy.data.filepath) or os.path.expanduser('~')
    out = os.path.join(base, 'export')
    LINES.clear()
    drawable = None
    try:
        name, _p, _d = sollumz_modules()
        log('Sollumz :', name)
        drawable = build(out)
        export(drawable, out, formats)
    except Exception:
        log('ERREUR :\n' + traceback.format_exc())
    for root, _dirs, files in os.walk(out):
        for f in files:
            p = os.path.join(root, f)
            log('fichier :', os.path.relpath(p, out), os.path.getsize(p), 'octets')
    with open(os.path.join(out, 'rapport.txt'), 'w', encoding='utf-8') as fh:
        fh.write('\n'.join(LINES))
    return drawable


if __name__ == '__main__':
    main()
