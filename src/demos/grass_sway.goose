namespace grass_sway_lesson;
import stage;
import kit;
import std;
import math;

let RUN = 42.0;
let JUMP = 150.0;
let GRAVITY = 420.0;
let FLOOR = 88.0;
let LOOP = 6.6;
let LEVEL = [Solid { -40, FLOOR, 240, 20 }];

// A blade is rooted at (x, root) and `tall` pixels long. `bend` is how far its tip leans
// sideways, and `speed` is how fast that lean is changing: a tiny spring per blade.
struct Blade { x: f64 = 0, root: f64 = 0, tall: f64 = 0, rest: f64 = 0, bend: f64 = 0, speed: f64 = 0, layer: i64 = 0, tone: i64 = 0 }

struct World {
    hero: Body = Body { x: 22, y: FLOOR },
    blades: Blade[300] = [Blade {}; 300],
}
var w = World {};

// A cheap repeatable "random" number in 0..1.
fn hash(n: f64) -> f64 {
    let s = sin(n * 127.1 + 311.7) * 43758.5453;
    return s - floor(s);
}

// Scatter the blades in rows: behind the player, around the feet, in front, and a few tall dark
// ones right at the bottom edge of the screen.
fn plant(world: World&) {
    for &b, i in world.blades {
        b.layer = if i % 10 == 9 { 3 } else { i % 3 };
        b.x = -4 + 168 * hash(i * 3.1);
        b.root = FLOOR - 1 + 2.5 * b.layer + 2 * hash(i * 7.7) + (if b.layer == 3 { 8.0 } else { 0.0 });
        b.tall = 7 + 13 * hash(i * 5.3) * hash(i * 1.9 + 4) + 2.5 * b.layer;
        b.rest = 3 * (hash(i * 2.3) - 0.5);
        b.tone = (hash(i * 9.4) * 2) as i64;
    }
}

// The wind: slow gusts that travel left to right across the field, plus a little flutter.
fn wind(x: f64, t: f64) -> f64 {
    let gust = 0.5 + 0.5 * sin(x * 0.05 - t * 2.1);
    return 4.5 * gust * gust + 0.6 * sin(t * 6.3 + x * 0.4);
}

// The player shoves nearby tips away from their middle. Blades only feel it when the body
// reaches down into them, so jumping over the field leaves it alone.
fn shove(b: Blade, h: Body) -> f64 {
    let dx = b.x - h.x;
    let reach = 10.0;
    if abs(dx) > reach || h.y < b.root - b.tall { return 0.0; }
    let side = if dx < 0 { -1.0 } else { 1.0 };
    return side * 9 * (1 - abs(dx) / reach);
}

// The replay idles in the breeze, wades right, hops, lands in the grass, then walks back.
fn replay(world: World) -> Input {
    let t = sim_time();
    let h = world.hero;
    let x = if t < 0.5 { 0.0 } else if t < 2.9 { 1.0 } else if t < 3.5 { 0.0 } else if h.x > 22 { -1.0 } else { 0.0 };
    return Input { x: x, jump: t > 1.6 && t < 1.7 };
}

fn step(ctrl: Pad, windy: bool, pushy: bool) {
    var h .= w.hero;
    h.vx = approach(h.vx, ctrl.x * RUN, 600 * STEP);
    if ctrl.jump_pressed && h.ground {
        h.vy = -JUMP;
    }
    let falling = h.vy;
    h.vy += GRAVITY * STEP;
    let was_ground = h.ground;
    move_body(h, LEVEL[..], STEP);
    let landed = h.ground && !was_ground;
    let t = sim_time();
    for &b in w.blades {
        var target = if windy { wind(b.x, t) } else { 0.0 };
        if pushy {
            target += shove(b, h);
            // A landing slaps the nearest blades outwards.
            if landed && abs(b.x - h.x) < 16 {
                b.speed += (if b.x < h.x { -1.0 } else { 1.0 }) * falling * 0.9 * (1 - abs(b.x - h.x) / 16);
            }
        }
        // The spring: pull towards the target lean, lose a little speed each step, overshoot and settle.
        b.speed += (140 * (target - b.bend) - 5 * b.speed) * STEP;
        b.bend += b.speed * STEP;
    }
    if h.x > 168 { h.x = -8; }
    if h.x < -8 { h.x = 168; }
}

let SHADES = [
    ["#0e2136", "#155063", "#2f8698"], ["#0e2741", "#21567d", "#519eb9"],
    ["#09202f", "#144665", "#389aa8"], ["#102940", "#195877", "#55b5ae"],
    ["#133758", "#27789c", "#7eebe2"], ["#1b4162", "#318aa3", "#b7ffea"],
    ["#061221", "#0c2434", "#125268"], ["#071426", "#0c2543", "#194559"],
];

// A blade bends like a fishing rod: its base stays upright and the lean grows towards the tip.
// Leaning also lowers the tip, so the blade keeps its length.
fn draw_blade(b: Blade) {
    let lean = clamp(b.rest + b.bend, -b.tall * 0.9, b.tall * 0.9);
    let rise = sqrt(b.tall * b.tall - 0.7 * lean * lean);
    let shades = SHADES[2 * b.layer + b.tone];
    let width = 0.35 + 0.035 * b.tall;
    var x0 = b.x;
    var y0 = b.root;
    for k in 3 {
        let s = (k + 1) / 3.0;
        let x1 = b.x + lean * s * s;
        let y1 = b.root - rise * s;
        let w0 = width * (1 - k / 3.0);
        let w1 = width * (1 - s) + 0.05;
        quad(x0 - w0, y0 + 0.2, x0 + w0, y0 + 0.2, x1 + w1, y1, x1 - w1, y1, shades[k]);
        x0 = x1;
        y0 = y1;
    }
}

export "grass-sway" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let windy = toggle("wind");
    let pushy = toggle("push");
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World {};
        plant(w);
    }
    for i in steps {
        step(tick(replay(w)), windy, pushy);
    }

    draw_image("bg/bluebell.webp");
    rect(0, FLOOR - 1, 160, 100, "#0b2433");
    rect(0, FLOOR + 4, 160, 100, "#09182a");
    rect(0, FLOOR + 8, 160, 100, "#071221");
    for b in w.blades {
        if b.layer < 2 { draw_blade(b); }
    }
    draw_body(w.hero, "wisp");
    for b in w.blades {
        if b.layer >= 2 { draw_blade(b); }
    }
    signal_jump(clock.prev.jump);
}
