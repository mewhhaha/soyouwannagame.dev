namespace lock_on_targeting_lesson;
import stage;
import kit;
import std;
import math;

// Lock-on, seen from above. While locked, the stick no longer means north, east, south and west.
// It means "around the target" (left and right) and "closer or further" (up and down). The
// knight always faces the target, and the camera keeps both of them in the picture.

let LOOP = 24.0;
let SPEED = 46.0;
let SWING = 0.26;      // seconds a sword swing lasts
let REACH = 17.0;      // how far the sword reaches from the knight's middle
let ARC = 1.0;         // half the width of the swing, in radians

struct Hero {
    x: f64 = -40, y: f64 = 24, face: f64 = -0.5,
    cam_x: f64 = 0, cam_y: f64 = 0, zoom: f64 = 0.8,
    bars: f64 = 0,         // black bars slide in while locked, 0 to 1
    swing: f64 = -1,       // seconds into a swing, or -1
    checked: bool = false, // this swing has already been tested for a hit
    hits: i64 = 0, flash: f64 = 0, push_x: f64 = 0, push_y: f64 = 0,
}
var hero = Hero {};
var locked = true;
var framing = true;

// The enemy drifts in a slow figure of eight. It is a function of time, so scrubbing is free.
fn enemy_x(t: f64) -> f64 { return 44 * sin(0.45 * t) + hero.push_x; }
fn enemy_y(t: f64) -> f64 { return 22 * sin(0.9 * t) + hero.push_y; }

fn angle_gap(from: f64, to: f64) -> f64 { return atan2(sin(to - from), cos(to - from)); }

// The knight's sword hits if the enemy is in front of it, inside the swing's arc.
fn swing_hits(ex: f64, ey: f64) -> bool {
    let dx = ex - hero.x;
    let dy = ey - hero.y;
    return hypot(dx, dy) < REACH + 8 && abs(angle_gap(hero.face, atan2(dy, dx))) < ARC;
}

fn step(ctrl: Pad) {
    let t = sim_time();
    let ex = enemy_x(t);
    let ey = enemy_y(t);
    let dx = ex - hero.x;
    let dy = ey - hero.y;
    let dist = max(hypot(dx, dy), 0.001);
    if locked {
        // Up and down change the distance. Left and right slide round the target, staying the
        // same distance away, so the knight circles it while still facing it.
        let ahead = -ctrl.y;
        let dir_x = dx / dist;
        let dir_y = dy / dist;
        // Right-hand side of someone facing the target, on a screen where y points down.
        let side_x = -dir_y;
        let side_y = dir_x;
        let nx = hero.x + (side_x * ctrl.x + dir_x * ahead) * SPEED * STEP;
        let ny = hero.y + (side_y * ctrl.x + dir_y * ahead) * SPEED * STEP;
        let round = clamp(dist - ahead * SPEED * STEP, 13.0, 120.0);
        let ox = nx - ex;
        let oy = ny - ey;
        let on = max(hypot(ox, oy), 0.001);
        hero.x = ex + ox / on * round;
        hero.y = ey + oy / on * round;
        hero.face = atan2(ey - hero.y, ex - hero.x);
    } else {
        // Free movement: the stick is a direction on the map, and the knight faces the way it walks.
        let len = hypot(ctrl.x, ctrl.y);
        if len > 0.05 {
            let k = if len > 1 { 1 / len } else { 1.0 };
            hero.x += ctrl.x * k * SPEED * STEP;
            hero.y += ctrl.y * k * SPEED * STEP;
            let want = atan2(ctrl.y, ctrl.x);
            hero.face += clamp(angle_gap(hero.face, want), -16 * STEP, 16 * STEP);
        }
    }
    hero.x = clamp(hero.x, -104.0, 104.0);
    hero.y = clamp(hero.y, -64.0, 64.0);

    if ctrl.action_pressed && hero.swing < 0 { hero.swing = 0; hero.checked = false; }
    if hero.swing >= 0 {
        hero.swing += STEP;
        if !hero.checked && hero.swing > 0.08 {
            hero.checked = true;
            if swing_hits(ex, ey) {
                hero.hits += 1;
                hero.flash = 0.22;
            }
        }
        if hero.swing > SWING { hero.swing = -1; }
    }
    hero.flash = max(0.0, hero.flash - STEP);

    // The camera: on the knight, or, while locked, in the middle of both and zoomed to fit them.
    var tx = hero.x;
    var ty = hero.y;
    var tz = 0.8;
    if locked && framing {
        tx = (hero.x + ex) / 2;
        ty = (hero.y + ey) / 2;
        tz = clamp(min(96 / max(abs(hero.x - ex), 1.0), 54 / max(abs(hero.y - ey), 1.0)), 0.5, 1.05);
    }
    let ease = 1 - exp(-5 * STEP);
    hero.cam_x += (tx - hero.cam_x) * ease;
    hero.cam_y += (ty - hero.cam_y) * ease;
    hero.zoom += (tz - hero.zoom) * ease;
    hero.bars += ((if locked { 1.0 } else { 0.0 }) - hero.bars) * (1 - exp(-8 * STEP));
}

// With nobody at the keys, play the same plan whether or not the lock is on: circle the enemy,
// step in, swing while circling, back off, circle the other way. The plan is turned into the
// stick for the current mode, so the lock changes what the same plan looks like.
fn autopilot() -> Input {
    let t = sim_time();
    let p = t % 8.0;
    var strafe = 1.0;
    var radius = 36.0;
    var swing = false;
    if p >= 3.5 && p < 5.9 { strafe = 0.55; radius = 17.0; }
    if p >= 5.9 && p < 6.6 { strafe = 0.0; radius = 36.0; }
    if p >= 6.6 { strafe = -1.0; }
    if (p > 4.5 && p < 4.54) || (p > 5.0 && p < 5.04) || (p > 5.5 && p < 5.54) { swing = true; }
    let dx = enemy_x(t) - hero.x;
    let dy = enemy_y(t) - hero.y;
    let dist = max(hypot(dx, dy), 0.001);
    let ahead = clamp((dist - radius) * 0.2, -1.0, 1.0);
    if locked { return Input { x: strafe, y: -ahead, action: swing }; }
    // The same plan as a direction on the map.
    let vx = dx / dist * ahead + -dy / dist * strafe;
    let vy = dy / dist * ahead + dx / dist * strafe;
    return Input { x: vx, y: vy, action: swing };
}

// A 3 x 5 pixel font, so labels need no text support.
let CHARS = "LOCKNFREHITS 0123456789";
let FONT = [18727, 11114, 14627, 23469, 27501, 31140, 27565, 31143, 23533, 29847, 29842, 14478, 0, 31599, 11415, 25255, 25230, 23497, 31118, 14831, 29330, 31727, 31694];

fn write(text: const u8[:], x: f64, y: f64, color: const u8[:]) {
    for n in 0..text.len {
        for k in 0..CHARS.len {
            if CHARS[k] == text[n] {
                for dot in 15 {
                    if (FONT[k] / (1 << (14 - dot))) % 2 == 1 {
                        rect(x + n * 4 + (dot % 3), y + (dot / 3), 1, 1, color);
                    }
                }
            }
        }
    }
}

fn digit(value: i64, x: f64, y: f64, color: const u8[:]) {
    for dot in 15 {
        if (FONT[13 + value % 10] / (1 << (14 - dot))) % 2 == 1 {
            rect(x + (dot % 3), y + (dot / 3), 1, 1, color);
        }
    }
}

// Stone floor in big squares, with a wall around the edge and a pillar at each corner.
fn draw_floor() {
    let x0 = floor((hero.cam_x - 80 / hero.zoom) / 20) as i64 - 1;
    let y0 = floor((hero.cam_y - 50 / hero.zoom) / 20) as i64 - 1;
    let nx = ceil(160 / hero.zoom / 20) as i64 + 3;
    let ny = ceil(100 / hero.zoom / 20) as i64 + 3;
    for j in ny {
        for i in nx {
            let gx = x0 + i;
            let gy = y0 + j;
            rect(gx * 20, gy * 20, 20.5, 20.5, if (gx + gy) % 2 == 0 { "#343b50" } else { "#2e3547" });
        }
    }
    // Everything outside the arena is wall.
    rect(-400, -400, 800, 322, "#171a26");
    rect(-400, 78, 800, 322, "#171a26");
    rect(-400, -78, 292, 156, "#171a26");
    rect(108, -78, 292, 156, "#171a26");
    rect(-110, -80, 220, 3, "#4a5272");
    rect(-110, 77, 220, 3, "#4a5272");
    rect(-112, -80, 3, 160, "#4a5272");
    rect(109, -80, 3, 160, "#4a5272");
    for i in 4 {
        let px = if i % 2 == 0 { -110.0 } else { 110.0 };
        let py = if i < 2 { -78.0 } else { 78.0 };
        ell(px + 1.5, py + 2, 8, 6, "#0c0e16");
        ell(px, py, 7, 7, "#6a7396");
        ell(px - 1, py - 1, 4.5, 4.5, "#8f99bd");
    }
}

fn draw_enemy(ex: f64, ey: f64, t: f64) {
    let hit = hero.flash > 0;
    let pulse = 1 + 0.06 * sin(t * 6);
    let look = atan2(hero.y - ey, hero.x - ex);
    ell(ex + 1.5, ey + 3, 11, 8, "#0c0e16");
    save();
    translate(ex, ey);
    rotate(t * 0.6);
    for i in 8 {
        let a = i * PI / 4;
        let c = cos(a);
        let s = sin(a);
        quad(c * 8 - s * 3, s * 8 + c * 3, c * 8 + s * 3, s * 8 - c * 3, c * 15, s * 15, c * 15, s * 15, if hit { "#ffffff" } else { "#3d2266" });
    }
    restore();
    ell(ex, ey, 10.5 * pulse, 9.5 * pulse, if hit { "#ffffff" } else { "#6b3fa0" });
    ell(ex - 1, ey - 1.5, 7, 6, if hit { "#e8e8ff" } else { "#8458c0" });
    // Two eyes that turn to watch the knight.
    for i in 2 {
        let o = if i == 0 { -3.4 } else { 3.4 };
        let cx = ex + cos(look) * 4 - sin(look) * o;
        let cy = ey + sin(look) * 4 + cos(look) * o;
        ell(cx, cy, 2.6, 2.6, "#ffe27a");
        ell(cx + cos(look) * 1.1, cy + sin(look) * 1.1, 1.2, 1.2, "#2a1038");
    }
}

fn draw_hero() {
    ell(hero.x + 1.5, hero.y + 2.5, 8, 6, "#0c0e16");
    save();
    translate(hero.x, hero.y);
    rotate(hero.face);
    // Plume, shield arm, body, helmet, and the sword arm out in front.
    line(-4, 0, -11, 0, "#ff5d6c");
    ell(0, -6.2, 3.2, 4.4, "#8d93b8");
    ell(-0.5, 0, 6.2, 7.4, "#3a6fd8");
    ell(-1, 0, 4.2, 5.2, "#2f58b0");
    ell(1.2, 0, 4.6, 4.6, "#c8cce8");
    ell(2.2, 0, 2.2, 2.6, "#f0dbb4");
    if hero.swing >= 0 {
        // The blade sweeps across the swing's arc.
        let u = hero.swing / SWING;
        let a = -ARC + 2 * ARC * u;
        for k in 4 {
            let back = a - k * 0.16;
            opacity(0.55 - k * 0.13);
            line(4, 0, 4 + cos(back) * REACH, sin(back) * REACH, "#ffffff");
        }
        opacity(1);
        line(4, 0, 4 + cos(a) * REACH, sin(a) * REACH, "#e8ecff");
    } else {
        line(5, 5, 5 + REACH * 0.85, 4.2, "#e8ecff");
    }
    ell(5, 5, 2, 2, "#f0dbb4");
    restore();
}

// The lock: a dashed ring at the knight's distance, which is the path left and right follow,
// and four corner marks that turn around the target.
fn draw_lock(ex: f64, ey: f64, t: f64) {
    let r = hypot(hero.x - ex, hero.y - ey);
    ring(ex, ey, r, "#ffd44799", 2.5, 3.5);
    save();
    translate(ex, ey);
    rotate(t * 1.4);
    for i in 4 {
        save();
        rotate(i * PI / 2);
        line(13, -4, 13, -9, "#ffd447");
        line(13, -9, 8, -9, "#ffd447");
        restore();
    }
    restore();
}

export "lock-on-targeting" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let was = locked;
    locked = toggle("lock");
    framing = toggle("frame");
    let steps, reset = advance(time, dt, LOOP);
    if reset { hero = Hero {}; hero.cam_x = hero.x; hero.cam_y = hero.y; }
    for i in steps {
        step(tick(if playing() { Input {} } else { autopilot() }));
    }
    let t = sim_time();
    let ex = enemy_x(t);
    let ey = enemy_y(t);

    rect(0, 0, 160, 100, "#171a26");
    save();
    translate(80, 50);
    scale(hero.zoom, hero.zoom);
    translate(-hero.cam_x, -hero.cam_y);
    draw_floor();
    if locked { draw_lock(ex, ey, t); }
    draw_enemy(ex, ey, t);
    draw_hero();
    restore();

    // Black bars close in while locked, and a small label says which mode this is.
    rect(0, 0, 160, 8 * hero.bars, "#000000");
    rect(0, 100 - 8 * hero.bars, 160, 8 * hero.bars, "#000000");
    opacity(0.7);
    rect(3, 11, if locked { 31 } else { 19 }, 8, "#000000");
    rect(121, 11, 36, 8, "#000000");
    opacity(1);
    if locked { write("LOCK ON", 5, 13, "#ffd447"); } else { write("FREE", 5, 13, "#c8cce8"); }
    write("HITS", 123, 13, "#c8cce8");
    digit(hero.hits / 10, 143, 13, "#ffffff");
    digit(hero.hits, 147, 13, "#ffffff");
}
