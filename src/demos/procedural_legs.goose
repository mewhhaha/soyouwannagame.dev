namespace procedural_legs_lesson;
import stage;
import kit;
import std;
import math;

// Rain World-inspired procedural IK locomotion:
// No walk cycle. Each foot stays planted on the wet industrial megastructure until its
// home spot drifts past `distance`, then lifts and steps ahead while two-bone IK bends
// every articulated chitinous leg in real time.

let LOOP = 20.0;
let SPEED = 36.0;
let MAXL = 12;
let BONE = 13.0;        // each of the two leg bones
let STEP_TIME = 0.17;   // seconds a foot spends in the air

struct World {
    x: f64 = 80, y: f64 = 50, vx: f64 = 0, vy: f64 = 0, heading: f64 = 0,
    fx: f64[12] = [0.0; 12],      // where each foot is planted
    fy: f64[12] = [0.0; 12],
    sx: f64[12] = [0.0; 12],      // where the step started
    sy: f64[12] = [0.0; 12],
    tx: f64[12] = [0.0; 12],      // where it will land
    ty: f64[12] = [0.0; 12],
    air: f64[12] = [-1.0; 12],    // how far through a step, 0 to 1, or -1 on the ground
    dots_x: f64[160] = [0.0; 160],
    dots_y: f64[160] = [0.0; 160],
    dots_t: f64[160] = [-99.0; 160],
    next_dot: i64 = 0,
}
var w = World {};
var aim_x = 0.0;
var aim_y = 0.0;
var aiming = false;
var pairs = 3;

// Where leg `i` lives on the body, and where its foot would like to be, both in the body's
// own frame (x ahead, y to the side). The first half of the legs are on the left.
fn side_of(i: i64) -> f64 { return if i < pairs { -1.0 } else { 1.0 }; }
fn slot_of(i: i64) -> f64 { return (i % pairs) - (pairs - 1) / 2.0; }

fn to_world(lx: f64, ly: f64) -> f64, f64 {
    let c = cos(w.heading);
    let s = sin(w.heading);
    return w.x + lx * c - ly * s, w.y + lx * s + ly * c;
}

fn hip_of(i: i64) -> f64, f64 {
    return to_world(slot_of(i) * 4.0, side_of(i) * 5.0);
}

fn home_of(i: i64) -> f64, f64 {
    return to_world(slot_of(i) * 9.0 + 2.0, side_of(i) * 19.0);
}

fn restart() {
    w = World {};
    for i in MAXL {
        let hx, hy = home_of(i);
        w.fx[i] = hx;
        w.fy[i] = hy;
    }
}

// Nobody playing: follow a figure of eight. Pointing at the picture steers toward the pointer instead.
fn replay() -> Input {
    var dx = 0.0;
    var dy = 0.0;
    if aiming && !playing() {
        dx = aim_x - w.x;
        dy = aim_y - w.y;
    } else {
        let t = sim_time();
        dx = 80 + 52 * sin(0.4 * t) - w.x;
        dy = 50 + 26 * sin(0.8 * t) - w.y;
    }
    let d = max(hypot(dx, dy), 0.001);
    let go = clamp((d - 4) / 8, 0.0, 1.0);
    return Input { x: dx / d * go, y: dy / d * go };
}

fn lay_dot(x: f64, y: f64) {
    w.dots_x[w.next_dot] = x;
    w.dots_y[w.next_dot] = y;
    w.dots_t[w.next_dot] = sim_time();
    w.next_dot = (w.next_dot + 1) % 160;
}

fn step(ctrl: Pad, reach: f64, stepping: bool) {
    // The body glides toward where the controls point, and turns to face the way it goes.
    w.vx = approach(w.vx, ctrl.x * SPEED, 160 * STEP);
    w.vy = approach(w.vy, ctrl.y * SPEED, 160 * STEP);
    w.x = clamp(w.x + w.vx * STEP, 26.0, 134.0);
    w.y = clamp(w.y + w.vy * STEP, 24.0, 76.0);
    let speed = hypot(w.vx, w.vy);
    if speed > 4 {
        let want = atan2(w.vy, w.vx);
        w.heading = w.heading + angle_delta(w.heading, want) * min(1.0, 5 * STEP);
    }

    for i in pairs * 2 {
        let hx, hy = home_of(i);
        if !stepping {
            // No stepping: the foot is simply glued to its home, so it drags along.
            w.fx[i] = hx;
            w.fy[i] = hy;
            w.air[i] = -1.0;
            continue;
        }
        if w.air[i] >= 0 {
            // In the air: slide from the start to the landing spot, and land.
            w.air[i] = w.air[i] + STEP / STEP_TIME;
            let u = min(w.air[i], 1.0);
            let e = u * u * (3 - 2 * u);
            w.fx[i] = w.sx[i] + (w.tx[i] - w.sx[i]) * e;
            w.fy[i] = w.sy[i] + (w.ty[i] - w.sy[i]) * e;
            if w.air[i] >= 1 {
                w.air[i] = -1.0;
                lay_dot(w.fx[i], w.fy[i]);
            }
        } else {
            // On the ground: step when the home spot has got `reach` away. Legs are in two
            // groups, and one group never steps while the other is in the air.
            let far = hypot(hx - w.fx[i], hy - w.fy[i]);
            let ax, ay = hip_of(i);
            let stretched = hypot(w.fx[i] - ax, w.fy[i] - ay) > BONE * 1.85;
            let mine = (i % pairs + (if side_of(i) > 0 { 1 } else { 0 })) % 2;
            var blocked = false;
            for j in pairs * 2 {
                let theirs = (j % pairs + (if side_of(j) > 0 { 1 } else { 0 })) % 2;
                if w.air[j] >= 0 && theirs != mine { blocked = true; }
            }
            if (far > reach && !blocked) || stretched {
                w.sx[i] = w.fx[i];
                w.sy[i] = w.fy[i];
                // Land a little ahead of home, in the direction of travel.
                w.tx[i] = hx + w.vx * 0.12;
                w.ty[i] = hy + w.vy * 0.12;
                w.air[i] = 0;
            }
        }
    }
}

fn angle_delta(from: f64, to: f64) -> f64 {
    var d = to - from;
    while d > PI { d = d - 2 * PI; }
    while d < -PI { d = d + 2 * PI; }
    return d;
}

// ---- Rain World megastructure & articulated chitinous creature drawing ----

// Two-bone IK: the knee sits where two circles meet, one around the hip and one around the foot,
// each as far as a bone is long. Of the two meeting points, take the one pointing away from the body.
fn knee_of(ax: f64, ay: f64, px: f64, py: f64) -> f64, f64 {
    let dx = px - ax;
    let dy = py - ay;
    let d = clamp(hypot(dx, dy), 0.001, BONE * 1.98);
    let half = d / 2;
    let h = sqrt(max(BONE * BONE - half * half, 0.0));
    let mx = ax + dx / max(hypot(dx, dy), 0.001) * half;
    let my = ay + dy / max(hypot(dx, dy), 0.001) * half;
    let ux = -dy / max(hypot(dx, dy), 0.001);
    let uy = dx / max(hypot(dx, dy), 0.001);
    let k1x = mx + ux * h;
    let k1y = my + uy * h;
    let k2x = mx - ux * h;
    let k2y = my - uy * h;
    if hypot(k1x - w.x, k1y - w.y) > hypot(k2x - w.x, k2y - w.y) { return k1x, k1y; }
    return k2x, k2y;
}

fn draw_rusty_pipe_h(x: f64, y: f64, len: f64, thick: f64) {
    // Cast drop shadow on concrete wall
    rect(x, y + thick * 0.65, len, thick * 0.8, "rgba(6, 10, 14, 0.45)");
    // Oxidized dark iron body
    rect(x, y - thick * 0.5, len, thick, "#442c24");
    // Warm rust mid-band & damp storm highlight along top edge
    rect(x, y - thick * 0.35, len, thick * 0.45, "#684132");
    rect(x, y - thick * 0.45, len, thick * 0.18, "rgba(150, 185, 198, 0.45)");
    // Bolted iron pipe collars every 28 units
    var px = x + 12.0;
    while px < x + len - 6.0 {
        rect(px - 1.2, y - thick * 0.68, 2.4, thick * 1.36, "#2c2220");
        rect(px - 0.8, y - thick * 0.62, 0.9, thick * 1.24, "#745040");
        px += 28.0;
    }
}

fn draw_rusty_pipe_v(x: f64, y: f64, len: f64, thick: f64) {
    rect(x + thick * 0.5, y, thick * 0.7, len, "rgba(6, 10, 14, 0.42)");
    rect(x - thick * 0.5, y, thick, len, "#3d2720");
    rect(x - thick * 0.3, y, thick * 0.42, len, "#5e3b2e");
    rect(x - thick * 0.44, y, thick * 0.18, len, "rgba(146, 180, 194, 0.40)");
    var py = y + 14.0;
    while py < y + len - 6.0 {
        rect(x - thick * 0.68, py - 1.1, thick * 1.36, 2.2, "#29201e");
        rect(x - thick * 0.62, py - 0.8, thick * 1.24, 0.8, "#6f4c3d");
        py += 26.0;
    }
}

fn draw_grating_panel(x: f64, y: f64, w_p: f64, h_p: f64) {
    // Dark perforated steel grating bay
    rect(x, y, w_p, h_p, "#151f26");
    box(x, y, w_p, h_p, "#3a4c58");
    // Fine steel grating mesh bars
    var gx = x + 4.0;
    while gx < x + w_p - 1.0 {
        line_w(gx, y + 1.0, gx, y + h_p - 1.0, "rgba(72, 94, 108, 0.34)", 0.5);
        gx += 4.5;
    }
    var gy = y + 4.0;
    while gy < y + h_p - 1.0 {
        line_w(x + 1.0, gy, x + w_p - 1.0, gy, "rgba(72, 94, 108, 0.30)", 0.5);
        gy += 4.5;
    }
    // Corner bolts
    ell(x + 2.0, y + 2.0, 0.7, 0.7, "#5e7482");
    ell(x + w_p - 2.0, y + 2.0, 0.7, 0.7, "#5e7482");
    ell(x + 2.0, y + h_p - 2.0, 0.7, 0.7, "#5e7482");
    ell(x + w_p - 2.0, y + h_p - 2.0, 0.7, 0.7, "#5e7482");
}

fn draw_ground(time: f64) {
    // 1. Overcast Rain World misty blue-grey brutalist backdrop
    grad_rect(0, 0, 160, 100, "#23323c", "#121b22", false);
    radial_glow(80, 16, 78, "rgba(130, 164, 180, 0.16)", "rgba(18, 28, 36, 0.0)");

    // 2. Massive weathered brutalist concrete megastructure slabs & recessed drain bays
    for c in 0..4 {
        let sx = c * 40.0;
        rect(sx + 1.0, 1.0, 38.0, 98.0, if c % 2 == 0 { "#213039" } else { "#1c2a33" });
        // Recessed drainage vents & dark concrete cavities
        rect(sx + 6.0, 7.0, 28.0, 14.0, "#121a21");
        for slat in 0..3 {
            line_w(sx + 8.0, 10.5 + slat * 3.5, sx + 32.0, 10.5 + slat * 3.5, "#25343f", 0.9);
        }
        // Subtle oxidized rust stains weeping down brutalist wall joints
        grad_rect(sx + 3.0, 21.0, 6.0, 24.0, "rgba(104, 58, 38, 0.32)", "rgba(104, 58, 38, 0.0)", false);
        grad_rect(sx + 29.0, 48.0, 5.0, 28.0, "rgba(96, 52, 34, 0.28)", "rgba(96, 52, 34, 0.0)", false);
        // Expansion seam shadow & wet highlight edge
        line_w(sx, 0, sx, 100, "#0e151b", 0.9);
        line_w(sx + 1.0, 0, sx + 1.0, 100, "rgba(140, 174, 190, 0.14)", 0.5);
    }

    // Subtle faded Rain World industrial glyph / circular karma mark etched on concrete
    ring_w(80, 50, 16.0, "rgba(150, 184, 196, 0.08)", 1.2);
    ring_w(80, 50, 11.5, "rgba(150, 184, 196, 0.06)", 0.7);
    line_w(80, 34, 80, 66, "rgba(150, 184, 196, 0.06)", 0.7);

    // 3. Industrial perforated steel catwalk grating platforms (across creature's playfield)
    draw_grating_panel(14, 24, 48, 24);
    draw_grating_panel(98, 24, 48, 24);
    draw_grating_panel(54, 52, 52, 26);
    draw_grating_panel(14, 58, 34, 22);
    draw_grating_panel(112, 58, 34, 22);

    // 4. Weathered rusty climbing pipes & drainage conduits
    draw_rusty_pipe_h(0, 22.0, 160.0, 3.0);
    draw_rusty_pipe_h(0, 50.0, 160.0, 2.4);
    draw_rusty_pipe_h(0, 81.0, 160.0, 3.4);
    draw_rusty_pipe_v(20.0, 0, 100.0, 2.6);
    draw_rusty_pipe_v(62.0, 22.0, 80.0, 2.2);
    draw_rusty_pipe_v(98.0, 0, 82.0, 2.2);
    draw_rusty_pipe_v(140.0, 0, 100.0, 2.8);

    // Swaying drooping electrical storm cables along upper ceiling
    let sway = sin(time * 2.4) * 1.4;
    line_w(20.0, 4.0, 50.0, 12.0 + sway, "rgba(12, 18, 24, 0.7)", 0.7);
    line_w(50.0, 12.0 + sway, 98.0, 6.0, "rgba(12, 18, 24, 0.7)", 0.7);

    // Distant misty diagonal storm rain streaks behind the creature
    opacity(0.16);
    for r in 0..24 {
        let rx = ((r * 37.3 + time * 26.0) % 185.0) - 10.0;
        let ry = ((r * 23.7 + time * 82.0) % 120.0) - 10.0;
        line_w(rx, ry, rx - 3.0, ry + 9.5, "#b8d4e2", 0.45);
    }
    opacity(1.0);
}

fn draw_foreground_rain(time: f64) {
    // Crisp Rain World storm rain streaks slanting diagonally across the megastructure
    for r in 0..28 {
        let rx = ((r * 41.7 - time * 36.0) % 180.0 + 180.0) % 180.0 - 10.0;
        let ry = ((r * 19.3 + time * 112.0) % 120.0) - 10.0;
        opacity(0.24 + 0.14 * ((r % 3) as f64) * 0.5);
        line_w(rx, ry, rx - 3.6, ry + 11.5, "#cce6f4", 0.5);
    }
    // Tiny damp splash ripples hitting the horizontal pipes
    for s in 0..5 {
        let ph = (time * 2.2 + s * 0.41) % 1.0;
        let sx = 18.0 + s * 31.0;
        let sy = if s % 2 == 0 { 22.0 } else { 81.0 };
        opacity(0.45 * (1.0 - ph));
        ell(sx, sy, 0.6 + ph * 2.4, 0.3 + ph * 0.9, "#c4e2f0");
    }
    opacity(1.0);
    // Atmospheric storm mist pooling at bottom edge
    grad_rect(0, 76, 160, 24, "rgba(18, 28, 36, 0.0)", "rgba(12, 19, 25, 0.48)", false);
}

fn taper_chitin(ax: f64, ay: f64, bx: f64, by: f64, wa: f64, wb: f64, dark: const u8[:], sheen: const u8[:]) {
    let dx = bx - ax;
    let dy = by - ay;
    let d = max(hypot(dx, dy), 0.0001);
    let nx = -dy / d;
    let ny = dx / d;
    // Outer dark chitin exoskeleton
    quad(
        ax + nx * wa, ay + ny * wa,
        bx + nx * wb, by + ny * wb,
        bx - nx * wb, by - ny * wb,
        ax - nx * wa, ay - ny * wa,
        dark
    );
    // Glossy wet-chitin dorsal highlight ridge
    quad(
        ax + nx * (wa * 0.45), ay + ny * (wa * 0.45),
        bx + nx * (wb * 0.40), by + ny * (wb * 0.40),
        bx - nx * (wb * 0.15), by - ny * (wb * 0.15),
        ax - nx * (wa * 0.15), ay - ny * (wa * 0.15),
        sheen
    );
    ell(ax, ay, wa * 0.95, wa * 0.95, dark);
    ell(bx, by, wb * 0.95, wb * 0.95, dark);
}

fn draw_creature(stepping: bool, markers: bool, time: f64) {
    // 1. Fading damp claw-print marks on the wet steel grating
    for k in 160 {
        let age = sim_time() - w.dots_t[k];
        if age >= 0 && age < 3.0 {
            let a = 1.0 - age / 3.0;
            opacity(0.42 * a);
            ring_w(w.dots_x[k], w.dots_y[k], 1.4 + (1.0 - a) * 0.8, "#88c8d4", 0.55);
            ell(w.dots_x[k], w.dots_y[k], 0.7, 0.7, "#b6e6ee");
        }
    }
    opacity(1.0);

    // 2. Articulated chitinous IK legs
    for i in pairs * 2 {
        let ax, ay = hip_of(i);
        let kx, ky = knee_of(ax, ay, w.fx[i], w.fy[i]);
        let up = if w.air[i] >= 0 { sin(PI * min(w.air[i], 1.0)) } else { 0.0 };

        // Ground shadow beneath elevated leg & claw
        if up > 0.01 {
            opacity(0.45);
            line_w(ax + 1.0, ay + 2.2, kx + 1.4, ky + 2.8, "#070b0f", 1.5);
            line_w(kx + 1.4, ky + 2.8, w.fx[i] + 1.2, w.fy[i] + 2.8, "#070b0f", 1.1);
            ell(w.fx[i] + 1.2, w.fy[i] + 2.8, 2.0, 1.4, "#070b0f");
            opacity(1.0);
        }

        // Lifted leg shifts slightly toward viewer for crisp depth pop
        let lift_y = -up * 1.4;
        let lx = w.fx[i];
        let ly = w.fy[i] + lift_y;
        let mkx = kx;
        let mky = ky + lift_y * 0.65;

        let dark_c = if up > 0.05 { "#171f2a" } else { "#0e131a" };
        let sheen_f = if up > 0.05 { "#4c7282" } else { "#304a58" };
        let sheen_t = if up > 0.05 { "#6292a4" } else { "#3e6070" };

        // Tapered chitin femur (hip -> knee) & needle-like tibia (knee -> grasping claw)
        taper_chitin(ax, ay, mkx, mky, 2.1, 1.35, dark_c, sheen_f);
        taper_chitin(mkx, mky, lx, ly, 1.35, 0.72, dark_c, sheen_t);

        // Articulated pale bio-joint socket pin at knee
        ell(mkx, mky, 0.95, 0.95, "#233440");
        ell(mkx - 0.2, mky - 0.2, 0.45, 0.45, if up > 0.05 { "#d2f4fa" } else { "#7aa8b8" });

        // Curved grasping claw tip
        let fdx = lx - mkx;
        let fdy = ly - mky;
        let fd = max(hypot(fdx, fdy), 0.001);
        let tip_x = lx + fdx / fd * 2.2;
        let tip_y = ly + fdy / fd * 2.2;
        line_w(lx, ly, tip_x, tip_y, if up > 0.05 { "#b2e2ec" } else { "#6b98a8" }, 0.95);
        ell(lx, ly, 1.1 + up * 0.5, 1.1 + up * 0.5, if up > 0.05 { "#e4fbff" } else { "#8bb8c6" });

        if markers {
            let hx, hy = home_of(i);
            opacity(0.6);
            line_w(w.fx[i], w.fy[i], hx, hy, "#ffd447", 0.5, 1.4, 1.4);
            opacity(1.0);
            ring_w(hx, hy, 1.8, "#ffd447", 0.75);
        }
    }

    // 3. Sleek Dark Chitinous Rain World Creature Body
    let pulse = sin(time * 4.2) * 0.25;
    save();
    translate(w.x, w.y);
    rotate(w.heading);

    // Body cast shadow on the wet metal grating
    ell(-1.0, 2.2, 14.5, 9.2, "rgba(4, 7, 11, 0.52)");

    // Trailing flexible tail cerci / sensory filaments waving behind abdomen
    let sway = sin(time * 6.5) * 1.6;
    line_w(-11.5, -1.8, -19.5, -4.5 + sway, "#141b24", 1.1);
    line_w(-11.5, 1.8, -19.5, 4.5 + sway, "#141b24", 1.1);
    line_w(-11.5, -1.8, -19.0, -4.2 + sway, "#426272", 0.45);
    line_w(-11.5, 1.8, -19.0, 4.2 + sway, "#426272", 0.45);

    // Rear segmented carapace abdomen
    ell(-7.2, 0.0, 7.6, 6.2 + pulse, "#0c1118");
    ell(-7.0, -0.3, 6.6, 5.2 + pulse, "#19232f");
    ell(-7.6, -1.3, 4.4, 2.6, "#324a59");
    // Chitin plate segment ridge seams
    arc_stroke(-5.5, 0.0, 5.6, -1.1, 1.1, "#090d12", 0.9);
    arc_stroke(-9.2, 0.0, 4.8, -1.0, 1.0, "#090d12", 0.8);

    // Broad armored central thorax carapace
    ell(0.5, 0.0, 9.2, 7.6 + pulse * 0.6, "#0b1017");
    ell(0.7, -0.3, 8.2, 6.6 + pulse * 0.6, "#1b2633");
    ell(-0.4, -1.8, 5.8, 3.0, "#3b5868");
    // Faint glowing dorsal bioluminescent spine pips (classic Rain World predator markings)
    let glow_a = 0.65 + 0.35 * sin(time * 3.8);
    opacity(glow_a);
    ell(-5.5, 0.0, 1.1, 0.65, "#f0b454");
    ell(-1.0, 0.0, 1.4, 0.80, "#f5c462");
    ell(3.2, 0.0, 1.2, 0.70, "#f0b454");
    opacity(1.0);

    // Sleek triangular predatory head & curved mandibles
    quad(6.5, -5.2, 13.8, -2.5, 13.8, 2.5, 6.5, 5.2, "#0b1017");
    quad(7.0, -4.2, 12.8, -2.0, 12.8, 2.0, 7.0, 4.2, "#1c2836");
    // Curved pincers & delicate sweeping antennae
    line_w(12.2, -2.1, 16.2, -1.0, "#507484", 1.0);
    line_w(12.2, 2.1, 16.2, 1.0, "#507484", 1.0);
    line_w(11.6, -2.8, 17.8, -6.2 + sway * 0.6, "rgba(130, 174, 190, 0.55)", 0.5);
    line_w(11.6, 2.8, 17.8, 6.2 + sway * 0.6, "rgba(130, 174, 190, 0.55)", 0.5);

    // Piercing glowing Rain World creature eyes!
    radial_glow(10.6, -2.6, 4.2, "rgba(255, 224, 118, 0.58)", "rgba(255, 180, 60, 0.0)");
    radial_glow(10.6, 2.6, 4.2, "rgba(255, 224, 118, 0.58)", "rgba(255, 180, 60, 0.0)");
    ell(10.6, -2.6, 1.5, 1.2, "#ffcf54");
    ell(10.6, 2.6, 1.5, 1.2, "#ffcf54");
    ell(11.0, -2.6, 0.85, 0.70, "#fffbe0");
    ell(11.0, 2.6, 0.85, 0.70, "#fffbe0");

    restore();
}

export "procedural-legs" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let stepping = toggle("stepping");
    let reach = number_control("distance", 7);
    let markers = toggle("homes");
    pairs = clamp(number_control("legs", 3), 2.0, 6.0) as i64;
    aiming = hover;
    aim_x = px;
    aim_y = py;
    let steps, reset = advance(time, dt, LOOP);
    if reset { restart(); }
    for i in steps {
        step(tick(replay()), reach, stepping);
    }
    draw_ground(time);
    draw_creature(stepping, markers, time);
    draw_foreground_rain(time);
}
