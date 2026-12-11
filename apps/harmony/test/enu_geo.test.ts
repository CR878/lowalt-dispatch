import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  DEMO_ANCHOR,
  demoAnchorSelfCheck,
  enuToImagePixel,
  enuToLngLat,
  lngLatToEnu,
  OFFLINE_IMAGE_BOUNDS,
  OFFLINE_IMAGE_REGISTERED,
  routeLeavesOfflineImage
} from './.generated/common/EnuGeo.ts';

function assert(condition: boolean, message: string): void {
  if (!condition) {
    throw new Error(message);
  }
}

const root = dirname(fileURLToPath(import.meta.url));
const bounds = JSON.parse(readFileSync(join(root, '../entry/src/main/resources/rawfile/geomap/bounds.json'), 'utf8')) as {
  west: number;
  south: number;
  east: number;
  north: number;
  registered: boolean;
};

assert(demoAnchorSelfCheck(), 'demo anchor self-check');
assert(DEMO_ANCHOR[0] === 121.4737 && DEMO_ANCHOR[1] === 31.2304, 'shanghai anchor, not shenzhen bay');
assert(DEMO_ANCHOR[0] > 120 && DEMO_ANCHOR[0] < 123, 'anchor longitude stays in the shanghai band');
assert(DEMO_ANCHOR[1] > 30 && DEMO_ANCHOR[1] < 32, 'anchor latitude stays in the shanghai band');

const samples: number[][] = [
  [0, 0, 121.473700, 31.230400],
  [150, 150, 121.475276, 31.231747],
  [3000, 3000, 121.505216, 31.257349]
];
for (let i = 0; i < samples.length; i++) {
  const row = samples[i];
  const ll = enuToLngLat([row[0], row[1]]);
  assert(ll[0].toFixed(6) === row[2].toFixed(6), 'lng ' + String(row[0]));
  assert(ll[1].toFixed(6) === row[3].toFixed(6), 'lat ' + String(row[1]));
  const back = lngLatToEnu(ll);
  assert(Math.abs(back[0] - row[0]) < 0.02 && Math.abs(back[1] - row[1]) < 0.02, 'round trip ' + String(row[0]));
}

assert(OFFLINE_IMAGE_REGISTERED === true, 'offline image is registered for display');
assert(bounds.registered === true, 'bounds.json registered');
assert(bounds.west === OFFLINE_IMAGE_BOUNDS.west, 'west matches bounds.json');
assert(bounds.east === OFFLINE_IMAGE_BOUNDS.east, 'east matches bounds.json');
assert(bounds.south === OFFLINE_IMAGE_BOUNDS.south, 'south matches bounds.json');
assert(bounds.north === OFFLINE_IMAGE_BOUNDS.north, 'north matches bounds.json');

const origin = enuToImagePixel(0, 0, OFFLINE_IMAGE_BOUNDS, 1280, 1280);
const far = enuToImagePixel(3000, 3000, OFFLINE_IMAGE_BOUNDS, 1280, 1280);
assert(origin[0] > 0 && origin[0] < 1280 && origin[1] > 0 && origin[1] < 1280, 'anchor pixel inside offline image');
assert(far[0] > origin[0] && far[1] < origin[1], 'east-north is right and up on the image');
assert(far[0] < 1280 && far[1] > 0, '3000 m corner stays inside the image');

const places: number[][] = [
  [121.50, 31.24],
  [115.84, 28.76],
  [113.93, 22.48]
];
for (let i = 0; i < places.length; i++) {
  const original = places[i];
  const back = enuToLngLat(lngLatToEnu(original));
  assert(Math.abs(back[0] - original[0]) < 1e-9 && Math.abs(back[1] - original[1]) < 1e-9,
    'lngLat round trip ' + String(original[0]));
}
const nanchang = lngLatToEnu([115.84, 28.76]);
const shanghai = lngLatToEnu([121.49, 31.24]);
assert(routeLeavesOfflineImage([nanchang]), 'nanchang leaves the offline image');
assert(!routeLeavesOfflineImage([shanghai]), 'a point inside the image stays covered');

console.log('enu geo tests passed');
