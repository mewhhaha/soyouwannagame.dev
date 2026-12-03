namespace katamari_rolling_lesson;
import stage;
import kit;
import std;
import math;

// A sticky ball seen from above. Anything that touches it and is small enough sticks to it and
// makes it bigger. Bigger things only bump it. Each stuck thing remembers where on the ball it
// is, so the ball's turning carries it round, and the ball's outline becomes the things on it.

let LOOP = 20.0;
let COUNT = 300;       // things lying around
let MAXSTUCK = 260;
let START_R = 4.0;
let GROWTH = 4.5;      // how much each thing adds: the ball's volume grows by this times the thing's volume
let WORLD = 330.0;     // the field is this far from the middle in every direction

let COLS = ["#ff5d6c", "#ffd447", "#3ed598", "#6fa8ff", "#ff769d", "#8ae2cf", "#ffb15c", "#c9a6ff"];

struct Thing { x: f64 = 0, y: f64 = 0, s: f64 = 1, kind: i64 = 0, hue: i64 = 0, taken: bool = false, shake: f64 = 0, turn: f64 = 0 }
// A thing on the ball: a direction on the ball's surface (in the ball's own frame, so it turns
// with the ball), how far from the middle it sits, and what it is.
struct Stuck { nx: f64 = 0, ny: f64 = 0, nz: f64 = 0, d: f64 = 0, s: f64 = 1, kind: i64 = 0, hue: i64 = 0, turn: f64 = 0 }

struct World {
    x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0,
    r: f64 = 4,
    // How the ball is turned: three columns say where its own x, y and z axes point in the world.
    m: f64[9] = [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0],
    things: Thing[300] = [Thing {}; 300],
    stuck: Stuck[260] = [Stuck {}; 260],
    nstuck: i64 = 0,
    eaten: i64 = 0,
    target: i64 = -1,
    zoom: f64 = 1,
    bump: f64 = 0,
}
var w = World {};
var seed: i64 = 4242;

fn random() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return seed / 2147483648.0;
}

fn build_field() {
    seed = 4242;
    for i in COUNT {
        // Small things lie near the start, bigger things further out.
        let far = random();
        let dist = 16 + 300 * far * far;
        let a = random() * 2 * PI;
        let grow = clamp(dist / 260.0 * (0.3 + 0.9 * random()), 0.0, 1.0);
        let s = 1.5 + 55 * grow * grow + 3 * random();
        var kind = 0;
        let pick = random();
        if s < 3.5 { kind = if pick < 0.5 { 0 } else { 1 }; }
        else if s < 8 { kind = if pick < 0.34 { 2 } else if pick < 0.67 { 3 } else { 0 }; }
        else if s < 15 { kind = if pick < 0.34 { 5 } else if pick < 0.67 { 4 } else { 2 }; }
        else { kind = if pick < 0.4 { 6 } else if pick < 0.7 { 7 } else { 5 }; }
        w.things[i] = Thing { cos(a) * dist, sin(a) * dist, s, kind, (random() * 8) as i64, false, 0, random() * 6.28 };
    }
}

// Turn the ball by `angle` about the horizontal axis (ax, ay). The ball turns the way a ball
// rolls on the floor: the top moves the way the ball is going.
fn turn_ball(ax: f64, ay: f64, angle: f64) {
    let c = cos(angle);
    let s = sin(angle);
    let t = 1 - c;
    let r00 = c + ax * ax * t;
    let r01 = ax * ay * t;
    let r02 = ay * s;
    let r11 = c + ay * ay * t;
    let r12 = -ax * s;
    let old = w.m;
    var next = [0.0; 9];
    // next = rotation x old, one column of the ball's frame at a time.
    for col in 3 {
        let ox = old[col * 3];
        let oy = old[col * 3 + 1];
        let oz = old[col * 3 + 2];
        next[col * 3] = r00 * ox + r01 * oy + r02 * oz;
        next[col * 3 + 1] = r01 * ox + r11 * oy + r12 * oz;
        next[col * 3 + 2] = -r02 * ox - r12 * oy + c * oz;
    }
    w.m = next;
}

// Where a direction fixed on the ball points in the world right now.
fn world_dir(nx: f64, ny: f64, nz: f64) -> f64[3] {
    return [w.m[0] * nx + w.m[3] * ny + w.m[6] * nz,
            w.m[1] * nx + w.m[4] * ny + w.m[7] * nz,
            w.m[2] * nx + w.m[5] * ny + w.m[8] * nz];
}

// The size rule. A thing sticks when it is smaller than this fraction of the ball's width.
fn can_stick(s: f64, ratio: f64, rule: bool) -> bool {
    return !rule || s <= ratio * 2 * w.r;
}

fn step(ctrl: Pad, ratio: f64, rule: bool) {
    // Steer, with a little slide, and a top speed that grows with the ball so it feels the same on screen.
    let top = 28 + 3.4 * w.r;
    let len = max(1.0, hypot(ctrl.x, ctrl.y));
    w.vx = approach(w.vx, ctrl.x / len * top, top * 3.2 * STEP);
    w.vy = approach(w.vy, ctrl.y / len * top, top * 3.2 * STEP);
    w.x = clamp(w.x + w.vx * STEP, -WORLD, WORLD);
    w.y = clamp(w.y + w.vy * STEP, -WORLD, WORLD);
    let speed = hypot(w.vx, w.vy);
    if speed > 0.5 {
        turn_ball(-w.vy / speed, w.vx / speed, speed * STEP / w.r);
    }
    w.bump = max(0.0, w.bump - STEP);

    for i in COUNT {
        var t .= w.things[i];
        t.shake = max(0.0, t.shake - STEP);
        if t.taken { continue; }
        let dx = t.x - w.x;
        let dy = t.y - w.y;
        let d = hypot(dx, dy);
        if d >= w.r + t.s / 2 { continue; }
        if can_stick(t.s, ratio, rule) {
            // Stick: remember the direction in the ball's own frame, by turning the world
            // direction back through the ball's current turn.
            let nx = dx / max(d, 0.01);
            let ny = dy / max(d, 0.01);
            let nz = -0.2;
            let norm = sqrt(nx * nx + ny * ny + nz * nz);
            let wx = nx / norm;
            let wy = ny / norm;
            let wz = nz / norm;
            if w.nstuck < MAXSTUCK {
                w.stuck[w.nstuck] = Stuck {
                    w.m[0] * wx + w.m[1] * wy + w.m[2] * wz,
                    w.m[3] * wx + w.m[4] * wy + w.m[5] * wz,
                    w.m[6] * wx + w.m[7] * wy + w.m[8] * wz,
                    w.r + t.s * 0.12, t.s, t.kind, t.hue, t.turn };
                w.nstuck += 1;
            }
            t.taken = true;
            w.eaten += 1;
            // The ball's volume grows by the thing's volume. A pea is nothing; a crate is a lot.
            let tr = t.s / 2;
            w.r = cbrt(w.r * w.r * w.r + GROWTH * tr * tr * tr);
        } else {
            // Too big: push the ball back out and bounce it off.
            let nx = (w.x - t.x) / max(d, 0.01);
            let ny = (w.y - t.y) / max(d, 0.01);
            let over = w.r + t.s / 2 - d;
            w.x = clamp(w.x + nx * over, -WORLD, WORLD);
            w.y = clamp(w.y + ny * over, -WORLD, WORLD);
            let into = w.vx * nx + w.vy * ny;
            if into < 0 {
                w.vx -= 1.35 * into * nx;
                w.vy -= 1.35 * into * ny;
                if into < -8 { t.shake = 0.35; w.bump = 0.25; }
            }
        }
    }
}

// Nobody playing: roll toward the nearest thing that will stick, and keep going.
fn replay() -> Input {
    let ratio = number_control("ratio", 0.5);
    let rule = toggle("rule");
    var best = -1;
    var best_d = 1000000.0;
    // Keep the current target while it is still there and still small enough.
    let cur = w.target;
    if cur >= 0 && !w.things[cur].taken && can_stick(w.things[cur].s, ratio, rule) {
        best = cur;
    } else {
        for i in COUNT {
            let t = w.things[i];
            // With the rule off everything sticks, so go for the big things to show it.
            if !t.taken && can_stick(t.s, ratio, rule) && (rule || t.s > 8) {
                let d = hypot(t.x - w.x, t.y - w.y);
                if d < best_d { best_d = d; best = i; }
            }
        }
    }
    w.target = best;
    if best < 0 { return Input {}; }
    let t = w.things[best];
    let dx = t.x - w.x;
    let dy = t.y - w.y;
    let d = max(hypot(dx, dy), 0.001);
    return Input { x: dx / d, y: dy / d };
}

// ---- drawing ----

// One thing from above, centred on the origin of the current transform, `r` wide from the middle.
fn paint_thing(kind: i64, hue: i64, r: f64) {
    let c = COLS[hue % 8];
    if kind == 0 {
        ell(0, 0, r, r, c);
        ell(-r * 0.3, -r * 0.3, r * 0.35, r * 0.35, "#ffffff88");
    } else if kind == 1 {
        ell(0, 0, r, r, "#e0a82e");
        ell(0, 0, r * 0.72, r * 0.72, "#ffd447");
        ell(0, 0, r * 0.3, r * 0.3, "#e0a82e");
    } else if kind == 2 {
        let h = r * 0.88;
        quad(-h, -h, h, -h, h, h, -h, h, "#8a5a3c");
        let g = h * 0.78;
        quad(-g, -g, g, -g, g, g, -g, g, "#b98458");
        quad(-g, -g * 0.12, g, -g * 0.12, g, g * 0.12, -g, g * 0.12, "#8a5a3c");
        quad(-g * 0.12, -g, g * 0.12, -g, g * 0.12, g, -g * 0.12, g, "#8a5a3c");
    } else if kind == 3 {
        ell(0, 0, r, r, "#ff8a3d");
        ell(0, 0, r * 0.66, r * 0.66, "#f3f4ff");
        ell(0, 0, r * 0.36, r * 0.36, "#ff8a3d");
    } else if kind == 4 {
        ell(-r * 0.35, r * 0.1, r * 0.6, r * 0.6, "#2c8a62");
        ell(r * 0.35, r * 0.2, r * 0.58, r * 0.58, "#2c8a62");
        ell(0, -r * 0.3, r * 0.62, r * 0.62, "#3ed598");
        ell(-r * 0.1, -r * 0.4, r * 0.28, r * 0.28, "#8ae2cf");
    } else if kind == 5 {
        let hw = r;
        let hh = r * 0.5;
        quad(-hw, -hh, hw, -hh, hw, hh, -hw, hh, c);
        quad(-hw * 0.28, -hh * 0.78, hw * 0.34, -hh * 0.78, hw * 0.34, hh * 0.78, -hw * 0.28, hh * 0.78, "#1b2a49");
        quad(-hw * 0.2, -hh * 0.58, hw * 0.26, -hh * 0.58, hw * 0.26, hh * 0.58, -hw * 0.2, hh * 0.58, "#6fa8ff");
    } else if kind == 6 {
        ell(0, 0, r, r, "#2c8a62");
        ell(-r * 0.1, -r * 0.1, r * 0.74, r * 0.74, "#3ed598");
        ell(-r * 0.25, -r * 0.25, r * 0.36, r * 0.36, "#8ae2cf");
    } else {
        let h = r * 0.85;
        quad(-h, -h, 0, -h, 0, h, -h, h, "#c4503f");
        quad(0, -h, h, -h, h, h, 0, h, "#e8705a");
        quad(-h * 0.04, -h, h * 0.04, -h, h * 0.04, h, -h * 0.04, h, "#7f2a2a");
    }
}

fn draw_world(ratio: f64, rule: bool, time: f64) {
    let z = w.zoom;
    // Roads on a grid, so there is something to see the ball move over.
    let road_x0 = floor((w.x - 90 / z) / 150) as i64;
    let road_x1 = floor((w.x + 90 / z) / 150) as i64;
    let road_y0 = floor((w.y - 60 / z) / 150) as i64;
    let road_y1 = floor((w.y + 60 / z) / 150) as i64;
    for k in road_x0..road_x1 + 1 {
        let rx = k * 150.0;
        quad(rx - 7, w.y - 70 / z, rx + 7, w.y - 70 / z, rx + 7, w.y + 70 / z, rx - 7, w.y + 70 / z, "#7a7f9c");
        quad(rx - 0.4, w.y - 70 / z, rx + 0.4, w.y - 70 / z, rx + 0.4, w.y + 70 / z, rx - 0.4, w.y + 70 / z, "#a9aec8");
    }
    for k in road_y0..road_y1 + 1 {
        let ry = k * 150.0;
        quad(w.x - 100 / z, ry - 7, w.x + 100 / z, ry - 7, w.x + 100 / z, ry + 7, w.x - 100 / z, ry + 7, "#7a7f9c");
        quad(w.x - 100 / z, ry - 0.4, w.x + 100 / z, ry - 0.4, w.x + 100 / z, ry + 0.4, w.x - 100 / z, ry + 0.4, "#a9aec8");
    }
    // Grass tufts fixed to the field, so you can see the ball moving.
    let cell = 16.0;
    let x0 = floor((w.x - 90 / z) / cell) as i64;
    let x1 = floor((w.x + 90 / z) / cell) as i64;
    let y0 = floor((w.y - 60 / z) / cell) as i64;
    let y1 = floor((w.y + 60 / z) / cell) as i64;
    for cy in y0..y1 + 1 {
        for cx in x0..x1 + 1 {
            let h = (cx * 7919 + cy * 104729 + cx * cy * 31) % 97;
            let ox = cx * cell + (h % 11) * 1.3 + 1;
            let oy = cy * cell + (h % 7) * 2.0 + 1;
            if h % 5 < 3 && abs(ox - floor(ox / 150 + 0.5) * 150) > 10 && abs(oy - floor(oy / 150 + 0.5) * 150) > 10 {
                ell(ox, oy, 2.0, 1.1, "#3f8a50");
                ell(ox + 1.6, oy + 0.6, 1.4, 0.8, "#3f8a50");
            }
            if h % 13 == 0 { ell(ox + 4, oy + 2, 0.9, 0.9, "#f3f4ff"); }
        }
    }

    // Things still lying on the ground, with shadows. The ones that would stick get a ring.
    for i in COUNT {
        let t = w.things[i];
        if t.taken { continue; }
        let dx = t.x - w.x;
        let dy = t.y - w.y;
        if abs(dx) > 100 / z + t.s || abs(dy) > 66 / z + t.s { continue; }
        let wob = if t.shake > 0 { sin(time * 60) * t.shake * 3 } else { 0.0 };
        ell(t.x + wob + t.s * 0.12, t.y + t.s * 0.16, t.s * 0.55, t.s * 0.5, "#0000003a");
        save();
        translate(t.x + wob, t.y);
        rotate(t.turn);
        paint_thing(t.kind, t.hue, t.s / 2);
        restore();
        if can_stick(t.s, ratio, rule) && hypot(dx, dy) < 46 / z {
            opacity(0.55);
            ring(t.x, t.y, t.s / 2 + 1.4, "#ffffff", 1.5, 1.5);
            opacity(1);
        }
    }

    // The ball: things behind it, the plain ball, then things on top, nearest last.
    let bx = w.x;
    let by = w.y;
    ell(bx + w.r * 0.1, by + w.r * 0.14, w.r * 1.04, w.r * 1.02, "#00000040");
    for pass in 2 {
        if pass == 1 {
            ell(bx, by, w.r, w.r, "#4a3aa8");
            ell(bx - w.r * 0.2, by - w.r * 0.22, w.r * 0.78, w.r * 0.74, "#5d4bc4");
            // Six dots on the plain ball, so you can see it roll before it picks anything up.
            for k in 6 {
                let u = k * 1.0472 + 0.4;
                let v = (k % 3) * 0.9 - 0.8;
                let n = world_dir(cos(u) * cos(v), sin(u) * cos(v), sin(v));
                if n[2] > 0.1 {
                    ell(bx + n[0] * w.r * 0.9, by + n[1] * w.r * 0.9, w.r * 0.1, w.r * 0.1 * n[2], "#c9bcff");
                }
            }
        }
        for sweep in 12 {
            // Draw in order of how far each thing points toward the viewer.
            let lo = -0.3 + sweep * 0.1;
            let hi = lo + 0.1;
            for i in w.nstuck {
                let k = w.stuck[i];
                let n = world_dir(k.nx, k.ny, k.nz);
                let behind = n[2] < 0;
                if (pass == 0) != behind { continue; }
                if n[2] < lo || n[2] >= hi + (if sweep == 11 { 2.0 } else { 0.0 }) { continue; }
                let px = bx + n[0] * k.d;
                let py = by + n[1] * k.d;
                save();
                translate(px, py);
                rotate(atan2(n[1], n[0]));
                // Things on the far side of the curve are seen at a slant, so they are squashed along the radius.
                scale(max(0.28, abs(n[2])), 1);
                rotate(k.turn);
                paint_thing(k.kind, k.hue, k.s * 0.62);
                restore();
            }
        }
    }
}

export "katamari-rolling" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let ratio = number_control("ratio", 0.5);
    let rule = toggle("rule");
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World {};
        w.r = START_R;
        build_field();
    }
    for i in steps {
        step(tick(replay()), ratio, rule);
        // The camera pulls back as the ball grows.
        w.zoom += (14 / (w.r + 10) - w.zoom) * min(1.0, 2.2 * STEP);
    }

    // Grass, then the field through the camera.
    rect(0, 0, 160, 100, "#4f9d5d");
    save();
    translate(80, 50);
    scale(w.zoom, w.zoom);
    translate(-w.x, -w.y);
    draw_world(ratio, rule, time);
    restore();

    // How big the ball is, and how big a thing can be and still stick.
    rect(5, 5, 42, 6, "#00000066");
    rect(6, 6, min(40.0, w.r * 1.2), 4, "#c9bcff");
    if rule {
        rect(6 + min(40.0, w.r * 1.2 * ratio) - 0.5, 4, 1, 8, "#ffd447");
    }
}
