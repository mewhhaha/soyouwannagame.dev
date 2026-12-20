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

// Use points beside the fridge, bed, toilet, bath, sofa and television respectively.
let SX = [131.0, 49.0, 24.0, 33.0, 122.0, 122.0];
let SY = [22.0, 24.0, 64.0, 81.0, 73.5, 65.0];
let SEC = [2.0, 5.0, 2.0, 3.0, 3.5, 4.0];   // seconds a use takes
// What each object advertises: [hunger, energy, bladder, hygiene, fun]. A use adds this much.
let ADVERT = [0.55, 0.0, 0.0, 0.0, 0.0,
              0.0, 1.0, 0.0, 0.0, 0.0,
              0.0, 0.0, 1.0, 0.0, 0.0,
              0.0, 0.0, 0.0, 1.0, 0.0,
              0.0, 0.30, 0.0, 0.0, 0.55,
              0.0, 0.0, 0.0, 0.0, 0.95];
// Clean spots for each object's score badge.
let LX = [142.0, 28.0, 15.0, 19.0, 122.0, 122.0];
let LY = [25.0, 39.0, 72.0, 95.0, 93.0, 46.0];

let PERSON = ["#4ea6ff", "#ff8c52"];
let FOCUS = ["#9ed2ff", "#ffc7a3"];

var level: f64[10] = [0.0; 10];      // person * 5 + need; 1 is full, 0 is empty
var px_: f64[2] = [0.0; 2];
var py_: f64[2] = [0.0; 2];
var stride_: f64[2] = [0.0; 2];
var face_: f64[2] = [0.0; 2];
var state: i64[2] = [0; 2];          // 0 free, 1 walking, 2 using
var goal: i64[2] = [-1; 2];
var timer: i64[2] = [0; 2];
var wx: f64[16] = [0.0; 16];         // waypoints: person * 8 + step
var wy: f64[16] = [0.0; 16];
var wn: i64[2] = [0; 2];
var wi: i64[2] = [0; 2];
var busy: i64[6] = [-1; 6];          // who is using or heading for each object
var board: f64[6] = [0.0; 6];        // scores from the latest decision
var board_owner = -1;

var rt_x: f64[8] = [0.0; 8];         // scratch route
var rt_y: f64[8] = [0.0; 8];
var seed = 1;
var ticks = 0;
var last_time = -1.0;

fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

// ---- the 3D house layout: 4 rooms opening cleanly into the central hall ----

fn room_of(x: f64, y: f64) -> i64 {
    if x < 57.0 { return if y < 50.0 { 1 } else { 2 }; }
    if x > 98.0 { return if y < 48.0 { 3 } else { 4 }; }
    return 0;
}
fn door_x(room: i64) -> f64 {
    if room == 1 { return 57.0; }
    if room == 2 { return 50.0; }
    if room == 3 { return 107.0; }
    return 97.0;
}
fn door_y(room: i64) -> f64 {
    if room == 1 { return 28.0; }
    if room == 2 { return 58.0; }
    if room == 3 { return 48.0; }
    return 68.0;
}
fn mouth_x(room: i64) -> f64 {
    if room == 1 { return 67.0; }
    if room == 2 { return 64.0; }
    if room == 3 { return 91.0; }
    return 88.0;
}

// Fill the scratch route through the real 3D doorways without clipping walls or dining table.
fn build_route(sx: f64, sy: f64, tx: f64, ty: f64) -> i64 {
    let a = room_of(sx, sy);
    let b = room_of(tx, ty);
    var n = 0;
    if a != b {
        if a == 3 {
            rt_x[n] = 109.0; rt_y[n] = 24.0; n = n + 1;
        }
        if a != 0 {
            rt_x[n] = door_x(a); rt_y[n] = door_y(a); n = n + 1;
            rt_x[n] = mouth_x(a); rt_y[n] = door_y(a); n = n + 1;
        }
        if b != 0 {
            rt_x[n] = mouth_x(b); rt_y[n] = door_y(b); n = n + 1;
            rt_x[n] = door_x(b); rt_y[n] = door_y(b); n = n + 1;
        }
        if b == 3 {
            rt_x[n] = 109.0; rt_y[n] = 24.0; n = n + 1;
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
    for i in n { wx[p * 8 + i] = rt_x[i]; wy[p * 8 + i] = rt_y[i]; }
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
    px_[0] = 74.0; py_[0] = 44.0;
    px_[1] = 84.0; py_[1] = 60.0;
    stride_[0] = 0.0; stride_[1] = 0.0;
    face_[0] = 0.0; face_[1] = PI;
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
            let tx = wx[p * 8 + i];
            let ty = wy[p * 8 + i];
            let dx = tx - px_[p];
            let dy = ty - py_[p];
            let d = hypot(dx, dy);
            if d > 0.01 { face_[p] = atan2(dy, dx); }
            if d <= SPEED {
                px_[p] = tx; py_[p] = ty;
                stride_[p] += d;
                wi[p] = i + 1;
                if wi[p] >= wn[p] { state[p] = 2; timer[p] = (SEC[goal[p]] * 60.0) as i64; }
            } else {
                px_[p] = px_[p] + dx / d * SPEED;
                py_[p] = py_[p] + dy / d * SPEED;
                stride_[p] += SPEED;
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

// ---- The Sims 3D house, rotating emerald Plumbob & green-to-red motive bars ----

fn emptiest_need(p: i64) -> f64 {
    var low = 1.0;
    for n in NEEDS { low = min(low, level[p * NEEDS + n]); }
    return low;
}

// Authentic Sims green-to-yellow-to-red motive meter color ramp.
fn motive_color(v: f64) -> const u8[:] {
    if v > 0.62 { return "#2ee86c"; }
    if v > 0.40 { return "#94e84c"; }
    if v > 0.24 { return "#f5cc38"; }
    if v > 0.12 { return "#ff7b38"; }
    return "#ff3648";
}

fn resident(p: i64, time: f64) {
    let x = px_[p];
    let y = py_[p];
    let walk = state[p] == 1;
    let stride = if walk { sin(stride_[p]*0.55)*1.8 } else { 0.0 };
    if state[p] == 2 { hoop3(x, y, 0.6, 5 + sin(time*7)*0.6, 0.38, FOCUS[p], NEON); }
    push3(x, y, 0.5, face_[p] - PI/2);
    let hair = if p == 0 { "#5c2c26" } else { "#2b2235" };
    for j in 2 {
        let side = j*2 - 1;
        rod3(side, 0, 5, side, side*stride, 1, 0.95, "#313455");
        shape3(ROUND, side, side*stride + 0.4, 1, 2, 3, 1.6, WHITE);
        rod3(side*2, 0, 7, side*2.7, -side*stride, 4, 0.9, PERSON[p]);
        shape3(BALL, side*2.7, -side*stride, 4, 1.8, 1.8, 1.8, "#ffc397");
    }
    shape3(ROUND, 0, 0, 5.8, 5, 4, 5.6, PERSON[p]);
    shape3(BALL, 0, 0, 10, 6, 6, 6, "#ffc397");
    shape3(BALL, 0, -0.8, 11.6, 6.7, 6.3, 4.9, hair);
    if p == 1 { shape3(BALL, 0, -2, 13.5, 3.8, 3.8, 3.8, hair); }
    for j in 2 { shape3(BALL, j*2 - 1, 2.8, 10, 0.7, 0.65, 1, INK); }
    shape3(GEM, 0, 0, 18 + sin(time*4), 4, 4, 6, motive_color(emptiest_need(p)), METAL, time*3);
    pop3();
}

fn meters(p: i64, time: f64) {
    let x = screen3(0, px_[p], py_[p], 9);
    let y = screen3(1, px_[p], py_[p], 9);
    // Compact crisp motive bars tucked neatly beside the Sim (clamped cleanly inside frame).
    let bx = if x > 124 { x - 19 } else { x + 5 };
    let by = clamp(y - 10.5, 10.5, 84.0);
    round_rect(bx - 1.2, by - 1.2, 15.8, 11.4, 1.6, "rgba(10,14,22,0.86)");
    box(bx - 1.0, by - 1.0, 15.4, 11.0, PERSON[p]);
    for n in NEEDS {
        let v = level[p * NEEDS + n];
        let cx = bx + n * 2.8;
        round_rect(cx, by, 2.1, 9.0, 0.6, "#1f2736");
        let flash = v < 0.18 && ((time * 6.0) as i64) % 2 == 0;
        let col = if flash { "#ff3648" } else { NEED_COLORS[n] };
        let h = max(0.0, 9.0 * v);
        if h > 0.3 { rect(cx, by + 9.0 - h, 2.1, h, col); }
    }
}

fn wall(x: f64, y: f64, w: f64, h: f64, z: f64) {
    shape3(BLOCK, x, y, z/2, w, h, z, "#fff1ce");
    shape3(BLOCK, x, y, z, w + 0.4, h + 0.4, 1.1, "#89442f", GRAIN);
}

fn house(t: f64) {
    scene3(t, -0.16 + angle3(), 0.93, 0.83, "#89c9e6", "#f7e9be", 80, 50, 2, 550);
    shape3(BLOCK, 80, 50, -8, 400, 400, 6, "#79ae65", GRAIN);
    shape3(BLOCK, 80, 50, -2.5, 156, 96, 5, "#98492d", GRAIN);
    for j in 23 {
        shape3(BLOCK, 80, 6 + j*4, 0, 152, 4, 0.55, if j%3 == 0 { "#f8c283" } else { "#e7a36f" }, GRAIN);
    }
    wall(80, 3, 156, 2, 13);
    for j in 2 {
        wall(3 + 154*j, 50, 2, 94, 6);
        for k in 5 { pine3(-6 + j*172, 12 + k*20, -5, 1 + 0.4*sin(k*3.4)); }
        let x = 26 + j*96;
        shape3(BLOCK, x, 4, 8, 26, 1, 9, "#96e4ff", NEON);
        for k in 3 { shape3(BLOCK, x - 13 + k*13, 4.6, 8, 1, 1, 10, WHITE); }
    }
    wall(30, 50, 54, 2, 7);
    wall(57, 12, 2, 19, 9);
    wall(57, 42, 2, 16, 7);
    wall(57, 81, 2, 31, 5);
    wall(98, 21, 2, 37, 9);
    wall(135, 49, 42, 2, 6);
    wall(98, 85, 2, 22, 6);

    // Quilt, pillows and a pair of bedside lamps.
    shape3(BLOCK, 28, 22, 2, 35, 25, 4, "#834834", GRAIN);
    shape3(ROUND, 28, 22, 5, 34, 24, 4, WHITE);
    shape3(ROUND, 33, 22, 7, 24, 25, 4, "#8970d9");
    for j in 2 {
        shape3(ROUND, 16, 16 + j*12, 8, 7, 10, 4, "#ffefd6");
        shape3(DRUM, 9, 8 + j*30, 4, 5, 5, 8, "#ac5f44");
        shape3(CONE, 9, 8 + j*30, 10, 7, 7, 6, "#ffda79", NEON);
    }
    for j in 5 { shape3(BLOCK, 24 + j*4, 22, 9, 1, 22, 0.2, "#c8a9ff"); }
    // Fridge, counter, hob and sink.
    shape3(ROUND, 142, 14, 10, 14, 14, 20, "#58dacb");
    for j in 2 { shape3(ROUND, 138, 21, 6 + j*10, 1, 1.5, 6, WHITE); }
    shape3(BLOCK, 118, 11, 4, 32, 12, 8, "#368e8c");
    shape3(BLOCK, 118, 11, 8, 33, 13, 1, "#fff4d8");
    shape3(ROUND, 111, 11, 8.6, 10, 8, 0.8, "#6298b1", METAL);
    for j in 4 { shape3(DRUM, 123 + j%2*5, 8 + j/2*5, 8.7, 4, 4, 0.5, INK); }
    // Tiled bathroom and porcelain fixtures.
    for j in 48 {
        shape3(BLOCK, 7 + j%8*6.5, 55 + j/8*7.4, 0.3, 6.5, 7.4, 0.4,
               if (j + j/8)%2 == 0 { "#9adeea" } else { "#66b6c8" });
    }
    shape3(ROUND, 19, 86, 3, 23, 13, 6, WHITE);
    shape3(ROUND, 19, 86, 6, 20, 10, 1, "#54dbe5");
    shape3(ROUND, 14, 60, 5, 9, 4, 10, WHITE);
    shape3(BALL, 14, 65, 3, 9, 11, 6, WHITE);
    shape3(BALL, 14, 65, 5.8, 5, 6, 1, "#86bad7");
    // Living room.
    shape3(DRUM, 122, 70, 0.4, 43, 31, 0.45, "#ffcf69", GRAIN);
    shape3(ROUND, 122, 86, 6, 35, 4, 12, "#d95648");
    for j in 3 { shape3(ROUND, 111 + j*11, 81, 3, 11, 10, 6, "#ff8056"); }
    for j in 2 { shape3(ROUND, 106 + j*32, 81, 4, 4, 12, 8, "#e65c42"); }
    shape3(BLOCK, 122, 56, 2, 29, 8, 4, "#7b4335");
    shape3(BLOCK, 122, 56, 10, 23, 2, 13, INK);
    shape3(BLOCK, 122, 57, 10, 21, 0.3, 11, if busy[5] >= 0 { "#66eeff" } else { "#39507d" }, NEON);
    for j in 4 {
        let x = 46 + j%2*103;
        let y = 10 + j/2*77;
        shape3(DRUM, x, y, 2, 6, 6, 4, "#ec7945");
        for k in 5 { shape3(BALL, x + 2*sin(k*2.4), y + 2*cos(k*2.4), 7, 3, 3, 9, "#37965a", 0, k*2.4, 0.6); }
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

    house(time);
    for p in 2 {
        resident(p, time);
        if state[p] == 1 {
            var x = px_[p];
            var y = py_[p];
            for i in wi[p]..wn[p] {
                let u = wx[p*8 + i];
                let v = wy[p*8 + i];
                if hypot(u - x, v - y) > 0.1 { rod3(x, y, 0.9, u, v, 0.9, 0.6, PERSON[p], NEON); }
                x = u;
                y = v;
            }
        }
    }
    finish3();

    // Crisp utility score pills for the latest decision!
    if board_owner >= 0 && smart {
        for o in OBJECTS {
            let x = screen3(0, LX[o], LY[o], 1);
            let y = clamp(screen3(1, LX[o], LY[o], 1), 10, 94);
            let val = max(0.0, board[o]) * 100.0;
            let best_mark = goal[board_owner] == o;
            round_rect(x - 6.8, y - 0.8, 13.6, 5.2, 1.3,
                       if best_mark { "rgba(12,34,26,0.92)" } else { "rgba(10,14,22,0.84)" });
            box(x - 6.6, y - 0.6, 13.2, 4.8, if best_mark { "#3ef58a" } else { PERSON[board_owner] });
            label_number(val, 0, x, y + 0.1, if best_mark { "#8effbe" } else { FOCUS[board_owner] }, 3.4, 1);
        }
    }

    for p in 2 { meters(p, time); }

    // Keep the key above the cutaway so it never covers a doorway.
    round_rect(14, 1, 132, 7, 2, "#101929ec");
    label(if smart { "BEST SCORE" } else { "RANDOM" }, 17, 3, if smart { "#4ef28a" } else { "#ff897a" }, 3.2);
    for n in NEEDS {
        let x = 43 + n*21;
        ell(x, 4.5, 1.15, 1.15, NEED_COLORS[n]);
        label(NEED_NAMES[n], x + 2.2, 3, NEED_COLORS[n], 3.1);
    }

    // Bottom-center Sims-style green-to-red Emptiest Motive panel!
    round_rect(59.0, 74.5, 38.0, 20.0, 2.2, "rgba(9,14,22,0.88)");
    box(59.2, 74.7, 37.6, 19.6, "rgba(130,174,218,0.38)");
    label("EMPTIEST NEED", 78.0, 76.2, "#c8dcf2", 3.1, 1);
    for p in 2 {
        let low = emptiest_need(p);
        let my = 81.8 + p * 5.8;
        ell(62.8, my + 1.8, 1.5, 1.5, PERSON[p]);
        round_rect(66.0, my, 28.5, 3.6, 1.2, "#1c2432");
        let mw = 28.5 * low;
        if mw > 0.5 {
            round_rect(66.0, my, mw, 3.6, 1.2, motive_color(low));
            rect(66.5, my + 0.4, max(0.0, mw - 1.0), 0.9, "rgba(255,255,255,0.30)");
        }
        box(66.0, my, 28.5, 3.6, "rgba(255,255,255,0.18)");
    }
}
