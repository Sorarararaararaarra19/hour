// Deterministic vector geometry for the approved 02-A calendar mark.
// No image dependencies; outputs opaque, antialiased RGB PNGs for Xcode.
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { fileURLToPath } from 'node:url';
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../Hour/Assets.xcassets');
const colors = {
  Standard: ['31483E', 'F7F1DF'], Rose: ['A13D60', 'F7F1DF'],
  Blue: ['4E6184', 'F7F1DF'], Ivory: ['F7F1DF', '31483E'],
  // Installed legacy alternate names remain valid across upgrades.
  Forest: ['31483E', 'F7F1DF'], Orange: ['CD8A45', 'F7F1DF'],
  Lavender: ['A18EBB', 'F7F1DF'], Teal: ['4E9793', 'F7F1DF'],
};
function roundRect(x, y, left, top, width, height, radius) {
  const dx = Math.max(Math.abs(x - left - width / 2) - width / 2 + radius, 0);
  const dy = Math.max(Math.abs(y - top - height / 2) - height / 2 + radius, 0);
  return x >= left && x <= left + width && y >= top && y <= top + height && dx * dx + dy * dy <= radius * radius;
}
function mark(x, y) {
  // Body with a hollow interior, closed header, two binding tabs.
  const outer = roundRect(x, y, 232, 258, 560, 548, 64);
  const inner = roundRect(x, y, 266, 292, 492, 480, 32);
  if (outer && !inner) return true;
  if (roundRect(x, y, 349, 210, 34, 105, 17) || roundRect(x, y, 641, 210, 34, 105, 17)) return true;
  if (x >= 256 && x <= 768 && y >= 370 && y <= 404) return true;
  const xs = [322, 466, 610], ys = [460, 617], size = 92;
  for (let row = 0; row < 2; row++) for (let col = 0; col < 3; col++) {
    if (!roundRect(x, y, xs[col], ys[row], size, size, 16)) continue;
    if (row === 0 && col === 0) return !roundRect(x, y, xs[col] + 19, ys[row] + 19, size - 38, size - 38, 3);
    return true;
  }
  return x >= 404 && x <= 477 && y >= 493 && y <= 519;
}
function crc32(data) {
  let crc = 0xffffffff;
  for (const b of data) { crc ^= b; for (let i = 0; i < 8; i++) crc = (crc >>> 1) ^ ((crc & 1) ? 0xedb88320 : 0); }
  return (crc ^ 0xffffffff) >>> 0;
}
function chunk(type, data) {
  const body = Buffer.concat([Buffer.from(type), data]), size = Buffer.alloc(4), crc = Buffer.alloc(4);
  size.writeUInt32BE(data.length); crc.writeUInt32BE(crc32(body));
  return Buffer.concat([size, body, crc]);
}
function render(size, bg, fg) {
  const raw = Buffer.alloc((size * 3 + 1) * size), rgb = hex => [0, 2, 4].map(i => parseInt(hex.slice(i, i + 2), 16));
  const back = rgb(bg), front = rgb(fg), samples = 4;
  for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) {
    let hits = 0;
    for (let sy = 0; sy < samples; sy++) for (let sx = 0; sx < samples; sx++) {
      if (mark((x + (sx + .5) / samples) * 1024 / size, (y + (sy + .5) / samples) * 1024 / size)) hits++;
    }
    const coverage = hits / (samples * samples), offset = y * (size * 3 + 1) + 1 + x * 3;
    raw.set(back.map((v, i) => Math.round(v + (front[i] - v) * coverage)), offset);
  }
  const header = Buffer.alloc(13); header.writeUInt32BE(size); header.writeUInt32BE(size, 4); header[8] = 8; header[9] = 2;
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', header), chunk('IDAT', zlib.deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]);
}
for (const [name, [bg, fg]] of Object.entries(colors)) {
  const icon = name === 'Standard' ? 'AppIcon' : 'AppIcon' + name;
  for (const [folder, filename, size, image] of [
    [icon + '.appiconset', 'AppIcon.png', 1024, { idiom: 'universal', platform: 'ios', size: '1024x1024' }],
    ['IconPreview' + name + '.imageset', 'Preview.png', 180, { idiom: 'universal' }],
  ]) {
    const dir = path.join(root, folder); fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(path.join(dir, filename), render(size, bg, fg));
    fs.writeFileSync(path.join(dir, 'Contents.json'), JSON.stringify({ images: [{ filename, ...image }], info: { author: 'xcode', version: 1 } }, null, 2) + '\n');
  }
}
console.log('Generated four selectable calendar icons and compatible legacy alternate resources.');
