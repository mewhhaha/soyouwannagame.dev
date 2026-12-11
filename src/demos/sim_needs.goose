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

// Aligned directly with the 3D Blender suburban house interior (sims-house.webp):
// 0 Fridge (NE kitchen), 1 Bed (NW bedroom), 2 Toilet (SW bathroom), 3 Tub (SW bathroom),
// 4 Sofa (SE living room), 5 TV (SE living room).
let OX = [135.0, 11.0, 10.0, 8.0, 105.0, 109.0];
let OY = [7.0, 10.0, 59.0, 80.0, 77.0, 54.0];
let OW = [14.0, 34.0, 9.0, 22.0, 34.0, 26.0];
let OH = [14.0, 24.0, 10.0, 12.0, 11.0, 7.0];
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
let LY = [22.5, 36.5, 71.0, 73.5, 89.5, 48.0];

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

// Iconic rotating 3D faceted Sims Plumbob diamond floating cleanly overhead!
fn draw_plumbob(x: f64, y: f64, mood_val: f64, time: f64, phase: f64) {
    let bob = sin(time * 3.8 + phase) * 0.9;
    let cy = y + bob;
    let spin = cos(time * 3.0 + phase);     // -1 .. 1 shifts inner facet edge horizontally for 3D spin!

    // Plumbob color palette shifts emerald -> amber -> crimson with mood.
    var dark = "#128f42";
    var mid = "#2ee86c";
    var bright = "#9effb8";
    var glow_c = "rgba(46,232,108,0.45)";
    if mood_val <= 0.35 && mood_val > 0.16 {
        dark = "#b88a14";
        mid = "#ffd43b";
        bright = "#fff4a8";
        glow_c = "rgba(255,212,59,0.45)";
    } else if mood_val <= 0.16 {
        dark = "#9e1424";
        mid = "#ff3648";
        bright = "#ff9ea8";
        glow_c = "rgba(255,54,72,0.50)";
    }

    additive(true);
    radial_glow(x, cy, 5.2, glow_c, "rgba(0,0,0,0.0)");
    additive(false);

    // Crisp dark crystal silhouette backing.
    let rx = 2.6;
    let ry = 4.2;
    quad(x, cy - ry - 0.5, x + rx + 0.5, cy, x, cy + ry + 0.5, x - rx - 0.5, cy, "rgba(8,14,12,0.75)");

    // 4 faceted 3D rotating octahedron faces!
    let mx = x + spin * rx * 0.65;
    // Left top & bottom facets
    tri(x, cy - ry, x - rx, cy, mx, cy, if spin > 0 { bright } else { mid });
    tri(x, cy + ry, x - rx, cy, mx, cy, if spin > 0 { mid } else { dark });
    // Right top & bottom facets
    tri(x, cy - ry, mx, cy, x + rx, cy, if spin > 0 { mid } else { bright });
    tri(x, cy + ry, mx, cy, x + rx, cy, if spin > 0 { dark } else { mid });

    // Razor-crisp bright crystal center ridge highlight.
    line_w(x, cy - ry + 0.3, mx, cy, "rgba(255,255,255,0.72)", 0.45);
    line_w(x - rx + 0.3, cy, x + rx - 0.3, cy, "rgba(255,255,255,0.38)", 0.35);
}

// Cute animated Sim walking between furniture + floating emerald Plumbob + crisp motive strip.
fn draw_person(p: i64, time: f64) {
    let x = px_[p];
    let y = py_[p];
    let low = emptiest_need(p);
    let walking = state[p] == 1;
    let step_sway = if walking { sin(stride_[p] * 0.65) * 1.4 } else { 0.0 };

    // Contact shadow + active interaction ring pulse.
    ell(x + 0.7, y + 1.4, 3.8, 2.2, "rgba(0,0,0,0.44)");
    if state[p] == 2 {
        let pulse = 4.8 + 1.4 * sin(time * 8.0);
        additive(true);
        radial_glow(x, y, 7.5, "rgba(130,255,190,0.28)", "rgba(0,0,0,0.0)");
        additive(false);
        ring_w(x, y, pulse, FOCUS[p], 0.75);
    }

    // Top-down cute Sim body oriented cleanly along movement direction.
    save();
    translate(x, y);
    rotate(face_[p]);
    // Animated stepping shoes peeking out while walking.
    if walking {
        ell(step_sway, -1.6, 1.3, 0.9, "#2d2830");
        ell(-step_sway, 1.6, 1.3, 0.9, "#2d2830");
    }
    // Cute sweater shoulders & swinging hands.
    ell(step_sway * 0.5, -2.6, 1.0, 0.9, "#f5cfa8");
    ell(-step_sway * 0.5, 2.6, 1.0, 0.9, "#f5cfa8");
    ell(-0.3, 0, 2.4, 3.2, "#1c2430");
    ell(-0.1, 0, 2.0, 2.7, PERSON[p]);
    ell(0.1, 0, 1.2, 1.8, FOCUS[p]);
    // Cute head & hair style (brown hair on Sim 0, dark bob on Sim 1).
    ell(0.5, 0, 1.95, 1.95, "#ffdcb8");
    arc_fill(0.2, 0, 2.05, 1.25, 2.0 * PI - 1.25, if p == 0 { "#4d3222" } else { "#2b1d28" });
    restore();

    // Iconic rotating Plumbob floating cleanly above the Sim!
    let plumb_y = max(7.5, y - 9.8);
    draw_plumbob(x, plumb_y, low, time, p * 1.9);

    // Compact crisp motive bars tucked neatly beside the Sim (clamped cleanly inside frame).
    let bx = clamp(x + 5.2, 5.0, 138.0);
    let by = clamp(y - 10.5, 5.5, 84.0);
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

// Cozy subtle life touches on the 3D Blender furniture (active TV glow, subtle object labels).
fn draw_house_life(time: f64) {
    // Living room TV screen glows with animated blue-violet broadcast light when someone watches!
    if busy[5] >= 0 && state[busy[5]] == 2 {
        let flicker = 0.78 + 0.22 * sin(time * 14.0);
        additive(true);
        radial_glow(122, 60, 14.0 * flicker, "rgba(92,188,255,0.44)", "rgba(40,120,255,0.0)");
        rect(112, 58.5, 20, 2.2, "#a8e0ff");
        additive(false);
    } else {
        rect(113, 58.6, 18, 1.4, "#243b54");
    }

    // Subtle crisp dark micro-tags on the 6 interactive objects so newcomers read the house instantly.
    let olabels = ["FRIDGE", "BED", "TOILET", "TUB", "SOFA", "TV"];
    for o in OBJECTS {
        let cx = OX[o] + OW[o] * 0.5;
        let cy = OY[o] + OH[o] * 0.5;
        let pw = (olabels[o].len as f64) * 2.4 + 4.0;
        round_rect(cx - pw * 0.5, cy - 2.3, pw, 4.6, 1.2, "rgba(10,14,20,0.68)");
        label(olabels[o], cx, cy - 1.5, "#e6edf7", 2.9, 1);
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

    // Cozy 3D top-down suburban house interior (Blender diorama)!
    draw_image("blender/sims-house.webp", 0, 0, W, H);
    draw_house_life(time);

    // Highlight targeted objects & walking paths.
    for p in 2 {
        if state[p] == 0 { continue; }
        let o = goal[p];
        let c = PERSON[p];
        // Glowing highlight bracket around the chosen furniture piece.
        round_rect(OX[o] - 1.2, OY[o] - 1.2, OW[o] + 2.4, OH[o] + 2.4, 1.8, "rgba(255,255,255,0.06)");
        box(OX[o] - 1.0, OY[o] - 1.0, OW[o] + 2.0, OH[o] + 2.0, c);
        if state[p] == 1 {
            var x = px_[p];
            var y = py_[p];
            for i in wi[p]..wn[p] {
                line_w(x, y, wx[p * 8 + i], wy[p * 8 + i], c, 0.85, 1.8, 1.8);
                x = wx[p * 8 + i];
                y = wy[p * 8 + i];
            }
        }
    }

    // Crisp utility score pills for the latest decision!
    if board_owner >= 0 && smart {
        for o in OBJECTS {
            let val = max(0.0, board[o]) * 100.0;
            let best_mark = goal[board_owner] == o;
            round_rect(LX[o] - 6.8, LY[o] - 0.8, 13.6, 5.2, 1.3,
                       if best_mark { "rgba(12,34,26,0.92)" } else { "rgba(10,14,22,0.84)" });
            box(LX[o] - 6.6, LY[o] - 0.6, 13.2, 4.8, if best_mark { "#3ef58a" } else { PERSON[board_owner] });
            label_number(val, 0, LX[o], LY[o] + 0.1, if best_mark { "#8effbe" } else { FOCUS[board_owner] }, 3.4, 1);
        }
    }

    for p in 2 { draw_person(p, time); }

    // Top-center Sims Legend card cleanly nestled in the central hardwood hall.
    round_rect(59.0, 4.5, 38.0, 29.0, 2.2, "rgba(9,14,22,0.86)");
    box(59.2, 4.7, 37.6, 28.6, if smart { "rgba(46,232,108,0.55)" } else { "rgba(255,77,94,0.55)" });
    label(if smart { "BEST SCORE" } else { "RANDOM" }, 78.0, 6.4, if smart { "#4ef28a" } else { "#ff6b7a" }, 3.6, 1);
    for n in NEEDS {
        let ny = 11.8 + n * 4.2;
        ell(63.2, ny + 1.4, 1.2, 1.2, NEED_COLORS[n]);
        label(NEED_NAMES[n], 66.2, ny, NEED_COLORS[n], 3.2);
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
