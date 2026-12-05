namespace room_scroll_lesson;
import stage;
import kit;
import std;
import math;

// A world of 3 x 3 rooms, each exactly one screen (160 x 100, in tiles of 10). The camera
// is locked to one room. When the hero walks out through a doorway, play pauses, the camera
// slides one room over, and the hero ends up a few steps inside the new room.

let LOOP = 22.0;
let TILE = 10.0;
let ROOM_W = 160.0;
let ROOM_H = 100.0;
let COLS = 3;
let ROWS = 3;
let SPEED = 64.0;
let REACH = 3.5;       // half the size of the hero's box
let NUDGE = 14.0;      // how far inside the new room the hero is put

struct World {
    x: f64 = 30, y: f64 = 150,
    rx: i64 = 0, ry: i64 = 1,           // the room the camera is locked to
    cam_x: f64 = 0, cam_y: f64 = 100,   // top left of the view, in the world
    // A slide: how long it has run, where it goes, and where the hero walks to meanwhile.
    slide: f64 = -1, to_rx: i64 = 0, to_ry: i64 = 0,
    from_x: f64 = 0, from_y: f64 = 0, to_x: f64 = 0, to_y: f64 = 0,
    face_x: f64 = 1, face_y: f64 = 0,
    wp: i64 = 0,
    local: f64 = 0,                     // time since the hero came into this room
    frozen: f64 = 0,                    // the same, held still in the room that was left
    walk: f64 = 0,
    moving: bool = false,
    free: bool = false,
}
var w = World {};

// The hero walks a loop through the doorways: along the middle row, up, back along the top, down.
let WP_X = [400.0, 400.0, 80.0, 80.0, 30.0];
let WP_Y = [150.0, 50.0, 50.0, 150.0, 150.0];

// ---- the rooms ----

let FLOOR_A = ["#5aa84e", "#d8c088", "#d6e4f0", "#7ab852", "#9c9082", "#d09050", "#3f8a52", "#6a94b6", "#b0829c"];
let FLOOR_B = ["#52a048", "#cdb67e", "#cadbea", "#72ae4a", "#948a7c", "#c4884a", "#398048", "#628cae", "#a67a94"];

let FLOOR = 0;
let WALL = 1;
let TREE = 2;
let ROCK = 3;
let POND = 4;

fn room_exists(rx: i64, ry: i64) -> bool { rx >= 0 && ry >= 0 && rx < COLS && ry < ROWS }

// What stands on the tile (gx, gy), counted over the whole world.
fn tile_kind(gx: i64, gy: i64) -> i64 {
    let rx = floor(gx / 16.0) as i64;
    let ry = floor(gy / 10.0) as i64;
    if !room_exists(rx, ry) { return WALL; }
    let lx = gx - rx * 16;
    let ly = gy - ry * 10;
    // The outer wall, with a doorway in the middle of each side that has a neighbour.
    if lx == 0 || lx == 15 || ly == 0 || ly == 9 {
        if (lx == 0 || lx == 15) && (ly == 4 || ly == 5) && room_exists(if lx == 0 { rx - 1 } else { rx + 1 }, ry) { return FLOOR; }
        if (ly == 0 || ly == 9) && (lx == 7 || lx == 8) && room_exists(rx, if ly == 0 { ry - 1 } else { ry + 1 }) { return FLOOR; }
        return WALL;
    }
    // Keep a cross of floor between the doorways.
    if lx == 7 || lx == 8 || ly == 4 || ly == 5 { return FLOOR; }
    // Four corners. One is left empty for the critters, the others get a trees, rocks or a pond.
    let qx = if lx < 7 { 0 } else { 1 };
    let qy = if ly < 4 { 0 } else { 1 };
    let q = qy * 2 + qx;
    if q == (rx * 2 + ry * 3) % 4 { return FLOOR; }
    let kind = (rx * 7 + ry * 5 + q * 3) % 4;
    let ax = if qx == 0 { lx - 1 } else { 14 - lx };   // steps in from the nearest side wall
    let ay = if qy == 0 { ly - 1 } else { 8 - ly };
    if kind == 1 && ax + ay <= 1 { return TREE; }
    if kind == 2 && ax <= 1 && ay <= 1 { return ROCK; }
    if kind == 3 && ax >= 1 && ax <= 3 && ay <= 1 { return POND; }
    return FLOOR;
}

fn solid_at(x: f64, y: f64) -> bool {
    return tile_kind(floor(x / TILE) as i64, floor(y / TILE) as i64) != FLOOR;
}

fn blocked(x: f64, y: f64) -> bool {
    return solid_at(x - REACH, y - REACH) || solid_at(x + REACH, y - REACH)
        || solid_at(x - REACH, y + REACH) || solid_at(x + REACH, y + REACH);
}

// Where the critters of a room start, and how they wander.
fn critter_spot(rx: i64, ry: i64) -> f64[2] {
    let q = (rx * 2 + ry * 3) % 4;
    let cx = if q % 2 == 0 { 40.0 } else { 120.0 };
    let cy = if q < 2 { 22.0 } else { 76.0 };
    return [rx * ROOM_W + cx, ry * ROOM_H + cy];
}

// ---- the hero ----

fn step(scroll: bool, slide_time: f64) {
    let t = sim_time();
    let dx = WP_X[w.wp] - w.x;
    let dy = WP_Y[w.wp] - w.y;
    var auto = Input {};
    if abs(dx) > abs(dy) { auto = Input { x: if dx > 0 { 1.0 } else { -1.0 } }; } else { auto = Input { y: if dy > 0 { 1.0 } else { -1.0 } }; }
    let c = tick(auto);

    if w.slide >= 0 {
        // Play is paused. Only the camera and the hero's few steps move.
        w.slide += STEP;
        let u = min(1.0, w.slide / slide_time);
        let e = ease_in_out(u);
        w.cam_x = mix_value(w.rx * ROOM_W, w.to_rx * ROOM_W, e);
        w.cam_y = mix_value(w.ry * ROOM_H, w.to_ry * ROOM_H, e);
        w.x = mix_value(w.from_x, w.to_x, u);
        w.y = mix_value(w.from_y, w.to_y, u);
        w.walk += STEP * 9;
        w.moving = true;
        if u >= 1 {
            w.rx = w.to_rx;
            w.ry = w.to_ry;
            w.slide = -1;
            w.local = 0;
        }
        return;
    }

    // Walk, one axis at a time, so the hero slides along walls.
    let mx = c.x * SPEED * STEP;
    let my = c.y * SPEED * STEP;
    if !blocked(w.x + mx, w.y) { w.x += mx; }
    if !blocked(w.x, w.y + my) { w.y += my; }
    w.moving = c.x != 0 || c.y != 0;
    if w.moving {
        w.face_x = c.x;
        w.face_y = c.y;
        w.walk += STEP * 9;
    }
    w.local += STEP;
    if hypot(WP_X[w.wp] - w.x, WP_Y[w.wp] - w.y) < 4 { w.wp = (w.wp + 1) % 5; }

    if scroll {
        w.cam_x = w.rx * ROOM_W;
        w.cam_y = w.ry * ROOM_H;
        // Leaving the room through a doorway starts a slide.
        let ox = w.x - w.rx * ROOM_W;
        let oy = w.y - w.ry * ROOM_H;
        var sx = 0;
        var sy = 0;
        if ox < 0 { sx = -1; } else if ox > ROOM_W { sx = 1; } else if oy < 0 { sy = -1; } else if oy > ROOM_H { sy = 1; }
        if (sx != 0 || sy != 0) && room_exists(w.rx + sx, w.ry + sy) {
            w.slide = 0;
            w.to_rx = w.rx + sx;
            w.to_ry = w.ry + sy;
            w.from_x = w.x;
            w.from_y = w.y;
            // The hero is put a little way inside the new room, so it is not standing in the doorway.
            w.to_x = w.x + sx * NUDGE;
            w.to_y = w.y + sy * NUDGE;
            w.frozen = w.local;
        }
    } else {
        // A free camera follows the hero and stops at the edge of the world.
        let gx = clamp(w.x - 80, 0.0, (COLS - 1) * ROOM_W);
        let gy = clamp(w.y - 50, 0.0, (ROWS - 1) * ROOM_H);
        let k = 1 - exp(-STEP * 10);
        w.cam_x += (gx - w.cam_x) * k;
        w.cam_y += (gy - w.cam_y) * k;
        w.rx = clamp(floor(w.x / ROOM_W) as i64, 0, COLS - 1);
        w.ry = clamp(floor(w.y / ROOM_H) as i64, 0, ROWS - 1);
    }
}

// ---- drawing ----

fn draw_room(rx: i64, ry: i64, time: f64) {
    let a = FLOOR_A[(rx + ry * 3) % 9];
    let b = FLOOR_B[(rx + ry * 3) % 9];
    for ty in 0..10 {
        for tx in 0..16 {
            let gx = rx * 16 + tx;
            let gy = ry * 10 + ty;
            let x = gx * TILE;
            let y = gy * TILE;
            rect(x, y, TILE, TILE, if (tx + ty) % 2 == 0 { a } else { b });
            let k = tile_kind(gx, gy);
            let h = (gx * 73 + gy * 151) % 9;
            if k == FLOOR && h == 0 { rect(x + 3, y + 5, 1, 3, "#ffffff55"); rect(x + 6, y + 4, 1, 3, "#ffffff55"); }
            if k == FLOOR && h == 4 { rect(x + 5, y + 5, 2, 2, "#fff3b0"); }
            if k == WALL {
                rect(x, y, TILE, TILE, "#50567a");
                rect(x, y, TILE, 2, "#8d93b8");
                rect(x, y + TILE - 2, TILE, 2, "#363a58");
                rect(x + 4, y + 2, 1, 6, "#444a6c");
            } else if k == TREE {
                ell(x + 5.5, y + 7, 5, 4, "#00000044");
                ell(x + 5, y + 5, 5.2, 5.2, "#1c7a56");
                ell(x + 4, y + 4, 3.6, 3.6, LEAF);
                ell(x + 3, y + 3, 1.6, 1.6, MOSS);
            } else if k == ROCK {
                ell(x + 5.5, y + 7.5, 4.8, 3, "#00000044");
                ell(x + 5, y + 5, 4.8, 4.4, STONE2);
                ell(x + 4, y + 4, 3.2, 2.8, STONE);
            } else if k == POND {
                rect(x, y, TILE, TILE, WATER);
                rect(x + 1, y + 3, 4, 1, "#9cc2ff");
                rect(x + 5, y + 7, 4, 1, "#9cc2ff");
            }
        }
    }
    // Two critters wander in the empty corner. They start again whenever the room is entered.
    let spot = critter_spot(rx, ry);
    for i in 2 {
        let ph = time * 1.4 + i * 3.1;
        let cx = spot[0] + (6 + i * 3) * cos(ph) * (1 - 2 * i);
        let cy = spot[1] + (5 + i * 2) * sin(ph);
        ell(cx, cy + 2.5, 3.6, 1.6, "#00000044");
        ell(cx, cy, 3.8, 3.2, PINK);
        ell(cx, cy - 0.8, 3.0, 1.9, "#ffa8c0");
        ell(cx - 1.2, cy - 0.6, 0.8, 0.8, INK);
        ell(cx + 1.2, cy - 0.6, 0.8, 0.8, INK);
    }
}

fn draw_hero() {
    let x = w.x;
    let y = w.y;
    let step_bob = if w.slide >= 0 || w.moving { abs(sin(w.walk)) * 1.2 } else { 0.0 };
    ell(x, y + 4.5, 4.2, 1.8, "#00000055");
    ell(x, y + 1.5 - step_bob * 0.5, 3.8, 3.6, "#3f6fe0");
    ell(x, y - 2.2 - step_bob * 0.5, 3.6, 3.4, "#f2c9a0");
    ell(x, y - 4.2 - step_bob * 0.5, 3.8, 2.2, RED);
    ell(x + w.face_x * 1.4 - 1, y - 2 - step_bob * 0.5 + w.face_y * 1.0, 0.6, 0.6, INK);
    ell(x + w.face_x * 1.4 + 1, y - 2 - step_bob * 0.5 + w.face_y * 1.0, 0.6, 0.6, INK);
}

export "room-scroll" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let scroll = toggle("scroll");
    let slide_time = number_control("slide", 0.6);
    let show_map = toggle("map");
    // Changing the camera starts the walk over.
    if scroll == w.free { clock.started = false; }
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World {};
        w.free = !scroll;
        w.from_x = w.x;
        w.from_y = w.y;
    }
    for i in steps {
        step(scroll, slide_time);
    }

    save();
    translate(-w.cam_x, -w.cam_y);
    let cx0 = clamp(floor(w.cam_x / ROOM_W) as i64, 0, COLS - 1);
    let cy0 = clamp(floor(w.cam_y / ROOM_H) as i64, 0, ROWS - 1);
    for ry in cy0..cy0 + 2 {
        for rx in cx0..cx0 + 2 {
            if room_exists(rx, ry) {
                // Critters move with the clock, stand still in the room being left, and begin at the start in the room being entered.
                var t = sim_time();
                if scroll {
                    t = if w.slide >= 0 && rx == w.rx && ry == w.ry { w.frozen } else if w.slide >= 0 { 0.0 } else if rx == w.rx && ry == w.ry { w.local } else { 0.0 };
                }
                draw_room(rx, ry, t);
            }
        }
    }
    draw_hero();
    restore();

    if show_map {
        rect(129, 2, 28, 19, "#0e0f18cc");
        for ry in ROWS {
            for rx in COLS {
                let here = rx == w.rx && ry == w.ry;
                rect(131 + rx * 8, 4 + ry * 5, 7, 4, if here { WHITE } else { "#4a5070" });
            }
        }
        // The hero on the map, and the screen that is in view.
        ell(131 + w.x / ROOM_W * 8 - 0.5, 4 + w.y / ROOM_H * 5 - 0.5, 1.1, 1.1, RED);
        box(131 + w.cam_x / ROOM_W * 8 - 0.5, 4 + w.cam_y / ROOM_H * 5 - 0.5, 8, 5, GOLD);
    }
    if w.slide >= 0 { label("PAUSED", 4, 3, GOLD, 5.0); }
}
