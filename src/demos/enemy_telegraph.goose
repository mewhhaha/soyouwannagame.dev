namespace enemy_telegraph_lesson;
import stage;
import kit;
import sideview;
import std;
import math;

let LOOP = 24.0;
let ACTIVE = 0.12;    // the moment the blow can land
let RECOVERY = 0.6;   // afterwards the opponent is open
let GAP = 0.7;        // quiet between attacks
let REACT = 0.2;      // how long the autopilot takes to notice a tell

// Three attacks, each with its own tell, and each beaten by a different move.
let LEFT = 0;   // left hook: beaten by stepping right
let RIGHT = 1;  // right hook: beaten by stepping left
let SLAM = 2;   // overhead slam: beaten by jumping
let ORDER = [0, 1, 2, 1, 0, 0, 2, 1, 2, 0, 1, 2];

let IDLE = 0;
let WINDUP = 1;
let STRIKE = 2;
let OPEN = 3;

struct World {
    windup: f64 = -1, tell: bool = true,
    phase: i64 = 0, t: f64 = 0, n: i64 = 0, kind: i64 = 0, judged: bool = false,
    lane: f64 = 0, want: f64 = 0, air: f64 = 0,
    hits: i64 = 0, dodges: i64 = 0, counters: i64 = 0, hurt: f64 = -9, struck: f64 = -9,
    countered: bool = false, flinch: f64 = -9,
}
var w = World {};

fn phase_length() -> f64 {
    if w.phase == IDLE { return GAP; }
    if w.phase == WINDUP { return w.windup; }
    if w.phase == STRIKE { return ACTIVE; }
    return RECOVERY;
}

// What the autopilot presses. With the tell it reads the attack; without, it can only guess.
fn replay(world: World) -> Input {
    var out = Input {};
    if (world.phase == WINDUP && world.t >= REACT) || (world.phase == STRIKE && world.windup > REACT) {
        let read = if world.tell { world.kind } else { (world.n * 7 + 1) % 3 };
        if read == LEFT { out.x = 1; }
        if read == RIGHT { out.x = -1; }
        if read == SLAM { out.jump = true; }
    }
    // The opponent is open: one counter punch.
    if world.phase == OPEN && world.t > 0.15 && world.t < 0.2 { out.action = true; }
    return out;
}

fn step(ctrl: Pad) {
    // The player: slide to a lane, jump, or punch.
    w.want = ctrl.x;
    w.lane = approach(w.lane, w.want, 10 * STEP);
    if ctrl.jump_pressed && w.air <= 0 { w.air = 0.55; }
    if w.air > 0 { w.air -= STEP; }
    if ctrl.action_pressed && w.phase == OPEN && !w.countered {
        w.countered = true;
        w.counters += 1;
        w.flinch = sim_time();
    }

    // The opponent: wait, wind up, strike, recover. Every phase has a fixed length.
    w.t += STEP;
    if w.phase == STRIKE && !w.judged && w.t >= ACTIVE / 2 {
        w.judged = true;
        let high = w.air > 0.12 && w.air < 0.45;
        var hit = false;
        if w.kind == LEFT { hit = w.lane < 0.4; }
        if w.kind == RIGHT { hit = w.lane > -0.4; }
        if w.kind == SLAM { hit = !high; }
        w.struck = sim_time();
        if hit { w.hits += 1; w.hurt = sim_time(); } else { w.dodges += 1; }
    }
    if w.t >= phase_length() {
        w.t = 0;
        w.phase = (w.phase + 1) % 4;
        if w.phase == WINDUP {
            w.kind = ORDER[w.n % 12];
            w.judged = false;
            w.countered = false;
        }
        if w.phase == IDLE { w.n += 1; }
    }
}

// Where each glove is: 0 to 1 along its wind-up, strike and return, for one attack.
struct Fists { lx: f64, ly: f64, rx: f64, ry: f64, lglow: f64, rglow: f64, lscale: f64, rscale: f64 }

fn pose() -> Fists {
    var f = Fists { 57.0, 44.0, 103.0, 44.0, 0.0, 0.0, 1.0, 1.0 };
    let p = if w.phase == WINDUP { clamp(w.t / w.windup, 0.0, 1.0) } else { 0.0 };
    let e = ease_in_out(p);
    let strike = if w.phase == STRIKE { clamp(w.t / ACTIVE, 0.0, 1.0) } else if w.phase == OPEN { 1.0 } else { 0.0 };
    let back = if w.phase == OPEN { ease_in_out(clamp(w.t / RECOVERY, 0.0, 1.0)) } else { 0.0 };
    let draw = if w.phase == WINDUP { e } else if w.phase == STRIKE { 1.0 - strike } else { 0.0 };
    let out = if w.phase == STRIKE { strike } else if w.phase == OPEN { 1.0 - back } else { 0.0 };
    let shown = if w.tell { draw } else { 0.0 };
    if w.phase != IDLE {
        if w.kind == LEFT {
            f.lx = mix_value(mix_value(57.0, 18.0, shown), 66.0, out);
            f.ly = mix_value(mix_value(44.0, 29.0, shown), 74.0, out);
            f.lglow = shown;
            f.lscale = 1.0 + 0.65 * out;
        } else if w.kind == RIGHT {
            f.rx = mix_value(mix_value(103.0, 142.0, shown), 94.0, out);
            f.ry = mix_value(mix_value(44.0, 29.0, shown), 74.0, out);
            f.rglow = shown;
            f.rscale = 1.0 + 0.65 * out;
        } else {
            f.lx = mix_value(mix_value(57.0, 56.0, shown), 58.0, out);
            f.rx = mix_value(mix_value(103.0, 104.0, shown), 102.0, out);
            f.ly = mix_value(mix_value(44.0, 10.0, shown), 73.0, out);
            f.ry = f.ly;
            f.lglow = shown;
            f.rglow = shown;
            f.lscale = 1.0 + 0.55 * out;
            f.rscale = 1.0 + 0.55 * out;
        }
    }
    return f;
}

// ---- The ring. The opponent stands at the back and faces us, and we stand in front with our
// back to the camera. The gloves use the stage positions from pose(). ----

let MAT = 24.0;          // height of the canvas

// Each attack has one colour, on the glove, in the air around it and on the timeline.
fn attack_color(kind: i64) -> const u8[:] {
    return ["#3fa8ff", "#ff9a2e", "#ff3f5e"][kind];
}

fn arena(t: f64) {
    side3(t, 0.3, "#3a1f7c", "#8a4ad0");
    // The crowd, in rows that climb. They jump when a punch lands.
    let cheer = max(0.0, 1 - (t - w.flinch) / 0.8) * (if w.flinch > -5 { 1.0 } else { 0.0 });
    for row in 3 {
        shape3(BLOCK, 80, -76 - row * 12, 40 + row * 12, 220, 12, 14, "#5a3ab0");
        for s in 17 {
            let x = -14 + s * 11.8 + (row % 2) * 6;
            let hop = (0.7 + 3 * cheer) * abs(sin(t * (4 + 5 * cheer) + s * 1.7 + row));
            let c = ["#ff7fb0", "#5fd8f0", "#ffd23c", "#8ff07a", "#ff9a5c"][(s * 3 + row) % 5];
            let z = 51 + row * 12 + hop;
            shape3(ROCK, x, -72 - row * 12, z, 9, 8, 10, c);
            shape3(ROCK, x - 1.9, -68 - row * 12, z + 1.6, 2, 1.4, 2.6, "#ffffff");
            shape3(ROCK, x + 1.9, -68 - row * 12, z + 1.6, 2, 1.4, 2.6, "#ffffff");
            shape3(GEM, x - 1.9, -67.2 - row * 12, z + 1.5, 1.1, 0.9, 1.6, "#2a1448");
            shape3(GEM, x + 1.9, -67.2 - row * 12, z + 1.5, 1.1, 0.9, 1.6, "#2a1448");
        }
    }
    // Lamps over the ring.
    for i in 4 {
        shape3(CONE, 26 + i * 36.0, -40, 112, 13, 13, 9, "#ffd23c", METAL);
        shape3(DRUM, 26 + i * 36.0, -40, 107.4, 9, 9, 1, "#fff6d0", NEON);
    }
    // Canvas, with three lanes to stand in.
    shape3(ROUND, 80, -6, MAT - 5, 172, 96, 10, "#4fc0f0");
    shape3(BLOCK, 80, -6, MAT + 0.1, 160, 84, 0.4, "#8fe0ff");
    shape3(DRUM, 80, -14, MAT + 0.3, 74, 42, 0.4, "#ffffff");
    shape3(DRUM, 80, -14, MAT + 0.5, 66, 36, 0.4, "#7fd4fa");
    for k in 3 {
        let here = abs(w.lane - (k - 1.0)) < 0.5;
        shape3(DRUM, 50 + k * 30.0, 22, MAT + 0.4, 22, 11, 0.5, if here { "#ffe27a" } else { "#6cc8f0" });
    }
    // Posts and ropes.
    for s in 2 {
        let x = 4 + s * 152.0;
        shape3(ROUND, x, -46, MAT + 14, 7, 7, 34, if s == 0 { "#ff4a6e" } else { "#4a7cff" });
        shape3(BALL, x, -46, MAT + 32, 7, 7, 7, "#ffd23c", METAL);
        for k in 3 { rod3(x, -46, MAT + 9 + k * 9, x + (s * 2 - 1.0) * 8, 60, MAT + 9 + k * 9, 0.9, ["#ff4a6e", "#ffffff", "#4a7cff"][k]); }
    }
    for k in 3 { rod3(4, -46, MAT + 9 + k * 9, 156, -46, MAT + 9 + k * 9, 0.9, ["#ff4a6e", "#ffffff", "#4a7cff"][k]); }
}

fn glove(x: f64, y: f64, z: f64, size: f64, lit: f64, kind: i64) {
    let blink = lit > 0.3 && (sim_time() * 14) % 1 < 0.5;
    let c = if lit > 0.05 { attack_color(kind) } else { "#ff4a4a" };
    push3(x, y, z, 0, 0, 0, size);
    shape3(BALL, 0, 0, 0, 15, 14, 14, if blink { "#ffffff" } else { c }, if blink { NEON } else { 0.0 });
    shape3(BALL, if x < 80 { 5.6 } else { -5.6 }, 2, 2, 6.4, 7, 8, c);
    shape3(DRUM, 0, -5, 0, 11, 11, 4, "#ffffff", 0, 0, PI / 2);
    pop3();
    if lit > 0.05 {
        // A ring of sparks closes in as the punch gets near.
        for k in 12 {
            let a = k * PI / 6 + sim_time() * 4;
            let r = 11 + 13 * (1 - lit);
            shape3(GEM, x + r * cos(a), y + 2, z + r * sin(a), 2.4, 2.4, 4.4, c, NEON, 0, 0, PI / 2 - a);
        }
    }
}

// A big, round bear. Its face tells you how the fight is going.
fn bear(f: Fists, bx: f64, lean: f64, t: f64) {
    let coat = "#a86cf0";
    let cream = "#ffe6d0";
    let open = w.phase == OPEN;
    let hit = t - w.flinch < 0.35 && w.flinch > -5;
    let puff = 1 + 0.025 * sin(t * 5);
    push3(bx, -18, MAT, 0, 0, lean);
    for k in 2 {
        let s = k * 2 - 1.0;
        shape3(BALL, s * 9, 1, 5, 13, 14, 14, coat);
        shape3(BALL, s * 9.6, 5, 1.8, 12, 13, 6, "#ffffff");
    }
    shape3(BALL, 0, 0, 20, 37 * puff, 28, 33, coat);
    shape3(BALL, 0, 6, 21, 25 * puff, 19, 23, cream);
    // Shorts with a gold belt.
    shape3(DRUM, 0, 0.6, 9.4, 33, 26, 8, "#ffd23c");
    shape3(DRUM, 0, 0.8, 13.6, 34.5, 27.4, 2.6, "#ff4a6e");
    shape3(ROUND, 0, 14, 13.6, 9, 2, 5.6, "#ffe88a", METAL);
    push3(if open { 2.4 * sin(t * 9) } else { 0.0 }, 3, 44 + (if hit { 2.0 } else { 0.0 }), 0, if hit { 0.4 } else { 0.0 }, if open { 0.14 * sin(t * 9) } else { 0.0 });
    shape3(BALL, 0, 0, 0, 28, 24, 24, coat);
    for k in 2 {
        let s = k * 2 - 1.0;
        shape3(BALL, s * 10.6, -1, 10.4, 9.6, 6, 9.6, coat);
        shape3(BALL, s * 10.4, 1.4, 10.2, 5.6, 4, 5.6, "#ff9fc8");
        // Eyes: wide while it is dazed, narrow while it means it.
        let tall = if open { 6.8 } else { 4.6 };
        shape3(BALL, s * 5, 9.6, 2.4, 5.4, 4, tall, "#ffffff");
        shape3(BALL, s * (if open { 5 + sin(t * 12) } else { 4.4 }), 11.4, 2.2, 2.2, 1.6, if open { 2.2 } else { 3.2 }, "#2a1448");
        shape3(ROUND, s * 5, 11, if open { 7.6 } else { 5.6 }, 6.4, 2, 1.7, "#5a2a9c", 0, 0, 0, if open { s * -0.2 } else { s * -0.45 });
    }
    shape3(BALL, 0, 10, -3.6, 13, 9, 8.6, cream);
    shape3(BALL, 0, 14.2, -1.6, 4.4, 2.6, 3, "#3a1c5c");
    if open || hit { shape3(BALL, 0, 13.2, -5.6, 4.6, 2.4, 3.6, "#8a2450"); } else { shape3(ROUND, 0, 13.6, -5.6, 5, 1.4, 1, "#8a2450"); }
    pop3();
    pop3();
    if open {
        for k in 5 {
            let a = t * 5 + k * 1.257;
            shape3(GEM, bx + 15 * cos(a), -14 + 9 * sin(a), MAT + 62, 4, 4, 4.6, "#ffe04a", NEON, t * 6);
        }
    }
}

// Us, from behind: a small fox in green gloves.
fn fox(x: f64, lift: f64, hurt: bool, punch: f64) {
    let coat = if hurt { "#ffffff" } else { "#ff8a3c" };
    let glow = if hurt && (sim_time() * 20) % 1 < 0.5 { NEON } else { 0.0 };
    let t = sim_time();
    let bounce = if lift > 0 { 0.0 } else { 0.7 * abs(sin(t * 6)) };
    push3(x, 24, MAT + 0.6 + lift + bounce, 0, 0, -w.lane * 0.08, 1.12);
    for k in 2 {
        let s = k * 2 - 1.0;
        shape3(ROUND, s * 2.8, 0, 1, 4, 5.4, 2.4, "#ffffff");
        rod3(s * 2.4, 0, 5, s * 2.8, 0, 1.6, 1.3, "#3a2456");
    }
    shape3(BALL, 0, 0, 7.6, 10, 8, 9.4, coat, glow);
    shape3(DRUM, 0, 0, 4.8, 9.6, 8, 3.2, "#35d68a");
    // Tail, sweeping.
    for k in 4 { shape3(BALL, sin(t * 5) * k * 0.9, 4 + k * 1.3, 5 + k * 1.8, 4.6 - abs(k - 1.6) * 0.7, 4.6 - abs(k - 1.6) * 0.7, 4.6 - abs(k - 1.6) * 0.7, if k == 3 { "#ffffff" } else { coat }, glow); }
    shape3(BALL, 0, -0.6, 15.6, 11, 9.6, 9.6, coat, glow);
    for k in 2 {
        let s = k * 2 - 1.0;
        shape3(CONE, s * 3.6, -0.4, 21, 4.4, 3.2, 6, coat, glow, 0, 0, s * 0.2);
    }
    shape3(DRUM, 0, -0.6, 17.6, 11, 9.8, 1.8, "#35d68a");
    // Guard up. The right glove flies at the bear on a counter.
    let reach = if punch >= 0 && punch < 0.26 { sin(PI * punch / 0.26) } else { 0.0 };
    shape3(BALL, -7.6, -3, 12.6, 6.4, 6.4, 6.4, "#35d68a");
    shape3(BALL, 7.6 - 5 * reach, -3 - 26 * reach, 12.6 + 16 * reach, 6.4 + 3 * reach, 6.4 + 3 * reach, 6.4 + 3 * reach, "#35d68a");
    if reach > 0.1 { rod3(5, 0, 10, 7.6 - 5 * reach, -26 * reach, 12.6 + 16 * reach, 1.4, coat); }
    pop3();
}

export "enemy-telegraph" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let windup = number_control("windup", 0.45);
    let tell = toggle("tell");
    if windup != w.windup || tell != w.tell { clock.started = false; }
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World { windup: windup, tell: tell, .. }; }
    for i in steps {
        step(tick(replay(w)));
    }

    let t = sim_time();
    let f = pose();
    var tilt = 0.0;
    if w.tell && w.phase == WINDUP && w.kind != SLAM {
        tilt = 0.12 * ease_in_out(clamp(w.t / w.windup, 0.0, 1.0)) * (if w.kind == LEFT { -1.0 } else { 1.0 });
    }
    let since = t - w.flinch;
    let shove = if since >= 0 && since < 0.24 { 3.5 * sin(since * 36) } else { 0.0 };
    let bx = 80 + shove + 40 * tilt;
    let out = if w.phase == STRIKE { clamp(w.t / ACTIVE, 0.0, 1.0) } else if w.phase == OPEN { 1 - ease_in_out(clamp(w.t / RECOVERY, 0.0, 1.0)) } else { 0.0 };

    arena(t);
    bear(f, bx, tilt, t);
    // Arms reach from the shoulders to wherever pose() puts the gloves. A punch comes forward.
    for k in 2 {
        let left = k == 0;
        let s = if left { -1.0 } else { 1.0 };
        let busy = w.phase != IDLE && (w.kind == SLAM || (w.kind == LEFT) == left);
        let gx = if left { f.lx } else { f.rx };
        let gz = high(if left { f.ly } else { f.ry }) - 4;
        let gy = if busy { 4 + 20 * out } else { 4.0 };
        rod3(bx + s * 15, -16, MAT + 28, gx, gy - 6, gz, 3.6, "#a86cf0");
        glove(gx + shove, gy, gz, (if left { f.lscale } else { f.rscale }) * 0.92, if left { f.lglow } else { f.rglow }, w.kind);
    }
    let hurt = t - w.hurt < 0.3 && w.hurt > -5;
    let lift = if w.air > 0 { 15 * sin(PI * clamp(1 - w.air / 0.55, 0.0, 1.0)) } else { 0.0 };
    let me = 80 + w.lane * 30;
    if hurt {
        let u = (t - w.hurt) / 0.3;
        for k in 10 {
            let a = k * PI / 5;
            shape3(GEM, me + (8 + 22 * u) * cos(a), 32, MAT + 14 + (8 + 22 * u) * sin(a), 4 * (1 - u), 4, 9 * (1 - u), "#ffe04a", NEON, 0, 0, PI / 2 - a);
        }
    }
    if since >= 0 && since < 0.2 {
        shape3(BALL, bx, 6, MAT + 40, 16 * (1 - since / 0.2), 8, 16 * (1 - since / 0.2), "#fff6d0", NEON);
    }
    fox(me, lift, hurt, since);
    finish_side3();

    round_rect(3, 3, 37, 9.4, 3, "rgba(150,24,60,0.94)");
    label("HIT", 7, 5.6, "#ffd0d8", 4.4);
    label_number(w.hits, 0, 36, 5.4, WHITE, 4.8, 2);
    round_rect(43, 3, 42, 9.4, 3, "rgba(18,110,80,0.94)");
    label("DODGED", 47, 5.6, "#c8ffe4", 4.4);
    label_number(w.dodges, 0, 81, 5.4, WHITE, 4.8, 2);
    // The name of the attack is part of the tell, so it goes when the tell goes.
    let c = if w.phase == OPEN { "#7dffb0" } else if w.phase == IDLE { "#d9ccff" } else if w.tell { attack_color(w.kind) } else { "#ffffff" };
    round_rect(100, 3, 57, 9.4, 3, "rgba(44,26,110,0.94)");
    label(if w.phase == IDLE { "READY" } else if w.phase == OPEN { "OPEN: COUNTER" } else if !w.tell { "?" } else { ["LEFT HOOK", "RIGHT HOOK", "SLAM"][w.kind] }, 128.5, 5.6, c, 4.4, 1);

    // The timeline of the attack on screen.
    round_rect(3, 85.6, 154, 12, 3, "rgba(44,26,110,0.94)");
    let span = 1.6;
    let x0 = 8.0;
    let wide = 144.0;
    let a1 = windup / span * wide;
    let a2 = ACTIVE / span * wide;
    let a3 = RECOVERY / span * wide;
    let live = w.phase != IDLE;
    opacity(if live { 1.0 } else { 0.45 });
    round_rect(x0, 88, a1 - 0.6, 7, 2, if live && w.tell { attack_color(w.kind) } else { "#8a78d8" });
    round_rect(x0 + a1, 88, a2 - 0.6, 7, 1.6, "#ffffff");
    round_rect(x0 + a1 + a2, 88, a3, 7, 2, "#35d68a");
    opacity(1);
    if windup > 0.24 { label("WIND-UP", x0 + a1 / 2, 89.6, WHITE, 4, 1); }
    label("HIT", x0 + a1 + a2 / 2, 89.6, "#d8204a", 4, 1);
    label("OPEN", x0 + a1 + a2 + a3 / 2, 89.6, "#0c4a30", 4, 1);
    if live {
        let at = if w.phase == WINDUP { w.t } else if w.phase == STRIKE { windup + w.t } else { windup + ACTIVE + w.t };
        rect(x0 + at / span * wide - 0.8, 86.4, 1.6, 10.4, "#ffffff");
    }
}
