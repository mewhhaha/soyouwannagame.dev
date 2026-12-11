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

let COLS = ["#ff5268", "#ffd447", "#36d98c", "#52a8ff", "#ff74a8", "#6be8d4", "#ff9f42", "#b88cff"];

struct Thing { x: f64 = 0, y: f64 = 0, s: f64 = 1, kind: i64 = 0, hue: i64 = 0, taken: bool = false, shake: f64 = 0, turn: f64 = 0 }
// A thing on the ball: a direction on the ball's surface (in the ball's own frame, so it turns
// with the ball), how far from the middle it sits, and what it is.
struct Stuck { nx: f64 = 0, ny: f64 = 0, nz: f64 = 0, d: f64 = 0, s: f64 = 1, kind: i64 = 0, hue: i64 = 0, turn: f64 = 0 }

struct World {
    x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0,
    r: f64 = 4,
    heading: f64 = 0,      // smooth visual push angle for the tiny Prince behind the ball
    pwalk: f64 = 0,        // accumulated push stride for Prince leg animation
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
        let want = atan2(w.vy, w.vx);
        var d = want - w.heading;
        while d > PI { d -= 2 * PI; }
        while d < -PI { d += 2 * PI; }
        w.heading += clamp(d, -10.0 * STEP, 10.0 * STEP);
        w.pwalk += speed * STEP / max(3.5, w.r * 0.45);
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

// ---- charming recognizable miniature Katamari Damacy props ----

fn paint_thing(kind: i64, hue: i64, r: f64) {
    let c = COLS[hue % 8];
    if kind == 0 {
        // Glossy Red Apple with crisp dark stem & bright green leaf!
        ell(0, 0, r * 1.04, r * 0.96, "#8c1622");
        ell(0, 0, r * 0.92, r * 0.86, "#eb3446");
        ell(-r * 0.26, -r * 0.26, r * 0.36, r * 0.26, "#ff99a4");
        ell(-r * 0.34, -r * 0.32, r * 0.14, r * 0.14, "#ffffff");
        // Stem + cheerful green leaf.
        line_w(0, -r * 0.55, r * 0.12, -r * 1.02, "#4a2c16", max(0.35, r * 0.22));
        ell(r * 0.42, -r * 0.78, r * 0.36, r * 0.20, "#38c964");
    } else if kind == 1 {
        // Crisp Yellow Wooden Pencil (pink eraser, silver ferrule, yellow shaft, sharpened tip)!
        let hl = r * 1.15;
        let hw = r * 0.36;
        // Pink eraser & silver ferrule on left.
        round_rect(-hl, -hw, hl * 0.32, hw * 2.0, hw * 0.5, "#ff7fa6");
        rect(-hl * 0.72, -hw, hl * 0.16, hw * 2.0, "#cfd6e4");
        // Bright hexagonal yellow pencil shaft.
        rect(-hl * 0.56, -hw, hl * 1.12, hw * 2.0, "#f5be22");
        rect(-hl * 0.56, -hw * 0.55, hl * 1.12, hw * 0.7, "#ffe466");
        // Sharpened wood cone & dark graphite tip on right.
        tri(hl * 0.56, -hw, hl * 0.56, hw, hl * 1.08, 0, "#f0c996");
        tri(hl * 0.88, -hw * 0.38, hl * 0.88, hw * 0.38, hl * 1.08, 0, "#242836");
    } else if kind == 2 {
        // Charming Slatted Wooden Park Bench with dark iron armrests!
        let hw = r * 1.0;
        let hh = r * 0.58;
        round_rect(-hw, -hh, hw * 2.0, hh * 2.0, r * 0.16, "#2c333d");
        // Three warm cedar wood slats.
        rect(-hw * 0.86, -hh * 0.82, hw * 1.72, hh * 0.42, "#c98548");
        rect(-hw * 0.86, -hh * 0.22, hw * 1.72, hh * 0.44, "#dea062");
        rect(-hw * 0.86, hh * 0.38, hw * 1.72, hh * 0.42, "#b57238");
        // Dark wrought-iron end arms.
        rect(-hw * 0.96, -hh * 0.92, hw * 0.16, hh * 1.84, "#1e242c");
        rect(hw * 0.80, -hh * 0.92, hw * 0.16, hh * 1.84, "#1e242c");
    } else if kind == 3 {
        // Iconic Bright Orange Traffic Cone with crisp white reflective collar!
        let hb = r * 0.88;
        round_rect(-hb, -hb, hb * 2.0, hb * 2.0, r * 0.18, "#c74814");
        ell(0, 0, r * 0.82, r * 0.82, "#ff6f24");
        ell(0, 0, r * 0.56, r * 0.56, "#f7fbff");
        ell(0, 0, r * 0.34, r * 0.34, "#ff6f24");
        ell(-r * 0.08, -r * 0.08, r * 0.14, r * 0.14, "#241612");
    } else if kind == 4 {
        // Cheerful Candy-Striped Japanese Shop Awning!
        let hw = r * 0.96;
        let hh = r * 0.72;
        let stripe_col = if hue % 2 == 0 { "#eb4454" } else { "#3688f0" };
        round_rect(-hw, -hh, hw * 2.0, hh * 2.0, r * 0.16, "#2a2024");
        for s in 5 {
            let sx = -hw * 0.92 + s * (hw * 1.84 / 5.0);
            let sw = hw * 1.84 / 5.0 + 0.15;
            rect(sx, -hh * 0.88, sw, hh * 1.76, if s % 2 == 0 { stripe_col } else { "#fff9ef" });
        }
        // Subtle roof slope shadow along bottom rim.
        rect(-hw * 0.92, hh * 0.55, hw * 1.84, hh * 0.33, "rgba(0,0,0,0.22)");
    } else if kind == 5 {
        // Tiny Colorful Toy Car with tires, gleaming blue windshield, headlights & taillights!
        let hw = r * 1.02;
        let hh = r * 0.56;
        // Four tiny black tires peeking out.
        rect(-hw * 0.72, -hh * 1.12, hw * 0.38, hh * 0.26, "#1b1e28");
        rect(hw * 0.34, -hh * 1.12, hw * 0.38, hh * 0.26, "#1b1e28");
        rect(-hw * 0.72, hh * 0.86, hw * 0.38, hh * 0.26, "#1b1e28");
        rect(hw * 0.34, hh * 0.86, hw * 0.38, hh * 0.26, "#1b1e28");
        // Rounded colorful car chassis.
        round_rect(-hw, -hh, hw * 2.0, hh * 2.0, hh * 0.55, c);
        // Cabin roof & glossy sky-blue front/rear windshields.
        round_rect(-hw * 0.48, -hh * 0.78, hw * 0.96, hh * 1.56, hh * 0.3, "#1a2b48");
        round_rect(-hw * 0.28, -hh * 0.66, hw * 0.50, hh * 1.32, hh * 0.22, c);
        rect(hw * 0.24, -hh * 0.66, hw * 0.20, hh * 1.32, "#78d2ff");
        rect(-hw * 0.44, -hh * 0.62, hw * 0.14, hh * 1.24, "#5bb8eb");
        // Bright yellow headlights (front +X) & crimson taillights (-X).
        ell(hw * 0.88, -hh * 0.52, r * 0.14, r * 0.12, "#fff096");
        ell(hw * 0.88, hh * 0.52, r * 0.14, r * 0.12, "#fff096");
        rect(-hw * 0.96, -hh * 0.65, hw * 0.1, hh * 0.35, "#ff3b4e");
        rect(-hw * 0.96, hh * 0.30, hw * 0.1, hh * 0.35, "#ff3b4e");
    } else if kind == 6 {
        // Lush Miniature Park Tree with layered sunlit emerald puffs & sakura blossoms!
        ell(0, 0, r * 1.0, r * 1.0, "#1d6e44");
        ell(-r * 0.34, r * 0.18, r * 0.58, r * 0.58, "#288f56");
        ell(r * 0.32, r * 0.22, r * 0.54, r * 0.54, "#24804d");
        ell(-r * 0.12, -r * 0.26, r * 0.64, r * 0.62, "#3cd178");
        ell(-r * 0.25, -r * 0.34, r * 0.34, r * 0.32, "#8ef0a8");
        // Cheerful tiny pink cherry-blossom dots!
        ell(r * 0.28, -r * 0.24, r * 0.15, r * 0.15, "#ff9ec4");
        ell(-r * 0.38, -r * 0.02, r * 0.14, r * 0.14, "#ffd4e6");
        ell(r * 0.06, r * 0.36, r * 0.14, r * 0.14, "#ff9ec4");
    } else {
        // Miniature Japanese Town House with pitched tiled roof & white ridge beam!
        let hw = r * 0.92;
        let hh = r * 0.78;
        let roof_a = if hue % 2 == 0 { "#c9463c" } else { "#3b76bd" };
        let roof_b = if hue % 2 == 0 { "#eb6a58" } else { "#5a9ae3" };
        round_rect(-hw, -hh, hw * 2.0, hh * 2.0, r * 0.14, "#f4ebd6");
        rect(-hw * 0.92, -hh * 0.90, hw * 1.84, hh * 0.90, roof_b);
        rect(-hw * 0.92, 0, hw * 1.84, hh * 0.90, roof_a);
        // Crisp white Japanese gable ridge beam & tile ribs.
        rect(-hw * 0.94, -hh * 0.08, hw * 1.88, hh * 0.16, "#fff8eb");
        line_w(-hw * 0.45, -hh * 0.88, -hw * 0.45, hh * 0.88, "rgba(0,0,0,0.16)", max(0.3, r * 0.05));
        line_w(hw * 0.45, -hh * 0.88, hw * 0.45, hh * 0.88, "rgba(0,0,0,0.16)", max(0.3, r * 0.05));
    }
}

// The tiny green-clad Katamari Prince with hammer-shaped head & golden antenna crown pushing behind the ball!
fn draw_prince(bx: f64, by: f64, r: f64, ang: f64, walk: f64) {
    let ps = max(0.75, min(2.2, r * 0.16 + 0.35));
    let px = bx - cos(ang) * (r + 3.2 * ps);
    let py = by - sin(ang) * (r + 3.2 * ps);
    let kick = sin(walk * 5.2) * 1.4 * ps;

    ell(px + 0.6 * ps, py + 0.9 * ps, 2.8 * ps, 2.4 * ps, "rgba(0,0,0,0.34)");
    save();
    translate(px, py);
    rotate(ang);
    // Tiny scrambling purple-magenta Prince boots kicking rapidly behind!
    ell(-2.4 * ps + kick, -1.2 * ps, 1.15 * ps, 0.78 * ps, "#c93b9c");
    ell(-2.4 * ps - kick, 1.2 * ps, 1.15 * ps, 0.78 * ps, "#c93b9c");
    // Outstretched bright green arms pushing against the Katamari!
    line_w(0.4 * ps, -1.9 * ps, 3.0 * ps, -1.5 * ps, "#36c958", 1.1 * ps);
    line_w(0.4 * ps, 1.9 * ps, 3.0 * ps, 1.5 * ps, "#36c958", 1.1 * ps);
    ell(3.1 * ps, -1.5 * ps, 0.75 * ps, 0.75 * ps, "#a8ff66");
    ell(3.1 * ps, 1.5 * ps, 0.75 * ps, 0.75 * ps, "#a8ff66");
    // Green Prince body & sunny yellow chest sash.
    ell(-0.4 * ps, 0, 1.9 * ps, 2.2 * ps, "#2eb84e");
    rect(-0.9 * ps, -1.7 * ps, 1.0 * ps, 3.4 * ps, "#ffe047");
    // Iconic horizontal capsule/hammer-shaped Prince head (wide along Y)!
    round_rect(-1.2 * ps, -3.4 * ps, 2.7 * ps, 6.8 * ps, 1.3 * ps, "#1f8f38");
    round_rect(-0.95 * ps, -3.1 * ps, 2.2 * ps, 6.2 * ps, 1.1 * ps, "#47e362");
    // Cute cream oval face looking toward the Katamari.
    ell(0.85 * ps, 0, 0.9 * ps, 1.65 * ps, "#fff0cc");
    ell(1.15 * ps, -0.55 * ps, 0.28 * ps, 0.28 * ps, "#1c1a24");
    ell(1.15 * ps, 0.55 * ps, 0.28 * ps, 0.28 * ps, "#1c1a24");
    // Iconic golden antenna crown with bright yellow ball tip!
    line_w(-0.2 * ps, 0, -2.5 * ps, 0, "#e6b830", 0.55 * ps);
    ell(-2.9 * ps, 0, 0.85 * ps, 0.85 * ps, "#ffe44d");
    ell(-3.05 * ps, -0.2 * ps, 0.32 * ps, 0.32 * ps, "#ffffff");
    restore();
}

fn draw_world(ratio: f64, rule: bool, time: f64) {
    let z = w.zoom;
    // Tile the cheerful 3D Blender Japanese town park smoothly across the visible world!
    let tx0 = floor((w.x - 95.0 / z) / 160.0) as i64;
    let tx1 = floor((w.x + 95.0 / z) / 160.0) as i64;
    let ty0 = floor((w.y - 65.0 / z) / 100.0) as i64;
    let ty1 = floor((w.y + 65.0 / z) / 100.0) as i64;
    for ty in ty0..ty1 + 1 {
        for tx in tx0..tx1 + 1 {
            draw_image("blender/katamari-park.webp", tx * 160.0, ty * 100.0, 160.6, 100.6);
        }
    }

    // Things lying around the park, with crisp soft shadows and glowing white pickup rings!
    for i in COUNT {
        let t = w.things[i];
        if t.taken { continue; }
        let dx = t.x - w.x;
        let dy = t.y - w.y;
        if abs(dx) > 100 / z + t.s || abs(dy) > 66 / z + t.s { continue; }
        let wob = if t.shake > 0 { sin(time * 60) * t.shake * 3 } else { 0.0 };
        ell(t.x + wob + t.s * 0.12, t.y + t.s * 0.16, t.s * 0.56, t.s * 0.50, "rgba(0,0,0,0.34)");
        save();
        translate(t.x + wob, t.y);
        rotate(t.turn);
        paint_thing(t.kind, t.hue, t.s / 2);
        restore();
        if can_stick(t.s, ratio, rule) && hypot(dx, dy) < 48 / z {
            let pulse = 0.45 + 0.25 * sin(time * 6.0 + i * 0.5);
            opacity(pulse);
            ring_w(t.x, t.y, t.s / 2 + 1.5, "#ffffff", max(0.6, 0.9 / z), 1.8, 1.4);
            opacity(1);
        }
    }

    // Tiny green-clad Katamari Prince pushing right behind the ball!
    let bx = w.x;
    let by = w.y;
    draw_prince(bx, by, w.r, w.heading, w.pwalk);

    // The vibrant 3D-shaded Katamari ball: behind-props -> faceted shaded core -> front-props!
    ell(bx + w.r * 0.14, by + w.r * 0.18, w.r * 1.06, w.r * 1.02, "rgba(0,0,0,0.36)");
    for pass in 2 {
        if pass == 1 {
            // Vibrant faceted Katamari Damacy emerald-lime & sunny-yellow 3D-shaded sphere!
            ell(bx, by, w.r, w.r, "#2a9e58");
            radial_glow(bx - w.r * 0.28, by - w.r * 0.28, w.r * 1.25, "#9cf578", "#279150");
            // Cheerful colorful Katamari surface dimples/facets spinning smoothly in 3D!
            for k in 8 {
                let u = k * 0.7854 + 0.35;
                let v = (k % 3) * 0.85 - 0.85;
                let n = world_dir(cos(u) * cos(v), sin(u) * cos(v), sin(v));
                if n[2] > 0.08 {
                    let dot_col = if k % 3 == 0 { "#ffe45e" } else if k % 3 == 1 { "#ff6b94" } else { "#7ef0ff" };
                    ell(bx + n[0] * w.r * 0.86, by + n[1] * w.r * 0.86,
                        w.r * 0.17, w.r * 0.17 * max(0.3, n[2]), dot_col);
                }
            }
            // Glossy 3D highlight rim.
            ell(bx - w.r * 0.32, by - w.r * 0.34, w.r * 0.26, w.r * 0.18, "rgba(255,255,255,0.42)");
            ring_w(bx, by, w.r, "rgba(22,68,38,0.45)", max(0.45, w.r * 0.04));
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

    // Sunny Japanese park field through the zooming Katamari camera.
    rect(0, 0, 160, 100, "#4f9d5d");
    save();
    translate(80, 50);
    scale(w.zoom, w.zoom);
    translate(-w.x, -w.y);
    draw_world(ratio, rule, time);
    restore();

    // Cheerful Katamari Damacy Size HUD pill (top-left) showing ball diameter & max-stick rule marker!
    round_rect(3.5, 3.0, 62.0, 13.5, 2.4, "rgba(12,16,28,0.86)");
    box(3.7, 3.2, 61.6, 13.1, "rgba(148,242,126,0.55)");
    label("KATAMARI", 7.0, 4.8, "#9ef584", 3.3);
    label_number(w.r * 5.0, 0, 54.0, 4.4, "#ffe45e", 4.2, 2);
    label("cm", 62.5, 5.1, "#ffe45e", 3.1, 2);

    // Ball size bar + golden size-threshold needle.
    round_rect(7.0, 10.6, 54.0, 3.6, 1.2, "#1c2638");
    let bar_fill = min(54.0, w.r * 1.55);
    grad_rect(7.0, 10.8, bar_fill, 3.2, "#46e078", "#ffe45e", true);
    if rule {
        let thresh_x = 7.0 + min(54.0, w.r * 1.55 * ratio);
        rect(thresh_x - 0.7, 9.4, 1.4, 6.0, "#ff5c72");
        tri(thresh_x, 9.8, thresh_x - 1.6, 8.0, thresh_x + 1.6, 8.0, "#ffd447");
    }

    // Compact size-rule status badge (top-right).
    round_rect(114.5, 3.0, 42.0, 8.2, 2.0, "rgba(12,16,28,0.84)");
    box(114.7, 3.2, 41.6, 7.8, if rule { "rgba(255,212,71,0.55)" } else { "rgba(255,92,114,0.55)" });
    label(if rule { "SIZE RULE ON" } else { "NO SIZE LIMIT" }, 135.5, 5.1, if rule { "#ffe45e" } else { "#ff8c9a" }, 3.4, 1);
}
