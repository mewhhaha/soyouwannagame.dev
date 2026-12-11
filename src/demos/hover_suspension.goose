namespace hover_suspension_lesson;
import stage;
import kit;
import std;
import math;

// A craft that floats on springs it does not have. Four probes under the hull each measure the
// distance straight down to the track. A probe closer than the rest height pushes the craft up,
// like a spring: harder the more it is squashed. A damper adds a push against the speed the
// distance is changing at, which is what stops the bouncing. Front and back probes push by
// different amounts over a bump, so the nose pitches by itself.

let LOOP = 15.0;
let GRAVITY = 120.0;
let REST = 14.0;           // the height each probe tries to hold above the track
let INERTIA = 110.0;
let SCREEN_X = 62.0;       // the craft stays here, the track scrolls past
let PROBE_X = [-13.0, -4.5, 4.5, 13.0];

struct Craft {
    y: f64 = 54, vy: f64 = 0, angle: f64 = 0.0, spin: f64 = 0, dist: f64 = 0, speed: f64 = 70,
    gap: f64[4] = [REST; 4],      // each probe's distance to the track
    push: f64[4] = [0.0; 4],      // and the push it gave this step
}
var craft = Craft {};

// Height of the track at distance x along it: a long swell, a ramp with a step, and a patch of ripples.
fn ground(x: f64) -> f64 {
    let p = x % 360;
    var rise = 0.0;
    if p > 140 && p < 185 { rise = 10 * ease((p - 140) / 45); }
    if p >= 185 && p <= 225 { rise = 10; }
    if p > 225 && p < 245 { rise = 10 * (1 - ease((p - 225) / 20)); }
    if p > 275 && p < 345 { rise = 3.0 * sin((p - 275) * 0.55) * sin((p - 275) / 70 * PI); }
    return 88 - rise + 1.5 * sin(x * 0.035);
}
fn ease(t: f64) -> f64 { return t * t * (3 - 2 * t); }

fn start_over() {
    craft = Craft {};
    for i in 4 {
        craft.gap[i] = REST;
    }
}

fn step(ctrl: Pad, stiff: f64, damper: f64) {
    var c .= craft;
    if ctrl.jump_pressed { c.vy -= 70; }
    c.speed = approach(c.speed, 70 + ctrl.x * 35, 60 * STEP);
    c.dist += c.speed * STEP;

    var force = 0.0;
    var torque = 0.0;
    for i in 4 {
        // Where this probe is, and how far above the track.
        let rx = PROBE_X[i] * cos(c.angle) - 4.5 * sin(c.angle);
        let ry = PROBE_X[i] * sin(c.angle) + 4.5 * cos(c.angle);
        let gap = ground(c.dist + rx) - (c.y + ry);
        // How fast the gap is shrinking. This is what the damper pushes against.
        let closing = (c.gap[i] - gap) / STEP;
        c.gap[i] = gap;
        var push = 0.0;
        if gap < REST {
            push = stiff * (REST - gap) + damper * closing;
            // A probe can push but never pull.
            push = max(push, 0.0);
        }
        c.push[i] = push;
        force += push;
        torque -= push * rx;
    }
    c.vy += (GRAVITY - force) * STEP;
    c.spin += torque / INERTIA * STEP;
    c.y += c.vy * STEP;
    c.angle += c.spin * STEP;
    // A craft cannot tip over: stop the pitch at the limit.
    if abs(c.angle) > 0.55 {
        c.angle = clamp(c.angle, -0.55, 0.55);
        c.spin = 0;
    }
}

// ---- WipEout neon cyberpunk anti-gravity visuals ----

fn draw_backdrop(time: f64) {
    grad_rect(0, 0, 160, 100, "#0b0a20", "#1c1342");
    draw_image("bg/wipeout-city.webp", 0, 0, 160, 100);
    // Subtle dark atmospheric haze near the lower horizon so the cyber-highway & repulsors pop
    grad_rect(0, 44, 160, 56, "rgba(10,8,28,0.0)", "rgba(8,10,26,0.72)");

    // High-speed parallax neon light streaks & distant track pylons zipping past
    additive(true);
    for k in 6 {
        let kf = k as f64;
        let speed_mul = if k % 2 == 0 { 0.45 } else { 0.72 };
        let sx = 175.0 - ((craft.dist * speed_mul + kf * 31.0) % 190.0);
        let sy = 24.0 + (kf * 11.0 % 42.0);
        let col = if k % 2 == 0 { "rgba(69,246,255,0.34)" } else { "rgba(255,43,214,0.28)" };
        line_w(sx, sy, sx + 14.0 + craft.speed * 0.12, sy, col, 0.8);
    }
    additive(false);
}

fn draw_cyber_highway() {
    // Smooth undulating futuristic metallic anti-gravity highway with luminous neon rails & grid
    for i in 80 {
        let sx0 = (i as f64) * 2.0;
        let sx1 = sx0 + 2.05;
        let wx0 = craft.dist + sx0 - SCREEN_X;
        let wx1 = craft.dist + sx1 - SCREEN_X;
        let y0 = ground(wx0);
        let y1 = ground(wx1);

        // Deep metallic dark-indigo understructure
        quad(sx0, y0 + 2.8, sx1, y1 + 2.8, sx1, 100.0, sx0, 100.0, "#10142a");
        // Gleaming brushed cyber-steel top highway deck
        quad(sx0, y0, sx1, y1, sx1, y1 + 3.2, sx0, y0 + 3.2, "#29345c");
        // Subtle metallic highlight stripe inside deck
        quad(sx0, y0 + 0.7, sx1, y1 + 0.7, sx1, y1 + 1.5, sx0, y0 + 1.5, "#4c629c");

        // Scrolling luminous energy grid lines underneath the highway
        let grid_cell = floor(wx0 / 16.0);
        if wx0 - grid_cell * 16.0 < 2.0 {
            opacity(0.42);
            line_w(sx0, y0 + 3.2, sx0 - 4.0, 100.0, "#38d8ff", 0.65);
            opacity(1.0);
        }
        // Embedded glowing cyan speed chevrons along the metallic deck
        if floor(wx0 / 28.0) != floor(wx1 / 28.0) {
            additive(true);
            line_w(sx0, y0 + 1.2, sx0 + 3.2, y0 + 1.2, "#ff4fd8", 1.3);
            additive(false);
        }
    }

    // Horizontal luminous energy grid bands beneath the highway deck
    opacity(0.28);
    for row in 3 {
        let off = 6.0 + (row as f64) * 5.0;
        let col = if row % 2 == 0 { "#38e8ff" } else { "#ff2bd6" };
        for i in 40 {
            let sx0 = (i as f64) * 4.0;
            let sx1 = sx0 + 4.1;
            let y0 = ground(craft.dist + sx0 - SCREEN_X) + off;
            let y1 = ground(craft.dist + sx1 - SCREEN_X) + off;
            if y0 < 100.0 || y1 < 100.0 {
                line_w(sx0, y0, sx1, y1, col, 0.55);
            }
        }
    }
    opacity(1.0);

    // Radiant magenta secondary rail & blazing cyan upper neon edge strip with additive bloom
    additive(true);
    for i in 40 {
        let sx0 = (i as f64) * 4.0;
        let sx1 = sx0 + 4.15;
        let y0 = ground(craft.dist + sx0 - SCREEN_X);
        let y1 = ground(craft.dist + sx1 - SCREEN_X);
        // Magenta lower trim rail
        opacity(0.75);
        line_w(sx0, y0 + 2.9, sx1, y1 + 2.9, "#ff2bd6", 1.1);
        // Cyan upper bloom + razor-bright core strip
        opacity(0.32);
        line_w(sx0, y0, sx1, y1, "#38f2ff", 3.4);
        opacity(0.95);
        line_w(sx0, y0, sx1, y1, "#b8fbff", 1.15);
    }
    additive(false);
    opacity(1.0);
}

fn draw_repulsors() {
    // Glowing cyan hover-repulsor fields & crisp golden-yellow spring force beams
    for i in 4 {
        let rx = PROBE_X[i] * cos(craft.angle) - 4.5 * sin(craft.angle);
        let ry = PROBE_X[i] * sin(craft.angle) + 4.5 * cos(craft.angle);
        let px = SCREEN_X + rx;
        let py = craft.y + ry;
        let gy = py + craft.gap[i];
        let hit = clamp(craft.push[i] / 145.0, 0.0, 1.0);

        // Glowing cyan anti-gravity repulsor plasma cone
        if craft.gap[i] < REST + 8.0 {
            additive(true);
            opacity(0.22 + 0.34 * hit);
            tri(px - 1.6, py, px + 1.6, py, px - 3.6 - 2.6 * hit, gy, "#38f2ff");
            tri(px - 1.6, py, px + 1.6, py, px + 3.6 + 2.6 * hit, gy, "#38f2ff");
            // Radiant contact cushion glow on the cyber-highway
            opacity(0.6 + 0.4 * hit);
            radial_glow(px, gy, 4.5 + 4.8 * hit, "rgba(75,244,255,0.92)", "rgba(56,220,255,0.0)");
            ell(px, gy, 3.0 + 3.5 * hit, 1.0 + 1.2 * hit, "#c4fcff");
            additive(false);
            opacity(1.0);
        }

        // Crisp probe spring-force telemetry line (golden-yellow while pushing, cool violet when unloaded)
        opacity(if craft.push[i] > 0 { 0.92 } else { 0.45 });
        line_w(
            px, py, px, gy,
            if craft.push[i] > 0 { "#ffd447" } else { "#7682ba" },
            if craft.push[i] > 0 { 0.85 + 0.65 * hit } else { 0.7 },
            1.6, 1.3
        );
        opacity(1.0);
        // Tiny glowing emitter pod right under the hull
        ell(px, py, 1.3, 0.9, if craft.push[i] > 0 { "#8cf8ff" } else { "#4d5a8a" });
    }
}

fn draw_craft(time: f64) {
    save();
    translate(SCREEN_X, craft.y);
    rotate(craft.angle);

    // Blazing cyan plasma afterburner jet scaling with craft speed
    let thrust = clamp((craft.speed - 25.0) / 80.0, 0.3, 1.3);
    let flick = 1.0 + 0.22 * sin(time * 52.0);
    additive(true);
    radial_glow(-16.5, 1.8, 7.5 * thrust * flick, "rgba(85,240,255,0.88)", "rgba(35,140,255,0.0)");
    tri(-15.2, 0.0, -15.2, 3.6, -15.2 - 11.5 * thrust * flick, 1.8, "#45f2ff");
    tri(-15.2, 0.7, -15.2, 2.9, -15.2 - 6.8 * thrust * flick, 1.8, "#ffffff");
    additive(false);

    // Sleek WipEout anti-gravity racing craft sprite aligned flush with the 4 repulsor probes
    draw_frame("sprites/wipeout-craft.webp", 0, 0, 1, 1, -26.0, -5.6, 52.0, 10.6, false, 0.0);
    restore();
}

export "hover-suspension" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let stiff = number_control("stiffness", 22);
    let damp_on = toggle("damp");
    let damper = if damp_on { number_control("damper", 2.4) } else { 0.0 };
    let steps, reset = advance(time, dt, LOOP);
    if reset { start_over(); }
    for i in steps {
        step(tick(Input {}), stiff, damper);
    }

    draw_backdrop(time);
    draw_cyber_highway();
    draw_repulsors();
    draw_craft(time);

    // Sleek WipEout cyberpunk spring & damping telemetry HUD pill
    round_rect(98.5, 2.5, 58.5, 16.5, 3.0, "rgba(10,12,26,0.84)");
    rect(101.5, 2.5, 24.0, 1.0, "#45f2ff");
    label("STIFFNESS", 102.0, 4.9, "#5ad1ff", 3.8, 0);
    label_number(stiff, 0, 154.0, 4.7, "#f3f4ff", 4.1, 2);
    label("DAMPING", 102.0, 11.4, if damp_on { "#ffd447" } else { "#ff4fd8" }, 3.8, 0);
    if damp_on {
        label_number(damper, 1, 154.0, 11.2, "#f3f4ff", 4.1, 2);
    } else {
        label("OFF", 154.0, 11.3, "#ff4fd8", 4.0, 2);
    }
    signal_jump(clock.prev.jump);
}
