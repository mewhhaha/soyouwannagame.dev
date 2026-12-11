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

fn hero(x: f64, y: f64, face: f64, gs: f64, ready: bool) {
    save();
    translate(x, y - 4.5);
    scale(face * 1.3, gs * 1.3);
    // Feet point the way gravity pulls. The antenna points the other way.
    rect(-2.4, 1.6, 1.8, 2.0, "#b8bde0");
    rect(0.6, 1.6, 1.8, 2.0, "#b8bde0");
    rect(-3, -3, 6, 5, WHITE);
    rect(-3, -3, 6, 1, "#c8ccf0");
    rect(-0.4, -2.0, 3.4, 2.2, INK);
    rect(0.4, -1.4, 1.0, 1.0, if ready { MINT } else { "#3a4a66" });
    rect(1.8, -1.4, 0.9, 1.0, if ready { MINT } else { "#3a4a66" });
    line(0, -3, 0, -5.0, "#b8bde0");
    ell(0, -5.4, 0.9, 0.9, SUN);
    restore();
}

fn spikes(col: i64, floor_side: bool) {
    let x = col * TILE;
    let y = if floor_side { TOP + 70.0 } else { TOP + 10.0 };
    let base = if floor_side { y + 10.0 } else { y };
    let tip = if floor_side { y + 4.5 } else { y + 5.5 };
    for k in 2 {
        let l = x + k * 5.0;
        quad(l, base, l + 2.5, tip, l + 5.0, base, l + 5.0, base, "#ff5d6c");
    }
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

    // The room.
    draw_image("bg/cosmos.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.54)");
    for i in 16 {
        rect(i * TILE + 9.5, TOP + 10, 0.5, 70, "#171a38");
    }
    rect(0, TOP, 160, 10, STONE2);
    rect(0, TOP + 9, 160, 1, STONE);
    rect(0, TOP + 80, 160, 10, STONE2);
    rect(0, TOP + 80, 160, 1, STONE);
    for col in 16 {
        if spike_floor(col) { spikes(col, true); }
        if spike_ceil(col) { spikes(col, false); }
    }
    label("ROOM", 4, TOP + 2.5, INK, 5.0);
    label_number(lv.room + 1, 0, 24, TOP + 2.5, INK, 5.0);
    label("FLIPS", 136, TOP + 2.5, INK, 5.0, 2);
    label_number(lv.flips, 0, 156, TOP + 2.5, INK, 5.0, 2);

    for i in 12 {
        if lv.trail_x[i] > -50 && lv.dead <= 0 {
            opacity(0.5 * (1.0 - i / 12.0));
            ell(lv.trail_x[i], TOP + lv.trail_y[i], 3.2, 3.2, MINT);
            opacity(1.0);
        }
    }
    let h = lv.hero;
    if lv.dead > 0 {
        let p = 1.0 - lv.dead / 0.6;
        opacity(1.0 - p);
        ring(h.x, TOP + h.y - 4.5, 3.0 + 14.0 * p, RED);
        ring(h.x, TOP + h.y - 4.5, 1.0 + 8.0 * p, RED);
        opacity(1.0);
    } else {
        if lv.ring > 0 {
            opacity(lv.ring / 0.3);
            ring(h.x, TOP + h.y - 4.5, 4.0 + 18.0 * (1.0 - lv.ring / 0.3), WHITE);
            opacity(1.0);
        }
        hero(h.x, TOP + h.y, h.facing, lv.gs, midair || standing());
    }
}
