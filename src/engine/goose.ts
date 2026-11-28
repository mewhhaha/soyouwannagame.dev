import * as engine from "./engine";
import { courierBoot, courierTorso, backdrop, isArtReady, loadArt, texture, prop, type StageArt } from "./art";
import * as scene from "./scene";
import * as platform from "./platform";
import * as topdown from "./topdown";
import { flag, num, type Demo, type DemoState } from "./runner";
import wasmUrl from "./lessons.wasm?url";

let panelImg: engine.Img | undefined;
/** An 18 × 18 panel: dark border, rounded corners, a stud in each corner. */
function panel(): engine.Img {
  if (panelImg) return panelImg;
  // Draw at atlas resolution. The lesson's 18-unit source grid maps to 90 pixels.
  const cv = engine.canvasOf(90, 90);
  prop(engine.ctxOf(cv), "panel", 0, 0, 90, 90);
  return (panelImg = cv);
}

let compiled: WebAssembly.Module | undefined;
let enginePromise: Promise<void> | undefined;

export function isEngineReady() {
  return Boolean(compiled && isArtReady());
}

export function loadEngine(): Promise<void> {
  if (compiled && isArtReady()) return Promise.resolve();
  return (enginePromise ??= Promise.all([
    loadArt(),
    WebAssembly.compileStreaming(fetch(wasmUrl)).then((mod) => {
      compiled = mod;
    }),
  ]).then(() => {}));
}

const decoder = new TextDecoder();
let dancerSheet: HTMLImageElement | undefined;
function dancerImage(redraw: () => void) {
  if (!dancerSheet) {
    dancerSheet = new Image();
    dancerSheet.src = `${import.meta.env.BASE_URL}films/winter-fox/sprites.png`;
  }
  if (!dancerSheet.complete) dancerSheet.addEventListener("load", redraw, { once: true });
  return dancerSheet;
}

function player(canvas: engine.Ctx, state: DemoState, id: string) {
  let ctx = canvas;
  let memory: WebAssembly.Memory;
  const strings = new Map<bigint, string>();
  // Goose's wasm32 slice ABI packs byte length above the 32-bit address.
  function str(slice: bigint) {
    let text = strings.get(slice);
    if (text === undefined) {
      text = decoder.decode(new Uint8Array(memory.buffer, Number(slice & 0xffffffffn), Number(slice >> 32n)));
      strings.set(slice, text);
    }
    return text;
  }
  const env: WebAssembly.ModuleImports = {
    artwork: (name: bigint, x: number, y: number, w: number, h: number) => backdrop(ctx, str(name) as StageArt, x, y, w, h),
    draw_prop: (name: bigint, x: number, y: number, w: number, h: number) => prop(ctx, str(name) as Parameters<typeof prop>[1], x, y, w, h),
    read_art: (name: bigint, dest: bigint) => {
      const bytes = new Uint8Array(memory.buffer, Number(dest & 0xffffffffn), Number(dest >> 32n));
      bytes.set(texture(str(name) as StageArt));
    },
    rect: (x: number, y: number, w: number, h: number, color: bigint) => engine.rect(ctx, x, y, w, h, str(color)),
    box: (x: number, y: number, w: number, h: number, color: bigint) => engine.box(ctx, x, y, w, h, str(color)),
    ell: (x: number, y: number, rx: number, ry: number, color: bigint) =>
      engine.ell(ctx, x, y, rx, ry, str(color)),
    line: (x: number, y: number, ex: number, ey: number, color: bigint, dash: number, gap: number) =>
      engine.line(ctx, x, y, ex, ey, str(color), dash ? [dash, gap] : []),
    ring: (x: number, y: number, radius: number, color: bigint, dash: number, gap: number) =>
      engine.ring(ctx, x, y, radius, str(color), dash ? [dash, gap] : []),
    cross: (x: number, y: number, color: bigint, radius: number) => engine.cross(ctx, x, y, str(color), radius),
    quad: (
      ax: number,
      ay: number,
      bx: number,
      by: number,
      cx: number,
      cy: number,
      dx: number,
      dy: number,
      color: bigint,
    ) =>
      engine.poly(
        ctx,
        [
          [ax, ay],
          [bx, by],
          [cx, cy],
          [dx, dy],
        ],
        str(color),
      ),
    save: () => ctx.save(),
    restore: () => ctx.restore(),
    scale: (x: number, y: number) => ctx.scale(x, y),
    translate: (x: number, y: number) => ctx.translate(x, y),
    rotate: (angle: number) => ctx.rotate(angle),
    matrix: (a: number, b: number, c: number, d: number, x: number, y: number) =>
      ctx.transform(a, b, c, d, x, y),
    opacity: (value: number) => {
      ctx.globalAlpha = value;
    },
    smooth: (enabled: number) => {
      ctx.imageSmoothingEnabled = !!enabled;
      ctx.imageSmoothingQuality = "high";
    },
    additive: (enabled: number) => {
      ctx.globalCompositeOperation = enabled ? "lighter" : "source-over";
    },
    clip_out_quad: (ax: number, ay: number, bx: number, by: number, cx: number, cy: number, dx: number, dy: number) => {
      ctx.beginPath();
      ctx.rect(0, 0, engine.W, engine.H);
      ctx.moveTo(ax, ay);
      ctx.lineTo(bx, by);
      ctx.lineTo(cx, cy);
      ctx.lineTo(dx, dy);
      ctx.closePath();
      ctx.clip("evenodd");
    },
    clip_sector: (x: number, y: number, angle: number, width: number, radius: number) => {
      ctx.beginPath();
      ctx.moveTo(x, y);
      ctx.arc(x, y, radius, angle - width / 2, angle + width / 2);
      ctx.closePath();
      ctx.clip();
    },
    checker: (x: number, y: number, w: number, h: number, size: number) => engine.checker(ctx, x, y, w, h, size),
    ground: (y: number) => engine.ground(ctx, y),
    tree: (x: number, y: number, size: number) => engine.tree(ctx, x, y, size),
    ledge: (x: number, y: number, w: number, h: number) => platform.ledge(ctx, x, y, w, h),
    signal_jump: (active: number) => platform.jumpSignal(ctx, !!active),
    tiles: (w: number, h: number) => topdown.tiles(ctx, w, h),
    cabinet: (x: number, y: number, w: number, h: number) => topdown.cabinet(ctx, x, y, w, h),
    courier_boot: (lift: number) => courierBoot(ctx, lift),
    courier_leg: (hipY: number, heelX: number, heelY: number, lift: number) =>
      topdown.courierLeg(ctx, hipY, heelX, heelY, lift),
    courier_torso: () => courierTorso(ctx),
    key: (x: number, y: number, lit: number) => topdown.key(ctx, x, y, !!lit),
    beam: (x: number, y: number, angle: number, width: number, reach: number) =>
      topdown.lightCone(ctx, x, y, angle, width, reach),
    tile_image: (kind: number, x: number, y: number, size: number) =>
      engine.spr(ctx, engine.tile(scene.KINDS[kind]!), x, y, { scale: size, extent: 8 }),
    grid: (alpha: number) => scene.gridLines(ctx, alpha),
    draw_map: (count: number, highlight: number) =>
      scene.drawMap(ctx, count, highlight < 0 ? undefined : (k) => (k === scene.KINDS[highlight] ? 1 : 0.3)),
    sprite: (
      frame: number,
      x: number,
      y: number,
      sx: number,
      sy: number,
      palette: bigint,
      costume: bigint,
      angle: number,
      ox: number,
      oy: number,
      flip: number,
    ) =>
      engine.spr(ctx, engine.monkey(frame, str(palette) as engine.Pal, str(costume) as engine.Costume, id === "texture-filtering"), x, y, {
        extent: 12,
        sx,
        sy,
        rot: angle,
        ox,
        oy,
        flip: !!flip,
      }),
    world: (y: number, left: number, right: number) => engine.drawWorld(ctx, y, (x) => x > left && x < right),
    lit_scene: () => scene.litScene(ctx, state),
    darkness: (amount: number, x: number, y: number, radius: number) =>
      scene.darkness(ctx, state, amount, [[x, y, radius]]),
    lit_floor: (x: number, y: number) => scene.litFloor(ctx, x, y),
    lamp: (x: number, y: number) => scene.lamp(ctx, x, y),
    draw_block: (x: number, y: number, w: number, h: number) => scene.blocks(ctx, [[x, y, w, h]]),
    cast_shadow: (x: number, y: number, w: number, h: number, lx: number, ly: number, col: bigint) =>
      scene.castShadows(ctx, [[x, y, w, h]], lx, ly, str(col)),
    view_start: (cam: number, y: number) => {
      ctx.save();
      ctx.beginPath();
      ctx.rect(0, y, engine.W, engine.H - y);
      ctx.clip();
      backdrop(ctx, "valley", 0, y, engine.W, engine.H - y);
      ctx.translate(-Math.round(cam), 0);
    },
    dash_box: (x: number, y: number, w: number, h: number, color: bigint, dash: number) => {
      ctx.save();
      ctx.strokeStyle = str(color);
      ctx.setLineDash([dash, 2]);
      ctx.strokeRect(x, y, w, h);
      ctx.restore();
    },
    number_control: (name: bigint, fallback: number) => num(state, str(name), fallback),
    toggle: (name: bigint) => (flag(state, str(name)) ? 1 : 0),
    random_unit: () => Math.random(),
    cell_count: () => scene.CELLS.length,
    cell_x: (index: number) => scene.CELLS[index]![0],
    cell_y: (index: number) => scene.CELLS[index]![1],
    cell_kind: (index: number) => scene.KINDS.indexOf(scene.CELLS[index]![2]),
    tile_at: (x: number, y: number) => scene.KINDS.indexOf(scene.kindAt(x, y)!),
    swatch: (palette: bigint, index: number, x: number, y: number) => {
      const p = engine.PALS[str(palette) as engine.Pal];
      engine.rect(ctx, x, y, 6, 8, [p.k, p.y, p.w, p.p][index]!);
    },
    glow: (x: number, y: number, radius: number, r: number, g: number, b: number) => {
      const gradient = ctx.createRadialGradient(x, y, 0, x, y, radius);
      for (const [stop, alpha] of [
        [0, 1],
        [0.55, 0.85],
        [1, 0],
      ])
        gradient.addColorStop(stop!, `rgba(${r},${g},${b},${alpha})`);
      ctx.fillStyle = gradient;
      ctx.fillRect(0, 0, engine.W, engine.H);
    },
    buffer_start: (w: number, h: number, factor: number) => {
      const b = scene.buf(state, "layer", w, h);
      ctx = b.x;
      ctx.setTransform(1, 0, 0, 1, 0, 0);
      ctx.clearRect(0, 0, w, h);
      ctx.scale(factor, factor);
    },
    buffer_end: () => {
      ctx = canvas;
    },
    buffer_draw: (x: number, y: number, w: number, h: number) => ctx.drawImage(state.m.layer.cv, x, y, w, h),
    pixel_buffer: (ptr: bigint, w: number, h: number) => {
      const b = scene.buf(state, "pixels", w, h);
      const img: ImageData = (state.m.rgba ??= b.x.createImageData(w, h));
      img.data.set(new Uint8Array(memory.buffer, Number(ptr & 0xffffffffn), w * h * 4));
      b.x.putImageData(img, 0, 0);
      ctx.drawImage(b.cv, 0, 0);
    },
    dancer_cell: (column: number, row: number, x: number, y: number, size: number) => {
      const sheet = dancerImage(state.redraw);
      if (sheet.complete && sheet.naturalWidth) {
        const cell = sheet.naturalWidth / 12;
        ctx.drawImage(sheet, column * cell, row * cell, cell, cell, x, y, size, size);
      }
    },
    panel_slice: (
      sx: number,
      sy: number,
      sw: number,
      sh: number,
      x: number,
      y: number,
      w: number,
      h: number,
    ) => ctx.drawImage(panel(), sx * 5, sy * 5, sw * 5, sh * 5, x, y, w, h),
    mix_square: (x: number, y: number, size: number, angle: number, fraction: number) => {
      ctx.save();
      ctx.translate(x, y);
      ctx.rotate(angle);
      ctx.fillStyle = scene.mix([111, 168, 255], [255, 212, 71], fraction);
      ctx.fillRect(-size / 2, -size / 2, size, size);
      ctx.globalAlpha *= 0.68;
      prop(ctx, "crate", -size / 2 + 1, -size / 2 + 1, size - 2, size - 2);
      ctx.restore();
    },
  };
  const mod = compiled;
  if (!mod) throw new Error("Demo engine is not loaded yet.");
  const imports: WebAssembly.Imports = { env, goose: {} };
  for (const { module, name } of WebAssembly.Module.imports(mod)) {
    if (imports[module]?.[name]) continue;
    const math = (Math as unknown as Record<string, Function>)[name.replace(/^gs_/, "").replace(/f$/, "")];
    imports[module]![name] =
      typeof math === "function"
        ? math
        : () => {
            throw new Error("Unexpected Goose host call: " + name);
          };
  }
  const instance = new WebAssembly.Instance(mod, imports);
  memory = instance.exports.memory as WebAssembly.Memory;
  (instance.exports._start as () => void)();
  return instance.exports;
}

// A restart replaces runner scratch storage, giving the lesson fresh Goose globals.
export function gooseDemo(id: string): Demo {
  return (canvas, state) => {
    const exports = (state.m.goose ??= player(canvas, state, id));
    exports[id](state.t, state.dt, state.px, state.py, state.hover ? 1 : 0);
  };
}
