namespace scorch_marks_lesson;
import stage;
import kit;
import wayfarer;
import std;
import math;

// The floor remembers. Every stone asks the fire how often it is hit, with the same shape the
// fire uses to burn the player, and gets darker by that much. So the marks can never be wrong.

let LOOP = 14.0;
let WALK = 27.0;
let SIZE = 1.1;
let HEADS = [44.0, 80.0, 116.0];
let WALL = 26.0;         // where the flames start
let PERIOD = 3.4;
let FIRE = 1.25;         // how long a breath lasts
let LANE = 52.0;

struct World {
    x: f64 = 26, y: f64 = 52, face: f64 = 0, phase: f64 = 0, moving: f64 = 0,
    burnt: f64 = -9, times: i64 = 0, wait: f64 = 0,
}
var w = World {};

// 0 while a head rests, then rising while it draws breath, and above 1 while it burns.
fn breath(i: i64) -> f64 {
    let t = (sim_time() + 0.9 + i * 1.25) % PERIOD;
    if t < PERIOD - FIRE - 0.5 { return 0; }
    if t < PERIOD - FIRE { return (t - (PERIOD - FIRE - 0.5)) / 0.5; }
    return 1 + (t - (PERIOD - FIRE)) / FIRE;
}

// How strongly the flame of one head reaches a point: 1 in the middle, 0 outside. The flame is a
// tongue that gets wider and then rounds off at its full length.
fn flame(i: i64, x: f64, y: f64, reach: f64) -> f64 {
    let far = (y - WALL) / reach;
    if far < 0 || far > 1.05 { return 0; }
    let wide = (4.5 + 7 * far) * sqrt(max(0.0, 1 - far * far * far));
    return clamp((1 - abs(x - HEADS[i]) / max(wide, 0.1)) * 2.4, 0, 1) * smoothly(1.05, 0.8, far);
}

// Nobody playing: with marks to read, wait on the clean stones between them and go when a breath
// ends. Without them, just walk, and be careful only after the first burn.
fn replay(marks: bool, reach: f64) -> Input {
    if sim_time() < (if marks { 0.4 } else { 1.0 }) || sim_time() - w.burnt < 0.9 { return Input {}; }
    for i in 3 {
        let ahead = HEADS[i] - 13 - w.x;
        if ahead < 1 && ahead > -3 {
            let b = breath(i);
            let t = (sim_time() + 0.9 + i * 1.25) % PERIOD;
            if (marks || w.times > i) && t > 0.55 { return Input {}; }
        }
    }
    return Input { x: 1, y: clamp((LANE - w.y) * 0.2, -1, 1) };
}

fn step(ctrl: Pad, reach: f64) {
    let now = sim_time();
    let hurt = now - w.burnt;
    let len = hypot(ctrl.x, ctrl.y);
    w.moving = approach(w.moving, if len > 0.1 && hurt > 0.5 { 1.0 } else { 0.0 }, STEP * 7);
    if hurt < 0.45 {
        // Thrown back to the last clean stones.
        w.x = max(26.0, w.x - 50 * STEP * (1 - hurt));
    } else if len > 0.1 {
        let v = WALK * STEP / max(1.0, len);
        w.x = clamp(w.x + ctrl.x * v, 24, 156);
        w.y = clamp(w.y + ctrl.y * v, 34, 76);
        w.phase += v / (STEP_LEN * SIZE);
        w.face += clamp(turn_to(w.face, atan2(ctrl.y, ctrl.x)), -8 * STEP, 8 * STEP);
    }
    if hurt > 1.2 {
        for i in 3 {
            if breath(i) > 1.08 && flame(i, w.x, w.y, reach) > 0.25 { w.burnt = now; w.times += 1; }
        }
    }
}

// Clean stone to soot, in steps.
let SOOT = ["#c9b6a4", "#a99584", "#806e66", "#5a4b4b", "#3b3036", "#28212a"];
let SOOT2 = ["#bda997", "#9e8a7b", "#77655f", "#524446", "#352b32", "#241e27"];

fn bridge(t: f64, marks: bool, reach: f64) {
    for i in 31 {
        for j in 9 {
            let x = -9 + i * 6.0;
            let y = 32 + j * 5.8;
            let u = scenic_seed((i * 11 + j * 7) as f64);
            var burn = 0.0;
            for k in 3 { burn = max(burn, flame(k, x, y, reach)); }
            // A little noise breaks up the edge of the mark, as real soot does.
            let level = if marks { clamp((burn * 5.6 + (u - 0.5) * 1.5 * (if burn > 0.02 { 1.0 } else { 0.0 })) as i64, 0, 5) } else { 0 };
            shape3(ROUND, x, y, -1.5 + 0.35 * u, 5.8, 5.6, 3, if u < 0.5 { SOOT[level] } else { SOOT2[level] }, GRAIN);
            if marks && level >= 4 && u > 0.72 {
                // Cracks that still glow a little after a breath.
                shape3(BLOCK, x, y, 0.35, 3.6, 0.35, 0.2, if (t * 2 + u * 9) % 3 < 1.4 { "#ff7a34" } else { "#a83c28" }, NEON, u * 9);
            }
        }
    }
    // Burnt arrows, a helmet and bones say the same thing a second time.
    if marks {
        for i in 3 {
            let x = HEADS[i];
            push3(x + 3, 44 + i * 6.0, 0.6, i * 1.3);
            if i == 1 {
                shape3(BALL, 0, 0, 1.4, 5, 5, 4.6, "#4a444e", METAL); shape3(BLOCK, 2, 0, 1.2, 1.4, 3.4, 1, INK);
            } else {
                for k in 3 { rod3(-2 + k, -3 + k * 2.4, 0.4, 3 + k, -1 + k * 2.4, 0.5, 0.5, "#d9cdb8"); shape3(BALL, 3 + k, -1 + k * 2.4, 0.5, 1.6, 1.6, 1.4, "#d9cdb8"); }
            }
            pop3();
        }
    }
    // The low wall at the front, and the arches going down to the lava.
    for i in 13 {
        let x = -8 + i * 14.0;
        shape3(ROUND, x, 86, -1, 13.4, 5, 7, if i % 2 == 0 { "#a08a80" } else { "#937d76" }, GRAIN);
    }
    shape3(BLOCK, 80, 58, -8, 320, 54, 10, "#6a5560", GRAIN);
    for i in 4 { shape3(ROUND, 8 + i * 48.0, 62, -30, 16, 46, 40, "#5b4855", GRAIN); }
    shape3(BLOCK, 80, 80, -46, 700, 460, 4, "#ff6a28", WAVES);
}

fn castle(t: f64) {
    for r in 7 {
        for i in 13 {
            let u = scenic_seed((r * 19 + i * 3) as f64);
            let x = -12 + i * 16.0 + (if r % 2 == 0 { 0.0 } else { 8.0 });
            shape3(ROUND, x, 16 + u, 4 + r * 9.0, 15.5, 10, 8.6, if u < 0.35 { "#7a5a70" } else if u < 0.7 { "#87667a" } else { "#6d4f66" }, GRAIN);
        }
    }
    for i in 4 {
        let x = 26 + i * 36.0;
        shape3(ROUND, x, 21, 30, 7, 9, 64, "#94748a", GRAIN);
        shape3(BLOCK, x, 26, 40, 4.6, 0.8, 22, "#e84a4a"); shape3(WEDGE, x, 26, 27.6, 4.6, 0.8, 3.4, "#e84a4a");
        shape3(GEM, x, 26.6, 42, 3, 0.8, 5, "#ffd23c", METAL);
    }
}

fn dragon(i: i64, t: f64) {
    let b = breath(i);
    let open = if b > 1 { 0.55 } else { 0.12 + 0.3 * b };
    // Local X points out of the wall, toward the player.
    push3(HEADS[i], WALL - 5, 12, PI / 2, 0, 0, 1.25);
    shape3(ROUND, -2, 0, 1, 6, 14, 15, "#c98a3c", METAL);
    shape3(BALL, 1, 0, 2, 9, 11, 9, "#e0a24a", METAL);
    push3(3, 0, 1.6, 0, 0, -open * 0.5);
    shape3(ROUND, 3, 0, 0.6, 8, 7.4, 3.4, "#e0a24a", METAL);
    for s in 2 {
        let q = s * 2 - 1.0;
        shape3(BALL, 6, q * 2, 2.2, 2, 1.8, 1.6, "#c98a3c", METAL);
        for k in 3 { shape3(CONE, 1.4 + k * 2.2, q * 3, -1.6, 1.1, 1.1, 2.2, "#fff4e0", 0, 0, PI); }
    }
    pop3();
    push3(3, 0, -1, 0, 0, open);
    shape3(ROUND, 2.6, 0, -1, 7.4, 6.4, 2, "#c98a3c", METAL);
    pop3();
    for s in 2 {
        let q = s * 2 - 1.0;
        shape3(BALL, 3.4, q * 3.6, 5, 2.6, 1.8, 2.2, if b > 0 { "#ffffff" } else { "#ff9a3c" }, NEON);
        shape3(CONE, -1.6, q * 4.6, 9, 2.8, 2.8, 8, "#fff0d0", 0, 0, -q * 0.5, -0.5);
    }
    if b > 0 && b <= 1 { shape3(BALL, 5, 0, 0, 5 * b, 5 * b, 3 * b, "#ffc04a", NEON); }
    pop3();
}

fn burn_air(i: i64, t: f64, reach: f64) {
    let b = breath(i) - 1;
    if b <= 0 { return; }
    // Puffs travel the length of the flame and fade out, inside the same outline that burns.
    let front = smoothly(0, 0.16, b);
    let tail = smoothly(0.86, 1, b);
    for k in 42 {
        let u = (k / 42.0 + t * 1.7) % 1;
        if u > front || u < tail { continue; }
        let wide = (3 + 6.4 * u) * sqrt(max(0.0, 1 - u * u * u));
        let a = k * 2.4;
        let s = (3.2 + 7.5 * u) * (1 - 0.45 * u);
        shape3(BALL, HEADS[i] + wide * 0.62 * cos(a), WALL + 3 + (reach - 4) * u, 12 - 7 * u + wide * 0.4 * sin(a), s, s * 1.3, s, if u < 0.25 { "#fff2b0" } else if u < 0.6 { "#ffb23c" } else { "#ff6a2a" }, NEON);
    }
    front_light(HEADS[i], WALL + reach * 0.55, 14, 44);
}

export "scorch-marks" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let marks = toggle("marks");
    let zone = toggle("zone");
    let reach = number_control("reach", 46);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(replay(marks, reach)), reach); }
    let now = sim_time();

    front3(time, -0.1, 0.62, 1.2, "#3a2148", "#ff8a4a", 80, 52, 9, 380);
    castle(time);
    bridge(time, marks, reach);
    for i in 3 { dragon(i, time); burn_air(i, time, reach); }
    if zone {
        // The outline of the test the code runs.
        for i in 3 {
            for s in 2 {
                var ox = HEADS[i];
                var oy = WALL + 4;
                for k in 1..19 {
                    let far = k / 18.0;
                    let y = WALL + reach * far;
                    let half = (4.5 + 7 * far) * sqrt(max(0.0, 1 - far * far * far)) * 0.9;
                    let x = HEADS[i] + (s * 2 - 1.0) * half;
                    if k > 2 { rod3(ox, oy, 0.8, x, y, 0.8, 0.45, "#7ff4ff", NEON); }
                    ox = x; oy = y;
                }
            }
        }
    }
    let hurt = now - w.burnt;
    let hot = hurt < 1.6;
    var p = Pose {};
    p.phase = w.phase;
    p.stride = w.moving;
    p.lean = 0.12 * w.moving - (if hurt < 0.45 { 0.4 } else { 0.0 });
    p.air = if hurt < 0.45 { 1.0 } else { 0.0 };
    p.blink = if hurt < 0.6 || time % 3.3 < 0.1 { 1.0 } else { 0.0 };
    push3(w.x, w.y, if hurt < 0.45 { 20 * hurt * (0.45 - hurt) * 4 } else { 0.0 }, w.face, 0, 0, SIZE);
    traveller3(p, if hot { "#3a3038" } else { "#3f8fd0" }, if hot { "#5a4a44" } else { "#ffe27a" }, if hot { "#1f1a20" } else { "#8a3f2a" });
    pop3();
    if hot {
        for k in 7 {
            let u = (hurt * 1.2 + k / 7.0) % 1;
            shape3(BALL, w.x - 3 * u + 2 * sin(k * 2.0), w.y, 16 + 14 * u, 3 + 3 * u, 3 + 3 * u, (3 + 3 * u) * (1 - u), "#6a5a64");
        }
    }
    finish_front3();
}
