namespace slide_hop_lesson;
import stage;
import kit;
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

fn draw_runner(x: f64, h: f64, state: i64, run_clock: f64, tint: const u8[:]) {
    let y = GY - h;
    if state == 1 {
        // Low and long: a body lying along the ground, one leg out in front.
        ell(x - 2, y - 3.4, 8, 3.2, tint);
        ell(x + 7, y - 4.4, 3.2, 3.2, "#ffe3c9");
        rect(x + 6, y - 6.4, 4, 1.6, INK);
        line(x + 2, y - 2.4, x + 11, y - 1.2, tint);
        line(x - 8, y - 3, x - 15, y - 2, MAG);
    } else if state == 2 {
        // Tucked: knees up.
        ell(x, y - 10, 4, 5.5, tint);
        ell(x + 2.5, y - 17, 3.2, 3.2, "#ffe3c9");
        rect(x + 2.5, y - 18.8, 4, 1.6, INK);
        line(x, y - 6, x + 5, y - 4, tint);
        line(x, y - 6, x - 3, y - 2, tint);
        line(x - 3, y - 12, x - 12, y - 10, MAG);
    } else {
        let s = sin(run_clock * 14.0);
        ell(x, y - 10, 4, 5.8, tint);
        ell(x + 2, y - 18, 3.2, 3.2, "#ffe3c9");
        rect(x + 2, y - 19.8, 4, 1.6, INK);
        line(x, y - 5, x + 5 * s, y - 0.5 - 1.5 * abs(cos(run_clock * 14.0)), tint);
        line(x, y - 5, x - 5 * s, y - 0.5 - 1.5 * abs(sin(run_clock * 14.0)), tint);
        line(x - 2, y - 13, x - 12, y - 11 + 2 * s, MAG);
    }
}

export "slide-hop" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let on = toggle("slide");
    let boost = number_control("boost", 22);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(replay(w)), on, boost); }

    // The world scrolls past a runner who stays at CAM.
    rect(0, 0, 160, 100, "#1c2150");
    rect(0, 0, 160, 40, "#242a66");
    rect(0, 40, 160, 20, "#2f3680");
    // Far hills move slowly, near posts move at the real speed.
    for k in 8 {
        let hx = ((k * 38.0 - w.x * 0.15) % 304.0 + 304.0) % 304.0 - 40.0;
        quad(hx, GY, hx + 20, 52 + (k % 3) * 6, hx + 40, GY, hx + 40, GY, "#3a4290");
    }
    rect(0, GY, 160, 20, "#14173f");
    rect(0, GY, 160, 2, SKY);
    for k in 18 {
        let gx = ((k * 14.0 - w.x) % 252.0 + 252.0) % 252.0 - 30.0;
        rect(gx, GY + 6, 6, 1.4, "#3a4290");
        if k % 3 == 0 { rect(gx + 2, GY - 12, 2, 12, "#5560b8"); }
    }

    // Speed lines, longer the faster you go.
    let fast = clamp((w.v - RUN) / 60.0, 0.0, 1.0);
    for k in 7 {
        let lx = ((k * 41.0 - w.x * 1.7) % 220.0 + 220.0) % 220.0 - 30.0;
        let ly = 26.0 + (k * 17) % 44;
        opacity(0.15 + 0.35 * fast);
        line(lx, ly, lx + 8 + 26 * fast, ly, WHITE);
    }
    opacity(1);

    // The pace runner, a plain runner for comparison.
    let pace_x = CAM + (w.pace - w.x);
    if pace_x > -10 && pace_x < 170 {
        opacity(0.45);
        draw_runner(pace_x, 0, 0, sim_time(), STONE);
        opacity(1);
    }

    for i in 24 {
        let s = w.sparks[i];
        let age = sim_time() - s.born;
        if age >= 0 && age < 0.4 {
            opacity(1 - age / 0.4);
            let sx = CAM + (s.x - w.x) + s.vx * age;
            let sy = GY - 1 - (s.vy * age - 200 * age * age);
            if sy < GY { rect(sx, sy, 1.4, 1.4, GOLD); }
        }
    }
    opacity(1);
    draw_runner(CAM, w.h, w.state, sim_time(), SKY);

    // Speed graph: the last six seconds, with the plain running speed as a dashed line.
    box(86, 4, 70, 30, "#0a0c26");
    let top = 150.0;
    line(86, 34 - RUN / top * 30, 156, 34 - RUN / top * 30, STONE, 2, 2);
    for i in 1..w.hist_n {
        let a = w.hist[i - 1];
        let b = w.hist[i];
        let col = if b > RUN + 2 { GOLD } else { MOSS };
        line(86 + (i - 1) * 70.0 / 59.0, 34 - a / top * 30, 86 + i * 70.0 / 59.0, 34 - b / top * 30, col);
    }
    label("speed", 88, 5, WHITE, 4.0);
    label_number(w.v, 0, 154, 5, if w.v > RUN + 2 { GOLD } else { WHITE }, 4.0, 2.0);
    label("ahead", 22, 5, WHITE, 4.0);
    label_number(w.x - w.pace, 0, 50, 5, if w.x > w.pace { GOLD } else { WHITE }, 4.0);
    signal_jump(clock.prev.jump);
}
