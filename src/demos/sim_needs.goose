namespace sim_needs_lesson;
import stage;
import std;
import math;

// Nobody scripts these two people. Each has five needs that run down over time. Every object in
// the house advertises how much of each need it would fill. When a person is free, they score
// every object and walk to the best one:
//     score = sum of (how low the need is  x  what the object advertises)  -  distance penalty

let NEEDS = 5;
let OBJECTS = 6;
let LOOP = 30.0;
let RATE = 120.0;            // steps per second: the house runs a little fast so the story fits the loop
let TICK = 1.0 / 60.0;
let SPEED = 0.55;            // distance walked per tick
let REACH_COST = 0.0012;     // score lost per unit of walking
let GOOD_ENOUGH = 0.05;      // below this best score a person just waits

let NEED_NAMES = ["Hunger", "Energy", "Bladder", "Hygiene", "Fun"];
let NEED_COLORS = ["#ff9a4d", "#5aa8ff", "#f2d15c", "#5fe0d0", "#e07aff"];
// How fast each need runs down, per second.
let DECAY = [0.011, 0.008, 0.013, 0.009, 0.012];

// Where each object is (bounding box) and the spot a person stands or sits to use it.
let OX = [104.0, 9.0, 10.0, 44.0, 104.0, 112.0];
let OY = [10.0, 12.0, 54.0, 74.0, 80.0, 54.0];
let OW = [12.0, 20.0, 8.0, 14.0, 30.0, 20.0];
let OH = [10.0, 32.0, 10.0, 16.0, 10.0, 4.0];
let SX = [110.0, 35.0, 15.0, 51.0, 119.0, 122.0];
let SY = [28.0, 28.0, 68.0, 82.0, 84.0, 70.0];
let SEC = [2.0, 5.0, 2.0, 3.0, 3.5, 4.0];   // seconds a use takes
// What each object advertises: [hunger, energy, bladder, hygiene, fun]. A use adds this much.
let ADVERT = [0.55, 0.0, 0.0, 0.0, 0.0,
              0.0, 1.0, 0.0, 0.0, 0.0,
              0.0, 0.0, 1.0, 0.0, 0.0,
              0.0, 0.0, 0.0, 1.0, 0.0,
              0.0, 0.30, 0.0, 0.0, 0.55,
              0.0, 0.0, 0.0, 0.0, 0.95];
// Where the label with each object's score goes.
let LX = [110.0, 19.0, 14.0, 51.0, 119.0, 122.0];
let LY = [21.5, 45.5, 65.5, 69.0, 75.0, 59.0];

let PERSON = ["#5aa8ff", "#ff9a5a"];
let FOCUS = ["#9fd0ff", "#ffc9a3"];

var level: f64[10] = [0.0; 10];      // person * 5 + need; 1 is full, 0 is empty
var px_: f64[2] = [0.0; 2];
var py_: f64[2] = [0.0; 2];
var state: i64[2] = [0; 2];          // 0 free, 1 walking, 2 using
var goal: i64[2] = [-1; 2];
var timer: i64[2] = [0; 2];
var wx: f64[12] = [0.0; 12];         // waypoints: person * 6 + step
var wy: f64[12] = [0.0; 12];
var wn: i64[2] = [0; 2];
var wi: i64[2] = [0; 2];
var busy: i64[6] = [-1; 6];          // who is using or heading for each object
var board: f64[6] = [0.0; 6];        // scores from the latest decision
var board_owner = -1;

var rt_x: f64[6] = [0.0; 6];         // scratch route
var rt_y: f64[6] = [0.0; 6];
var seed = 1;
var ticks = 0;
var last_time = -1.0;

fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

// ---- the house: four rooms around a hall, doors at y = 28 and y = 72 ----

fn room_of(x: f64, y: f64) -> i64 {
    if x < 62.0 { return if y < 50.0 { 1 } else { 2 }; }
    if x > 98.0 { return if y < 50.0 { 3 } else { 4 }; }
    return 0;
}
fn door_y(room: i64) -> f64 { if room == 1 || room == 3 { 28.0 } else { 72.0 } }
fn door_x(room: i64) -> f64 { if room <= 2 { 62.0 } else { 98.0 } }
fn mouth_x(room: i64) -> f64 { if room <= 2 { 70.0 } else { 90.0 } }

// Fill the scratch route from one spot to another: out through the door, across the hall, in
// through the other door. Returns how many points it holds.
fn build_route(sx: f64, sy: f64, tx: f64, ty: f64) -> i64 {
    let a = room_of(sx, sy);
    let b = room_of(tx, ty);
    var n = 0;
    if a != b {
        if a != 0 {
            rt_x[n] = door_x(a); rt_y[n] = door_y(a); n = n + 1;
            rt_x[n] = mouth_x(a); rt_y[n] = door_y(a); n = n + 1;
        }
        if b != 0 {
            rt_x[n] = mouth_x(b); rt_y[n] = door_y(b); n = n + 1;
            rt_x[n] = door_x(b); rt_y[n] = door_y(b); n = n + 1;
        }
    }
    rt_x[n] = tx; rt_y[n] = ty; n = n + 1;
    return n;
}

fn route_length(sx: f64, sy: f64, n: i64) -> f64 {
    var x = sx;
    var y = sy;
    var total = 0.0;
    for i in n {
        total = total + hypot(rt_x[i] - x, rt_y[i] - y);
        x = rt_x[i];
        y = rt_y[i];
    }
    return total;
}

// ---- deciding ----

fn score(p: i64, o: i64) -> f64 {
    var gain = 0.0;
    for n in NEEDS {
        let low = 1.0 - level[p * NEEDS + n];
        // Squared, so a need that is nearly empty shouts over one that is only half full.
        gain = gain + low * low * ADVERT[o * NEEDS + n];
    }
    let n = build_route(px_[p], py_[p], SX[o], SY[o]);
    return gain - route_length(px_[p], py_[p], n) * REACH_COST;
}

fn choose(p: i64, smart: bool) {
    var best = -1;
    var best_score = -1000.0;
    for o in OBJECTS {
        board[o] = score(p, o);
        if busy[o] >= 0 { continue; }
        // Random choice ignores the numbers; it only needs a free object.
        let s = if smart { board[o] } else { rnd() };
        if s > best_score { best_score = s; best = o; }
    }
    board_owner = p;
    if best < 0 || (smart && best_score < GOOD_ENOUGH) {
        timer[p] = 40;     // nothing worth doing: wait a moment and look again
        return;
    }
    goal[p] = best;
    busy[best] = p;
    let n = build_route(px_[p], py_[p], SX[best], SY[best]);
    for i in n { wx[p * 6 + i] = rt_x[i]; wy[p * 6 + i] = rt_y[i]; }
    wn[p] = n;
    wi[p] = 0;
    state[p] = 1;
}

// ---- stepping ----

fn restart() {
    // Everyone starts a bit hungry, tired or bored, in different ways.
    let a = [0.45, 0.75, 0.30, 0.65, 0.50];
    let b = [0.30, 0.45, 0.60, 0.40, 0.70];
    for n in NEEDS { level[n] = a[n]; level[NEEDS + n] = b[n]; }
    px_[0] = 78.0; py_[0] = 44.0;
    px_[1] = 84.0; py_[1] = 60.0;
    for p in 2 { state[p] = 0; goal[p] = -1; timer[p] = p * 20; wn[p] = 0; wi[p] = 0; }
    for o in OBJECTS { busy[o] = -1; board[o] = 0.0; }
    board_owner = -1;
    seed = 7;
    ticks = 0;
}

fn sim_tick(smart: bool, decay: f64) {
    for p in 2 {
        let rate = decay * (if p == 0 { 1.0 } else { 1.15 });
        for n in NEEDS {
            level[p * NEEDS + n] = max(0.0, level[p * NEEDS + n] - DECAY[n] * rate * TICK);
        }
        if state[p] == 0 {
            if timer[p] > 0 { timer[p] = timer[p] - 1; } else { choose(p, smart); }
        } else if state[p] == 1 {
            let i = wi[p];
            let tx = wx[p * 6 + i];
            let ty = wy[p * 6 + i];
            let d = hypot(tx - px_[p], ty - py_[p]);
            if d <= SPEED {
                px_[p] = tx; py_[p] = ty;
                wi[p] = i + 1;
                if wi[p] >= wn[p] { state[p] = 2; timer[p] = (SEC[goal[p]] * 60.0) as i64; }
            } else {
                px_[p] = px_[p] + (tx - px_[p]) / d * SPEED;
                py_[p] = py_[p] + (ty - py_[p]) / d * SPEED;
            }
        } else {
            // Using the object: its advert is paid out evenly over the time the use takes.
            let o = goal[p];
            let total = SEC[o] * 60.0;
            for n in NEEDS {
                let k = p * NEEDS + n;
                level[k] = min(1.0, level[k] + ADVERT[o * NEEDS + n] / total);
            }
            timer[p] = timer[p] - 1;
            if timer[p] <= 0 { busy[o] = -1; goal[p] = -1; state[p] = 0; timer[p] = 6; }
        }
    }
    ticks = ticks + 1;
}

// ---- drawing ----

fn draw_room() {
    rect(0, 0, W, H, "#0c1119");
    rect(3, 3, 154, 94, "#566178");
    rect(5, 5, 150, 90, "#1c2231");                       // hall
    rect(5, 5, 57, 45, "#2c2740");                         // bedroom
    rect(5, 52, 57, 43, "#1d3342");                        // bathroom
    rect(98, 5, 57, 45, "#3a2d24");                        // kitchen
    rect(98, 52, 57, 43, "#273248");                       // living room
    // Tiles on the bathroom floor.
    for y in 0..6 { for x in 0..8 { if (x + y) % 2 == 0 { rect(5 + x * 7.2, 52 + y * 7.2, 7.2, 7.2, "#214052"); } } }
    // Walls with a door gap at y 24..32 and y 68..76.
    for side in 2 {
        let x = if side == 0 { 61.0 } else { 97.0 };
        rect(x, 5, 2, 19, "#566178");
        rect(x, 32, 2, 36, "#566178");
        rect(x, 76, 2, 19, "#566178");
    }
    rect(5, 49.5, 57, 2, "#566178");
    rect(98, 49.5, 57, 2, "#566178");
    rect(66, 40, 28, 20, "#232b3e");                       // a rug
    rect(68, 42, 24, 16, "#2a3450");
}

fn draw_objects() {
    // Fridge
    rect(104, 10, 12, 10, "#c9d3e6"); rect(104, 14.6, 12, 0.8, "#8794ad"); rect(114, 11, 1, 2, "#8794ad");
    // Bed
    rect(9, 12, 20, 32, "#6d5aa8"); rect(9, 12, 20, 9, "#e6e0f5"); rect(11, 14, 7, 5, "#fff7ff"); rect(20, 14, 7, 5, "#fff7ff");
    rect(9, 26, 20, 18, "#8570c6");
    // Toilet
    rect(10, 54, 8, 4, "#e6eef7"); ell(14, 61, 3.8, 3.3, "#e6eef7"); ell(14, 61, 2.5, 2.1, "#9fb6c9");
    // Shower
    rect(44, 74, 14, 16, "#b7d7e8"); rect(45, 75, 12, 14, "#8fc2dc"); ell(51, 78, 1.6, 1.6, "#e6eef7");
    // Sofa
    rect(104, 80, 30, 10, "#a85a6a"); rect(104, 80, 30, 3, "#8a4555"); rect(105, 84, 13, 5, "#c27181"); rect(119, 84, 14, 5, "#c27181");
    // TV on its stand
    rect(112, 54, 20, 4, "#10141c"); rect(113, 54.6, 18, 2.4, "#6fb4ff");
    // Dining table and chairs: just furniture, nobody advertises it.
    rect(124, 22, 22, 12, "#8a6a4a"); rect(127, 36, 5, 4, "#6a5038"); rect(138, 36, 5, 4, "#6a5038");
    rect(127, 16, 5, 4, "#6a5038"); rect(138, 16, 5, 4, "#6a5038");
}

fn emptiest_need(p: i64) -> f64 {
    var low = 1.0;
    for n in NEEDS { low = min(low, level[p * NEEDS + n]); }
    return low;
}

fn draw_person(p: i64, time: f64) {
    let x = px_[p];
    let y = py_[p];
    let low = emptiest_need(p);
    let mood = if low > 0.35 { "#5fe0a0" } else if low > 0.15 { "#f2d15c" } else { "#ff4d5e" };
    ell(x, y + 2.2, 3.4, 1.6, "rgba(0,0,0,0.35)");
    ring(x, y, 4.2, mood);
    ell(x, y, 3.0, 3.0, PERSON[p]);
    ell(x - 0.8, y - 0.9, 1.3, 1.3, FOCUS[p]);
    if state[p] == 2 {
        let pulse = 4.6 + 1.2 * sin(time * 9.0);
        ring(x, y, pulse, FOCUS[p]);
    }
    // Need bars over the head, in the same colours as the legend.
    let bx = x - 6.5;
    let by = y - 17.0;
    rect(bx - 0.8, by - 0.8, 14.6, 10.6, "rgba(8,10,16,0.8)");
    for n in NEEDS {
        let v = level[p * NEEDS + n];
        let cx = bx + n * 2.8;
        rect(cx, by, 2.0, 9.0, "#2a3246");
        let col = if v < 0.2 && ((time * 5.0) as i64) % 2 == 0 { "#ff4d5e" } else { NEED_COLORS[n] };
        rect(cx, by + 9.0 * (1.0 - v), 2.0, 9.0 * v, col);
    }
}

export "sim-needs" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let t = time % LOOP;
    if last_time < 0.0 || t < last_time || t - last_time > 0.5 { restart(); }
    last_time = t;
    let smart = toggle("smart");
    let decay = number_control("decay", 1.0);
    let target = floor(t * RATE) as i64;
    while ticks < target { sim_tick(smart, decay); }

    draw_room();
    draw_objects();
    // Where each person is headed.
    for p in 2 {
        if state[p] == 0 { continue; }
        let o = goal[p];
        let c = PERSON[p];
        rect(OX[o] - 1.0, OY[o] - 1.0, OW[o] + 2.0, 0.8, c);
        rect(OX[o] - 1.0, OY[o] + OH[o] + 0.2, OW[o] + 2.0, 0.8, c);
        rect(OX[o] - 1.0, OY[o] - 1.0, 0.8, OH[o] + 2.0, c);
        rect(OX[o] + OW[o] + 0.2, OY[o] - 1.0, 0.8, OH[o] + 2.0, c);
        if state[p] == 1 {
            var x = px_[p];
            var y = py_[p];
            for i in wi[p]..wn[p] {
                line(x, y, wx[p * 6 + i], wy[p * 6 + i], c, 1.2, 1.2);
                x = wx[p * 6 + i];
                y = wy[p * 6 + i];
            }
        }
    }
    // The scores behind the latest decision, in the colour of the one who made it.
    if board_owner >= 0 && smart {
        for o in OBJECTS {
            label_number(max(0.0, board[o]) * 100.0, 0, LX[o], LY[o], PERSON[board_owner], 3.4, 1);
        }
    }
    for p in 2 { draw_person(p, time); }

    // Legend for the bars, and the emptiest need of each person: what the trick is for.
    label(if smart { "BEST SCORE" } else { "RANDOM" }, 80, 6, if smart { "#5fe0a0" } else { "#ff4d5e" }, 3.8, 1);
    for n in NEEDS { label(NEED_NAMES[n], 72, 12.0 + n * 4.6, NEED_COLORS[n], 3.4); }
    label("Emptiest need", 80, 77, "#8fa3bd", 3.4, 1);
    for p in 2 {
        rect(67, 83.0 + p * 5.0, 26, 3, "#2a3246");
        rect(67, 83.0 + p * 5.0, 26.0 * emptiest_need(p), 3, PERSON[p]);
    }
}
