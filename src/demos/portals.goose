namespace portals_lesson;
import stage;
import kit;
import std;
import math;

var room: u8[64000] = [0;64000];
var balls: u8[64000] = [0;64000];
var pixels: u8[64000] = [0;64000];

let FLOOR = 84.0;       // top of the floor; portal B lies in it, facing up
let WALL = 12.0;        // right face of the left wall; portal A lies in it, facing right
let HW = 15.0;          // half the portal's opening
let DEP = 15.0;         // how far the window reaches into the wall behind a portal
let R = 4.5;            // ball radius
let GRAVITY = 300.0;
let LOOP = 4.2;
let RIGHT = 148.0;

// Rotation that carries the way into A (into the left wall, -x) onto the way out of B (up, -y).
// Going the other way round is the same turn backwards.
let TURN = atan2(-1.0, 0.0) - atan2(0.0, -1.0);
let C = cos(TURN);
let S = sin(TURN);

struct Ball { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0 }
struct World { ball: Ball = Ball {}, ay: f64 = 60, bx: f64 = 118 }
var w = World {};

fn spawn() { w.ball = Ball { w.bx, 3, 0, 0 }; }

// A point seen through A (inside its window) is the point the same distance from B on B's open side.
fn a_to_b(x: f64, y: f64) -> f64, f64 {
    let dx = x - WALL;
    let dy = y - w.ay;
    return w.bx + dx * C - dy * S, FLOOR + dx * S + dy * C;
}
fn b_to_a(x: f64, y: f64) -> f64, f64 {
    let dx = x - w.bx;
    let dy = y - FLOOR;
    return WALL + dx * C + dy * S, w.ay - dx * S + dy * C;
}

// Window shape: a half ellipse reaching into the wall behind each portal.
fn in_window_a(x: f64, y: f64) -> bool {
    let e = (WALL - x) / DEP;
    let l = (y - w.ay) / HW;
    return e > 0 && e * e + l * l <= 1;
}
fn in_window_b(x: f64, y: f64) -> bool {
    let e = (y - FLOOR) / DEP;
    let l = (x - w.bx) / HW;
    return e > 0 && e * e + l * l <= 1;
}
// Behind a portal's plane but within its opening: the part of an object that has already gone through.
fn behind_a(x: f64, y: f64) -> bool { return x < WALL && abs(y - w.ay) < HW; }
fn behind_b(x: f64, y: f64) -> bool { return y > FLOOR && abs(x - w.bx) < HW; }
fn front_a(x: f64, y: f64) -> bool { return x > WALL && x < WALL + 8 && abs(y - w.ay) < HW; }
fn front_b(x: f64, y: f64) -> bool { return y < FLOOR && y > FLOOR - 8 && abs(x - w.bx) < HW; }

fn step(keep: bool) {
    var b .= w.ball;
    b.vy += GRAVITY * STEP;
    b.x += b.vx * STEP;
    b.y += b.vy * STEP;

    // Into B: the centre has crossed B's plane inside the opening. Out of A with the same speed, turned.
    if b.y > FLOOR && b.y < FLOOR + 8 && abs(b.x - w.bx) < HW && b.vy > 0 {
        let x, y = b_to_a(b.x, b.y);
        let vx = b.vx * C + b.vy * S;
        let vy = -b.vx * S + b.vy * C;
        let sp = hypot(vx, vy);
        let k = if keep { 1.0 } else { min(1.0, 55.0 / sp) };
        b.x = x;
        b.y = y;
        b.vx = vx * k;
        b.vy = vy * k;
    } else if b.x < WALL && b.x > WALL - 8 && abs(b.y - w.ay) < HW && b.vx < 0 {
        let x, y = a_to_b(b.x, b.y);
        let vx = b.vx * C - b.vy * S;
        let vy = b.vx * S + b.vy * C;
        let sp = hypot(vx, vy);
        let k = if keep { 1.0 } else { min(1.0, 55.0 / sp) };
        b.x = x;
        b.y = y;
        b.vx = vx * k;
        b.vy = vy * k;
    }

    // Floor, left wall, right wall and ceiling. The two openings are holes in them.
    if b.y > FLOOR - R && abs(b.x - w.bx) >= HW {
        b.y = FLOOR - R;
        if b.vy > 0 { b.vy = -b.vy * 0.55; }
        b.vx *= 0.8;
        if abs(b.vy) < 12 { b.vy = 0; }
    }
    if b.x < WALL + R && abs(b.y - w.ay) >= HW && b.x > WALL - 2 {
        b.x = WALL + R;
        if b.vx < 0 { b.vx = -b.vx * 0.6; }
    }
    if b.x > RIGHT {
        b.x = RIGHT;
        b.vx = -abs(b.vx) * 0.6;
    }
    if b.y < 6 + R && b.y > 3 && b.vy < 0 && abs(b.x - w.bx) >= 6 {
        b.y = 6 + R;
        b.vy = abs(b.vy) * 0.5;
    }
}

fn ball_px(x: f64, y: f64) -> f64[4] {
    let ix = clamp(floor(x) as i64, 0, 159);
    let iy = clamp(floor(y) as i64, 0, 99);
    let i = (iy * 160 + ix) * 4;
    return [balls[i] as f64, balls[i + 1] as f64, balls[i + 2] as f64, balls[i + 3] / 255.0];
}
fn room_px(x: f64, y: f64) -> f64[3] {
    let ix = clamp(floor(x) as i64, 0, 159);
    let iy = clamp(floor(y) as i64, 0, 99);
    let i = (iy * 160 + ix) * 4;
    return [room[i] as f64, room[i + 1] as f64, room[i + 2] as f64];
}
fn over(c: f64[3], s: f64[4]) -> f64[3] {
    return [mix_value(c[0], s[0], s[3]), mix_value(c[1], s[1], s[3]), mix_value(c[2], s[2], s[3])];
}

fn paint_room() {
    buffer_start(160, 100, 1);
    rect(0, 0, 160, 100, "#dfe4ec");
    for i in 9 { rect(i * 20, 0, 1, 100, "#cfd6e2"); }
    for i in 5 { rect(0, i * 20 + 8, 160, 1, "#cfd6e2"); }
    rect(0, FLOOR, 160, 16, "#3b4254");
    rect(0, FLOOR, 160, 1, "#5d6781");
    rect(0, 0, WALL, 100, "#3b4254");
    rect(WALL - 1, 0, 1, 100, "#5d6781");
    rect(0, 0, 160, 6, "#3b4254");
    // Coloured panels along the floor and up the wall give the windows something to show.
    let tints = [MAG, SKY, MOSS, SUN, PINK, "#8a6cff"];
    for i in 6 {
        rect(22 + i * 22, 72, 10, 8, tints[i]);
        rect(16, 14 + i * 12, 8, 8, tints[(i + 3) % 6]);
    }
    rect(RIGHT + R + 0.0, 0, 160, 100, "#3b4254");
    buffer_end();
    read_buffer(room[..]);
}

fn paint_ball(alpha: f64) {
    buffer_start(160, 100, 1);
    opacity(alpha);
    let b = w.ball;
    ell(b.x, b.y, R + 0.8, R + 0.8, "#1b1d3a");
    ell(b.x, b.y, R, R, SUN);
    ell(b.x + 1.2, b.y + 1.4, R - 1.5, R - 1.5, "#ffb62e");
    ell(b.x - 1.5, b.y - 1.5, 1.4, 1.4, WHITE);
    opacity(1);
    buffer_end();
    read_buffer(balls[..]);
}

// One portal's rim: a thin front arc and a deeper back arc make the oval.
fn rim(cx: f64, cy: f64, nx: f64, ny: f64, col: const u8[:]) {
    let tx = -ny;
    let ty = nx;
    var px = cx;
    var py = cy;
    for i in 25 {
        let a = -PI / 2 + PI * i / 24.0;
        let lat = HW * sin(a);
        let front = 3.0 * cos(a);
        let back = DEP * cos(a);
        let fx = cx + tx * lat + nx * front;
        let fy = cy + ty * lat + ny * front;
        let bx = cx + tx * lat - nx * back;
        let by = cy + ty * lat - ny * back;
        if i > 0 {
            line(px, py, fx, fy, col);
        }
        px = fx;
        py = fy;
        rect(bx, by, 1, 1, col);
    }
}

export "portals" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let window = toggle("window");
    let straddle = toggle("straddle");
    let keep = toggle("keep");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w.ball = Ball {}; spawn(); }
    // Pointing slides the wall portal up and down, and the floor portal left and right.
    let ty = if hover { clamp(py, 32.0, 66.0) } else { 60.0 };
    let tx = if hover { clamp(px, 50.0, 138.0) } else { 118.0 };
    for i in steps {
        tick(Input {});
        w.ay = approach(w.ay, ty, 120 * STEP);
        w.bx = approach(w.bx, tx, 120 * STEP);
        step(keep);
    }
    let t = sim_time();
    let alpha = min(1.0, t / 0.15) * clamp((LOOP - t) / 0.3, 0.0, 1.0);

    paint_room();
    paint_ball(alpha);
    for y in 100 {
        for x in 160 {
            let qx = x + 0.5;
            let qy = y + 0.5;
            var col = room_px(qx, qy);
            if in_window_a(qx, qy) {
                col = [14.0, 18.0, 32.0];
                if window {
                    let sx, sy = a_to_b(qx, qy);
                    col = over(room_px(sx, sy), ball_px(sx, sy));
                    col = [mix_value(col[0], 55, 0.18), mix_value(col[1], 167, 0.18), mix_value(col[2], 255, 0.18)];
                }
            } else if in_window_b(qx, qy) {
                col = [14.0, 18.0, 32.0];
                if window {
                    let sx, sy = b_to_a(qx, qy);
                    col = over(room_px(sx, sy), ball_px(sx, sy));
                    col = [mix_value(col[0], 255, 0.18), mix_value(col[1], 154, 0.18), mix_value(col[2], 45, 0.18)];
                }
            }
            // The ball itself, minus whatever part is already through a portal.
            if !behind_a(qx, qy) && !behind_b(qx, qy) {
                col = over(col, ball_px(qx, qy));
            }
            // The same ball coming out the other end.
            if straddle {
                if front_a(qx, qy) {
                    let sx, sy = a_to_b(qx, qy);
                    if behind_b(sx, sy) { col = over(col, ball_px(sx, sy)); }
                }
                if front_b(qx, qy) {
                    let sx, sy = b_to_a(qx, qy);
                    if behind_a(sx, sy) { col = over(col, ball_px(sx, sy)); }
                }
            }
            let i = (y * 160 + x) * 4;
            pixels[i] = col[0] as u8;
            pixels[i + 1] = col[1] as u8;
            pixels[i + 2] = col[2] as u8;
            pixels[i + 3] = 255;
        }
    }
    pixel_buffer(pixels[..], 160, 100);

    // The dispenser and the two rims.
    rect(w.bx - 6, 0, 12, 9, "#2b3040");
    rect(w.bx - 6, 9, 12, 1, "#5d6781");
    rim(WALL, w.ay, 1.0, 0.0, "#37a7ff");
    rim(w.bx, FLOOR, 0.0, -1.0, "#ff9a2d");

    // Velocity arrow, so the speed going in can be compared with the speed coming out.
    let b = w.ball;
    if alpha > 0.5 {
        line(b.x, b.y, b.x + b.vx * 0.08, b.y + b.vy * 0.08, WHITE);
    }
}
