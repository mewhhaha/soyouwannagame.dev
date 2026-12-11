namespace hitbox_lesson;
import stage;
import std;
import math;

let LOOP = 84;        // frames
let FEET = 80.0;
let SIZE = 3.0;
let ARM_Y = 60.0;     // shoulder height

// A move's frame data in 60 fps frames: the frame it starts on and how long each part lasts.
struct Move { start: i64, startup: i64, active: i64, recovery: i64 }
struct Fighter { x: f64, dir: f64, move: Move, reach: f64, sleeve: const u8[:], hand: const u8[:] }
struct Box { x: f64, y: f64, w: f64, h: f64 }

let A = Fighter { 54, 1, Move { 10, 7, 4, 18 }, 27, "#85462e", "#ffcb28" };   // a long poke
let B = Fighter { 108, -1, Move { 22, 5, 3, 9 }, 16, "#b21d36", "#ffc698" };   // a quick jab

// 0 before the move, 1 startup, 2 active, 3 recovery, 4 after.
fn phase(m: Move, f: i64) -> i64 {
    let t = f - m.start;
    if t < 0 { return 0; }
    if t < m.startup { return 1; }
    if t < m.startup + m.active { return 2; }
    if t < m.startup + m.active + m.recovery { return 3; }
    return 4;
}

// The arm shoots out during startup, stays out through the active frames and half the
// recovery, then pulls back.
fn arm(p: Fighter, f: i64) -> f64 {
    let t = f - p.move.start;
    let out = p.move.startup + p.move.active + p.move.recovery / 2;
    if t < 0 || t >= p.move.startup + p.move.active + p.move.recovery { return 0; }
    if t < p.move.startup { return p.reach * (t + 1) / p.move.startup; }
    if t < out { return p.reach; }
    return p.reach * (1 - (t - out) / (p.move.recovery / 2.0));
}

// A box that starts at x and runs `length` pixels the way the fighter faces.
fn span(x: f64, length: f64, dir: f64, y: f64, h: f64) -> Box {
    return Box { min(x, x + length * dir), y, length, h };
}
fn shoulder(p: Fighter) -> f64 { p.x + 5 * p.dir }
fn body(p: Fighter) -> Box { Box { p.x - 8, FEET - 30, 16, 30 } }
fn arm_box(p: Fighter, length: f64) -> Box { span(shoulder(p), length + 2, p.dir, ARM_Y - 3, 6) }
fn fist(p: Fighter, length: f64) -> Box { span(shoulder(p) + (length - 4) * p.dir, 8, p.dir, ARM_Y - 4, 8) }

fn overlap(a: Box, b: Box) -> bool {
    return a.w > 0 && b.w > 0 && a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h;
}

// The whole rule: on an active frame, the attacker's red box touches any green box of the
// defender. An outstretched arm carries a green box with it.
fn lands(attacker: Fighter, defender: Fighter, f: i64) -> bool {
    if phase(attacker.move, f) != 2 { return false; }
    let hit = fist(attacker, arm(attacker, f));
    return overlap(hit, body(defender)) || overlap(hit, arm_box(defender, arm(defender, f)));
}

fn first_hit(attacker: Fighter, defender: Fighter) -> i64 {
    for f in LOOP {
        if lands(attacker, defender, f) { return f; }
    }
    return -1;
}

// Where a fighter stands on frame f and how far its arm is out. A hit cancels the move.
fn stance(p: Fighter, f: i64, struck: i64) -> Fighter, f64 {
    var me = p;
    if struck >= 0 && f >= struck {
        let since = (f - struck) * 1.0;
        me.x -= min(8.0, max(0.0, since - 2)) * p.dir;
        return me, arm(p, struck) * max(0.0, 1 - since / 5);
    }
    return me, arm(p, f);
}

fn fighter(p: Fighter, f: i64, struck: i64, pal: const u8[:], costume: const u8[:]) {
    let me, length = stance(p, f, struck);
    let hurt = struck >= 0 && f >= struck;
    let ph = phase(p.move, f);
    let pose = if hurt { LAND } else if ph == 1 { BRACE } else if ph == 2 || ph == 3 { REACH } else { STAND };
    let flash = hurt && f - struck < 3;
    actor(me.x, FEET, if pose == REACH { BRACE } else { pose }, SIZE, if flash { "white" } else { pal }, costume, p.dir < 0);
    if length > 0 {
        let sleeve = span(shoulder(me), length, p.dir, ARM_Y - 1.5, 3);
        rect(sleeve.x, sleeve.y, sleeve.w, sleeve.h, if flash { WHITE } else { p.sleeve });
        let hand = span(shoulder(me) + (length - 3) * p.dir, 5, p.dir, ARM_Y - 2.5, 5);
        ell(hand.x + 2.5, ARM_Y, 3.2, 3.2, if flash { WHITE } else { p.hand });
    }
}

fn outline(b: Box, colour: const u8[:]) { box(b.x, b.y, b.w, b.h, colour); }

// Green hurtboxes always; the red hitbox only on active frames.
fn boxes(p: Fighter, f: i64, struck: i64) {
    let me, length = stance(p, f, struck);
    outline(body(me), MOSS);
    if length > 0 { outline(arm_box(me, length), MOSS); }
    if length > 0 && phase(p.move, f) == 2 && (struck < 0 || f < struck) {
        let h = fist(me, length);
        opacity(0.35);
        rect(h.x, h.y, h.w, h.h, RED);
        opacity(1);
        outline(h, RED);
    }
}

// One row of the frame meter: startup gold, active red, recovery blue.
fn meter_row(m: Move, y: f64, h: f64) {
    for i in 44 {
        let colour = match phase(m, i + 4) { 1 => SUN, 2 => RED, 3 => SKY, _ => LINE };
        rect(14 + i * 3, y, 2, h, colour);
    }
}

export "hitbox" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    // Frames advance 30 times a second, half speed, so , and . step exactly one frame.
    let f = (floor(time * 30) as i64) % LOOP;
    let a_struck = first_hit(B, A);
    let b_struck = first_hit(A, B);

    draw_image("bg/courtyard.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.2)");
    rect(0, 0, W, H, "rgba(14,15,38,0.25)");
    fighter(A, f, a_struck, "base", "boxer");
    fighter(B, f, b_struck, "base", "challenger");
    if toggle("boxes") {
        boxes(A, f, a_struck);
        boxes(B, f, b_struck);
        if b_struck < 0 && phase(A.move, f) == 2 {
            // The poke stops just short of anything it could hurt.
            let reach = fist(A, A.reach);
            line(reach.x + reach.w, ARM_Y, body(B).x, ARM_Y, MAG, 1, 1);
        }
    }
    if a_struck >= 0 && f >= a_struck && f - a_struck < 6 {
        let x = shoulder(A) + arm(A, a_struck) - 3;
        ring(x, ARM_Y, 3 + 2 * (f - a_struck), GOLD);
        cross(x, ARM_Y, WHITE, 5);
    }

    // Frame meter: A's poke on top, B's jab below, the gold mark where the counter lands.
    rect(10, 85, 140, 13, "rgba(14,15,38,0.8)");
    rect(11, 87, 2, 4, "#a55e37");
    rect(11, 93, 2, 3, PINK);
    if a_struck >= 0 { rect(14 + (a_struck - 4) * 3 - 1, 86, 4, 11, GOLD); }
    meter_row(A.move, 87, 4);
    meter_row(B.move, 93, 3);
    let cell = f - 4;
    if cell >= 0 && cell < 44 { box(14 + cell * 3 - 1, 85, 4, 13, WHITE); }
}
