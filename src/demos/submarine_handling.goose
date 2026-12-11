namespace submarine_handling_lesson;
import stage;
import kit;
import std;
import math;

var backdrop: u8[64000] = [0;64000];   // rocky coral cavern mask (water transparent for HD ocean/sunbeams!)
var rock: u8[16000] = [0;16000];       // 1 where the cave is solid
var ready = false;

let LOOP = 11.0;
let THRUST = 105.0;     // acceleration from the propeller, pixels per second squared
let SINK = 70.0;        // what pulls the sub down when buoyancy is not neutral
let VENT_X = 44.0;

// The cave: a ceiling, a floor, a stalactite and a mound that pinch a channel between them.
fn solid_at(x: f64, y: f64) -> bool {
    if x < 3 || x > 156 { return true; }
    let roof = 9 + 7 * sin(x * 0.05 + 1.0) + 3 * sin(x * 0.13 + 0.4);
    var floor_y = 86 - 5 * sin(x * 0.045 + 0.7) - 3 * sin(x * 0.15 + 2.0);
    let m = (x - 83) / 21;
    if abs(m) < 1 { floor_y = min(floor_y, 66 + 18 * m * m); }
    let island = (x - 140) / 16;
    if abs(island) < 1 { floor_y = min(floor_y, 76 + 10 * island * island); }
    var drip = 0.0;
    let d = (x - 83) / 9;
    if abs(d) < 1 { drip = 50 - 4 * d * d; }
    return y < max(roof, drip) || y > floor_y;
}

fn floor_at(x: f64) -> f64 {
    var y = 60.0;
    while y < 98 && !solid_at(x, y) { y += 1; }
    return y;
}

// Water speed at a point. A vent blows up from the floor, a channel runs between the rocks.
fn current(x: f64, y: f64, on: bool) -> f64, f64 {
    if !on { return 0.0, 0.0; }
    var cx = 0.0;
    var cy = 0.0;
    let v = (x - VENT_X) / 9;
    if abs(v) < 1 && y > 18 {
        let fade = clamp((y - 18) / 14, 0.0, 1.0);
        cy = -42 * (1 - v * v) * fade;
    }
    let u = (y - 58) / 11;
    if abs(u) < 1 && x > 60 && x < 112 {
        let ends = min(1.0, min((x - 60) / 10, (112 - x) / 10));
        cx = 46 * (1 - u * u) * ends;
    }
    return cx, cy;
}

struct Bit { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, life: f64 = 0, kind: f64 = 0 }

struct Pearl { x: f64, y: f64, big: bool }
let PEARLS = [Pearl { 28, 68, false }, Pearl { 44, 28, false }, Pearl { 124, 58, false }, Pearl { 146, 44, true }];
// The autopilot's route: down to the first pearl, up the vent, through the channel, out the far side.
let ROUTE = [
    Pearl { 28, 68, false }, Pearl { 42, 70, false }, Pearl { 44, 28, false }, Pearl { 58, 44, false },
    Pearl { 66, 58, false }, Pearl { 124, 58, false }, Pearl { 146, 44, false },
];

struct Sub {
    x: f64 = 14, y: f64 = 52, vx: f64 = 0, vy: f64 = 0,
    pitch: f64 = 0, turn: f64 = 1, thrust: f64 = 0, spin: f64 = 0,
}
struct World {
    sub: Sub = Sub {},
    got: bool[4] = [false;4],
    stop: i64 = 0,           // which waypoint the autopilot is flying to
    seed: i64 = 7,
    spawn_vent: f64 = 0, spawn_channel: f64 = 0, spawn_bubble: f64 = 0,
    hold: f64 = 0,           // how long since the last pearl, to start the level over
}
var s = World {};
var bits: Bit[96] = [Bit {}; 96];
var snow: Bit[44] = [Bit {}; 44];

fn rnd() -> f64 {
    s.seed = (s.seed * 1103515245 + 12345) % 2147483648;
    return (s.seed / 65536 % 32768) / 32768.0;
}

fn restart() {
    s = World {};
    for i in 96 { bits[i] = Bit {}; }
    for i in 44 {
        snow[i] = Bit { rnd() * 160, 14 + rnd() * 80, 0, 0, 1, 0 };
    }
}

// Bake textured coral cavern rock walls with transparent water (alpha=0) so HD gradient & sunbeams shine behind!
fn paint_cave() {
    for y in 100 {
        for x in 160 {
            let i = y * 160 + x;
            let inside = solid_at(x, y);
            rock[i] = if inside { 1 } else { 0 };
            if inside {
                let strata = 0.5 + 0.5 * sin(y * 0.42 + sin(x * 0.14) * 1.4);
                let grain = 0.5 + 0.5 * sin(x * 0.85 + y * 0.35) * sin(y * 0.65 - x * 0.25);
                let coral = 0.5 + 0.5 * sin(x * 0.19 + y * 0.17);
                let depth = y / 100.0;
                var r = 24.0 + 18.0 * grain + 14.0 * strata - 6.0 * depth;
                var g = 32.0 + 14.0 * grain + 12.0 * strata - 10.0 * depth;
                var b = 56.0 + 18.0 * grain + 10.0 * strata - 12.0 * depth;
                // Rim facing open water: warm sunlit turquoise-coral edge on tops, cool teal shadow on undersides.
                let open_up = !solid_at(x, y - 1);
                let open_dn = !solid_at(x, y + 1);
                let open_side = !solid_at(x - 1, y) || !solid_at(x + 1, y);
                let open_up2 = !solid_at(x, y - 2);
                if open_up {
                    // Sunlit turquoise-moss & warm coral crust along top ledges!
                    r = 64.0 + 58.0 * coral;
                    g = 128.0 + 38.0 * (1.0 - coral);
                    b = 132.0 + 22.0 * (1.0 - coral);
                } else if open_up2 {
                    r = 52.0 + 30.0 * coral;
                    g = 86.0 + 24.0 * (1.0 - coral);
                    b = 104.0;
                } else if open_dn || open_side {
                    r = 44.0 + 16.0 * grain;
                    g = 94.0 + 24.0 * (1.0 - depth);
                    b = 126.0 + 20.0 * (1.0 - depth);
                }
                backdrop[i * 4] = clamp(r, 0.0, 255.0) as u8;
                backdrop[i * 4 + 1] = clamp(g, 0.0, 255.0) as u8;
                backdrop[i * 4 + 2] = clamp(b, 0.0, 255.0) as u8;
                backdrop[i * 4 + 3] = 255;
            } else {
                backdrop[i * 4] = 0;
                backdrop[i * 4 + 1] = 0;
                backdrop[i * 4 + 2] = 0;
                backdrop[i * 4 + 3] = 0;
            }
        }
    }
    ready = true;
}

fn free_at(x: f64, y: f64) -> bool {
    return !solid_at(x, y);
}

// The hull is a small box. Corners and edge midpoints are enough to find rock.
fn hull_free(x: f64, y: f64) -> bool {
    return free_at(x - 6, y) && free_at(x + 6, y) && free_at(x, y - 3.5) && free_at(x, y + 3.5)
        && free_at(x - 5, y - 3) && free_at(x + 5, y - 3) && free_at(x - 5, y + 3) && free_at(x + 5, y + 3);
}

// Nobody playing: follow the route with a soft proportional steer, slowing near each waypoint.
fn autopilot(drag: f64, neutral: bool) -> Input {
    if s.stop >= 7 { return Input {}; }
    let t = ROUTE[s.stop];
    let ex = t.x - s.sub.x;
    let ey = t.y - s.sub.y;
    if hypot(ex, ey) < 5 && s.stop < 7 { s.stop += 1; }
    let lift = if neutral { 0.0 } else { -SINK / THRUST };
    return Input {
        x: clamp(ex * 0.12 - s.sub.vx * 0.05, -1.0, 1.0),
        y: clamp(ey * 0.12 - s.sub.vy * 0.05 + lift, -1.0, 1.0),
    };
}

fn step(ctrl: Pad, drag: f64, flow: bool, neutral: bool) {
    let b .= s.sub;
    let cx, cy = current(b.x, b.y, flow);

    // 1. Thrust is a force along the stick, and gravity only exists when buoyancy is off.
    var ax = ctrl.x * THRUST;
    var ay = ctrl.y * THRUST;
    if !neutral { ay += SINK; }

    // 2. Drag pushes against the speed relative to the WATER, not relative to the cave.
    //    A little linear drag stops the sub quickly, the speed-squared part sets a soft top speed.
    let rx = b.vx - cx;
    let ry = b.vy - cy;
    let k = drag * (0.8 + 0.03 * hypot(rx, ry));
    ax -= k * rx;
    ay -= k * ry;
    b.vx += ax * STEP;
    b.vy += ay * STEP;

    // Move one axis at a time. Hitting rock kills most of the speed on that axis.
    if hull_free(b.x + b.vx * STEP, b.y) { b.x += b.vx * STEP; } else { b.vx = -b.vx * 0.2; }
    if hull_free(b.x, b.y + b.vy * STEP) { b.y += b.vy * STEP; } else { b.vy = -b.vy * 0.2; }

    // The nose turns towards where the sub is going, a little late.
    let want = clamp(atan2(b.vy, max(abs(b.vx), 14.0)) * 0.8, -0.5, 0.5);
    b.pitch += (want - b.pitch) * min(1.0, 5 * STEP);
    let face = if b.vx > 6 { 1.0 } else if b.vx < -6 { -1.0 } else if ctrl.x > 0 { 1.0 } else if ctrl.x < 0 { -1.0 } else { b.turn };
    b.turn += (face - b.turn) * min(1.0, 12 * STEP);
    b.thrust = hypot(ctrl.x, ctrl.y);
    b.spin += b.thrust * STEP * 40;

    // Bubbles leave the propeller in proportion to thrust.
    s.spawn_bubble += b.thrust * 26 * STEP;
    if s.spawn_bubble >= 1 {
        s.spawn_bubble -= 1;
        let side = if b.turn >= 0 { 1.0 } else { -1.0 };
        add_bit(b.x - side * 9.0, b.y + 0.6, b.vx * 0.3 - side * 11.0 + (rnd() - 0.5) * 8.0, b.vy * 0.3 + (rnd() - 0.5) * 8.0, 1.5, 2);
    }
    // Water that is moving: streaks in the vent and the channel, and drifting specks everywhere.
    if flow {
        s.spawn_vent += 20 * STEP;
        s.spawn_channel += 28 * STEP;
        if s.spawn_vent >= 1 {
            s.spawn_vent -= 1;
            let sx = VENT_X + (rnd() - 0.5) * 14;
            add_bit(sx, floor_at(sx) - 3, 0, 0, 3, 1);
        }
        if s.spawn_channel >= 1 {
            s.spawn_channel -= 1;
            add_bit(62, 49 + rnd() * 18, 0, 0, 3, 1);
        }
    }
    for i in 96 {
        let p .= bits[i];
        if p.life > 0 {
            let wx, wy = current(p.x, p.y, flow);
            if p.kind == 1 {
                // A streak is just a bit of water, so it moves at the water's speed.
                p.vx = wx;
                p.vy = wy;
            } else {
                // A bubble is pulled towards the water's speed and floats up a little.
                p.vx += (wx - p.vx) * 2 * STEP;
                p.vy += (wy - 16 - p.vy) * 2 * STEP;
            }
            p.x += p.vx * STEP;
            p.y += p.vy * STEP;
            p.life -= STEP;
            if p.kind == 1 && (wx == 0 && wy == 0) { p.life = 0; }
            if p.y < 16 || p.x > 158 || p.x < 4 { p.life = 0; }
        }
    }
    for i in 44 {
        let p .= snow[i];
        let wx, wy = current(p.x, p.y, flow);
        p.vx += (wx - 1.5 - p.vx) * 1.5 * STEP;
        p.vy += (wy + 1.2 * sin(sim_time() * 0.7 + i) - p.vy) * 1.5 * STEP;
        p.x += p.vx * STEP;
        p.y += p.vy * STEP;
        if p.x < 0 { p.x += 160; }
        if p.x > 160 { p.x -= 160; }
        if p.y < 14 { p.y += 84; }
        if p.y > 98 { p.y -= 84; }
    }

    // Pearls.
    for i in 4 {
        let q = PEARLS[i];
        if !s.got[i] && hypot(q.x - b.x, q.y - b.y) < 8 { s.got[i] = true; }
    }
    if s.got[3] { s.hold += STEP; }
    if s.hold > 2.0 && playing() { restart(); }
}

fn add_bit(x: f64, y: f64, vx: f64, vy: f64, life: f64, kind: f64) {
    for i in 96 {
        if bits[i].life <= 0 {
            bits[i] = Bit { x, y, vx, vy, life, kind };
            return;
        }
    }
}

// ---- Deep-Ocean Sunlit Cavern, Coral, Kelp & Sub Culture Rendering ----

fn draw_ocean_and_sunbeams(t: f64) {
    // Rich sunlit turquoise surface fading into deep abyssal ocean cavern blue.
    grad_rect(0.0, 0.0, 160.0, 34.0, "#38d9e0", "#1273a6");
    grad_rect(0.0, 34.0, 160.0, 66.0, "#1273a6", "#051933");

    // Shimmering sunlit turquoise ocean surface light & animated surface wave ripples overhead.
    additive(true);
    opacity(0.45);
    radial_glow(38.0, 4.0, 48.0, "#9efffa", "#00000000");
    radial_glow(114.0, 4.0, 52.0, "#7ef6ff", "#00000000");
    for wv in 8 {
        let wx = ((wv * 22.0 + t * 9.0) % 176.0) - 8.0;
        let wy = 4.5 + (wv % 2) * 3.2;
        opacity(0.32 + 0.18 * sin(t * 3.0 + wv));
        line_w(wx, wy, wx + 12.0, wy + sin(t * 2.0 + wv) * 0.8, "#d4ffff", 1.1);
    }

    // Soft diagonal volumetric sunbeams swaying gently down through the cavern water!
    for i in 6 {
        let sway = sin(t * 0.75 + i * 1.4) * 5.0;
        let sx = 12.0 + i * 28.0 + sway;
        let wd = 7.5 + (i % 3) * 3.5;
        let alpha = 0.08 + 0.05 * sin(t * 1.3 + i * 2.1);
        opacity(alpha);
        quad(sx, 0.0, sx + wd, 0.0, sx + wd + 30.0, 96.0, sx + 18.0, 96.0, "#a8fff8");
        opacity(alpha * 0.6);
        quad(sx + wd * 0.25, 0.0, sx + wd * 0.7, 0.0, sx + wd * 0.7 + 26.0, 96.0, sx + wd * 0.25 + 22.0, 96.0, "#e6ffff");
    }
    additive(false);
    opacity(1.0);
}

fn draw_coral_tufts(t: f64) {
    // Vibrant reef coral polyps & hydrothermal vent chimney nestled on the cavern floor.
    let vy = floor_at(VENT_X);
    tri(VENT_X - 7.0, vy + 2.0, VENT_X - 3.0, vy - 4.5, VENT_X + 3.0, vy - 4.5, "#3a3852");
    tri(VENT_X - 7.0, vy + 2.0, VENT_X + 3.0, vy - 4.5, VENT_X + 7.5, vy + 2.0, "#27253b");
    ell(VENT_X, vy - 4.5, 3.2, 1.1, "#5ef5e8");

    // Decorative coral clusters on cavern rock shelves.
    let cx = [14.0, 62.0, 82.0, 106.0, 136.0];
    for i in 5 {
        let x = cx[i];
        let y = floor_at(x);
        let col = if i % 3 == 0 { "#ff6b8b" } else if i % 3 == 1 { "#ff9f5a" } else { "#c47aff" };
        let hi = if i % 3 == 0 { "#ffc2d0" } else if i % 3 == 1 { "#ffd8b0" } else { "#ead0ff" };
        let w = sin(t * 1.8 + i * 1.7) * 0.6;
        line_w(x, y + 0.5, x - 2.6 + w, y - 4.2, col, 1.5);
        line_w(x, y + 0.5, x + 0.5 + w, y - 5.4, col, 1.6);
        line_w(x, y + 0.5, x + 3.0 + w, y - 3.8, col, 1.4);
        ell(x - 2.6 + w, y - 4.4, 1.1, 1.1, hi);
        ell(x + 0.5 + w, y - 5.6, 1.2, 1.2, hi);
        ell(x + 3.0 + w, y - 4.0, 1.0, 1.0, hi);
    }
}

fn kelp(x: f64, base: f64, len: f64, flow: bool, phase: f64) {
    // Multi-layered swaying emerald kelp fronds reacting organically to the water current!
    let cx, cy = current(x, base - len * 0.5, flow);
    let lean = cx * 0.22 + 1.4 * sin(sim_time() * 1.4 + phase);
    var px = x;
    var py = base;
    for i in 6 {
        let f = (i + 1) / 6.0;
        let nx = x + lean * f * f * len / 8.0 + cy * 0.04 * sin(sim_time() * 9.0 + phase + i);
        let ny = base - len * f;
        line_w(px, py, nx, ny, "#187a59", 1.8 - f * 0.8);
        line_w(px, py, nx, ny, "#3de09a", 0.9 - f * 0.4);
        // Alternating swaying frond leaves along the stalk.
        let side = if i % 2 == 0 { 1.0 } else { -1.0 };
        let lw = 2.6 * (1.0 - f * 0.35);
        ell(nx + side * lw * 0.7, ny + 0.4, lw, 0.9, if i % 2 == 0 { "#2fc482" } else { "#5ef2ad" });
        px = nx;
        py = ny;
    }
    ell(px, py, 1.4, 1.7, "#82ffbe");
}

fn draw_sub(b: Sub) {
    let flip = b.turn < 0.0;
    let dir = if flip { -1.0 } else { 1.0 };
    // Remember art.ts applies rotate(angle) BEFORE scale(-1, 1), so negate pitch when flipped!
    let rot_frame = if flip { -b.pitch } else { b.pitch };
    let beam_ang = if flip { PI - b.pitch } else { b.pitch };

    // Volumetric glowing yellow-cyan searchlight cone ahead of the glass dome!
    let nose_x = b.x + cos(beam_ang) * 7.8;
    let nose_y = b.y + sin(beam_ang) * 7.8 + 0.4;
    let spread = 0.28;
    let reach = 38.0;
    let ax = nose_x + cos(beam_ang - spread) * reach;
    let ay = nose_y + sin(beam_ang - spread) * reach;
    let bx = nose_x + cos(beam_ang + spread) * reach;
    let by = nose_y + sin(beam_ang + spread) * reach;
    let mx = nose_x + cos(beam_ang - spread * 0.5) * (reach * 0.65);
    let my = nose_y + sin(beam_ang - spread * 0.5) * (reach * 0.65);
    let nx = nose_x + cos(beam_ang + spread * 0.5) * (reach * 0.65);
    let ny = nose_y + sin(beam_ang + spread * 0.5) * (reach * 0.65);

    additive(true);
    opacity(0.18);
    tri(nose_x, nose_y, ax, ay, bx, by, "#8cf8ff");
    opacity(0.24);
    tri(nose_x, nose_y, mx, my, nx, ny, "#fff6b8");
    opacity(0.68);
    radial_glow(nose_x, nose_y, 7.5, "#fff7c2", "#00000000");
    additive(false);
    opacity(1.0);

    // Subtle spinning propeller blur behind the stern when thrusting!
    if b.thrust > 0.05 {
        let px = b.x - cos(beam_ang) * 9.5;
        let py = b.y - sin(beam_ang) * 9.5 + 0.6;
        opacity(0.45 * min(1.0, b.thrust));
        ell(px, py, 1.3, 2.2 + 1.2 * abs(sin(b.spin)), "#d8f8ff");
        opacity(1.0);
    }

    // Crisp Sub Culture Yellow Submarine sprite (natural aspect 2.0211, flipped cleanly when turning!).
    let sw = 24.5;
    let sh = sw / 2.0211;
    draw_frame("sprites/submarine.webp", 0.0, 0.0, 1.0, 1.0, b.x - sw * 0.5, b.y - sh * 0.58, sw, sh, flip, rot_frame);

    // Tiny specular headlight lamp lens on the bow.
    ell(nose_x - dir * 0.6, nose_y, 1.0, 1.0, "#ffffff");
}

export "submarine-handling" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let drag = number_control("drag", 1.0);
    let flow = toggle("current");
    let neutral = toggle("neutral");
    if !ready { paint_cave(); }
    let steps, reset = advance(time, dt, LOOP);
    if reset { restart(); }
    for i in steps {
        let c = tick(autopilot(drag, neutral));
        step(c, drag, flow, neutral);
    }

    let t = sim_time();
    // 1. HD deep-ocean gradient + sunlit surface + swaying diagonal volumetric sunbeams!
    draw_ocean_and_sunbeams(t);
    // 2. Textured rocky coral cavern walls composited cleanly over the water & sunbeams.
    pixel_buffer(backdrop[..], 160, 100);
    // 3. Reef corals, hydrothermal vent & swaying multi-blade kelp fronds.
    draw_coral_tufts(t);
    kelp(20, floor_at(20), 13, flow, 0.0);
    kelp(35, floor_at(35), 12, flow, 1.7);
    kelp(53, floor_at(53), 14, flow, 3.1);
    kelp(75, floor_at(75), 12, flow, 4.2);
    kelp(83, 66, 14, flow, 0.9);
    kelp(91, floor_at(91), 13, flow, 2.5);
    kelp(116, floor_at(116), 15, flow, 5.0);
    kelp(124, floor_at(124), 12, flow, 1.1);

    // Ambient suspended underwater marine snow.
    for i in 44 {
        let p = snow[i];
        if free_at(p.x, p.y) {
            opacity(0.45);
            line_w(p.x, p.y, p.x - p.vx * 0.11, p.y - p.vy * 0.11, "#c8f6ff", 0.65);
            opacity(1.0);
        }
    }

    // Current flow streaks (kind == 1) & shimmering rising bubbles (kind == 2).
    for i in 96 {
        let p = bits[i];
        if p.life > 0 && free_at(p.x, p.y) {
            if p.kind == 1 {
                opacity(0.65 * min(1.0, p.life));
                line_w(p.x, p.y, p.x - p.vx * 0.18, p.y - p.vy * 0.18, "#8cf8ff", 0.9);
                line_w(p.x, p.y, p.x - p.vx * 0.08, p.y - p.vy * 0.08, "#ffffff", 0.55);
            } else {
                let r = 0.85 + p.life * 0.55;
                opacity(0.28 * min(1.0, p.life * 2.0));
                ell(p.x, p.y, r, r, "#88ecff");
                opacity(0.85 * min(1.0, p.life * 2.0));
                ring_w(p.x, p.y, r, "#e4fbff", 0.55);
                ell(p.x - r * 0.35, p.y - r * 0.35, r * 0.28, r * 0.28, "#ffffff");
            }
            opacity(1.0);
        }
    }

    // Shimmering luminous pearls to collect.
    for i in 4 {
        let q = PEARLS[i];
        if !s.got[i] {
            let pulse = 1.0 + 0.18 * sin(t * 4.2 + i);
            let r = if q.big { 3.2 } else { 2.2 };
            additive(true);
            opacity(0.75);
            radial_glow(q.x, q.y, (if q.big { 12.0 } else { 8.0 }) * pulse, "#7effe8", "#00000000");
            additive(false);
            opacity(1.0);
            ell(q.x, q.y, r + 0.5, r + 0.5, "#1d6b7a");
            ell(q.x, q.y, r, r, "#e0fff8");
            ell(q.x - r * 0.3, q.y - r * 0.3, r * 0.38, r * 0.38, "#ffffff");
        }
    }

    draw_sub(s.sub);

    // Clean top-left dark translucent pearl & buoyancy HUD pill.
    opacity(0.82);
    round_rect(3.0, 2.5, 62.0, 9.0, 2.0, "#051224");
    opacity(1.0);
    box(3.0, 2.5, 62.0, 9.0, "#3ca8bd");
    for i in 4 {
        let px_pip = 8.5 + i * 6.0;
        if s.got[i] {
            ell(px_pip, 7.0, 2.0, 2.0, "#6effe0");
            ell(px_pip - 0.5, 6.5, 0.7, 0.7, "#ffffff");
        } else {
            ring_w(px_pip, 7.0, 1.7, "#4d7894", 0.7);
        }
    }
    label(if neutral { "NEUTRAL" } else { "SINKING" }, 62.0, 5.0, if neutral { "#7effe8" } else { "#ffb86b" }, 3.5, 2);
}
