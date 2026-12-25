namespace slide_hop_lesson;
import stage;
import kit;
import sideview;
import std;
import math;

let RUN = 50.0;            // top running speed, in units per second
let ACC = 220.0;
let RUN_FRICTION = 100.0;  // on foot, speed above the run limit bleeds away quickly
let SLIDE_FRICTION = 7.0;  // in a slide it hardly bleeds at all
let DRAG = 0.035;          // a little air and ground drag, so the speed cannot grow forever
let MIN_SLIDE = 38.0;      // too slow to start a slide
let COOLDOWN = 1.1;        // seconds before a slide gives its boost again
let JUMP = 105.0;
let GRAVITY = 420.0;
let LOOP = 9.0;
let GY = 80.0;             // the ground line on screen
let CAM = 52.0;            // where the runner stands on screen

// Ground, slide and air, with the speed carried between them.
struct Spark { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, born: f64 = -9 }

struct World {
    x: f64 = 0, v: f64 = 0, h: f64 = 0, vh: f64 = 0,
    state: i64 = 0,            // 0 running, 1 sliding, 2 in the air
    st: f64 = 0, cool: f64 = 0,
    pace: f64 = 0, pace_v: f64 = 0,
    hist: f64[60] = [0.0; 60], hist_n: i64 = 0, hist_clock: f64 = 0,
    sparks: Spark[24] = [Spark {}; 24], head: i64 = 0, spark_clock: f64 = 0,
}
var w = World {};

// Run, crouch as soon as there is speed, and jump when the slide has had its moment.
fn replay(world: World) -> Input {
    let t = sim_time();
    if t < 0.7 { return Input { x: 1 }; }
    // With the slide off, the same inputs end up hopping on foot instead.
    let ready = world.state != 2 && world.st > 0.62;
    return Input { x: 1, y: 1, jump: ready };
}

fn start_slide(boost: f64) {
    w.state = 1;
    w.st = 0;
    // The boost: a small push the first time you slide, then a cooldown.
    if w.cool <= 0 {
        w.v += boost;
        w.cool = COOLDOWN;
    }
}

fn step(ctrl: Pad, on: bool, boost: f64) {
    let crouch = ctrl.y > 0.5;
    w.st += STEP;
    w.cool = max(0.0, w.cool - STEP);
    if w.state == 2 {
        // In the air nothing slows you but drag, so a jump out of a slide keeps the speed.
        w.vh -= GRAVITY * STEP;
        w.h += w.vh * STEP;
        w.v -= w.v * DRAG * STEP;
        if w.h <= 0 && w.vh < 0 {
            w.h = 0;
            w.vh = 0;
            w.state = 0;
            w.st = 0;
            // Land with crouch held and the next slide starts at once, before the run friction bites.
            if on && crouch && w.v > MIN_SLIDE { start_slide(boost); }
        }
    } else {
        if w.state == 0 {
            if ctrl.x > 0 && w.v < RUN {
                w.v = min(RUN, w.v + ACC * STEP);
            } else if w.v > RUN {
                w.v = max(RUN, w.v - RUN_FRICTION * STEP);
            }
            if on && crouch && w.v > MIN_SLIDE { start_slide(boost); }
        } else {
            w.v -= SLIDE_FRICTION * STEP + w.v * DRAG * STEP;
            if !crouch || w.v < MIN_SLIDE * 0.7 {
                w.state = 0;
                w.st = 0;
            }
        }
        if ctrl.jump_pressed {
            w.vh = JUMP;
            w.state = 2;
            w.st = 0;
        }
    }
    w.x += w.v * STEP;
    // The pace runner: plain running, no tricks, for comparison.
    w.pace_v = min(RUN, w.pace_v + ACC * STEP);
    w.pace += w.pace_v * STEP;
    if w.state == 1 {
        w.spark_clock += STEP;
        if w.spark_clock > 0.025 {
            w.spark_clock = 0;
            let k = w.head;
            w.sparks[k] = Spark { w.x - 6, 0, -20 - 25 * ((k * 7) % 5) / 4.0, 18 + 6 * ((k * 3) % 4), sim_time() };
            w.head = (k + 1) % 24;
        }
    }
    w.hist_clock += STEP;
    if w.hist_clock >= 0.1 {
        w.hist_clock = 0;
        if w.hist_n < 60 {
            w.hist[w.hist_n] = w.v;
            w.hist_n += 1;
        } else {
            for i in 59 { w.hist[i] = w.hist[i + 1]; }
            w.hist[59] = w.v;
        }
    }
}

// ---- drawing ----

let ICE = 20.0;      // height of the ice, the same line as GY

// Repeat something every gap units along the track. far slows the things in the distance.
fn along(k: i64, gap: f64, total: i64, far: f64) -> f64 {
    let all = gap * total;
    return (((k * gap - w.x * far) % all) + all) % all - gap;
}

fn valley(t: f64) {
    side3(t, 0.2, "#4aa8ff", "#d8f4ff");
    // Peaks far away, then pines, then the track.
    for k in 7 {
        let x = along(k, 44, 7, 0.08);
        let tall = 44 + (k * 17) % 26;
        shape3(PEAK, x, -120, ICE + tall / 2 - 12, 62, 50, tall, if k % 2 == 0 { "#7a9cf0" } else { "#8fb0fa" }, 0, 0.5);
        shape3(PEAK, x, -119, ICE + tall * 0.8 - 11.5, 26, 21, tall * 0.42, "#ffffff", 0, 0.5);
    }
    for k in 9 {
        let x = along(k, 26, 9, 0.35);
        shape3(BALL, x, -66, ICE - 8, 44, 30, 26, "#e6f4ff");
        pine3(x + 6, -52, ICE - 1, 1.1 + (k % 3) * 0.3);
        shape3(CONE, x + 6, -52, ICE + 17 + (k % 3) * 4.4, 5, 5, 5, "#ffffff");
    }
    shape3(BLOCK, 80, -20, ICE - 12, 260, 62, 24, "#a8e4ff");
    for k in 15 {
        let x = along(k, 16, 15, 1);
        shape3(BLOCK, x, 0, ICE - 0.3, 15.6, 17, 1.4, if k % 2 == 0 { "#e4faff" } else { "#c4efff" });
        shape3(ROUND, x, 11.4, ICE - 10, 15, 2, 19, if k % 2 == 0 { "#6fc4ff" } else { "#5cb4fa" });
        shape3(BALL, x, -11, ICE + 0.6, 16, 7, 5, "#ffffff");
    }
    // Arches with flags. They go by faster and faster.
    for k in 4 {
        let x = along(k, 64, 4, 1);
        for s in 2 {
            let y = s * 24 - 13.0;
            shape3(DRUM, x, y, ICE + 17, 2.2, 2.2, 34, if s == 0 { "#ff5f7c" } else { "#ff7a4a" });
            shape3(BALL, x, y, ICE + 35, 4, 4, 4, "#ffd23c", METAL);
        }
        // A string of flags to the next pole.
        rod3(x, -13, ICE + 33, x + 64, -13, ICE + 33, 0.4, "#ffffff");
        for f in 8 { shape3(CONE, x + 4.5 + f * 8, -12.6, ICE + 29.6, 6, 1, 6, ["#ffd23c", "#4fe0a0", "#ff7ab0", "#7a8cff"][f % 4], 0, 0, PI); }
    }
}

// A penguin. It runs upright, slides on its belly, and tucks up in the air.
fn penguin(x: f64, h: f64, state: i64, travel: f64, plain: bool, t: f64) {
    let coat = if plain { "#93a4c8" } else { "#3a4ad0" };
    let front = if plain { "#dfe6f4" } else { "#ffffff" };
    let beak = if plain { "#c8b48c" } else { "#ffa02e" };
    let scarf = if plain { "#b4bedc" } else { "#ff4a6e" };
    // Lying down means turning the whole bird forward.
    let turn = if state == 1 { 1.36 } else if state == 2 { 0.75 - 0.004 * w.vh } else { 0.16 };
    let beat = travel * 0.32;
    let rock = if state == 0 { 0.13 * sin(beat) } else { 0.0 };
    let lift = if state == 1 { 5.4 } else { 0.8 };
    push3(x, if plain { -5.5 } else { 2.0 }, ICE + h + lift, 0.4, rock, turn, 1.35);
    let mid = 7.6;
    shape3(BALL, 0, 0, mid, 10.6, 11, 14, coat);
    shape3(BALL, 1.7, 0.4, mid - 0.6, 8.8, 9, 12, front);
    for k in 2 {
        let s = k * 2 - 1.0;
        // Feet paddle on the ground and trail behind in a slide.
        let step = if state == 0 { 3 * s * sin(beat) } else { 0.0 };
        shape3(ROUND, 1 + step, s * 2.8, if state == 0 { 0.8 + max(0.0, s * cos(beat)) * 1.6 } else { 0.4 }, 5.4, 3.8, 1.8, beak);
        // Wings: flapping when it runs, swept back in a slide, wide in the air.
        let out = if state == 1 { 0.3 } else if state == 2 { 1.5 + 0.3 * sin(t * 30) } else { 0.7 + 0.35 * sin(beat * 2 + k) };
        push3(-0.4, s * 4.6, mid + 3, 0, s * out);
        shape3(BALL, 0, 0, -4, 4.4, 1.8, 9.6, coat);
        pop3();
    }
    // Head, turned back up so it always looks where it is going.
    push3(0.6, 0, mid + 8, 0, 0, -turn * 0.86);
    shape3(BALL, 0, 0, 1.4, 9.4, 9.6, 9, coat);
    shape3(BALL, 1.9, 0, 0.8, 6.6, 7.6, 6.8, front);
    shape3(CONE, 6, 0, 0.6, 3.4, 4, 4.4, beak, 0, 0, 0, PI / 2);
    for k in 2 {
        let s = k * 2 - 1.0;
        shape3(BALL, 4.4, s * 2, 2.4, 1.4, 1.7, 2.6, "#241448");
        shape3(BALL, 5, s * 1.9 + 0.3, 3, 0.6, 0.7, 0.9, "#ffffff", NEON);
        if !plain { shape3(BALL, 3.9, s * 3.3, 0.2, 1, 1.4, 1, "#ff9fb8"); }
    }
    if !plain {
        // Goggles pushed up on its forehead.
        shape3(DRUM, 0, 0, 4.6, 8.4, 8.6, 1.5, "#ffd23c");
        for k in 2 { shape3(BALL, 3.6, k * 3.6 - 1.8, 4.9, 2, 3, 2.8, "#4fe8ff", METAL); }
    }
    pop3();
    shape3(DRUM, 0.4, 0, mid + 4.6, 9, 9.2, 2, scarf);
    for k in 4 {
        let wave = sin(t * 16 - k * 1.1) * (0.5 + k * 0.35);
        shape3(ROCK, -5 - k * 2, wave, mid + 4.6 + wave * 0.6 + (if state == 1 { 0.0 } else { k * 0.2 }), 3, 2.6, 2.4, scarf);
    }
    pop3();
}

fn hud() {
    let fast = w.v > RUN + 2;
    round_rect(20, 3, 50, 9.4, 3, "rgba(44,26,110,0.94)");
    label("AHEAD", 24, 5.6, "#c8baff", 4.4);
    label_number(max(0.0, w.x - w.pace), 0, 66, 5.4, if w.x > w.pace + 1 { "#ffe27a" } else { WHITE }, 4.8, 2);
    round_rect(107, 3, 50, 9.4, 3, if fast { "rgba(214,120,10,0.95)" } else { "rgba(44,26,110,0.94)" });
    label("SPEED", 111, 5.6, if fast { "#fff0c8" } else { "#c8baff" }, 4.4);
    label_number(w.v, 0, 153, 5.4, WHITE, 4.8, 2);

    // Speed over the last six seconds. The dashed line is the running limit.
    round_rect(3, 82.6, 154, 15, 3, "rgba(44,26,110,0.94)");
    let top = 150.0;
    let bottom = 95.8;
    let tall = 11.4;
    for i in w.hist_n {
        let v = w.hist[i];
        let h = max(0.6, clamp(v / top, 0.0, 1.0) * tall);
        rect(8 + i * 2.4, bottom - h, 2, h, if v > RUN + 2 { "#ffc93c" } else { "#35d68a" });
    }
    let limit = bottom - RUN / top * tall;
    line_w(8, limit, 152, limit, "#ffffff", 0.6, 2.2, 1.8);
    if w.hist_n < 46 { label("RUNNING LIMIT", 152, limit - 5.2, "#ffffff", 3.8, 2); }
}

export "slide-hop" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let on = toggle("slide");
    let boost = number_control("boost", 22);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(replay(w)), on, boost); }

    let t = sim_time();
    let fast = clamp((w.v - RUN) / 60.0, 0.0, 1.0);
    valley(t);
    // The one that only runs, for comparison.
    let other = CAM + w.pace - w.x;
    if other > -14 { penguin(other, 0, 0, w.pace, true, t); }
    // Chips of ice from under the belly.
    for i in 24 {
        let s = w.sparks[i];
        let age = t - s.born;
        if age < 0 || age > 0.4 { continue; }
        let z = ICE + 1 + s.vy * age - 120 * age * age;
        let d = 3 * (1 - age / 0.4);
        if z > ICE - 1 { shape3(GEM, CAM + s.x - w.x + s.vx * age, 6 - (i % 5) * 1.6, z, d, d, d, if i % 3 == 0 { "#ffffff" } else { "#8fe8ff" }, 0, i); }
    }
    // Wind, once it is faster than running.
    if fast > 0.05 {
        for k in 9 {
            let x = (((k * 37.0 - w.x * 2.2) % 210.0) + 210.0) % 210.0 - 30;
            rod3(x, 12, ICE + 6 + (k * 17) % 50, x + 8 + 26 * fast, 12, ICE + 6 + (k * 17) % 50, 0.18 + 0.2 * fast, "#ffffff", NEON);
        }
    }
    penguin(CAM, w.h, w.state, w.x, false, t);
    finish_side3();
    hud();
    signal_jump(clock.prev.jump);
}
