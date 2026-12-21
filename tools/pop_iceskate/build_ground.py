"""pop_iceskate : sol du marché de Noël (pavés gris, bordure en pierre) + export natif Sollumz.

Dans Blender (Sollumz installé) : Fichier > Nouveau > Général, onglet Scripting > Ouvrir ce
fichier > bouton ▶. Le script :
  1. construit une dalle plate de SIZE_X x SIZE_Y m (dessus à +3 cm) avec une bordure ;
  2. peint deux textures (pavés 4 m x 4 m répétés, pierre de bordure) en DDS ;
  3. en fait un drawable Sollumz + un ytyp (pop_iceskate_ground) ;
  4. exporte en natif dans <dossier du script>/export_ground (rapport dans rapport.txt).

Le sol n'a pas de collision : les joueurs marchent sur le sol du jeu, 3 cm dessous. Il cache
le marquage du parking. pop_iceskate le pose au centre du marché (Config.Market.ground).
"""
import os
import struct
import sys
import traceback

import bmesh
import bpy
import numpy as np

NAME = 'pop_iceskate_ground'
YTYP = 'pop_iceskate_ground'
SIZE_X, SIZE_Y = 92.0, 64.0   # m
TOP = 0.03                    # dessus de la dalle au-dessus du sol du jeu (m)
SKIRT = 0.35                  # la bordure descend dans le sol (cache les pentes légères)
CURB = 0.8                    # largeur de la bordure (m)
TILE = 4.0                    # une texture de pavés = 4 m x 4 m
TEX = 1024


def _script_dir():
    for t in bpy.data.texts:
        if t.filepath and os.path.basename(t.filepath).startswith('build_ground'):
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


def paint_pavers(n=TEX):
    """Pavés gris-bleu en quinconce (25 x 12,5 cm), joints sombres, légère neige dans les joints."""
    rng = np.random.default_rng(11)
    cols, rows = 16, 32                 # 4 m / 25 cm, 4 m / 12,5 cm
    pw, ph = n // cols, n // rows
    img = np.zeros((n, n, 3), np.float32)
    yy, xx = np.mgrid[0:n, 0:n]
    r = yy // ph
    shift = (r % 2) * (pw // 2)
    c = ((xx + shift) // pw) % cols
    lx = (xx + shift) % pw
    ly = yy % ph
    tone = rng.uniform(0.80, 1.15, (rows, cols)).astype(np.float32)
    hue = rng.uniform(-0.03, 0.03, (rows, cols)).astype(np.float32)
    t = tone[r, c]
    base = np.stack([0.33 * t - hue[r, c], 0.34 * t, 0.37 * t + hue[r, c]], -1)
    grain = rng.standard_normal((n, n)).astype(np.float32) * 0.018
    img = base + grain[..., None]
    edge = np.minimum(np.minimum(lx, pw - 1 - lx), np.minimum(ly, ph - 1 - ly)).astype(np.float32)
    bevel = np.clip(edge / 4.0, 0, 1)
    img *= (0.72 + 0.28 * bevel)[..., None]
    joint = edge < 2
    img[joint] = np.array([0.40, 0.41, 0.43])
    return np.clip(img, 0, 1)


def paint_stone(n=256):
    rng = np.random.default_rng(5)
    g = 0.22 + rng.standard_normal((n, n)).astype(np.float32) * 0.02
    k = np.kron(rng.standard_normal((n // 16, n // 16)).astype(np.float32), np.ones((16, 16), np.float32)) * 0.015
    g = g + k
    return np.clip(np.stack([g, g * 1.02, g * 1.05], -1), 0, 1)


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




def texture(out_dir, name, rgb):
    path = os.path.join(out_dir, name + '.dds')
    write_dds_bgra(path, rgb)
    old = bpy.data.images.get(name)
    if old:
        bpy.data.images.remove(old)
    img = bpy.data.images.load(path)
    img.name = name
    return img


def material(name, img):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    # By type, not by name: a French Blender names the node "BSDF guidé".
    bsdf = next((n for n in nodes if n.type == 'BSDF_PRINCIPLED'), None) or nodes.new('ShaderNodeBsdfPrincipled')
    out = next((n for n in nodes if n.type == 'OUTPUT_MATERIAL'), None) or nodes.new('ShaderNodeOutputMaterial')
    if not out.inputs['Surface'].is_linked:
        mat.node_tree.links.new(bsdf.outputs['BSDF'], out.inputs['Surface'])
    node = nodes.new('ShaderNodeTexImage')
    node.image = img
    mat.node_tree.links.new(node.outputs['Color'], bsdf.inputs['Base Color'])
    return mat


def build_mesh():
    """Dessus pavé (matériau 0) + bordure : dessus et flancs (matériau 1)."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new('UVMap')
    hx, hy = SIZE_X / 2, SIZE_Y / 2
    ix, iy = hx - CURB, hy - CURB

    def quad(pts, uvs, mat):
        vs = [bm.verts.new(p) for p in pts]
        f = bm.faces.new(vs)
        f.material_index = mat
        for loop, u in zip(f.loops, uvs):
            loop[uv].uv = u
        return f

    # dessus pavé, découpé en carreaux de TILE m (UV répétés, sommets pas trop éloignés)
    nx, ny = int(round(2 * ix / TILE)), int(round(2 * iy / TILE))
    for i in range(nx):
        for j in range(ny):
            x0, x1 = -ix + 2 * ix * i / nx, -ix + 2 * ix * (i + 1) / nx
            y0, y1 = -iy + 2 * iy * j / ny, -iy + 2 * iy * (j + 1) / ny
            quad([(x0, y0, TOP), (x1, y0, TOP), (x1, y1, TOP), (x0, y1, TOP)],
                 [(x0 / TILE, y0 / TILE), (x1 / TILE, y0 / TILE), (x1 / TILE, y1 / TILE), (x0 / TILE, y1 / TILE)], 0)

    # bordure : 4 bandes sur le dessus + flancs extérieurs qui descendent dans le sol
    z = TOP + 0.04
    s = 1.0 / 4.0
    bands = [
        [(-hx, -hy), (hx, -hy), (ix, -iy), (-ix, -iy)],
        [(hx, -hy), (hx, hy), (ix, iy), (ix, -iy)],
        [(hx, hy), (-hx, hy), (-ix, iy), (ix, iy)],
        [(-hx, hy), (-hx, -hy), (-ix, -iy), (-ix, iy)],
    ]
    for b in bands:
        quad([(x, y, z) for x, y in b], [(x * s, y * s) for x, y in b], 1)
    corners = [(-hx, -hy), (hx, -hy), (hx, hy), (-hx, hy)]
    for k in range(4):
        (x0, y0), (x1, y1) = corners[k], corners[(k + 1) % 4]
        L = ((x1 - x0) ** 2 + (y1 - y0) ** 2) ** 0.5
        quad([(x0, y0, -SKIRT), (x1, y1, -SKIRT), (x1, y1, z), (x0, y0, z)],
             [(0, 0), (L * s, 0), (L * s, 0.1), (0, 0.1)], 1)
    # petit ressaut intérieur entre bordure et pavés
    inner = [(-ix, -iy), (ix, -iy), (ix, iy), (-ix, iy)]
    for k in range(4):
        (x0, y0), (x1, y1) = inner[k], inner[(k + 1) % 4]
        L = ((x1 - x0) ** 2 + (y1 - y0) ** 2) ** 0.5
        quad([(x1, y1, TOP), (x0, y0, TOP), (x0, y0, z), (x1, y1, z)],
             [(L * s, 0), (0, 0), (0, 0.02), (L * s, 0.02)], 1)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(NAME)
    bm.to_mesh(me)
    bm.free()
    return me


def sollumz_modules():
    """Find Sollumz whatever its install (classic add-on or Blender extension), enable it."""
    import addon_utils

    def loaded():
        for m in list(sys.modules):
            if 'sollumz' in m.lower() and m + '.sollumz_preferences' in sys.modules:
                return m
        return None

    name = loaded()
    if name is None:
        for key in list(bpy.context.preferences.addons.keys()):
            if 'sollumz' in key.lower():
                name = key
        for mod in addon_utils.modules(refresh=True):
            if name is None and 'sollumz' in mod.__name__.lower():
                name = mod.__name__
        if name is None:
            raise RuntimeError("Sollumz introuvable : installe-le et active-le (Edition > Préférences > "
                               "Extensions / Add-ons), puis relance le script.")
        addon_utils.enable(name, default_set=True, persistent=True)
        name = loaded() or name
    return name, sys.modules.get(name + '.sollumz_preferences'), sys.modules.get(name + '.dependencies')


def build(out_dir):
    for o in list(bpy.data.objects):
        if o.name.startswith(NAME):
            bpy.data.objects.remove(o, do_unlink=True)
    os.makedirs(out_dir, exist_ok=True)
    pav = material(NAME + '_pavers', texture(out_dir, NAME + '_pavers', paint_pavers()))
    stone = material(NAME + '_stone', texture(out_dir, NAME + '_stone', paint_stone()))
    me = build_mesh()
    me.materials.append(pav)
    me.materials.append(stone)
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
        if scene.ytyps[i].name == YTYP:
            scene.ytyps.remove(i)
    bpy.ops.sollumz.createytyp()
    ytyp = scene.ytyps[getattr(scene, 'ytyp_index', len(scene.ytyps) - 1)]
    ytyp.name = YTYP
    bpy.ops.object.select_all(action='DESELECT')
    drawable.select_set(True)
    bpy.context.view_layer.objects.active = drawable
    bpy.ops.sollumz.createarchetypefromselected()
    arch = ytyp.archetypes.active_item
    arch.name = NAME
    arch.texture_dictionary = ''
    arch.lod_dist = 300.0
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
    out = os.path.join(base, 'export_ground')
    os.makedirs(out, exist_ok=True)
    LINES.clear()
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
    print('[pop_iceskate] rapport : ' + os.path.join(out, 'rapport.txt'))


if __name__ == '__main__':
    main()
