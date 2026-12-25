namespace coin_trail_lesson;
import stage;
import kit;
import sideview;
import wayfarer;
import std;
import math;

// The coins are a drawing of the jump. Each one sits where the player would be a moment later,
// worked out with the same speed and gravity the player moves with.

let LOOP = 12.0;
let RUN = 50.0;
let GRAV = 270.0;
let CHEST = 9.0;         // coins hang at chest height, not at the feet

let GROUND = [Solid { -40, 78, 100, 60 }, Solid { 97, 78, 52, 60 }, Solid { 176, 62, 48, 76 }, Solid { 276, 78, 160, 60 }];
let END = 372.0;

// Where each jump leaves the ground, and the height it lands on.
let TAKEOFF = [[56.0, 78.0, 78.0], [143.0, 78.0, 62.0], [221.0, 62.0, 78.0]];

struct World {
    me: Body = Body { x: 14, y: 78, w: 6, h: 16 },
    cam: f64 = 0, phase: f64 = 0,
    got: f64[60] = [-99.0; 60],
    count: i64 = 0,
    fell: i64 = 0,           // falls so far. The replay learns from one.
    drop: f64 = -9,
    done: f64 = -9,
}
var w = World {};

struct Coin { x: f64 = 0, y: f64 = 0 }
var coins: Coin[60] = [Coin {}; 60];
var coin_count = 0;

fn jump_speed(leap: f64) -> f64 { return sqrt(2 * GRAV * leap); }

// How long the jump from a to b stays in the air. b is higher when it is a smaller number.
fn air_time(leap: f64, a: f64, b: f64) -> f64 {
    let v = jump_speed(leap);
    return (v + sqrt(max(0.0, v * v + 2 * GRAV * (b - a)))) / GRAV;
}

fn place_coins(arc: bool, leap: f64) {
    coin_count = 0;
    // A few on the ground lead up to the first jump.
    for i in 3 { coins[coin_count] = Coin { 24 + i * 9.0, 78 - CHEST }; coin_count += 1; }
    for j in 3 {
        let x0 = TAKEOFF[j][0];
        let y0 = TAKEOFF[j][1];
        let total = air_time(leap, y0, TAKEOFF[j][2]);
        let many = if j == 2 { 11 } else { 9 };
        for i in many {
            let u = (i + 0.4) / many;
            if arc {
                let t = total * u;
                coins[coin_count] = Coin { x0 + RUN * t, y0 - CHEST - jump_speed(leap) * t + GRAV * t * t / 2 };
            } else {
                // The same coins in a straight line say nothing about when to jump.
                coins[coin_count] = Coin { x0 + RUN * total * u, mix_value(y0, TAKEOFF[j][2], u) - CHEST };
            }
            coin_count += 1;
        }
    }
    for i in 5 { coins[coin_count] = Coin { 306 + i * 8.0, 78 - CHEST }; coin_count += 1; }
}

// Nobody playing: run, and jump where the coins start to rise. With a flat line the first guess
// is too early.
fn replay(arc: bool) -> Input {
    if sim_time() < 0.4 || w.done > 0 || sim_time() - w.drop < 0.9 { return Input {}; }
    for j in 3 {
        let guess = if !arc && w.fell == j && j < 2 { TAKEOFF[j][0] - 21 } else { TAKEOFF[j][0] };
        if w.me.x >= guess && w.me.x < guess + 7 && w.me.ground { return Input { x: 1, jump: true }; }
    }
    return Input { x: 1 };
}

fn step(ctrl: Pad, leap: f64) {
    let now = sim_time();
    var me .= w.me;
    if now - w.drop < 0.6 { return; }
    // Constant speed in the air keeps the arc honest: a jump at full speed always fits it.
    me.vx = approach(me.vx, ctrl.x * RUN, (if me.ground { 520.0 } else { 260.0 }) * STEP);
    if ctrl.jump_pressed && me.ground { me.vy = -jump_speed(leap); }
    me.vy += GRAV * STEP;
    let was = me.x;
    move_body(me, GROUND[..], STEP);
    me.x = max(me.x, 6);
    w.phase += abs(me.x - was) / STEP_LEN;
    for i in coin_count {
        if w.got[i] < 0 && abs(coins[i].x - me.x) < 5 && abs(coins[i].y - (me.y - CHEST)) < 9 { w.got[i] = now; w.count += 1; }
    }
    if me.y > 124 {
        // Back to the ledge before the gap.
        w.fell += 1;
        w.drop = now;
        me.x = if me.x < 100 { 22.0 } else if me.x < 180 { 104.0 } else { 184.0 };
        me.y = if me.x > 180 { 62.0 } else { 78.0 };
        me.vx = 0; me.vy = 0; me.ground = true;
    }
    if me.x > END - 16 && w.done < 0 { w.done = now; }
    if me.x > END + 20 { me.x = END + 20; }
    w.cam = settle(w.cam, clamp(me.x - 58, 0, 250), 5, STEP);
}

// ---- the canyon ----

fn block_of_land(s: Solid, cam: f64) {
    let x = s.x - cam;
    if x > 200 || x + s.w < -40 { return; }
    let top = high(s.y);
    shape3(ROUND, x + s.w / 2, -8, top - 32, s.w - 1, 30, 60, "#b5583f", GRAIN);
    let n = max(2, (s.w / 13) as i64);
    for i in n {
        let k = s.w / n;
        let u = scenic_seed(s.x + i * 7.0);
        let gx = x + (i + 0.5) * k;
        // Turf that hangs over the edge, with rock bands under it.
        shape3(ROUND, gx, -7, top - 2, k + 0.6, 34, 4, if i % 2 == 0 { "#7cc24a" } else { "#6cb545" }, GRAIN);
        shape3(ROUND, gx, 9.2, top - 4 - u * 2, k * 0.8, 3, 5 + u * 5, "#5da63f", GRAIN);
        shape3(ROUND, gx + 2 * u, 7, top - 17 - u * 6, k * 0.9, 3 + 3 * u, 8 + 5 * u, if i % 2 == 0 { "#c96a47" } else { "#a94e3d" }, GRAIN);
        shape3(ROUND, gx - 2 * u, 7, top - 33 - u * 5, k * 0.8, 4 + 3 * u, 9, "#9c4740", GRAIN);
        shape3(CONE, gx - 2 + 5 * u, 7, top + 1.4, 1, 1, 3.6, "#9ddb58");
        if u > 0.6 {
            shape3(BALL, gx, 5, top + 3, 2.4, 2.4, 2.4, if i % 2 == 0 { "#ff7fa8" } else { "#fff0a0" });
            rod3(gx, 5, top, gx, 5, top + 2.4, 0.3, "#4d9a3a");
        }
    }
}

fn palm(x: f64, y: f64, z: f64, size: f64, t: f64) {
    push3(x, y, z, 0, 0, 0, size);
    var bx = 0.0;
    for k in 6 {
        let nx = bx + 0.25 * k;
        rod3(bx, 0, k * 5, nx, 0, k * 5 + 5.2, 1.6 - 0.13 * k, if k % 2 == 0 { "#a8703f" } else { "#96602f" }, GRAIN);
        bx = nx;
    }
    for k in 8 {
        let a = k * PI / 4;
        let sway = 0.8 * sin(t * 1.5 + k + x);
        let mx = bx + 6 * cos(a);
        let my = 6 * sin(a);
        rod3(bx, 0, 30, mx, my, 32.4 + sway * 0.4, 0.8, "#3f9a4a");
        shape3(BALL, bx + 5.5 * cos(a), 5.5 * sin(a), 31.6 + sway * 0.4, 9, 3.4, 1.1, "#4fb050", 0, a);
        shape3(BALL, bx + 11.4 * cos(a), 11.4 * sin(a), 29.8 + sway, 8, 3, 1, "#5fc258", 0, a, 0, 0.55);
    }
    for k in 3 { shape3(BALL, bx + 1.4 * cos(k * 2.1), 1.4 * sin(k * 2.1), 29, 2.4, 2.4, 2.6, "#7a4a2c"); }
    pop3();
}

fn canyon(t: f64, cam: f64) {
    // Mesas in two layers. The far one moves less, so the canyon feels deep.
    for i in 9 {
        let x = i * 46.0 - cam * 0.25 - 60;
        shape3(ROUND, x, -150, 26 + 12 * sin(i * 2.3), 44, 20, 92, "#eebfa2", GRAIN);
        shape3(ROUND, x + 6, -142, 60 + 12 * sin(i * 2.3), 36, 14, 10, "#f4cbae", GRAIN);
    }
    for i in 9 {
        let x = i * 62.0 - cam * 0.55 - 40;
        let h = 12 * sin(i * 1.7);
        shape3(ROUND, x, -86, 6 + h, 46, 24, 78, "#dd9c80", GRAIN);
        for b in 4 { shape3(ROUND, x + 3 * sin(b * 2.0 + i), -78, -20 + h + b * 17, 47, 14, 6, if b % 2 == 0 { "#e6aa8a" } else { "#d18e76" }, GRAIN); }
        shape3(ROUND, x, -84, 46 + h, 47, 26, 4, "#efb48c", GRAIN);
        if i % 2 == 0 {
            // A waterfall between two mesas.
            shape3(ROUND, x + 31, -92, 6, 12, 5, 76, "#9fe4f2", WAVES);
            for k in 5 { let u = (t * 0.8 + k * 0.2) % 1; shape3(BALL, x + 27 + k * 2, -88, 44 - u * 80, 2, 2, 9, "#e8fcff"); }
        }
        if i % 3 == 0 { palm(x - 10, -76, 47 + h, 0.5, t); }
    }
    // Mist over the river far below.
    for i in 8 { shape3(BALL, i * 30.0 - (cam * 0.8) % 30 - 20, -30, -8 + 2 * sin(t + i), 46, 40, 18, "#ffe3c4"); }
}

fn coin3(x: f64, z: f64, spin: f64, size: f64) {
    push3(x, 0, z, spin, 0, 0, size);
    shape3(DRUM, 0, 0, 0, 5.2, 5.2, 1.1, "#ffc62e", METAL, 0, PI / 2);
    shape3(DRUM, 0, 0, 0, 3.8, 3.8, 1.4, "#ffe27a", METAL, 0, PI / 2);
    shape3(BLOCK, 0, 0, 0, 0.8, 1.6, 2.2, "#e8981e", METAL);
    pop3();
}

export "coin-trail" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let arc = toggle("arc");
    let trace = toggle("trace");
    let leap = number_control("leap", 27);
    let steps, reset = advance(time, dt, LOOP);
    place_coins(arc, leap);
    if reset { w = World {}; }
    for i in steps { step(tick(replay(arc)), leap); }
    let now = sim_time();
    let cam = w.cam;
    let me = w.me;

    side3(time, 0.2, "#4fb6e8", "#ffe0b0");
    canyon(time, cam);
    for s in GROUND { block_of_land(s, cam); }
    palm(6 - cam, -20, high(78), 1.0, time);
    palm(130 - cam, -20, high(78), 0.85, time + 2);
    palm(330 - cam, -20, high(78), 1.05, time + 4);
    // The finish: a gate of flowers.
    push3(END - cam, 0, high(78));
    for k in 13 {
        let a = k * PI / 12;
        shape3(BALL, 13 * cos(a), -2, 16 + 13 * sin(a), 5.4, 5.4, 5.4, ["#ff7fa8", "#ffe27a", "#ffffff"][k % 3]);
    }
    for s in 2 { rod3((s * 2 - 1.0) * 13, -2, 0, (s * 2 - 1.0) * 13, -2, 16, 1.4, "#8a5a34", GRAIN); }
    pop3();

    for i in coin_count {
        let c = coins[i];
        let age = now - w.got[i];
        if w.got[i] < 0 {
            coin3(c.x - cam, high(c.y) + 0.5 * sin(time * 3 + i * 0.6), time * 2.4 + i * 0.35, 1);
        } else if age < 0.4 {
            for k in 6 {
                let a = k * PI / 3 + i;
                shape3(GEM, c.x - cam + (3 + 22 * age) * cos(a), 2, high(c.y) + (3 + 22 * age) * sin(a), 1.7 - 4 * age, 1.7 - 4 * age, 1.7 - 4 * age, "#fff2a0", NEON);
            }
        }
    }
    if trace {
        // The path a full-speed jump takes, dot by dot.
        for j in 3 {
            let total = air_time(leap, TAKEOFF[j][1], TAKEOFF[j][2]);
            for i in 22 {
                let t = total * i / 21;
                shape3(BALL, TAKEOFF[j][0] + RUN * t - cam, 0, high(TAKEOFF[j][1] - CHEST - jump_speed(leap) * t + GRAV * t * t / 2), 1, 1, 1, "#ffffff", NEON);
            }
        }
    }

    var p = Pose {};
    p.phase = w.phase;
    p.stride = clamp(abs(me.vx) / RUN, 0, 1);
    p.air = if me.ground { 0.0 } else { 1.0 };
    p.lean = 0.16 * p.stride - (if me.ground { 0.0 } else { clamp(-me.vy / 500, -0.2, 0.2) });
    p.blink = if time % 3.3 < 0.1 { 1.0 } else { 0.0 };
    let cheer = if w.done > 0 { smoothly(0, 0.3, now - w.done) } else { 0.0 };
    p.left = cheer; p.right = cheer;
    p.lx = 0.5; p.ly = -4; p.lz = 9; p.rx = 0.5; p.ry = 4; p.rz = 9;
    if now - w.drop > 0.6 || ((now * 12) as i64) % 2 == 0 {
        push3(me.x - cam, 0, high(me.y), if me.facing > 0 { 0.45 + cheer * 0.9 } else { PI - 0.45 }, 0, 0, 0.95);
        traveller3(p, "#e8514a", "#ffe27a", "#4a2f28");
        pop3();
    }
    finish_side3();
}
