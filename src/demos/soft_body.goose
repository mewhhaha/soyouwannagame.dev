namespace soft_body_lesson;
import stage;
import kit;
import std;
import math;

// A squishy blob from two forces. A ring of points is joined by springs, which keep the
// outline from stretching. Inside is a pressure, like air in a balloon, that pushes every
// edge outward, harder the smaller the blob gets, so the area stays about the same.
// Squash it and the pressure pushes back. Drop the pressure and the ring just collapses.

let N = 24;                    // points on the ring
let R = 13.0;                  // radius of the blob when it is round
let GRAVITY = 200.0;
let SUB = 4;                   // physics steps per kit step
let LOOP = 12.0;

struct World {
    x: f64[24] = [0.0; 24],
    y: f64[24] = [0.0; 24],
    vx: f64[24] = [0.0; 24],
    vy: f64[24] = [0.0; 24],
    tilt: f64 = 0,             // how far the world is tipped, in radians
    touching: bool = false,
}
var w = World {};

// The ground is a table of heights, one per unit of width, built once.
var hills: f64[161] = [88.0; 161];
var hills_ready = false;

fn build_hills() {
    for i in 161 {
        let x = i as f64;
        let rise = 9.0 * exp(-pow((x - 88) / 10, 2));
        hills[i] = 84 + 2 * sin(x * 0.09) - rise + 7 * clamp((x - 122) / 20, 0.0, 1.0);
    }
    hills_ready = true;
}

fn ground_at(x: f64) -> f64 {
    let c = clamp(x, 0.0, 159.99);
    let i = floor(c) as i64;
    let f = c - i;
    return hills[i] * (1 - f) + hills[i + 1] * f;
}

fn spawn(cx: f64, cy: f64) {
    for i in N {
        let a = 2 * PI * i / N;
        w.x[i] = cx + R * cos(a);
        w.y[i] = cy + R * sin(a);
        w.vx[i] = 0;
        w.vy[i] = 0;
    }
    w.tilt = 0;
}

fn restart() {
    w = World {};
    if !hills_ready { build_hills(); }
    spawn(30, 30);
}

// Nobody playing: drop and squash, tip the world to roll over the hill, hop, and roll back.
fn replay() -> Input {
    let t = sim_time();
    if t > 1.7 && t < 4.3 { return Input { x: 1 }; }
    if t > 4.6 && t < 4.7 { return Input { jump: true }; }
    if t > 6.0 && t < 8.6 { return Input { x: -1 }; }
    if t > 9.0 && t < 9.1 { return Input { jump: true }; }
    return Input {};
}

// Area of the polygon by the shoelace formula.
fn area() -> f64 {
    var a = 0.0;
    for i in N {
        let j = (i + 1) % N;
        a = a + w.x[i] * w.y[j] - w.x[j] * w.y[i];
    }
    return a * 0.5;
}

// One small physics step. `h` is its length in seconds.
fn physics(h: f64, pressure: f64, stiff: f64) {
    var fx = [0.0; 24];
    var fy = [0.0; 24];
    let chord = 2 * R * sin(PI / N);
    let chord2 = 2 * R * sin(2 * PI / N);
    let rest = PI * R * R * 0.995;
    let a = max(area(), rest * 0.25);
    let p = pressure * 340.0 * rest / a;
    let k = stiff * 14000.0;
    for i in N {
        let j = (i + 1) % N;
        let l = (i + 2) % N;
        // The air pushes each edge straight out. The outward direction of an edge is its
        // vector turned a quarter turn, and its length is already in the vector.
        let ex = w.x[j] - w.x[i];
        let ey = w.y[j] - w.y[i];
        fx[i] += p * ey * 0.5;
        fy[i] -= p * ex * 0.5;
        fx[j] += p * ey * 0.5;
        fy[j] -= p * ex * 0.5;
        // A spring along the edge, with damping so it settles.
        let len = max(hypot(ex, ey), 0.0001);
        let ux = ex / len;
        let uy = ey / len;
        let rel = (w.vx[j] - w.vx[i]) * ux + (w.vy[j] - w.vy[i]) * uy;
        let f = k * (len - chord) + 45 * rel;
        fx[i] += f * ux;
        fy[i] += f * uy;
        fx[j] -= f * ux;
        fy[j] -= f * uy;
        // A weaker spring to the second neighbour keeps the outline from kinking.
        let bx = w.x[l] - w.x[i];
        let by = w.y[l] - w.y[i];
        let blen = max(hypot(bx, by), 0.0001);
        let bf = k * 0.8 * (blen - chord2) + 20 * ((w.vx[l] - w.vx[i]) * bx + (w.vy[l] - w.vy[i]) * by) / blen;
        fx[i] += bf * bx / blen;
        fy[i] += bf * by / blen;
        fx[l] -= bf * bx / blen;
        fy[l] -= bf * by / blen;
    }
    let gx = GRAVITY * sin(w.tilt);
    let gy = GRAVITY * cos(w.tilt);
    w.touching = false;
    for i in N {
        w.vx[i] = (w.vx[i] + (fx[i] + gx) * h) * 0.999;
        w.vy[i] = (w.vy[i] + (fy[i] + gy) * h) * 0.999;
        w.x[i] += w.vx[i] * h;
        w.y[i] += w.vy[i] * h;
        // Hold each point on top of the ground, and slow it down along the ground.
        let top = ground_at(w.x[i]) - 1.0;
        if w.y[i] > top {
            let s = (ground_at(w.x[i] + 1) - ground_at(w.x[i] - 1)) * 0.5;
            let nl = sqrt(s * s + 1);
            let nx = s / nl;
            let ny = -1 / nl;
            w.y[i] = top;
            let into = w.vx[i] * nx + w.vy[i] * ny;
            if into < 0 {
                w.vx[i] -= into * nx;
                w.vy[i] -= into * ny;
            }
            w.vx[i] = w.vx[i] * 0.985;
            w.touching = true;
        }
        if w.x[i] < 3 { w.x[i] = 3; w.vx[i] = max(w.vx[i], 0.0); }
        if w.x[i] > 157 { w.x[i] = 157; w.vx[i] = min(w.vx[i], 0.0); }
    }
}

fn step(ctrl: Pad, pressure: f64, stiff: f64) {
    w.tilt = approach(w.tilt, ctrl.x * 0.5, 3.0 * STEP);
    if ctrl.jump_pressed {
        // A push from below: every point gets thrown up, and the pressure does the rest.
        for i in N { w.vy[i] -= 105; }
    }
    for s in SUB {
        physics(STEP / SUB, pressure, stiff);
    }
}

// ---- drawing ----

fn centre() -> f64, f64 {
    var cx = 0.0;
    var cy = 0.0;
    for i in N {
        cx = cx + w.x[i];
        cy = cy + w.y[i];
    }
    return cx / N, cy / N;
}

// Puffy stylized LocoRoco storybook cloud.
fn draw_cloud(cx: f64, cy: f64, sc: f64) {
    ell(cx, cy + 1.0 * sc, 11.5 * sc, 3.5 * sc, "#d4f2ff");
    ell(cx, cy, 11.2 * sc, 3.8 * sc, "#ffffff");
    ell(cx - 5.2 * sc, cy + 0.4 * sc, 5.8 * sc, 3.1 * sc, "#ffffff");
    ell(cx + 5.2 * sc, cy + 0.6 * sc, 6.2 * sc, 2.9 * sc, "#ffffff");
    ell(cx - 1.2 * sc, cy - 2.1 * sc, 5.8 * sc, 3.6 * sc, "#ffffff");
    ell(cx + 3.2 * sc, cy - 1.2 * sc, 4.4 * sc, 2.6 * sc, "#ffffff");
}

// Cheerful painted LocoRoco storybook flower swaying in the breeze!
fn draw_flower(fx: f64, fy: f64, sc: f64, petal: const u8[:], sway: f64) {
    let tx = fx + sway * 1.4 * sc;
    let ty = fy - 5.2 * sc;
    line_w(fx, fy + 0.8, tx, ty, "#2d8f44", 0.85 * sc);
    // Cute tiny leaves on stem.
    ell(fx - 1.4 * sc + sway * 0.4, fy - 2.0 * sc, 1.5 * sc, 0.7 * sc, "#6de066");
    ell(fx + 1.4 * sc + sway * 0.4, fy - 2.4 * sc, 1.5 * sc, 0.7 * sc, "#6de066");
    // Five plump painted petals.
    for p in 5 {
        let a = (p as f64) * 2.0 * PI / 5.0 + sway * 0.25;
        ell(tx + cos(a) * 1.7 * sc, ty + sin(a) * 1.7 * sc, 1.25 * sc, 1.25 * sc, petal);
    }
    ell(tx, ty, 1.15 * sc, 1.15 * sc, "#ffd842");
    ell(tx - 0.3 * sc, ty - 0.3 * sc, 0.42 * sc, 0.42 * sc, "#fff9cc");
}

// Whimsical minimalist LocoRoco storybook lollipop tree on distant hills.
fn draw_loco_tree(x: f64, y: f64, h: f64, r: f64, col: const u8[:], hi: const u8[:], sway: f64) {
    line_w(x, y + 1.0, x + sway, y - h, "#9c6342", 1.35);
    ell(x + sway, y - h - r * 0.45, r, r * 0.92, col);
    ell(x + sway - r * 0.26, y - h - r * 0.72, r * 0.46, r * 0.38, hi);
}

fn draw_world(time: f64) {
    let sway = sin(time * 2.4) * 0.65 + sin(w.tilt) * 1.8;

    // 1. Radiant warm-cyan-to-buttercream LocoRoco storybook sky!
    grad_rect(0, 0, 160, 44, "#4dc4f5", "#9be8ff");
    grad_rect(0, 43, 160, 57, "#9be8ff", "#effad9");

    // Cheerful LocoRoco sun with warm glow and gently turning petal rays.
    let sx = 136.0;
    let sy = 17.0;
    radial_glow(sx, sy, 24.0, "#fff29e88", "#fff29e00");
    for k in 8 {
        let a = (k as f64) * PI / 4.0 + time * 0.28;
        ell(sx + cos(a) * 9.5, sy + sin(a) * 9.5, 2.1, 2.1, "#ffe675");
    }
    ell(sx, sy, 7.6, 7.6, "#ffda47");
    ell(sx - 1.4, sy - 1.4, 4.6, 4.6, "#fff7bd");

    // Puffy stylized clouds drifting calmly across the sky.
    let c1 = (24.0 + time * 1.8) % 192.0 - 16.0;
    let c2 = (106.0 + time * 1.2) % 192.0 - 16.0;
    let c3 = (64.0 + time * 0.9) % 192.0 - 16.0;
    draw_cloud(c1, 20.0, 0.95);
    draw_cloud(c2, 13.0, 0.78);
    opacity(0.8);
    draw_cloud(c3, 33.0, 0.62);
    opacity(1);

    // 2. Bright rolling lime & emerald storybook background hills + lollipop trees!
    ell(36, 98, 62, 34, "#a6eb78");
    ell(36, 102, 58, 30, "#8ee067");
    ell(128, 100, 68, 36, "#7fd968");
    ell(128, 105, 64, 32, "#6ac95a");
    draw_loco_tree(22, 68, 7.5, 4.6, "#ff7c8a", "#ffb0b8", sway * 0.7);
    draw_loco_tree(54, 71, 6.0, 3.8, "#52cf7c", "#96f2a8", sway * 0.6);
    draw_loco_tree(112, 69, 8.2, 5.0, "#ffd447", "#fff09c", sway * 0.75);
    draw_loco_tree(144, 67, 6.8, 4.2, "#4ec99e", "#8ef2cc", sway * 0.65);

    // 3. Cheerful painted flowers rooted along the playable hill contour (behind Kulche).
    draw_flower(14.0, ground_at(14.0), 0.95, "#ff7a96", sway);
    draw_flower(54.0, ground_at(54.0), 0.85, "#ffffff", -sway * 0.8);
    draw_flower(88.0, ground_at(88.0), 1.05, "#ff876b", sway * 0.9);
    draw_flower(116.0, ground_at(116.0), 0.90, "#75dcff", -sway * 0.7);
    draw_flower(148.0, ground_at(148.0), 0.88, "#fff2f8", sway * 0.85);

    // 4. Playable foreground rolling hills (exact match to `hills[i]` collision heightfield!).
    for i in 80 {
        let x = (i as f64) * 2.0;
        let a = hills[i * 2];
        let b = hills[i * 2 + 2];
        // Bold warm terracotta storybook earth with playful lighter rhythm bands.
        let stripe = (i / 3) % 2 == 0;
        quad(x, a + 4.0, x + 2.2, b + 4.0, x + 2.2, 100, x, 100, if stripe { "#cf7740" } else { "#be6835" });
        // Lush emerald grass turf & radiant sunlit lime top ribbon!
        quad(x, a, x + 2.2, b, x + 2.2, b + 5.0, x, a + 5.0, "#3ec259");
        quad(x, a, x + 2.2, b, x + 2.2, b + 2.1, x, a + 2.1, "#98f564");
        // Crisp storybook vector contour stroke right along the hill surface.
        line_w(x, a, x + 2.0, b, "#297d3b", 0.65);
    }

    // Subtle top-center tilt indicator when tipping the world left or right.
    if abs(w.tilt) > 0.03 {
        let dir = if w.tilt > 0 { 1.0 } else { -1.0 };
        let mag = clamp(abs(w.tilt) / 0.5, 0.0, 1.0);
        opacity(0.65 * mag);
        round_rect(68, 4, 24, 6.2, 3.0, "#1c4b6e");
        opacity(0.95 * mag);
        line_w(80.0 - dir * 5.0, 7.1, 80.0 + dir * 5.0, 7.1, "#ffe466", 1.0);
        tri(80.0 + dir * 7.5, 7.1, 80.0 + dir * 3.5, 5.2, 80.0 + dir * 3.5, 9.0, "#ffe466");
        opacity(1);
    }
}

fn draw_blob(wire: bool, pressure: f64, time: f64) {
    let cx, cy = centre();

    // Find topmost & bottommost ring vertices + bounding extents for organic squash-and-stretch details!
    var top_idx: i64 = 0;
    var min_y = w.y[0];
    var max_y = w.y[0];
    var min_x = w.x[0];
    var max_x = w.x[0];
    var avg_vx = 0.0;
    for i in N {
        if w.y[i] < min_y { min_y = w.y[i]; top_idx = i; }
        if w.y[i] > max_y { max_y = w.y[i]; }
        if w.x[i] < min_x { min_x = w.x[i]; }
        if w.x[i] > max_x { max_x = w.x[i]; }
        avg_vx += w.vx[i];
    }
    avg_vx = avg_vx / (N as f64);
    let rx = max(5.0, (max_x - min_x) * 0.5);
    let ry = max(4.0, (max_y - min_y) * 0.5);

    // Soft ground contact shadow directly below Kulche!
    let gy = ground_at(cx);
    let height_above = max(0.0, gy - max_y);
    let sh_alpha = clamp(0.32 * (1.0 - height_above / 42.0), 0.0, 0.32);
    if sh_alpha > 0.01 {
        opacity(sh_alpha);
        ell(cx, gy + 0.3, rx * (0.85 - height_above * 0.008), 1.9, "#1c4a26");
        opacity(1);
    }

    // Musical bobbing hair tuft perched right on top of the topmost soft-body node!
    let tx = w.x[top_idx];
    let ty = w.y[top_idx];
    let wag = sin(time * 9.0) * 1.1 - clamp(avg_vx * 0.03, -2.2, 2.2);
    line_w(tx, ty + 0.5, tx - 1.4 + wag * 0.6, ty - 4.2, "#4a2a14", 1.2);
    line_w(tx, ty + 0.5, tx + 1.8 + wag, ty - 3.6, "#4a2a14", 1.1);
    ell(tx - 1.5 + wag * 0.6, ty - 4.4, 0.9, 0.9, "#4a2a14");
    ell(tx + 1.9 + wag, ty - 3.8, 0.85, 0.85, "#4a2a14");

    // Golden LocoRoco body: seamless triangle fan from centroid with subtle bottom shading!
    for i in N {
        let j = (i + 1) % N;
        tri(cx, cy, w.x[i], w.y[i], w.x[j], w.y[j], "#ffd736");
        // Subtle warm golden-amber rim on the bottom half for plush 3D storybook softness.
        if (w.y[i] + w.y[j]) * 0.5 > cy + ry * 0.25 {
            let ix0 = cx + (w.x[i] - cx) * 0.72;
            let iy0 = cy + (w.y[i] - cy) * 0.72;
            let ix1 = cx + (w.x[j] - cx) * 0.72;
            let iy1 = cy + (w.y[j] - cy) * 0.72;
            quad(ix0, iy0, w.x[i], w.y[i], w.x[j], w.y[j], ix1, iy1, "#f2b622");
        }
        line_w(cx, cy, w.x[i], w.y[i], "#ffd736", 0.5);
    }

    // Crisp dark-caramel vector outline smoothly wrapping all 24 soft-body spring nodes.
    for i in N {
        let j = (i + 1) % N;
        line_w(w.x[i], w.y[i], w.x[j], w.y[j], "#c97414", 1.35);
    }

    // Soft glossy upper-left specular shine scaling gently with blob deformation!
    let shine_sc = clamp(min(rx, ry) / R, 0.45, 1.15);
    save();
    translate(cx - rx * 0.36, cy - ry * 0.44);
    rotate(-0.48);
    ell(0.0, 0.0, 3.2 * shine_sc, 1.35 * shine_sc, "#fff7bf");
    ell(-0.6 * shine_sc, -0.25 * shine_sc, 1.5 * shine_sc, 0.6 * shine_sc, "#ffffff");
    restore();

    // Expressive LocoRoco face (scales cleanly inside the squishing blob!).
    let fsc = clamp(min(rx, ry) / R, 0.52, 1.12);
    let look = sin(w.tilt) * 2.5 * fsc;
    let ex_off = 3.4 * fsc;
    let ey = cy - 1.4 * fsc;
    let wink = (time % 3.4) > 3.16;
    let joyful = !w.touching;

    // Left eye (glossy dark oval with twin white catchlights, or happy arc in mid-air).
    if joyful {
        arc_stroke(cx - ex_off + look, ey + 0.5 * fsc, 1.75 * fsc, PI * 1.1, PI * 1.9, "#291810", 1.15 * fsc);
    } else {
        ell(cx - ex_off + look, ey, 1.85 * fsc, 2.25 * fsc, "#241410");
        ell(cx - ex_off + look - 0.5 * fsc, ey - 0.7 * fsc, 0.65 * fsc, 0.72 * fsc, "#ffffff");
        ell(cx - ex_off + look + 0.45 * fsc, ey + 0.6 * fsc, 0.32 * fsc, 0.32 * fsc, "#ffffff");
    }

    // Right eye (playful periodic wink!).
    if joyful || wink {
        arc_stroke(cx + ex_off + look, ey + 0.5 * fsc, 1.75 * fsc, PI * 1.1, PI * 1.9, "#291810", 1.15 * fsc);
    } else {
        ell(cx + ex_off + look, ey, 1.85 * fsc, 2.25 * fsc, "#241410");
        ell(cx + ex_off + look - 0.5 * fsc, ey - 0.7 * fsc, 0.65 * fsc, 0.72 * fsc, "#ffffff");
        ell(cx + ex_off + look + 0.45 * fsc, ey + 0.6 * fsc, 0.32 * fsc, 0.32 * fsc, "#ffffff");
    }

    // Plump rosy coral-pink LocoRoco cheeks!
    ell(cx - 5.9 * fsc + look * 0.7, cy + 1.5 * fsc, 1.65 * fsc, 1.05 * fsc, "#ff7b82");
    ell(cx + 5.9 * fsc + look * 0.7, cy + 1.5 * fsc, 1.65 * fsc, 1.05 * fsc, "#ff7b82");

    // Happy singing LocoRoco mouth (delighted open "O" song when hopping, warm smile on ground!).
    if joyful {
        ell(cx + look * 0.9, cy + 2.4 * fsc, 1.95 * fsc, 2.25 * fsc, "#3b1714");
        ell(cx + look * 0.9, cy + 3.2 * fsc, 1.25 * fsc, 0.95 * fsc, "#ff5e6c");
    } else {
        arc_stroke(cx + look * 0.9, cy + 1.0 * fsc, 2.5 * fsc, 0.25, PI - 0.25, "#3b1714", 1.0 * fsc);
    }

    if wire {
        // Crisp springs + magenta outward pressure vectors + ringed vertices.
        let a = max(area(), PI * R * R * 0.25);
        let p = pressure * 340.0 * PI * R * R * 0.995 / a;
        for i in N {
            let j = (i + 1) % N;
            let ex = w.x[j] - w.x[i];
            let ey = w.y[j] - w.y[i];
            let mx = (w.x[i] + w.x[j]) * 0.5;
            let my = (w.y[i] + w.y[j]) * 0.5;
            let s = p * 0.0035;
            line_w(mx, my, mx + ey * s, my - ex * s, "#ff2bd6", 0.75);
            line_w(w.x[i], w.y[i], w.x[j], w.y[j], "#181430", 0.85);
        }
        for i in N {
            ell(w.x[i], w.y[i], 1.15, 1.15, "#ffffff");
            ell(w.x[i], w.y[i], 0.7, 0.7, "#181430");
        }
    }
}

export "soft-body" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let pressure = number_control("pressure", 1);
    let stiff = number_control("stiffness", 1);
    let wire = toggle("wire");
    let steps, reset = advance(time, dt, LOOP);
    if reset || !hills_ready { restart(); }
    for i in steps {
        step(tick(replay()), pressure, stiff);
    }
    draw_world(time);
    draw_blob(wire, pressure, time);
}
