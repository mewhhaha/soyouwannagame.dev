namespace grid_inventory_lesson;
import stage;
import std;
import math;

// A grid inventory. Every item is a shape made of cells. To place one, check every cell the
// shape would cover, after any turn: each must be inside the case and empty. The packer here
// is the plainest one there is: try each turn in order, scan the case from the top left, and
// take the first place where all the cells are free. The same check is what a player's
// drag runs, once for every cell under the cursor.

let W = 8;            // case width and height in cells
let H = 6;
let CELL = 10.0;
let CX = 8.0;         // top left of the case on the stage
let CY = 20.0;
let PLACE = 0.55;     // seconds an item spends settling into place
let HOLD = 2.6;       // seconds the packed case stays up

// Six kinds of shape, up to five cells each, as x, y pairs in a 5 by 5 box. -1 marks "no cell".
let KINDS = 6;
let SX = [0, 1, 2, 3, 4,   0, 1, 0, 1, -1,   0, 1, 2, 3, -1,   1, 2, 0, 1, -1,   0, 0, 0, 1, -1,   0, 1, 2, 1, -1];
let SY = [0, 0, 0, 0, 0,   0, 0, 1, 1, -1,   0, 0, 0, 0, -1,   0, 0, 1, 1, -1,   0, 1, 2, 2, -1,   0, 0, 0, 1, -1];
// The order the items arrive in.
let COUNT = 10;
let ORDER = [0, 1, 2, 1, 2, 0, 3, 4, 4, 5];

fn tint(kind: i64) -> const u8[:] {
    if kind == 0 { return "#e0a050"; }
    if kind == 1 { return "#6fb0ff"; }
    if kind == 2 { return "#8ae2cf"; }
    if kind == 3 { return "#ff769d"; }
    if kind == 4 { return "#c0a0ff"; }
    return "#ffd447";
}

// The cells of one kind turned `turn` quarter turns, moved so the box starts at 0, 0.
var cx: i64[5] = [0; 5];
var cy: i64[5] = [0; 5];
var cn = 0;
var cw = 0;
var ch = 0;
fn shape(kind: i64, turn: i64) {
    var n = 0;
    for k in 5 {
        if SX[kind * 5 + k] >= 0 {
            var x = SX[kind * 5 + k];
            var y = SY[kind * 5 + k];
            for q in turn {
                let nx = -y;
                y = x;
                x = nx;
            }
            cx[n] = x;
            cy[n] = y;
            n += 1;
        }
    }
    var lo_x = cx[0];
    var lo_y = cy[0];
    for k in n {
        lo_x = min(lo_x, cx[k]);
        lo_y = min(lo_y, cy[k]);
    }
    cw = 0;
    ch = 0;
    for k in n {
        cx[k] = cx[k] - lo_x;
        cy[k] = cy[k] - lo_y;
        cw = max(cw, cx[k] + 1);
        ch = max(ch, cy[k] + 1);
    }
    cn = n;
}

// One bit per cell: used to skip a turn that gives the same shape as an earlier one.
fn signature() -> i64 {
    var s = 0;
    for k in cn { s = s | (1 << (cy[k] * 5 + cx[k])); }
    return s;
}

// What the packer tried, in order. Every item gets a run of attempts; the last one is the
// place it fits, unless nothing did.
let MAX_TRIES = 1700;
var t_turn: i64[1700] = [0; 1700];
var t_x: i64[1700] = [0; 1700];
var t_y: i64[1700] = [0; 1700];
var t_ok: bool[1700] = [false; 1700];
var tries = 0;
var it_first: i64[10] = [0; 10];     // where each item's attempts start
var it_count: i64[10] = [0; 10];
var it_fit: bool[10] = [false; 10];
var it_dur: f64[10] = [0.0; 10];     // seconds the item's attempts take on screen
var it_at: f64[10] = [0.0; 10];      // when the item arrives
var total = 0.0;
var packed_for = -1;                 // which setting the list was built for

// The case as it stands after the items before `upto` (and `upto` itself when `with_it`).
var occ: i64[48] = [0; 48];

fn clear_case() { for i in 48 { occ[i] = 0; } }

fn free_here(x: i64, y: i64) -> bool { return occ[y * W + x] == 0; }

// The check at the heart of it: every cell must be free.
fn fits(ax: i64, ay: i64) -> bool {
    for k in cn {
        if !free_here(ax + cx[k], ay + cy[k]) { return false; }
    }
    return true;
}

fn put(kind: i64, ax: i64, ay: i64, who: i64) {
    for k in cn { occ[(ay + cy[k]) * W + ax + cx[k]] = who + 1; }
}

// Run the whole packing once and keep the log of attempts.
fn pack(turns_ok: bool) {
    clear_case();
    tries = 0;
    var clock = 0.0;
    for i in COUNT {
        let kind = ORDER[i];
        it_first[i] = tries;
        it_fit[i] = false;
        var seen = [0; 4];
        let limit = if turns_ok { 4 } else { 1 };
        var turn = 0;
        while turn < limit && !it_fit[i] {
            shape(kind, turn);
            let sig = signature();
            var repeat = false;
            for q in turn { if seen[q] == sig { repeat = true; } }
            seen[turn] = sig;
            if !repeat {
                var ay = 0;
                while ay + ch <= H && !it_fit[i] {
                    var ax = 0;
                    while ax + cw <= W && !it_fit[i] {
                        let ok = fits(ax, ay);
                        if tries < MAX_TRIES {
                            t_turn[tries] = turn;
                            t_x[tries] = ax;
                            t_y[tries] = ay;
                            t_ok[tries] = ok;
                            tries += 1;
                        }
                        if ok {
                            put(kind, ax, ay, i);
                            it_fit[i] = true;
                        }
                        ax += 1;
                    }
                    ay += 1;
                }
            }
            turn += 1;
        }
        it_count[i] = tries - it_first[i];
        it_dur[i] = clamp(it_count[i] * 0.035, 0.3, 1.0);
        it_at[i] = clock;
        clock += it_dur[i] + PLACE;
    }
    total = clock + HOLD;
}

// ---- the things themselves ----

// Every thing is modelled on its own cells, ten units to a cell, with the first turn's shape
// centred on the origin. Turning the thing is one rotation.
fn thing(kind: i64) {
    if kind == 0 {
        // A telescope, five long.
        for i in 3 { shape3(DRUM, -14 + i * 15.0, 0, 4, 7.6 - i * 0.9, 7.6 - i * 0.9, 17, if i == 1 { "#ffcf5c" } else { "#c9793a" }, METAL, 0, 0, PI / 2); }
        for i in 4 { shape3(DRUM, -22 + i * 15.0, 0, 4, 9 - i, 9 - i, 2, "#ffe9a8", METAL, 0, 0, PI / 2); }
    } else if kind == 1 {
        // A first aid tin, two by two.
        shape3(ROUND, 0, 0, 4, 18, 18, 8, "#ffffff");
        shape3(BLOCK, 0, 0, 8, 11, 4, 1, "#ff4660");
        shape3(BLOCK, 0, 0, 8, 4, 11, 1, "#ff4660");
        shape3(ROUND, 0, 9, 4, 7, 2, 3, "#c4cde0", METAL);
    } else if kind == 2 {
        // A torch, four long.
        shape3(DRUM, -5, 0, 4, 6.4, 6.4, 24, "#2fae9b", 0, 0, 0, PI / 2);
        for i in 4 { shape3(DRUM, -13 + i * 4.0, 0, 4, 7, 7, 1.4, "#1f7f78", 0, 0, 0, PI / 2); }
        shape3(CONE, 11, 0, 4, 9.4, 9.4, 12, "#ffcf5c", METAL, 0, 0, -PI / 2);
        shape3(DRUM, 17, 0, 4, 9, 9, 2, "#fff8c8", NEON, 0, 0, PI / 2);
    } else if kind == 3 {
        // A sleeping lizard, bent like a step.
        for i in 9 {
            let u = i / 8.0;
            let d = 8.4 - 5 * abs(u - 0.45);
            shape3(ROCK, 11 - 22 * u, -5 + 10 * ease_in_out(u), 3.4, d, d, d * 0.8, if i % 2 == 0 { "#ff7fb0" } else { "#ff9cc2" });
        }
        shape3(BALL, 11.4, -5, 4, 8, 7.4, 6.4, "#ff7fb0");
        for e in 2 { shape3(BALL, 12.6, -7.4 + e * 4.8, 6.4, 2.2, 2.2, 2.2, "#ffffff"); shape3(BALL, 13.2, -7.4 + e * 4.8, 7.2, 1, 1, 1, "#2a1430"); }
    } else if kind == 4 {
        // A hockey stick, three down and one across.
        rod3(-5, -13, 3.6, -5, 9, 3.6, 2.3, "#a878f0");
        for i in 3 { shape3(DRUM, -5, -12 + i * 4.0, 3.6, 5.6, 5.6, 1.6, "#ffffff", 0, 0, PI / 2); }
        shape3(ROUND, 0.6, 10, 3.6, 17, 6.4, 5, "#8a55dc");
        shape3(BLOCK, 5, 10, 5.4, 5, 6.6, 1.8, "#ffffff");
    } else {
        // A toy drill: three across, with the handle below the middle.
        shape3(ROUND, -2, -5, 4.4, 20, 8, 7.4, "#ffd23c");
        shape3(CONE, 11.4, -5, 4.4, 5, 5, 7, "#8d97b4", METAL, 0, 0, PI / 2);
        shape3(ROUND, 0, 5, 4, 6.4, 13, 6, "#ff8a3c");
        shape3(ROUND, 0, 10, 4, 8.4, 3, 7, "#4a5276");
    }
}

// Put a thing on the table with its box starting at ox, oy.
fn draw_thing(kind: i64, turn: i64, ox: f64, oy: f64, cell: f64, z: f64) {
    shape(kind, turn);
    push3(ox + cw * cell / 2, oy + ch * cell / 2, z, turn * PI / 2, 0, 0, cell / 10);
    thing(kind);
    pop3();
}

// A felt pad in the thing's own colour under each cell it takes up.
fn pads(kind: i64, turn: i64, ox: f64, oy: f64, cell: f64, z: f64) {
    shape(kind, turn);
    for k in cn { shape3(ROUND, ox + (cx[k] + 0.5) * cell, oy + (cy[k] + 0.5) * cell, z, cell * 0.96, cell * 0.96, 1, tint(kind)); }
}

// An open suitcase on a wooden table.
fn table() {
    for i in 9 { shape3(BLOCK, 80, -22 + i * 17.0, -6, 300, 16.8, 6, if i % 2 == 0 { "#c98d58" } else { "#bf8350" }, GRAIN); }
    let mx = CX + W * CELL / 2;
    let my = CY + H * CELL / 2;
    shape3(ROUND, mx, my, -1.4, W * CELL + 11, H * CELL + 11, 4, "#8f3f34", GRAIN);
    for s in 2 {
        let side = s * 2 - 1.0;
        shape3(ROUND, mx, my + side * (H * CELL / 2 + 3), 2.6, W * CELL + 11, 5, 9, "#b5533f", GRAIN);
        shape3(ROUND, mx + side * (W * CELL / 2 + 3), my, 2.6, 5, H * CELL + 11, 9, "#b5533f", GRAIN);
        for q in 2 { shape3(ROUND, mx + side * (W * CELL / 2 + 3), my + (q * 2 - 1.0) * (H * CELL / 2 + 3), 3.4, 8, 8, 9, "#ffcf5c", METAL); }
        shape3(ROUND, mx + side * 22, my + H * CELL / 2 + 6, 3, 9, 3, 6, "#ffcf5c", METAL);
    }
    // The lid, leaning back, with stickers from old trips.
    push3(mx, CY - 7, 5, 0, -0.62);
    shape3(ROUND, 0, 0, 11, W * CELL + 11, 5, 24, "#b5533f", GRAIN);
    shape3(ROUND, 0, 2.2, 11, W * CELL + 3, 2, 18, "#f2dcb4");
    let inks = ["#3f8ff0", "#ffd23c", "#4fc47c", "#ff7fb0"];
    for i in 4 { shape3(DRUM, -30 + i * 20.0, 3.6, 11 + 3 * sin(i * 2.0), 10, 10, 0.8, inks[i], 0, 0, PI / 2); }
    pop3();
    shape3(BLOCK, mx, my, 0.4, W * CELL, H * CELL, 1.6, "#3a4468");
    for i in 48 { shape3(BLOCK, CX + (i % W + 0.5) * CELL, CY + (i / W + 0.5) * CELL, 0.9, 9.4, 9.4, 1, if (i % W + i / W) % 2 == 0 { "#55618e" } else { "#4d5884" }); }
}

fn shelf_x(i: i64) -> f64 { return 98.0 + (i % 2) * 31.0; }
fn shelf_y(i: i64) -> f64 {
    let row = i / 2;
    if row < 4 { return 16.0 + row * 12.0; }
    return 69.0;
}

export "grid-inventory" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let turns_ok = toggle("rotate");
    let setting = if turns_ok { 1 } else { 0 };
    if packed_for != setting {
        pack(turns_ok);
        packed_for = setting;
    }
    let t = time % total;

    // Which item is on the move, and how far along.
    var cur = COUNT - 1;
    for i in COUNT {
        if it_at[i] <= t { cur = i; }
    }
    let busy = t < it_at[COUNT - 1] + it_dur[COUNT - 1] + PLACE;
    let age = t - it_at[cur];
    let trying = busy && age < it_dur[cur];
    let finished = !busy;

    // Rebuild the case as it looks now: every earlier item that fitted, and this one once
    // it has landed.
    clear_case();
    var left_out = 0;
    var pi: i64[10] = [0; 10];
    for i in COUNT {
        let past = i < cur || (i == cur && !trying);
        if past {
            if it_fit[i] {
                // Replay the winning attempt to get its place.
                let last = it_first[i] + it_count[i] - 1;
                shape(ORDER[i], t_turn[last]);
                put(ORDER[i], t_x[last], t_y[last], i);
            } else {
                left_out += 1;
            }
            pi[i] = 1;
        }
    }
    // The attempt on show: it is checked against the case as it stands before this item.
    var free_cells = 0;
    for i in 48 { if occ[i] == 0 { free_cells += 1; } }

    scene3(time, 0, 1.12, 0.96, "#6f4a34", "#6f4a34", 80, 50, 0, 420);
    table();
    for i in COUNT {
        if pi[i] == 1 && it_fit[i] {
            let last = it_first[i] + it_count[i] - 1;
            let x = CX + t_x[last] * CELL;
            let y = CY + t_y[last] * CELL;
            // It drops the last little way and bounces once.
            let fall = if i == cur && busy { clamp((age - it_dur[i]) / PLACE, 0.0, 1.0) } else { 1.0 };
            let lift = if fall < 0.5 { 9 * (1 - fall * fall * 4) } else { 2.4 * sin((fall - 0.5) * 2 * PI) };
            pads(ORDER[i], t_turn[last], x, y, CELL, 1.4);
            draw_thing(ORDER[i], t_turn[last], x, y, CELL, 1.8 + max(0.0, lift));
        }
    }

    // The attempt: the thing held over the case, with a light on every cell it checks.
    var status = "";
    var plate = "rgba(40,30,70,0.92)";
    var shown_turn = 0;
    if trying {
        let j = it_first[cur] + min(it_count[cur] - 1, floor(age / it_dur[cur] * it_count[cur]) as i64);
        shown_turn = t_turn[j];
        let ax = t_x[j];
        let ay = t_y[j];
        shape(ORDER[cur], shown_turn);
        var all_free = true;
        for k in cn {
            let good = free_here(ax + cx[k], ay + cy[k]);
            if !good { all_free = false; }
            let x = CX + (ax + cx[k]) * CELL;
            let y = CY + (ay + cy[k]) * CELL;
            let c = if good { "#12e05a" } else { "#ff2040" };
            // A frame round the cell, above the thing being held.
            for s in 2 {
                shape3(BLOCK, x + 5, y + 0.9 + s * 8.2, 19, 9.6, 1.4, 1, c, NEON);
                shape3(BLOCK, x + 0.9 + s * 8.2, y + 5, 19, 1.4, 9.6, 1, c, NEON);
            }
        }
        draw_thing(ORDER[cur], shown_turn, CX + ax * CELL, CY + ay * CELL, CELL, 9);
        status = if all_free { "EVERY CELL IS FREE" } else { "A CELL IS TAKEN" };
        plate = if all_free { "rgba(18,120,74,0.94)" } else { "rgba(170,28,56,0.94)" };
    } else if finished {
        status = if left_out == 0 { "EVERYTHING FITS" } else { "SOME LEFT OUT" };
        plate = if left_out == 0 { "rgba(18,120,74,0.94)" } else { "rgba(170,28,56,0.94)" };
    } else if !it_fit[cur] {
        status = "NO ROOM ANYWHERE";
        plate = "rgba(170,28,56,0.94)";
    } else {
        status = "PLACED";
        plate = "rgba(18,120,74,0.94)";
    }

    // Beside the case: things waiting, and the ones that would not go in.
    for i in COUNT {
        let x = shelf_x(i);
        let y = shelf_y(i);
        shape(ORDER[i], 0);
        shape3(ROUND, x + 12.5, y + 5.6, -2.7, 29, if i < 8 { 11.6 } else { 17 }, 1, if pi[i] == 1 && !it_fit[i] { "#e85a6c" } else { "#e8c79a" });
        if (pi[i] == 1 && it_fit[i]) || (i == cur && trying) { continue; }
        draw_thing(ORDER[i], 0, x, y, 5.4, -2);
    }
    finish3();

    round_rect(4, 3, 80, 9.4, 3, plate);
    label(status, 44, 5.7, WHITE, 4.6, 1);
    round_rect(88, 3, 68, 9.4, 3, "rgba(40,30,70,0.92)");
    label("FREE", 92, 5.8, "#c9bff0", 4.2);
    label_number(free_cells, 0, 114, 5.4, WHITE, 5, 2);
    label("LEFT OUT", 120, 5.8, "#c9bff0", 4.2);
    label_number(left_out, 0, 152, 5.4, if left_out > 0 { "#ff8b9c" } else { WHITE }, 5, 2);
    if !turns_ok || shown_turn > 0 {
        round_rect(28, 88, 40, 9, 3, "rgba(40,30,70,0.92)");
        label(if turns_ok { "TURNED" } else { "NO TURNING" }, if turns_ok { 32.0 } else { 48.0 }, 90.5, "#ffd23c", 4.4, if turns_ok { 0.0 } else { 1.0 });
        if turns_ok { label_number(shown_turn * 90, 0, 64, 90.2, WHITE, 5, 2); }
    }
}
