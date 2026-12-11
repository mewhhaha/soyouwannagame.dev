namespace floor_layout_lesson;
import stage;
import std;
import math;

// A floor of rooms on a grid. Start in the middle and walk outwards: each room looks at its four
// neighbours and may add one. Rooms with a single door are dead ends, and dead ends are where the
// special rooms go.

let GW = 9;
let GH = 7;
let CW = 16.0;        // size of one grid cell on the stage
let CH = 13.0;
let OX = 8.0;
let OY = 5.0;
let ROUND = 9.0;

var placed: u8[63] = [0; 63];
var order: i64[63] = [0; 63];    // 0 is the start room, then 1, 2, 3 ...
var from_room: i64[63] = [0; 63]; // the room that added this one
var dist: i64[63] = [0; 63];     // doors between this room and the start
var role: u8[63] = [0; 63];      // 0 plain, 1 start, 2 boss, 3 treasure, 4 shop
var queue: i64[63] = [0; 63];
var count = 0;
var dead_ends = 0;

var seed = 1;
var built_round = -1;
var built_rooms = -1;
var built_skip = false;

fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

fn is_room(x: i64, y: i64) -> bool {
    return x >= 0 && y >= 0 && x < GW && y < GH && placed[y * GW + x] == 1;
}

// How many of the four neighbours are rooms.
fn doors(x: i64, y: i64) -> i64 {
    var n = 0;
    if is_room(x + 1, y) { n = n + 1; }
    if is_room(x - 1, y) { n = n + 1; }
    if is_room(x, y + 1) { n = n + 1; }
    if is_room(x, y - 1) { n = n + 1; }
    return n;
}

// One attempt at growing a floor.
fn grow(target: i64, skip: bool) {
    for i in 63 { placed[i] = 0; role[i] = 0; }
    let start = (GH / 2) * GW + GW / 2;
    placed[start] = 1;
    order[start] = 0;
    from_room[start] = -1;
    count = 1;
    var head = 0;
    var tail = 1;
    queue[0] = start;
    while head < tail && count < target {
        let here = queue[head];
        head = head + 1;
        let hx = here % GW;
        let hy = here / GW;
        for d in 4 {
            let nx = hx + (if d == 0 { 1 } else if d == 1 { -1 } else { 0 });
            let ny = hy + (if d == 2 { 1 } else if d == 3 { -1 } else { 0 });
            if nx < 0 || ny < 0 || nx >= GW || ny >= GH { continue; }
            if placed[ny * GW + nx] == 1 { continue; }
            // A room that would touch two existing rooms makes a loop, so it is not allowed.
            if doors(nx, ny) > 1 { continue; }
            if count >= target { continue; }
            // Half the time, skip this neighbour. This is what makes branches and dead ends.
            if skip && rnd() < 0.5 { continue; }
            let n = ny * GW + nx;
            placed[n] = 1;
            order[n] = count;
            from_room[n] = here;
            count = count + 1;
            queue[tail] = n;
            tail = tail + 1;
        }
    }
}

fn build(round: i64, target: i64, skip: bool) {
    seed = 31 + round * 577 + target * 13;
    // Not every try reaches the room count, so start over until one does.
    var tries = 0;
    grow(target, skip);
    while count < target && tries < 60 {
        grow(target, skip);
        tries = tries + 1;
    }

    // Distance from the start, room by room, in the order they were added.
    for i in 63 { dist[i] = 0; }
    var k = 1;
    while k < count {
        for i in 63 {
            if placed[i] == 1 && order[i] == k { dist[i] = dist[from_room[i]] + 1; }
        }
        k = k + 1;
    }
    role[(GH / 2) * GW + GW / 2] = 1;

    // Dead ends: rooms with one door, apart from the start. The farthest becomes the boss room,
    // and the next two become the treasure room and the shop.
    dead_ends = 0;
    for pass in 4 {
        // pass 0 boss, 1 treasure, 2 shop, 3 nothing more
        if pass == 3 { continue; }
        var best = -1;
        var best_d = -1;
        for i in 63 {
            if placed[i] == 0 || role[i] != 0 { continue; }
            if doors(i % GW, i / GW) != 1 { continue; }
            // The boss is the farthest dead end. The others are picked from what is left.
            let score = if pass == 0 { dist[i] * 10 + (i % 7) } else { (i * 7 + round * 3) % 50 };
            if score > best_d { best_d = score; best = i; }
        }
        if best >= 0 { role[best] = (2 + pass) as u8; }
    }
    for i in 63 {
        if placed[i] == 1 && doors(i % GW, i / GW) == 1 && i != (GH / 2) * GW + GW / 2 { dead_ends = dead_ends + 1; }
    }
}

let ROLE_COL = ["#6e78b0", "#46c2a0", "#d9534f", "#ffd447", "#4fb0ff"];
let ROLE_NAME = ["", "start", "boss", "loot", "shop"];

export "floor-layout" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let target = clamp(number_control("rooms", 14) as i64, 6, 24);
    let skip = toggle("skip");
    let special = toggle("special");
    let round = floor(time / ROUND) as i64;
    if round != built_round || target != built_rooms || skip != built_skip {
        built_round = round;
        built_rooms = target;
        built_skip = skip;
        build(round, target, skip);
    }
    let t = time - round * ROUND;
    draw_image("bg/planks.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.74)");

    // The grid the rooms can use.
    for y in GH {
        for x in GW { rect(OX + x * CW + 8, OY + y * CH + 6, 1, 1, "#262540"); }
    }

    // Rooms appear in the order they were added, spread over about three and a half seconds.
    let step = 3.4 / target;
    let growth_end = 0.4 + step * count;
    var newest = -1;
    for i in 63 {
        if placed[i] == 0 { continue; }
        let when = 0.4 + step * order[i];
        if t >= when { newest = max(newest, order[i]); }
    }

    // Doors first, so the rooms sit on top of them.
    for i in 63 {
        if placed[i] == 0 || from_room[i] < 0 { continue; }
        if t < 0.4 + step * order[i] { continue; }
        let a = from_room[i];
        let ax = OX + (a % GW) * CW + 8;
        let ay = OY + (a / GW) * CH + 6;
        let bx = OX + (i % GW) * CW + 8;
        let by = OY + (i / GW) * CH + 6;
        line(ax, ay, bx, by, "#c9cbe0");
    }

    for i in 63 {
        if placed[i] == 0 { continue; }
        let when = 0.4 + step * order[i];
        if t < when { continue; }
        let grow_in = min(1.0, (t - when) / 0.18);
        // Rooms are 14 by 11 whole stage units; a new room pops open from its centre.
        let w = floor(14.0 * grow_in + 0.5);
        let h = floor(11.0 * grow_in + 0.5);
        let cx = OX + (i % GW) * CW + 8;
        let cy = OY + (i / GW) * CH + 6;
        let x0 = cx - floor(w / 2);
        let y0 = cy - floor(h / 2);
        var kind = 0;
        // Once the walk is over, the special rooms are revealed one after another.
        let job: i64 = role[i];
        if special && job > 0 && t > growth_end + 0.4 + 0.35 * (job - 1) { kind = job; }
        if order[i] == 0 { kind = 1; }
        rect(x0, y0, w, h, ROLE_COL[kind]);
        rect(x0 + 1, y0 + 1, w - 2, h - 2, if kind == 0 { "#242340" } else { "#12111f" });
        if kind > 0 && grow_in >= 1.0 {
            label(ROLE_NAME[kind], cx, cy - 1.6, ROLE_COL[kind], 3.2, 1.0);
        }
        // Dead ends get a marker before they get a job.
        if special && kind == 0 && t > growth_end + 0.1 && doors(i % GW, i / GW) == 1 {
            ring(cx, cy, 2.2, "#ffb347");
        }
    }

    // The room whose neighbours are being looked at right now.
    if t < growth_end && newest > 0 {
        for i in 63 {
            if placed[i] == 1 && order[i] == newest {
                let a = from_room[i];
                box(OX + (a % GW) * CW, OY + (a / GW) * CH, CW - 1, CH - 1, "#ffffff");
            }
        }
    }

    label("rooms", 3, 4, "#8d93b8", 4.0);
    label_number(min(count, newest + 1), 0, 20, 4, "#f3f4ff", 4.0);
    label("dead ends", 157, 4, "#8d93b8", 4.0, 2.0);
    label_number(if t > growth_end + 0.1 { dead_ends } else { 0 }, 0, 157, 11, "#ffb347", 5.0, 2.0);
}
