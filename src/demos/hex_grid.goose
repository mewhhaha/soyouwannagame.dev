namespace hex_grid_lesson;
import stage;
import std;
import math;

// A hex is stored as three numbers q, r, s that always add up to zero, so s is never kept.
// Neighbours, distance and straight lines then become plain arithmetic on those numbers.

let SIZE = 5.4;      // from the centre of a hex to a corner
let MAP = 5;         // the map is every hex within 5 steps of the middle one
let CX = 88.0;
let CY = 50.0;
let ROOT3 = 1.7320508;
// The six steps to a neighbour. The same six work from every hex.
let DQ = [1, 1, 0, -1, -1, 0];
let DR = [0, -1, -1, 0, 1, 1];
// Corners of a pointy-top hex, as fractions of SIZE.
// The list people try in offset coordinates: right for even rows, wrong for odd ones.
let OC = [1, 0, -1, -1, -1, 0];
let OR = [0, -1, -1, 0, 1, 1];
let HX = [0.866, 0.866, 0.0, -0.866, -0.866, 0.0];
let HY = [-0.5, 0.5, 1.0, 0.5, -0.5, -1.0];

let TINT = ["#1d2b3c", "#223246", "#26384f"];
let RINGS = ["#f2b35e", "#e3855f", "#c25f72", "#8f4f8c", "#5f4f9a"];
let MINT = "#7fe3c4";
let WRONG = "#ff4d5e";
let SOFT = "#8fa3bd";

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

fn hex_fill(q: i64, r: i64, color: const u8[:], size: f64) {
    let x = hex_x(q, r);
    let y = hex_y(r);
    let a = size;
    quad(x + HX[0] * a, y + HY[0] * a, x + HX[1] * a, y + HY[1] * a,
         x + HX[2] * a, y + HY[2] * a, x + HX[3] * a, y + HY[3] * a, color);
    quad(x + HX[3] * a, y + HY[3] * a, x + HX[4] * a, y + HY[4] * a,
         x + HX[5] * a, y + HY[5] * a, x + HX[0] * a, y + HY[0] * a, color);
    // A thin line over the shared edge hides the faint seam between the two halves.
    line(x + HX[0] * a, y + HY[0] * a, x + HX[3] * a, y + HY[3] * a, color);
}

fn hex_outline(q: i64, r: i64, color: const u8[:], size: f64) {
    let x = hex_x(q, r);
    let y = hex_y(r);
    for k in 6 {
        let n = (k + 1) % 6;
        line(x + HX[k] * size, y + HY[k] * size, x + HX[n] * size, y + HY[n] * size, color);
    }
}

export "hex-grid" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let cube = toggle("cube");
    let reach = clamp(number_control("reach", 2) as i64, 1, 5);
    let show_line = toggle("line");

    // Nobody pointing: the pointer drifts over the map by itself, and the target drifts too.
    var mx = CX + 36.0 * sin(time * 0.45);
    var my = CY + 27.0 * sin(time * 0.31 + 1.0);
    if hover { mx = px; my = py; }
    var here = hex_at(mx, my);
    if !in_map(here[0], here[1]) { here = hex_at(CX + 36.0 * sin(time * 0.45), CY + 27.0 * sin(time * 0.31 + 1.0)); }
    let tgt = hex_at(CX + 40.0 * cos(time * 0.27 + 2.3), CY + 30.0 * sin(time * 0.23 + 4.0));
    let hq = here[0];
    let hr = here[1];
    let tq = tgt[0];
    let tr = tgt[1];
    let hc = offset_col(hq, hr);
    let tc = offset_col(tq, tr);

    draw_image("bg/windmill.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.74)");

    // The map, in three quiet shades picked by (q - r) mod 3.
    for r in -MAP..MAP + 1 {
        for q in -MAP..MAP + 1 {
            if !in_map(q, r) { continue; }
            let shade = ((q - r) % 3 + 3) % 3;
            var band = -1;
            var dist = 0;
            if cube {
                dist = hex_distance(hq, hr, q, r);
            } else {
                // Same idea applied to (column, row): the largest difference. It does not fit.
                dist = max(iabs(offset_col(q, r) - hc), iabs(r - hr));
            }
            if dist <= reach { band = dist; }
            if band >= 0 {
                hex_fill(q, r, RINGS[min(band, 4)], SIZE - 0.4);
            } else {
                hex_fill(q, r, TINT[shade], SIZE - 0.4);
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
            if in_map(spot[0], spot[1]) { hex_fill(spot[0], spot[1], MINT, SIZE - 1.2); }
        }
        line(hex_x(hq, hr), hex_y(hr), hex_x(tq, tr), hex_y(tr), "#f3f4ff", 1.5, 1.5);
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
        if in_map(nq, nr) { hex_outline(nq, nr, if bad { WRONG } else { "#ffffff" }, SIZE - 0.6); }
    }

    // The pointer hex and the target.
    hex_fill(hq, hr, "#ffe29a", SIZE - 1.2);
    ring(hex_x(hq, hr), hex_y(hr), 1.6, "#3a2a10");
    let ttx = hex_x(tq, tr);
    let tty = hex_y(tr);
    hex_fill(tq, tr, "#ff8fb0", SIZE - 1.2);
    quad(ttx, tty - 2.4, ttx + 2.0, tty, ttx, tty + 2.4, ttx - 2.0, tty, "#3a1226");

    // Readouts.
    label(if cube { "CUBE" } else { "OFFSET" }, 4, 4, if cube { MINT } else { WRONG }, 5.0);
    if cube {
        label("q", 4, 14, SOFT, 4.5); label_number(hq, 0, 30, 14, "#f3f4ff", 4.5, 2);
        label("r", 4, 21, SOFT, 4.5); label_number(hr, 0, 30, 21, "#f3f4ff", 4.5, 2);
        label("s", 4, 28, SOFT, 4.5); label_number(-hq - hr, 0, 30, 28, "#f3f4ff", 4.5, 2);
        rect(4, 35, 26, 0.5, "#3a4a60");
        label("sum", 4, 37, SOFT, 4.5); label("0", 30, 37, MINT, 4.5, 2);
    } else {
        label("col", 4, 14, SOFT, 4.5); label_number(hc, 0, 30, 14, "#f3f4ff", 4.5, 2);
        label("row", 4, 21, SOFT, 4.5); label_number(hr, 0, 30, 21, "#f3f4ff", 4.5, 2);
        label("odd rows", 4, 30, SOFT, 3.6);
        label("shift right", 4, 35, SOFT, 3.6);
    }
    label(if cube { "one rule for" } else { "even and odd" }, 4, 86, SOFT, 3.6);
    label(if cube { "every hex" } else { "rows differ" }, 4, 91, SOFT, 3.6);
    label("steps", 156, 4, SOFT, 4.5, 2);
    label_number(if cube { steps } else { line_steps }, 0, 156, 11, if cube { "#f3f4ff" } else { WRONG }, 9.0, 2);
    if !cube { label("(wrong)", 156, 22, WRONG, 3.6, 2); }
}
