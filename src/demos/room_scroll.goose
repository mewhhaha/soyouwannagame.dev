namespace room_scroll_lesson;
import stage;
import kit;
import std;
import math;

// Room scrolling, one screen at a time:
// a 3 x 3 world where each screen is 160 x 100 (16 x 10 tiles of size 10).
// The camera stays locked to one room. Crossing a doorway pauses gameplay, slides the
// camera smoothly one screen over, and nudges the hero a few steps inside the new room.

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

let FLOOR_A = ["#4da244", "#dec080", "#82b8a8", "#5fb048", "#8d8a92", "#c88d4e", "#3d8c49", "#659182", "#837a8e"];
let FLOOR_B = ["#46983e", "#d4b472", "#76ad9d", "#56a442", "#827f88", "#bc8244", "#368041", "#5b8576", "#787084"];
let PATH_A  = ["#dfc084", "#e7cd96", "#c6d3ca", "#dfc286", "#aba69e", "#dfb87c", "#ceb07a", "#b8c4b4", "#aba09c"];
let PATH_B  = ["#d5b476", "#dec28a", "#bcc9c0", "#d4b679", "#9f9a92", "#d4ac70", "#c2a36e", "#aebaa9", "#9e9490"];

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
    // Four corners. One is left empty for the critters, the others get trees, rocks or a pond.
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

// The doorways have a post with a fire on either side.
fn is_post(rx: i64, ry: i64, tx: i64, ty: i64) -> bool {
    if tx == 0 && (ty == 3 || ty == 6) && room_exists(rx - 1, ry) { return true; }
    if tx == 15 && (ty == 3 || ty == 6) && room_exists(rx + 1, ry) { return true; }
    if ty == 0 && (tx == 6 || tx == 9) && room_exists(rx, ry - 1) { return true; }
    if ty == 9 && (tx == 6 || tx == 9) && room_exists(rx, ry + 1) { return true; }
    return false;
}

fn octopus(x: f64, y: f64, a: f64, t: f64) {
    push3(x, y, 0, a);
    let bob = 0.5 * abs(sin(t * 7.5));
    shape3(BALL, 0, 0, 5 + bob, 8.4, 8.4, 8, "#ff4660");
    for k in 6 {
        let b = k * PI / 3 + 0.5;
        shape3(ROCK, 4 * cos(b), 4 * sin(b), 1.2, 3, 3, 2.4 + 0.7 * sin(t * 12 + k * 2), "#e02f4c");
    }
    shape3(DRUM, 4.6, 0, 4 + bob, 2.6, 2.6, 2.4, "#ff8b98", 0, 0, 0, PI / 2);
    for e in 2 {
        shape3(BALL, 2.8, e * 4 - 2, 7 + bob, 2.2, 2.4, 2.8, "#ffffff");
        shape3(BALL, 3.8, e * 4 - 2, 7 + bob, 0.9, 1.2, 1.5, "#2a1430");
    }
    pop3();
}

let HEDGE = ["#3f9a46", "#c98d52", "#4a90a0", "#4aa83c", "#7a7490", "#b8743a", "#2f7d44", "#4f7f86", "#6f6488"];

fn draw_room(rx: i64, ry: i64, t: f64) {
    let idx = (rx + ry * 3) % 9;
    let x0 = rx * ROOM_W;
    let y0 = ry * ROOM_H;
    shape3(BLOCK, x0 + 80, y0 + 50, -3, 160, 100, 6, FLOOR_A[idx], GRAIN);
    // A strip of the path on past every doorway, so an opening never shows a gap.
    for j in 2 {
        if room_exists(rx, ry + j * 2 - 1) { shape3(BLOCK, x0 + 80, y0 - 5 + j * 110, -2.85, 20, 10, 6, PATH_B[idx], GRAIN); }
        if room_exists(rx + j * 2 - 1, ry) { shape3(BLOCK, x0 - 5 + j * 170, y0 + 50, -2.85, 10, 20, 6, PATH_B[idx], GRAIN); }
    }
    // Paving between the doorways.
    for i in 16 {
        for j in 2 {
            if i > 0 && i < 15 || tile_kind(rx * 16 + i, ry * 10 + 4 + j) == FLOOR {
                shape3(BLOCK, x0 + i * 10 + 5, y0 + 45 + j * 10, -2.7, 9.6, 9.6, 6, if (i + j) % 2 == 0 { PATH_A[idx] } else { PATH_B[idx] }, GRAIN);
            }
        }
    }
    for i in 10 {
        if i == 4 || i == 5 { continue; }
        for j in 2 {
            if tile_kind(rx * 16 + 7 + j, ry * 10 + i) == FLOOR {
                shape3(BLOCK, x0 + 75 + j * 10, y0 + i * 10 + 5, -2.7, 9.6, 9.6, 6, if (i + j) % 2 == 0 { PATH_A[idx] } else { PATH_B[idx] }, GRAIN);
            }
        }
    }
    for ty in 10 {
        for tx in 16 {
            let gx = rx * 16 + tx;
            let gy = ry * 10 + ty;
            let x = gx * TILE + 5;
            let y = gy * TILE + 5;
            let k = tile_kind(gx, gy);
            let h = (gx * 73 + gy * 151) % 9;
            if k == WALL {
                if is_post(rx, ry, tx, ty) {
                    shape3(ROUND, x, y, 6, 9.6, 9.6, 13, "#e9e2d2", GRAIN);
                    shape3(DRUM, x, y, 13.4, 7, 7, 2, "#6a4a3a");
                    for f in 3 {
                        let u = (t * 1.6 + f / 3.0 + scenic_seed(gx + gy)) % 1.0;
                        shape3(ROCK, x + sin(f * 3.0 + t * 7) * u, y, 14.6 + 5 * u, 4 * (1 - u), 4 * (1 - u), 4.6 * (1 - u), if u < 0.4 { "#ffe27a" } else { "#ff8a2f" }, NEON);
                    }
                } else {
                    shape3(ROUND, x, y, 4.4, 10.4, 10.4, 9 + 1.2 * scenic_seed(gx * 3 + gy), HEDGE[idx], GRAIN);
                }
            } else if k == TREE {
                pine3(x, y, 0, 0.92);
            } else if k == ROCK {
                shape3(ROCK, x, y, 2.6, 10.5, 9.6, 8, if h % 2 == 0 { "#a9acbe" } else { "#9498ac" }, GRAIN, h);
            } else if k == POND {
                shape3(BLOCK, x, y, -2.6, 10.2, 10.2, 6, "#3fa4f0", WAVES);
                if h % 4 == 0 { shape3(DRUM, x + 1, y + 1, 0.8, 5, 5, 0.5, "#4fc46a"); shape3(ROCK, x + 1, y + 1, 1.6, 1.8, 1.8, 1.6, "#ff8fc0"); }
            } else if tx != 7 && tx != 8 && ty != 4 && ty != 5 && h < 4 {
                for f in 2 {
                    shape3(GEM, x - 2 + f * 4, y - 1 + f * 3, 1, 0.5, 0.5, 3, "#3f8f3c");
                    shape3(ROCK, x - 2 + f * 4, y - 1 + f * 3, 2.6, 1.8, 1.8, 1.4, ["#ffe27a", "#ff8fc0", "#ffffff", "#a88cff"][h]);
                }
            }
        }
    }
    let spot = critter_spot(rx, ry);
    for i in 2 {
        let ph = t * 1.4 + i * 3.1;
        let ax = (6.0 + i * 3.0) * (1.0 - 2.0 * i);
        let ay = 5.0 + i * 2.0;
        octopus(spot[0] + ax * cos(ph), spot[1] + ay * sin(ph), atan2(ay * cos(ph), -ax * sin(ph)), t + i * 1.3);
    }
}

fn draw_hero() {
    let moving = w.slide >= 0 || w.moving;
    push3(w.x, w.y, 0.4, atan2(w.face_y, w.face_x), 0, 0, 0.98);
    scout3(if moving { w.walk } else { 0.0 }, "#2fa84f", "#ffe0b8", false);
    // A pointed cap, a shield and a wooden sword.
    push3(-0.6, 0, 14.6, 0, 0, -0.5);
    shape3(CONE, 0, 0, 2.4, 8.2, 8.4, 6.6, "#2fa84f");
    pop3();
    shape3(ROUND, 1.6, -5, 6, 5, 1.4, 6, "#3f7ff0");
    shape3(GEM, 1.6, -5.8, 6, 2.4, 0.8, 3, "#ffd23c", METAL);
    rod3(3, 4.4, 5, 9, 4.4, 8, 0.7, "#d99a55");
    pop3();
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

    // The camera's place in the world is all that moves. The lens and the angle never do.
    scene3(time, 0, 1.17, 1.02, "#2a3a5c", "#2a3a5c", w.cam_x + 80, w.cam_y + 50, 0, 520);
    let cx0 = clamp(floor(w.cam_x / ROOM_W) as i64, 0, COLS - 1);
    let cy0 = clamp(floor(w.cam_y / ROOM_H) as i64, 0, ROWS - 1);
    for ry in cy0..cy0 + 2 {
        for rx in cx0..cx0 + 2 {
            let visible = rx * ROOM_W < w.cam_x + ROOM_W && (rx + 1) * ROOM_W > w.cam_x
                       && ry * ROOM_H < w.cam_y + ROOM_H && (ry + 1) * ROOM_H > w.cam_y;
            if room_exists(rx, ry) && visible {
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
    finish3();

    if show_map {
        round_rect(123, 3, 34, 23, 3, "rgba(28,34,72,0.92)");
        for ry in ROWS {
            for rx in COLS {
                let x = 126.4 + rx * 9.4;
                let y = 5.8 + ry * 6;
                if rx < COLS - 1 { rect(x + 8, y + 1.8, 2, 1.4, "#8d97c4"); }
                if ry < ROWS - 1 { rect(x + 3.4, y + 5, 1.4, 1.4, "#8d97c4"); }
                round_rect(x, y, 8.4, 5, 1, if rx == w.rx && ry == w.ry { "#6fe08c" } else { "#4a5590" });
            }
        }
        let vx = 126.4 + w.cam_x / ROOM_W * 9.4;
        let vy = 5.8 + w.cam_y / ROOM_H * 6;
        for i in 2 {
            line_w(vx - 0.5, vy - 0.5 + i * 6, vx + 8.9, vy - 0.5 + i * 6, "#ffd23c", 0.8);
            line_w(vx - 0.5 + i * 9.4, vy - 0.5, vx - 0.5 + i * 9.4, vy + 5.5, "#ffd23c", 0.8);
        }
        ell(126.4 + w.x / ROOM_W * 9.4, 5.8 + w.y / ROOM_H * 6, 1.3, 1.3, "#ffffff");
    }
    if w.slide >= 0 {
        round_rect(4, 4, 34, 9.4, 3, "#ffd23c");
        label("PAUSED", 21, 6.4, "#4a2a10", 5, 1);
    }
}
