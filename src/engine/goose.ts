import { miniatureImports, sizeMiniatures } from "./miniatures";
import { createPacer, type Level } from "./pace";
import * as engine from "./engine";
import {
  courierBoot,
  courierTorso,
  backdrop,
  drawCustomImage,
  drawCustomFrame,
  getArtSource,
  getMeshData,
  isArtReady,
  isMesh,
  loadArt,
  texture,
  prop,
  type StageArt,
  type Material,
} from "./art";
import * as scene from "./scene";
import * as platform from "./platform";
import * as topdown from "./topdown";
import { flag, num, type Demo, type DemoState } from "./runner";
import wasmUrl from "./lessons.wasm?url";
import { createGfxImports } from "./goose-host/gfx.js";
import { createMemoryAccess, type MemoryState } from "./goose-host/memory.js";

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

/** Pixels per pixel of the lesson's own size, for the pictures it draws on the way to the screen. */
const DETAIL: Record<Level, number> = { full: 1, middle: 0.8, low: 0.6 };

/** Lessons about single pixels, dots or scan lines. Any size but a whole multiple smears them. */
const EXACT = new Set([
  "ascii-render",
  "crt-phosphors",
  "crt-scanlines",
  "dither-fade",
  "dithered-lighting",
  "earthbound-backgrounds",
  "lit-pixel-art",
  "mipmapping",
  "pixelated-3d",
  "retro-isometric",
  "screen-dither",
  "stable-dither",
]);

function player(canvas: engine.Ctx, state: DemoState, id: string) {
  let ctx = canvas;
  let memory: WebAssembly.Memory;
  // A lesson that draws with the GPU renders into a hidden WebGL canvas of its own and copies
  // each frame onto the stage. The canvas is free; the WebGL context only exists once the lesson
  // opens it. Lessons never share a context, so one cannot leave state behind for another.
  const gpuCanvas = document.createElement("canvas");
  const hostMemory: MemoryState = { memory: null, memory64: false, reserve: null };
  const gpu = createGfxImports(createMemoryAccess(hostMemory), {
    canvas: gpuCanvas,
    // Embedded demos share a tab. The route owns its title, even when a preview opens WebGL.
    onTitle: () => {},
  });
  let gpuOpened = false;
  let gl: WebGL2RenderingContext | null = null;
  let lastCreatedTex: WebGLTexture | null = null;
  const gpuTextures = new Map<number, { object: WebGLTexture; w: number; h: number }>();
  const uploadCanvas = document.createElement("canvas");
  // The host sizes its canvas by the screen's pixel density, which on a phone means nine times the
  // pixels the lesson asked for, most of them lost when the picture shrinks to fit. Draw as many as
  // the stage really shows instead, or fewer on a device that can't keep up. The host and the lesson
  // keep working in the size they asked for. Only the calls that place a picture are scaled.
  let base = { w: 0, h: 0, host: 0 };
  let level: Level = "full";
  let shown = 1;
  let onScreen = true;
  let ratio = 1;
  let resizable = false;
  /** Pictures as large as the screen, or down to half of it, follow its size. */
  type Target = { w: number; h: number; depth: boolean; scale: number };
  const targets = new Map<WebGLTexture, Target>();
  // A lesson can ask the host how large the screen is and make a picture to match.
  const scaleOf = (t: Target) =>
    t.w === base.host && base.host !== base.w ? gpuCanvas.width / t.w : DETAIL[level];
  const allocate = (t: Target) => {
    t.scale = scaleOf(t);
    const w = Math.round(t.w * t.scale),
      h = Math.round(t.h * t.scale);
    if (t.depth)
      gl!.texImage2D(
        gl!.TEXTURE_2D,
        0,
        gl!.DEPTH_COMPONENT32F,
        w,
        h,
        0,
        gl!.DEPTH_COMPONENT,
        gl!.FLOAT,
        null,
      );
    else gl!.texImage2D(gl!.TEXTURE_2D, 0, gl!.RGBA8, w, h, 0, gl!.RGBA, gl!.UNSIGNED_BYTE, null);
  };
  // Resizing wipes a picture. Some lessons build on the last one or only draw when a pose changes,
  // so carry it over, stretched to the new size.
  function carry(tex: WebGLTexture | null, was: number[], now: number[], change: () => void) {
    const g = gl!;
    const [from, to] = [g.createFramebuffer(), g.createFramebuffer()];
    const copy = g.createRenderbuffer();
    g.bindRenderbuffer(g.RENDERBUFFER, copy);
    g.renderbufferStorage(g.RENDERBUFFER, g.RGBA8, now[0]!, now[1]!);
    g.disable(g.SCISSOR_TEST);
    const attach = () => {
      g.bindFramebuffer(g.FRAMEBUFFER, tex && from);
      if (tex) g.framebufferTexture2D(g.FRAMEBUFFER, g.COLOR_ATTACHMENT0, g.TEXTURE_2D, tex, 0);
    };
    attach();
    g.bindFramebuffer(g.DRAW_FRAMEBUFFER, to);
    g.framebufferRenderbuffer(g.DRAW_FRAMEBUFFER, g.COLOR_ATTACHMENT0, g.RENDERBUFFER, copy);
    g.blitFramebuffer(0, 0, was[0]!, was[1]!, 0, 0, now[0]!, now[1]!, g.COLOR_BUFFER_BIT, g.LINEAR);
    change();
    attach();
    g.bindFramebuffer(g.READ_FRAMEBUFFER, to);
    g.blitFramebuffer(0, 0, now[0]!, now[1]!, 0, 0, now[0]!, now[1]!, g.COLOR_BUFFER_BIT, g.NEAREST);
    g.bindFramebuffer(g.FRAMEBUFFER, null);
    g.deleteFramebuffer(from);
    g.deleteFramebuffer(to);
    g.deleteRenderbuffer(copy);
  }
  function resize(next: Level) {
    sizeMiniatures(DETAIL[next]);
    if (!gl) return;
    const scale = next === "full" ? shown : next === "middle" ? Math.min(shown, 1.25) * 0.8 : 0.6;
    const w = Math.round(base.w * scale);
    const h = Math.round(base.h * scale);
    if (gpuCanvas.width !== w)
      carry(null, [gpuCanvas.width, gpuCanvas.height], [w, h], () => {
        gpuCanvas.width = w;
        gpuCanvas.height = h;
      });
    level = next;
    for (const [tex, target] of targets) {
      const scale = scaleOf(target);
      if (target.scale === scale) continue;
      const change = () => {
        gl!.bindTexture(gl!.TEXTURE_2D, tex);
        allocate(target);
      };
      const size = (k: number) => [Math.round(target.w * k), Math.round(target.h * k)];
      if (target.depth) change();
      else carry(tex, size(target.scale), size(scale), change);
    }
  }
  const observer = new ResizeObserver(([entry]) => {
    const { width, height } = entry!.contentRect;
    const wanted = (Math.min(width, height * 1.6) * devicePixelRatio) / (base.w || engine.W * engine.SCALE);
    const steps = EXACT.has(id) ? 1 : 4;
    const most = Math.min(devicePixelRatio, 2);
    const next = Math.max(
      1,
      Math.min(Math.ceil(wanted * steps) / steps, steps === 1 ? Math.floor(most) : most),
    );
    if (next === shown) return;
    shown = next;
    if (gl) state.redraw();
  });
  observer.observe(canvas.canvas);
  const openGpu = gpu.imports.gs_gfx_open;
  gpu.imports.gs_gfx_open = (...args: unknown[]) => {
    // Create the context first, without multisampling. The host would ask for a multisampled
    // one, and about one fresh context in fifteen then stayed black for good (seen on NVIDIA
    // through ANGLE). The shaders smooth their own edges, so nothing is lost.
    gl = gpuCanvas.getContext("webgl2", { antialias: false, alpha: false, preserveDrawingBuffer: true });
    if (gl) {
      const origCreateTex = gl.createTexture.bind(gl);
      gl.createTexture = () => {
        const t = origCreateTex();
        lastCreatedTex = t;
        return t;
      };
      const store = gl.texStorage2D.bind(gl);
      gl.texStorage2D = (target, levels, format, wide, high) => {
        const w = Number(wide),
          h = Number(high);
        if (resizable) {
          const made = { w, h, depth: format === gl!.DEPTH_COMPONENT32F, scale: 1 };
          allocate(made);
          targets.set(lastCreatedTex!, made);
        } else store(target, levels, format, w, h);
      };
      const bind = gl.bindFramebuffer.bind(gl);
      gl.bindFramebuffer = (target, buffer) => {
        onScreen = !buffer;
        bind(target, buffer);
      };
      const attach = gl.framebufferTexture2D.bind(gl);
      gl.framebufferTexture2D = (target, slot, kind, tex, mip) => {
        if (tex) ratio = targets.get(tex)?.scale ?? 1;
        attach(target, slot, kind, tex, mip);
      };
      for (const name of ["viewport", "scissor"] as const) {
        const call = gl[name].bind(gl);
        gl[name] = (x, y, w, h) => {
          const k = onScreen ? gpuCanvas.width / (base.host || gpuCanvas.width) : ratio;
          call(Math.round(x * k), Math.round(y * k), Math.round(w * k), Math.round(h * k));
        };
      }
    }
    gpuOpened = Boolean(openGpu(...args));
    if (gpuOpened) {
      base = { w: Number(args[1]), h: Number(args[2]), host: gpuCanvas.width };
      resize(level);
    }
    return gpuOpened;
  };
  const origTex2d = gpu.imports.gs_gfx_texture2d;
  gpu.imports.gs_gfx_texture2d = (w: number, h: number, format: number, usage: number) => {
    lastCreatedTex = null;
    const [wide, high] = [Number(w), Number(h)];
    resizable = (Number(usage) & 6) > 0 && wide * base.h === high * base.w && wide * 2 >= base.w;
    const tid = Number(origTex2d(w, h, format, usage));
    resizable = false;
    if (tid > 0 && lastCreatedTex) {
      gpuTextures.set(tid, { object: lastCreatedTex, w: Number(w), h: Number(h) });
    }
    return tid;
  };
  const origReleaseTex = gpu.imports.gs_gfx_release_texture;
  gpu.imports.gs_gfx_release_texture = (tid: number) => {
    const entry = gpuTextures.get(Number(tid));
    if (entry) targets.delete(entry.object);
    gpuTextures.delete(Number(tid));
    return origReleaseTex(tid);
  };
  function uploadToGpuTex(tid: number, src: HTMLImageElement | HTMLCanvasElement, mesh = false) {
    const entry = gpuTextures.get(Number(tid));
    if (!gl || !entry) return false;
    let payload: HTMLImageElement | HTMLCanvasElement = src;
    const sw = "naturalWidth" in src ? src.naturalWidth : src.width;
    const sh = "naturalHeight" in src ? src.naturalHeight : src.height;
    if (sw !== entry.w || sh !== entry.h) {
      if (mesh) throw new Error(`Mesh is ${sw}×${sh}, expected ${entry.w}×${entry.h} for ${id}`);
      uploadCanvas.width = entry.w;
      uploadCanvas.height = entry.h;
      const uctx = uploadCanvas.getContext("2d")!;
      uctx.clearRect(0, 0, entry.w, entry.h);
      uctx.imageSmoothingEnabled = true;
      uctx.imageSmoothingQuality = "high";
      uctx.drawImage(src, 0, 0, entry.w, entry.h);
      payload = uploadCanvas;
    }
    gl.bindTexture(gl.TEXTURE_2D, entry.object);
    gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false);
    // A color conversion would change joint indices and encoded positions.
    if (mesh) gl.pixelStorei(gl.UNPACK_COLORSPACE_CONVERSION_WEBGL, gl.NONE);
    try {
      gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, entry.w, entry.h, gl.RGBA, gl.UNSIGNED_BYTE, payload);
    } finally {
      if (mesh) gl.pixelStorei(gl.UNPACK_COLORSPACE_CONVERSION_WEBGL, gl.BROWSER_DEFAULT_WEBGL);
    }
    return true;
  }
  // The runner calls this when the lesson restarts or leaves the page. Browsers allow only a
  // handful of WebGL contexts at once, so give this one back straight away.
  state.m.release = () => {
    observer.disconnect();
    gpu.gfx.close();
    gpuTextures.clear();
    targets.clear();
    if (gpuOpened) gpuCanvas.getContext("webgl2")?.getExtension("WEBGL_lose_context")?.loseContext();
    gpuOpened = false;
    gl = null;
  };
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
  function write(text: string, x: number, y: number, color: string, size: number, align: number) {
    ctx.save();
    ctx.font = `600 ${size}px ui-monospace, "SF Mono", Menlo, Consolas, "DejaVu Sans Mono", monospace`;
    ctx.textBaseline = "top";
    ctx.textAlign = align === 1 ? "center" : align === 2 ? "right" : "left";
    ctx.fillStyle = color;
    ctx.fillText(text, x, y);
    ctx.restore();
  }
  const env: WebAssembly.ModuleImports = {
    ...miniatureImports(str, () => ctx),
    artwork: (name: bigint, x: number, y: number, w: number, h: number) =>
      backdrop(ctx, str(name) as StageArt, x, y, w, h),
    art_ready: (name: bigint) => (getArtSource(str(name), state.redraw) ? 1 : 0),
    draw_image: (name: bigint, x: number, y: number, w: number, h: number) =>
      drawCustomImage(ctx, str(name), x, y, w, h, state.redraw),
    draw_frame: (
      name: bigint,
      col: number,
      row: number,
      cols: number,
      rows: number,
      x: number,
      y: number,
      w: number,
      h: number,
      flip: number,
      angle: number,
    ) => drawCustomFrame(ctx, str(name), col, row, cols, rows, x, y, w, h, !!flip, angle, state.redraw),
    draw_prop: (name: bigint, x: number, y: number, w: number, h: number) =>
      prop(ctx, str(name) as Parameters<typeof prop>[1], x, y, w, h),
    read_art: (name: bigint, dest: bigint) => {
      const bytes = new Uint8Array(memory.buffer, Number(dest & 0xffffffffn), Number(dest >> 32n));
      bytes.set(texture(str(name) as StageArt));
    },
    mesh_size: (name: bigint) => BigInt(getMeshData(str(name), state.redraw)?.length ?? 0),
    read_mesh: (name: bigint, dest: bigint) => {
      const data = getMeshData(str(name), state.redraw);
      if (!data || data.length !== Number(dest >> 32n)) throw new Error(`Unexpected mesh size for ${id}`);
      new Uint8Array(memory.buffer, Number(dest & 0xffffffffn), data.length).set(data);
    },
    rect: (x: number, y: number, w: number, h: number, color: bigint) =>
      engine.rect(ctx, x, y, w, h, str(color)),
    round_rect: (x: number, y: number, w: number, h: number, r: number, color: bigint) =>
      engine.roundRect(ctx, x, y, w, h, r, str(color)),
    grad_rect: (x: number, y: number, w: number, h: number, c0: bigint, c1: bigint, horiz: number) =>
      engine.gradRect(ctx, x, y, w, h, str(c0), str(c1), !!horiz),
    radial_glow: (x: number, y: number, r: number, c0: bigint, c1: bigint) =>
      engine.radialGlow(ctx, x, y, r, str(c0), str(c1)),
    box: (x: number, y: number, w: number, h: number, color: bigint) =>
      engine.box(ctx, x, y, w, h, str(color)),
    ell: (x: number, y: number, rx: number, ry: number, color: bigint) =>
      engine.ell(ctx, x, y, rx, ry, str(color)),
    line: (x: number, y: number, ex: number, ey: number, color: bigint, dash: number, gap: number) =>
      engine.line(ctx, x, y, ex, ey, str(color), dash ? [dash, gap] : []),
    line_w: (
      x: number,
      y: number,
      ex: number,
      ey: number,
      color: bigint,
      width: number,
      dash: number,
      gap: number,
    ) => engine.line(ctx, x, y, ex, ey, str(color), dash ? [dash, gap] : [], width),
    ring: (x: number, y: number, radius: number, color: bigint, dash: number, gap: number) =>
      engine.ring(ctx, x, y, radius, str(color), dash ? [dash, gap] : []),
    ring_w: (x: number, y: number, radius: number, color: bigint, width: number, dash: number, gap: number) =>
      engine.ring(ctx, x, y, radius, str(color), dash ? [dash, gap] : [], width),
    arc_stroke: (
      x: number,
      y: number,
      radius: number,
      a0: number,
      a1: number,
      color: bigint,
      width: number,
    ) => engine.arcStroke(ctx, x, y, radius, a0, a1, str(color), width),
    arc_fill: (x: number, y: number, radius: number, a0: number, a1: number, color: bigint) =>
      engine.arcFill(ctx, x, y, radius, a0, a1, str(color)),
    tri: (ax: number, ay: number, bx: number, by: number, cx: number, cy: number, color: bigint) =>
      engine.poly(
        ctx,
        [
          [ax, ay],
          [bx, by],
          [cx, cy],
        ],
        str(color),
      ),
    cross: (x: number, y: number, color: bigint, radius: number) =>
      engine.cross(ctx, x, y, str(color), radius),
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
    clip_out_quad: (
      ax: number,
      ay: number,
      bx: number,
      by: number,
      cx: number,
      cy: number,
      dx: number,
      dy: number,
    ) => {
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
    checker: (x: number, y: number, w: number, h: number, size: number) =>
      engine.checker(ctx, x, y, w, h, size),
    ground: (y: number) => engine.ground(ctx, y),
    tree: (x: number, y: number, size: number) => engine.tree(ctx, x, y, size),
    ledge: (x: number, y: number, w: number, h: number, material: bigint) =>
      platform.ledge(ctx, x, y, w, h, str(material) as Material),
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
      engine.spr(
        ctx,
        engine.monkey(
          frame,
          str(palette) as engine.Pal,
          str(costume) as engine.Costume,
          id === "texture-filtering",
        ),
        x,
        y,
        {
          extent: 12,
          sx,
          sy,
          rot: angle,
          ox,
          oy,
          flip: !!flip,
        },
      ),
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
    // Keep dialogue sharp over the rendered scene, including on repeated held poses.
    subtitle: (text: bigint) => {
      const line = decoder.decode(
        new Uint8Array(memory.buffer, Number(text & 0xffffffffn), Number(text >> 32n)),
      );
      ctx.save();
      ctx.font = 'bold 5px "Arial", "Helvetica", sans-serif';
      ctx.textBaseline = "alphabetic";
      ctx.textAlign = "center";
      ctx.lineWidth = 0.97;
      ctx.lineJoin = "round";
      ctx.strokeStyle = "#170f20";
      ctx.fillStyle = "#fffbf2";
      ctx.strokeText(line, 80, 93);
      ctx.fillText(line, 80, 93);
      ctx.restore();
    },
    // Text is read fresh every call: a lesson may reuse one buffer for changing words.
    label: (text: bigint, x: number, y: number, color: bigint, size: number, align: number) =>
      write(
        decoder.decode(new Uint8Array(memory.buffer, Number(text & 0xffffffffn), Number(text >> 32n))),
        x,
        y,
        str(color),
        size,
        align,
      ),
    label_number: (
      value: number,
      decimals: number,
      x: number,
      y: number,
      color: bigint,
      size: number,
      align: number,
    ) => write(value.toFixed(Math.max(0, Math.min(6, decimals))), x, y, str(color), size, align),
    number_control: (name: bigint, fallback: number) => num(state, str(name), fallback),
    toggle: (name: bigint) => (flag(state, str(name)) ? 1 : 0),
    pad_x: () => state.pad.x,
    pad_y: () => state.pad.y,
    pad_jump: () => (state.pad.jump ? 1 : 0),
    pad_action: () => (state.pad.action ? 1 : 0),
    pad_live: () => (state.pad.live ? 1 : 0),
    pointer_down: () => (state.down ? 1 : 0),
    press_x: () => state.press?.x ?? -1,
    press_y: () => state.press?.y ?? -1,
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
    read_buffer: (dest: bigint) => {
      const layer = state.m.layer;
      if (!layer) return;
      const out = new Uint8Array(memory.buffer, Number(dest & 0xffffffffn), Number(dest >> 32n));
      const pixels = layer.x.getImageData(0, 0, layer.cv.width, layer.cv.height).data;
      out.set(pixels.subarray(0, Math.min(out.length, pixels.length)));
    },
    gpu_log: (text: bigint) => console.error(`[${id}] GPU: ${str(text)}`),
    gpu_upload_art: (texId: number, name: bigint) => {
      const path = str(name);
      const src = getArtSource(path, state.redraw);
      if (!src) return 0;
      return uploadToGpuTex(texId, src, isMesh(path)) ? 1 : 0;
    },
    gpu_upload_buffer: (texId: number) => {
      const layer = state.m.layer;
      if (!layer) return;
      uploadToGpuTex(texId, layer.cv);
    },
    // Copy the frame the lesson just drew with the GPU onto the stage.
    gpu_present: () => {
      // Preserve the native resolution when a lesson opens a larger GPU surface.
      if (gpuCanvas.width > ctx.canvas.width && ctx === canvas) {
        ctx.canvas.width = gpuCanvas.width;
        ctx.canvas.height = gpuCanvas.height;
        ctx.scale(gpuCanvas.width / engine.W, gpuCanvas.height / engine.H);
      }
      const smooth = ctx.imageSmoothingEnabled;
      ctx.imageSmoothingEnabled = true;
      ctx.drawImage(gpuCanvas, 0, 0, 160, 100);
      ctx.imageSmoothingEnabled = smooth;
    },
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
  const goose = {
    // A failed assertion or bounds check inside a lesson. Say why, instead of an anonymous trap.
    abort: (ptr: number, len: number, line: number) => {
      const reason = decoder.decode(new Uint8Array(memory.buffer, ptr, len));
      throw new Error(`Goose lesson ${id} aborted: ${reason} (line ${line})`);
    },
  };
  const imports: WebAssembly.Imports = { env: { ...gpu.imports, ...env }, goose };
  for (const { module, name } of WebAssembly.Module.imports(mod)) {
    if (imports[module]?.[name]) continue;
    const fn = name.replace(/^gs_/, "").replace(/f$/, "");
    const math = fn === "exp2" ? (x: number) => 2 ** x : (Math as unknown as Record<string, Function>)[fn];
    imports[module]![name] =
      typeof math === "function"
        ? math
        : () => {
            throw new Error("Unexpected Goose host call: " + name);
          };
  }
  const instance = new WebAssembly.Instance(mod, imports);
  memory = instance.exports.memory as WebAssembly.Memory;
  hostMemory.memory = memory;
  hostMemory.reserve = (instance.exports["goose.reserve"] as Function | undefined) ?? null;
  (instance.exports._start as () => void)();
  return { exports: instance.exports, resize };
}

/** What each lesson settled on, kept so that opening it again starts at the right size. */
const pacers = new Map<string, ReturnType<typeof createPacer>>();

// A restart replaces runner scratch storage, giving the lesson fresh Goose globals.
export function gooseDemo(id: string): Demo {
  let pacer = pacers.get(id);
  if (!pacer) pacers.set(id, (pacer = createPacer()));
  return (canvas, state) => {
    const { exports, resize } = (state.m.goose ??= player(canvas, state, id)) as ReturnType<typeof player>;
    if (state.dt) pacer.frame(performance.now());
    else pacer.pause();
    resize(EXACT.has(id) ? "full" : pacer.level);
    (exports[id] as Function)(state.t, state.dt, state.px, state.py, state.hover ? 1 : 0);
  };
}
