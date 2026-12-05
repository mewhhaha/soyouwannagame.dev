namespace hill_diving_lesson;
import stage;
import kit;
import std;
import math;

let GRAVITY = 130.0;
let DRAG = 0.12;
let MIN_SPEED = 22.0;     // never stall in a valley
let CAM = 46.0;           // where the creature stands on screen
let LOOP = 11.0;

// The hills: a smooth curve of height against x, with y pointing down.
fn hill(x: f64) -> f64 {
    return 68.0 - (10.0 + 5.0 * sin(x * 0.019)) * sin(x * 0.065 + 1.2) - 2.5 * sin(x * 0.17 + 0.6);
}
// Slope: positive means the ground goes down toward the right.
fn slope(x: f64) -> f64 { return (hill(x + 0.6) - hill(x - 0.6)) / 1.2; }

struct Spark { x: f64 = 0, y: f64 = 0, born: f64 = -9 }

struct Mover { x: f64 = 0, y: f64 = 0, vx: f64 = 45, vy: f64 = 0, grounded: bool = true }

struct World {
    me: Mover = Mover {},
    pace: Mover = Mover {},       // the same creature that never holds the button
    hold: bool = false,
    sparks: Spark[16] = [Spark {}; 16], head: i64 = 0, spark_clock: f64 = 0,
}
var w = World {};
var autopilot_good = true;

// Hold while the ground goes down, let go while it goes up. The wrong timing does the opposite.
fn replay(world: World) -> Input {
    let down = slope(world.me.x) > 0.03;
    return Input { jump: down == autopilot_good };
}

fn speed(m: Mover) -> f64 { return hypot(m.vx, m.vy); }

fn fly(m: Mover&, hold: bool, dive: f64) {
    // The whole trick: holding makes gravity stronger.
    let g = if hold { GRAVITY * dive } else { GRAVITY };
    m.vy += g * STEP;
    m.vx -= m.vx * DRAG * STEP;
    m.vy -= m.vy * DRAG * STEP;
    m.x += m.vx * STEP;
    m.y += m.vy * STEP;
    let ground = hill(m.x);
    if m.y >= ground {
        // On the ground the creature keeps its speed but turns to follow the slope.
        // Pulled harder into a downhill it gains speed; on an uphill the strong gravity would take it away.
        let s = slope(m.x);
        let len = sqrt(1.0 + s * s);
        let along = max(MIN_SPEED, (m.vx + m.vy * s) / len);
        m.vx = along / len;
        m.vy = along * s / len;
        m.y = ground;
        m.grounded = true;
    } else {
        m.grounded = false;
    }
}

fn step(ctrl: Pad, dive: f64) {
    let hold = ctrl.jump || ctrl.action || ctrl.y > 0.5;
    w.hold = hold;
    fly(w.me, hold, dive);
    fly(w.pace, false, dive);
    if hold {
        w.spark_clock += STEP;
        if w.spark_clock > 0.03 {
            w.spark_clock = 0;
            w.sparks[w.head] = Spark { w.me.x, w.me.y, sim_time() };
            w.head = (w.head + 1) % 16;
        }
    }
}

fn draw_creature(sx: f64, sy: f64, ang: f64, diving: bool, flap: f64) {
    save();
    translate(sx, sy);
    rotate(ang);
    // Tucked and squashed while diving, round and winged while it flies.
    let ry = if diving { 3.4 } else { 4.4 };
    let rx = if diving { 5.6 } else { 4.6 };
    ell(0, -ry, rx, ry, "#ffcf5a");
    ell(1.0, -ry + 1.4, rx - 1.6, ry - 1.4, "#fff1c4");
    ell(2.2, -ry - 1.0, 1.0, 1.0, INK);
    quad(rx - 0.6, -ry - 0.4, rx + 2.4, -ry + 0.4, rx - 0.6, -ry + 1.2, rx - 0.6, -ry + 1.2, "#ff8a3d");
    if diving {
        ell(-1.0, -ry, 3.4, 1.4, "#e8a92a");
    } else {
        let lift = 3.0 * sin(flap * 14.0);
        quad(-1.5, -ry - 1.0, -7.5, -ry - 3.0 - lift, -6.5, -ry + 0.4, -1.5, -ry + 1.0, "#e8a92a");
    }
    restore();
}

export "hill-diving" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    autopilot_good = toggle("good");
    let dive = number_control("dive", 2.2);
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World {};
        w.me.y = hill(0);
        w.pace.y = hill(0);
    }
    for i in steps { step(tick(replay(w)), dive); }

    let cam = w.me.x - CAM;
    // Dusk sky, and two layers of far hills moving slower than the near ones.
    rect(0, 0, 160, 100, "#ffb8a0");
    rect(0, 0, 160, 34, "#ff9fae");
    rect(0, 0, 160, 14, "#e88ab8");
    ell(118, 40, 11, 11, "#fff1c4");
    var fx = 0.0;
    while fx < 160 {
        let wx1 = fx + cam * 0.35;
        let a = 60.0 + 9.0 * sin(wx1 * 0.03 + 2.0);
        let b = 60.0 + 9.0 * sin((wx1 + 2.5) * 0.03 + 2.0);
        quad(fx, a, fx + 2.5, b, fx + 2.5, 100, fx, 100, "#e58fb0");
        let wx2 = fx + cam * 0.6;
        let c = 68.0 + 7.0 * sin(wx2 * 0.045 + 0.5);
        let d = 68.0 + 7.0 * sin((wx2 + 2.5) * 0.045 + 0.5);
        quad(fx, c, fx + 2.5, d, fx + 2.5, 100, fx, 100, "#c96fa8");
        fx += 2;
    }
    // The playable hills.
    var sx = 0.0;
    while sx < 162 {
        let a = hill(cam + sx);
        let b = hill(cam + sx + 2.5);
        quad(sx, a, sx + 2.5, b, sx + 2.5, 100, sx, 100, "#3d8f9a");
        quad(sx, a + 7, sx + 2.5, b + 7, sx + 2.5, 100, sx, 100, "#2f7685");
        quad(sx, a, sx + 2.5, b, sx + 2.5, b + 1.8, sx, a + 1.8, "#8ee3b4");
        sx += 2;
    }

    // Glow left behind while holding.
    for i in 16 {
        let s = w.sparks[i];
        let age = sim_time() - s.born;
        if age >= 0 && age < 0.45 {
            opacity(0.8 * (1 - age / 0.45));
            ell(s.x - cam, s.y - 3, 2.6 * (1 - age / 0.45) + 0.4, 2.6 * (1 - age / 0.45) + 0.4, GOLD);
        }
    }
    opacity(1);

    // The plain creature, for comparison.
    let pace_x = w.pace.x - cam;
    if pace_x > -10 && pace_x < 170 {
        opacity(0.45);
        draw_creature(pace_x, w.pace.y, atan2(w.pace.vy, w.pace.vx) * 0.8, false, sim_time());
        opacity(1);
    }
    var ang = atan2(w.me.vy, w.me.vx);
    if !w.me.grounded { ang = clamp(ang, -0.9, 0.9) * 0.8; }
    draw_creature(CAM, w.me.y, ang, w.hold, sim_time());

    // Speed bar and the hold lamp.
    let v = speed(w.me);
    label("speed", 22, 4, WHITE, 4.0);
    label_number(v, 0, 46, 4, if v > 70 { GOLD } else { WHITE }, 4.0);
    label("ahead", 68, 4, WHITE, 4.0);
    label_number(w.me.x - w.pace.x, 0, 96, 4, if w.me.x > w.pace.x { GOLD } else { WHITE }, 4.0);
    label("hold", 156, 4, if w.hold { GOLD } else { "#ffe3ee" }, 4.0, 2.0);
    signal_jump(clock.prev.jump);
}
