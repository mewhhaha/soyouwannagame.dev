namespace final_hit_drama_lesson;
import stage;
import kit;
import std;
import math;

// The last shot. The ball is about to clear the last target peg, and the game makes a moment of it:
// slow time, zoom in on the peg, hold when the ball touches it, then celebrate.
// The trick is knowing a little early. While the ball flies, run a copy of it forward a fraction of
// a second with the same physics. If the copy touches the last target, the win is about to happen.
// Slowing down only at the touch is too late: there is nothing left to watch.

let LOOP = 11.0;
let GSTEP = 1.0 / 120.0;   // the physics always steps by this much game time
let GRAVITY = 130.0;
let SPEED = 70.0;
let PEG = 2.2;
let BALL = 1.8;
let TARGET = 39;           // the last target peg
let COUNT = 51;
let SLOW = 0.22;           // time scale while the moment builds
let ZOOM = 2.3;

var peg_x: f64[51] = [0.0; 51];
var peg_y: f64[51] = [0.0; 51];
var board_ready = false;
var auto_angle = 0.0;

struct Ball { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0 }

// Phases: 0 aiming, 1 ball flying, 2 about to win (slow and zoomed), 3 held on the touch,
// 4 celebrating, 5 the ball was lost.
struct World {
    ball: Ball = Ball {}, before: Ball = Ball {},
    phase: i64 = 0, phase_t: f64 = 0,
    aim: f64 = 0, acc: f64 = 0,
    scale: f64 = 1, zoom: f64 = 1, cx: f64 = 80, cy: f64 = 50,
    lit: f64[51] = [-9.0; 51],
    trail: Ball[10] = [Ball {}; 10], head: i64 = 0,
    path_x: f64[24] = [0.0; 24], path_y: f64[24] = [0.0; 24], path_n: i64 = 0,
    game_t: f64 = 0,
}
var w = World {};

fn build_board() {
    var n = 0;
    for r in 6 {
        let count = if r % 2 == 0 { 9 } else { 8 };
        for k in count {
            peg_x[n] = (if r % 2 == 0 { 14.0 } else { 22.0 }) + 16 * k;
            peg_y[n] = 24.0 + 10 * r;
            n += 1;
        }
    }
    board_ready = true;
}

// One physics step. Returns the number of the peg it touched, or -1.
fn move_ball(b: Ball&) -> i64 {
    b.vy += GRAVITY * GSTEP;
    b.x += b.vx * GSTEP;
    b.y += b.vy * GSTEP;
    if b.x < 3 + BALL { b.x = 3 + BALL; b.vx = abs(b.vx) * 0.8; }
    if b.x > 157 - BALL { b.x = 157 - BALL; b.vx = -abs(b.vx) * 0.8; }
    var touched = -1;
    for i in COUNT {
        let dx = b.x - peg_x[i];
        let dy = b.y - peg_y[i];
        let d2 = dx * dx + dy * dy;
        let reach = PEG + BALL;
        if d2 < reach * reach {
            let d = max(sqrt(d2), 0.001);
            let nx = dx / d;
            let ny = dy / d;
            b.x = peg_x[i] + nx * reach;
            b.y = peg_y[i] + ny * reach;
            let along = b.vx * nx + b.vy * ny;
            if along < 0 {
                b.vx -= 1.62 * along * nx;
                b.vy -= 1.62 * along * ny;
            }
            touched = i;
        }
    }
    return touched;
}

fn launch(angle: f64) -> Ball {
    return Ball { 80 + sin(angle) * 7, 4 + cos(angle) * 7, sin(angle) * SPEED, cos(angle) * SPEED };
}

// Seconds until a shot at this angle touches the target, or -1 if it never does.
fn flight_time(angle: f64) -> f64 {
    var b = launch(angle);
    for s in 600 {
        let hit = move_ball(b);
        if hit == TARGET { return s * GSTEP; }
        if b.y > 106 { return -1.0; }
    }
    return -1.0;
}

// The autopilot picks the angle (of the ones that win) with the longest flight, so the shot bounces.
fn pick_angle() -> f64 {
    var best = 0.0;
    var longest = 0.0;
    for k in 281 {
        let angle = (k - 140) * 0.5 * PI / 180.0;
        let t = flight_time(angle);
        if t > longest && t < 3.2 { longest = t; best = angle; }
    }
    return best;
}

// Run a copy of the ball forward `look` seconds. Does it touch the target? Remember its path.
fn will_win(look: f64) -> bool {
    var b = w.ball;
    let n = (look / GSTEP) as i64;
    w.path_n = 0;
    for s in n {
        let hit = move_ball(b);
        if s % 5 == 0 && w.path_n < 24 {
            w.path_x[w.path_n] = b.x;
            w.path_y[w.path_n] = b.y;
            w.path_n += 1;
        }
        if hit == TARGET { return true; }
        if b.y > 106 { return false; }
    }
    return false;
}

fn game_step(drama: bool, look: f64) {
    w.before = w.ball;
    w.game_t += GSTEP;
    let hit = move_ball(w.ball);
    if hit >= 0 { w.lit[hit] = w.game_t; }
    w.trail[w.head] = w.ball;
    w.head = (w.head + 1) % 10;
    if hit == TARGET {
        w.phase = if drama { 3 } else { 4 };
        w.phase_t = 0;
    } else if w.phase == 1 && drama && look > 0 && will_win(look) {
        // About to win: start the moment now, while there is still something to watch.
        w.phase = 2;
        w.phase_t = 0;
    }
    if w.ball.y > 108 && w.phase != 4 { w.phase = 5; w.phase_t = 0; }
}

fn step(ctrl: Pad, drama: bool, look: f64) {
    w.phase_t += STEP;
    if !playing() { w.aim = auto_angle; }
    if w.phase == 0 {
        w.aim = clamp(w.aim + ctrl.x * 0.7 * STEP, -1.3, 1.3);
        if ctrl.action_pressed || ctrl.jump_pressed || (!playing() && sim_time() > 0.5) {
            w.ball = launch(w.aim);
            w.before = w.ball;
            w.phase = 1;
            w.phase_t = 0;
            w.acc = 0;
        }
    }
    // The time scale and camera ease toward what the phase asks for.
    var scale = 1.0;
    var zoom = 1.0;
    if drama && w.phase == 2 { scale = SLOW; zoom = ZOOM; }
    if drama && w.phase == 3 { scale = 0.03; zoom = ZOOM; }
    if drama && w.phase == 4 && w.phase_t < 0.5 { scale = 0.35; zoom = 1.3; }
    let k = 1 - exp(-7 * STEP);
    w.scale += (scale - w.scale) * k;
    w.zoom += (zoom - w.zoom) * (1 - exp(-4 * STEP));
    w.cx += ((if zoom > 1.0 { peg_x[TARGET] } else { 80.0 }) - w.cx) * (1 - exp(-4 * STEP));
    w.cy += ((if zoom > 1.0 { peg_y[TARGET] } else { 50.0 }) - w.cy) * (1 - exp(-4 * STEP));

    if w.phase == 3 && w.phase_t > 0.6 { w.phase = 4; w.phase_t = 0; }
    if w.phase == 4 && w.phase_t > 3.2 && playing() { w = World { aim: w.aim }; }
    if w.phase == 5 && w.phase_t > 0.8 && playing() { w = World { aim: w.aim }; }
    if w.phase >= 1 && w.phase <= 4 && w.ball.y <= 108 {
        w.acc += w.scale;
        while w.acc >= 1 {
            w.acc -= 1;
            game_step(drama, look);
        }
    }
}

fn hash(i: f64) -> f64 {
    let v = sin(i * 12.9898) * 43758.5453;
    return v - floor(v);
}

fn draw_world(drama: bool) {
    let t = w.game_t;
    rect(0, 0, 160, 100, "#0b1220");
    rect(0, 0, 3, 100, "#1c2a48");
    rect(157, 0, 3, 100, "#1c2a48");
    // Cannon.
    save();
    translate(80, 4);
    rotate(-w.aim);
    rect(-2.5, 0, 5, 8, "#8d93b8");
    restore();
    ell(80, 3, 5, 4, "#6d7299");

    for i in COUNT {
        let x = peg_x[i];
        let y = peg_y[i];
        let since = t - w.lit[i];
        if i == TARGET {
            let pulse = 0.5 + 0.5 * sin(sim_time() * 6);
            let near = if w.phase == 2 || w.phase == 3 { 1.0 } else { 0.0 };
            opacity(0.18 + 0.12 * pulse);
            ell(x, y, PEG + 1.6 + 1.2 * pulse, PEG + 1.6 + 1.2 * pulse, SUN);
            opacity(0.5 * near * (1 - pulse));
            ring(x, y, PEG + 3 + 3 * pulse, SUN);
            opacity(1);
            if w.phase < 4 {
                ell(x, y, PEG, PEG, SUN);
                ell(x - 0.6, y - 0.6, PEG * 0.45, PEG * 0.45, WHITE);
            } else {
                ell(x, y, PEG, PEG, "#3a3350");
            }
        } else {
            let base = if (i * 7) % 5 == 0 { "#3d4a6e" } else { "#4a5bd6" };
            ell(x, y, PEG, PEG, if since < 0.25 { WHITE } else { base });
            if since >= 0.25 { ell(x - 0.6, y - 0.6, PEG * 0.4, PEG * 0.4, "#8d9bff"); }
        }
    }

    // The path the copy took when it found the win, shown while the moment builds.
    if w.phase == 2 || w.phase == 3 {
        for k in w.path_n {
            opacity(0.5);
            ell(w.path_x[k], w.path_y[k], 0.7, 0.7, WHITE);
        }
        opacity(1);
    }

    if w.phase >= 1 && w.ball.y < 108 {
        for k in 10 {
            let b = w.trail[(w.head + k) % 10];
            opacity(0.05 * k);
            ell(b.x, b.y, BALL * (0.4 + 0.06 * k), BALL * (0.4 + 0.06 * k), "#9fd8ff");
        }
        opacity(1);
        let bx = w.before.x + (w.ball.x - w.before.x) * w.acc;
        let by = w.before.y + (w.ball.y - w.before.y) * w.acc;
        ell(bx, by, BALL, BALL, "#e8f6ff");
        ell(bx - 0.5, by - 0.5, BALL * 0.45, BALL * 0.45, WHITE);
    } else if w.phase == 0 {
        let b = launch(w.aim);
        ell(b.x, b.y, BALL, BALL, "#e8f6ff");
    }

    // Celebration around the peg.
    if w.phase == 4 {
        let tau = w.phase_t;
        let fade = clamp(1 - (tau - 2.4) / 0.8, 0.0, 1.0);
        let px = peg_x[TARGET];
        let py = peg_y[TARGET];
        for i in 12 {
            let a = i * PI / 6 + tau * 0.6;
            opacity(0.45 * fade);
            line(px, py, px + cos(a) * 90, py + sin(a) * 90, "#ffe9a0");
        }
        opacity(clamp(1 - tau / 0.9, 0.0, 1.0));
        ring(px, py, 3 + 60 * tau, WHITE);
        opacity(1);
        for i in 40 {
            let a = hash(i) * 2 * PI;
            let v = 14 + 36 * hash(i + 99.0);
            let x = px + cos(a) * v * tau;
            let y = py + sin(a) * v * tau + 28 * tau * tau;
            opacity(fade);
            rect(x - 0.8, y - 0.8, 1.6, 1.6, PILE[i % 5]);
        }
        opacity(1);
    }
}

let PILE = ["#ff6b8b", "#4cc9f0", "#ffd166", "#b388ff", "#3ed598"];

export "final-hit-drama" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let drama = toggle("drama");
    let look = number_control("look", 0.45);
    if !board_ready { build_board(); auto_angle = pick_angle(); }
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(Input { x: 0, y: 0, jump: false, action: false }), drama, look);
    }

    // The camera: everything in the world is drawn through it.
    let z = w.zoom;
    let hx = clamp(w.cx, 80 / z, 160 - 80 / z);
    let hy = clamp(w.cy, 50 / z, 100 - 50 / z);
    save();
    translate(80, 50);
    scale(z, z);
    translate(-hx, -hy);
    draw_world(drama);
    restore();

    // Cinema bars while the moment builds.
    let bars = 7 * clamp((z - 1) / (ZOOM - 1), 0.0, 1.0);
    rect(0, 0, 160, bars, "#000000");
    rect(0, 100 - bars, 160, bars, "#000000");
    if w.phase == 4 && w.phase_t < 0.3 {
        opacity(0.6 - w.phase_t * 2.0);
        rect(0, 0, 160, 100, WHITE);
        opacity(1);
    }
    if w.phase == 4 && w.phase_t > 0.3 {
        let pop = 1 + 0.4 * exp(-(w.phase_t - 0.3) * 6);
        label("last target cleared", 80, 8, SUN, 6.0 * pop, 1.0);
    }
    label("time x", 4, 92, "#8d93b8", 4.0);
    label_number(w.scale, 2, 26, 92, if w.scale < 0.9 { SUN } else { WHITE }, 4.0);
}
