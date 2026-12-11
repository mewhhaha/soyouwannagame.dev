namespace lockstep_lesson;
import stage;
import std;
import math;

// A thousand units over a slow line. Do not send the units. Send only what the players did.
// Both machines start from the same world and run the same simulation, one fixed tick after
// another, so the same commands give the same units on both screens.
//   - Time is cut into turns. A command made in turn n is stamped to run in turn n + 2, so it has
//     two turns to cross the network before anyone needs it.
//   - A turn only starts once the packets for it have arrived. Slow line: everyone waits.
//   - The simulation may use nothing the other machine does not also have: no local clock,
//     no unseeded random numbers. One difference and the two games drift apart.

let UNITS = 1000;
let TURN = 0.2;          // seconds per turn
let TPT = 6;             // simulation ticks per turn
let LEAD = 2;            // a command runs this many turns after it was given
let TURNS = 58;
let SPEED = 1.3;         // units move this far per tick
let ROCK_X = 38.0;
let ROCK_Y = 22.0;
let ROCK_R = 5.5;

struct Command { turn: i64, x: f64, y: f64 }
let SCRIPT = [Command { 2, 60, 18 }, Command { 14, 16, 28 }, Command { 27, 58, 28 }, Command { 40, 18, 16 }, Command { 51, 60, 22 }];

struct Machine {
    x: f64[1000] = [0.0; 1000], y: f64[1000] = [0.0; 1000],
    tx: f64 = 20, ty: f64 = 22, tick: i64 = -1, seed: i64 = 0,
}
var ma = Machine {};
var mb = Machine {};

// Where each turn starts, in seconds. Turn m needs the packets sent when turn m - LEAD began, and
// they arrive `lag` seconds later. If they are late, turn m waits.
var starts: f64[60] = [0.0; 60];
fn schedule(lag: f64) {
    for m in TURNS + 1 {
        if m < LEAD {
            starts[m] = m * TURN;
        } else {
            starts[m] = max(starts[m - 1] + TURN, starts[m - LEAD] + lag);
        }
    }
}

// A number that depends only on its inputs. Both machines get the same one for the same seed.
fn noise(i: i64, tick: i64, seed: i64) -> f64 {
    var h = (i * 7919 + tick * 104729 + seed * 15485863) % 65521;
    h = (h * h + 17) % 65521;
    h = (h * 40503 + 12345) % 65521;
    return (h as f64) / 65521.0;
}

// Each unit has its own place in the crowd: a sunflower spiral around the target.
var slot_x: f64[1000] = [0.0; 1000];
var slot_y: f64[1000] = [0.0; 1000];
var slots_ready = false;

fn start_world(m: Machine&, seed: i64) {
    if !slots_ready {
        for i in UNITS {
            slot_x[i] = 0.42 * sqrt(i as f64) * cos(i * 2.39996);
            slot_y[i] = 0.42 * sqrt(i as f64) * sin(i * 2.39996);
        }
        slots_ready = true;
    }
    m.tx = 20;
    m.ty = 22;
    for i in UNITS {
        m.x[i] = m.tx + slot_x[i];
        m.y[i] = m.ty + slot_y[i];
    }
    m.tick = -1;
    m.seed = seed;
}

// One tick of the world. This is the part that must be deterministic.
fn tick_world(m: Machine&, tick: i64) {
    let turn = tick / TPT;
    if tick % TPT == 0 {
        for c in SCRIPT {
            if c.turn + LEAD == turn { m.tx = c.x; m.ty = c.y; }
        }
    }
    for i in UNITS {
        let dx = m.tx + slot_x[i] - m.x[i];
        let dy = m.ty + slot_y[i] - m.y[i];
        let dist = sqrt(dx * dx + dy * dy);
        let jx = (noise(i, tick, m.seed) - 0.5);
        let jy = (noise(i + 4001, tick, m.seed) - 0.5);
        if dist > 0.6 {
            let move = min(SPEED, dist);
            var nx = m.x[i] + dx / dist * move + jx * 0.4;
            var ny = m.y[i] + dy / dist * move + jy * 0.4;
            // Go round the rock, not through it.
            let rx = nx - ROCK_X;
            let ry = ny - ROCK_Y;
            let rd = sqrt(rx * rx + ry * ry);
            if rd < ROCK_R {
                nx = ROCK_X + rx / rd * ROCK_R;
                ny = ROCK_Y + ry / rd * ROCK_R;
            }
            m.x[i] = nx;
            m.y[i] = ny;
        } else {
            // Arrived: shuffle about a little, using a random number.
            m.x[i] = m.x[i] + jx * 0.3;
            m.y[i] = m.y[i] + jy * 0.3;
        }
    }
}

// Bring a machine up to `tick`. Going back in time, or changing the seed, starts it over.
fn run_to(m: Machine&, tick: i64, seed: i64) {
    if tick < m.tick || m.seed != seed { start_world(m, seed); }
    while m.tick < tick {
        m.tick += 1;
        tick_world(m, m.tick);
    }
}

fn checksum(m: Machine&) -> f64 {
    var sum = 0;
    for i in UNITS {
        sum = (sum + (m.x[i] * 50) as i64 * (i % 13 + 1) + (m.y[i] * 50) as i64 * (i % 7 + 1)) % 99991;
    }
    return sum as f64;
}

fn panel(m: Machine&, other: Machine&, x0: f64, y0: f64, mark_diff: bool) -> i64 {
    rect(x0, y0, 76, 44, "#101322");
    ell(x0 + ROCK_X, y0 + ROCK_Y, ROCK_R, ROCK_R, "#2a2f4a");
    ell(x0 + ROCK_X, y0 + ROCK_Y, ROCK_R - 1.5, ROCK_R - 1.5, "#363c5e");
    var off = 0;
    for i in UNITS {
        let far = abs(m.x[i] - other.x[i]) + abs(m.y[i] - other.y[i]) > 0.6;
        if far { off += 1; }
        rect(x0 + m.x[i] - 0.35, y0 + m.y[i] - 0.35, 0.7, 0.7, if far && mark_diff { RED } else { "#4cc9f0" });
    }
    ring(x0 + m.tx, y0 + m.ty, 2.5, SUN);
    return off;
}

export "lockstep" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let lag = number_control("lag", 250) / 1000.0;
    let bug = toggle("bug");
    schedule(lag);
    let loop_len = starts[TURNS] + 1.5;
    let t = time % loop_len;

    // Which turn is running, how far through it, and whether the game is waiting for a packet.
    var n = 0;
    for m in TURNS + 1 {
        if starts[m] <= t { n = m; }
    }
    let into = (t - starts[n]) / TURN;
    let waiting = n < TURNS && into >= 1.0;
    let ticks = if n >= TURNS { TURNS * TPT } else { n * TPT + (min(into, 0.999) * TPT) as i64 };

    // Both machines run the same ticks. With the bug, each uses its own random numbers.
    run_to(ma, ticks, 1);
    run_to(mb, ticks, if bug { 2 } else { 1 });

    draw_image("bg/glade.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.74)");
    label("player A", 2, 2, WHITE, 4.5);
    label("player B", 82, 2, WHITE, 4.5);
    panel(ma, mb, 2, 9, false);
    let off = panel(mb, ma, 82, 9, true);
    let same = checksum(ma) == checksum(mb);

    // The wire between them. Each turn, each side sends a tiny packet; commands are bigger.
    label("turn", 2, 55, "#8d93b8", 4.0);
    label_number(n as f64, 0, 24, 55, WHITE, 4.0, 2.0);
    if same {
        label("in sync", 158, 55, MOSS, 4.5, 2.0);
    } else {
        label_number(off as f64, 0, 120, 55, RED, 4.0, 2.0);
        label("units differ", 122, 55, RED, 4.0);
        label("OUT OF SYNC", 36, 54.5, RED, 4.5);
    }
    line(30, 64, 130, 64, "#2a2f4a");
    line(30, 68, 130, 68, "#2a2f4a");
    for m in TURNS + 1 {
        let age = (t - starts[m]) / lag;
        if age >= 0 && age < 1 {
            ell(30 + 100 * age, 64, 0.9, 0.9, "#8d93b8");
            ell(130 - 100 * age, 68, 0.9, 0.9, "#8d93b8");
        }
    }
    var pending = false;
    for c in SCRIPT {
        let age = (t - starts[c.turn]) / lag;
        if age >= 0 && age < 1 { rect(28 + 100 * age, 62.4, 4.4, 3.2, SUN); }
        // Between being given and running, the command waits for its turn.
        if t >= starts[c.turn] && n < c.turn + LEAD { pending = true; }
    }
    if waiting {
        label("waiting for packets", 80, 70, RED, 4.0, 1.0);
    } else if pending {
        label("command stamped: run in 2 turns", 80, 70, SUN, 4.0, 1.0);
    }

    // What was sent so far. Lockstep: a short header each turn from each side, 14 bytes per
    // command. The alternative: every unit's position, 4 bytes each, every turn.
    var cmds = 0;
    for c in SCRIPT {
        if t >= starts[c.turn] { cmds += 1; }
    }
    let turns = n + 1;
    let lock_bytes = turns * 12 + cmds * 14;
    let pos_bytes = turns * UNITS * 4;
    label("commands only", 2, 74, MOSS, 4.0);
    label_number(lock_bytes as f64, 0, 140, 74, MOSS, 4.0, 2.0);
    label("bytes", 142, 74, MOSS, 4.0);
    rect(2, 80, 156, 3, "#1a1d33");
    rect(2, 80, max(1.0, 156.0 * lock_bytes / pos_bytes), 3, MOSS);
    label("every unit's position", 2, 86, SUN, 4.0);
    label_number(pos_bytes as f64, 0, 140, 86, SUN, 4.0, 2.0);
    label("bytes", 142, 86, SUN, 4.0);
    rect(2, 92, 156, 3, "#1a1d33");
    rect(2, 92, 156, 3, SUN);
    // A 28.8k modem moves about 3600 bytes a second: the positions would need 20000.
    let limit = 156.0 * 3600.0 / 20000.0;
    rect(2 + limit - 0.4, 90, 0.8, 7, WHITE);
    label("28.8k line", 4 + limit, 96.5, WHITE, 3.0);
}
