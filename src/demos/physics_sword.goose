namespace physics_sword_lesson;
import stage;
import kit;
import std;
import math;

// A sword with no attack animation. The arrow keys say where the hand should be, a spring
// pulls the hand there, and the blade swings from the hand like a rod on a hinge.
// A hit hurts as much as the blade was moving when it landed.

let LOOP = 9.0;
let SHX = 54.0;       // the shoulder
let SHY = 47.0;
let REACH = 17.0;     // how far the hand can go from the shoulder
let BLADE = 27.0;
let DX = 95.0;        // the dummy's post
let FLOOR_Y = 80.0;
let GUARD = -0.35;    // the blade's angle when nothing is pressed: up and forward

struct Mark { x: f64 = 0, y: f64 = 0, speed: f64 = 0 }
struct Bit { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, life: f64 = 0 }

struct World {
    hx: f64 = 60, hy: f64 = 52,       // the hand
    hvx: f64 = 0, hvy: f64 = 0,
    ang: f64 = -0.35,                 // the blade's angle
    spin: f64 = 0,                    // and how fast it turns
    free: f64 = 1,                    // seconds since the blade last touched the dummy
    tilt: f64 = 0, tilt_v: f64 = 0,   // the dummy rocks on its post
    last: i64 = -1,                   // damage of the last hit
    zone: i64 = 0,                    // 0 head, 1 body, 2 post
    pop: f64 = 0,                     // seconds the number has been floating
    pop_x: f64 = 0, pop_y: f64 = 0,
    swing: f64 = -1,                  // canned swing: seconds in, or -1
    swing_hit: bool = false,
    in_x: f64 = 0, in_y: f64 = 0,
    trail: Mark[20] = [Mark {}; 20],
    head: i64 = 0,
    trail_t: f64 = 0,
    bits: Bit[40] = [Bit {}; 40],
    bit_head: i64 = 0,
    seed: i64 = 11,
}
var w = World {};
var weight = 1.0;
var canned = false;

fn rnd() -> f64 {
    w.seed = (w.seed * 1103515245 + 12345) % 2147483648;
    return ((w.seed / 65536) % 32768) / 32768.0;
}

fn mixf(a: f64, b: f64, t: f64) -> f64 { a + (b - a) * t }

// Nobody playing: a poke from the guard, then a wound-up overhead cut, then a low sweep.
fn replay(world: World) -> Input {
    let t = sim_time();
    if canned {
        let c = t % 1.5;
        return Input { action: c > 0.5 && c < 0.6 };
    }
    if t < 0.8 { return Input {}; }
    if t < 1.5 { return Input { x: 1 }; }                  // poke: the hand barely moves
    if t < 2.4 { return Input {}; }
    if t < 3.1 { return Input { x: -1, y: -1 }; }          // wind up, back and high
    if t < 3.8 { return Input { x: 1, y: 0.45 }; }         // cut down through the head
    if t < 4.8 { return Input {}; }
    if t < 5.5 { return Input { x: -1, y: 1 }; }           // wind up, back and low
    if t < 6.2 { return Input { x: 1 }; }                  // sweep up into the body
    if t < 7.0 { return Input {}; }
    if t < 7.6 { return Input { x: -1, y: -1 }; }
    if t < 8.2 { return Input { x: 1, y: 0.45 }; }
    return Input {};
}

// Which part of the dummy holds this point: 0 head, 1 body, 2 post, -1 none.
fn part_at(x: f64, y: f64) -> i64 {
    if hypot(x - DX, y - 35) < 6.5 { return 0; }
    if x > DX - 7 && x < DX + 7 && y > 40 && y < 63 { return 1; }
    if x > DX - 2.5 && x < DX + 2.5 && y >= 63 && y < FLOOR_Y { return 2; }
    return -1;
}

// Where along the blade it touches the dummy, as a share of its length, or -1.
fn touching() -> f64 {
    for i in 5 {
        let s = 1.0 - i * 0.16;
        let x = w.hx + cos(w.ang) * BLADE * s;
        let y = w.hy + sin(w.ang) * BLADE * s;
        if part_at(x, y) >= 0 { return s; }
    }
    return -1.0;
}

fn land_hit(x: f64, y: f64, damage: i64, zone: i64, push: f64) {
    w.last = damage;
    w.zone = zone;
    w.pop = 0;
    w.pop_x = x;
    w.pop_y = y;
    w.tilt_v = w.tilt_v + push * 0.06 * damage;
    for k in min(damage, 14) {
        w.bits[w.bit_head] = Bit { x, y, (rnd() - 0.3) * 8 * (3 + damage), -rnd() * 6 * (4 + damage), 0.5 };
        w.bit_head = (w.bit_head + 1) % 40;
    }
}

// The canned swing: fixed positions over 0.45 seconds, the same every time.
fn canned_step(ctrl: Pad) {
    if ctrl.action_pressed && w.swing < 0 {
        w.swing = 0;
        w.swing_hit = false;
    }
    var tx = SHX + 6.0;
    var ty = SHY + 5.0;
    var ta = GUARD;
    if w.swing >= 0 {
        w.swing = w.swing + STEP;
        let t = w.swing;
        if t < 0.15 {
            let k = t / 0.15;
            tx = mixf(SHX + 6, SHX - 10, k); ty = mixf(SHY + 5, SHY - 13, k); ta = mixf(GUARD, -2.3, k);
        } else if t < 0.3 {
            let k = (t - 0.15) / 0.15;
            tx = mixf(SHX - 10, SHX + 14, k); ty = mixf(SHY - 13, SHY + 8, k); ta = mixf(-2.3, 0.5, k);
        } else if t < 0.45 {
            let k = (t - 0.3) / 0.15;
            tx = mixf(SHX + 14, SHX + 6, k); ty = mixf(SHY + 8, SHY + 5, k); ta = mixf(0.5, GUARD, k);
        } else {
            w.swing = -1;
        }
    }
    w.hx = tx; w.hy = ty; w.ang = ta;
    w.hvx = 0; w.hvy = 0; w.spin = 0;
    let s = touching();
    if s >= 0 && !w.swing_hit && w.swing >= 0 {
        // Every swing is the same swing, so every hit is the same number.
        w.swing_hit = true;
        let x = w.hx + cos(w.ang) * BLADE * s;
        let y = w.hy + sin(w.ang) * BLADE * s;
        land_hit(x, y, 10, part_at(x, y), 1);
    }
}

fn physics_step(ctrl: Pad) {
    // 1. The keys choose a spot for the hand, like the nine keys of a number pad.
    var tx = SHX + 6.0;
    var ty = SHY + 5.0;
    var want = GUARD;
    let len = hypot(ctrl.x, ctrl.y);
    if len > 0.1 {
        tx = SHX + ctrl.x / max(len, 1.0) * REACH;
        ty = SHY + ctrl.y / max(len, 1.0) * REACH;
        // The wrist tries to keep the blade in line with the arm.
        want = atan2(ctrl.y, ctrl.x);
    }

    // 2. A spring pulls the hand to that spot. A heavy sword makes the same arm slower.
    let pull = 150.0 / weight;
    let ax = (tx - w.hx) * pull - w.hvx * 2 * sqrt(pull) * 0.8;
    let ay = (ty - w.hy) * pull - w.hvy * 2 * sqrt(pull) * 0.8;
    let old_hx = w.hx;
    let old_hy = w.hy;
    let old_ang = w.ang;
    w.hvx = w.hvx + ax * STEP;
    w.hvy = w.hvy + ay * STEP;
    w.hx = w.hx + w.hvx * STEP;
    w.hy = w.hy + w.hvy * STEP;

    // 3. The blade is a rod hinged at the hand. Jerking the hand one way swings the
    //    blade the other way first, and then it whips round. Nobody animated that.
    let side_x = -sin(w.ang);
    let side_y = cos(w.ang);
    var turn = -(ax * side_x + ay * side_y) * 1.5 / BLADE;
    turn = turn + 60 * side_y * 1.5 / BLADE;                         // gravity
    turn = turn + angle_delta(w.ang, want) * 110 / weight - w.spin * 9;  // the wrist
    w.spin = w.spin + turn * STEP;
    w.ang = w.ang + w.spin * STEP;

    // 4. Did the blade run into the dummy?
    let s = touching();
    if s >= 0 {
        let cx = w.hx + cos(w.ang) * BLADE * s;
        let cy = w.hy + sin(w.ang) * BLADE * s;
        // How fast that point of the blade is moving: the hand's speed plus the spin.
        let vx = w.hvx - sin(w.ang) * w.spin * BLADE * s;
        let vy = w.hvy + cos(w.ang) * w.spin * BLADE * s;
        let speed = hypot(vx, vy);
        if w.free > 0.12 && speed > 18 {
            let zone = part_at(cx, cy);
            let where = if zone == 0 { 2.0 } else if zone == 1 { 1.0 } else { 0.6 };
            // Damage is not a number on the sword. It is weight times speed, right now.
            let damage = max(1.0, round(weight * speed * where / 20.0)) as i64;
            land_hit(cx, cy, damage, zone, if vx > 0 { 1.0 } else { -1.0 });
        }
        // The dummy is solid: turn the blade back out and bounce a little. If that is
        // not enough, the hand was pushing it in, so the hand steps back too.
        w.ang = old_ang;
        w.spin = -w.spin * 0.3;
        if touching() >= 0 {
            w.hy = old_hy;
            w.hvy = -w.hvy * 0.2;
        }
        if touching() >= 0 {
            w.hx = old_hx;
            w.hvx = -w.hvx * 0.2;
        }
        w.free = 0;
    } else {
        w.free = w.free + STEP;
    }
}

fn step(ctrl: Pad) {
    w.in_x = ctrl.x;
    w.in_y = ctrl.y;
    if canned { canned_step(ctrl); } else { physics_step(ctrl); }

    w.tilt_v = w.tilt_v + (-w.tilt * 160 - w.tilt_v * 5) * STEP;
    w.tilt = w.tilt + w.tilt_v * STEP;
    w.pop = w.pop + STEP;

    // Remember where the tip has been, and how fast it was going there.
    w.trail_t = w.trail_t + STEP;
    if w.trail_t >= 1.0 / 60 {
        w.trail_t = 0;
        let tipx = w.hx + cos(w.ang) * BLADE;
        let tipy = w.hy + sin(w.ang) * BLADE;
        let was = w.trail[(w.head + 19) % 20];
        w.trail[w.head] = Mark { tipx, tipy, hypot(tipx - was.x, tipy - was.y) * 60 };
        w.head = (w.head + 1) % 20;
    }
    for i in 40 {
        if w.bits[i].life > 0 {
            let p = w.bits[i];
            w.bits[i].x = p.x + p.vx * STEP;
            w.bits[i].y = p.y + p.vy * STEP;
            w.bits[i].vy = p.vy + 260 * STEP;
            w.bits[i].life = p.life - STEP;
        }
    }
}

// ---- drawing ----

// A 3x5 pixel font, one bit per dot, so labels need no text support.
let CHARS = "ABCDEFGHIKLMNOPRSTUWXY+0123456789";
let FONT = [11245, 27566, 14627, 27502, 31143, 31140, 14699, 23533, 29847, 23469, 18727, 24557, 27501, 11114, 27556, 27565, 14478, 29842, 23407, 23549, 23213, 23186, 1488, 31599, 11415, 29671, 29647, 23497, 31183, 31215, 29257, 31727, 31695];

fn glyph(code: u8, x: f64, y: f64, size: f64, color: const u8[:]) {
    for k in 0..CHARS.len {
        if CHARS[k] == code {
            let g = FONT[k];
            for dot in 15 {
                if (g / (1 << (14 - dot))) % 2 == 1 {
                    rect(x + (dot % 3) * size, y + (dot / 3) * size, size, size, color);
                }
            }
        }
    }
}

fn write(text: const u8[:], x: f64, y: f64, color: const u8[:]) {
    for n in 0..text.len { glyph(text[n], x + n * 4, y, 1, color); }
}

// A whole number, drawn from its right-hand end so it can be centred by the caller.
fn number(value: i64, x: f64, y: f64, size: f64, color: const u8[:]) -> f64 {
    let digits = "0123456789";
    var v = value;
    var count = 1;
    if v >= 10 { count = 2; }
    if v >= 100 { count = 3; }
    for i in count {
        glyph(digits[v % 10], x + (count - 1 - i) * 4 * size, y, size, color);
        v = v / 10;
    }
    return count * 4 * size;
}

fn draw_dummy() {
    ell(DX, FLOOR_Y + 1, 13, 2.5, "#0a0a14");
    save();
    translate(DX, FLOOR_Y);
    rotate(w.tilt);
    translate(-DX, -FLOOR_Y);
    rect(DX - 2.5, 62, 5, 18, "#6b4a32");
    rect(DX - 2.5, 62, 2, 18, "#84603f");
    rect(DX - 13, 46, 26, 3, "#6b4a32");          // the crossbar
    rect(DX - 7, 42, 14, 21, "#c9a55c");          // a sack of straw for a body
    rect(DX - 7, 42, 4, 21, "#dcbb73");
    rect(DX - 7, 51, 14, 2, "#8a6a34");
    rect(DX - 7, 59, 14, 1, "#a8853f");
    ell(DX, 35, 6.5, 6.5, "#c9a55c");
    ell(DX - 1.5, 34, 4.5, 4.5, "#dcbb73");
    rect(DX - 5, 40, 10, 2, "#8a6a34");
    rect(DX - 4, 33, 2, 2, INK);
    rect(DX + 1, 33, 2, 2, INK);
    restore();
}

fn draw_fighter() {
    ell(SHX - 2, FLOOR_Y + 1, 12, 2.5, "#0a0a14");
    // Legs in a wide stance.
    quad(SHX - 6, 62, SHX - 1, 62, SHX - 8, FLOOR_Y, SHX - 13, FLOOR_Y, "#39406e");
    quad(SHX - 2, 62, SHX + 3, 62, SHX + 8, FLOOR_Y, SHX + 3, FLOOR_Y, "#454d82");
    rect(SHX - 14, FLOOR_Y - 2, 7, 2, "#23263f");
    rect(SHX + 3, FLOOR_Y - 2, 7, 2, "#23263f");
    // Body, leaning a little after the hand.
    let lean = (w.hx - SHX - 6) * 0.08;
    quad(SHX - 7 + lean, 44, SHX + 3 + lean, 44, SHX + 3, 63, SHX - 7, 63, "#8d93b8");
    quad(SHX - 7 + lean, 44, SHX - 3 + lean, 44, SHX - 3, 63, SHX - 7, 63, "#a9aed0");
    rect(SHX - 7, 60, 10, 3, "#6b4a32");
    // Helmet.
    ell(SHX - 2 + lean * 1.4, 38, 5.5, 5.5, "#8d93b8");
    rect(SHX - 1 + lean * 1.4, 37, 5, 2, INK);
    rect(SHX - 3 + lean * 1.4, 31, 2, 4, RED);
    // The arm bends at an elbow that hangs below the line from shoulder to hand.
    let mx = (SHX + lean + w.hx) / 2;
    let my = (SHY + w.hy) / 2;
    let d = hypot(w.hx - SHX, w.hy - SHY);
    let bend = sqrt(max(0.0, 100 - d * d / 4));
    let ex = mx - (w.hy - SHY) / max(d, 0.01) * bend * 0.6;
    let ey = my + abs(w.hx - SHX) / max(d, 0.01) * bend * 0.6 + bend * 0.2;
    for k in 3 {
        line(SHX + lean, SHY - 1 + k, ex, ey - 1 + k, "#a9aed0");
        line(ex, ey - 1 + k, w.hx, w.hy - 1 + k, "#8d93b8");
    }
    // The sword.
    save();
    translate(w.hx, w.hy);
    rotate(w.ang);
    rect(-4, -1, 5, 2, "#6b4a32");
    rect(1, -3.5, 2, 7, GOLD);
    rect(3, -1.2, BLADE - 5, 2.4, "#dfe3f5");
    rect(3, -1.2, BLADE - 5, 1, WHITE);
    quad(BLADE - 2, -1.2, BLADE, 0, BLADE, 0, BLADE - 2, 1.2, "#dfe3f5");
    restore();
    ell(w.hx, w.hy, 2.2, 2.2, "#e8c39a");
}

// The nine hand positions, with the one being held lit up.
fn draw_keys() {
    rect(4, 81, 17, 17, "#000000a0");
    for j in 3 {
        for i in 3 {
            let on = (i - 1) as f64 == round(w.in_x) && (j - 1) as f64 == round(w.in_y);
            rect(5 + i * 5, 82 + j * 5, 4, 4, if on { SUN } else { "#3a3f5c" });
        }
    }
}

export "physics-sword" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    weight = clamp(number_control("weight", 1), 0.5, 2.5);
    let now_canned = toggle("canned");
    let steps, reset = advance(time, dt, LOOP);
    if reset || now_canned != canned {
        w = World {};
        for i in 20 { w.trail[i] = Mark { 60 + cos(GUARD) * BLADE, 52 + sin(GUARD) * BLADE, 0 }; }
    }
    canned = now_canned;
    for i in steps {
        step(tick(replay(w)));
    }

    rect(0, 0, 160, 100, "#14172a");
    rect(0, 0, 160, 58, "#1a1e36");
    for i in 5 {
        rect(8 + i * 34, 10, 10, 48, "#202544");
        rect(8 + i * 34, 10, 10, 2, "#2c3260");
    }
    rect(0, 58, 160, 42, "#2b2f47");
    rect(0, FLOOR_Y, 160, 20, "#34395a");
    rect(0, FLOOR_Y, 160, 1, "#4a5080");

    draw_dummy();

    // The tip's path: grey while it drifts, gold then red while it is fast enough to hurt.
    for i in 19 {
        let a = w.trail[(w.head + i) % 20];
        let b = w.trail[(w.head + i + 1) % 20];
        opacity((i + 1) / 19.0 * 0.9);
        let col = if b.speed > 330 { RED } else if b.speed > 150 { SUN } else { "#7d83a8" };
        line(a.x, a.y, b.x, b.y, col);
        if b.speed > 150 { line(a.x, a.y + 1, b.x, b.y + 1, col); }
    }
    opacity(1);

    draw_fighter();

    for i in 40 {
        let p = w.bits[i];
        if p.life > 0 {
            opacity(min(1.0, p.life * 4));
            rect(p.x, p.y, 2, 1, "#f0d68a");
        }
    }
    opacity(1);

    // The number that floats up from the hit is as big as the hit.
    if w.last >= 0 && w.pop < 1.1 {
        let size = if w.last >= 20 { 3.0 } else if w.last >= 8 { 2.0 } else { 1.0 };
        let col = if w.last >= 20 { RED } else if w.last >= 8 { SUN } else { WHITE };
        opacity(clamp((1.1 - w.pop) * 3, 0.0, 1.0));
        let wide = (if w.last >= 10 { 8.0 } else { 4.0 }) * size;
        number(w.last, w.pop_x - wide / 2 + 8, w.pop_y - 8 - w.pop * 14 - size * 3, size, col);
        opacity(1);
    }

    // Top bar: which sword this is, and what the last hit did.
    rect(0, 0, 160, 9, "#000000a0");
    if canned { write("CANNED SWING", 16, 2, PINK); } else { write("PHYSICS SWORD", 16, 2, MINT); }
    if w.last >= 0 {
        var where: const u8[:] = "HEAD";
        if w.zone == 1 { where = "BODY"; }
        if w.zone == 2 { where = "POST"; }
        write(where, 110, 2, WHITE);
        number(w.last, 130, 2, 1, SUN);
    }

    // Bottom: the keys held, and how fast the tip is moving right now.
    if !canned { draw_keys(); }
    let tip = w.trail[(w.head + 19) % 20].speed;
    write("SPEED", 26, 92, "#9aa0c8");
    rect(48, 92, 80, 5, "#000000a0");
    let fill = clamp(tip / 450, 0.0, 1.0) * 78;
    rect(49, 93, fill, 3, if tip > 330 { RED } else if tip > 150 { SUN } else { "#7d83a8" });
    signal_jump(clock.prev.action);
}
