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

// ---- the picture ----
// One machine: a little battlefield in a screen. Returns how many units stand somewhere else on
// the other machine.
fn screen(m: Machine&, other: Machine&, x0: f64, mark_diff: bool, t: f64) -> i64 {
    let y0 = 0.0;
    shape3(BLOCK, x0 + 38, 22, -3, 82, 50, 5, "#2a2f45", METAL);
    shape3(BLOCK, x0 + 38, 22, -0.6, 76, 44, 1.4, "#d9b26a", GRAIN);
    for k in 2 {
        let side = k * 2 - 1;
        rod3(x0 - 2, 22 + side * 24, 0.2, x0 + 78, 22 + side * 24, 0.2, 1.3, "#4a5478", METAL);
        rod3(x0 + 38 + side * 40, -2, 0.2, x0 + 38 + side * 40, 46, 0.2, 1.3, "#4a5478", METAL);
    }
    for k in 26 {
        shape3(DRUM, x0 + 5 + 66 * scenic_seed(k), 4 + 36 * scenic_seed(k + 40), 0.08, 6 + 9 * scenic_seed(k + 80), 4 + 5 * scenic_seed(k + 70), 0.12, if k % 3 == 0 { "#c79a55" } else { "#a9b465" }, GRAIN);
    }
    // The rock in the middle, a keep in one corner and a few palms.
    shape3(ROCK, x0 + ROCK_X, y0 + ROCK_Y, 1.6, 11, 11, 9, "#8f7a6b", GRAIN);
    shape3(ROCK, x0 + ROCK_X + 2, y0 + ROCK_Y - 1.4, 4, 6, 6, 7, "#a48d7b", GRAIN, 1);
    for k in 7 {
        let x = x0 + [5, 73, 70, 6, 44, 30, 72][k];
        let y = [5, 5, 39, 39, 4, 41, 22][k];
        rod3(x, y, 0, x + 0.6, y, 4.6, 0.4, "#8c5b39");
        for j in 5 {
            let a = j * 1.2566 + k;
            rod3(x + 0.6, y, 4.7, x + 0.6 + 2.6 * cos(a), y + 2.6 * sin(a), 4.0 + 0.2 * sin(t * 2 + j), 0.42, "#3f9a4c");
        }
    }
    var off = 0;
    for i in UNITS {
        let far = abs(m.x[i] - other.x[i]) + abs(m.y[i] - other.y[i]) > 0.6;
        if far { off += 1; }
        let lost = far && mark_diff;
        let x = x0 + m.x[i];
        let y = y0 + m.y[i];
        let coat = if lost { "#ff2f45" } else if i % 5 == 0 { "#ffffff" } else { "#2f86ff" };
        shape3(CONE, x, y, 0.8, 0.95, 0.95, 1.9, coat, if lost { NEON } else { 0.0 });
        shape3(GEM, x, y, 1.75, 0.62, 0.62, 0.7, "#f0c79a");
        if i % 25 == 0 {
            // Every twenty-fifth soldier carries a banner.
            rod3(x, y, 1, x, y, 5.4, 0.12, "#4b3427");
            shape3(BLOCK, x + 0.95, y, 4.7, 1.9, 0.16, 1.4, coat);
        }
    }
    let grow = 0.5 * sin(t * 5);
    hoop3(x0 + m.tx, y0 + m.ty, 0.5, 3.4 + grow, 0.28, "#ffe04a", NEON);
    return off;
}

fn packet(x: f64, y: f64, big: bool) {
    if big {
        shape3(ROUND, x, y, 2.4, 6.4, 4.4, 4.0, "#ffd23f", NEON);
    } else {
        shape3(BALL, x, y, 1.6, 1.5, 1.5, 1.5, "#8fc8ff", NEON);
    }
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

    scene3(time, 0.0 + 0.02 * sin(time * 0.4), 1.12, 0.95, "#2a3566", "#4a63a0", 80, 46, 0, 420);
    shape3(BLOCK, 80, 40, -8, 420, 300, 4, "#3a4a80", GRAIN);
    screen(ma, mb, 1, false, time);
    let off = screen(mb, ma, 83, true, time);
    let same = checksum(ma) == checksum(mb);

    // The line between the two machines: one cable each way. Every turn each side sends a tiny
    // packet. A command makes it a bigger, golden one.
    for k in 2 {
        let y = 55 + k * 7.0;
        rod3(26, y, 0, 134, y, 0, 0.8, "#0d1226");
        rod3(26, y, 0, 26, 46, 0, 0.8, "#0d1226");
        rod3(134, y, 0, 134, 46, 0, 0.8, "#0d1226");
        rod3(26, y, 0.8, 134, y, 0.8, 0.16, if waiting { "#ff5266" } else { "#4b69b5" }, NEON);
    }
    for m in TURNS + 1 {
        let age = (t - starts[m]) / lag;
        if age >= 0 && age < 1 {
            packet(26 + 108 * age, 55, false);
            packet(134 - 108 * age, 62, false);
        }
    }
    var pending = false;
    for c in SCRIPT {
        let age = (t - starts[c.turn]) / lag;
        if age >= 0 && age < 1 { packet(26 + 108 * age, 55, true); }
        // Between being given and running, the command waits for its turn.
        if t >= starts[c.turn] && n < c.turn + LEAD {
            pending = true;
            for k in 2 {
                // A flag stands where the army will go, on both machines.
                let x = c.x + 1 + k * 82.0;
                if k == 1 && age < 1 { continue; }
                rod3(x, c.y, 0, x, c.y, 11, 0.35, "#fff1c4");
                shape3(BLOCK, x + 2.6, c.y, 9.2, 5, 0.3, 3.4, "#ffd23f", NEON);
            }
        }
    }
    finish3();

    label3("PLAYER A", 39, 49.2, 0.2, 3.6, "#dfe6ff");
    label3("PLAYER B", 121, 49.2, 0.2, 3.6, "#dfe6ff");
    opacity(0.88);
    round_rect(3, 69, 154, 28, 2.4, "#0c1124");
    opacity(1);
    label("turn", 7, 72, "#93a0c8", 3.6);
    label_number(n as f64, 0, 25, 71.6, WHITE, 4.2, 2.0);
    if waiting {
        label("waiting for packets", 80, 71.8, "#ff7a86", 4.0, 1.0);
    } else if pending {
        label("command waits two turns", 80, 71.8, "#ffd23f", 4.0, 1.0);
    }
    if same {
        label("in sync", 153, 71.6, "#6ff0b0", 4.4, 2.0);
    } else {
        label_number(off as f64, 0, 128, 71.8, "#ff5266", 4.0, 2.0);
        label("differ", 153, 71.8, "#ff5266", 4.0, 2.0);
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
    label("commands only", 7, 79, "#6ff0b0", 3.4);
    label_number(lock_bytes as f64, 0, 140, 79, "#6ff0b0", 3.4, 2.0);
    label("bytes", 142, 79, "#6ff0b0", 3.4);
    round_rect(7, 83.6, 146, 2, 1, "#212a4a");
    round_rect(7, 83.6, max(1.4, 146.0 * lock_bytes / pos_bytes), 2, 1, "#6ff0b0");
    label("every unit's position", 7, 87.4, "#ff9d5c", 3.4);
    label_number(pos_bytes as f64, 0, 140, 87.4, "#ff9d5c", 3.4, 2.0);
    label("bytes", 142, 87.4, "#ff9d5c", 3.4);
    round_rect(7, 92, 146, 2, 1, "#ff9d5c");
    // A 28.8k modem moves about 3600 bytes a second: the positions would need 20000.
    let limit = 146.0 * 3600.0 / 20000.0;
    rect(7 + limit - 0.4, 91, 0.8, 4, WHITE);
    label("a 28.8k modem carries this much", 7 + limit + 2, 94.6, WHITE, 2.2);
}
