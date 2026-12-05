namespace climb_stamina_lesson;
import stage;
import kit;
import std;
import math;

let WALK = 34.0;
let CLIMB = 12.0;        // climbing speed, units per second
let DRAIN = 24.0;        // stamina spent per second of climbing
let LEAP_COST = 18.0;    // a leap is a chunk, taken all at once
let LEAP_RISE = 11.0;    // and carries you this far up
let REFILL = 25.0;       // stamina regained per second on flat ground
let LOOP = 15.0;

// A cliff of three faces. FACE is where each wall stands, FLOOR is the height of each flat part:
// the ground, two ledges and the top.
let FACE = [58.0, 92.0, 124.0];
let FLOOR = [88.0, 66.0, 44.0, 24.0];

struct World {
    mode: i64 = 0,           // 0 on flat ground, 1 on a wall, 2 falling
    k: i64 = 0,              // which flat part (or which face) we are on
    x: f64 = 12, y: f64 = 88, vy: f64 = 0,
    stamina: f64 = 60, size: f64 = 60,
    tired: bool = false,     // after running out, the wheel has to fill before you can climb again
    leap_left: f64 = 0, leaps: i64 = 0, slips: i64 = 0, age: f64 = 0, moving: f64 = 0,
}
var w = World {};

// Where this flat part starts and ends along x.
fn flat_from(k: i64) -> f64 { if k == 0 { return 0.0; } return FACE[k - 1] + 3.0; }
fn flat_to(k: i64) -> f64 { if k == 3 { return 157.0; } return FACE[k] - 3.0; }

// The autopilot climbs, leaps once, runs dry on the first ledge because it will not stop to rest,
// then learns and rests to a full wheel before every climb.
fn replay(world: World) -> Input {
    if world.mode == 0 {
        let k = world.k;
        if k == 3 { return Input {}; }
        let patient = world.slips > 0 || k != 1;
        if patient && world.stamina < world.size - 0.5 { return Input {}; }
        if world.x < flat_to(k) - 0.5 { return Input { x: 1 }; }
        return Input { y: -1 };
    }
    if world.mode == 1 {
        let leap = world.k == 0 && world.leaps == 0 && world.y < 82;
        return Input { y: -1, jump: leap };
    }
    return Input {};
}

fn step(ctrl: Pad, limit: bool, size: f64) {
    w.age += STEP;
    w.moving = 0;
    // The size slider changes how big the wheel is; the same drain empties a small one sooner.
    if size != w.size {
        w.stamina = w.stamina * size / w.size;
        w.size = size;
    }
    if w.mode == 0 {
        // Flat ground: walk, and the wheel refills.
        w.x = clamp(w.x + ctrl.x * WALK * STEP, flat_from(w.k), flat_to(w.k));
        w.stamina = min(w.size, w.stamina + REFILL * STEP);
        if w.stamina >= w.size { w.tired = false; }
        let at_wall = w.k < 3 && w.x >= flat_to(w.k) - 0.5;
        if at_wall && ctrl.y < 0 && !w.tired {
            w.mode = 1;
        }
    } else if w.mode == 1 {
        // On a wall: any wall is climbable, but moving costs stamina.
        w.x = FACE[w.k] - 3.0;
        var rise = 0.0;
        if w.leap_left > 0 {
            rise = 55.0;
            w.leap_left -= STEP;
        } else if ctrl.y < 0 {
            rise = CLIMB;
        } else if ctrl.y > 0 {
            rise = -CLIMB;
        }
        if ctrl.jump_pressed && w.leap_left <= 0 && (w.stamina >= LEAP_COST || !limit) {
            w.leap_left = LEAP_RISE / 55.0;
            w.leaps += 1;
            if limit { w.stamina -= LEAP_COST; }
        }
        w.y -= rise * STEP;
        if rise > 0 {
            w.moving = 1;
            if limit { w.stamina -= DRAIN * STEP; }
        }
        // Out of stamina: let go and fall to the ledge below.
        if w.stamina <= 0 && limit {
            w.stamina = 0;
            w.tired = true;
            w.mode = 2;
            w.vy = 0;
            w.slips += 1;
        }
        // The top of the wall: pull up onto the flat part.
        if w.y <= FLOOR[w.k + 1] {
            w.y = FLOOR[w.k + 1];
            w.k += 1;
            w.x = flat_from(w.k) + 2;
            w.mode = 0;
        }
        if w.y >= FLOOR[w.k] && ctrl.y > 0 {
            w.y = FLOOR[w.k];
            w.mode = 0;
            w.x = flat_to(w.k);
        }
    } else {
        w.vy += 320.0 * STEP;
        w.y += w.vy * STEP;
        if w.y >= FLOOR[w.k] {
            w.y = FLOOR[w.k];
            w.vy = 0;
            w.mode = 0;
            w.x = flat_to(w.k);
        }
    }
}

// An arc of the wheel: a fraction of a full turn starting at the top, drawn in short lines.
fn arc(cx: f64, cy: f64, r: f64, frac: f64, col: const u8[:]) {
    let n = 28;
    for i in n {
        let a0 = (i as f64) / n;
        if a0 < frac {
            let a1 = min(frac, (i + 1.0) / n);
            let t0 = -PI / 2 + a0 * 2 * PI;
            let t1 = -PI / 2 + a1 * 2 * PI;
            line(cx + cos(t0) * r, cy + sin(t0) * r, cx + cos(t1) * r, cy + sin(t1) * r, col);
            line(cx + cos(t0) * (r - 1), cy + sin(t0) * (r - 1), cx + cos(t1) * (r - 1), cy + sin(t1) * (r - 1), col);
        }
    }
}

fn draw_climber(x: f64, y: f64, mode: i64, clock: f64) {
    if mode == 1 {
        // Clinging: arms up on the wall, body hanging, a foot out.
        let sway = sin(clock * 9.0);
        ell(x - 1, y - 6, 3.6, 5.2, "#3bc2a6");
        ell(x + 0.4, y - 13, 3.2, 3.2, "#3bc2a6");
        ell(x + 1.4, y - 17, 1.6, 2.4, LEAF);
        line(x + 1, y - 9, x + 3, y - 15 + sway, "#3bc2a6");
        line(x + 1, y - 7, x + 3, y - 12 - sway, "#3bc2a6");
        line(x - 1, y - 2, x + 2, y - 0.5 + sway, INK);
        line(x - 2, y - 2, x + 1, y + 0.5 - sway, INK);
        ell(x + 1.6, y - 13, 0.7, 0.7, INK);
    } else if mode == 2 {
        ell(x, y - 6, 4, 4.6, "#3bc2a6");
        ell(x, y - 12, 3.2, 3.2, "#3bc2a6");
        ell(x, y - 16, 1.6, 2.4, LEAF);
        line(x - 3, y - 8, x - 6, y - 14, "#3bc2a6");
        line(x + 3, y - 8, x + 6, y - 14, "#3bc2a6");
        ell(x + 1, y - 12, 0.7, 0.9, INK);
        ell(x - 1, y - 12, 0.7, 0.9, INK);
    } else {
        let s = sin(clock * 12.0);
        ell(x, y - 6, 3.8, 5.0, "#3bc2a6");
        ell(x + 0.5, y - 13, 3.2, 3.2, "#3bc2a6");
        ell(x + 0.5, y - 17.4, 1.6, 2.4, LEAF);
        ell(x + 1.8, y - 13, 0.7, 0.7, INK);
        line(x - 1, y - 2, x - 1 + 2 * s * w.moving, y - 0.4, INK);
        line(x + 1, y - 2, x + 1 - 2 * s * w.moving, y - 0.4, INK);
    }
}

export "climb-stamina" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let limit = toggle("limit");
    let size = number_control("size", 60);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; w.size = size; w.stamina = size; }
    for i in steps { step(tick(replay(w)), limit, size); }

    // Sky and the cliff.
    rect(0, 0, 160, 100, "#8cc3ee");
    rect(0, 0, 160, 38, "#6fa8ff");
    quad(0, 88, 30, 52, 62, 88, 62, 88, "#86b7ea");
    quad(40, 88, 70, 44, 104, 88, 104, 88, "#7aaee4");
    ell(30, 22, 12, 4, "#e9f3ff");
    ell(38, 20, 9, 4, "#e9f3ff");
    ell(110, 16, 11, 3, "#e9f3ff");
    rect(FACE[0], FLOOR[1], 160 - FACE[0], 100, "#9a6a48");
    rect(FACE[1], FLOOR[2], 160 - FACE[1], 100, "#8a5c40");
    rect(FACE[2], FLOOR[3], 160 - FACE[2], 100, "#794f38");
    rect(0, FLOOR[0], FACE[0], 20, "#6e4733");
    // Flat tops are green; the walls are marked with hold-like dots to say they can be climbed.
    for k in 4 {
        let fx = if k == 0 { 0.0 } else { FACE[k - 1] };
        let tx = if k == 3 { 160.0 } else { FACE[k] };
        rect(fx, FLOOR[k], tx - fx, 2.4, LEAF);
    }
    for k in 3 {
        let top = FLOOR[k + 1] + 3;
        var yy = top;
        while yy < FLOOR[k] - 1 {
            rect(FACE[k] + 2, yy, 1.6, 1.6, "#b68760");
            rect(FACE[k] + 6, yy + 3, 1.2, 1.2, "#b68760");
            yy += 6;
        }
        line(FACE[k], FLOOR[k + 1], FACE[k], FLOOR[k], "#4a2f22");
    }
    // A small flag on the top, so the goal reads.
    line(148, FLOOR[3], 148, FLOOR[3] - 14, INK);
    quad(148, FLOOR[3] - 14, 156, FLOOR[3] - 11, 148, FLOOR[3] - 8, 148, FLOOR[3] - 8, RED);

    draw_climber(w.x, w.y, w.mode, w.age);

    // The wheel, above the head. It fills clockwise, and goes red when empty.
    let frac = w.stamina / w.size;
    let wx = w.x - 12;
    let wy = w.y - 15;
    if !limit {
        opacity(0.7);
        rect(w.x - 20, w.y - 27, 26, 7, "#1b2040");
        opacity(1);
        label("no limit", w.x - 7, w.y - 26, WHITE, 4.0, 1.0);
    } else {
        let low = frac < 0.3;
        let flash = w.tired && (((w.age * 6.0) as i64) % 2 == 0);
        let col = if flash { RED } else if low { RED } else if frac < 0.6 { GOLD } else { MOSS };
        opacity(0.75);
        ell(wx, wy, 7.5, 7.5, "#1b2040");
        opacity(1);
        ring(wx, wy, 6, "#3a4270");
        ring(wx, wy, 5, "#3a4270");
        arc(wx, wy, 6, frac, col);
        arc(wx, wy, 5, frac, col);
        if flash { ring(wx, wy, 7.6, RED); }
    }
    signal_jump(clock.prev.jump);
}
