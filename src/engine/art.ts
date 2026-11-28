import type { Costume } from "./engine";
import explorerUrl from "./art/explorer.svg?url";
import courierUrl from "./art/courier.svg?url";
import sceneryUrl from "./art/scenery.webp";
import spriteUrl from "./art/sprites.webp";
import terrainUrl from "./art/terrain.webp";

async function decode(url: string) {
  const image = new Image();
  image.src = url;
  await image.decode();
  return image;
}
const [scenery, sprites, terrain, explorerSheet, courierSheet] = await Promise.all([
  decode(sceneryUrl),
  decode(spriteUrl),
  decode(terrainUrl),
  decode(explorerUrl),
  decode(courierUrl),
]);
const stages = [
  "valley",
  "parquet",
  "coast",
  "hall",
  "reef",
  "studio",
  "draft",
  "ridge",
  "clearing",
  "slate",
  "roof",
  "cave",
  "cabin",
] as const;
export type StageArt = (typeof stages)[number];
type Context = CanvasRenderingContext2D;

export function backdrop(c: Context, name: StageArt, x = 0, y = 0, w = 160, h = 100) {
  const cell = stages.indexOf(name);
  c.drawImage(scenery, (cell % 4) * 320, Math.floor(cell / 4) * 200, 320, 200, x, y, w, h);
}

const samples = new Map<StageArt, Uint8ClampedArray>();
export function texture(name: StageArt) {
  const cached = samples.get(name);
  if (cached) return cached;
  const cv = document.createElement("canvas");
  cv.width = 160;
  cv.height = 100;
  const c = cv.getContext("2d")!;
  backdrop(c, name);
  const pixels = c.getImageData(0, 0, cv.width, cv.height).data;
  samples.set(name, pixels);
  return pixels;
}

const headwear = { runner: 0, director: 1, knight: 2 };
const bodyBob = [0, 1.6, -0.2, -1.3];

export function explorer(c: Context, frame: number, size: number, costume: Costume) {
  const pose = Math.round(frame * 2) % 8;
  c.drawImage(explorerSheet, pose * 96, 0, 96, 96, 0, 0, size, size);
  if (costume !== "plain") {
    const y = bodyBob[pose % 4] * size / 96;
    c.drawImage(explorerSheet, headwear[costume] * 96, 96, 96, 96, 0, y, size, size);
  }
}

export function courierTorso(c: Context) {
  c.drawImage(courierSheet, 0, 0, 192, 106, -7, -5.5, 19.2, 10.6);
}

// Both vector pieces face right. The boot pivots at its heel.
export function courierBoot(c: Context, lift: number) {
  c.drawImage(courierSheet, 200, 10, 37, 26, -1.35, -1.38, 4.1 - 0.45 * lift, 2.76);
}

export function courierTrouser(c: Context, length: number, calf: boolean) {
  const width = calf ? 2.0 : 2.85;
  c.drawImage(courierSheet, 200, calf ? 76 : 46, 37, 23, -0.45, -width / 2, length + 0.9, width);
}

// Bounds exclude the transparent padding in the prop row.
const props = {
  fir: [12, 1, 72, 94],
  chest: [193, 21, 94, 54],
  crystal: [300, 1, 72, 94],
  compass: [0, 96, 96, 96],
  crate: [96, 96, 96, 96],
  panel: [192, 96, 96, 96],
  marble: [288, 96, 96, 96],
} satisfies Record<string, [number, number, number, number]>;
export function prop(c: Context, name: keyof typeof props, x: number, y: number, w: number, h: number) {
  const [sx, sy, sw, sh] = props[name];
  c.drawImage(sprites, sx, sy, sw, sh, x, y, w, h);
}

export function terrainTile(c: Context, cell: number, x: number, y: number, w: number, h: number) {
  c.drawImage(terrain, (cell % 2) * 128, Math.floor(cell / 2) * 128, 128, 128, x, y, w, h);
}

export function studioFloor(c: Context, y: number) {
  c.drawImage(scenery, 320, 353, 320, 47, 0, y, 160, 100 - y);
}
