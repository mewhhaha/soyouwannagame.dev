namespace gravity_flip_lesson;
import stage;
import kit;
import std;
import math;

// No jump at all. One button turns gravity upside down, and it only works while you are
// standing on something. The rooms do the rest.

let TILE = 10.0;
let TOP = 5.0;           // the room is drawn this far down the stage
let RUN = 88.0;
let LOOP = 120.0;

// Each room is a floor and a ceiling with spikes on them. '^' stands on the floor, 'v' hangs
// from the ceiling. Sixteen tiles across.
let FLOOR = ["......^^^.......",
             "....^^......^^..",
             ".....^...^...^.."];
let CEIL  = ["...........vvv..",
             "........vv......",
             ".....v...v...v.."];

struct Level {
    hero: Body = Body { x: 12, y: 80, w: 8, h: 9 },
    rotation: f64 = 0,
    gs: f64 = 1,             // 1 is gravity down, -1 is gravity up
    room: i64 = 0, flips: i64 = 0, dead: f64 = 0,
    ring: f64 = 0, cool: f64 = 0, deaths: i64 = 0,
    // The last few places the hero was in the air, so a flip shows as a path.
    trail_x: f64[12] = [0.0; 12], trail_y: f64[12] = [0.0; 12], ticks: i64 = 0,
}
var lv = Level {};

let SOLIDS = [Solid { 0, 0, 160, 10 }, Solid { 0, 80, 160, 10 }];

fn start_room(room: i64) {
    lv.room = room;
    lv.hero = Body { x: 12, y: 80, w: 8, h: 9 };
    lv.gs = 1;
    lv.rotation = 0;
}

fn spike_floor(col: i64) -> bool { col >= 0 && col < 16 && FLOOR[lv.room][col] == '^' }
fn spike_ceil(col: i64) -> bool { col >= 0 && col < 16 && CEIL[lv.room][col] == 'v' }

fn standing() -> bool { return if lv.gs > 0 { lv.hero.ground } else { lv.hero.ceiling }; }

// Does anything on the hero's body touch a spike?
fn on_spike() -> bool {
    let h = lv.hero;
    for col in 16 {
        let x = col * TILE + 2.0;
        let overlap_x = h.x + 4 > x && h.x - 4 < x + 6;
        if spike_floor(col) && overlap_x && h.y > 74.5 { return true; }
        if spike_ceil(col) && overlap_x && h.y - 9 < 15.5 { return true; }
    }
    return false;
}

// Autopilot. With the standing rule it walks right and flips when a spike is coming up on the
// surface it is walking on. When flips work in mid-air it can do better: hover in the middle.
fn replay(midair: bool) -> Input {
    let h = lv.hero;
    var flip = false;
    if midair {
        let yc = h.y - 4.5;
        let want = if 45.0 - yc - 0.12 * h.vy > 0 { 1.0 } else { -1.0 };
        flip = want != lv.gs && lv.cool <= 0;
    } else if standing() {
        let col = floor((h.x + 4 + 14) / TILE) as i64;
        flip = if lv.gs > 0 { spike_floor(col) } else { spike_ceil(col) };
    }
    return Input { x: 1, action: flip && !clock.prev.action };
}

fn step(ctrl: Pad, midair: bool, gravity: f64) {
    lv.ring -= STEP;
    lv.cool -= STEP;
    if lv.dead > 0 {
        lv.dead -= STEP;
        if lv.dead <= 0 { start_room(lv.room); }
        return;
    }
    var h .= lv.hero;
    if (ctrl.action_pressed || ctrl.jump_pressed) && (standing() || midair) {
        lv.gs = -lv.gs;
        lv.flips += 1;
        lv.ring = 0.3;
        lv.cool = 0.05;
    }
    // A second flip reverses the turn from the current pose.
    lv.rotation = approach(lv.rotation,if lv.gs < 0 { PI } else { 0.0 },STEP*PI/0.22);
    h.vx = approach(h.vx, ctrl.x * RUN, 1200 * STEP);
    h.vy = clamp(h.vy + lv.gs * gravity * STEP, -300.0, 300.0);
    move_body(h, SOLIDS[..], STEP);
    if h.x < 4 { h.x = 4; h.vx = 0; }
    if h.x > 164 {
        // Through the door: the next room, still upside down if you were.
        let keep = lv.gs;
        let y = h.y;
        start_room((lv.room + 1) % 3);
        lv.hero.y = y;
        lv.hero.x = 4;
        lv.gs = keep;
        if keep < 0 { lv.rotation = PI; }
        return;
    }
    lv.ticks += 1;
    if lv.ticks % 4 == 0 {
        for i in 11 {
            lv.trail_x[11 - i] = lv.trail_x[10 - i];
            lv.trail_y[11 - i] = lv.trail_y[10 - i];
        }
        lv.trail_x[0] = if standing() { -99.0 } else { h.x };
        lv.trail_y[0] = h.y - 4.5;
    }
    if on_spike() { lv.dead = 0.6; lv.deaths += 1; }
}

// Stage height to scene height. The floor surface is at 15, the ceiling at 85.
fn high(y: f64) -> f64 { 100 - TOP - y }

let SKY_TOP = ["#3a8df0", "#7a4fd8", "#ff7a5c"];
let SKY_LOW = ["#d8f4ff", "#ffc3e6", "#ffe3a0"];
let BRICK = ["#c2e6ff", "#efd2ff", "#ffe0b8"];
let BRICK_2 = ["#a8d6ff", "#e2bcff", "#ffcf9c"];
let CLOTH = ["#4f9cff", "#c06cff", "#ff7a4a"];
let CRYSTAL = ["#ff3f7a", "#ff9a1f", "#2f6fff"];

// A temple in the clouds with a floor on both sides. The lens is close, so you see the top of
// the floor and the underside of the ceiling at once.
fn temple(t: f64) {
    let r = lv.room;
    scene3(t, 0, 0, 1, SKY_TOP[r], SKY_LOW[r], 80, 0, 50, 210);
    for i in 14 {
        let x = (scenic_seed(i) * 420 + t * (3 + 3 * scenic_seed(i + 9))) % 420.0 - 130;
        let z = -30 + 160 * scenic_seed(i + 30);
        for k in 3 { shape3(BALL, x + k * 15 - 15, -150 - 40 * scenic_seed(i + 50), z, 30 - 9 * abs(k - 1.0), 14, 14 - 4 * abs(k - 1.0), "#ffffff"); }
    }
    for j in 2 {
        // j is 0 for the floor and 1 for the ceiling, its mirror image.
        let s = 1 - 2 * j;
        let z = 50 - s * 35;
        for i in 18 {
            let x = -5 + i * TILE;
            for d in 3 { shape3(BLOCK, x, -3.5 - d * 11, z - 5 * s, 9.9, 10.9, 10, if (i + d) % 2 == 0 { BRICK[r] } else { BRICK_2[r] }); }
            shape3(BLOCK, x, 6.6, z - 5.4 * s, 9.7, 8, 10, if i % 2 == 0 { BRICK[r] } else { BRICK_2[r] });
            shape3(BLOCK, x, 10.8, z - 1.6 * s, 10, 1, 2, "#ffd76a");
        }
        // A carpet down the middle. It lights up on the side that is down right now.
        shape3(BLOCK, 80, -4, z + 0.1 * s, 190, 9, 0.5, CLOTH[r]);
        for k in 2 { shape3(BLOCK, 80, -8.4 + k * 8.8, z + 0.25 * s, 190, 0.7, 0.5, "#ffd23c", if lv.gs == s { NEON } else { 0.0 }); }
        for i in 16 {
            if (j == 1 && spike_ceil(i)) || (j == 0 && spike_floor(i)) {
                for k in 5 {
                    let big = if k == 0 { 1.0 } else { 0.62 };
                    shape3(CONE, i * TILE + 5 + (if k == 0 { 0.0 } else { (k % 2) * 6 - 3.0 }), (if k == 0 { 0.0 } else { (k / 3) * 7 - 3.5 }), z + 3.6 * big * s, 5.4 * big, 5.4 * big, 7.6 * big, CRYSTAL[r], METAL, k, PI * j);
                }
                shape3(DRUM, i * TILE + 5, 0, z + 0.4 * s, 9.6, 10, 1, "#5a4a7a");
            }
        }
    }
    // Columns at the back, the same either way up.
    for i in 6 {
        let x = i * 34 - 5.0;
        shape3(DRUM, x, -31, 50, 6, 6, 70, "#ffffff");
        for j in 2 {
            shape3(ROUND, x, -31, 18 + j * 64, 10, 10, 5, "#ffd23c", METAL);
            shape3(ROUND, x, -31, 23 + j * 54, 8, 8, 3, "#ffffff");
        }
        // Banners between them.
        push3(x + 17, -33, 66, 0, 0.04 * sin(t * 1.4 + i));
        shape3(BLOCK, 0, 0, 0, 11, 0.8, 34, CLOTH[r]);
        shape3(GEM, 0, 0.8, 3, 6, 1, 8, "#ffd23c", METAL);
        pop3();
    }
}

fn hero(ready: bool, t: f64) {
    let h = lv.hero;
    let z = high(h.y) + 4.5;
    // Where it has been, as bubbles that shrink.
    for i in 12 {
        if lv.trail_x[i] > -50 {
            let d = 3.6 * (1 - i / 12.0);
            shape3(ROCK, lv.trail_x[i], 0, high(lv.trail_y[i]), d, d, d, "#ffffff", NEON);
        }
    }
    if lv.ring > 0 {
        let u = 1 - lv.ring / 0.3;
        for k in 10 { shape3(ROCK, h.x + (5 + 13 * u) * cos(k * 0.628), 0, z + (5 + 13 * u) * sin(k * 0.628), 2.6 * (1 - u), 2.6 * (1 - u), 2.6 * (1 - u), "#ffe27a", NEON); }
    }
    push3(h.x, 0, z, if h.facing < 0 { PI / 2 - 0.5 } else { 0.5 - PI / 2 }, 0, PI * ease_in_out(lv.rotation / PI), 0.86);
    push3(0, 0, -6);
    bot3(if standing() { h.x * 0.42 } else { 0.9 }, "#ffe9d2");
    // A lamp on its back: green while a flip would work.
    shape3(ROUND, 0, -3.4, 7, 6, 3.6, 6, "#ff7a3c");
    shape3(BALL, 0, 0, 16.6, 4, 4, 4, if ready { "#3dff9c" } else { "#ff3f4f" }, NEON);
    pop3();
    pop3();
}

export "gravity-flip" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let midair = toggle("midair");
    let gravity = number_control("gravity", 700);
    let steps, reset = advance(time, dt, LOOP);
    if reset { lv = Level {}; }
    for i in steps {
        let ctrl = tick(if playing() { Input {} } else { replay(midair) });
        step(ctrl, midair, gravity);
    }

    let t = sim_time();
    temple(t);
    if lv.dead > 0 {
        let u = 1 - lv.dead / 0.6;
        for k in 16 {
            let a = k * 0.393;
            let d = 4.4 * (1 - u);
            shape3(ROCK, lv.hero.x + 20 * u * cos(a), 10 * u * sin(k * 2.0), high(lv.hero.y) + 4.5 + 20 * u * sin(a), d, d, d, if k % 2 == 0 { "#ffe9d2" } else { "#ff7a3c" }, 0, a);
        }
    } else {
        hero(midair || standing(), t);
    }
    finish3();

    round_rect(4, 3, 32, 8.6, 3, "rgba(34,28,84,0.88)");
    label("ROOM", 8, 5.3, "#ffffff", 4.4);
    label_number(lv.room + 1, 0, 32, 5, "#ffe27a", 5, 2);
    round_rect(122, 3, 34, 8.6, 3, "rgba(34,28,84,0.88)");
    label("FLIPS", 126, 5.3, "#ffffff", 4.4);
    label_number(lv.flips, 0, 152, 5, "#ffe27a", 5, 2);
}
