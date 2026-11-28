// Cells in the two production atlases. The images are decoded once for all players and previews.
import sceneryUrl from "./art/scenery.webp";
import spriteUrl from "./art/sprites.webp";
import terrainUrl from "./art/terrain.webp";

async function decode(url: string) {
  const image = new Image();
  image.src = url;
  await image.decode();
  return image;
}
const [scenery, sprites, terrain] = await Promise.all([
  decode(sceneryUrl),
  decode(spriteUrl),
  decode(terrainUrl),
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

export function explorer(c: Context, frame: number, size: number) {
  c.drawImage(sprites, frame * 96, 0, 96, 96, 0, 0, size, size);
}

// Bounds exclude the transparent padding in the prop row.
const props = {
  fir: [12, 97, 72, 94],
  courier: [97, 115, 94, 58],
  chest: [193, 117, 94, 54],
  crystal: [300, 97, 72, 94],
  compass: [0, 192, 96, 96],
  crate: [96, 192, 96, 96],
  panel: [192, 192, 96, 96],
  marble: [288, 192, 96, 96],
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
