"""Prepare the Olentrix "Mirror Park Christmas" map for a Legion Square only install.

The map is NOT stored in this repository (licence: no re-uploading or sharing). The
"Install Legion Christmas map" workflow downloads the official release on the runner, runs
this script, then uploads the result straight to the server.

Usage: python3 prepare_legion.py <furnished folder> <output folder> [--full] [--mirror]

--market:      only the props around the Mirror Park rink + a layout file (pop_layout.json)
               that pop_xmasmarket uses to rebuild that corner anywhere (rink, skate hire,
               cabins, trees, lights).
--mirror:      Mirror Park Christmas market + Legion Square (to compare both places).
--mirror-only: Mirror Park Christmas market only.
Both: every resource of [olentrix_mirror_park_christmas] untouched, except Olentrix's own
skating system (olentrix_mpc_skating): pop_iceskate runs the rink.

Output resources:
  olentrix_mpc_legion, _life, _neon, _gorilla, _coaster  (Legion Square; the coaster also
                                                 closes the openings of its tunnel in the square)
  olentrix_mpc_houses, olentrix_mpc_coaster     (required by Legion / by its coaster)
  olentrix_mpc_market                           (prop library only: Mirror Park ymaps, the
                                                 occluders and the Ferris wheel script are
                                                 removed; unless --full, only the models
                                                 Legion uses are kept)
"""
import glob
import os
import re
import shutil
import struct
import sys
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import patch_ui  # noqa: E402  (AllSide look + French texts)

LEGION = ['olentrix_mpc_legion', 'olentrix_mpc_legion_life', 'olentrix_mpc_legion_neon',
          'olentrix_mpc_legion_gorilla', 'olentrix_mpc_legion_coaster']
MODEL_EXT = ('.ydr', '.ytyp', '.ydd', '.ycd', '.yft', '.ybn')


def joaat(s):
    h = 0
    for c in s.lower().encode():
        h = (h + c) & 0xffffffff
        h = (h + (h << 10)) & 0xffffffff
        h ^= h >> 6
    h = (h + (h << 3)) & 0xffffffff
    h ^= h >> 11
    return (h + (h << 15)) & 0xffffffff


def find_dir(root, name):
    for path, dirs, _ in os.walk(root):
        if name in dirs:
            return os.path.join(path, name)
    sys.exit('missing resource: ' + name)


def rsc_body(path):
    data = open(path, 'rb').read()
    return zlib.decompress(data[16:], -15) if data[:4] == b'RSC7' else data


SKIP = {'olentrix_mpc_skating'}  # replaced by pop_iceskate


def mirror_park(src, out, legion):
    root = find_dir(src, '[olentrix_mirror_park_christmas]')
    for name in sorted(os.listdir(root)):
        if os.path.isdir(os.path.join(root, name)) and name not in SKIP:
            shutil.copytree(os.path.join(root, name), os.path.join(out, name), dirs_exist_ok=True)
    if legion:
        for name in ['olentrix_mpc_houses'] + LEGION:
            shutil.copytree(find_dir(src, name), os.path.join(out, name), dirs_exist_ok=True)


RINK = (1357.5, -776.1, 66.17)   # Mirror Park rink origin (xv_rink entity)
LAYOUT_RADIUS = 45.0
LAYOUT_SKIP = ('xv_lod_', 'xv_cpock', 'xv_pfence', 'xv_w_gravel', 'xv_medallion', 'xv_cpost', 'xv_lpost')


def market_layout(stream):
    """Props placed around the Mirror Park rink, relative to the rink (x, y, z, heading)."""
    import json
    import math
    names = {os.path.splitext(f)[0] for f in os.listdir(stream) if f.endswith(('.ydr', '.yft', '.ydd'))}
    by_hash = {joaat(n): n for n in names}
    seen, out = set(), []
    for ymap in sorted(glob.glob(os.path.join(glob.escape(stream), 'olentrix_mpc_market_*.ymap'))):
        b = rsc_body(ymap)
        for i in range(0, len(b) - 0x48, 4):
            name = by_hash.get(struct.unpack_from('<I', b, i)[0])
            if not name or name.startswith(LAYOUT_SKIP):
                continue
            x, y, z = struct.unpack_from('<fff', b, i + 0x18)
            if not (1200 < x < 1600 and -900 < y < -600 and 40 < z < 120):
                continue
            if math.hypot(x - RINK[0], y - RINK[1]) > LAYOUT_RADIUS:
                continue
            qx, qy, qz, qw = struct.unpack_from('<ffff', b, i + 0x28)
            # ymap entity rotations are stored inverted: heading = -yaw
            yaw = math.degrees(math.atan2(2 * (qw * qz + qx * qy), 1 - 2 * (qy * qy + qz * qz)))
            key = (name, round(x, 2), round(y, 2), round(z, 2))
            if key in seen:
                continue
            seen.add(key)
            out.append({'m': name, 'x': round(x - RINK[0], 3), 'y': round(y - RINK[1], 3),
                        'z': round(z - RINK[2], 3), 'h': round((-yaw) % 360.0, 2)})
    return out


def market_only(src, out):
    import json
    market_src = find_dir(src, 'olentrix_mpc_market')
    market = os.path.join(out, 'olentrix_mpc_market')
    shutil.copytree(market_src, market, dirs_exist_ok=True)
    stream = os.path.join(market, 'stream')
    layout = market_layout(stream)
    keep = {e['m'] for e in layout}
    hashes = [struct.pack('<I', joaat(n)) for n in keep]
    for f in os.listdir(stream):
        base, ext = os.path.splitext(f)
        if ext == '.ytyp' and base not in keep and any(h in rsc_body(os.path.join(stream, f)) for h in hashes):
            keep.add(base)
    for f in os.listdir(stream):
        base, ext = os.path.splitext(f)
        if ext == '.ymap' or (ext in MODEL_EXT and base not in keep):
            os.remove(os.path.join(stream, f))
    if os.path.exists(os.path.join(market, 'client.lua')):
        os.remove(os.path.join(market, 'client.lua'))
    json.dump(layout, open(os.path.join(market, 'pop_layout.json'), 'w'), separators=(',', ':'))
    manifest = os.path.join(market, 'fxmanifest.lua')
    lines = []
    for line in open(manifest, encoding='utf-8').read().splitlines():
        if re.match(r"\s*client_script\s+'client\.lua'", line):
            continue
        m = re.search(r"stream/([^'\"]+)\.ytyp", line)
        if m and not os.path.exists(os.path.join(stream, m.group(1) + '.ytyp')):
            continue
        lines.append(line)
    lines.append("files { 'pop_layout.json' } -- POP: layout for pop_xmasmarket")
    open(manifest, 'w', encoding='utf-8').write('\n'.join(lines) + '\n')
    size = sum(os.path.getsize(os.path.join(p, f)) for p, _, fs in os.walk(out) for f in fs)
    print('Market props: %d placements, %d models, total size: %d MB' % (len(layout), len(keep), size // 1_000_000))


def main():
    src, out = sys.argv[1], sys.argv[2]
    full = '--full' in sys.argv
    os.makedirs(out, exist_ok=True)
    if '--market' in sys.argv:
        market_only(src, out)
        return
    if '--mirror' in sys.argv or '--mirror-only' in sys.argv:
        legion = '--mirror' in sys.argv
        mirror_park(src, out, legion)
        size = sum(os.path.getsize(os.path.join(p, f)) for p, _, fs in os.walk(out) for f in fs)
        print('Mirror Park%s, total size: %d MB' % (' + Legion' if legion else '', size // 1_000_000))
        patch_ui.patch(out)
        return

    legion_dirs = []
    for name in LEGION:
        d = find_dir(src, name)
        legion_dirs.append(d)
        shutil.copytree(d, os.path.join(out, name), dirs_exist_ok=True)
    for dep in ('olentrix_mpc_houses', 'olentrix_mpc_coaster'):
        shutil.copytree(find_dir(src, dep), os.path.join(out, dep), dirs_exist_ok=True)

    market_src = find_dir(src, 'olentrix_mpc_market')
    market = os.path.join(out, 'olentrix_mpc_market')
    shutil.copytree(market_src, market, dirs_exist_ok=True)
    stream = os.path.join(market, 'stream')

    # Mirror Park placements and the Ferris wheel script go: only the props stay.
    for f in glob.glob(os.path.join(glob.escape(stream), '*.ymap')):
        os.remove(f)
    if os.path.exists(os.path.join(market, 'client.lua')):
        os.remove(os.path.join(market, 'client.lua'))

    keep = None
    if not full:
        blob = b''
        text = ''
        for d in legion_dirs:
            e = glob.escape(d)
            for f in glob.glob(os.path.join(e, 'stream', '*.ymap')) + glob.glob(os.path.join(e, 'stream', '*.ytyp')):
                blob += rsc_body(f)
            for f in glob.glob(os.path.join(e, '*.lua')) + glob.glob(os.path.join(e, '*.json')):
                text += open(f, errors='ignore').read().lower()
        names = {os.path.splitext(f)[0] for f in os.listdir(stream) if f.endswith(MODEL_EXT)}
        keep = {n for n in names if struct.pack('<I', joaat(n)) in blob or n.lower() in text}
        # Some archetypes live in a shared .ytyp (e.g. xv_rink_ice in xv_lod.ytyp): keep every
        # .ytyp that defines one of the kept models.
        hashes = [struct.pack('<I', joaat(n)) for n in keep]
        for f in os.listdir(stream):
            base, ext = os.path.splitext(f)
            if ext == '.ytyp' and base not in keep:
                body = rsc_body(os.path.join(stream, f))
                if any(h in body for h in hashes):
                    keep.add(base)
        for f in os.listdir(stream):
            base, ext = os.path.splitext(f)
            if ext in MODEL_EXT and base not in keep:
                os.remove(os.path.join(stream, f))

    manifest = os.path.join(market, 'fxmanifest.lua')
    lines = []
    for line in open(manifest, encoding='utf-8').read().splitlines():
        if re.match(r"\s*client_script\s+'client\.lua'", line):
            continue
        m = re.search(r"stream/([^'\"]+)\.ytyp", line)
        if m and not os.path.exists(os.path.join(stream, m.group(1) + '.ytyp')):
            continue
        lines.append(line)
    open(manifest, 'w', encoding='utf-8').write('\n'.join(lines) + '\n')

    size = sum(os.path.getsize(os.path.join(p, f)) for p, _, fs in os.walk(out) for f in fs)
    patch_ui.patch(out)
    print('market models kept:', 'all' if keep is None else len(keep))
    print('total size: %d MB' % (size // 1_000_000))


if __name__ == '__main__':
    main()
