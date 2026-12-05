namespace rail_grind_lesson;
import stage;
import kit;
import std;
import math;

let RUN = 48.0;
let GRAVITY = 300.0;
let JUMP = 150.0;         // jumping from the ground
let JUMP_OFF = 110.0;     // jumping off a rail, added to the speed the rail already gave
let RAIL_GRAVITY = 1.0;   // how much of gravity pulls along the rail
let RAIL_DRAG = 0.03;
let GROUND = 90.0;
let CAM = 60.0;           // where the skater stands on screen
let WORLD = 375.0;
let LOOP = 7.5;

struct P { x: f64, y: f64 }

// Two rails, each a list of points. A rail is only a path: a list of points to walk along.
let RAIL_A = [P { 56, 58 }, P { 74, 58 }, P { 108, 74 }, P { 146, 84 }, P { 176, 84 }, P { 198, 74 }, P { 214, 62 }];
let RAIL_B = [P { 268, 62 }, P { 298, 62 }, P { 330, 72 }, P { 364, 84 }];

fn count(id: i64) -> i64 { if id == 0 { return 7; } return 4; }
fn point(id: i64, i: i64) -> P { if id == 0 { return RAIL_A[i]; } return RAIL_B[i]; }

fn rail_length(id: i64) -> f64 {
    var total = 0.0;
    for i in count(id) - 1 {
        let a = point(id, i);
        let b = point(id, i + 1);
        total += hypot(b.x - a.x, b.y - a.y);
    }
    return total;
}

// The point at distance s along the rail, and which way the rail points there.
fn rail_at(id: i64, s: f64) -> f64, f64, f64, f64 {
    var left = max(0.0, s);
    for i in count(id) - 1 {
        let a = point(id, i);
        let b = point(id, i + 1);
        let len = hypot(b.x - a.x, b.y - a.y);
        if left <= len || i == count(id) - 2 {
            let t = min(1.0, left / len);
            return a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, (b.x - a.x) / len, (b.y - a.y) / len;
        }
        left -= len;
    }
    return 0.0, 0.0, 1.0, 0.0;
}

// The closest point on the rail to (x, y): how far away it is, and its distance along the rail.
fn rail_near(id: i64, x: f64, y: f64) -> f64, f64 {
    var best = 9999.0;
    var best_s = 0.0;
    var walked = 0.0;
    for i in count(id) - 1 {
        let a = point(id, i);
        let b = point(id, i + 1);
        let len = hypot(b.x - a.x, b.y - a.y);
        let dx = (b.x - a.x) / len;
        let dy = (b.y - a.y) / len;
        let t = clamp((x - a.x) * dx + (y - a.y) * dy, 0.0, len);
        let d = hypot(x - (a.x + dx * t), y - (a.y + dy * t));
        if d < best {
            best = d;
            best_s = walked + t;
        }
        walked += len;
    }
    return best, best_s;
}

struct Spark { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, born: f64 = -9 }

struct World {
    mode: i64 = 0,            // 0 on the ground, 1 in the air, 2 on a rail
    x: f64 = 8, y: f64 = 90, vx: f64 = 0, vy: f64 = 0,
    id: i64 = 0, s: f64 = 0, v: f64 = 0,
    cool: f64 = 0, jumps: i64 = 0,
    sparks: Spark[20] = [Spark {}; 20], head: i64 = 0, spark_clock: f64 = 0,
}
var w = World {};

// Jump to rail A, ride it to the kick at its end and jump again, toward rail B.
fn replay(world: World) -> Input {
    if world.mode == 0 {
        let go = (world.jumps == 0 && world.x >= 16) || (world.jumps == 1 && world.x >= 222);
        return Input { x: 1, jump: go };
    }
    if world.mode == 2 && world.id == 0 && rail_length(0) - world.s < 3 {
        return Input { jump: true };
    }
    return Input {};
}

fn step(ctrl: Pad, reach: f64) {
    w.cool = max(0.0, w.cool - STEP);
    if w.mode == 0 {
        w.vx = min(RUN, w.vx + (if ctrl.x > 0 { 200.0 } else { -90.0 }) * STEP);
        w.vx = max(0.0, w.vx);
        w.x += w.vx * STEP;
        if ctrl.jump_pressed {
            w.vy = -JUMP;
            w.mode = 1;
            w.jumps += 1;
        }
    } else if w.mode == 1 {
        w.vy += GRAVITY * STEP;
        w.x += w.vx * STEP;
        w.y += w.vy * STEP;
        // Falling and close to a rail: grab it. The speed along the rail is the part of the
        // flight speed that points the same way as the rail.
        if w.vy > 0 && w.cool <= 0 {
            for id in 2 {
                let d, s = rail_near(id, w.x, w.y);
                if d <= reach && w.mode == 1 {
                    let px, py, tx, ty = rail_at(id, s);
                    w.mode = 2;
                    w.id = id;
                    w.s = s;
                    w.v = max(20.0, w.vx * tx + w.vy * ty);
                }
            }
        }
        if w.y >= GROUND {
            w.y = GROUND;
            w.vy = 0;
            w.mode = 0;
        }
    } else {
        let px, py, tx, ty = rail_at(w.id, w.s);
        // The rail pulls with gravity along its slope: downhill speeds up, uphill slows.
        w.v += RAIL_GRAVITY * GRAVITY * ty * STEP;
        w.v -= w.v * RAIL_DRAG * STEP;
        w.s += w.v * STEP;
        let len = rail_length(w.id);
        let qx, qy, ux, uy = rail_at(w.id, min(w.s, len));
        w.x = qx;
        w.y = qy;
        let leave = w.s >= len;
        if ctrl.jump_pressed || leave {
            // Leaving keeps the rail's speed in the rail's direction, plus a jump if one was asked for.
            w.vx = ux * w.v;
            w.vy = uy * w.v - (if ctrl.jump_pressed { JUMP_OFF } else { 0.0 });
            w.mode = 1;
            w.cool = 0.3;
            w.jumps += 1;
        }
    }
    if w.mode == 2 {
        w.spark_clock += STEP;
        if w.spark_clock > 0.02 {
            w.spark_clock = 0;
            let k = w.head;
            w.sparks[k] = Spark { w.x, w.y, -14 - 8 * ((k * 5) % 4), -22 - 9 * ((k * 3) % 5), sim_time() };
            w.head = (k + 1) % 20;
        }
    }
}

fn draw_skater(sx: f64, sy: f64, ang: f64, lean: f64) {
    // The board lies along the rail; the body stands on it.
    let ca = cos(ang);
    let sa = sin(ang);
    let n_x = sa;
    let n_y = -ca;
    quad(sx - ca * 7 - n_x * 0.6, sy - sa * 7 - n_y * 0.6 - 1.4, sx + ca * 7 - n_x * 0.6, sy + sa * 7 - n_y * 0.6 - 1.4,
         sx + ca * 7 + n_x * 1.2, sy + sa * 7 + n_y * 1.2 - 1.4, sx - ca * 7 + n_x * 1.2, sy - sa * 7 + n_y * 1.2 - 1.4, "#ffe08a");
    let bx = sx + n_x * 8 + lean;
    let by = sy + n_y * 8;
    ell(bx, by, 4.4, 5.2, "#ff6b8b");
    ell(bx + 1, by - 6.4, 3.4, 3.4, "#ffe3c9");
    ell(bx + 2, by - 6.8, 0.8, 0.8, INK);
    quad(bx - 3, by - 8.6, bx + 3.4, by - 9.4, bx + 3.4, by - 7.6, bx - 3, by - 7.2, "#3b2a8c");
    line(bx - 1, by + 3, sx - 3, sy - 1.8, INK);
    line(bx + 1, by + 3, sx + 3, sy - 1.8, INK);
    line(bx - 3, by - 1, bx - 7, by + 2 + lean, "#ff6b8b");
    line(bx + 3, by - 1, bx + 7, by + 2 - lean, "#ff6b8b");
}

export "rail-grind" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let snapping = toggle("snap");
    let range = number_control("reach", 10);
    // Snapping off still lets a skater land exactly on a rail, so a tiny reach stays.
    let reach = if snapping { range } else { 1.5 };
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(replay(w)), reach); }

    let cam = clamp(w.x - CAM, 0.0, WORLD - 160.0);
    // Sky and far buildings (parallax), then the street.
    rect(0, 0, 160, 100, "#2b2060");
    rect(0, 30, 160, 30, "#4a2f86");
    rect(0, 56, 160, 40, "#8a4a9a");
    for k in 9 {
        let bx = k * 32.0 - ((cam * 0.3) % 32.0) - 8;
        let bh = 14.0 + ((k + (cam * 0.3 / 32.0) as i64) * 7 % 5) * 6.0;
        rect(bx, GROUND - bh - 10, 22, bh + 12, "#3a2670");
        rect(bx + 4, GROUND - bh - 4, 3, 3, "#ffd479");
        rect(bx + 12, GROUND - bh + 4, 3, 3, "#ffd479");
    }
    rect(0, GROUND, 160, 10, "#241a4f");
    rect(0, GROUND, 160, 1.6, "#6c58c9");
    for k in 12 {
        let gx = ((k * 20.0 - cam) % 240.0 + 240.0) % 240.0 - 20;
        rect(gx, GROUND + 5, 8, 1.2, "#4a3b92");
    }

    // The rails, on posts.
    for id in 2 {
        for i in count(id) - 1 {
            let a = point(id, i);
            let b = point(id, i + 1);
            if i % 2 == 0 {
                rect(a.x - cam - 0.7, a.y, 1.4, GROUND - a.y, "#5b4aa8");
            }
            line(a.x - cam, a.y, b.x - cam, b.y, "#6a5ac8");
            line(a.x - cam, a.y - 1, b.x - cam, b.y - 1, "#dfe3ff");
        }
        let last = point(id, count(id) - 1);
        rect(last.x - cam - 0.7, last.y, 1.4, GROUND - last.y, "#5b4aa8");
        ell(last.x - cam, last.y - 0.5, 1.6, 1.6, "#dfe3ff");
        let first = point(id, 0);
        ell(first.x - cam, first.y - 0.5, 1.6, 1.6, "#dfe3ff");
    }

    // The reach: a ring round the feet, and the rail point it would grab.
    let sx = w.x - cam;
    if w.mode == 1 && snapping {
        ring(sx, w.y, reach, "#ffffff", 2, 2);
        for id in 2 {
            let d, s = rail_near(id, w.x, w.y);
            if d <= reach {
                let qx, qy, ux, uy = rail_at(id, s);
                cross(qx - cam, qy, GOLD, 2.6);
            }
        }
    }

    for i in 20 {
        let k = w.sparks[i];
        let age = sim_time() - k.born;
        if age >= 0 && age < 0.35 {
            opacity(1 - age / 0.35);
            rect(k.x - cam + k.vx * age, k.y + k.vy * age + 90 * age * age, 1.4, 1.4, GOLD);
        }
    }
    opacity(1);

    var ang = 0.0;
    var lean = 0.0;
    if w.mode == 2 {
        let qx, qy, ux, uy = rail_at(w.id, w.s);
        ang = atan2(uy, ux);
        lean = 1.0;
    } else if w.mode == 1 {
        ang = clamp(w.vy / 260.0, -0.6, 0.6);
        lean = 0.0;
    }
    draw_skater(sx, w.y, ang, lean);

    let shown = if w.mode == 2 { w.v } else if w.mode == 0 { w.vx } else { hypot(w.vx, w.vy) };
    label("speed", 22, 4, WHITE, 4.0);
    label_number(shown, 0, 46, 4, if shown > RUN + 4 { GOLD } else { WHITE }, 4.0);
    let status = if w.mode == 2 { "grinding" } else if w.mode == 1 { "air" } else { "ground" };
    label(status, 156, 4, if w.mode == 2 { GOLD } else { WHITE }, 4.0, 2.0);
    signal_jump(clock.prev.jump);
}
