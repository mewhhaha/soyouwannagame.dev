namespace multi_target_camera_lesson;
import stage;
import kit;
import std;
import math;

// A camera for several players: find the box around all of them, put the camera in the middle
// of it, and zoom out until the box fits inside the screen with a margin to spare.

let LOOP = 14.0;
let WW = 480.0;          // the world
let WH = 300.0;
let SPEED = 70.0;
let ZOOM_MAX = 1.1;      // a lone player is never zoomed in more than this
let FOLLOW_ZOOM = 0.8;   // the zoom when the camera only follows player one

struct Guy { x: f64 = 240, y: f64 = 150 }
struct World {
    p: Guy[4] = [Guy {}; 4],
    cx: f64 = 240, cy: f64 = 150, zoom: f64 = 1,
}
var w = World {};

// The four wander in and out from the middle of the world, two turning one way and two the other,
// so they gather, drift to the corners and come back together once per loop.
fn target(i: i64, t: f64) -> Guy {
    let a = 2 * PI * t / LOOP;
    let s = 0.5 - 0.5 * cos(a);
    let dir = if i % 2 == 0 { 1.0 } else { -1.0 };
    let th = i * PI / 2 + 0.6 + dir * a * (1.0 + i * 0.25);
    return Guy { x: 240 + (16 + 206 * s) * cos(th), y: 150 + (12 + 124 * s) * sin(th) };
}

fn steer(g: Guy, tx: f64, ty: f64) -> Input {
    let dx = tx - g.x;
    let dy = ty - g.y;
    let len = hypot(dx, dy);
    if len < 0.01 { return Input {}; }
    let k = min(1.0, len / 10.0) / len;
    return Input { x: dx * k, y: dy * k };
}

fn bounds() -> f64[4] {
    var x0 = 1000.0;
    var y0 = 1000.0;
    var x1 = -1000.0;
    var y1 = -1000.0;
    for g in w.p {
        x0 = min(x0, g.x);
        y0 = min(y0, g.y);
        x1 = max(x1, g.x);
        y1 = max(y1, g.y);
    }
    return [x0, y0, x1, y1];
}

// Where the camera wants to be: the middle of the box, and the zoom that fits it.
fn want(frame: bool, margin: f64, limit: f64) -> f64[3] {
    if !frame { return [w.p[0].x, w.p[0].y, FOLLOW_ZOOM]; }
    let b = bounds();
    let bw = max(b[2] - b[0], 1.0);
    let bh = max(b[3] - b[1], 1.0);
    let fit = min((160 - 2 * margin) / bw, (100 - 2 * margin) / bh);
    return [(b[0] + b[2]) / 2, (b[1] + b[3]) / 2, clamp(fit, limit, ZOOM_MAX)];
}

fn step(frame: bool, margin: f64, limit: f64, smooth: f64) {
    let t = sim_time();
    let c = tick(steer(w.p[0], target(0, t).x, target(0, t).y));
    for i in 4 {
        var g .= w.p[i];
        let inp = if i == 0 { Input { x: c.x, y: c.y } } else { steer(g, target(i, t).x, target(i, t).y) };
        g.x = clamp(g.x + inp.x * SPEED * STEP, 4.0, WW - 4);
        g.y = clamp(g.y + inp.y * SPEED * STEP, 4.0, WH - 4);
    }
    // Ease the camera toward its wish, and ease the zoom in log space so zooming in and out feel alike.
    let g = want(frame, margin, limit);
    let k = if smooth < 0.02 { 1.0 } else { 1 - exp(-STEP / smooth) };
    w.cx += (g[0] - w.cx) * k;
    w.cy += (g[1] - w.cy) * k;
    w.zoom = exp(log(w.zoom) + (log(g[2]) - log(w.zoom)) * k);
}

// ---- drawing ----

fn draw_world() {
    for j in 0..8 {
        for i in 0..12 {
            rect(i * 40, j * 40, 40, 40, if (i + j) % 2 == 0 { "#2b3a4a" } else { "#263543" });
        }
    }
    rect(0, 140, WW, 20, "#3a4a58");
    rect(230, 0, 20, WH, "#3a4a58");
    ell(110, 80, 40, 24, "#1d4a8a");
    ell(110, 80, 34, 19, WATER);
    ell(380, 230, 44, 26, "#1d4a8a");
    ell(380, 230, 38, 21, WATER);
    for i in 34 {
        let x = 14 + (i * i * 131 + i * 977 + 71) % 452;
        let y = 14 + (i * i * 313 + i * 541 + 17) % 272;
        ell(x + 1.5, y + 3, 8, 8, "#0c1a15");
        ell(x, y, 8, 8, "#1c7a56");
        ell(x - 1.5, y - 2, 5.5, 5.5, LEAF);
    }
    box(0, 0, WW, WH, "#0e0f18");
}

fn draw_player(i: i64, sx: f64, sy: f64) {
    let cols = [SKY, GOLD, PINK, MINT];
    ell(sx, sy + 1.5, 4.8, 3.6, "#06080c");
    ell(sx, sy, 4.6, 4.6, INK);
    ell(sx, sy, 3.8, 3.8, cols[i]);
    ell(sx - 1.1, sy - 1.3, 1.3, 1.3, WHITE);
    label_number(i + 1, 0, sx, sy - 12, WHITE, 4.5, 1.0);
}

export "multi-target-camera" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let frame = toggle("frame");
    let show_box = toggle("box");
    let margin = number_control("margin", 14);
    let limit = number_control("limit", 0.3);
    let smooth = number_control("smooth", 0.35);
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World {};
        for i in 4 {
            w.p[i] = target(i, 0);
        }
        let g = want(frame, margin, limit);
        w.cx = g[0];
        w.cy = g[1];
        w.zoom = g[2];
    }
    for i in steps {
        step(frame, margin, limit, smooth);
    }

    // The world through the camera.
    save();
    translate(80, 50);
    scale(w.zoom, w.zoom);
    translate(-w.cx, -w.cy);
    draw_world();
    restore();

    // The box around everyone, and the frame it is being fitted to.
    if show_box {
        let b = bounds();
        let x0 = 80 + (b[0] - w.cx) * w.zoom;
        let y0 = 50 + (b[1] - w.cy) * w.zoom;
        dash_box(x0, y0, (b[2] - b[0]) * w.zoom, (b[3] - b[1]) * w.zoom, WHITE, 2.5);
        dash_box(margin, margin, 160 - 2 * margin, 100 - 2 * margin, "#6b7194", 1.5);
    }
    var seen = 0;
    for i in 4 {
        let sx = 80 + (w.p[i].x - w.cx) * w.zoom;
        let sy = 50 + (w.p[i].y - w.cy) * w.zoom;
        if sx > 0 && sx < 160 && sy > 0 && sy < 100 {
            seen += 1;
            draw_player(i, sx, sy);
        }
    }
    label("ON SCREEN", 4, 3, if seen < 4 { RED } else { MINT }, 4.5);
    label_number(seen, 0, 37, 3, if seen < 4 { RED } else { MINT }, 4.5);
    label("/ 4", 41, 3, if seen < 4 { RED } else { MINT }, 4.5);
}
