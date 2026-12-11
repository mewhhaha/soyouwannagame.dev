namespace world_rotate_lesson;
import stage;
import std;
import math;

// A tiny 3D world of blocks. Play happens on the flat picture the world makes from one side.
// The world is 8 blocks wide (x), 6 deep (z) and 4 tall (y). The camera starts at the low-z side.

let S = 9.0;             // flat view: pixels per block
let FX = 113.0;          // flat view centre
let FY = 50.0;
let K = 5.0;             // plan view: pixels per block
let PX = 33.0;           // plan view centre (the world's centre, block (4, 3))
let PY = 50.0;
let RING = 26.0;         // how far the camera sits from the centre in the plan
let SPEED = 2.2;         // walking speed, blocks per second
let LOOP = 8.0;

// The view: turn the world by `yaw` about its centre, then look from the side with a small
// tilt that only shows while the world is turning.
var cs = 1.0;
var sn = 0.0;
var tilt_cos = 1.0;
var tilt_sin = 0.0;

struct Cube { x: f64, y: f64, z: f64, kind: i64, pillar: bool }

// Three platforms, four blocks above the ground, each held up by one pillar.
// Kind 0 is A, 1 is B, 2 is D. From the front, A and B touch and D is far to the right.
// Seen from the side, B, D and A are in a row.
let CUBES = [
    Cube { 0.0, 3.0, 1.0, 0, false }, Cube { 1.0, 3.0, 1.0, 0, false },
    Cube { 2.0, 3.0, 4.0, 1, false }, Cube { 3.0, 3.0, 4.0, 1, false },
    Cube { 6.0, 3.0, 2.0, 2, false }, Cube { 6.0, 3.0, 3.0, 2, false },
    Cube { 0.0, 0.0, 1.0, 0, true }, Cube { 0.0, 1.0, 1.0, 0, true }, Cube { 0.0, 2.0, 1.0, 0, true },
    Cube { 3.0, 0.0, 4.0, 1, true }, Cube { 3.0, 1.0, 4.0, 1, true }, Cube { 3.0, 2.0, 4.0, 1, true },
    Cube { 6.0, 0.0, 3.0, 2, true }, Cube { 6.0, 1.0, 3.0, 2, true }, Cube { 6.0, 2.0, 3.0, 2, true },
];

fn kind_color(kind: i64) -> const u8[:] {
    if kind == 0 { return "#6b95f0"; }
    if kind == 1 { return "#f2a452"; }
    return "#48c996";
}

fn kind_light(kind: i64) -> const u8[:] {
    if kind == 0 { return "#9cbaff"; }
    if kind == 1 { return "#ffd08a"; }
    return "#89ebb8";
}

fn kind_dark(kind: i64) -> const u8[:] {
    if kind == 0 { return "#4769bd"; }
    if kind == 1 { return "#bd7432"; }
    return "#2a9670";
}

// Blocks to screen: turn about the centre, then drop the depth (or nearly, mid-turn).
fn view(x: f64, y: f64, z: f64) -> f64, f64, f64 {
    let a = (x - 4.0) * cs + (z - 3.0) * sn;
    let d = (z - 3.0) * cs - (x - 4.0) * sn;
    return FX + a * S, FY - ((y - 2.0) * tilt_cos + d * tilt_sin) * S, d;
}

fn proj_quad(x0: f64, y0: f64, z0: f64, x1: f64, y1: f64, z1: f64,
             x2: f64, y2: f64, z2: f64, x3: f64, y3: f64, z3: f64, color: const u8[:]) {
    let ax, ay, ad = view(x0, y0, z0);
    let bx, by, bd = view(x1, y1, z1);
    let cx, cy, cd = view(x2, y2, z2);
    let dx, dy, dd = view(x3, y3, z3);
    quad(ax, ay, bx, by, cx, cy, dx, dy, color);
}

fn face(x0: f64, y0: f64, z0: f64, x1: f64, y1: f64, z1: f64, x2: f64, y2: f64, z2: f64,
        x3: f64, y3: f64, z3: f64, color: const u8[:], shade: f64) {
    let ax, ay, ad = view(x0, y0, z0);
    let bx, by, bd = view(x1, y1, z1);
    let cx, cy, cd = view(x2, y2, z2);
    let dx, dy, dd = view(x3, y3, z3);
    quad(ax, ay, bx, by, cx, cy, dx, dy, color);
    if shade > 0 {
        opacity(shade);
        quad(ax, ay, bx, by, cx, cy, dx, dy, "#18244a");
        opacity(1);
    }
    let edge = "#1a284c77";
    line_w(ax, ay, bx, by, edge, 0.45);
    line_w(bx, by, cx, cy, edge, 0.45);
    line_w(cx, cy, dx, dy, edge, 0.45);
    line_w(dx, dy, ax, ay, edge, 0.45);
}

// Decorate a visible vertical stone face with Fez lush overhanging grass tufts, carved brick seams,
// golden temple ruins glyphs, or cascading waterfall sheen.
fn decorate_face(c: Cube, nx: f64, nz: f64, shade: f64, time: f64) {
    let x = c.x + (if nx > 0 { 1.0 } else { 0.0 });
    let z = c.z + (if nz > 0 { 1.0 } else { 0.0 });
    let trim_col = kind_light(c.kind);
    let recess = kind_dark(c.kind);

    if nx != 0 {
        // Carved stone mortar course and golden Fez ruin glyph square.
        proj_quad(x, c.y + 0.14, c.z + 0.14, x, c.y + 0.14, c.z + 0.86,
                  x, c.y + 0.72, c.z + 0.86, x, c.y + 0.72, c.z + 0.14, recess);
        proj_quad(x, c.y + 0.22, c.z + 0.22, x, c.y + 0.22, c.z + 0.78,
                  x, c.y + 0.64, c.z + 0.78, x, c.y + 0.64, c.z + 0.22, kind_color(c.kind));
        if !c.pillar {
            // Lush Fez emerald grass turf overhanging the top rim of the floating block!
            proj_quad(x, c.y + 0.74, c.z, x, c.y + 0.74, c.z + 1.0,
                      x, c.y + 1.0, c.z + 1.0, x, c.y + 1.0, c.z, "#4fd468");
            proj_quad(x, c.y + 0.86, c.z, x, c.y + 0.86, c.z + 1.0,
                      x, c.y + 1.0, c.z + 1.0, x, c.y + 1.0, c.z, "#8ef57d");
            // Hanging pixel-grass teeth.
            proj_quad(x, c.y + 0.60, c.z + 0.15, x, c.y + 0.60, c.z + 0.38,
                      x, c.y + 0.76, c.z + 0.38, x, c.y + 0.76, c.z + 0.15, "#3bb859");
            proj_quad(x, c.y + 0.64, c.z + 0.62, x, c.y + 0.64, c.z + 0.85,
                      x, c.y + 0.76, c.z + 0.85, x, c.y + 0.76, c.z + 0.62, "#3bb859");
            // Tiny golden carved rune glyph.
            proj_quad(x, c.y + 0.30, c.z + 0.42, x, c.y + 0.30, c.z + 0.58,
                      x, c.y + 0.48, c.z + 0.58, x, c.y + 0.48, c.z + 0.42, "#ffe074");
        } else {
            // Weathered pillar moss & golden relic stud.
            proj_quad(x, c.y + 0.36, c.z + 0.42, x, c.y + 0.36, c.z + 0.58,
                      x, c.y + 0.54, c.z + 0.58, x, c.y + 0.54, c.z + 0.42, trim_col);
            if c.y == 2.0 {
                // Hanging emerald vine along upper pillar.
                proj_quad(x, c.y + 0.45, c.z + 0.18, x, c.y + 0.45, c.z + 0.30,
                          x, c.y + 1.0, c.z + 0.30, x, c.y + 1.0, c.z + 0.18, "#3ac464");
            }
        }
        if shade > 0.05 {
            opacity(shade * 0.7);
            proj_quad(x, c.y, c.z, x, c.y, c.z + 1.0, x, c.y + 1.0, c.z + 1.0, x, c.y + 1.0, c.z, "#18244a");
            opacity(1);
        }
    } else {
        proj_quad(c.x + 0.14, c.y + 0.14, z, c.x + 0.86, c.y + 0.14, z,
                  c.x + 0.86, c.y + 0.72, z, c.x + 0.14, c.y + 0.72, z, recess);
        proj_quad(c.x + 0.22, c.y + 0.22, z, c.x + 0.78, c.y + 0.22, z,
                  c.x + 0.78, c.y + 0.64, z, c.x + 0.22, c.y + 0.64, z, kind_color(c.kind));
        if !c.pillar {
            proj_quad(c.x, c.y + 0.74, z, c.x + 1.0, c.y + 0.74, z,
                      c.x + 1.0, c.y + 1.0, z, c.x, c.y + 1.0, z, "#4fd468");
            proj_quad(c.x, c.y + 0.86, z, c.x + 1.0, c.y + 0.86, z,
                      c.x + 1.0, c.y + 1.0, z, c.x, c.y + 1.0, z, "#8ef57d");
            proj_quad(c.x + 0.16, c.y + 0.60, z, c.x + 0.38, c.y + 0.60, z,
                      c.x + 0.38, c.y + 0.76, z, c.x + 0.16, c.y + 0.76, z, "#3bb859");
            proj_quad(c.x + 0.64, c.y + 0.64, z, c.x + 0.84, c.y + 0.64, z,
                      c.x + 0.84, c.y + 0.76, z, c.x + 0.64, c.y + 0.76, z, "#3bb859");
            proj_quad(c.x + 0.42, c.y + 0.30, z, c.x + 0.58, c.y + 0.30, z,
                      c.x + 0.58, c.y + 0.48, z, c.x + 0.42, c.y + 0.48, z, "#ffe074");
        } else {
            proj_quad(c.x + 0.42, c.y + 0.36, z, c.x + 0.58, c.y + 0.36, z,
                      c.x + 0.58, c.y + 0.54, z, c.x + 0.42, c.y + 0.54, z, trim_col);
            // Sparkling turquoise waterfall ribbon cascading down the front of pillar B!
            if c.kind == 1 && nz < 0 {
                let foam = 0.08 * sin(time * 9.0 + c.y * 3.0);
                opacity(0.86);
                proj_quad(c.x + 0.34, c.y, z - 0.01, c.x + 0.66, c.y, z - 0.01,
                          c.x + 0.66, c.y + 1.0, z - 0.01, c.x + 0.34, c.y + 1.0, z - 0.01, "#5ce6ff");
                proj_quad(c.x + 0.44 + foam, c.y, z - 0.01, c.x + 0.56 + foam, c.y, z - 0.01,
                          c.x + 0.56 + foam, c.y + 1.0, z - 0.01, c.x + 0.44 + foam, c.y + 1.0, z - 0.01, "#d9fdff");
                opacity(1);
            } else if c.y == 2.0 {
                proj_quad(c.x + 0.72, c.y + 0.42, z, c.x + 0.84, c.y + 0.42, z,
                          c.x + 0.84, c.y + 1.0, z, c.x + 0.72, c.y + 1.0, z, "#3ac464");
            }
        }
        if shade > 0.05 {
            opacity(shade * 0.7);
            proj_quad(c.x, c.y, z, c.x + 1.0, c.y, z, c.x + 1.0, c.y + 1.0, z, c.x, c.y + 1.0, z, "#18244a");
            opacity(1);
        }
    }
}

// A vertical face is drawn when its normal points toward the camera. The darker it faces away, the darker it is.
fn side(c: Cube, nx: f64, nz: f64, extra: f64, time: f64) {
    let toward = nz * cs - nx * sn;       // how much the normal points away from the camera
    if toward >= -0.001 { return; }
    let shade = 0.38 * (1.0 + toward) + extra;
    let x = c.x + (if nx > 0 { 1.0 } else { 0.0 });
    let z = c.z + (if nz > 0 { 1.0 } else { 0.0 });
    let col = kind_color(c.kind);
    if nx != 0 {
        face(x, c.y, c.z, x, c.y, c.z + 1, x, c.y + 1, c.z + 1, x, c.y + 1, c.z, col, shade);
    } else {
        face(c.x, c.y, z, c.x + 1, c.y, z, c.x + 1, c.y + 1, z, c.x, c.y + 1, z, col, shade);
    }
    decorate_face(c, nx, nz, shade, time);
}

fn draw_cube(c: Cube, time: f64) {
    let extra = if c.pillar { 0.18 } else { 0.0 };
    side(c, -1.0, 0.0, extra, time);
    side(c, 1.0, 0.0, extra, time);
    side(c, 0.0, -1.0, extra, time);
    side(c, 0.0, 1.0, extra, time);
    let top_col = if c.pillar { kind_light(c.kind) } else { "#72e874" };
    face(c.x, c.y + 1, c.z, c.x + 1, c.y + 1, c.z, c.x + 1, c.y + 1, c.z + 1, c.x, c.y + 1, c.z + 1,
         top_col, if c.pillar { 0.1 } else { 0.0 });
    if !c.pillar {
        // Golden ancient inlay square on top of grass platforms (visible mid-rotation!).
        proj_quad(c.x + 0.25, c.y + 1.0, c.z + 0.25, c.x + 0.75, c.y + 1.0, c.z + 0.25,
                  c.x + 0.75, c.y + 1.0, c.z + 0.75, c.x + 0.25, c.y + 1.0, c.z + 0.75, "#9cf78b");
    }
}

fn cube_depth(c: Cube) -> f64 {
    let a, b, d = view(c.x + 0.5, c.y + 0.5, c.z + 0.5);
    return d;
}

fn ease(u: f64) -> f64 { let t = clamp(u, 0.0, 1.0); return t * t * (3.0 - 2.0 * t); }

// The walker's script. Returns its x and z, and the camera yaw. `flat` is the rule that
// throws depth away: with it, the walker crosses wherever the picture is joined up.
fn script(t: f64, flat: bool) -> f64, f64, f64 {
    let walk = 3.0 / SPEED;
    let t1 = 0.4;                      // start of the first walk, in the front view
    let t2 = t1 + walk + 0.4;          // start of the turn
    let t3 = t2 + 1.5 + 0.3;           // start of the second walk, in the side view
    let t4 = t3 + walk + 0.4;          // start of the turn back
    let t5 = t4 + 1.5 + 0.3;           // start of the walk home
    var x = 0.5;
    var z = 1.5;
    var yaw = 0.0;
    if t < t2 {
        x = 0.5 + SPEED * clamp(t - t1, 0.0, walk);
        // Block A ends at x = 2. Past it the walker is on B, three blocks deeper.
        if x >= 2.0 && flat { z = 4.5; }
        if !flat { x = min(x, 1.9); }
    } else if t < t4 {
        x = if flat { 3.5 } else { 1.9 };
        z = if flat { 4.5 } else { 1.5 };
        yaw = 1.5708 * ease((t - t2) / 1.5);
        if t >= t3 && flat {
            // Seen from the side the screen runs along z, so the walker walks along z.
            z = 4.5 - SPEED * clamp(t - t3, 0.0, walk);
            // B, then D (six blocks away in x), then A.
            x = if z >= 4.0 { 3.5 } else if z >= 2.0 { 6.5 } else { 1.5 };
        }
    } else {
        x = if flat { 1.5 } else { 1.9 };
        z = 1.5;
        yaw = 1.5708 * (1.0 - ease((t - t4) / 1.5));
        if t >= t5 { x = x - clamp((t - t5) * SPEED, 0.0, x - 0.5); }
    }
    return x, z, yaw;
}

// Adorable Gomez: crisp white square marshmallow hero with expressive eyes & tiny crimson fez hat!
fn gomez(x: f64, y: f64, time: f64, moving: bool, facing: f64) {
    let hop = if moving { abs(sin(time * 13.0)) * 1.1 } else { 0.0 };
    let foot = if moving { sin(time * 13.0) * 1.1 } else { 0.0 };
    let gy = y - hop;

    // Soft drop shadow on the grass.
    ell(x, y + 0.25, 3.2, 0.95, "#193a2b55");

    // Cute little dark-outlined white feet.
    round_rect(x - 2.2 + foot * 0.5, y - 1.45 - max(0.0, foot * 0.5), 1.6, 1.4, 0.5, "#ffffff");
    box(x - 2.2 + foot * 0.5, y - 1.45 - max(0.0, foot * 0.5), 1.6, 1.4, "#242042");
    round_rect(x + 0.6 - foot * 0.5, y - 1.45 - max(0.0, -foot * 0.5), 1.6, 1.4, 0.5, "#ffffff");
    box(x + 0.6 - foot * 0.5, y - 1.45 - max(0.0, -foot * 0.5), 1.6, 1.4, "#242042");

    // Torso / tunic (white marshmallow body).
    round_rect(x - 2.1, gy - 4.0, 4.2, 2.8, 0.8, "#f2f6ff");
    box(x - 2.1, gy - 4.0, 4.2, 2.8, "#242042");

    // Big iconic square white Gomez head.
    round_rect(x - 3.3, gy - 9.2, 6.6, 5.6, 1.2, "#ffffff");
    rect(x - 3.0, gy - 4.4, 6.0, 0.7, "#dce8fa");
    box(x - 3.3, gy - 9.2, 6.6, 5.6, "#242042");

    // Expressive dark pixel eyes + rosy micro-cheeks.
    let ex = facing * 0.75;
    round_rect(x - 1.85 + ex, gy - 7.3, 1.1, 1.6, 0.3, "#1d1a38");
    round_rect(x + 0.75 + ex, gy - 7.3, 1.1, 1.6, 0.3, "#1d1a38");
    rect(x - 1.7 + ex, gy - 7.2, 0.4, 0.4, "#ffffff");
    rect(x + 0.9 + ex, gy - 7.2, 0.4, 0.4, "#ffffff");
    opacity(0.45);
    ell(x - 2.3 + ex * 0.6, gy - 5.6, 0.6, 0.35, "#ff7d99");
    ell(x + 2.3 + ex * 0.6, gy - 5.6, 0.6, 0.35, "#ff7d99");
    opacity(1);

    // Iconic crimson Fez hat perched atop Gomez's square head with tiny golden tassel!
    quad(x - 1.75, gy - 9.1, x + 1.75, gy - 9.1, x + 1.35, gy - 11.4, x - 1.35, gy - 11.4, "#e63547");
    quad(x - 1.75, gy - 9.1, x - 0.1, gy - 9.1, x - 0.1, gy - 11.4, x - 1.35, gy - 11.4, "#ff5c6c");
    line_w(x - 1.75, gy - 9.1, x + 1.75, gy - 9.1, "#7d1424", 0.5);
    // Dangling golden Fez tassel.
    let sway = sin(time * 7.0) * 0.35 - facing * 0.5;
    line_w(x, gy - 11.4, x + 1.45 + sway, gy - 10.6, "#ffd447", 0.55);
    line_w(x + 1.45 + sway, gy - 10.6, x + 1.65 + sway, gy - 9.5, "#ffd447", 0.7);
}

// Hovering golden Fez Cube relic sparkling softly above platform D.
fn golden_cube(time: f64) {
    let bob = 0.25 * sin(time * 3.2);
    let gx, gy, gd = view(6.5, 4.75 + bob, 2.5);
    radial_glow(gx, gy, 5.5, "#ffe87588", "#ffe87500");
    let r = 2.0;
    let rot = time * 1.4;
    let w = r * (0.65 + 0.35 * abs(cos(rot)));
    quad(gx, gy - r, gx + w, gy - r * 0.45, gx, gy + 0.1, gx - w, gy - r * 0.45, "#fff4b0");
    quad(gx - w, gy - r * 0.45, gx, gy + 0.1, gx, gy + r, gx - w, gy + r * 0.45, "#ffd447");
    quad(gx + w, gy - r * 0.45, gx, gy + 0.1, gx, gy + r, gx + w, gy + r * 0.45, "#e09a24");
}

// Fez pixel-crisp drifting clouds & luminous pastel floating island backdrop inside the 3D viewport.
fn draw_fez_backdrop(time: f64) {
    // Overall bright luminous Fez sky-blue page backdrop.
    grad_rect(0, 0, 160, 58, "#3e9be6", "#7fd0ff");
    grad_rect(0, 57, 160, 43, "#7fd0ff", "#c7f2ff");

    // Soft pastel sunbeams in upper right sky.
    radial_glow(145, 20, 38, "#fff8d666", "#fff8d600");

    // Crisp right viewport ("What you play") card with bright Fez sky & floating clouds.
    round_rect(68, 16, 90, 64, 3.0, "#5bbcf7");
    grad_rect(69, 17, 88, 34, "#4aa9f2", "#8cd8ff");
    grad_rect(69, 50, 88, 29, "#8cd8ff", "#d8f7ff");

    // Distant floating pastel Fez silhouettes & waterfalls in the far mist.
    opacity(0.28);
    rect(75, 48, 11, 8, "#72c2e8");
    rect(75, 48, 11, 2, "#8be3b5");
    rect(79, 56, 3, 14, "#6ab7de");
    rect(138, 43, 14, 7, "#72c2e8");
    rect(138, 43, 14, 2, "#8be3b5");
    rect(143, 50, 4, 16, "#6ab7de");
    opacity(1);

    // Blocky crisp Fez clouds drifting gently inside the viewport (clamped cleanly inside x: 70..156).
    let c1 = 72.0 + ((time * 2.8) % 66.0);
    let c2 = 72.0 + ((time * 1.9 + 38.0) % 64.0);
    opacity(0.88);
    round_rect(c1, 22, 16, 4.2, 1.4, "#ffffff");
    round_rect(c1 + 3, 19.6, 10, 3.5, 1.2, "#ffffff");
    round_rect(c1 + 1, 25.0, 14, 1.4, 0.7, "#d6f0ff");
    round_rect(c2, 31, 14, 3.6, 1.2, "#ffffff");
    round_rect(c2 + 2.5, 29.0, 8, 3.0, 1.0, "#ffffff");
    opacity(1);

    // Subtle floating waterfall mist puffs near the bottom of the island pillars.
    let wx, wy, wd = view(3.5, 0.0, 4.0);
    let puff = sin(time * 4.5) * 1.1;
    opacity(0.55);
    ell(wx, min(77.5, wy + 2.0), 4.6 + puff * 0.4, 1.8, "#e6fdff");
    ell(wx - 2.4, min(77.5, wy + 1.4), 2.8, 1.3, "#ffffff");
    opacity(1);

    // Crisp viewport border.
    box(68, 16, 90, 64, "#ffffffaa");
}

// The truth from above. The camera circles the world; the yellow bar is the flat picture it takes.
fn plan(yaw: f64, wx: f64, wz: f64) {
    opacity(0.84);
    round_rect(2, 16, 62, 64, 3.0, "#10213d");
    opacity(1);
    box(2, 16, 62, 64, "#b8ecff88");

    // Crisp blueprint grid lines.
    opacity(0.14);
    for g in 7 {
        let gx = PX + ((g as f64) - 3.0) * K;
        let gy = PY + ((g as f64) - 3.0) * K;
        line_w(gx, 18, gx, 78, "#9ce2ff", 0.35);
        line_w(4, gy, 62, gy, "#9ce2ff", 0.35);
    }
    opacity(1);

    for c in CUBES[..] {
        if c.y == 3.0 {
            let bx = PX + (c.x - 4.0) * K;
            let bz = PY + (c.z - 3.0) * K;
            rect(bx, bz, K, K, kind_color(c.kind));
            rect(bx + 0.7, bz + 0.7, K - 1.4, K - 1.4, kind_light(c.kind));
            box(bx, bz, K, K, "#10213d");
        }
    }
    label("A", PX - 3.0 * K, PY - 2.0 * K - 6.5, "#a3c2ff", 4.5, 1.0);
    label("B", PX - 1.5 * K, PY + 2.0 * K + 1.5, "#ffd08a", 4.5, 1.0);
    label("D", PX + 2.5 * K, PY - 1.0 * K - 6.5, "#7af0be", 4.5, 1.0);

    // The camera looks along (-sin, cos). Its picture is a bar at right angles to that.
    let vx = -sin(yaw);
    let vz = cos(yaw);
    let rx = cos(yaw);
    let rz = sin(yaw);
    let cx = PX - RING * vx;
    let cz = PY - RING * vz;
    line_w(cx - 16 * rx, cz - 16 * rz, cx + 16 * rx, cz + 16 * rz, "#ffd447", 1.2);
    ell(cx - 3 * vx, cz - 3 * vz, 2.0, 2.0, "#ffd447");
    ell(cx - 3 * vx, cz - 3 * vz, 0.8, 0.8, "#fff9dc");

    // Rays run straight to the picture, whatever the depth. A's end and B's start meet there.
    let ends = [2.0, 1.5, 2.0, 4.5];
    for i in 2 {
        let ex = PX + (ends[i * 2] - 4.0) * K;
        let ez = PY + (ends[i * 2 + 1] - 3.0) * K;
        let t = (ex - cx) * vx + (ez - cz) * vz;
        let col = if i == 0 { "#9cbaff" } else { "#ffd08a" };
        line_w(ex, ez, ex - t * vx, ez - t * vz, col, 0.7, 1.5, 1.5);
        ell(ex - t * vx, ez - t * vz, 1.25, 1.25, col);
    }

    // Gomez top-down marker (white square + tiny red fez dot).
    let sx = PX + (wx - 4.0) * K;
    let sz = PY + (wz - 3.0) * K;
    ell(sx, sz, 1.85, 1.85, "#ffffff");
    ell(sx, sz, 0.85, 0.85, "#e63547");
}

export "world-rotate" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let flat = toggle("flat");
    let show_plan = toggle("plan");
    let lt = time % LOOP;
    let wx, wz, yaw = script(lt, flat);
    let nx, nz, nyaw = script((lt + 0.05) % LOOP, flat);
    let dx = nx - wx;
    let dz = nz - wz;
    let moving = hypot(dx, dz) > 0.01 && abs(nyaw - yaw) < 0.01;
    let screen_dx = dx * cos(yaw) + dz * sin(yaw);
    let facing = if screen_dx < -0.005 { -1.0 } else { 1.0 };

    cs = cos(yaw);
    sn = sin(yaw);
    let pitch = 0.3 * sin(2.0 * yaw);
    tilt_cos = cos(pitch);
    tilt_sin = sin(pitch);

    draw_fez_backdrop(time);

    // Far blocks first.
    var order = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14];
    for i in 15 {
        for j in 14 {
            if cube_depth(CUBES[order[j]]) < cube_depth(CUBES[order[j + 1]]) {
                let tmp = order[j];
                order[j] = order[j + 1];
                order[j + 1] = tmp;
            }
        }
    }
    for i in 15 { draw_cube(CUBES[order[i]], time); }

    golden_cube(time);

    let sx, sy, sd = view(wx, 4.0, wz);
    gomez(sx, sy, time, moving, facing);

    if show_plan { plan(yaw, wx, wz); }

    // Crisp sky-glass title pills.
    opacity(0.75);
    round_rect(12, 4.5, 42, 9.0, 2.2, "#13294a");
    round_rect(86, 4.5, 54, 9.0, 2.2, "#13294a");
    opacity(1);
    label("From above", 33, 6.8, "#f0f9ff", 4.4, 1.0);
    label("What you play", 113, 6.8, "#f0f9ff", 4.4, 1.0);

    if !flat && lt < 3.0 {
        opacity(0.84);
        round_rect(72, 84, 82, 10, 2.5, "#421527");
        opacity(1);
        box(72, 84, 82, 10, "#ff7a8a88");
        label("Blocked: B is 3 deeper", 113, 86.6, "#ff9aa6", 4.4, 1.0);
    } else if yaw < 0.1 || yaw > 1.47 {
        opacity(0.78);
        round_rect(72, 84, 82, 10, 2.5, "#13294a");
        opacity(1);
        box(72, 84, 82, 10, "#9ce2ff66");
        label(if yaw < 0.1 { "Front: A meets B" } else { "Side: B, D, A in a row" }, 113, 86.6, "#eef8ff", 4.4, 1.0);
    }
}
