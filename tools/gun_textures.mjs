// Packs a Meshy gun GLB for the game: 4K colour map, 2K normal and metal/rough maps,
// all WebP inside the GLB (Godot pulls them out as <gun>_N.webp), emission dropped.
//   cd /tmp/gt && npm i @gltf-transform/core @gltf-transform/extensions @gltf-transform/functions sharp
//   cp tools/gun_textures.mjs /tmp/gt/ && node /tmp/gt/gun_textures.mjs in.glb assets/weapons/<id>.glb
// Then delete the old assets/weapons/<id>_N.webp(.import), run godot --headless --import,
// python3 tools/vram_textures.py assets/weapons, and import again.
// The 4K repaints (Meshy retexture, meshy-6, texture_resolution 4k, original UVs, the
// gun's own Meshy render as the style image) are made by
// /mnt/project-files/art/meshy/weapons/hd/retexture_all.py.
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS, EXTTextureWebP } from '@gltf-transform/extensions';
import { prune } from '@gltf-transform/functions';
import sharp from 'sharp';

const [inp, out, colour = '4096', other = '2048', quality = '92'] = process.argv.slice(2);
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const doc = await io.read(inp);
for (const m of doc.getRoot().listMaterials()) {
  m.setEmissiveTexture(null);
  m.setEmissiveFactor([0, 0, 0]);
}
await doc.transform(prune());
doc.createExtension(EXTTextureWebP).setRequired(true);
const colours = new Set(doc.getRoot().listMaterials().map((m) => m.getBaseColorTexture()));
for (const t of doc.getRoot().listTextures()) {
  const max = colours.has(t) ? +colour : +other;
  let img = sharp(Buffer.from(t.getImage()));
  const meta = await img.metadata();
  if (meta.width > max) img = img.resize(max, max);
  t.setImage(new Uint8Array(await img.webp({ quality: +quality }).toBuffer())).setMimeType('image/webp');
}
await io.write(out, doc);
