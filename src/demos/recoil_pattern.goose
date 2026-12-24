namespace recoil_pattern_lesson;
import stage;
import kit;
import std;
import math;

// A spray pattern is a fixed list of offsets, one per bullet: shot 1 lands on the crosshair,
// shot 2 a little above it, and so on up and then left and right. Add a little noise and it
// is a path you can learn. Stop firing for a moment and the count goes back to shot 1.

let LOOP = 9.0;
let CX = 80.0;         // the bullseye, and where you start aiming
let CY = 54.0;
let GAP = 0.1;         // seconds between shots
let RESET = 0.3;       // quiet time before the pattern starts over
let HOLD = 0.95;       // how much of the kick a trained hand pulls back

struct Hole { x: f64 = 0, y: f64 = 0, spray: i64 = 0, shot: i64 = 0 }
struct World {
    t: f64 = 0,
    shot: i64 = 0,          // which bullet of the spray is next
    sprays: i64 = 0,
    idle: f64 = 9, cd: f64 = 0,
    ax: f64 = 0, ay: f64 = 0,    // where the player is aiming, relative to the bullseye
    holes: Hole[64] = [Hole {}; 64], count: i64 = 0,
    seed: i64 = 11,
    flash: f64 = 0,
}
var w = World {};

fn rnd() -> f64 {
    w.seed = (w.seed * 1103515245 + 12345) % 2147483648;
    return ((w.seed / 65536) % 32768) / 32768.0;
}

// The pattern itself: rises quickly, flattens out, then swings left and right.
fn kick_x(shot: i64) -> f64 {
    let s = max(0.0, min(shot, 29) - 7.0);
    return -15 * sin(0.42 * s) * (1 - exp(-s / 3.0));
}
fn kick_y(shot: i64) -> f64 {
    return -46 * (1 - exp(-min(shot, 29) / 10.0));
}

// Nobody playing: two sprays, three seconds each.
fn pilot() -> Input {
    let t = w.t;
    return Input { action: (t > 0.6 && t < 3.75) || (t > 4.8 && t < 7.95) };
}

fn step(ctrl: Pad, pull: bool, spread: bool, noise: f64) {
    let firing = ctrl.action || ctrl.jump;
    if firing { w.idle = 0; } else { w.idle += STEP; }
    if w.idle > RESET { w.shot = 0; }

    if playing() {
        // The arrow keys are your hand on the mouse.
        w.ax = clamp(w.ax + ctrl.x * 45 * STEP, -30.0, 30.0);
        w.ay = clamp(w.ay + ctrl.y * 45 * STEP, -30.0, 30.0);
        if !firing && w.idle > 0.5 {
            w.ax = approach(w.ax, 0.0, 40 * STEP);
            w.ay = approach(w.ay, 0.0, 40 * STEP);
        }
    } else {
        // A trained player pulls the other way, a little behind the kick.
        let on = pull && firing;
        w.ax = approach(w.ax, if on { -kick_x(w.shot) * HOLD } else { 0.0 }, 120 * STEP);
        w.ay = approach(w.ay, if on { -kick_y(w.shot) * HOLD } else { 0.0 }, 120 * STEP);
    }

    w.cd -= STEP;
    w.flash -= STEP;
    if firing && w.cd <= 0 {
        if w.shot == 0 { w.sprays += 1; }
        var dx = kick_x(w.shot) + (rnd() - 0.5) * 2 * noise;
        var dy = kick_y(w.shot) + (rnd() - 0.5) * 2 * noise;
        if spread {
            // The comparison: no pattern, only a cone that opens up as you keep firing.
            let reach = 3 + 0.6 * min(w.shot, 29);
            let a = rnd() * 6.2832;
            let r = reach * sqrt(rnd());
            dx = cos(a) * r;
            dy = sin(a) * r - 12;
        }
        if w.count < 64 {
            w.holes[w.count] = Hole { CX + w.ax + dx, CY + w.ay + dy, w.sprays, w.shot };
            w.count += 1;
        }
        w.shot += 1;
        w.cd = GAP;
        w.flash = 0.05;
    }
    w.t += STEP;
}

// A fairground stall. The board sits at the camera's focus distance, where a world unit equals
// a screen unit, so the paint lands at the exact offsets used by the lesson. The stall lies on
// its back and the camera looks straight down at it, which puts the board in full sun.
fn stall() {
    scene3(w.t, 0, PI / 2, 1, "#5a2a9c", "#ff9ac0", 80, 50, 0, 150);
    push3(0, 100, 0, 0, PI / 2);
    // Striped cloth behind everything.
    for i in 22 { shape3(DRUM, -24 + i * 10.0, -24, 50, 10.4, 7, 150, if i % 2 == 0 { "#ff4f6e" } else { "#fff2dc" }); }
    // The board: a wooden frame round cream paper.
    shape3(ROUND, 80, -4.6, 52, 82, 5, 106, "#ffb03c");
    shape3(ROUND, 80, -2.6, 52, 74, 4, 98, "#fff6e4");
    let rings = ["#3cc0f0", "#ffffff", "#ffd23c", "#ff5470"];
    for k in 4 {
        let d = 60 - k * 15.0;
        shape3(DRUM, CX, -0.4 + k * 0.25, 100 - CY, d, d, 0.5, rings[k], 0, 0, PI / 2);
    }
    // Prizes on shelves either side.
    for s in 2 {
        let x = 17 + s * 126.0;
        for k in 3 {
            let z = 12 + k * 27.0;
            shape3(ROUND, x, -8, z - 1.6, 34, 14, 3, "#8a4ad0");
            for n in 2 {
                let px = x - 8 + n * 16;
                let kind = (k * 2 + n + s) % 4;
                let hop = 1.6 * abs(sin(w.t * 5 + k + n * 2)) * (if w.flash > 0 { 1.0 } else { 0.3 });
                push3(px, -6, z + hop, 0.24 * (1 - 2.0 * s), 0, 0, 0.88);
                if kind == 0 { bot3(0, "#4fe0d0"); }
                else if kind == 1 { teddy("#c98a50", "#ffe0b0"); }
                else if kind == 2 { duck(); }
                else { teddy("#ff8fc0", "#fff0f6"); }
                pop3();
            }
        }
    }
    // The awning and its bulbs.
    for i in 15 {
        shape3(DRUM, -4 + i * 12.0, 1, 101, 12.4, 7, 12, if i % 2 == 0 { "#ff4f6e" } else { "#fff2dc" });
        shape3(BALL, 2 + i * 12.0, 4.4, 94, 3, 3, 3, if (i + floor(w.t * 4) as i64) % 2 == 0 { "#fff0a0" } else { "#ffb02e" }, NEON);
    }
}

fn teddy(coat: const u8[:], cream: const u8[:]) {
    shape3(BALL, 0, 0, 5, 9, 7, 9.6, coat);
    shape3(BALL, 0, 1.4, 4.8, 6, 5.4, 6.4, cream);
    shape3(BALL, 0, 0.4, 12.4, 9.4, 7.6, 8.4, coat);
    shape3(BALL, 0, 3.4, 11.2, 4.4, 3, 3.4, cream);
    shape3(BALL, 0, 4.9, 12, 1.5, 1, 1.1, "#3a2030");
    for i in 2 {
        let s = i * 2 - 1.0;
        shape3(BALL, s * 3.8, 0, 16, 3.6, 2.4, 3.6, coat);
        shape3(BALL, s * 2.2, 4, 13.4, 1.1, 0.8, 1.4, "#3a2030");
        shape3(BALL, s * 4.8, 1.4, 6, 3, 3, 4.6, coat, 0, 0, 0, -s * 0.5);
        shape3(BALL, s * 3, 2.4, 1.4, 3.8, 5, 3.4, coat);
    }
}
fn duck() {
    shape3(BALL, 0, 0, 4.6, 11, 9, 8.4, "#ffd62e");
    shape3(BALL, 0, 1.6, 11.4, 8, 7.4, 7.6, "#ffd62e");
    shape3(BALL, 0, 5.4, 10.4, 4.4, 3.4, 1.8, "#ff8a2e");
    for i in 2 {
        let s = i * 2 - 1.0;
        shape3(BALL, s * 1.9, 4.6, 12.8, 1.2, 0.8, 1.6, "#2a1c3a");
        shape3(BALL, s * 5, 0.4, 5, 2.6, 6, 5, "#ffb92e");
    }
}

// Paint on the board. It lands wide and shrinks to its final size.
fn splat(h: Hole, fresh: f64) {
    let d = 3.1 + 3.6 * fresh;
    shape3(DRUM, h.x, 0.9, 100 - h.y, d, d, 1.6, if h.spray % 2 == 1 { "#ff7a1f" } else { "#0fa9c4" }, 0, 0, PI / 2);
}

// The paint blaster, held in the lower right corner.
fn blaster() {
    let kick = clamp(w.cd / GAP, 0.0, 1.0);
    let back = kick * kick;
    push3(110 + w.ax * 0.12, 66 + back * 4, 22 - w.ay * 0.1 + back * 1.4, -PI / 2 - 0.5, 0, 0.0, 0.92);
    push3(0, 0, 0, 0, 0, -0.32 - back * 0.1);
    shape3(ROUND, 0, 0, 0, 20, 7, 8, "#ff4f6e", METAL);
    shape3(ROUND, 1, 0, 3.4, 16, 4.4, 3, "#ffd23c", METAL);
    rod3(9, 0, 0.4, 22, 0, 0.4, 2.4, "#ffffff", METAL);
    shape3(DRUM, 21, 0, 0.4, 7.2, 7.2, 3.4, "#ffd23c", METAL, 0, 0, PI / 2);
    // The paint tank on top wobbles with each shot.
    shape3(BALL, -2, 0, 8.4 + back, 11, 9, 9, if w.sprays % 2 == 1 { "#ff8a2e" } else { "#2ed4e0" }, METAL);
    shape3(DRUM, -2, 0, 4.4, 6, 6, 3, "#5a2a9c");
    shape3(ROUND, -4, 0, -7, 5, 5, 9, "#5a2a9c", 0, 0, 0, 0.3);
    shape3(BALL, -4, 0, -7.6, 7.4, 7.4, 6.6, "#4fe0d0");
    if w.flash > 0 { shape3(BALL, 25, 0, 0.4, 8, 6, 6, "#fff6c8", NEON); }
    pop3();
    pop3();
}

export "recoil-pattern" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let pull = toggle("pull");
    let spread = toggle("spread");
    let noise = number_control("noise", 1.2);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        if playing() && w.t >= LOOP { w = World {}; }
        step(tick(pilot()), pull, spread, noise);
    }

    stall();
    // Every shot, joined to the one before it in the same spray.
    for i in w.count {
        let h = w.holes[i];
        splat(h, if i == w.count - 1 { clamp(w.cd / GAP, 0.0, 1.0) } else { 0.0 });
        if i > 0 && w.holes[i - 1].spray == h.spray {
            let g = w.holes[i - 1];
            rod3(g.x, 0.9, 100 - g.y, h.x, 0.9, 100 - h.y, 0.42, if h.spray % 2 == 1 { "#ff7a1f" } else { "#0fa9c4" });
        }
    }
    blaster();
    pop3();
    finish3();
    for i in w.count {
        let h = w.holes[i];
        // Number a few bullets of the spray being fired, so the order reads.
        if !pull && h.spray == w.sprays && (h.shot == 0 || h.shot == 9 || h.shot == 19 || h.shot == 29) {
            round_rect(h.x + 3.6, h.y - 7.6, 8.4, 6.2, 2, "rgba(60,26,88,0.92)");
            label_number(h.shot + 1, 0, h.x + 7.8, h.y - 6.4, WHITE, 4, 1);
        }
    }

    // The crosshair is where the player is aiming, not where the bullets go.
    let ax = CX + w.ax;
    let ay = CY+w.ay;
    for i in 2 {
        // A dark edge under a bright cross, so it reads on paper and on paint.
        let c = if i == 0 { "#3c1a58" } else if w.flash > 0 { "#ffffff" } else { "#58ff9a" };
        let wide = if i == 0 { 2.4 } else { 1.2 };
        line_w(ax - 7, ay, ax - 2.6, ay, c, wide);
        line_w(ax + 2.6, ay, ax + 7, ay, c, wide);
        line_w(ax, ay - 7, ax, ay - 2.6, c, wide);
        line_w(ax, ay + 2.6, ax, ay + 7, c, wide);
    }

    round_rect(3, 87.6, 50, 9.4, 3, "rgba(60,26,88,0.94)");
    label(if spread { "RANDOM SPREAD" } else if pull { "PULLING BACK" } else { "NO PULL" }, 28, 90.2, if pull && !spread { "#7dffb0" } else { "#ffe9c8" }, 4.4, 1);
    round_rect(126, 3, 31, 9.4, 3, "rgba(60,26,88,0.94)");
    label("SHOT", 129.6, 5.6, "#ffd9a0", 4.4);
    label_number(w.shot, 0, 153.4, 5.4, WHITE, 4.8, 2);
    signal_jump(clock.prev.jump);
}
