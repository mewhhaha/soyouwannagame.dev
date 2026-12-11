namespace room_scroll_lesson;
import stage;
import kit;
import std;
import math;

// The Legend of Zelda screen-by-screen room scrolling:
// A 3 x 3 Hyrule world where each screen is 160 x 100 (16 x 10 tiles of size 10).
// The camera stays locked to one room. Crossing a doorway pauses gameplay, slides the
// camera smoothly one screen over, and nudges Link a few steps inside the new room.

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

// ---- lush Hyrule overworld & dungeon tile drawing ----

fn is_arch_pillar(rx: i64, ry: i64, tx: i64, ty: i64) -> bool {
    if tx == 0 && (ty == 3 || ty == 6) && room_exists(rx - 1, ry) { return true; }
    if tx == 15 && (ty == 3 || ty == 6) && room_exists(rx + 1, ry) { return true; }
    if ty == 0 && (tx == 6 || tx == 9) && room_exists(rx, ry - 1) { return true; }
    if ty == 9 && (tx == 6 || tx == 9) && room_exists(rx, ry + 1) { return true; }
    return false;
}

fn draw_stone_wall(x: f64, y: f64, pillar: bool, h: i64, time: f64) {
    // Base carved dungeon masonry block
    rect(x, y, TILE, TILE, "#525a70");
    // Top chiseled highlight & bottom deep bevel
    rect(x, y, TILE, 1.8, "#9aa4bc");
    rect(x, y + 1.8, TILE, 0.8, "#77819b");
    rect(x, y + TILE - 2.0, TILE, 2.0, "#34394c");
    rect(x, y, 1.2, TILE, "#7c86a0");
    rect(x + TILE - 1.2, y, 1.2, TILE, "#3b4156");
    // Carved ashlar brick mortar seams
    rect(x + 1.2, y + 4.8, TILE - 2.4, 0.7, "#3b4156");
    rect(x + 4.6, y + 1.8, 0.7, 3.0, "#3b4156");
    rect(x + 2.2, y + 5.5, 0.7, 2.5, "#3b4156");
    rect(x + 7.2, y + 5.5, 0.7, 2.5, "#3b4156");
    // Occasional moss creeping on stone seams
    if h == 2 || h == 7 {
        ell(x + 2.4, y + 2.4, 1.8, 1.0, "#3e8a4e");
        ell(x + 7.6, y + 7.4, 1.4, 0.9, "#367844");
    }
    // Ornate carved doorway arch pillar & flickering golden wall brazier
    if pillar {
        round_rect(x + 1.4, y + 1.4, TILE - 2.8, TILE - 2.8, 1.4, "#747e98");
        box(x + 1.4, y + 1.4, TILE - 2.8, TILE - 2.8, "#c2cbe0");
        // Glowing doorway brazier sconce
        let fl = 0.85 + 0.15 * sin(time * 9.0 + x * 0.3 + y * 0.2);
        radial_glow(x + 5.0, y + 5.0, 6.2 * fl, "rgba(255, 190, 75, 0.45)", "rgba(255, 130, 30, 0.0)");
        ell(x + 5.0, y + 5.0, 2.1, 2.1, "#3b302a");
        ell(x + 5.0, y + 4.9, 1.35 * fl, 1.35 * fl, "#ff8b2b");
        ell(x + 5.0, y + 4.7, 0.75 * fl, 0.75 * fl, "#fff4a8");
    }
}

fn draw_bush_or_pine(x: f64, y: f64, h: i64) {
    // Soft ground shadow
    ell(x + 5.6, y + 7.8, 4.9, 3.4, "rgba(10, 24, 14, 0.36)");
    if h % 2 == 0 {
        // Lush Zelda top-down pine cluster
        ell(x + 5.0, y + 5.6, 4.8, 4.6, "#195a38");
        ell(x + 2.8, y + 6.0, 2.6, 2.4, "#206e44");
        ell(x + 7.2, y + 5.8, 2.5, 2.3, "#1c633d");
        ell(x + 5.0, y + 4.2, 3.7, 3.5, "#2b8c52");
        ell(x + 4.4, y + 3.2, 2.4, 2.2, "#46b064");
        ell(x + 4.0, y + 2.4, 1.2, 1.1, "#82d87a");
    } else {
        // Dense scalloped Hyrule leafy bush with bright leaf clusters & berries
        ell(x + 5.0, y + 5.4, 4.7, 4.3, "#1c6840");
        ell(x + 3.0, y + 4.4, 2.6, 2.5, "#2b8d54");
        ell(x + 7.0, y + 4.6, 2.5, 2.4, "#257f4b");
        ell(x + 5.0, y + 6.4, 2.8, 2.2, "#247d4a");
        ell(x + 4.5, y + 3.8, 2.4, 2.0, "#4ec06c");
        ell(x + 3.4, y + 3.1, 1.1, 0.9, "#94e488");
        if h == 3 || h == 7 {
            ell(x + 6.8, y + 4.0, 0.7, 0.7, "#ff5d6c");
            ell(x + 3.4, y + 6.2, 0.65, 0.65, "#ffd447");
        }
    }
}

fn draw_boulder(x: f64, y: f64, h: i64) {
    ell(x + 5.6, y + 7.8, 4.8, 2.9, "rgba(10, 14, 24, 0.38)");
    // Faceted 3D carved Hyrule boulder
    ell(x + 5.0, y + 5.2, 4.7, 4.2, "#555c72");
    quad(x + 1.2, y + 5.4, x + 3.6, y + 1.6, x + 7.4, y + 2.0, x + 9.0, y + 5.8, "#7c85a0");
    quad(x + 2.2, y + 4.2, x + 4.0, y + 2.0, x + 6.6, y + 2.4, x + 5.4, y + 4.6, "#a6b0ca");
    // Chiseled crack & moss patch
    line_w(x + 4.2, y + 4.6, x + 6.8, y + 6.6, "#3b4156", 0.65);
    if h % 3 == 0 {
        ell(x + 2.6, y + 6.4, 1.6, 1.1, "#419652");
    }
}

fn draw_pond_tile(x: f64, y: f64, gx: i64, gy: i64, time: f64) {
    let top_n = tile_kind(gx, gy - 1) != POND;
    let bot_n = tile_kind(gx, gy + 1) != POND;
    let left_n = tile_kind(gx - 1, gy) != POND;
    let right_n = tile_kind(gx + 1, gy) != POND;

    // Deep azure water fill
    rect(x, y, TILE, TILE, "#2d6ec8");
    // Soft sandy bank edges where pond meets land
    if top_n { rect(x, y, TILE, 1.5, "#d8bc82"); rect(x, y + 1.5, TILE, 1.2, "#4d98e8"); }
    if bot_n { rect(x, y + TILE - 1.3, TILE, 1.3, "#c4a870"); }
    if left_n { rect(x, y, 1.4, TILE, "#d8bc82"); rect(x + 1.4, y, 1.0, TILE, "#4d98e8"); }
    if right_n { rect(x + TILE - 1.3, y, 1.3, TILE, "#c4a870"); }

    // Shimmering animated water ripple highlights
    let w1 = sin(time * 2.6 + gx * 1.1 + gy * 0.7) * 1.2;
    let w2 = cos(time * 2.1 + gx * 0.8 - gy * 1.3) * 1.2;
    round_rect(x + 2.2 + w1, y + 3.4, 3.6, 0.85, 0.4, "#9cd2ff");
    round_rect(x + 4.4 + w2, y + 6.8, 3.2, 0.85, 0.4, "#7fbfff");

    // Occasional cute Zelda lily pad
    if (gx * 17 + gy * 31) % 5 == 0 {
        ell(x + 5.4, y + 5.2, 2.0, 1.6, "#38a056");
        tri(x + 5.4, y + 5.2, x + 7.5, y + 4.5, x + 7.5, y + 5.8, "#2d6ec8");
    }
}

fn draw_octorok(cx: f64, cy: f64, dir_x: f64, dir_y: f64, time: f64) {
    let ang = atan2(dir_y, dir_x);
    let bob = abs(sin(time * 7.5)) * 0.65;
    let wig = sin(time * 12.0) * 0.8;

    // Ground contact shadow
    ell(cx, cy + 3.0, 4.0, 1.7, "rgba(10, 14, 22, 0.38)");

    save();
    translate(cx, cy - bob);

    // 4 animated wiggling crimson Octorok tentacles around bottom
    ell(-3.0, 2.2 + wig * 0.5, 1.4, 1.1, "#b4202e");
    ell(3.0, 2.2 - wig * 0.5, 1.4, 1.1, "#b4202e");
    ell(-1.2, 2.9 - wig * 0.4, 1.3, 1.0, "#a01b28");
    ell(1.2, 2.9 + wig * 0.4, 1.3, 1.0, "#a01b28");

    // Protruding round Octorok snout pointing along movement direction
    let sx = cos(ang) * 3.4;
    let sy = sin(ang) * 2.6;
    ell(sx, sy + 0.3, 1.7, 1.5, "#b82432");
    ell(sx * 1.15, sy * 1.15 + 0.3, 1.0, 0.9, "#540c16");

    // Glossy domed scarlet-red Octorok head
    ell(0.0, 0.0, 4.0, 3.5, "#cc2636");
    ell(0.0, -0.4, 3.5, 2.9, "#ee3d4c");
    ell(-1.2, -1.7, 1.5, 0.9, "#ff8b94");

    // Expressive angry Zelda Octorok eyes facing travel direction
    let ex = cos(ang) * 1.0;
    let ey = sin(ang) * 0.7 - 0.5;
    ell(ex - 1.35, ey, 1.15, 1.25, "#ffffff");
    ell(ex + 1.35, ey, 1.15, 1.25, "#ffffff");
    ell(ex - 1.35 + cos(ang) * 0.35, ey + sin(ang) * 0.35, 0.55, 0.65, "#11121f");
    ell(ex + 1.35 + cos(ang) * 0.35, ey + sin(ang) * 0.35, 0.55, 0.65, "#11121f");
    // Furrowed angry eyebrows
    line_w(ex - 2.3, ey - 1.3, ex - 0.5, ey - 0.8, "#540c16", 0.65);
    line_w(ex + 2.3, ey - 1.3, ex + 0.5, ey - 0.8, "#540c16", 0.65);

    restore();
}

fn draw_room(rx: i64, ry: i64, time: f64) {
    let idx = (rx + ry * 3) % 9;
    let fa = FLOOR_A[idx];
    let fb = FLOOR_B[idx];
    let pa = PATH_A[idx];
    let pb = PATH_B[idx];

    for ty in 0..10 {
        for tx in 0..16 {
            let gx = rx * 16 + tx;
            let gy = ry * 10 + ty;
            let x = gx * TILE;
            let y = gy * TILE;
            let k = tile_kind(gx, gy);
            let h = (gx * 73 + gy * 151) % 9;

            // Sandy cross-road connecting doorways vs textured Hyrule grass/biome floor
            let on_path = (tx == 7 || tx == 8 || ty == 4 || ty == 5) && k == FLOOR;
            if on_path {
                rect(x, y, TILE, TILE, if (tx + ty) % 2 == 0 { pa } else { pb });
                // Soft stone/pebble specks on the sandy road
                if h == 1 || h == 6 {
                    ell(x + 2.8, y + 6.4, 0.9, 0.6, "rgba(110, 82, 48, 0.35)");
                    ell(x + 7.2, y + 3.2, 0.7, 0.5, "rgba(255, 245, 220, 0.45)");
                }
                // Soft curved grass borders where road meets lawn
                if ty == 4 && tx != 7 && tx != 8 && tile_kind(gx, gy - 1) == FLOOR {
                    rect(x, y, TILE, 1.0, fa);
                }
                if ty == 5 && tx != 7 && tx != 8 && tile_kind(gx, gy + 1) == FLOOR {
                    rect(x, y + TILE - 1.0, TILE, 1.0, fa);
                }
            } else {
                rect(x, y, TILE, TILE, if (tx + ty) % 2 == 0 { fa } else { fb });
                if k == FLOOR {
                    // Subtle textured grass blades & tiny Hyrule wildflowers
                    if h == 0 || h == 5 {
                        line_w(x + 3.0, y + 7.2, x + 2.3, y + 4.8, "rgba(20, 62, 28, 0.38)", 0.65);
                        line_w(x + 3.2, y + 7.2, x + 4.2, y + 5.0, "rgba(20, 62, 28, 0.38)", 0.65);
                        line_w(x + 7.2, y + 5.2, x + 6.6, y + 3.2, "rgba(235, 255, 200, 0.32)", 0.55);
                    }
                    if h == 4 {
                        ell(x + 5.2, y + 5.2, 1.0, 1.0, "#fff5b8");
                        ell(x + 5.2, y + 5.2, 0.45, 0.45, "#f09c38");
                    }
                    if h == 8 {
                        ell(x + 3.2, y + 3.8, 0.85, 0.85, "#a6dcff");
                        ell(x + 7.0, y + 7.2, 0.75, 0.75, "#ffe4f0");
                    }
                }
            }

            // Soft drop shadow cast south from walls above
            if k == FLOOR && ty > 0 && tile_kind(gx, gy - 1) == WALL {
                grad_rect(x, y, TILE, 3.2, "rgba(12, 16, 28, 0.36)", "rgba(12, 16, 28, 0.0)", false);
            }

            if k == WALL {
                draw_stone_wall(x, y, is_arch_pillar(rx, ry, tx, ty), h, time);
            } else if k == TREE {
                draw_bush_or_pine(x, y, h);
            } else if k == ROCK {
                draw_boulder(x, y, h);
            } else if k == POND {
                draw_pond_tile(x, y, gx, gy, time);
            }
        }
    }

    // Two expressive red Octoroks wandering in the open corner (reset cleanly per room entry)
    let spot = critter_spot(rx, ry);
    for i in 2 {
        let ph = time * 1.4 + i * 3.1;
        let rx_amp = (6.0 + i * 3.0) * (1.0 - 2.0 * i);
        let ry_amp = 5.0 + i * 2.0;
        let cx = spot[0] + rx_amp * cos(ph);
        let cy = spot[1] + ry_amp * sin(ph);
        let vx = -rx_amp * sin(ph);
        let vy = ry_amp * cos(ph);
        draw_octorok(cx, cy, vx, vy, time + i * 1.3);
    }
}

fn draw_hero() {
    let x = w.x;
    let y = w.y;
    let moving = w.slide >= 0 || w.moving;
    let bob = if moving { abs(sin(w.walk)) * 0.9 } else { 0.0 };
    let sway = if moving { sin(w.walk) * 0.09 } else { 0.0 };
    let angle = atan2(w.face_y, w.face_x) + sway;

    // Grounded contact shadow beneath Link
    ell(x, y + 2.8, 4.4, 2.2, "rgba(8, 16, 12, 0.42)");

    // Crisp top-down Link sprite rotated to facing (natural aspect 1.3913)!
    let lh = 11.4;
    let lw = lh * 1.3913;
    draw_frame("sprites/scout.webp", 0, 0, 1, 1, x - lw * 0.5, y - lh * 0.5 - bob, lw, lh, false, angle);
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
    restore();

    // Classic Zelda-styled HUD minimap
    if show_map {
        round_rect(127.5, 2.0, 30.5, 20.5, 2.2, "rgba(10, 14, 22, 0.84)");
        box(127.5, 2.0, 30.5, 20.5, "#d8b454");
        for ry in ROWS {
            for rx in COLS {
                let here = rx == w.rx && ry == w.ry;
                let mx = 130.5 + rx * 8.5;
                let my = 4.5 + ry * 5.2;
                rect(mx, my, 7.2, 4.1, if here { "#6ed688" } else { "#3e4e62" });
                // Tiny doorway bridge pips between adjacent rooms
                if rx < COLS - 1 { rect(mx + 7.2, my + 1.5, 1.3, 1.1, "#9aa6b8"); }
                if ry < ROWS - 1 { rect(mx + 3.0, my + 4.1, 1.2, 1.1, "#9aa6b8"); }
            }
        }
        // Hero dot and gold active camera viewport rectangle
        ell(130.5 + w.x / ROOM_W * 8.5 - 0.5, 4.5 + w.y / ROOM_H * 5.2 - 0.5, 1.15, 1.15, "#ff4d5a");
        box(130.0 + w.cam_x / ROOM_W * 8.5, 4.0 + w.cam_y / ROOM_H * 5.2, 8.2, 5.1, "#ffd447");
    }
    if w.slide >= 0 {
        round_rect(3.0, 2.5, 28.0, 7.8, 1.8, "rgba(10, 14, 22, 0.82)");
        box(3.0, 2.5, 28.0, 7.8, "#ffd447");
        label("PAUSED", 17.0, 4.2, "#ffd447", 4.5, 1.0);
    }
}
