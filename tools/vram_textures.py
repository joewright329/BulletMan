#!/usr/bin/env python3
"""GPU (VRAM) compression for every 3D texture, so the game downloads smaller and uses
far less graphics memory (lossless textures sit in memory uncompressed, 4-8x bigger).

  python3 tools/vram_textures.py            # the usual 3D asset folders
  python3 tools/vram_textures.py DIR...     # just these

- Textures pulled out of .glb models: the model's normal map gets Godot's normal-map
  compression (StandardMaterial3D rebuilds it); the rest get plain compression.
- Map surfaces (assets/textures/<set>/<name>.jpg + <name>_n.png, drawn by
  shaders/real_world.gdshader, which reads the normal's .xyz): normals use high-quality
  compression that keeps all three channels.
- Leaves UI and effects textures alone. Safe to run again: only changes what differs.
tools/build_release.sh runs it before every build, so new maps and models are covered.
"""
import glob, json, os, re, struct, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
DIRS = ['assets/characters', 'assets/weapons', 'assets/models', 'assets/props', 'assets/textures']
IMG = ('.jpg', '.jpeg', '.png', '.webp')


def set_params(path, normal_map, high_quality=None, mipmaps=False):
    s = open(path).read()
    if not re.search(r'^importer="texture"', s, re.M):
        return False
    t = re.sub(r'^compress/mode=\d+', 'compress/mode=2', s, flags=re.M)
    t = re.sub(r'^compress/normal_map=\d+', 'compress/normal_map=%d' % normal_map, t, flags=re.M)
    t = re.sub(r'^detect_3d/compress_to=\d+', 'detect_3d/compress_to=0', t, flags=re.M)
    if mipmaps:
        # Smaller copies for far away: without them every wall and floor shimmers and
        # sparkles as you move (Joe 2026-12-20: "all of the walls seem to flicker").
        t = re.sub(r'^mipmaps/generate=\w+', 'mipmaps/generate=true', t, flags=re.M)
    if high_quality is not None:
        t = re.sub(r'^compress/high_quality=\w+', 'compress/high_quality=%s' % ('true' if high_quality else 'false'), t, flags=re.M)
    if t != s:
        open(path, 'w').write(t)
        return True
    return False


def glb_normals(glb):
    """Image indexes and names the model uses as normal maps, and all its image names."""
    f = open(glb, 'rb').read()
    if f[:4] != b'glTF':
        return None
    l = struct.unpack('<I', f[12:16])[0]
    j = json.loads(f[20:20 + l])
    texs = j.get('textures', [])
    normal = set()
    for m in j.get('materials', []):
        nt = m.get('normalTexture')
        if nt is not None and nt['index'] < len(texs):
            t = texs[nt['index']]
            normal.add(t.get('source', t.get('extensions', {}).get('EXT_texture_webp', {}).get('source')))
    return normal, [im.get('name') or str(i) for i, im in enumerate(j.get('images', []))]


def main(dirs):
    changed = 0
    done = set()
    for d in dirs:
        d = os.path.join(ROOT, d)
        # 1. textures extracted from models: <model>_<image name or index>.<ext>
        for glb in glob.glob(os.path.join(d, '**', '*.glb'), recursive=True):
            info = glb_normals(glb)
            if info is None:
                continue
            normal, names = info
            base = os.path.splitext(glb)[0]
            for i, name in enumerate(names):
                for key in {name, str(i)}:
                    for imp in glob.glob(glob.escape(base + '_' + key) + '.*.import'):
                        if imp in done:
                            continue
                        done.add(imp)
                        changed += set_params(imp, 1 if i in normal else 2)
        # 2. everything else: plain textures (map surfaces, decals)
        for imp in glob.glob(os.path.join(d, '**', '*.import'), recursive=True):
            if imp in done or not imp[:-7].lower().endswith(IMG):
                continue
            stem = os.path.splitext(os.path.basename(imp[:-7]))[0]
            # map surfaces, trim, decals and backdrops are seen from afar: mipmap them
            # (the sky is one panorama, always at the same distance: no need)
            mips = '/sky/' not in imp.replace(os.sep, '/')
            if stem.endswith('_n'):
                changed += set_params(imp, 2, high_quality=True, mipmaps=mips)
            else:
                changed += set_params(imp, 2, mipmaps=mips)
    print('vram_textures: %d import settings changed' % changed)


if __name__ == '__main__':
    main(sys.argv[1:] or DIRS)
