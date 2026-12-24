namespace floor_layout_lesson;
import stage;
import kit;
import std;
import math;

// A floor of rooms on a grid. Start in the middle and walk outwards: each room looks at its four
// neighbours and may add one. Rooms with a single door are dead ends, and dead ends are where the
// special rooms go.

let GW = 9;
let GH = 7;
let CW = 16.0;        // size of one grid cell on the stage
let CH = 16.0;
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

let ROLE_COL = ["#ffffff", "#7dffc8", "#ff9aa4", "#ffe27a", "#9cdcff"];
let ROLE_NAME = ["", "START", "BOSS", "LOOT", "SHOP"];

// The way from the start to the boss room, last room first.
var path: i64[63] = [0; 63];
var path_len = 0;
fn find_path() {
    path_len = 0;
    for i in 63 {
        if placed[i] == 1 && role[i] == 2 {
            var at = i;
            while at >= 0 {
                path[path_len] = at;
                path_len = path_len + 1;
                at = from_room[at];
            }
        }
    }
}

let RW = 13.0;       // the size of a room, a little smaller than its cell
let WALL = 4.2;

// One side of a room: a whole wall, or two stubs with a doorway between them.
fn side(yaw: f64, open: bool, c: const u8[:], cap: const u8[:]) {
    push3(0, 0, 0, yaw);
    if open {
        for k in 2 {
            let s = k * 2 - 1.0;
            shape3(ROUND, s * 4.5, -RW / 2 + 0.6, 1.8, 4, 1.4, WALL, c);
            shape3(ROUND, s * 4.5, -RW / 2 + 0.6, WALL, 4.4, 1.9, 0.9, cap);
        }
    } else {
        shape3(ROUND, 0, -RW / 2 + 0.6, 1.8, RW, 1.4, WALL, c);
        shape3(ROUND, 0, -RW / 2 + 0.6, WALL, RW + 0.4, 1.9, 0.9, cap);
    }
    pop3();
}

let TILES = ["#c9b8ff", "#8df0c8", "#ff9a94", "#ffe07a", "#9cdcff"];
let TILES2 = ["#b7a2fa", "#66dcae", "#f57c7c", "#ffcc4a", "#74c4f8"];
let WALLS = ["#8d6fe8", "#2fae86", "#d93a55", "#e8942a", "#3a86dc"];

fn chamber(i: i64, job: i64, time: f64, newest: i64) {
    let x = i % GW;
    let y = i / GW;
    // A rounded island under each room.
    shape3(ROCK, 0, 0, -5, 15, 15, 9, "#ff9fc6", 0, i);
    shape3(ROCK, 0, 0, -10, 9, 9, 9, "#e07ab0", 0, i * 2);
    shape3(ROUND, 0, 0, -0.9, RW + 0.6, RW + 0.6, 2, WALLS[job]);
    for k in 9 {
        shape3(BLOCK, (k % 3 - 1) * 4.0, (k / 3 - 1) * 4.0, 0.1, 3.9, 3.9, 0.6, if k % 2 == 0 { TILES[job] } else { TILES2[job] });
    }
    let there = [is_room(x, y - 1), is_room(x + 1, y), is_room(x, y + 1), is_room(x - 1, y)];
    let next = [i - GW, i + 1, i + GW, i - 1];
    for k in 4 { side(k * PI / 2, there[k] && order[next[k]] <= newest, WALLS[job], "#fff6ea"); }
    if job == 0 {
        // Something small in most plain rooms, away from the middle where people walk.
        let kind = (i * 5 + 3) % 4;
        if kind == 0 { shape3(DRUM, -3.7, -3.4, 1.8, 2.8, 2.8, 3.2, "#ffb052"); shape3(DRUM, -3.7, -3.4, 2, 3.1, 3.1, 0.5, "#8a4a30"); }
        if kind == 1 { shape3(ROUND, 3.6, -3.4, 1.7, 2.9, 2.9, 2.9, "#ffb052", 0, 0.3); }
        if kind == 2 { rod3(3.8, -3.6, 0, 3.8, -3.6, 2.6, 0.5, "#fff4e4"); shape3(BALL, 3.8, -3.6, 3, 3.6, 3.6, 2.6, "#ff5f94"); }
    } else if job == 1 {
        rod3(-3.8, -3.6, 0, -3.8, -3.6, 10, 0.4, "#ffffff");
        for k in 3 { shape3(BLOCK, -2.8 + k * 1.6, -3.6 + 0.4 * sin(time * 6 - k), 8.3, 1.7, 0.4, 3, "#ff5f7c"); }
    } else if job == 2 {
        // The boss: a jelly king that breathes.
        let b = 1 + 0.09 * sin(time * 5);
        push3(0, 0.6, 0, 0, 0.5);
        shape3(BALL, 0, -1, 3.4 * b, 9 / b, 8.4 / b, 7.6 * b, "#7a2ae0");
        for k in 2 {
            let s = k * 2 - 1.0;
            shape3(BALL, s * 1.8, 2.5, 4.2 * b, 2, 1.4, 2.6, "#ffffff");
            shape3(BALL, s * 1.6, 3.2, 4.1 * b, 0.9, 0.7, 1.4, "#24104a");
        }
        shape3(DRUM, 0, -1, 7.4 * b, 5, 5, 1.6, "#ffd23c", METAL);
        for k in 5 { shape3(CONE, 2.1 * cos(k * 1.257 + 0.3), -1 + 2.1 * sin(k * 1.257 + 0.3), 9 * b, 1.4, 1.4, 2.4, "#ffd23c", METAL); }
        pop3();
    } else if job == 3 {
        shape3(ROUND, 0, -1, 2.2, 7.4, 5, 3.8, "#b8562c");
        push3(0, -3.2, 4.2, 0, -0.75 - 0.08 * sin(time * 3));
        shape3(ROUND, 0, 2.4, 0.8, 7.6, 5.2, 1.8, "#d0683a");
        pop3();
        for k in 7 { shape3(BALL, (k % 4 - 1.5) * 1.5, -1.6 + (k / 4) * 1.7, 4.4, 1.9, 1.9, 1.5, "#ffd62e", METAL); }
        shape3(ROUND, 0, 1.6, 2.8, 1.6, 0.6, 1.8, "#ffd62e", METAL);
        shape3(GEM, 0, -1, 9 + sin(time * 4), 2, 2, 3, "#5ff0ff", NEON, time * 2);
    } else {
        for k in 2 { rod3(k * 7 - 3.5, 0.4, 0, k * 7 - 3.5, 0.4, 6.4, 0.4, "#fff4e4"); }
        shape3(ROUND, 0, 0.6, 1.8, 8.4, 2.4, 2.8, "#a8602c");
        for k in 5 { shape3(ROUND, (k - 2) * 1.8, -0.6, 7, 1.8, 5.6, 1, if k % 2 == 0 { "#ff5f7c" } else { "#ffffff" }, 0, 0, -0.32); }
        for k in 3 { shape3(BALL, k * 2.4 - 2.4, 1.2, 3.9, 1.6, 1.6, 2, ["#ff5f94", "#4fe07c", "#ffd23c"][k]); }
    }
}

// The hero stands in the room whose neighbours are being tried. Once the special rooms are
// in place, it walks from the start all the way to the boss.
fn hero(here: i64, walk: f64, time: f64) {
    var x = (here % GW) * CW;
    var y = (here / GW) * CH + 2.4;
    var yaw = 0.0;
    var moving = false;
    if walk > 0 && path_len > 1 {
        let u = min(walk, 1.0) * (path_len - 1.55);
        let k = min(floor(u) as i64, path_len - 2);
        let a = path[path_len - 1 - k];
        let b = path[path_len - 2 - k];
        let f = u - k;
        x = mix_value((a % GW) as f64, (b % GW) as f64, f) * CW;
        y = mix_value((a / GW) as f64, (b / GW) as f64, f) * CH + 1;
        moving = walk < 1;
        yaw = atan2((b / GW - a / GW) as f64, (b % GW - a % GW) as f64) - PI / 2;
        // Keep its face toward the camera, even when it walks away.
        yaw = clamp(wrap_angle(yaw), -1.1, 1.1);
    }
    push3(x, y, 0.4 + (if moving { 0.0 } else { 1.4 * abs(sin(time * 7)) }), 0, 0.6, 0, 0.7);
    push3(0, 0, 0, yaw);
    bot3(if moving { time * 16 } else { 0.0 }, "#ffffff");
    pop3();
    pop3();
}

fn dead_ring(i: i64, time: f64) {
    let x = (i % GW) * CW;
    let y = (i / GW) * CH;
    let r = 4 + 0.5 * sin(time * 8);
    for k in 18 {
        let a = k * PI / 9;
        rod3(x + r * cos(a), y + r * sin(a), 5.4, x + r * cos(a + PI / 9), y + r * sin(a + PI / 9), 5.4, 0.65, "#ff8a1e", NEON);
    }
}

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
        find_path();
    }
    let t = time - round * ROUND;
    // Fit the completed floor so the view stays still as new rooms arrive.
    var lo_x = GW;
    var hi_x = 0;
    var lo_y = GH;
    var hi_y = 0;
    for i in 63 {
        if placed[i] == 0 { continue; }
        lo_x = min(lo_x, i % GW);
        hi_x = max(hi_x, i % GW);
        lo_y = min(lo_y, i / GW);
        hi_y = max(hi_y, i / GW);
    }
    let zoom = min(1.7, min(150.0 / ((hi_x - lo_x + 1) * CW), 92.0 / ((hi_y - lo_y + 1) * CH * 0.9 + 6)));
    scene3(time, 0, 1.02, zoom, "#5fc4ff", "#ffd3ee", (lo_x + hi_x) * CW / 2, (lo_y + hi_y) * CH / 2 - 2, 1, 650);
    // Clouds far below.
    for i in 34 {
        let x = 64 + (scenic_seed(i) - 0.5) * 260 + 5 * sin(time * 0.2 + i);
        let y = 40 + (scenic_seed(i + 50) - 0.5) * 210;
        for k in 3 { shape3(BALL, x + k * 11 - 11, y + (k % 2) * 4, -46, 21 - 6 * abs(k - 1.0), 16 - 4 * abs(k - 1.0), 9, if i % 3 == 0 { "#ffeaf6" } else { "#ffffff" }); }
    }
    let step = 3.4 / target;
    let growth_end = 0.4 + step * count;
    let newest = clamp(floor((t - 0.4) / step) as i64, -1, count - 1);
    let start = (GH / 2) * GW + GW / 2;
    var jobs: i64[63] = [0; 63];
    var parent = -1;
    for i in 63 {
        if placed[i] == 0 || order[i] > newest { continue; }
        let x = (i % GW) * CW;
        let y = (i / GW) * CH;
        let a = from_room[i];
        if a >= 0 {
            // A little plank bridge through the doorway to the room that added this one.
            let dx = (a % GW) * CW - x;
            let dy = (a / GW) * CH - y;
            push3(x + dx / 2, y + dy / 2, 0, atan2(dy, dx));
            for k in 4 { shape3(ROUND, k * 1.4 - 2.1, 0, 0.1, 1.25, 4.4, 0.8, if k % 2 == 0 { "#ffb870" } else { "#f09a50" }); }
            pop3();
            if order[i] == newest && t < growth_end { parent = a; }
        }
        let job: i64 = role[i];
        if job == 1 || (special && t > growth_end + 0.4 + 0.35 * (job - 1)) { jobs[i] = job; }
        // Each room pops in a little too big and settles.
        let u = clamp((t - 0.4 - step * order[i]) / 0.26, 0.01, 1.0);
        let pop = u * (1 + 0.5 * (1 - u) * sin(u * PI));
        push3(x, y, -5 * (1 - u), 0, 0, 0, pop);
        chamber(i, jobs[i], time, newest);
        pop3();
    }
    let walk_at = growth_end + 1.7;
    if newest >= 0 { hero(if parent >= 0 { parent } else { start }, if special { (t - walk_at) / (ROUND - 0.5 - walk_at) } else { 0.0 }, time); }
    // Orange rings hover over the dead ends that have no special room yet.
    for i in 63 {
        if special && t > growth_end + 0.1 && placed[i] == 1 && jobs[i] == 0 && doors(i % GW, i / GW) == 1 { dead_ring(i, time); }
    }
    finish3();
    if parent >= 0 {
        // The white box: the room being asked about its neighbours.
        let x = (parent % GW) * CW;
        let y = (parent / GW) * CH;
        let h = 7.6;
        for k in 4 {
            let ax = if k == 0 || k == 3 { -h } else { h };
            let ay = if k < 2 { -h } else { h };
            let bx = if k < 2 { h } else { -h };
            let by = if k == 0 || k == 3 { -h } else { h };
            line_w(screen3(0, x + ax, y + ay, 3), screen3(1, x + ax, y + ay, 3), screen3(0, x + bx, y + by, 3), screen3(1, x + bx, y + by, 3), WHITE, 1.3);
        }
    }
    for i in 63 {
        if placed[i] == 0 || order[i] > newest || jobs[i] == 0 { continue; }
        let x = screen3(0, (i % GW) * CW, (i / GW) * CH + 7.6, 0);
        let y = screen3(1, (i % GW) * CW, (i / GW) * CH + 7.6, 0);
        let wide = ROLE_NAME[jobs[i]].len * 2.5 + 4.4;
        round_rect(x - wide / 2, y - 2.6, wide, 5.6, 2, "rgba(44,26,110,0.92)");
        label(ROLE_NAME[jobs[i]], x, y - 1.7, ROLE_COL[jobs[i]], 3.8, 1);
    }
    round_rect(3, 3, 38, 9.4, 3, "rgba(44,26,110,0.92)");
    label("ROOMS", 7, 5.6, "#d9ccff", 4.4);
    label_number(newest + 1, 0, 37, 5.4, WHITE, 4.8, 2);
    round_rect(106, 3, 51, 9.4, 3, "rgba(44,26,110,0.92)");
    label("DEAD ENDS", 110, 5.6, "#d9ccff", 4.4);
    label_number(if t > growth_end + 0.1 { dead_ends } else { 0 }, 0, 153, 5.4, "#ffb04a", 4.8, 2);
}
