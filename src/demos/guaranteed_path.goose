namespace guaranteed_path_lesson;
import stage;
import std;
import math;

// A cave built from a 4 by 4 grid of rooms, each room 10 by 6 tiles.
// Step 1: walk a path from the top row to the bottom row, one room at a time.
// Step 2: give the rooms on that path the exits they need. Step 3: fill every other room with anything.

let RC = 4;
let RR = 4;
let TW = 10;
let TH = 6;
let GW = 40;
let GH = 24;
let TS = 4.0;
let OY = 2.0;
let ROUND = 8.0;

let L = 1;
let R = 2;
let U = 4;
let D = 8;

var solid: u8[960] = [1; 960];
var deco: u8[960] = [0; 960];   // 1 to 3 gems, 4 spikes
var dist: i64[960] = [-1; 960]; // steps from the explorer, or -1 when it cannot get there
var flags: i64[16] = [0; 16];   // which sides of each room have an opening
var step_of: i64[16] = [0; 16]; // 1 + position along the path, or 0 when the room is not on it
var shaft: i64[16] = [0; 16];
var path_room: i64[16] = [0; 16];
var path_len = 0;
var start_room = 0;
var exit_room = 0;
var start_tile = 0;
var exit_tile = 0;
var max_dist = 0;
var queue: i64[960] = [0; 960];

var seed = 1;
var built_round = -1;
var built_guarantee = false;

fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

fn set_air(x: i64, y: i64) {
    if x >= 0 && y >= 0 && x < GW && y < GH {
        solid[y * GW + x] = 0;
    }
}

// Walk from the top row to the bottom row. Each step goes sideways, or down.
// The rooms we pass through are the ones that must have exits.
fn walk_path() {
    for i in 16 { step_of[i] = 0; flags[i] = 0; }
    var c = floor(rnd() * RC) as i64;
    var r = 0;
    var heading = if rnd() < 0.5 { -1 } else { 1 };
    path_len = 1;
    path_room[0] = c;
    step_of[c] = 1;
    start_room = c;
    while true {
        let here = r * RC + c;
        // Often go down, otherwise carry on sideways. At the edge, go down instead.
        let edge = c + heading < 0 || c + heading >= RC;
        if edge || rnd() < 0.35 {
            if r == RR - 1 { break; }
            flags[here] = flags[here] | D;
            r = r + 1;
            flags[r * RC + c] = flags[r * RC + c] | U;
            // After dropping, a new heading for the new row.
            if c == 0 { heading = 1; } else if c == RC - 1 { heading = -1; } else { heading = if rnd() < 0.5 { -1 } else { 1 }; }
        } else {
            flags[here] = flags[here] | (if heading < 0 { L } else { R });
            c = c + heading;
            flags[r * RC + c] = flags[r * RC + c] | (if heading < 0 { R } else { L });
        }
        path_room[path_len] = r * RC + c;
        path_len = path_len + 1;
        step_of[r * RC + c] = path_len;
    }
    exit_room = r * RC + c;
}

// Carve one room out of solid rock.
fn carve_room(room: i64, forced: bool) {
    let rx = (room % RC) * TW;
    let ry = (room / RC) * TH;
    var kind = 1; // 1 an open cavity, 0 solid, 2 a cavity with chunks missing
    if !forced {
        let roll = rnd();
        kind = if roll < 0.15 { 0 } else if roll < 0.55 { 1 } else { 2 };
    }
    if kind > 0 {
        for y in 2..5 {
            for x in 1..9 {
                if kind == 1 || rnd() < 0.6 { set_air(rx + x, ry + y); }
            }
        }
    }
    let f = flags[room];
    if (f & L) != 0 { for y in 2..5 { set_air(rx, ry + y); } }
    if (f & R) != 0 { for y in 2..5 { set_air(rx + TW - 1, ry + y); } }
    if (f & D) != 0 {
        for y in 4..6 { set_air(rx + shaft[room], ry + y); set_air(rx + shaft[room] + 1, ry + y); }
    }
    if (f & U) != 0 {
        // The shaft lines up with the one in the room above.
        let above = if room >= RC { shaft[room - RC] } else { shaft[room] };
        for y in 0..3 { set_air(rx + above, ry + y); set_air(rx + above + 1, ry + y); }
    }
}

// Things to look at: stepping stones and ledges (never in the way), spikes and gems.
fn decorate(room: i64, on_path: bool) {
    let rx = (room % RC) * TW;
    let ry = (room / RC) * TH;
    let sx = shaft[room];
    for x in 2..8 {
        let blocked = (x == sx || x == sx + 1) || (room >= RC && (x == shaft[room - RC] || x == shaft[room - RC] + 1));
        if blocked { continue; }
        let r1 = rnd();
        let r2 = rnd();
        let r3 = rnd();
        if on_path {
            // Solid blocks only on the top and bottom row of the cavity, so the middle row stays open.
            if r1 < 0.22 { solid[(ry + 2) * GW + rx + x] = 1; }
            else if r2 < 0.2 { solid[(ry + 4) * GW + rx + x] = 1; }
            else if r3 < 0.12 && solid[(ry + 5) * GW + rx + x] == 1 { deco[(ry + 4) * GW + rx + x] = 4; }
        }
        if solid[(ry + 4) * GW + rx + x] == 0 && solid[(ry + 5) * GW + rx + x] == 1 && deco[(ry + 4) * GW + rx + x] == 0 && rnd() < 0.14 {
            deco[(ry + 4) * GW + rx + x] = 1 + (rnd() * 3) as u8;
        }
    }
}

fn build(round: i64, guarantee: bool) {
    seed = 4000 + round * 131;
    for i in 960 { solid[i] = 1; deco[i] = 0; dist[i] = -1; }
    walk_path();
    for i in 16 { shaft[i] = 1 + (rnd() * 7) as i64; }
    if !guarantee {
        // No planning: every room gets random exits, so the exits seldom line up.
        for i in 16 {
            var f = 0;
            if rnd() < 0.55 { f = f | L; }
            if rnd() < 0.55 { f = f | R; }
            if rnd() < 0.4 { f = f | U; }
            if rnd() < 0.4 { f = f | D; }
            flags[i] = f;
            step_of[i] = 0;
        }
        path_len = 0;
    } else {
        // Every other room may have any exits at all.
        for i in 16 {
            if step_of[i] == 0 {
                var f = 0;
                if rnd() < 0.55 { f = f | L; }
                if rnd() < 0.55 { f = f | R; }
                if rnd() < 0.4 { f = f | U; }
                if rnd() < 0.4 { f = f | D; }
                flags[i] = f;
            }
        }
    }
    for i in 16 {
        let forced = i == start_room || i == exit_room || step_of[i] > 0;
        carve_room(i, forced);
    }
    for i in 16 { decorate(i, step_of[i] > 0 || i == start_room || i == exit_room); }
    start_tile = (start_room / RC * TH + 4) * GW + (start_room % RC) * TW + 1;
    exit_tile = (exit_room / RC * TH + 4) * GW + (exit_room % RC) * TW + 8;
    solid[start_tile] = 0;
    solid[exit_tile] = 0;
    deco[start_tile] = 0;
    deco[exit_tile] = 0;
    flood();
}

// Can the explorer get from the start to the exit? A flood fill over open tiles tells us, and
// gives every tile its number of steps from the start.
fn flood() {
    var head = 0;
    var tail = 0;
    queue[0] = start_tile;
    tail = 1;
    dist[start_tile] = 0;
    max_dist = 0;
    while head < tail {
        let c = queue[head];
        head = head + 1;
        let cx = c % GW;
        let cy = c / GW;
        for d in 4 {
            let nx = cx + (if d == 0 { 1 } else if d == 1 { -1 } else { 0 });
            let ny = cy + (if d == 2 { 1 } else if d == 3 { -1 } else { 0 });
            if nx < 0 || ny < 0 || nx >= GW || ny >= GH { continue; }
            let n = ny * GW + nx;
            if solid[n] == 0 && dist[n] < 0 {
                dist[n] = dist[c] + 1;
                max_dist = dist[n];
                queue[tail] = n;
                tail = tail + 1;
            }
        }
    }
}

// ---- drawing ----

let DIGITS = [0x7B6F, 0x2C97, 0x73E7, 0x73CF, 0x5BC9, 0x79CF, 0x79EF, 0x7249, 0x7BEF, 0x7BCF];

fn glyph(mask: i64, x: f64, y: f64, color: const u8[:]) {
    for r in 5 {
        for c in 3 {
            if ((mask >> (14 - (r * 3 + c))) & 1) == 1 { rect(x + c, y + r, 1, 1, color); }
        }
    }
}

fn number_text(n: i64, x: f64, y: f64, color: const u8[:]) {
    if n >= 10 {
        glyph(DIGITS[n / 10], x, y, color);
        glyph(DIGITS[n % 10], x + 4, y, color);
    } else {
        glyph(DIGITS[n], x, y, color);
    }
}

let SOIL = ["#8b5a3c", "#7f5237", "#93603f"];
let GEM = ["#000000", "#46e08a", "#ff5d6c", "#6fa8ff"];

fn draw_tile(x: i64, y: i64) {
    let px = x * TS;
    let py = OY + y * TS;
    let i = y * GW + x;
    if solid[i] == 1 {
        rect(px, py, TS, TS, SOIL[(x * 3 + y * 5 + (x * y) % 3) % 3]);
        // A lighter lip where the soil meets the air above, and a darker one underneath.
        if y > 0 && solid[i - GW] == 0 { rect(px, py, TS, 1.0, "#c48a58"); }
        if y < GH - 1 && solid[i + GW] == 0 { rect(px, py + TS - 0.8, TS, 0.8, "#5a3825"); }
        if (x * 7 + y * 11) % 9 == 0 { rect(px + 1.2, py + 1.6, 1.2, 1.0, "#5a3825"); }
    } else {
        rect(px, py, TS, TS, "#241a2b");
        if deco[i] == 4 {
            for k in 3 {
                quad(px + k * 1.33, py + TS, px + k * 1.33 + 1.33, py + TS, px + k * 1.33 + 0.67, py + TS - 2.2, px + k * 1.33 + 0.67, py + TS - 2.2, "#c9cbe0");
            }
        } else if deco[i] > 0 {
            let cx = px + TS / 2;
            let cy = py + TS - 1.6;
            quad(cx - 1.3, cy, cx, cy - 1.3, cx + 1.3, cy, cx, cy + 1.3, GEM[deco[i]]);
        }
    }
}

fn room_center_x(room: i64) -> f64 { (room % RC) * TW * TS + TW * TS / 2 }
fn room_center_y(room: i64) -> f64 { OY + (room / RC) * TH * TS + TH * TS / 2 }

export "guaranteed-path" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let round = floor(time / ROUND) as i64;
    let t = time - round * ROUND;
    let guarantee = toggle("guarantee");
    if round != built_round || guarantee != built_guarantee {
        built_round = round;
        built_guarantee = guarantee;
        build(round, guarantee);
    }
    draw_image("bg/burrow.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.74)");

    // Rooms appear as they are filled in: the path first, one room at a time, then the rest.
    let path_end = 0.3 + 0.15 * path_len;
    var other = 0;
    for room in 16 {
        var shown_at = 0.0;
        if step_of[room] > 0 {
            shown_at = 0.3 + 0.15 * (step_of[room] - 1);
        } else {
            shown_at = path_end + 0.1 + 0.05 * other;
            other = other + 1;
        }
        let rx = (room % RC) * TW;
        let ry = (room / RC) * TH;
        if t >= shown_at {
            for y in 0..TH {
                for x in 0..TW { draw_tile(rx + x, ry + y); }
            }
        } else {
            box((room % RC) * TW * TS + 1, OY + (room / RC) * TH * TS + 1, TW * TS - 2, TH * TS - 2, "#2a2133");
        }
    }
    let fill_end = path_end + 0.1 + 0.05 * 16;

    // The explorer's flood fill: open tiles light up in order of steps from the start.
    let flood_start = fill_end + 0.4;
    let reach = (t - flood_start) * 45.0;
    if t >= flood_start {
        for i in 960 {
            if dist[i] >= 0 && dist[i] <= reach {
                let age = reach - dist[i];
                opacity(if age < 5.0 { 0.6 } else { 0.32 });
                rect((i % GW) * TS, OY + (i / GW) * TS, TS, TS, "#7fe3ff");
                opacity(1.0);
            }
        }
    }

    // The path: tint the rooms on it, number them, and draw arrows between them.
    if toggle("path") && guarantee {
        for room in 16 {
            let s = step_of[room];
            if s == 0 { continue; }
            let shown_at = 0.3 + 0.15 * (s - 1);
            if t < shown_at { continue; }
            let x0 = (room % RC) * TW * TS;
            let y0 = OY + (room / RC) * TH * TS;
            opacity(0.12);
            rect(x0, y0, TW * TS, TH * TS, "#ffd447");
            opacity(1.0);
            box(x0 + 0.5, y0 + 0.5, TW * TS - 1, TH * TS - 1, "#ffd447");
            rect(x0 + 1.5, y0 + 1.5, 5 + (if s >= 10 { 4 } else { 0 }), 7, "#120d17");
            number_text(s, x0 + 2.5, y0 + 2.5, "#ffd447");
        }
        for k in 1..path_len {
            if t < 0.3 + 0.15 * k { continue; }
            let a = path_room[k - 1];
            let b = path_room[k];
            let ax = room_center_x(a);
            let ay = room_center_y(a);
            let bx = room_center_x(b);
            let by = room_center_y(b);
            line(ax, ay, bx, by, "#ffd447");
            line(ax + 0.5, ay + 0.5, bx + 0.5, by + 0.5, "#ffd447");
            let dx = (bx - ax) / hypot(bx - ax, by - ay);
            let dy = (by - ay) / hypot(bx - ax, by - ay);
            let mx = (ax + bx) / 2;
            let my = (ay + by) / 2;
            quad(mx + dx * 3.2, my + dy * 3.2, mx - dx * 2 - dy * 2.6, my - dy * 2 + dx * 2.6,
                 mx - dx * 0.8, my - dy * 0.8, mx - dx * 2 + dy * 2.6, my - dy * 2 - dx * 2.6, "#ffd447");
        }
    }

    // Explorer and exit door.
    if t >= path_end {
        let sx = (start_tile % GW) * TS;
        let sy = OY + (start_tile / GW) * TS;
        ell(sx + TS / 2, sy + 2.6, 1.5, 1.5, "#ffe3c2");
        rect(sx + 1.2, sy + 2.6, 1.6, 1.4, "#46c2a0");
        rect(sx + 0.8, sy + 1.0, 2.4, 0.8, "#d9534f");

        let ex = (exit_tile % GW) * TS;
        let ey = OY + (exit_tile / GW) * TS;
        let reached = dist[exit_tile] >= 0 && reach >= dist[exit_tile];
        let stuck = dist[exit_tile] < 0 && t >= flood_start + max_dist / 45.0 + 0.2;
        let door = if reached { "#46e08a" } else if stuck { "#ff3b4e" } else { "#e9e4ff" };
        rect(ex + 0.4, ey - 0.4, 3.2, 4.4, door);
        rect(ex + 1.0, ey + 0.4, 2.0, 3.6, "#120d17");
        if stuck {
            line(ex - 1.2, ey - 1.2, ex + 5.2, ey + 5.2, "#ff3b4e");
            line(ex + 5.2, ey - 1.2, ex - 1.2, ey + 5.2, "#ff3b4e");
        }
    }
}
