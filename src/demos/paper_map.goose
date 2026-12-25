namespace paper_map_lesson;
import stage;
import kit;
import wayfarer;
import std;
import math;

// The map is a thing in the world. You hold it, it covers what is behind it, and nobody waits
// while you read. The way to find yourself on it is to look up and match what you see.

let LOOP = 21.0;
let EYE = 8.0;

struct World {
    x: f64 = 12, y: f64 = 64, heading: f64 = -0.35, stride: f64 = 0,
    map: f64 = 0,            // 0 is put away, 1 is held up
    wolf: f64 = 58,          // how far away the wolf is
    side: f64 = 0.5,         // and on which side of the view
    lunge: f64 = -9,
    calm: f64 = 0,
}
var w = World {};

let TOWER = [140.0, 22.0];
let LAKE = [92.0, 76.0];
let LODGE = [62.0, 24.0];
let STONES = [112.0, 52.0];
let ROUTE = [[12.0, 64.0], [40.0, 50.0], [74.0, 47.0], [98.0, 34.0], [124.0, 29.0]];

// Nobody playing: read, look up, walk to the next bend, read again.
fn replay() -> Input {
    let t = sim_time();
    let read = (t > 1.4 && t < 4.4) || (t > 9.6 && t < 12.8) || (t > 17 && t < 19.4);
    var goal = 1;
    while goal < 4 && w.x > ROUTE[goal][0] - 3 { goal += 1; }
    let want = atan2(ROUTE[goal][1] - w.y, ROUTE[goal][0] - w.x);
    let walk = if (t > 5.2 && t < 9.4) || (t > 13.4 && t < 17) { -1.0 } else { 0.0 };
    return Input { x: if walk != 0 { clamp(turn_to(w.heading, want) * 4, -1, 1) } else { 0.0 }, y: walk, jump: false, action: read };
}

fn step(ctrl: Pad, pause: bool) {
    let now = sim_time();
    let hurt = now - w.lunge < 1.0;
    w.map = settle(w.map, if ctrl.action && !hurt { 1.0 } else { 0.0 }, 9, STEP);
    let reading = w.map > 0.5;
    w.heading += ctrl.x * 1.1 * STEP;
    let pace = -min(ctrl.y, 0.0) * (if reading { 4.5 } else { 12.5 });
    let nx = w.x + pace * cos(w.heading) * STEP;
    let ny = w.y + pace * sin(w.heading) * STEP;
    let wet = hypot((nx - LAKE[0]) / 20, (ny - LAKE[1]) / 13) < 1.1;
    let far = hypot(nx - TOWER[0], ny - TOWER[1]) > 10 && hypot(nx - LODGE[0], ny - LODGE[1]) > 10;
    if !wet && far { w.x = clamp(nx, 6, 146); w.y = clamp(ny, 8, 92); }
    w.stride += pace * STEP;
    if pause && reading { return; }
    // The wolf creeps in behind the raised map and backs off when it is seen.
    if reading { w.wolf -= 11.5 * STEP; } else { w.wolf = min(58.0, w.wolf + 17 * STEP); }
    if w.wolf < 9 && !hurt { w.lunge = now; w.wolf = 26; }
}

// ---- the valley ----

fn tower3(size: f64) {
    push3(0, 0, 0, 0, 0, 0, size);
    for k in 5 { shape3(DRUM, 0, 0, 5 + k * 9.4, 13 - k * 1.4, 13 - k * 1.4, 9.6, if k % 2 == 0 { "#fff1dc" } else { "#e8524f" }, GRAIN); }
    shape3(DRUM, 0, 0, 48.6, 10, 10, 1.6, "#5a4a72");
    shape3(DRUM, 0, 0, 52.4, 6, 6, 7, "#ffe48a", NEON);
    shape3(CONE, 0, 0, 59, 10, 10, 7, "#e8524f");
    pop3();
}
fn stones3(size: f64) {
    push3(0, 0, 0, 0, 0, 0, size);
    for k in 6 {
        let a = k * PI / 3;
        shape3(ROUND, 9 * cos(a), 9 * sin(a), 5, 3.4, 4.4, 11 + 2 * sin(k * 2.0), "#a9b0c4", GRAIN, a, 0, 0.06 * sin(k * 3.0));
        if k % 2 == 0 { shape3(ROUND, 9 * cos(a + 0.52), 9 * sin(a + 0.52), 11.8, 4, 12, 2.6, "#bcc3d4", GRAIN, a + 0.52); }
    }
    pop3();
}

fn valley(t: f64) {
    shape3(BLOCK, 80, 50, -3, 700, 700, 6, "#8fbf5a", GRAIN);
    // The path, in worn patches.
    for i in 4 {
        let a = ROUTE[i];
        let b = ROUTE[i + 1];
        for k in 9 {
            let u = k / 9.0;
            shape3(DRUM, a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u + sin(k * 2.0 + i), 0.02, 7, 5.4, 0.3, if k % 2 == 0 { "#e6c78c" } else { "#dcb97c" }, GRAIN);
        }
    }
    shape3(DRUM, LAKE[0], LAKE[1], 0, 44, 30, 0.5, "#e6d6a0", GRAIN);
    shape3(DRUM, LAKE[0], LAKE[1], 0.2, 40, 26, 0.6, "#3fa6d8", WAVES);
    push3(TOWER[0], TOWER[1], 0); tower3(1); pop3();
    push3(STONES[0], STONES[1], 0); stones3(0.8); pop3();
    lodge3(LODGE[0], LODGE[1], 0, 1.5, "#d8503f");
    // Woods and boulders, away from the path and the landmarks.
    for i in 95 {
        let x = 4 + 190 * scenic_seed(i * 3.0);
        let y = -45 + 190 * scenic_seed(i * 3.0 + 1);
        var clear = hypot((x - LAKE[0]) / 23, (y - LAKE[1]) / 16) > 1 && hypot(x - TOWER[0], y - TOWER[1]) > 13
            && hypot(x - LODGE[0], y - LODGE[1]) > 14 && hypot(x - STONES[0], y - STONES[1]) > 12 && hypot(x - w.x, y - w.y) > 9;
        for k in 4 {
            let a = ROUTE[k];
            let b = ROUTE[k + 1];
            let u = clamp(((x - a[0]) * (b[0] - a[0]) + (y - a[1]) * (b[1] - a[1])) / ((b[0] - a[0]) * (b[0] - a[0]) + (b[1] - a[1]) * (b[1] - a[1])), 0.0, 1.0);
            if hypot(a[0] + (b[0] - a[0]) * u - x, a[1] + (b[1] - a[1]) * u - y) < 10 { clear = false; }
        }
        if !clear { continue; }
        if i % 6 == 0 { shape3(ROCK, x, y, 1.4, 6, 5, 5, "#a9a4b0", GRAIN, i); } else { pine3(x, y, 0, 0.9 + 0.7 * scenic_seed(i * 7.0)); }
    }
    for i in 110 {
        let x = 160 * scenic_seed(i * 5.0 + 2);
        let y = 110 * scenic_seed(i * 5.0 + 3) - 5;
        if hypot((x - LAKE[0]) / 23, (y - LAKE[1]) / 16) < 1 { continue; }
        // Things right under the nose shrink away, so they never cover the view.
        let near = smoothly(13, 26, hypot(x - w.x, y - w.y));
        shape3(CONE, x, y, 0.8, 0.7, 0.7, 2.4 * near, "#6fa548", 0, 0, 0, 0.2 * sin(t * 2 + x));
        if i % 3 == 0 { shape3(BALL, x + 0.4, y, 2 * near, 0.8 * near, 0.8 * near, 0.8 * near, if i % 2 == 0 { "#fff3b0" } else { "#ff8fa8" }); }
    }
    // Far hills in the haze.
    for i in 14 {
        let a = -1.9 + i * 0.29;
        shape3(PEAK, 80 + 190 * cos(a), 50 + 190 * sin(a), 18 + 9 * sin(i * 2.1), 90, 90, 50 + 24 * sin(i * 1.7), if i % 2 == 0 { "#7f9fc4" } else { "#93aed0" });
    }
    for i in 6 {
        let a = -1.3 + i * 0.45 + t * 0.004;
        shape3(BALL, 80 + 170 * cos(a), 50 + 170 * sin(a), 74 + 8 * sin(i * 3.0), 20, 46, 9, "#fff4e4");
        shape3(BALL, 80 + 168 * cos(a + 0.06), 50 + 168 * sin(a + 0.06), 79 + 8 * sin(i * 3.0), 16, 24, 11, "#fff4e4");
    }
}

fn wolf3(creep: f64, t: f64, leap: f64) {
    let fur = "#4b4a66";
    let gait = t * 7;
    let low = -1.1 * creep;
    shape3(ROUND, 0, 0, 6 + low, 9, 3.8, 4.2, fur, GRAIN);
    shape3(BALL, 3.4, 0, 6.8 + low, 5, 5, 5.6, "#5d5c7c", GRAIN);
    rod3(-4.4, 0, 6.6 + low, -9, 0.8 * sin(t * 4), 5.4 + low, 1.0, fur);
    for i in 4 {
        let x = if i < 2 { 3.0 } else { -3.4 };
        let s = (i % 2) * 2 - 1.0;
        let step = sin(gait + i * PI / 2 + (if i > 1 { 1.0 } else { 0.0 }));
        rod3(x, s * 1.4, 5 + low, x + step * 1.6 + leap * (if i < 2 { 4.0 } else { -3.0 }), s * 1.4, 0.5 + leap * 3, 0.7, fur);
    }
    push3(6.6, 0, 8 + low, 0, 0, 0.15);
    shape3(ROUND, 0, 0, 0, 4.4, 4.2, 4, "#5d5c7c", GRAIN);
    shape3(ROUND, 2.8, 0, -0.8, 3.4, 2, 1.8, "#8785a4");
    shape3(BALL, 4.4, 0, -0.3, 1, 1, 0.9, "#1c1a2c");
    for i in 2 {
        let s = i * 2 - 1.0;
        shape3(CONE, -0.8, s * 1.4, 2.8, 1.5, 1.3, 2.8, fur);
        shape3(BALL, 1.9, s * 1.15, 0.6, 0.6, 0.8, 0.7, "#ffd94a", NEON);
    }
    pop3();
}

// ---- the sheet. Up on the paper is the way the trail starts out, +X in the valley. ----

fn sheet(here: bool) {
    let k = 0.079;
    shape3(ROUND, 0, 0, 0, 11.8, 13, 0.24, "#d9b680", GRAIN);
    shape3(BLOCK, 0, 0, 0.13, 11, 12.2, 0.1, "#ffeec8", GRAIN);
    for i in 2 { shape3(BLOCK, 0, -2.3 + i * 4.6, 0.2, 11, 0.1, 0.05, "#dcc496"); }
    shape3(BLOCK, 0, 0, 0.2, 0.1, 12.2, 0.05, "#dcc496");
    push3(0, 0, 0.2, 0, 0, 0, k);
    push3(-83, -50, 0);
    shape3(DRUM, LAKE[0], LAKE[1], 0, 40, 26, 0.6, "#5fb4d8");
    shape3(DRUM, LAKE[0], LAKE[1], 0.4, 33, 20, 0.6, "#8fd0e8");
    // The trail is a row of dashes.
    for i in 4 {
        let a = ROUTE[i];
        let b = ROUTE[i + 1];
        for q in 5 {
            let u = (q + 0.3) / 5;
            let v = (q + 0.8) / 5;
            rod3(a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u, 0.6, a[0] + (b[0] - a[0]) * v, a[1] + (b[1] - a[1]) * v, 0.6, 0.9, "#c2553f");
        }
    }
    // Every landmark is drawn as you would see it from the ground, lying on the paper.
    push3(TOWER[0] - 14, TOWER[1], 1, 0, 0, PI / 2, 0.44); tower3(1); pop3();
    push3(LODGE[0] - 6, LODGE[1], 1, PI / 2, 0, 0);
    shape3(BLOCK, 0, -6, 0, 15, 11, 1, "#fff8e4"); shape3(BLOCK, 0, -5, -0.3, 17, 13, 1, "#7a3f34");
    shape3(WEDGE, 0, -14, 0, 22, 12, 1.4, "#d8503f", 0, PI); shape3(BLOCK, 0, -3.5, 0.4, 4, 6, 1, "#7a3f34");
    pop3();
    for q in 3 { shape3(ROUND, STONES[0], STONES[1] - 6 + q * 6, 1, 12, 3.4, 1.4, "#6d7290"); }
    shape3(ROUND, STONES[0] + 7, STONES[1], 1.4, 3.4, 17, 1.6, "#6d7290");
    for q in 12 {
        let x = [30.0, 36.0, 28.0, 60.0, 66.0, 116.0, 122.0, 128.0, 90.0, 96.0, 40.0, 46.0][q];
        let y = [20.0, 26.0, 30.0, 90.0, 84.0, 84.0, 90.0, 82.0, 12.0, 6.0, 84.0, 88.0][q];
        shape3(WEDGE, x, y, 0.8, 5, 5, 1, "#6d9a5a", 0, PI / 2 * 3);
        shape3(BLOCK, x - 3.4, y, 0.8, 2.4, 1.2, 1, "#8a6a4a");
    }
    // The compass rose, and a cross where the trail ends.
    push3(136, 90, 1);
    shape3(GEM, 0, 0, 0, 20, 4, 1, "#c2553f"); shape3(GEM, 0, 0, 0, 4, 15, 1, "#3f4a72");
    pop3();
    rod3(119, 33, 1.4, 127, 41, 1.4, 1.1, "#d8303f"); rod3(127, 33, 1.4, 119, 41, 1.4, 1.1, "#d8303f");
    if here {
        push3(w.x, w.y, 2.4, w.heading);
        shape3(DRUM, 0, 0, 0, 10, 10, 1.6, "#ffffff", NEON);
        shape3(DRUM, 0, 0, 0.5, 7.4, 7.4, 1.6, "#2f7cf0", NEON);
        shape3(WEDGE, 7.4, 0, 0.4, 6, 6, 1.6, "#2f7cf0", NEON, 0);
        pop3();
    }
    pop3();
    pop3();
    // Two thumbs on the edges, and the sleeves behind.
    for i in 2 {
        let s = i * 2 - 1.0;
        shape3(ROUND, -2.4, s * 5.7, 0.4, 1.3, 2.6, 0.8, "#f2b58c", 0, s * 0.35);
        shape3(ROUND, -2.6, s * 7, -0.9, 3.4, 2.6, 2.6, "#f2b58c");
        rod3(-3.4, s * 7.4, -1.4, -12, s * 10.4, -3, 1.9, "#2f9e9a");
        shape3(DRUM, -4.6, s * 7.8, -1.7, 4.4, 4.4, 1.4, "#ffc53d", 0, 0, 0, PI / 2);
    }
}

export "paper-map" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let here = toggle("here");
    let pause = toggle("pause");
    let size = number_control("size", 1);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(replay()), pause); }
    let now = sim_time();
    let bob = 0.35 * abs(sin(w.stride * 0.42));
    let hit = now - w.lunge;
    let shake = if hit >= 0 && hit < 0.5 { (0.5 - hit) * 0.16 * sin(hit * 60) } else { 0.0 };
    let pitch = 0.05 + 0.05 * w.map + shake;
    eyes3(time, w.x, w.y, EYE + bob, w.heading + shake, pitch, "#5fb2e8", "#ffe2b4");
    valley(time);

    // The wolf keeps to one side of the view and always faces the reader.
    let leap = if hit >= 0 && hit < 0.35 { sin(PI * hit / 0.35) } else { 0.0 };
    let d = w.wolf - leap * 14;
    let a = w.heading + 0.34 - 0.2 * smoothly(40, 14, d);
    if d < 57 {
        push3(w.x + d * cos(a), w.y + d * sin(a), leap * 3, a + PI - 0.25, 0, -0.4 * leap, 0.95);
        wolf3(w.map * (1 - leap), if pause && w.map > 0.5 { 0.0 } else { w.wolf * 0.5 }, leap);
        pop3();
    }

    if w.map > 0.02 {
        push3(w.x, w.y, EYE + bob, w.heading + shake, 0, pitch);
        let up = w.map;
        push3(10.2, 0.18 * sin(time * 0.9), -2.0 - (1 - up) * 10 + 0.07 * sin(time * 1.6), 0, 0.02 * sin(time * 0.8), -1.2 + 0.7 * (1 - up), size * 0.66);
        sheet(here);
        pop3();
        pop3();
    }
    finish3();

    if pause && w.map > 0.5 {
        round_rect(62, 4, 36, 8, 2.4, "rgba(28,30,60,0.85)");
        label("PAUSED", 80, 5.8, WHITE, 4.6, 1);
    }
    if hit >= 0 && hit < 0.4 { opacity(0.55 * (1 - hit / 0.4)); rect(0, 0, 160, 100, "#ff4a4a"); opacity(1); }
}
