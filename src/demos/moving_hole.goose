namespace moving_hole_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// You are the hole. Nothing gets pushed: each thing keeps asking what is under its middle. When
// that is no longer the ground, it tips over the edge, and everything swallowed makes you wider.

let LOOP = 26.0;
let MANY = 46;

struct Thing { x: f64 = 0, y: f64 = 0, r: f64 = 1, kind: i64 = 0, fall: f64 = -9, dx: f64 = 0, dy: f64 = 0, tip: f64 = 0 }
struct World { all: Thing[46] = [Thing {}; 46], x: f64 = 40, y: f64 = 70, vx: f64 = 0, vy: f64 = 0, size: f64 = 5, area: f64 = 25, got: i64 = 0, gulp: f64 = -9, stuck: i64 = 0 }
var w = World {};

// 0 flower, 1 cone, 2 crate, 3 hen, 4 tree, 5 car, 6 stall, 7 house
let WIDTHS = [1.6, 2.0, 3.0, 2.2, 4.2, 5.4, 6.6, 10.5];

fn start() {
    w = World {};
    var seed = 8;
    for i in MANY {
        let k = if i < 3 { 7 } else if i < 7 { 6 } else if i < 11 { 5 } else if i < 18 { 4 } else if i < 26 { 2 } else if i < 32 { 3 } else if i < 39 { 1 } else { 0 };
        var x = 0.0; var y = 0.0;
        // Try until there is room.
        for n in 60 {
            x = 12 + 136 * roll_dice(seed); y = 22 + 70 * roll_dice(seed);
            var free = hypot(x - 40, y - 70) > 9 + WIDTHS[k];
            for j in i { if hypot(w.all[j].x - x, w.all[j].y - y) < w.all[j].r + WIDTHS[k] + 1.4 { free = false; } }
            if free { break; }
        }
        w.all[i] = Thing { x: x, y: y, r: WIDTHS[k], kind: k, .. };
    }
}

fn step(ctrl: Pad, grow: f64, checks: bool) {
    let now = sim_time();
    let n = max(1.0, hypot(ctrl.x, ctrl.y));
    w.vx += (ctrl.x / n * 25 - w.vx) * 7 * STEP; w.vy += (ctrl.y / n * 25 - w.vy) * 7 * STEP;
    w.x = clamp(w.x + w.vx * STEP, 8, 152); w.y = clamp(w.y + w.vy * STEP, 18, 97);
    w.size += (sqrt(w.area) - w.size) * 5 * STEP;
    for &a in w.all {
        if a.fall > 0 { a.x += (w.x - a.x) * 6 * STEP; a.y += (w.y - a.y) * 6 * STEP; continue; }
        let d = hypot(a.x - w.x, a.y - w.y);
        // Too wide for the hole: it only leans over the edge.
        let fits = a.r < w.size * 0.98;
        let over = clamp((w.size + a.r * 0.5 - d) / max(a.r, 1.0), 0, 1);
        a.tip += ((if over > 0 { if fits { over * 0.7 } else { over * 0.16 } } else { 0.0 }) - a.tip) * 12 * STEP;
        a.dx = (w.x - a.x) / max(d, 0.1); a.dy = (w.y - a.y) / max(d, 0.1);
        if d < w.size - a.r * 0.35 && (fits || !checks) { a.fall = now; w.got += 1; w.gulp = now; w.area += a.r * a.r * grow / 100; }
        else if over > 0.2 && fits { a.x += a.dx * 9 * STEP; a.y += a.dy * 9 * STEP; }
    }
}

fn pilot(t: f64, checks: bool) -> Input {
    if t < 0.6 { return Input {}; }
    // Always the nearest thing that fits. If nothing has to fit, start with the biggest.
    var best = 999.0; var gx = 0.0; var gy = 0.0;
    for a in w.all { if a.fall < 0 && (!checks || a.r < w.size * 0.93) { let d = hypot(a.x - w.x, a.y - w.y) - a.r * (if checks { 3.0 } else { 40.0 }); if d < best { best = d; gx = a.x - w.x; gy = a.y - w.y; } } }
    if best > 900 { return Input {}; }
    let d = hypot(gx, gy);
    return Input { x: if d > 1 { gx / d } else { 0.0 }, y: if d > 1 { gy / d } else { 0.0 }, .. };
}

fn thing3(kind: i64, i: i64, t: f64) {
    if kind == 0 { rod3(0, 0, 0, 0, 0, 3, 0.5, "#4f9f44"); shape3(BALL, 0, 0, 3.6, 2.6, 2.6, 2, ["#ff6f9a", "#ffd24a", "#ffffff"][i % 3]); }
    else if kind == 1 { shape3(BLOCK, 0, 0, 0.4, 4, 4, 0.8, "#ff7a2a"); shape3(CONE, 0, 0, 3.4, 3.2, 3.2, 6, "#ff7a2a"); shape3(DRUM, 0, 0, 3.2, 2.4, 2.4, 1.2, "#ffffff"); }
    else if kind == 2 { crate3(0, 0, 0, 5, i); }
    else if kind == 3 { shape3(BALL, 0, 0, 2.6, 5, 3.8, 3.8, "#ffffff"); shape3(BALL, 2, 0, 5, 2.6, 2.6, 2.8, "#ffffff"); shape3(CONE, 3.6, 0, 4.8, 1, 1, 1.6, "#ffb020", 0, 0, 0, PI / 2); shape3(BALL, 2, 0, 6.6, 1.2, 0.8, 1.4, "#ff4b4b"); for k in 2 { shape3(BALL, 2.9, k * 1.6 - 0.8, 5.4, 0.5, 0.5, 0.6, "#22264a"); } }
    else if kind == 4 { leafy3(0, 0, 0, 0.95, i % 3); }
    else if kind == 5 { car3(0, 0, 0, 0, ["#ff4b5c", "#3f8bff", "#ffc02e", "#43c77a"][i % 4], 0.92); }
    else if kind == 6 { for k in 4 { rod3((k % 2) * 9 - 4.5, (k / 2) * 7 - 3.5, 0, (k % 2) * 9 - 4.5, (k / 2) * 7 - 3.5, 9, 0.8, "#8a5634"); } shape3(BLOCK, 0, 0, 3, 10, 7, 2, "#c98a4c", GRAIN); for k in 5 { shape3(BLOCK, -4.8 + k * 2.4, 0, 9.6, 2.4, 9.4, 1.4, if k % 2 == 0 { ["#ff5d5d", "#5f9fff", "#ffb020", "#5fb84c"][i % 4] } else { "#ffffff" }); } for k in 4 { shape3(BALL, -3.4 + k * 2.2, 1, 4.6, 2, 2, 2, ["#ff7a2a", "#ff4b4b", "#a8d84a", "#ffd24a"][k]); } }
    else { lodge3(0, 0, 0, 1.5, ["#e05a4a", "#3f86c4", "#8a5cc4"][i % 3]); }
}

export "moving-hole" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let grow = number_control("grow", 45);
    let checks = toggle("fits");
    let steps, reset = advance(time, dt, LOOP);
    if reset { start(); }
    for i in steps { step(tick(pilot(sim_time(), checks)), grow, checks); }
    let t = sim_time();
    scene3(t, 0, 0.94, 1.0, "#8fd4f0", "#fff0d0", 80, 56, 0, 420);
    shape3(BLOCK, 80, 50, -5, 700, 600, 8.4, "#eec98a", GRAIN);
    for i in 24 { shape3(DRUM, -8 + 180 * scenic_seed(i * 3.0), 8 + 102 * scenic_seed(i * 3.0 + 1), -0.75, 12 + 14 * scenic_seed(i + 5.0), 8 + 9 * scenic_seed(i + 7.0), 0.4, "#e6bd7c"); }
    for i in 7 { let x = -12 + i * 30.0; let s = scenic_seed(i + 60.0); shape3(BLOCK, x, -24, 8, 28, 18, 24 + 20 * s, if i % 2 == 0 { "#e08a6a" } else { "#e89a78" }, GRAIN); shape3(BLOCK, x, -24, 20 + 10 * s, 30, 20, 3, "#f0b08a", GRAIN); }
    for i in 14 { let x = -4 + i * 13.0; rod3(x, 15, 0, x, 15, 6, 1.2, "#b5784a"); if i > 0 { for k in 2 { rod3(x - 13, 15, 2.6 + k * 2.4, x, 15, 2.6 + k * 2.4, 0.9, "#c98a5c"); } } }
    // The hole: a dark shaft with a lit rim. Rings that get darker make it look deep.
    let s = w.size + 0.8 * max(0.0, 1 - (t - w.gulp) / 0.25);
    shape3(DRUM, w.x, w.y, -0.5, 2 * s + 2, 2 * s + 2, 0.5, "#fff0c8", GRAIN);
    shape3(DRUM, w.x, w.y, -0.35, 2 * s, 2 * s, 0.5, "#a86a44", GRAIN);
    shape3(DRUM, w.x, w.y + s * 0.1, -0.25, 1.94 * s, 1.8 * s, 0.5, "#6a3c2c");
    shape3(DRUM, w.x, w.y + s * 0.16, -0.15, 1.84 * s, 1.62 * s, 0.5, "#38202a");
    shape3(DRUM, w.x, w.y + s * 0.22, -0.05, 1.7 * s, 1.44 * s, 0.5, "#140d18");
    for a, i in w.all {
        let u = t - a.fall;
        if a.fall > 0 {
            if u > 0.6 { continue; }
            // Going down: smaller, turning, gone.
            push3(a.x, a.y, 0.4, i + u * 5, 0, u * 2.4, 1 - u / 0.6); thing3(a.kind, i, t); pop3();
            continue;
        }
        let axis = atan2(a.dy, a.dx);
        push3(a.x, a.y, 0, axis, 0, a.tip); push3(0, 0, 0, i * 1.3 - axis + (if a.kind == 3 { 0.4 * sin(t * 2 + i) } else if a.kind > 5 { -i * 1.3 } else { 0.0 })); thing3(a.kind, i, t); pop3(); pop3();
    }
    if t - w.gulp < 0.4 { ring3(w.x, w.y, 0.6, s + 5 * (t - w.gulp) / 0.4, 0.8, "#fff6c4"); }
    finish3();
    counter("SWALLOWED", w.got, 4, 3, 46, "#7df7a8");
    counter("LEFT", MANY - w.got, 54, 3, 30);
    counter("WIDTH", w.size * 2, 118, 3, 38, "#ffe27a");
}
