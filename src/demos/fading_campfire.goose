namespace fading_campfire_lesson;
import stage;
import kit;
import wayfarer;
import std;
import math;

// The fire is the timer. One number, the fuel, sets how tall the flame is, how far the light
// reaches and how close the things in the dark dare to come.

let LOOP = 34.0;
let FX = 80.0;
let FY = 50.0;
let WALK = 24.0;
let LOGS = [[38.0, 30.0], [122.0, 36.0], [112.0, 76.0], [42.0, 72.0], [82.0, 18.0], [129.0, 60.0]];

struct World {
    fuel: f64 = 0.85, glow: f64 = 0.85,
    x: f64 = 70, y: f64 = 58, face: f64 = -0.6, phase: f64 = 0, moving: f64 = 0,
    log: i64 = -1,           // the log in hand
    gone: f64[6] = [-99.0; 6],
    fed: f64 = -9, out: f64 = -9,
    chase: f64 = 0,          // how far the eyes have crept in after the light went out
    goal: i64 = -1,
}
var w = World {};

// Nobody playing: rest by the fire, and fetch wood when it looks low. With a flame that never
// changes there is nothing to see, so the walk starts when it is already dark.
fn replay(shows: bool) -> Input {
    let looks = if shows || w.fuel <= 0 { w.fuel } else { 1.0 };
    var gx = 71.0;
    var gy = 57.0;
    if w.log >= 0 { gx = FX - 5; gy = FY + 4; }
    else if looks < 0.42 || w.goal >= 0 {
        if w.goal < 0 {
            var best = 999.0;
            for i in 6 {
                let d = hypot(LOGS[i][0] - w.x, LOGS[i][1] - w.y);
                if sim_time() - w.gone[i] > 26 && d < best { best = d; w.goal = i; }
            }
        }
        if w.goal >= 0 { gx = LOGS[w.goal][0]; gy = LOGS[w.goal][1]; }
    }
    let d = hypot(gx - w.x, gy - w.y);
    if d < 1.5 { return Input {}; }
    return Input { x: (gx - w.x) / d, y: (gy - w.y) / d };
}

fn step(ctrl: Pad, burn: f64) {
    let now = sim_time();
    w.fuel = max(0.0, w.fuel - STEP / burn);
    w.glow = settle(w.glow, w.fuel, 4, STEP);
    if w.fuel <= 0 && w.out < 0 { w.out = now; }
    if w.fuel > 0 { w.out = -9; }
    w.chase = approach(w.chase, if w.fuel <= 0 { 1.0 } else { 0.0 }, STEP / (if w.fuel <= 0 { 5.0 } else { 0.6 }));
    let len = hypot(ctrl.x, ctrl.y);
    w.moving = approach(w.moving, if len > 0.1 { 1.0 } else { 0.0 }, STEP * 7);
    if len > 0.1 {
        let v = WALK * STEP / max(len, 1.0);
        let nx = clamp(w.x + ctrl.x * v, 26, 134);
        let ny = clamp(w.y + ctrl.y * v, 14, 84);
        // Walk round the fire, not through it.
        if hypot(nx - FX, ny - FY) > 6 || hypot(nx - FX, ny - FY) > hypot(w.x - FX, w.y - FY) { w.x = nx; w.y = ny; }
        else { w.x += -(w.y - FY) * v * 0.14; w.y += (w.x - FX) * v * 0.14; }
        w.phase += WALK * STEP / STEP_LEN;
        w.face += clamp(turn_to(w.face, atan2(ctrl.y, ctrl.x)), -8 * STEP, 8 * STEP);
    } else if hypot(w.x - FX, w.y - FY) < 18 {
        w.face += clamp(turn_to(w.face, atan2(FY - w.y, FX - w.x)), -4 * STEP, 4 * STEP);
    }
    if w.log < 0 {
        for i in 6 {
            if now - w.gone[i] > 26 && hypot(LOGS[i][0] - w.x, LOGS[i][1] - w.y) < 4 { w.log = i; w.gone[i] = now; w.goal = -1; break; }
        }
    } else if hypot(w.x - FX, w.y - FY) < 9 {
        // A dry log is worth a good part of a full fire.
        w.fuel = min(1.0, w.fuel + 0.6);
        w.log = -1;
        w.fed = now;
    }
}

fn log3(x: f64, y: f64, z: f64, yaw: f64) {
    push3(x, y, z, yaw);
    shape3(DRUM, 0, 0, 0, 2, 2, 7, "#9a6238", GRAIN, 0, PI / 2);
    for s in 2 { shape3(DRUM, 0, (s * 2 - 1.0) * 3.5, 0, 1.5, 1.5, 0.3, "#f0c98c", 0, 0, PI / 2); }
    rod3(0.4, 1, 0.6, 1.8, 1.8, 1.6, 0.4, "#9a6238");
    pop3();
}

fn camp(t: f64, level: f64) {
    shape3(BLOCK, 80, 50, -2, 330, 260, 4, "#5f7f56", GRAIN);
    // Bare earth round the fire, with a bedroll and a tent.
    shape3(DRUM, FX, FY, 0, 40, 34, 0.5, "#a17a58", GRAIN);
    for i in 11 {
        let a = i * 2 * PI / 11;
        shape3(ROCK, FX + 6.3 * cos(a), FY + 6.3 * sin(a), 1, 3.4, 3.2, 3, "#9b97a8", GRAIN, i);
    }
    for i in 3 { push3(FX, FY, 1.6, i * PI / 3 + 0.3); rod3(-4.4, 0, -0.6, 3.6, 0, 1.4, 1.0, "#5a382a", GRAIN); pop3(); }
    push3(98, 34, 0, 0.6);
    for s in 2 { shape3(BLOCK, 0, (s * 2 - 1.0) * 4.6, 5.2, 17, 0.7, 14, "#e07a4a", GRAIN, 0, (s * 2 - 1.0) * 0.72); }
    shape3(BLOCK, 8.4, 0, 0, 0.6, 14, 0.8, "#6a4432");
    rod3(-9, 0, 10.4, 9.4, 0, 10.4, 0.5, "#6a4432");
    pop3();
    shape3(ROUND, 60, 42, 0.9, 6, 13, 1.6, "#5a86c8", GRAIN, 0.5);
    shape3(ROUND, 57.4, 37.4, 2, 5, 3.6, 1.8, "#f0e2c4", 0, 0.5);
    // The wood, thicker toward the edges.
    for i in 84 {
        let a = i * 2.4;
        let far = 62 + 78 * scenic_seed(i * 2.0);
        let x = 80 + far * 1.12 * cos(a);
        let y = 50 + far * 0.86 * sin(a);
        if y > 96 { continue; }
        pine3(x, y, 0, 1.05 + 0.8 * scenic_seed(i * 5.0));
    }
    for i in 46 {
        let x = 160 * scenic_seed(i * 3.0 + 11);
        let y = 100 * scenic_seed(i * 3.0 + 12);
        if hypot(x - FX, (y - FY) * 1.2) < 23 { continue; }
        if i % 3 == 0 {
            rod3(x, y, 0, x, y, 1.6, 0.4, "#f6e8d0");
            shape3(BALL, x, y, 1.9, 2.4, 2.4, 1.6, "#d8504a");
        } else {
            for k in 3 { shape3(CONE, x + k - 1, y, 1.1, 0.8, 0.8, 3 + k % 2, "#6fa05a", GRAIN, 0, 0, (k - 1) * 0.3); }
        }
    }
}

// Flames are cones that lean and stretch out of step with each other. Their height is the fuel.
fn fire(t: f64, size: f64) {
    if size < 0.02 {
        for i in 5 { shape3(BALL, FX - 3 + i * 1.5, FY, 2.4, 1, 1, 0.8, "#ff5a2a", NEON); }
    }
    for i in 7 {
        let a = i * 0.9;
        let r = if i == 0 { 0.0 } else { 2.0 };
        let tall = (if i == 0 { 15.0 } else { 9.0 }) * size * (0.86 + 0.2 * sin(t * (9 + i) + i * 2));
        let wide = (if i == 0 { 4.6 } else { 3.2 }) * (0.4 + 0.6 * size);
        let lean = 0.16 * sin(t * 5 + i * 1.7);
        shape3(CONE, FX + r * cos(a) + lean * tall * 0.4, FY + r * sin(a), 2 + tall / 2, wide, wide, tall, if i == 0 { "#ffd66a" } else if i % 2 == 0 { "#ff9a35" } else { "#ff6f2a" }, NEON, 0, 0, lean);
    }
    for i in 12 {
        let u = (t * 0.5 + scenic_seed(i)) % 1;
        let k = size * (1 - u);
        shape3(GEM, FX + 6 * sin(i * 2.0 + t * 2) * u, FY + 3 * cos(i * 3.0), 5 + u * 26 * (0.3 + size), 0.8 * k, 0.8 * k, 1.1 * k, "#ffc05a", NEON);
    }
}

export "fading-campfire" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let shows = toggle("shows");
    let bar = toggle("bar");
    let burn = number_control("burn", 14);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(replay(shows || bar)), burn); }
    let now = sim_time();

    // The wrong way: the same flame until the moment it dies.
    let level = if shows || w.fuel <= 0 { w.glow } else { 1.0 };
    let flicker = 1 + 0.03 * sin(time * 11) + 0.02 * sin(time * 17.3);
    let reach = if w.fuel <= 0 { 9.0 } else { (20 + 62 * level) * flicker };

    front3(time, 0.12, 0.84, 1.32, "#0b1030", "#1a2350", 80, 50, 4, 420);
    night3(0.2);
    camp(time, level);
    front_torch(FX, FY, 9 + 5 * level, reach, "#ffb060", 0.55);
    front_light(FX, FY, 6, 8 + 22 * level);
    fire(time, if w.fuel <= 0 { 0.0 } else { 0.24 + 0.8 * level });
    let burst = now - w.fed;
    if burst < 0.7 {
        for k in 18 {
            let a = k * 2.4;
            shape3(GEM, FX + 16 * cos(a) * burst, FY + 16 * sin(a) * burst, 6 + 34 * burst - 30 * burst * burst + k % 4, 1.2, 1.2, 1.2 * (1 - burst), "#ffe08a", NEON);
        }
    }
    for i in 6 { if now - w.gone[i] > 26 { log3(LOGS[i][0], LOGS[i][1], 1, i * 1.3); log3(LOGS[i][0] + 1, LOGS[i][1] + 1.6, 1, i * 1.3 + 0.3); } }

    // Eyes wait just past the edge of the light, and slip back when it grows.
    for i in 9 {
        let a = i * 2 * PI / 9 + 0.3 * sin(time * 0.3 + i) + 0.2;
        let d = mix_value(max(reach * 0.93, 26) + 3 * sin(time * 0.7 + i * 2), 13, w.chase);
        let x = FX + d * 1.08 * cos(a);
        let y = FY + d * 0.86 * sin(a);
        if hypot(x - w.x, y - w.y) < 6 { continue; }
        let shut = (time * 0.6 + i * 0.37) % 1 < 0.08;
        push3(x, y, 5 + i % 3, a + PI);
        shape3(BALL, 0, 0, -1, 5, 6, 7, "#10122a");
        for s in 2 {
            shape3(CONE, 0, (s * 2 - 1.0) * 2, 3.4, 1.8, 1.8, 3.4, "#10122a");
            shape3(BALL, 2.5, (s * 2 - 1.0) * 1.35, 0.4, 0.7, 1.3, if shut { 0.2 } else { 1.6 }, if w.fuel < 0.15 { "#ff6a4a" } else { "#e8ff8a" }, NEON);
        }
        pop3();
    }

    var p = Pose {};
    p.phase = w.phase;
    p.stride = w.moving;
    let warm = (1 - w.moving) * (if hypot(w.x - FX, w.y - FY) < 18 && w.log < 0 { 1.0 } else { 0.0 });
    let carry = if w.log >= 0 { 1.0 } else { warm };
    // Hands to the fire, or round a log. A cold body hugs itself.
    p.left = carry; p.right = carry;
    p.lx = 3.6; p.ly = -1.4; p.lz = if w.log >= 0 { 2.4 } else { 3.4 };
    p.rx = 3.6; p.ry = 1.4; p.rz = p.lz;
    p.lean = 0.08 * w.moving + 0.1 * warm;
    p.side = 0.04 * sin(time * 34) * smoothly(0.25, 0, w.fuel);
    p.blink = if time % 3.7 < 0.12 { 1.0 } else { 0.0 };
    push3(w.x, w.y, 0.2, w.face, 0, 0, 1.25);
    traveller3(p, "#3aa6a0", "#ffc53d", "#7a3b2a");
    if w.log >= 0 { log3(4.4, 0, 9, 0); }
    pop3();
    finish_front3();

    if bar {
        round_rect(5, 5, 54, 7, 2.6, "rgba(18,18,46,0.85)");
        round_rect(6.6, 6.6, 50.8, 3.8, 1.6, "#333a66");
        round_rect(6.6, 6.6, max(1.5, 50.8 * w.fuel), 3.8, 1.6, if w.fuel > 0.3 { "#ffb347" } else { "#ff5d4c" });
    }
}
