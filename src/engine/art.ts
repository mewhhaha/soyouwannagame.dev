import climberUrl from "./art/climber.webp";
import wispUrl from "./art/wisp.webp";
import courierTailUrl from "./art/courier-tail.webp";
import pilotUrl from "./art/pilot.webp";
import boxerUrl from "./art/boxer.webp";
import challengerUrl from "./art/challenger.webp";
import acrobatUrl from "./art/acrobat.webp";
import rogueUrl from "./art/rogue.webp";
import ledgesUrl from "./art/ledges.webp";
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

const cast = {
  climber: climberUrl,
  wisp: wispUrl,
  "courier-tail": courierTailUrl,
  pilot: pilotUrl,
  boxer: boxerUrl,
  challenger: challengerUrl,
  acrobat: acrobatUrl,
  rogue: rogueUrl,
} as const;
export type Character = keyof typeof cast;
const sheets = new Map<Character, HTMLImageElement>();
let ledges!: HTMLImageElement;

async function loadCast() {
  await Promise.all(
    (Object.keys(cast) as Character[]).map(async (name) => {
      sheets.set(name, await decode(cast[name]));
    }),
  );
}

export type Material = "snow" | "turf" | "moss" | "steel" | "sandstone" | "rust";
const rows: Record<Material, number> = { snow: 0, turf: 1, moss: 2, steel: 3, sandstone: 4, rust: 5 };

export function cliff(c: Context, material: Material, w: number, h: number) {
  // Repeat only the rock below the lip so tall walls have a single readable surface.
  const row = rows[material] * 160;
  c.imageSmoothingEnabled = true;
  for (let x = 0; x < w; x += 120) {
    c.drawImage(ledges, 0, row + 2, 960, 156, x, 0, 120, 19.5);
    for (let y = 19.5; y < h; y += 12) c.drawImage(ledges, 0, row + 62, 960, 96, x, y, 120, 12);
  }
  c.strokeStyle = "#090e26a6";
  c.lineWidth = 0.6;
  c.strokeRect(0, 0, w, h);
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
    decode(ledgesUrl),
    loadCast(),
  ]).then(([sc, sp, te, ex, co, rock]) => {
    ledges = rock;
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
  if (costume !== "plain" && costume !== "runner" && costume !== "director" && costume !== "knight") {
    const sheet = sheets.get(costume)!;
    // The stage supplies half-frames for walking and integer IDs for action poses.
    let pose = 0;
    if (costume === "boxer" || costume === "challenger") {
      if (frame === 8) pose = 1;
      else if (frame === 10) pose = 2;
      else if (frame === 11 || frame === 7) pose = 3;
    } else {
      // scripts/motion.py packs the run GIF followed by STAND through LAND.
      pose = frame < 4 ? Math.round(frame * 2) % 8 : frame + 4;
    }
    const side = sheet.naturalHeight;
    c.imageSmoothingEnabled = true;
    c.imageSmoothingQuality = "high";
    c.drawImage(sheet, pose * side, 0, side, side, 0, 0, size, size);
    return;
  }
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

// Fingerprint both the pose textures and the vertex/index buffers. A cached
// layout paired with the wrong shader can send vertices to unrelated joints.
const meshes = import.meta.glob<string>("./art/meshes/*.{png,bin}", {
  eager: true,
  query: "?url",
  import: "default",
});

export function isMesh(name: string) {
  return Object.hasOwn(meshes, `./art/${name}`);
}

/* ---------- high-res custom art & spritesheet cache ---------- */
type ArtEntry = {
  source?: HTMLImageElement | HTMLCanvasElement;
  bytes?: Uint8Array;
  loading: boolean;
  waiters: Set<() => void>;
};
const customArt = new Map<string, ArtEntry>();
// Only checked while a newly mounted canvas is still showing its poster.
export function waitingForArt(redraw: () => void) {
  for (const entry of customArt.values()) {
    if (entry.loading && entry.waiters.has(redraw)) return true;
  }
  return false;
}

const stageCanvases = new Map<StageArt, HTMLCanvasElement>();

export function getStageCanvas(name: StageArt): HTMLCanvasElement {
  let cv = stageCanvases.get(name);
  if (cv) return cv;
  cv = document.createElement("canvas");
  cv.width = 480;
  cv.height = 300;
  const c = cv.getContext("2d")!;
  const cell = stages.indexOf(name);
  c.drawImage(scenery, (cell % 4) * 480, Math.floor(cell / 4) * 300, 480, 300, 0, 0, 480, 300);
  stageCanvases.set(name, cv);
  return cv;
}

// Canvas only draws the first frame of an animated image. Unpack it once
// so the lesson can freeze, step or reverse the loop with draw_frame.
async function gifStrip(url: string) {
  const response = await fetch(url);
  if (!response.ok) throw new Error(`GIF request failed (${response.status})`);
  const decoder = new ImageDecoder({ type: "image/gif", data: await response.arrayBuffer() });
  try {
    await decoder.tracks.ready;
    const count = decoder.tracks.selectedTrack?.frameCount;
    if (!count) throw new Error("Missing GIF frames");
    const strip = document.createElement("canvas");
    const ctx = strip.getContext("2d")!;
    for (let frameIndex = 0; frameIndex < count; frameIndex++) {
      const { image } = await decoder.decode({ frameIndex });
      try {
        if (frameIndex === 0) {
          strip.width = image.displayWidth * count;
          strip.height = image.displayHeight;
        }
        ctx.drawImage(image, frameIndex * image.displayWidth, 0);
      } finally {
        image.close();
      }
    }
    return strip;
  } finally {
    decoder.close();
  }
}

function requestArt(name: string, onReady?: () => void) {
  let entry = customArt.get(name);
  if (!entry) {
    const pending: ArtEntry = { loading: true, waiters: new Set() };
    entry = pending;
    customArt.set(name, pending);
    const url = meshes[`./art/${name}`] ?? `${import.meta.env.BASE_URL}art/${name}`;
    async function load() {
      if (isMesh(name) && name.endsWith(".bin")) {
        const response = await fetch(url);
        if (!response.ok) throw new Error(`Mesh request failed (${response.status})`);
        pending.bytes = new Uint8Array(await response.arrayBuffer());
      } else if (name.endsWith(".gif")) {
        const fallback = () => decode(url.slice(0, -4) + ".webp");
        if (typeof ImageDecoder === "undefined") pending.source = await fallback();
        else pending.source = await gifStrip(url).catch(fallback);
      } else {
        const image = await decode(url);
        pending.source = name.endsWith(".svg") ? await rasterize(image, 2) : image;
      }
    }
    void load()
      .catch(() => console.warn(`Could not load artwork ${name}`))
      .finally(() => {
        pending.loading = false;
        for (const cb of pending.waiters) cb();
        pending.waiters.clear();
      });
  }
  if (onReady && entry.loading) entry.waiters.add(onReady);
  return entry;
}

export function getMeshData(name: string, onReady: () => void) {
  return requestArt(name, onReady).bytes;
}

export function getArtSource(
  name: string,
  onReady?: () => void,
): HTMLImageElement | HTMLCanvasElement | undefined {
  if ((stages as readonly string[]).includes(name)) {
    return artLoaded ? getStageCanvas(name as StageArt) : undefined;
  }
  return requestArt(name, onReady).source;
}

export function drawCustomImage(
  c: Context,
  name: string,
  x: number,
  y: number,
  w: number,
  h: number,
  onReady?: () => void,
) {
  const src = getArtSource(name, onReady);
  if (!src) return;
  c.save();
  c.imageSmoothingEnabled = true;
  c.imageSmoothingQuality = "high";
  c.drawImage(src, x, y, w, h);
  c.restore();
}

export function drawCustomFrame(
  c: Context,
  name: string,
  col: number,
  row: number,
  cols: number,
  rows: number,
  x: number,
  y: number,
  w: number,
  h: number,
  flip = false,
  angle = 0,
  onReady?: () => void,
) {
  const src = getArtSource(name, onReady);
  if (!src) return;
  const sw = ("naturalWidth" in src ? src.naturalWidth : src.width) / Math.max(1, cols);
  const sh = ("naturalHeight" in src ? src.naturalHeight : src.height) / Math.max(1, rows);
  c.save();
  c.imageSmoothingEnabled = true;
  c.imageSmoothingQuality = "high";
  c.translate(x + w / 2, y + h / 2);
  if (angle) c.rotate(angle);
  if (flip) c.scale(-1, 1);
  c.drawImage(src, col * sw, row * sh, sw, sh, -w / 2, -h / 2, w, h);
  c.restore();
}
