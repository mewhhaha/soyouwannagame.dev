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

// Chrome can report an SVG as decoded and still paint nothing, or only part of it, on the first
// draws. Sprites are baked and cached on first use, so rasterize each vector sheet up front and
// wait until two paints in a row agree.
async function rasterize(image: HTMLImageElement, scale = 2) {
  const cv = document.createElement("canvas");
  cv.width = image.naturalWidth * scale;
  cv.height = image.naturalHeight * scale;
  const c = cv.getContext("2d", { willReadFrequently: true })!;
  let last = -1;
  for (let tries = 0; tries < 120; tries++) {
    c.clearRect(0, 0, cv.width, cv.height);
    c.drawImage(image, 0, 0, cv.width, cv.height);
    const pixels = c.getImageData(0, 0, cv.width, cv.height).data;
    let painted = 0;
    for (let i = 3; i < pixels.length; i += 16) if (pixels[i]) painted++;
    if (painted && painted === last) return cv;
    last = painted;
    await new Promise((r) => setTimeout(r, 16));
  }
  return cv;
}

let scenery!: HTMLImageElement;
let sprites!: HTMLImageElement;
let terrain!: HTMLImageElement;
let explorerSheet!: HTMLCanvasElement;
let courierSheet!: HTMLCanvasElement;
let artLoaded = false;
let artPromise: Promise<void> | undefined;

export function isArtReady() {
  return artLoaded;
}

export function loadArt(): Promise<void> {
  if (artLoaded) return Promise.resolve();
  return (artPromise ??= Promise.all([
    decode(sceneryUrl),
    decode(spriteUrl),
    decode(terrainUrl),
    decode(explorerUrl).then((img) => rasterize(img)),
    decode(courierUrl).then((img) => rasterize(img, 4)),
  ]).then(([sc, sp, te, ex, co]) => {
    scenery = sc;
    sprites = sp;
    terrain = te;
    explorerSheet = ex;
    courierSheet = co;
    artLoaded = true;
  }));
}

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
  "armoury",
] as const;
export type StageArt = (typeof stages)[number];
type Context = CanvasRenderingContext2D;

export function backdrop(c: Context, name: StageArt, x = 0, y = 0, w = 160, h = 100) {
  const cell = stages.indexOf(name);
  c.save();
  c.imageSmoothingEnabled = true;
  c.drawImage(scenery, (cell % 4) * 480, Math.floor(cell / 4) * 300, 480, 300, x, y, w, h);
  c.restore();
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
  // A read before the scenery has painted comes back empty; only remember a real one.
  if (pixels.some((v, i) => i % 4 === 3 && v)) samples.set(name, pixels);
  return pixels;
}

const headwear = { runner: 0, director: 1, knight: 2 };
const bodyBob = [0, 1.6, -0.2, -1.3];

export function explorer(c: Context, frame: number, size: number, costume: Costume) {
  if (frame >= 4) {
    const row = costume === "plain" ? 2 : 3 + headwear[costume];
    c.drawImage(explorerSheet, (frame - 4) * 192, row * 192, 192, 192, 0, 0, size, size);
    return;
  }
  const pose = Math.round(frame * 2) % 8;
  c.drawImage(explorerSheet, pose * 192, 0, 192, 192, 0, 0, size, size);
  if (costume !== "plain") {
    const y = (bodyBob[pose % 4] * size) / 96;
    c.drawImage(explorerSheet, headwear[costume] * 192, 192, 192, 192, 0, y, size, size);
  }
}

export function courierTorso(c: Context) {
  c.drawImage(courierSheet, 0, 0, 768, 424, -7, -5.5, 19.2, 10.6);
}

// Both vector pieces face right. The boot pivots at its heel.
export function courierBoot(c: Context, lift: number) {
  c.drawImage(courierSheet, 800, 40, 148, 104, -1.35, -1.38, 4.1 - 0.45 * lift, 2.76);
}

export function courierTrouser(c: Context, length: number, calf: boolean) {
  const width = calf ? 2.0 : 2.85;
  c.drawImage(courierSheet, 800, calf ? 304 : 184, 148, 92, -0.45, -width / 2, length + 0.9, width);
}

// Bounds exclude the transparent padding in the prop row.
const props = {
  fir: [12, 1, 72, 94],
  cabinet: [192, 20, 96, 44],
  lantern: [0, 192, 49, 96],
  key: [53, 192, 112, 48],
  lift: [170, 192, 210, 60],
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

// Lay cabinets along their long axis. Vertical barriers keep their hardware upright in plan view.
export function cabinetArt(c: Context, x: number, y: number, w: number, h: number) {
  c.save();
  c.translate(x + w / 2, y + h / 2);
  if (h > w) c.rotate(Math.PI / 2);
  const length = Math.max(w, h),
    depth = Math.min(w, h);
  const sections = Math.max(1, Math.round(length / (depth * 2.2)));
  for (let i = 0; i < sections; i++)
    prop(c, "cabinet", -length / 2 + (i * length) / sections, -depth / 2, length / sections, depth);
  c.restore();
}

export function terrainTile(c: Context, cell: number, x: number, y: number, w: number, h: number) {
  c.drawImage(terrain, (cell % 2) * 128, Math.floor(cell / 2) * 128, 128, 128, x, y, w, h);
}

export function studioFloor(c: Context, y: number) {
  c.drawImage(scenery, 480, 521, 480, 72, 0, y, 160, 100 - y);
}
