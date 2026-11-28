import * as engine from "./engine";
import * as scene from "./scene";
import * as platform from "./platform";
import * as topdown from "./topdown";
import { flag, num, type Demo, type DemoState } from "./runner";
import wasmUrl from "./lessons.wasm?url";

let panelImg: engine.Img | undefined;
/** An 18 × 18 panel: dark border, rounded corners, a stud in each corner. */
function panel(): engine.Img {
  if (panelImg) return panelImg;
  const cv = engine.canvasOf(18, 18),
    x = engine.ctxOf(cv);
  x.fillStyle = engine.C.ink;
  x.fillRect(0, 0, 18, 18);
  for (const [a, b] of [
    [0, 0],
    [16, 0],
    [0, 16],
    [16, 16],
  ])
    x.clearRect(a, b, 2, 2);
  x.fillStyle = "#dfe4ff";
  x.fillRect(2, 2, 14, 14);
  x.fillStyle = engine.C.ink;
  for (const [a, b] of [
    [2, 2],
    [14, 2],
    [2, 14],
    [14, 14],
  ])
    x.fillRect(a, b, 2, 2);
  x.fillStyle = engine.C.mag;
  for (const [a, b] of [
    [4, 4],
    [11, 4],
    [4, 11],
    [11, 11],
  ])
    x.fillRect(a, b, 3, 3);
  return (panelImg = cv);
}

const compiled = await WebAssembly.compileStreaming(fetch(wasmUrl));
const decoder = new TextDecoder();

function player(canvas: engine.Ctx, state: DemoState) {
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
    courier: (x: number, y: number, travel: number, aim: number, stride: number) =>
      topdown.courier(ctx, x, y, travel, aim, stride),
    key: (x: number, y: number, lit: number) => topdown.key(ctx, x, y, !!lit),
    beam: (x: number, y: number, angle: number, width: number, reach: number) =>
      topdown.lightCone(ctx, x, y, angle, width, reach),
    tile_image: (kind: number, x: number, y: number, size: number) =>
      engine.spr(ctx, engine.tile(scene.KINDS[kind]!), x, y, { scale: size }),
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
      engine.spr(ctx, engine.monkey(frame, str(palette) as engine.Pal, str(costume) as engine.Costume), x, y, {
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
      engine.rect(ctx, 0, y, engine.W, engine.H - y, scene.SKY);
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
    panel_slice: (
      sx: number,
      sy: number,
      sw: number,
      sh: number,
      x: number,
      y: number,
      w: number,
      h: number,
    ) => ctx.drawImage(panel(), sx, sy, sw, sh, x, y, w, h),
    mix_square: (x: number, y: number, size: number, angle: number, fraction: number) => {
      ctx.save();
      ctx.translate(x, y);
      ctx.rotate(angle);
      ctx.fillStyle = scene.mix([111, 168, 255], [255, 212, 71], fraction);
      ctx.fillRect(-size / 2, -size / 2, size, size);
      ctx.restore();
    },
  };
  const imports: WebAssembly.Imports = { env, goose: {} };
  for (const { module, name } of WebAssembly.Module.imports(compiled)) {
    if (imports[module]?.[name]) continue;
    const math = (Math as unknown as Record<string, Function>)[name.replace(/^gs_/, "").replace(/f$/, "")];
    imports[module]![name] =
      typeof math === "function"
        ? math
        : () => {
            throw new Error("Unexpected Goose host call: " + name);
          };
  }
  const instance = new WebAssembly.Instance(compiled, imports);
  memory = instance.exports.memory as WebAssembly.Memory;
  (instance.exports._start as () => void)();
  return instance.exports;
}

// A restart replaces runner scratch storage, giving the lesson fresh Goose globals.
export function gooseDemo(id: string): Demo {
  return (canvas, state) => {
    const exports = (state.m.goose ??= player(canvas, state));
    exports[id](state.t, state.dt, state.px, state.py, state.hover ? 1 : 0);
  };
}
