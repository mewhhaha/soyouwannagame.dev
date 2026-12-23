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

// ---- the picture ----
// The cave is a slice of ground, seen from the front and a little above.
let THICK = 7.0;
let SOIL = "#a5663f";
let GEMS = ["#000000", "#3cf08c", "#ff4f6a", "#59a8ff"];
let PER = 45.0;      // the flood fill passes this many tiles a second

fn mid_x(i: i64) -> f64 { (i % GW) * TS + TS / 2 }
fn mid_y(i: i64) -> f64 { OY + (i / GW) * TS + TS / 2 }
fn room_center_x(room: i64) -> f64 { (room % RC) * TW * TS + TW * TS / 2 }
fn room_center_y(room: i64) -> f64 { OY + (room / RC) * TH * TS + TH * TS / 2 }

// One room, rising out of the back wall as `grow` goes from 0 to 1.
fn draw_room(room: i64, grow: f64, time: f64) {
    let rx = (room % RC) * TW;
    let ry = (room / RC) * TH;
    let tall = THICK * grow;
    // Join the soil into a few big blocks: a run of tiles grows down while the rows below match.
    var done: bool[60] = [false; 60];
    for y in TH {
        for x in TW {
            if done[y * TW + x] || solid[(ry + y) * GW + rx + x] == 0 { continue; }
            var wide = 1;
            while x + wide < TW && !done[y * TW + x + wide] && solid[(ry + y) * GW + rx + x + wide] == 1 { wide += 1; }
            var high = 1;
            while y + high < TH {
                var same = true;
                for k in wide {
                    if done[(y + high) * TW + x + k] || solid[(ry + y + high) * GW + rx + x + k] == 0 { same = false; }
                }
                if !same { break; }
                high += 1;
            }
            for a in high { for b in wide { done[(y + a) * TW + x + b] = true; } }
            shape3(BLOCK, (rx + x + wide / 2.0) * TS, OY + (ry + y + high / 2.0) * TS, tall / 2, wide * TS, high * TS, tall, SOIL, GRAIN);
        }
    }
    for y in ry..ry + TH {
        for x in rx..rx + TW {
            let i = y * GW + x;
            let cx = mid_x(i);
            let cy = mid_y(i);
            if solid[i] == 1 {
                // Grass wherever the soil has air above it, and a stone here and there.
                if y > 0 && solid[i - GW] == 0 { shape3(BLOCK, cx, cy - TS / 2 + 0.4, tall / 2, TS, 1.1, tall + 0.7, "#6fbf4b", GRAIN); }
                if (x * 7 + y * 11) % 9 == 0 { shape3(ROCK, cx, cy, tall, 2.4, 2, 1.2, "#7b4a30", GRAIN, i); }
            } else if grow > 0.99 {
                if deco[i] == 4 {
                    for k in 3 { shape3(CONE, cx - 1.3 + k * 1.3, cy + 0.7, THICK / 2, 1.2, 3, 2.6, "#e6ebf8", METAL, 0, PI / 2); }
                } else if deco[i] > 0 {
                    shape3(GEM, cx, cy + 0.5 + 0.2 * sin(time * 3 + i), THICK / 2, 2.4, 2.4, 2.4, GEMS[deco[i]], NEON, time);
                }
            }
        }
    }
}

// The way from the start to the exit: walk back from the exit, always to a smaller number of steps.
var route: i64[960] = [0; 960];
fn find_route() -> i64 {
    if dist[exit_tile] < 0 { return 0; }
    var i = exit_tile;
    let n = dist[exit_tile];
    route[n] = i;
    for k in n {
        let want = n - k - 1;
        for d in 4 {
            let j = i + [1, -1, GW, -GW][d];
            if j < 0 || j >= 960 || dist[j] != want { continue; }
            if d < 2 && j / GW != i / GW { continue; }
            i = j;
            break;
        }
        route[want] = i;
    }
    return n;
}

export "guaranteed-path" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let round = floor(time / ROUND) as i64;
    let t = time - round * ROUND;
    let guarantee = toggle("guarantee");
    if round != built_round || guarantee != built_guarantee {
        built_round = round;
        built_guarantee = guarantee;
        build(round, guarantee);
    }
    // Rooms appear as they are filled in: the path first, one room at a time, then the rest.
    let path_end = 0.3 + 0.15 * path_len;
    let fill_end = path_end + 0.1 + 0.05 * 16;
    let flood_start = fill_end + 0.4;
    let reach = (t - flood_start) * PER;
    let show = toggle("path") && guarantee;

    scene3(time, 0.05 * sin(time * 0.3), 1.22, 0.90, "#17132e", "#4b2c5e", 80, 50, 0, 380);
    shape3(BLOCK, 80, OY + GH * TS / 2, -2, GW * TS + 8, GH * TS + 8, 3, "#5b3f63", GRAIN);
    for k in 2 {
        let s = k * 2 - 1;
        shape3(BLOCK, 80 + s * (GW * TS / 2 + 2), OY + GH * TS / 2, 1, 4, GH * TS + 8, THICK + 4, "#6a4a66", GRAIN);
        shape3(BLOCK, 80, OY + GH * TS / 2 + s * (GH * TS / 2 + 2), 1, GW * TS + 8, 4, THICK + 4, "#6a4a66", GRAIN);
    }
    var other = 0;
    for room in 16 {
        var shown_at = 0.0;
        if step_of[room] > 0 {
            shown_at = 0.3 + 0.15 * (step_of[room] - 1);
        } else {
            shown_at = path_end + 0.1 + 0.05 * other;
            other = other + 1;
        }
        if show && step_of[room] > 0 && t >= shown_at {
            // The rooms on the path have a golden back wall.
            shape3(BLOCK, room_center_x(room), room_center_y(room), -0.4, TW * TS - 0.4, TH * TS - 0.4, 0.5, "#a9782c");
        }
        if t >= shown_at { draw_room(room, clamp((t - shown_at) / 0.25, 0.02, 1.0), time); }
    }

    // The flood fill: open tiles light up in order of steps from the start.
    if reach >= 0 {
        for y in GH {
            for x in GW {
                let i = y * GW + x;
                if dist[i] < 0 || dist[i] > reach { continue; }
                let fresh = reach - dist[i] < 5;
                shape3(BLOCK, mid_x(i), mid_y(i), 0.15, TS - 0.7, TS - 0.7, 0.4, if fresh { "#b9f6ff" } else { "#2a7f9e" }, if fresh { NEON } else { 0.0 });
            }
        }
    }

    // The path: an arrow from each room to the next.
    if show {
        for k in 1..path_len {
            if t < 0.3 + 0.15 * k { continue; }
            let ax = room_center_x(path_room[k - 1]);
            let ay = room_center_y(path_room[k - 1]);
            let bx = room_center_x(path_room[k]);
            let by = room_center_y(path_room[k]);
            let d = hypot(bx - ax, by - ay);
            let dx = (bx - ax) / d;
            let dy = (by - ay) / d;
            rod3(ax + dx * 4, ay + dy * 4, THICK + 1.4, bx - dx * 7, by - dy * 7, THICK + 1.4, 0.6, "#ffd447", NEON);
            shape3(CONE, bx - dx * 6, by - dy * 6, THICK + 1.4, 3, 3, 4, "#ffd447", NEON, 0, -dy * PI / 2, dx * PI / 2);
        }
    }

    // The door, and an explorer who sets out once the fill has reached it.
    let steps = find_route();
    let reached = steps > 0 && reach >= steps;
    let stuck = dist[exit_tile] < 0 && reach >= max_dist + 9;
    if t >= path_end {
        let ex = mid_x(exit_tile);
        let ey = mid_y(exit_tile);
        let door = if reached { "#3cf08c" } else if stuck { "#ff3b4e" } else { "#d9cfff" };
        shape3(BLOCK, ex, ey - 0.8, 1.6, 4.4, 6, 2.6, "#6b4128", GRAIN);
        shape3(BLOCK, ex, ey - 0.5, 2.9, 3, 4.8, 0.7, door, NEON);
        light3(ex, ey, 7, 20);
        if stuck {
            rod3(ex - 4, ey - 4, THICK + 3, ex + 4, ey + 4, THICK + 3, 0.8, "#ff3b4e", NEON);
            rod3(ex + 4, ey - 4, THICK + 3, ex - 4, ey + 4, THICK + 3, 0.8, "#ff3b4e", NEON);
        }
        var x = mid_x(start_tile);
        var y = mid_y(start_tile);
        var walked = 0.0;
        if reached {
            // Fast enough to arrive before the next level is built.
            let left = ROUND - 0.7 - flood_start - steps / PER;
            walked = clamp((t - flood_start - steps / PER) / left, 0.0, 1.0) * steps;
            let k = min(floor(walked) as i64, steps - 1);
            x = mix_value(mid_x(route[k]), mid_x(route[k + 1]), walked - k);
            y = mix_value(mid_y(route[k]), mid_y(route[k + 1]), walked - k);
        }
        // Lie the robot down so it stands up in the slice: its feet point down the board.
        push3(x, y + TS / 2 - 0.1, THICK / 2 + 1, 0, PI / 2, 0, 0.34);
        bot3(walked * 2.2, "#ff4fa0");
        pop3();
        hoop3(x, y, THICK + 1, 4 + 0.4 * sin(time * 6), 0.4, "#ffffff", NEON);
    }
    finish3();

    if show {
        for room in 16 {
            let s = step_of[room];
            if s == 0 || t < 0.3 + 0.15 * (s - 1) { continue; }
            let x = screen3(0, room_center_x(room) - 16.4, room_center_y(room) - 8.6, THICK);
            let y = screen3(1, room_center_x(room) - 16.4, room_center_y(room) - 8.6, THICK);
            ell(x, y, 3, 3, "#2b1a10");
            ell(x, y, 2.6, 2.6, "#ffd447");
            label_number(s, 0, x, y - 1.9, "#2b1a10", 3.8, 1.0);
        }
    }
    if reached || stuck {
        opacity(0.88);
        round_rect(56, 1.6, 48, 8.4, 2.4, "#17132e");
        opacity(1);
        label(if reached { "way through" } else { "no way through" }, 80, 3.6, if reached { "#5cf59f" } else { "#ff6b78" }, 4.2, 1.0);
    }
}
