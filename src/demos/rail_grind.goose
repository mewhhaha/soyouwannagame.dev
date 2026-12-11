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

fn draw_rails(cam: f64) {
    let ink = "#120d1f";
    for id in 2 {
        let active_rail = w.mode == 2 && w.id == id;
        let rail_col = if active_rail { "#ffe838" } else if id == 0 { "#22e6ff" } else { "#ffd829" };
        let glow_col = if active_rail { "#ffd829" } else if id == 0 { "#22e6ff" } else { "#ffae24" };

        // Angled cel-shaded steel support struts & diagonal braces down to the deck.
        let n = count(id);
        for i in n {
            if i % 2 == 0 || i == n - 1 {
                let p = point(id, i);
                let sx = p.x - cam;
                if sx > -24.0 && sx < 184.0 {
                    // Main vertical post with thick black comic ink outline.
                    line_w(sx, p.y + 1.0, sx, GROUND, ink, 3.6);
                    line_w(sx, p.y + 1.0, sx, GROUND, "#3e4b73", 1.8);
                    // Angled side brace strut.
                    let brace_dx = if i == 0 { 6.5 } else { -6.5 };
                    let brace_y = min(GROUND - 3.0, p.y + 10.0);
                    line_w(sx, brace_y, sx + brace_dx, GROUND, ink, 2.4);
                    line_w(sx, brace_y, sx + brace_dx, GROUND, "#586896", 1.0);
                    // Acid-yellow JSR collar ring at strut base.
                    round_rect(sx - 2.4, GROUND - 2.6, 4.8, 2.4, 0.7, "#ffe43b");
                    box(sx - 2.4, GROUND - 2.6, 4.8, 2.4, ink);
                }
            }
        }

        // Neon glow halo along each grind rail segment.
        additive(true);
        opacity(if active_rail { 0.42 } else { 0.24 });
        for i in n - 1 {
            let a = point(id, i);
            let b = point(id, i + 1);
            line_w(a.x - cam, a.y, b.x - cam, b.y, glow_col, 5.2);
        }
        additive(false);
        opacity(1.0);

        // Bold cel-shaded inked rail tubing + blazing neon core + bright highlight!
        for i in n - 1 {
            let a = point(id, i);
            let b = point(id, i + 1);
            line_w(a.x - cam, a.y, b.x - cam, b.y, ink, 3.8);
            line_w(a.x - cam, a.y, b.x - cam, b.y, rail_col, 2.2);
            line_w(a.x - cam, a.y - 0.65, b.x - cam, b.y - 0.65, "#fffad1", 0.8);
        }

        // Bold cel-shaded endcaps at start & end of rail.
        let first = point(id, 0);
        let last = point(id, n - 1);
        ell(first.x - cam, first.y, 2.6, 2.6, ink);
        ell(first.x - cam, first.y, 1.6, 1.6, "#ff3b8b");
        ell(last.x - cam, last.y, 2.6, 2.6, ink);
        ell(last.x - cam, last.y, 1.6, 1.6, "#ffe838");
    }
}

fn draw_skater(sx: f64, sy: f64, ang: f64, lean: f64) {
    let sz = 25.0;
    // Ground shadow when skating on the street deck.
    if w.mode == 0 {
        opacity(0.48);
        ell(sx, GROUND + 0.8, 8.5, 2.0, "#0b0714");
        opacity(1.0);
    }

    // Blazing golden skate-rail contact glow right under the inline skates when grinding!
    if w.mode == 2 {
        additive(true);
        opacity(0.75);
        radial_glow(sx, sy - 0.5, 7.5, "#ffe85c", "#ff590000");
        additive(false);
        opacity(1.0);
    }

    // Carve smoothly along the rail with our cel-shaded JSR inline skater sprite (natural aspect 1.2549)!
    let bob = if w.mode == 0 && w.vx > 4.0 { abs(sin(sim_time() * 14.0)) * 0.9 } else { 0.0 };
    let sw = sz * 1.2549;
    save();
    translate(sx, sy - bob);
    rotate(ang);
    draw_frame("sprites/skater-jsr.webp", 0.0, 0.0, 1.0, 1.0, -sw * 0.5 + lean * 1.2, -sz + 1.2, sw, sz, false, 0.0);
    restore();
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

    // Vibrant cel-shaded Tokyo sunset skyline!
    grad_rect(0.0, 0.0, 160.0, 100.0, "#a83878", "#ff9e3b");
    draw_image("bg/jsr-tokyo.webp", 0.0, 0.0, 160.0, 100.0);

    // Subtle dark gradient near the bottom overpass so the neon rails & sparks explode off the screen!
    opacity(0.32);
    grad_rect(0.0, 48.0, 160.0, 52.0, "#120c2400", "#120b24");
    opacity(1.0);

    // Bold cel-shaded Tokyo urban street deck at y = GROUND.
    grad_rect(0.0, GROUND, 160.0, 10.0, "#241d42", "#120e24");
    line_w(0.0, GROUND, 160.0, GROUND, "#100b1c", 1.8);
    // Funky scrolling JSR acid-yellow & hot-pink curb blocks.
    for k in 14 {
        let gx = ((k * 18.0 - cam) % 252.0 + 252.0) % 252.0 - 20.0;
        rect(gx, GROUND + 1.2, 8.5, 2.0, if k % 2 == 0 { "#ffe638" } else { "#ff3b8b" });
        rect(gx + 4.0, GROUND + 6.0, 10.0, 1.2, "#4b3d82");
    }

    draw_rails(cam);

    // The snap reach: glowing dashed cyan ring around the skates + gold lock target on the rail!
    let sx = w.x - cam;
    if w.mode == 1 && snapping {
        ring_w(sx, w.y, reach, "#120d1f", 2.0, 2.6, 2.0);
        ring_w(sx, w.y, reach, "#7ef8ff", 1.0, 2.6, 2.0);
        for id in 2 {
            let d, s = rail_near(id, w.x, w.y);
            if d <= reach {
                let qx, qy, ux, uy = rail_at(id, s);
                additive(true);
                opacity(0.8);
                radial_glow(qx - cam, qy, 6.0, "#ffe84d", "#00000000");
                additive(false);
                opacity(1.0);
                cross(qx - cam, qy, "#ffe84d", 3.2);
                ring_w(qx - cam, qy, 3.6, "#ff3b8b", 0.9);
            }
        }
    }

    // Showers of bright golden cel-shaded rail grind sparks!
    additive(true);
    for i in 20 {
        let k = w.sparks[i];
        let age = sim_time() - k.born;
        if age >= 0 && age < 0.35 {
            let fade = 1.0 - age / 0.35;
            let px_s = k.x - cam + k.vx * age;
            let py_s = k.y + k.vy * age + 90.0 * age * age;
            let prev_x = k.x - cam + k.vx * max(0.0, age - 0.03);
            let prev_y = k.y + k.vy * max(0.0, age - 0.03) + 90.0 * max(0.0, age - 0.03) * max(0.0, age - 0.03);
            opacity(fade * 0.95);
            line_w(prev_x, prev_y, px_s, py_s, if i % 2 == 0 { "#ffe64d" } else { "#ff8824" }, 1.5 * fade + 0.5);
            ell(px_s, py_s, 1.0 * fade + 0.3, 1.0 * fade + 0.3, "#ffffff");
        }
    }
    additive(false);
    opacity(1.0);

    var ang = 0.0;
    var lean = 0.0;
    if w.mode == 2 {
        let qx, qy, ux, uy = rail_at(w.id, w.s);
        ang = atan2(uy, ux);
        lean = 1.0;
    } else if w.mode == 1 {
        ang = clamp(w.vy / 260.0, -0.55, 0.55);
        lean = 0.0;
    }
    draw_skater(sx, w.y, ang, lean);

    // Funky cel-shaded JSR Speed & Status HUD pills!
    let shown = if w.mode == 2 { w.v } else if w.mode == 0 { w.vx } else { hypot(w.vx, w.vy) };
    let fast = shown > RUN + 4;

    // Left Speedometer Pill (clear of jump cue).
    opacity(0.88);
    round_rect(21.0, 4.5, 55.0, 10.2, 2.2, "#141024");
    opacity(1.0);
    rect(21.0, 4.5, 2.6, 10.2, if fast { "#ffe638" } else { "#98f538" });
    box(21.0, 4.5, 55.0, 10.2, if fast { "#ffe638" } else { "#2be0ff" });
    label("SPEED", 26.0, 7.2, "#98f538", 4.0);
    label_number(shown, 0, 72.5, 6.4, if fast { "#ffe84d" } else { WHITE }, 5.4, 2.0);

    // Right Grind/Air/Ground Status Pill.
    let status = if w.mode == 2 { "GRINDING" } else if w.mode == 1 { "AIR" } else { "GROUND" };
    let st_col = if w.mode == 2 { "#ffe84d" } else if w.mode == 1 { "#2be8ff" } else { "#ffffff" };
    let st_bor = if w.mode == 2 { "#ff3b8b" } else if w.mode == 1 { "#2be8ff" } else { "#7682a8" };
    opacity(0.88);
    round_rect(112.0, 2.5, 45.0, 10.2, 2.2, "#141024");
    opacity(1.0);
    box(112.0, 2.5, 45.0, 10.2, st_bor);
    label(status, 134.5, 5.0, st_col, 4.4, 1.0);

    signal_jump(clock.prev.jump);
}
