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

// Draw one item's cells. `lit` is a hand-drawn bevel so the shapes read as objects.
fn draw_cells(kind: i64, turn: i64, ox: f64, oy: f64, cell: f64, alpha: f64) {
    shape(kind, turn);
    opacity(alpha);
    for k in cn {
        let x = ox + cx[k] * cell;
        let y = oy + cy[k] * cell;
        rect(x + 0.4, y + 0.4, cell - 0.8, cell - 0.8, tint(kind));
        rect(x + 0.4, y + 0.4, cell - 0.8, cell * 0.18, WHITE);
        rect(x + 0.4, y + cell - 0.4 - cell * 0.15, cell - 0.8, cell * 0.15, "#00000055");
    }
    opacity(1);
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
    var placed = 0;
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
                placed += 1;
            } else {
                left_out += 1;
            }
            pi[i] = 1;
        }
    }
    // The attempt on show: it is checked against the case as it stands before this item.
    var free_cells = 0;
    for i in 48 { if occ[i] == 0 { free_cells += 1; } }

    draw_image("bg/hull.webp");
    opacity(0.7);
    rect(0, 0, 160, 100, "#0a0b16");
    opacity(1);

    // The case.
    rect(CX - 4, CY - 4, W * CELL + 8, H * CELL + 8, "#5a3a2a");
    rect(CX - 2.5, CY - 2.5, W * CELL + 5, H * CELL + 5, "#2a1c18");
    rect(CX, CY, W * CELL, H * CELL, "#15131f");
    for x in W + 1 { line(CX + x * CELL, CY, CX + x * CELL, CY + H * CELL, "#2a2740"); }
    for y in H + 1 { line(CX, CY + y * CELL, CX + W * CELL, CY + y * CELL, "#2a2740"); }
    for i in COUNT {
        if pi[i] == 1 && it_fit[i] {
            let last = it_first[i] + it_count[i] - 1;
            let pop = if i == cur && busy { clamp(1.0 - (age - it_dur[i]) / PLACE, 0.0, 1.0) } else { 0.0 };
            draw_cells(ORDER[i], t_turn[last], CX + t_x[last] * CELL, CY + t_y[last] * CELL, CELL, 1.0);
            if pop > 0 {
                shape(ORDER[i], t_turn[last]);
                opacity(pop * 0.8);
                for k in cn {
                    rect(CX + (t_x[last] + cx[k]) * CELL, CY + (t_y[last] + cy[k]) * CELL, CELL, CELL, WHITE);
                }
                opacity(1);
            }
        }
    }

    // The attempt: a ghost over the case, with a mark on every cell it checks.
    var status = "";
    var status_colour = WHITE;
    var shown_turn = 0;
    if trying {
        let j = it_first[cur] + min(it_count[cur] - 1, floor(age / it_dur[cur] * it_count[cur]) as i64);
        let turn = t_turn[j];
        shown_turn = turn;
        let ax = t_x[j];
        let ay = t_y[j];
        shape(ORDER[cur], turn);
        var all_free = true;
        for k in cn {
            if !free_here(ax + cx[k], ay + cy[k]) { all_free = false; }
        }
        draw_cells(ORDER[cur], turn, CX + ax * CELL, CY + ay * CELL, CELL, 0.55);
        for k in cn {
            let x = CX + (ax + cx[k]) * CELL + CELL / 2;
            let y = CY + (ay + cy[k]) * CELL + CELL / 2;
            let good = free_here(ax + cx[k], ay + cy[k]);
            ell(x, y, 2.2, 2.2, if good { MOSS } else { RED });
            ell(x, y, 1.0, 1.0, if good { "#d9ffe9" } else { "#ffd0d4" });
        }
        status = if all_free { "all cells free: place it" } else { "a cell is taken: next spot" };
        status_colour = if all_free { MOSS } else { RED };
    } else if finished {
        status = if left_out == 0 { "everything fits" } else { "packed, some items left out" };
        status_colour = if left_out == 0 { MOSS } else { GOLD };
    } else if !it_fit[cur] {
        status = "no room in any turn: left out";
        status_colour = RED;
    } else {
        status = "placed";
        status_colour = MOSS;
    }

    // The shelf: items waiting, the one in hand, the ones left behind.
    for i in COUNT {
        let x = shelf_x(i);
        let y = shelf_y(i);
        if pi[i] == 1 && it_fit[i] {
            // In the case: leave a faint outline.
            draw_cells(ORDER[i], 0, x, y, 5.0, 0.16);
        } else if pi[i] == 1 {
            draw_cells(ORDER[i], 0, x, y, 5.0, 0.55);
            line(x - 1, y - 1, x + 22, y + 9, RED);
            line(x - 1, y + 9, x + 22, y - 1, RED);
        } else if i == cur && trying {
            draw_cells(ORDER[i], 0, x, y, 5.0, 1.0);
            shape(ORDER[i], 0);
            box(x - 1.5, y - 1.5, cw * 5.0 + 3, ch * 5.0 + 3, GOLD);
        } else {
            draw_cells(ORDER[i], 0, x, y, 5.0, 0.85);
        }
    }

    // Readouts.
    label("CASE", CX, 6, WHITE, 5);
    label("free cells", CX + 30, 6.4, "#9aa0c8", 4.4);
    label_number(free_cells, 0, CX + 80, 6, if free_cells == 0 { RED } else { MOSS }, 5, 2);
    label("ITEMS", 98, 6, WHITE, 5);
    label("left out", 130, 6.4, "#9aa0c8", 4.4);
    label_number(left_out, 0, 156, 6, if left_out > 0 { RED } else { MOSS }, 5, 2);
    label(status, CX, 88.5, status_colour, 4.6);
    if trying {
        label("turned", 98, 88.5, "#9aa0c8", 4.6);
        label_number(shown_turn * 90, 0, 142, 88.5, if shown_turn > 0 { GOLD } else { WHITE }, 4.6, 2);
        label("deg", 144, 88.5, "#9aa0c8", 4.6);
    }
    if !turns_ok { label("turning off", 98, 94, "#7b83b8", 3.8); }
}
