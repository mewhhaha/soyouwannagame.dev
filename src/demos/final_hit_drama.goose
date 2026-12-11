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

let FEVER_COLS = ["#ff3b6b", "#ff9624", "#ffe44d", "#3de896", "#38c8ff", "#b56bff"];
let PILE = ["#ff5c8a", "#4cc9f0", "#ffd166", "#b388ff", "#3ed598"];

// Glossy 3D-shaded Peggle peg (sapphire blue or blazing final orange).
fn draw_peg(x: f64, y: f64, is_target: bool, lit_age: f64, ever_hit: bool, pulse: f64, near: f64, cleared: bool) {
    if is_target {
        if !cleared {
            // Dramatic blazing orange peg with glowing golden aura rays & pulsing slow-mo rings!
            additive(true);
            radial_glow(x, y, PEG * 3.6 + 2.5 * pulse + 3.0 * near, "#ff881499", "#ff881400");
            if near > 0.5 {
                // Spinning golden Extreme Fever buildup aura rays around the final orange peg!
                let spin = sim_time() * 2.2;
                for r in 8 {
                    let a = spin + (r as f64) * PI / 4.0;
                    opacity(0.45 + 0.35 * pulse);
                    tri(x, y, x + cos(a - 0.08) * 14.0, y + sin(a - 0.08) * 14.0,
                        x + cos(a + 0.08) * 14.0, y + sin(a + 0.08) * 14.0, "#ffe46e");
                }
                opacity(0.85 * (1.0 - pulse * 0.5));
                ring_w(x, y, PEG + 2.5 + 4.0 * pulse, "#ffd447", 0.75);
                ring_w(x, y, PEG + 5.5 + 5.5 * (1.0 - pulse), "#ff7b24", 0.5);
            }
            additive(false);
            opacity(1);
            // Dark bronze rim + fiery tangerine body + golden center + crisp specular shine!
            ell(x, y, PEG + 0.32, PEG + 0.32, "#6e1900");
            ell(x, y, PEG, PEG, "#ff5c00");
            ell(x - 0.25, y - 0.25, PEG * 0.76, PEG * 0.76, "#ff9e24");
            ell(x - 0.45, y - 0.45, PEG * 0.44, PEG * 0.44, "#ffe985");
            ell(x - 0.72, y - 0.72, PEG * 0.26, PEG * 0.22, "#ffffff");
        } else {
            // Cleared glowing ember ghost ring.
            opacity(0.45);
            ell(x, y, PEG, PEG, "#4a2a42");
            ring_w(x, y, PEG, "#ffba52", 0.45);
            opacity(1);
        }
        return;
    }

    // Sapphire blue Peggle pegs!
    let fresh_hit = lit_age >= 0.0 && lit_age < 0.35;
    if ever_hit {
        additive(true);
        radial_glow(x, y, if fresh_hit { PEG * 3.4 } else { PEG * 2.3 },
                    if fresh_hit { "#9cf4ffbb" } else { "#4aa8ff66" }, "#00000000");
        additive(false);
    }
    if fresh_hit {
        let u = lit_age / 0.35;
        opacity(1.0 - u);
        ring_w(x, y, PEG + 4.5 * u, "#b8f6ff", 0.75);
        opacity(1);
    }

    // Glossy 3D sphere shading: dark sapphire rim, vibrant cobalt core, bright bottom bounce, white shine.
    let rim_col = if ever_hit { "#1a5c9e" } else { "#121f54" };
    let body_col = if fresh_hit { "#aef6ff" } else if ever_hit { "#38b8ff" } else if (x as i64) % 3 == 0 { "#2557d6" } else { "#346eff" };
    let mid_col = if fresh_hit { "#ffffff" } else if ever_hit { "#8ae8ff" } else { "#5e98ff" };

    ell(x, y + 0.4, PEG * 0.96, PEG * 0.88, "#070b2166");
    ell(x, y, PEG + 0.28, PEG + 0.28, rim_col);
    ell(x, y, PEG, PEG, body_col);
    ell(x - 0.22, y - 0.22, PEG * 0.72, PEG * 0.72, mid_col);
    // Crisp bright glossy specular highlight dot!
    ell(x - 0.68, y - 0.68, PEG * 0.32, PEG * 0.24, "#ffffff");
}

// Ornate Peggle gilded brass & silver turret cannon at (80, 4).
fn draw_cannon(aim: f64, aiming: bool) {
    // Dotted Peggle trajectory sightline while aiming.
    if aiming {
        var b = launch(aim);
        for s in 14 {
            let t = (s as f64) * 0.032;
            let px = b.x + b.vx * t;
            let py = b.y + b.vy * t + 0.5 * GRAVITY * t * t;
            opacity(0.65 * (1.0 - (s as f64) / 14.0));
            ell(px, py, 0.65, 0.65, "#fff4b8");
        }
        opacity(1);
    }

    save();
    translate(80, 4);
    rotate(-aim);
    // Barrel shadow + metallic barrel + gilded brass nozzle collar!
    round_rect(-2.7, 0.0, 5.4, 8.2, 1.0, "#243054");
    grad_rect(-2.2, 0.5, 4.4, 7.2, "#788cb8", "#d6e4ff", true);
    rect(-2.9, 6.2, 5.8, 1.9, "#d99d30");
    rect(-2.4, 6.4, 2.2, 1.5, "#ffe58f");
    restore();

    // Ornate circular turret mount dome.
    ell(80, 3.0, 6.2, 5.0, "#5e3e1c");
    ell(80, 2.8, 5.4, 4.2, "#d99d30");
    ell(78.8, 1.8, 3.0, 2.1, "#ffe694");
    ell(80, 3.2, 2.4, 1.9, "#2d4c8a");
    ell(79.4, 2.7, 0.9, 0.7, "#9ce2ff");
}

// Glossy chrome-silver Peggle pinball with sparkling additive comet trail.
fn draw_pinball(bx: f64, by: f64, draw_trail: bool) {
    if draw_trail {
        additive(true);
        for k in 10 {
            let b = w.trail[(w.head + k) % 10];
            let frac = (k as f64) / 10.0;
            opacity(0.35 * frac * frac);
            radial_glow(b.x, b.y, BALL * (1.2 + 1.2 * frac), "#7de8ff", "#00000000");
            opacity(0.65 * frac);
            ell(b.x, b.y, BALL * (0.28 + 0.48 * frac), BALL * (0.28 + 0.48 * frac),
                if k % 2 == 0 { "#ffffff" } else { "#99eeff" });
        }
        additive(false);
        opacity(1);
    }
    // Silver chrome pinball shading.
    ell(bx, by, BALL + 0.28, BALL + 0.28, "#293954");
    ell(bx, by, BALL, BALL, "#9db8db");
    ell(bx - 0.25, by - 0.25, BALL * 0.74, BALL * 0.74, "#e6f4ff");
    ell(bx - 0.58, by - 0.58, BALL * 0.34, BALL * 0.28, "#ffffff");
}

fn draw_world(drama: bool) {
    let t = w.game_t;
    // Whimsical Peggle twilight carnival painted backdrop!
    draw_image("bg/peggle-board.webp", 0, 0, 160, 100);
    // Subtle dark carnival playfield vignette so glowing pegs & pinball gleam with crisp clarity.
    opacity(0.28);
    rect(3, 0, 154, 100, "#0b1129");
    opacity(1);

    // Decorative gilded mahogany & brass carnival side bumper rails.
    grad_rect(0, 0, 3.0, 100, "#4a2436", "#8c4a46", true);
    grad_rect(157, 0, 3.0, 100, "#8c4a46", "#4a2436", true);
    line_w(2.8, 0, 2.8, 100, "#f5cf78", 0.55);
    line_w(157.2, 0, 157.2, 100, "#f5cf78", 0.55);
    for b in 9 {
        let by = 8.0 + (b as f64) * 10.5;
        let tw = 0.5 + 0.5 * sin(sim_time() * 4.0 + (b as f64) * 1.1);
        opacity(0.55 + 0.45 * tw);
        ell(1.4, by, 0.75, 0.75, "#ffe994");
        ell(158.6, by, 0.75, 0.75, "#ffe994");
    }
    opacity(1);

    // EXTREME FEVER spinning rainbow celebration rays radiating behind the pegs in phase 4!
    if w.phase == 4 {
        let tau = w.phase_t;
        let fade = clamp(1.0 - (tau - 2.4) / 0.8, 0.0, 1.0);
        let px = peg_x[TARGET];
        let py = peg_y[TARGET];
        additive(true);
        radial_glow(px, py, 55.0 * fade, "#ffe57588", "#00000000");
        for i in 12 {
            let a = (i as f64) * PI / 6.0 + tau * 0.75;
            let half_a = 0.12;
            opacity(0.36 * fade);
            tri(px, py, px + cos(a - half_a) * 115.0, py + sin(a - half_a) * 115.0,
                px + cos(a + half_a) * 115.0, py + sin(a + half_a) * 115.0, FEVER_COLS[i % 6]);
        }
        additive(false);
        opacity(1);
    }

    draw_cannon(w.aim, w.phase == 0);

    // Draw all 51 glossy 3D pegs!
    let pulse = 0.5 + 0.5 * sin(sim_time() * 6.5);
    let near = if w.phase == 2 || w.phase == 3 { 1.0 } else { 0.0 };
    for i in COUNT {
        let x = peg_x[i];
        let y = peg_y[i];
        let ever_hit = w.lit[i] > -1.0;
        let since = if ever_hit { t - w.lit[i] } else { 99.0 };
        draw_peg(x, y, i == TARGET, since, ever_hit, pulse, near, w.phase >= 4);
    }

    // The look-ahead predicted winning path rendered as glowing golden stardust pearls!
    if w.phase == 2 || w.phase == 3 {
        additive(true);
        for k in w.path_n {
            let alpha = 0.35 + 0.45 * (1.0 - (k as f64) / max(w.path_n as f64, 1.0));
            opacity(alpha);
            ell(w.path_x[k], w.path_y[k], 0.95, 0.95, "#ffe47a");
            ell(w.path_x[k], w.path_y[k], 0.45, 0.45, "#ffffff");
        }
        additive(false);
        opacity(1);
    }

    // Silver pinball & sparkling comet trail!
    if w.phase >= 1 && w.ball.y < 108 {
        let bx = w.before.x + (w.ball.x - w.before.x) * w.acc;
        let by = w.before.y + (w.ball.y - w.before.y) * w.acc;
        draw_pinball(bx, by, true);
    } else if w.phase == 0 {
        let b = launch(w.aim);
        draw_pinball(b.x, b.y, false);
    }

    // Extreme Fever foreground shockwave rings & glittering carnival confetti!
    if w.phase == 4 {
        let tau = w.phase_t;
        let fade = clamp(1 - (tau - 2.4) / 0.8, 0.0, 1.0);
        let px = peg_x[TARGET];
        let py = peg_y[TARGET];
        additive(true);
        let rf = clamp(1.0 - tau / 0.95, 0.0, 1.0);
        opacity(rf * 0.9);
        ring_w(px, py, 3.0 + 62.0 * tau, "#ffffff", 1.3);
        opacity(rf * 0.75);
        ring_w(px, py, 1.5 + 48.0 * tau, "#ffd447", 1.0);
        opacity(rf * 0.6);
        ring_w(px, py, 1.0 + 36.0 * tau, "#ff5cb8", 0.9);
        additive(false);
        opacity(1);

        for i in 48 {
            let fi = i as f64;
            let a = hash(fi) * 2.0 * PI;
            let v = 14.0 + 40.0 * hash(fi + 99.0);
            let x = px + cos(a) * v * tau;
            let y = py + sin(a) * v * tau + 26.0 * tau * tau;
            let sz = 0.8 + 0.9 * hash(fi + 27.0);
            opacity(fade);
            if i % 3 == 0 {
                // Sparkling diamond star!
                quad(x, y - sz * 1.4, x + sz, y, x, y + sz * 1.4, x - sz, y, "#fff6b0");
            } else {
                round_rect(x - sz, y - sz * 0.65, sz * 2.0, sz * 1.3, 0.3, FEVER_COLS[i % 6]);
            }
        }
        opacity(1);
    }
}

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

    // Dramatic warm golden slow-mo border glow during zoom-in anticipation (phases 2 & 3)!
    let zoom_u = clamp((z - 1.0) / (ZOOM - 1.0), 0.0, 1.0);
    if zoom_u > 0.05 && (w.phase == 2 || w.phase == 3) {
        let rp = 0.5 + 0.5 * sin(sim_time() * 14.0);
        additive(true);
        opacity(0.28 * zoom_u);
        grad_rect(0, 0, 160, 18, "#ff9924", "#ff992400");
        grad_rect(0, 82, 160, 18, "#ff992400", "#ff9924");
        additive(false);
        opacity(0.65 * zoom_u);
        ring_w(80, 50, 36.0 + 4.0 * rp, "#ffe17d", 0.75);
        opacity(1);
    }

    // Cinema bars while the moment builds.
    let bars = 7.5 * zoom_u;
    rect(0, 0, 160, bars, "#070512");
    rect(0, 100 - bars, 160, bars, "#070512");
    if bars > 1.0 {
        line_w(0, bars, 160, bars, "#ffd44766", 0.5);
        line_w(0, 100 - bars, 160, 100 - bars, "#ffd44766", 0.5);
    }

    // Blazing white impact flash right when the ball clears the final orange peg!
    if w.phase == 4 && w.phase_t < 0.3 {
        opacity(0.65 - w.phase_t * 2.1);
        rect(0, 0, 160, 100, "#fffdf0");
        opacity(1);
    }
    // Joyous Extreme Fever victory banner!
    if w.phase == 4 && w.phase_t > 0.25 {
        let pop = 1.0 + 0.35 * exp(-(w.phase_t - 0.25) * 6.5);
        opacity(0.72);
        round_rect(34, 5.5, 92, 11.5, 3.0, "#1c0e36");
        opacity(1);
        box(34, 5.5, 92, 11.5, "#ffd447aa");
        label("last target cleared", 80, 8.2, "#ffe675", 5.6 * pop, 1.0);
    }

    // Sleek translucent slow-motion telemetry badge at bottom-left.
    opacity(0.74);
    round_rect(3.5, 89.5, 42.0, 8.5, 2.0, "#0d1129");
    opacity(1);
    box(3.5, 89.5, 42.0, 8.5, if w.scale < 0.9 { "#ffd44788" } else { "#ffffff33" });
    label("time x", 6.0, 91.6, "#9fb0e0", 4.0);
    label_number(w.scale, 2, 27.5, 91.6, if w.scale < 0.9 { SUN } else { WHITE }, 4.0);
}
