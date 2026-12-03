namespace ink_paint_lesson;
import stage;
import std;
import math;

// The ink map: one number per floor pixel. Nothing here is an object. A shot stamps a blob into it.
var owner: u8[16000] = [0; 16000];   // 0 bare floor, 1 pink team, 2 green team
var thick: u8[16000] = [0; 16000];   // how deep the ink is; it bulges in the middle and thins to the rim
var pixels: u8[64000] = [0; 64000];

let ROUND = 26.0;     // seconds before the floor is scrubbed and the match restarts
let RATE = 0.075;     // seconds between shots
let FLIGHT = 0.22;    // seconds a shot spends in the air before it lands

struct Shot { t: f64 = -9, team: i64 = 0, x: f64 = 0, y: f64 = 0, tx: f64 = 0, ty: f64 = 0 }
struct Squid { x: f64 = 0, y: f64 = 0, dir: f64 = 0, dist: f64 = 0, goal_x: f64 = 0, goal_y: f64 = 0, next: f64 = 0, speed: f64 = 0 }
var shots = [Shot {}; 24];
var shot_i = 0;
var queue_r = [0.0; 24];
var pink = Squid { 40.0, 50.0, 0.0, 0.0, 40.0, 50.0, 0.0, 0.0 };
var green = Squid { 120.0, 50.0, 0.0, 0.0, 120.0, 50.0, 0.0, 0.0 };
var round_start = 0.0;
var fire_clock = 0.0;
var seed = 7.0;

fn rnd() -> f64 {
    let s = sin(seed * 12.9898 + 4.1414) * 43758.5453;
    seed = seed + 1.0;
    return s - floor(s);
}

fn rgb_of(team: i64) -> f64[3] {
    if team == 1 { return [255.0, 46.0, 150.0]; }
    return [150.0, 240.0, 30.0];
}

// Stamp one splat: a ragged disc whose depth rises toward the middle.
fn stamp(team: i64, cx: f64, cy: f64, radius: f64) {
    let a = rnd() * 6.28;
    let b = rnd() * 6.28;
    let reach = radius * 1.4;
    for j in 100 {
        if abs(j - cy) > reach { continue; }
        for i in 160 {
            let dx = i - cx;
            let dy = j - cy;
            if abs(dx) > reach { continue; }
            let d = hypot(dx, dy);
            let ang = atan2(dy, dx);
            let rr = radius * (1 + 0.2 * sin(3 * ang + a) + 0.12 * sin(5 * ang + b));
            if d >= rr { continue; }
            let k = 90 + 160 * sqrt(1 - d / rr);
            let idx = j * 160 + i;
            if owner[idx] == team as u8 {
                if k > thick[idx] { thick[idx] = k as u8; }
            } else {
                owner[idx] = team as u8;
                thick[idx] = k as u8;
            }
        }
    }
}

fn ink_at(x: f64, y: f64) -> i64 {
    let i = clamp(floor(y), 0.0, 99.0) * 160 + clamp(floor(x), 0.0, 159.0);
    return owner[i as i64] as i64;
}

fn fire(time: f64, team: i64, sx: f64, sy: f64, tx: f64, ty: f64, size: f64) {
    shots[shot_i] = Shot { t: time, team: team, x: sx, y: sy, tx: tx, ty: ty };
    // The splat is stamped into the map when the shot lands, plus a few spatter drops around it.
    queue_r[shot_i] = size;
    shot_i = (shot_i + 1) % 24;
}


// Squids go where the ink is not theirs. They walk faster over their own colour and slower through rivals'.
fn move_squid(s: Squid&, team: i64, time: f64, dt: f64, boost: bool, steer: bool, tx: f64, ty: f64) {
    if time > s.next || hypot(s.goal_x - s.x, s.goal_y - s.y) < 3 {
        s.goal_x = 14 + 132 * rnd();
        s.goal_y = 16 + 74 * rnd();
        s.next = time + 2.2;
    }
    let gx = if steer { tx } else { s.goal_x };
    let gy = if steer { ty } else { s.goal_y };
    let under = ink_at(s.x, s.y);
    var mult = 1.0;
    if boost {
        if under == team { mult = 1.9; } else if under != 0 { mult = 0.45; }
    }
    s.speed = 22 * mult;
    let dx = gx - s.x;
    let dy = gy - s.y;
    let d = max(hypot(dx, dy), 0.001);
    let step = min(d, s.speed * dt);
    s.x = clamp(s.x + dx / d * step, 6.0, 154.0);
    s.y = clamp(s.y + dy / d * step, 12.0, 92.0);
    if d > 1 { s.dir = atan2(dy, dx); }
    s.dist = s.dist + step;
}

fn digit(n: i64, x: f64, y: f64, colour: const u8[:]) {
    let rows = match n {
        0 => ["111", "101", "101", "101", "111"],
        1 => ["010", "110", "010", "010", "111"],
        2 => ["111", "001", "111", "100", "111"],
        3 => ["111", "001", "111", "001", "111"],
        4 => ["101", "101", "111", "001", "001"],
        5 => ["111", "100", "111", "001", "111"],
        6 => ["111", "100", "111", "101", "111"],
        7 => ["111", "001", "010", "010", "010"],
        8 => ["111", "101", "111", "101", "111"],
        _ => ["111", "101", "111", "001", "111"],
    };
    for r in 5 {
        for c in 3 {
            if rows[r][c] == '1' { rect(x + c, y + r, 1, 1, colour); }
        }
    }
}

fn percent(p: i64, x: f64, y: f64, colour: const u8[:]) {
    if p >= 100 { digit(1, x, y, colour); digit(0, x + 4, y, colour); digit(0, x + 8, y, colour); return; }
    if p >= 10 { digit(p / 10, x + 2, y, colour); }
    digit(p % 10, x + 6, y, colour);
}

fn clear_map() {
    for i in 16000 { owner[i] = 0; thick[i] = 0; }
}

fn height(x: i64, y: i64) -> f64 {
    let i = clamp(y, 0, 99) * 160 + clamp(x, 0, 159);
    return thick[i] as f64;
}

export "ink-paint" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let size = number_control("size", 1);
    let gloss = number_control("gloss", 0.8);
    let boost = toggle("speed");
    load_texture("slate");
    let step = min(dt, 0.05);

    if time < round_start || time - round_start > ROUND {
        round_start = time;
        clear_map();
        pink = Squid { 40.0, 50.0, 0.0, 0.0, 40.0, 50.0, 0.0, 0.0 };
        green = Squid { 120.0, 50.0, 0.0, 0.0, 120.0, 50.0, 0.0, 0.0 };
    }

    // The bots wander. Pointing sends the pink squid toward the pointer, and it sprays there.
    move_squid(pink, 1, time, step, boost, hover, px, py);
    move_squid(green, 2, time, step, boost, false, 0, 0);

    fire_clock += step;
    if fire_clock >= RATE {
        fire_clock = 0;
        // Each shot is aimed ahead of its squid, so the trail of ink is laid in front of it.
        let pa = if hover { atan2(py - pink.y, px - pink.x) } else { pink.dir };
        let pr = if hover { min(hypot(px - pink.x, py - pink.y), 34.0) } else { 12 + 16 * rnd() };
        let r1 = (3.2 + 2.4 * rnd()) * size;
        fire(time, 1, pink.x, pink.y, pink.x + cos(pa) * pr + (rnd() - 0.5) * 6, pink.y + sin(pa) * pr + (rnd() - 0.5) * 6, r1);
        let gr = 12 + 16 * rnd();
        let r2 = (3.2 + 2.4 * rnd()) * size;
        fire(time, 2, green.x, green.y, green.x + cos(green.dir) * gr + (rnd() - 0.5) * 6, green.y + sin(green.dir) * gr + (rnd() - 0.5) * 6, r2);
    }

    // Land the shots that have finished their flight.
    for k in 24 {
        let s = shots[k];
        if queue_r[k] > 0 && time - s.t >= FLIGHT {
            stamp(s.team, s.tx, s.ty, queue_r[k]);
            for m in 3 {
                stamp(s.team, s.tx + (rnd() - 0.5) * 14 * size, s.ty + (rnd() - 0.5) * 14 * size, (0.8 + 0.8 * rnd()) * size);
            }
            queue_r[k] = 0;
        }
    }

    // The floor shader: look the ink map up for every pixel, then light it from the top-left.
    var a_count = 0;
    var b_count = 0;
    for y in 100 {
        for x in 160 {
            let i = y * 160 + x;
            let floor_rgb = texel(x, y);
            let who = owner[i] as i64;
            var r = floor_rgb[0] * 0.8;
            var g = floor_rgb[1] * 0.8;
            var b = floor_rgb[2] * 0.8;
            if who != 0 {
                if who == 1 { a_count += 1; } else { b_count += 1; }
                let ink = rgb_of(who);
                let depth = thick[i] as f64 / 255;
                let lum = (floor_rgb[0] + floor_rgb[1] + floor_rgb[2]) / 765;
                let base = 0.7 + 0.35 * depth + 0.12 * lum;
                r = ink[0] * base;
                g = ink[1] * base;
                b = ink[2] * base;
            }
            // Slope of the ink surface. Where the ink ends, the height drops from "deep" to 0, so
            // the rim gets a steep slope: lit on the side facing the light, dark on the other.
            let gx = height(x - 1, y) - height(x + 1, y);
            let gy = height(x, y - 1) - height(x, y + 1);
            let lit = clamp((gx + gy) / 200, -1.0, 1.0);
            if who != 0 || height(x - 1, y - 1) + height(x + 1, y + 1) > 0 {
                let shine = max(0.0, lit);
                let glint = gloss * 230 * shine * shine;
                let dark = 1 - gloss * 0.5 * max(0.0, -lit);
                r = r * dark + glint;
                g = g * dark + glint;
                b = b * dark + glint;
            }
            put_rgb(pixels[..], x, y, r, g, b);
        }
    }
    pixel_buffer(pixels[..], 160, 100);

    // Droplets in flight.
    for k in 24 {
        let s = shots[k];
        let u = (time - s.t) / FLIGHT;
        if u >= 0 && u < 1 {
            let c = rgb_of(s.team);
            let x = mix_value(s.x, s.tx, u);
            let y = mix_value(s.y, s.ty, u) - 10 * sin(PI * u);
            rect(x - 1, y - 1, 2, 2, if s.team == 1 { "#ffd0ea" } else { "#e9ffb0" });
        }
    }

    // The two squids: a ring under each tells the colour it sprays, and its pace shows what it stands on.
    for t in 2 {
        let s = if t == 0 { pink } else { green };
        let col = if t == 0 { MAG } else { "#b3ff2e" };
        opacity(0.5);
        ell(s.x, s.y + 3, 6, 2.5, "#000000");
        opacity(1);
        save();
        scale(1.1, 1.1);
        courier(s.x / 1.1, s.y / 1.1, s.dir, s.dir, s.dist / 1.1);
        restore();
        ring(s.x, s.y, 7, col);
    }

    // Coverage meter: share of the floor each colour holds, from the ink map itself.
    let a_pct = a_count * 100 / 16000;
    let b_pct = b_count * 100 / 16000;
    rect(0, 0, 160, 11, "#000000aa");
    rect(10, 2, 140, 3, "#333344");
    rect(10, 2, a_count * 140 / 16000, 3, MAG);
    rect(150 - b_count * 140 / 16000, 2, b_count * 140 / 16000, 3, "#b3ff2e");
    percent(a_pct, 2, 6, MAG);
    percent(b_pct, 144, 6, "#b3ff2e");
}
