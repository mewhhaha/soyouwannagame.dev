namespace enemy_telegraph_lesson;
import stage;
import kit;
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

// Where each fist is: 0 to 1 along its wind-up, strike and return, for one attack.
struct Fists { lx: f64, ly: f64, rx: f64, ry: f64, lglow: f64, rglow: f64 }

fn pose() -> Fists {
    var f = Fists { 68, 44, 92, 44, 0, 0 };
    let p = if w.phase == WINDUP { clamp(w.t / w.windup, 0.0, 1.0) } else { 0.0 };
    let e = ease_in_out(p);
    let strike = if w.phase == STRIKE { clamp(w.t / ACTIVE, 0.0, 1.0) } else if w.phase == OPEN { 1.0 } else { 0.0 };
    let back = if w.phase == OPEN { ease_in_out(clamp(w.t / RECOVERY, 0.0, 1.0)) } else { 0.0 };
    // How far the winding-up pose has been drawn and how much of the strike is out.
    let draw = if w.phase == WINDUP { e } else if w.phase == STRIKE { 1.0 - strike } else { 0.0 };
    let out = if w.phase == STRIKE { strike } else if w.phase == OPEN { 1.0 - back } else { 0.0 };
    let shown = if w.tell { draw } else { 0.0 };
    if w.phase != IDLE {
        if w.kind == LEFT {
            f.lx = mix_value(mix_value(68, 20, shown), 66, out);
            f.ly = mix_value(mix_value(44, 30, shown), 76, out);
            f.lglow = shown;
        } else if w.kind == RIGHT {
            f.rx = mix_value(mix_value(92, 140, shown), 94, out);
            f.ry = mix_value(mix_value(44, 30, shown), 76, out);
            f.rglow = shown;
        } else {
            f.lx = mix_value(mix_value(68, 62, shown), 58, out);
            f.rx = mix_value(mix_value(92, 98, shown), 102, out);
            f.ly = mix_value(mix_value(44, 8, shown), 74, out);
            f.ry = f.ly;
            f.lglow = shown;
            f.rglow = shown;
        }
    }
    return f;
}

fn arm(sx: f64, sy: f64, fx: f64, fy: f64, color: const u8[:]) {
    for k in 9 {
        let u = k / 8.0;
        ell(sx + (fx - sx) * u, sy + (fy - sy) * u, 3.2, 3.2, color);
    }
}

fn fist(x: f64, y: f64, lit: f64, color: const u8[:], r: f64, g: f64, b: f64) {
    if lit > 0 {
        additive(true);
        opacity(0.85 * lit);
        glow(x, y, 15, r, g, b);
        opacity(1);
        additive(false);
    }
    ell(x, y, 5.5, 5.5, "#2a2144");
    ell(x, y, 4.6, 4.6, if lit > 0.3 { color } else { "#c9577a" });
}

fn draw_player(x: f64, lift: f64, hurt: f64) {
    ell(x, 87, 7 - lift * 0.12, 2, "rgba(0,0,0,0.4)");
    let y = 77 - lift;
    let body = if hurt > 0 { RED } else { MINT };
    rect(x - 4, y - 2, 8, 9, body);
    ell(x, y - 5, 3.6, 3.6, if hurt > 0 { WHITE } else { "#f0d7c0" });
    rect(x - 6, y - 1, 2, 6, body);
    rect(x + 4, y - 1, 2, 6, body);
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
    rect(0, 0, 160, 100, "#1b1330");
    rect(0, 58, 160, 30, "#2b2150");
    for k in 4 { line(80 - 45 + k * 30, 60, 80 - 55 + k * 36, 88, "#3d3170", 2, 2); }

    // The opponent: a round brute with two fists. Its body leans toward the tell.
    let f = pose();
    var lean = 0.0;
    if w.tell && w.phase == WINDUP {
        let p = ease_in_out(clamp(w.t / w.windup, 0.0, 1.0));
        lean = if w.kind == LEFT { -4.0 * p } else if w.kind == RIGHT { 4.0 * p } else { 0.0 };
    }
    let hit_back = if t - w.flinch < 0.2 { 2.0 * sin((t - w.flinch) * 30) } else { 0.0 };
    let bx = 80 + lean + hit_back;
    ell(bx, 38, 25, 21, "#35604f");
    ell(bx, 42, 19, 14, "#4a8a6f");
    ell(bx, 14, 9, 8, "#4a8a6f");
    ell(bx - 3.5, 13, 1.3, 1.6, WHITE);
    ell(bx + 3.5, 13, 1.3, 1.6, WHITE);
    let angry = if w.phase == STRIKE { 1.0 } else { 0.0 };
    line(bx - 6, 10 + angry, bx - 1.5, 12, "#1b1330");
    line(bx + 6, 10 + angry, bx + 1.5, 12, "#1b1330");
    if w.phase == OPEN {
        // Dazed: the opening for a counter.
        for k in 3 {
            let a = t * 6 + k * 2.1;
            cross(bx + 11 * cos(a), 4 + 2 * sin(a), SUN, 1.8);
        }
    }
    arm(bx - 17, 36, f.lx, f.ly, "#35604f");
    arm(bx + 17, 36, f.rx, f.ry, "#35604f");
    let hot = w.kind == SLAM;
    fist(f.lx, f.ly, f.lglow, if hot { RED } else { SKY }, if hot { 255 } else { 95 }, if hot { 77 } else { 182 }, if hot { 94 } else { 255 });
    fist(f.rx, f.ry, f.rglow, if hot { RED } else { "#ffa447" }, 255, if hot { 77 } else { 164 }, if hot { 94 } else { 71 });

    // The player slides between three lanes and can jump.
    let hurt = if t - w.hurt < 0.3 { 1.0 } else { 0.0 };
    let lift = 14 * sin(PI * clamp(1 - w.air / 0.55, 0.0, 1.0)) * (if w.air > 0 { 1.0 } else { 0.0 });
    draw_player(80 + w.lane * 30, lift, hurt);
    if hurt > 0 {
        opacity(1 - (t - w.hurt) / 0.3);
        ring(80 + w.lane * 30, 76, 6 + 30 * (t - w.hurt), RED);
        opacity(1);
    }

    // Score.
    rect(2, 2, 44, 14, "rgba(10,8,24,0.8)");
    label("HIT", 4, 3.5, RED, 4.5);
    label_number(w.hits, 0, 44, 3.5, WHITE, 4.5, 2);
    label("DODGED", 4, 9.5, MINT, 4.5);
    label_number(w.dodges, 0, 44, 9.5, WHITE, 4.5, 2);

    // The timeline of the current attack: wind-up, active, recovery, with a playhead.
    let span = 1.6;
    let x0 = 6.0;
    let sw = 148.0;
    let wx = windup / span * sw;
    let ax = ACTIVE / span * sw;
    let rx = RECOVERY / span * sw;
    let live = w.phase != IDLE;
    opacity(if live { 1.0 } else { 0.45 });
    rect(x0, 90, wx, 5, "#e0b73a");
    rect(x0 + wx, 90, ax, 5, RED);
    rect(x0 + wx + ax, 90, rx, 5, "#4f8fd8");
    opacity(1);
    label("WIND-UP", x0 + wx / 2, 95.5, "#e0b73a", 3.5, 1);
    label("HIT", x0 + wx + ax / 2, 85.5, RED, 3.5, 1);
    label("OPEN", x0 + wx + ax + rx / 2, 95.5, "#4f8fd8", 3.5, 1);
    if live {
        var at = 0.0;
        if w.phase == WINDUP { at = w.t; }
        if w.phase == STRIKE { at = windup + w.t; }
        if w.phase == OPEN { at = windup + ACTIVE + w.t; }
        rect(x0 + at / span * sw - 0.5, 88, 1, 9, WHITE);
    }
}
