namespace hex_grid_lesson;
import stage;
import std;
import math;

// A hex is stored as three numbers q, r, s that always add up to zero, so s is never kept.
// Neighbours, distance and straight lines then become plain arithmetic on those numbers.

let SIZE = 7.0;      // from the centre of a hex to a corner
let MAP = 5;         // the map is every hex within 5 steps of the middle one
let CX = 80.0;
let CY = 50.0;
let ROOT3 = 1.7320508;
// The six steps to a neighbour. The same six work from every hex.
let DQ = [1, 1, 0, -1, -1, 0];
let DR = [0, -1, -1, 0, 1, 1];
// The list people try in offset coordinates: right for even rows, wrong for odd ones.
let OC = [1, 0, -1, -1, -1, 0];
let OR = [0, -1, -1, 0, 1, 1];

let RINGS = ["#ffe27a", "#ffbd4f", "#ff8d5c", "#f0608a", "#b45fd0", "#7a62e0"];
let MINT = "#4dffc3";
let WRONG = "#ff3b52";
let SOFT = "#a9bad8";

fn iabs(a: i64) -> i64 { if a < 0 { -a } else { a } }

fn hex_x(q: i64, r: i64) -> f64 { CX + SIZE * ROOT3 * ((q as f64) + (r as f64) / 2.0) }
fn hex_y(r: i64) -> f64 { CY + SIZE * 1.5 * (r as f64) }

// Screen position back to the hex under it. Round all three numbers, then fix the one
// that moved the most so the sum is zero again.
fn hex_at(x: f64, y: f64) -> i64[2] {
    let fr = (y - CY) / (SIZE * 1.5);
    let fq = (x - CX) / (SIZE * ROOT3) - fr / 2.0;
    return hex_round(fq, fr);
}
fn hex_round(fq: f64, fr: f64) -> i64[2] {
    let fs = -fq - fr;
    var q = round(fq);
    var r = round(fr);
    let s = round(fs);
    let dq = abs(q - fq);
    let dr = abs(r - fr);
    let ds = abs(s - fs);
    if dq > dr && dq > ds { q = -r - s; } else if dr > ds { r = -q - s; }
    return [q as i64, r as i64];
}

// Steps between two hexes: half the sum of the three differences.
fn hex_distance(aq: i64, ar: i64, bq: i64, br: i64) -> i64 {
    let dq = bq - aq;
    let dr = br - ar;
    return (iabs(dq) + iabs(dr) + iabs(dq + dr)) / 2;
}

fn in_map(q: i64, r: i64) -> bool { hex_distance(0, 0, q, r) <= MAP }

// Offset coordinates (column, row) on a map whose odd rows are pushed right.
fn offset_col(q: i64, r: i64) -> i64 { q + (r - iabs(r % 2)) / 2 }
fn offset_q(col: i64, r: i64) -> i64 { col - (r - iabs(r % 2)) / 2 }

// ---- the picture ----
let TOP = 2.0;       // how high the land is

fn plate(q: i64, r: i64, z: f64, size: f64, tall: f64, color: const u8[:], glow: bool) {
    shape3(HEX, hex_x(q, r), hex_y(r), z, 2 * size, 2 * size, tall, color, if glow { NEON } else { 0.0 });
}
fn outline(q: i64, r: i64, z: f64, color: const u8[:]) {
    for k in 6 {
        let a = PI / 6 + k * PI / 3;
        let b = a + PI / 3;
        let s = SIZE - 0.7;
        rod3(hex_x(q, r) + s * cos(a), hex_y(r) + s * sin(a), z, hex_x(q, r) + s * cos(b), hex_y(r) + s * sin(b), z, 0.36, color, NEON);
    }
}

// What grows on a hex. It is only scenery: 0 water, 1 grass, 2 woods, 3 hills, 4 mountain, 5 farm.
fn land(q: i64, r: i64) -> i64 {
    if q == 0 && r == 0 { return 1; }
    let v = scenic_seed(q * 13 + r * 37 + 900) + 0.25 * sin(q * 1.1 + r * 0.7);
    if v < 0.12 { return 0; }
    if v < 0.45 { return 1; }
    if v < 0.68 { return 2; }
    if v < 0.80 { return 5; }
    if v < 0.92 { return 3; }
    return 4;
}
fn scenery(q: i64, r: i64, kind: i64, t: f64) {
    let x = hex_x(q, r);
    let y = hex_y(r);
    let n = q * 5 + r * 11 + 200;
    if kind == 2 {
        for k in 5 {
            let a = k * 1.2566 + n;
            let s = 0.9 + 0.4 * scenic_seed(n + k);
            rod3(x + 3.7 * cos(a), y + 3.7 * sin(a), TOP, x + 3.7 * cos(a), y + 3.7 * sin(a), TOP + 1.4, 0.35, "#74492f");
            shape3(CONE, x + 3.7 * cos(a), y + 3.7 * sin(a), TOP + 1 + 2 * s, 3.2 * s, 3.2 * s, 4 * s, if k % 2 == 0 { "#1f7f4f" } else { "#2f9a58" }, GRAIN);
        }
    } else if kind == 3 {
        shape3(BALL, x - 2, y - 1, TOP - 0.5, 7, 6, 4.6, "#8fae4b", GRAIN);
        shape3(BALL, x + 2, y + 1.4, TOP - 0.6, 6, 5, 3.6, "#a2bd58", GRAIN);
    } else if kind == 4 {
        shape3(ROCK, x, y - 0.6, TOP + 1.6, 9, 8, 9, "#7f8494", GRAIN, n);
        shape3(CONE, x, y - 0.6, TOP + 5, 6.4, 6.4, 6.4, "#939aac", GRAIN, n);
        shape3(CONE, x, y - 0.6, TOP + 7.1, 3.1, 3.1, 2.9, "#ffffff", 0, n);
    } else if kind == 5 {
        for k in 4 { shape3(BLOCK, x - 3 + k * 2, y, TOP + 0.3, 1.1, 7.4 - abs(k - 1.5) * 1.6, 0.8, if k % 2 == 0 { "#f2c84b" } else { "#d99a35" }, GRAIN); }
    } else if kind == 0 {
        for k in 2 { shape3(BALL, x - 2 + 4 * k, y + 1.6 * sin(t + k * 2 + n), 0.95, 2.6, 0.5, 0.3, "#dcfaff"); }
    }
}

export "hex-grid" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let cube = toggle("cube");
    let reach = clamp(number_control("reach", 2) as i64, 1, 5);
    let show_line = toggle("line");

    // Nobody pointing: the pointer drifts over the map by itself, and the target drifts too.
    let mx = CX + 36.0 * sin(time * 0.45);
    let my = CY + 27.0 * sin(time * 0.31 + 1.0);
    var here = hex_at(mx, my);
    let tgt = hex_at(CX + 40.0 * cos(time * 0.27 + 2.3), CY + 30.0 * sin(time * 0.23 + 4.0));
    scene3(time, -0.05 + 0.03 * sin(time * 0.3), 0.98, 0.86, "#1d4f7c", "#8fd4e6", 80, 49, 0, 380);
    // The pointer finds its hex on the tilted board.
    if hover {
        let under = hex_at(pick3(0, px, py, TOP), pick3(1, px, py, TOP));
        if in_map(under[0], under[1]) { here = under; }
    }
    let hq = here[0];
    let hr = here[1];
    let tq = tgt[0];
    let tr = tgt[1];
    let hc = offset_col(hq, hr);
    let tc = offset_col(tq, tr);

    shape3(BLOCK, 80, 50, -8, 500, 420, 4, "#2690b8", WAVES);
    let grounds = ["#3fb4dc", "#86c75a", "#6fb552", "#93bd55", "#9aa57c", "#b9c25f"];
    for r in -MAP..MAP + 1 {
        for q in -MAP..MAP + 1 {
            if !in_map(q, r) { continue; }
            var dist = 0;
            if cube {
                dist = hex_distance(hq, hr, q, r);
            } else {
                // Same idea applied to (column, row): the largest difference. It does not fit.
                dist = max(iabs(offset_col(q, r) - hc), iabs(r - hr));
            }
            let kind = land(q, r);
            plate(q, r, -3.4, SIZE - 0.1, 8, if kind == 0 { "#c9ab74" } else { "#9a6a43" }, false);
            plate(q, r, if kind == 0 { 0.4 } else { TOP - 0.7 }, SIZE - 0.35, if kind == 0 { 0.8 } else { 1.3 }, grounds[kind], false);
            scenery(q, r, kind, time);
            if dist <= reach {
                // Inside the reach: a coloured rim, one colour for every step away.
                for k in 6 {
                    let a = PI / 6 + k * PI / 3;
                    let b = a + PI / 3;
                    let s = SIZE - 1.1;
                    rod3(hex_x(q, r) + s * cos(a), hex_y(r) + s * sin(a), TOP + 0.2, hex_x(q, r) + s * cos(b), hex_y(r) + s * sin(b), TOP + 0.2, 0.62, RINGS[min(dist, 5)]);
                }
            }
        }
    }

    // The line to the target: walk from one end to the other in equal steps, rounding each.
    let steps = hex_distance(hq, hr, tq, tr);
    var line_steps = steps;
    if !cube { line_steps = max(iabs(tc - hc), iabs(tr - hr)); }
    if show_line {
        for i in 0..line_steps + 1 {
            let t = if line_steps == 0 { 0.0 } else { (i as f64) / (line_steps as f64) };
            var spot = [0, 0];
            if cube {
                spot = hex_round(hq + (tq - hq) * t + 0.000001, hr + (tr - hr) * t + 0.000002);
            } else {
                // Blend (column, row) the same way.
                let col = round(hc + (tc - hc) * t + 0.000001) as i64;
                let row = round(hr + (tr - hr) * t + 0.000002) as i64;
                spot = [offset_q(col, row), row];
            }
            if in_map(spot[0], spot[1]) {
                let lift = 0.6 * max(0.0, sin(time * 5 - i * 0.9));
                plate(spot[0], spot[1], TOP + 0.45 + lift, SIZE - 1.9, 0.7, MINT, true);
            }
        }
        rod3(hex_x(hq, hr), hex_y(hr), TOP + 11, hex_x(tq, tr), hex_y(tr), TOP + 11, 0.22, "#ffffff", NEON);
    }

    // The six neighbours of the pointer hex. In offset coordinates one fixed list of steps is
    // wrong on every other row: the red hexes are not neighbours at all.
    for k in 6 {
        var nq = hq + DQ[k];
        var nr = hr + DR[k];
        var bad = false;
        if !cube {
            nr = hr + OR[k];
            nq = offset_q(hc + OC[k], nr);
            bad = hex_distance(hq, hr, nq, nr) != 1;
        }
        if in_map(nq, nr) {
            outline(nq, nr, TOP + 1.2, if bad { WRONG } else { "#ffffff" });
            if bad { plate(nq, nr, TOP + 0.6, SIZE - 1.4, 0.7, WRONG, true); }
        }
    }

    // A scout on the pointer's hex, and a keep on the target.
    let hx = hex_x(hq, hr);
    let hy = hex_y(hr);
    plate(hq, hr, TOP + 0.5, SIZE - 1.2, 0.9, "#ffe27a", false);
    push3(hx, hy, TOP + 0.9, atan2(hex_y(tr) - hy, hex_x(tq, tr) - hx), 0, 0, 0.72);
    scout3(time * 6, "#e0574b", "#f0c35a", true);
    pop3();
    push3(hex_x(tq, tr), hex_y(tr), TOP, 0.4);
    shape3(HEX, 0, 0, 0.4, 11, 11, 1.2, "#ff77ad");
    shape3(DRUM, 0, 0, 4, 5.6, 5.6, 7, "#f4e6d4", GRAIN);
    shape3(CONE, 0, 0, 9.6, 7.4, 7.4, 5, "#e0457f");
    for k in 4 { shape3(DRUM, 3.7 * cos(k * PI / 2), 3.7 * sin(k * PI / 2), 2.6, 2.4, 2.4, 4.6, "#e4d2bd", GRAIN); }
    rod3(0, 0, 12, 0, 0, 16, 0.2, "#5a4038");
    shape3(BLOCK, 1.7, 0, 15, 3.2, 0.2, 1.8, "#ffd23f");
    pop3();
    finish3();

    // How many steps away each hex in reach is.
    for r in -MAP..MAP + 1 {
        for q in -MAP..MAP + 1 {
            if !in_map(q, r) || (q == hq && r == hr) || (q == tq && r == tr) { continue; }
            let dist = if cube { hex_distance(hq, hr, q, r) } else { max(iabs(offset_col(q, r) - hc), iabs(r - hr)) };
            if dist <= reach && land(q, r) != 4 && land(q, r) != 2 { number3(dist, 0, hex_x(q, r), hex_y(r) + 1, TOP + 0.6, 4.4, "#1b2438"); }
        }
    }

    // Readouts.
    opacity(0.86);
    round_rect(3, 3, 31, 42, 2.4, "#13203a");
    round_rect(128, 3, 29, if cube { 20.0 } else { 26.0 }, 2.4, "#13203a");
    opacity(1);
    label(if cube { "CUBE" } else { "OFFSET" }, 7, 6, if cube { MINT } else { "#ff7a88" }, 4.4);
    if cube {
        label("q", 7, 14, SOFT, 4.2); label_number(hq, 0, 30, 14, "#f3f4ff", 4.2, 2);
        label("r", 7, 20.5, SOFT, 4.2); label_number(hr, 0, 30, 20.5, "#f3f4ff", 4.2, 2);
        label("s", 7, 27, SOFT, 4.2); label_number(-hq - hr, 0, 30, 27, "#f3f4ff", 4.2, 2);
        rect(7, 33.6, 23, 0.5, "#4a5f86");
        label("sum", 7, 36.6, SOFT, 4.2); label("0", 30, 36.6, MINT, 4.2, 2);
    } else {
        label("col", 7, 14, SOFT, 4.2); label_number(hc, 0, 30, 14, "#f3f4ff", 4.2, 2);
        label("row", 7, 20.5, SOFT, 4.2); label_number(hr, 0, 30, 20.5, "#f3f4ff", 4.2, 2);
        label("odd rows", 7, 31, SOFT, 3.2);
        label("shift right", 7, 36, SOFT, 3.2);
    }
    label("steps", 153, 6, SOFT, 3.6, 2);
    label_number(if cube { steps } else { line_steps }, 0, 153, 11.5, if cube { "#f3f4ff" } else { "#ff7a88" }, 8.0, 2);
    if !cube { label("wrong", 153, 22.4, "#ff7a88", 3.6, 2); }
}
