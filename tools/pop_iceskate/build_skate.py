"""pop_iceskate : construit le modèle de patin (un patin, attaché à chaque pied en jeu).
Lance dans Blender (onglet Scripting > Ouvrir > Exécuter) avec Sollumz activé.
Crée : le drawable Sollumz `pop_iceskate_skate` (chausson + semelle + supports + lame),
sa texture, et le ytyp `pop_iceskate` avec l'archétype. Ensuite : Sollumz > Export.

Repère : origine = dessous de la chaussure, au centre ; +Y = pointe du pied ; +Z = haut.
"""
import os
import math
import bpy
import bmesh

NAME = 'pop_iceskate_skate'
OUT_DIR = os.path.join(os.path.dirname(bpy.data.filepath) or os.path.expanduser('~'), 'pop_iceskate_assets')

# --- Palette (texture 64x64 en 4 bandes) : u au centre de chaque bande -----------------
COLORS = {                      # RGBA 0..1
    'boot':  (0.93, 0.93, 0.95, 1.0),  # chausson blanc
    'sole':  (0.08, 0.08, 0.09, 1.0),  # semelle noire
    'metal': (0.78, 0.80, 0.84, 1.0),  # lame acier
    'lace':  (0.12, 0.12, 0.14, 1.0),  # lacets / bord
}
BANDS = list(COLORS)


def make_texture():
    img = bpy.data.images.get(NAME) or bpy.data.images.new(NAME, 64, 64, alpha=False)
    px = []
    for _y in range(64):
        for x in range(64):
            px.extend(COLORS[BANDS[min(x // 16, 3)]])
    img.pixels = px
    os.makedirs(OUT_DIR, exist_ok=True)
    img.filepath_raw = os.path.join(OUT_DIR, NAME + '.png')
    img.file_format = 'PNG'
    img.save()
    return img


def uv_band(band):
    i = BANDS.index(band)
    return ((i * 16 + 8) / 64.0, 0.5)


def _superellipse(cx, cz, hw, hh, n=20, p=3.2, flat_bottom=True):
    """Section arrondie (rectangle aux coins ronds), points dans le plan XZ."""
    pts = []
    for i in range(n):
        t = 2.0 * math.pi * i / n
        c, s = math.cos(t), math.sin(t)
        x = hw * math.copysign(abs(c) ** (2.0 / p), c)
        z = hh * math.copysign(abs(s) ** (2.0 / p), s)
        if flat_bottom and z < 0:
            z *= 0.85
        pts.append((cx + x, cz + z))
    return pts


class Builder:
    def __init__(self):
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new('UVMap')
        self.smooth = self.bm.faces.layers.int.new('smooth')

    def face(self, verts, band):
        try:
            f = self.bm.faces.new(verts)
        except ValueError:
            return None
        u, v = uv_band(band)
        for loop in f.loops:
            loop[self.uv].uv = (u, v)
        f[self.smooth] = 0 if band == 'metal' else 1
        return f

    def loft(self, sections, band, band_fn=None, cap=True):
        """sections = [(y, [(x, z), ...]), ...] ; même nombre de points par section."""
        rings = [[self.bm.verts.new((x, y, z)) for (x, z) in pts] for (y, pts) in sections]
        n = len(rings[0])
        for a, b in zip(rings, rings[1:]):
            for i in range(n):
                j = (i + 1) % n
                quad = [a[i], a[j], b[j], b[i]]
                bd = band_fn(quad) if band_fn else band
                self.face(quad, bd)
        if cap:
            self.face(list(reversed(rings[0])), band)
            self.face(rings[-1], band)

    def box(self, size, center, band):
        sx, sy, sz = (v * 0.5 for v in size)
        cx, cy, cz = center
        pts = lambda y: [(cx - sx, cz - sz), (cx + sx, cz - sz), (cx + sx, cz + sz), (cx - sx, cz + sz)]
        self.loft([(cy - sy, pts(cy - sy)), (cy + sy, pts(cy + sy))], band)


def boot_profile(y):
    """Demi-largeur, bas, haut de la tige selon la position y (talon -0.15 -> pointe +0.16)."""
    heel, toe = -0.145, 0.158
    t = (y - heel) / (toe - heel)            # 0 talon -> 1 pointe
    hw = 0.050 + 0.010 * math.sin(math.pi * min(t / 0.75, 1.0))   # plus large à l'avant-pied
    if t > 0.8:
        hw *= 1.0 - ((t - 0.8) / 0.2) ** 2 * 0.55                     # pointe arrondie
    if t < 0.08:
        hw *= 0.80 + 0.20 * (t / 0.08)                                # talon arrondi
    top = 0.205 if t < 0.38 else 0.205 - (t - 0.38) / 0.62 * 0.125  # tige haute -> pointe basse
    if t > 0.85:
        top -= ((t - 0.85) / 0.15) ** 2 * 0.025
    return hw, 0.012, top


def build_mesh():
    b = Builder()
    # Chausson : sections le long du pied. Dessus avant sombre (languette / lacets).
    sections = []
    for i in range(18):
        y = -0.145 + (0.158 + 0.145) * i / 17
        hw, bottom, top = boot_profile(y)
        sections.append((y, _superellipse(0.0, (bottom + top) * 0.5, hw, (top - bottom) * 0.5)))

    def boot_band(quad):
        cy = sum(v.co.y for v in quad) / 4
        cz = sum(v.co.z for v in quad) / 4
        cx = sum(abs(v.co.x) for v in quad) / 4
        if cz > 0.06 and cx < 0.022 and -0.02 < cy < 0.12:
            return 'lace'
        return 'boot'
    b.loft(sections, 'boot', band_fn=boot_band)

    # Col rembourré en haut de la tige.
    b.loft([(-0.148, _superellipse(0.0, 0.200, 0.046, 0.007, n=12)),
            (-0.040, _superellipse(0.0, 0.200, 0.054, 0.007, n=12))], 'lace')
    # Semelle.
    b.loft([(y, _superellipse(0.0, 0.006, boot_profile(y)[0] * 0.98, 0.007, n=12, flat_bottom=False))
            for y in [-0.140 + 0.296 * i / 9 for i in range(10)]], 'sole')
    # Supports (avant, arrière) : blocs effilés vers la lame.
    for cy in (-0.095, 0.085):
        b.loft([(cy - 0.022, [(-0.016, -0.040), (0.016, -0.040), (0.020, 0.0), (-0.020, 0.0)]),
                (cy + 0.022, [(-0.016, -0.040), (0.016, -0.040), (0.020, 0.0), (-0.020, 0.0)])], 'metal')
    # Lame : profil latéral avec bas courbé (rocker) et pointe relevée.
    half = 0.0025
    prof = []
    for i in range(16):
        y = -0.150 + 0.335 * i / 15
        t = (y + 0.150) / 0.335
        bottom = -0.068 + 0.010 * (2 * t - 1) ** 4 + (0.030 * ((t - 0.85) / 0.15) ** 2 if t > 0.85 else 0.0)
        top = -0.040 + (0.010 * ((t - 0.85) / 0.15) if t > 0.85 else 0.0)
        prof.append((y, [(-half, bottom), (half, bottom), (half, top), (-half, top)]))
    b.loft(prof, 'metal')

    bmesh.ops.remove_doubles(b.bm, verts=b.bm.verts, dist=1e-6)
    bmesh.ops.recalc_face_normals(b.bm, faces=b.bm.faces)
    me = bpy.data.meshes.new(NAME)
    smooth = [f[b.smooth] == 1 for f in b.bm.faces]
    b.bm.to_mesh(me)
    b.bm.free()
    for poly, sm in zip(me.polygons, smooth):
        poly.use_smooth = sm
    if 'smooth' in me.attributes:
        me.attributes.remove(me.attributes['smooth'])
    return me


def build():
    for o in list(bpy.data.objects):
        if o.name.startswith(NAME):
            bpy.data.objects.remove(o, do_unlink=True)
    img = make_texture()

    mat = bpy.data.materials.new(NAME)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes.get('Principled BSDF')
    tex = nodes.new('ShaderNodeTexImage')
    tex.image = img
    mat.node_tree.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])

    me = build_mesh()
    me.materials.append(mat)
    obj = bpy.data.objects.new(NAME + '_mesh', me)
    bpy.context.scene.collection.objects.link(obj)

    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    # Mesh -> drawable Sollumz (matériaux convertis en shader 'default').
    bpy.ops.sollumz.converttodrawable()
    model = obj
    drawable = obj.parent or bpy.context.view_layer.objects.active
    # Matériau Blender -> matériau Sollumz (shader 'default' + texture diffuse).
    bpy.ops.object.select_all(action='DESELECT')
    model.select_set(True)
    bpy.context.view_layer.objects.active = model
    bpy.ops.sollumz.autoconvertmaterials()
    # Texture intégrée au .ydr (pas de .ytd à part).
    for m in model.data.materials:
        for n in m.node_tree.nodes:
            if n.bl_idname == 'ShaderNodeTexImage' and n.image:
                n.texture_properties.embedded = True
    drawable.name = NAME

    # Archétype dans un ytyp 'pop_iceskate'.
    bpy.ops.sollumz.createytyp()
    scene = bpy.context.scene
    ytyp = scene.ytyps[getattr(scene, 'ytyp_index', len(scene.ytyps) - 1)]
    ytyp.name = 'pop_iceskate'
    bpy.ops.object.select_all(action='DESELECT')
    drawable.select_set(True)
    bpy.context.view_layer.objects.active = drawable
    bpy.ops.sollumz.createarchetypefromselected()
    arch = ytyp.archetypes.active_item
    arch.name = NAME
    arch.texture_dictionary = ''  # texture intégrée au .ydr
    arch.lod_dist = 60.0
    print('[pop_iceskate] modèle prêt :', drawable.name, 'ytyp', ytyp.name, 'texture', img.filepath_raw)
    return drawable


if __name__ == '__main__':
    build()
