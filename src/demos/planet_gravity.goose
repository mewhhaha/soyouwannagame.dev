namespace planet_gravity_lesson;
import stage;
import kit;
import std;
import math;

// Super Mario Galaxy spherical planetoid gravity:
// There is no global "down". Every frame the explorer finds the planetoid whose surface is
// nearest and falls toward its centre. Walking travels around the sphere, jumping launches
// along local "up", and the camera glides to keep "up" pointing to the top of the screen.

let LOOP = 10.0;
let WALK = 46.0;
let JUMP = 118.0;
let ZOOM = 1.0;

// Four miniature planetoids in a ring: x, y, radius.
let PX = [50.0, 112.0, 155.0, 98.0];
let PY = [70.0, 36.0, 88.0, 118.0];
let PR = [24.0, 15.0, 18.0, 14.0];

struct Hero {
    x: f64 = 50, y: f64 = 46, vx: f64 = 0, vy: f64 = 0,
    planet: i64 = 0, ground: bool = true, speed: f64 = 0, face: f64 = 1,
}
struct World { hero: Hero = Hero {}, cam_x: f64 = 50, cam_y: f64 = 40, cam_turn: f64 = 0 }
var w = World {};

var star_x: f64[140] = [0.0; 140];
var star_y: f64[140] = [0.0; 140];

fn hash(i: i64, k: i64) -> f64 {
    return ((i * 7919 + k * 104729 + i * k * 31) % 997) / 997.0;
}

// The planet whose surface is nearest to a point.
fn nearest(x: f64, y: f64) -> i64 {
    var best = 0;
    var best_d = 1000000.0;
    for i in 4 {
        let d = hypot(x - PX[i], y - PY[i]) - PR[i];
        if d < best_d { best_d = d; best = i; }
    }
    return best;
}

// Which way is up for the character: away from the centre of its planet.
fn up_of(h: Hero) -> f64[2] {
    let dx = h.x - PX[h.planet];
    let dy = h.y - PY[h.planet];
    let d = max(hypot(dx, dy), 0.001);
    return [dx / d, dy / d];
}

fn camera_angle(h: Hero) -> f64 {
    let u = up_of(h);
    return atan2(u[0], -u[1]);
}

fn step(ctrl: Pad, gravity: f64, follow: bool) {
    var h .= w.hero;
    if h.ground {
        // On the ground: walk round the planet, and jump along "up".
        let r = PR[h.planet];
        h.speed = approach(h.speed, ctrl.x * WALK, 600 * STEP);
        if ctrl.x != 0 { h.face = if ctrl.x > 0 { 1.0 } else { -1.0 }; }
        let a = atan2(h.y - PY[h.planet], h.x - PX[h.planet]) + h.speed * STEP / r;
        h.x = PX[h.planet] + cos(a) * r;
        h.y = PY[h.planet] + sin(a) * r;
        if ctrl.jump_pressed {
            h.vx = cos(a) * JUMP - sin(a) * h.speed * 0.6;
            h.vy = sin(a) * JUMP + cos(a) * h.speed * 0.6;
            h.ground = false;
        }
    } else {
        // In the air: pulled toward whichever planet is nearest right now.
        h.planet = nearest(h.x, h.y);
        let dx = h.x - PX[h.planet];
        let dy = h.y - PY[h.planet];
        let d = max(hypot(dx, dy), 0.001);
        let ux = dx / d;
        let uy = dy / d;
        h.vx += (-ux * gravity - uy * ctrl.x * 40) * STEP;
        h.vy += (-uy * gravity + ux * ctrl.x * 40) * STEP;
        h.x += h.vx * STEP;
        h.y += h.vy * STEP;
        if ctrl.x != 0 { h.face = if ctrl.x > 0 { 1.0 } else { -1.0 }; }
        let nd = hypot(h.x - PX[h.planet], h.y - PY[h.planet]);
        if nd <= PR[h.planet] && h.vx * ux + h.vy * uy < 0 {
            // Landed: stand on the surface and keep the sideways speed.
            let nx = (h.x - PX[h.planet]) / nd;
            let ny = (h.y - PY[h.planet]) / nd;
            h.speed = clamp(-h.vx * ny + h.vy * nx, -WALK, WALK);
            h.x = PX[h.planet] + nx * PR[h.planet];
            h.y = PY[h.planet] + ny * PR[h.planet];
            h.vx = 0;
            h.vy = 0;
            h.ground = true;
        }
    }
    if hypot(h.x - PX[h.planet], h.y - PY[h.planet]) > 140 {
        w.hero = Hero {};
    }

    // The camera follows, a little late, and turns so that up is up.
    let u = up_of(h);
    w.cam_x += (h.x + u[0] * 8 - w.cam_x) * min(1.0, 5 * STEP);
    w.cam_y += (h.y + u[1] * 8 - w.cam_y) * min(1.0, 5 * STEP);
    let want = if follow { camera_angle(h) } else { 0.0 };
    w.cam_turn += wrap_angle(want - w.cam_turn) * min(1.0, 6 * STEP);
}

// Nobody playing: go round the ring. Walk to the point on this planet that faces the next one,
// then jump straight up.
fn replay() -> Input {
    let h = w.hero;
    if !h.ground { return Input {}; }
    let next = (h.planet + 1) % 4;
    let facing = atan2(PY[next] - PY[h.planet], PX[next] - PX[h.planet]);
    let here = atan2(h.y - PY[h.planet], h.x - PX[h.planet]);
    let off = wrap_angle(facing - here);
    if abs(off) < 0.07 { return Input { jump: true }; }
    return Input { x: if off > 0 { 1.0 } else { -1.0 } };
}

// ---- Super Mario Galaxy cosmic visuals ----

fn draw_star_bit(x: f64, y: f64, sz: f64, col: const u8[:], hi: const u8[:], rot: f64) {
    save();
    translate(x, y);
    rotate(rot);
    // Spiky crystalline Star Bit candy silhouette
    quad(0.0, -sz, sz * 0.42, 0.0, 0.0, sz, -sz * 0.42, 0.0, col);
    quad(-sz, 0.0, 0.0, sz * 0.42, sz, 0.0, 0.0, -sz * 0.42, col);
    quad(-sz * 0.65, -sz * 0.65, sz * 0.25, -sz * 0.25, sz * 0.65, sz * 0.65, -sz * 0.25, sz * 0.25, col);
    ell(-sz * 0.15, -sz * 0.18, sz * 0.34, sz * 0.34, hi);
    restore();
}

fn draw_cosmos_backdrop(time: f64) {
    // Deep velvet space gradient
    grad_rect(0, 0, 160, 100, "#05071b", "#111036", false);
    // Luminous cosmic nebula wisps drifting softly in screen space
    let drift = sin(time * 0.35) * 8.0;
    radial_glow(32 + drift, 26, 62, "rgba(116, 56, 214, 0.26)", "rgba(24, 14, 72, 0.0)");
    radial_glow(128 - drift, 74, 68, "rgba(38, 132, 232, 0.22)", "rgba(14, 20, 68, 0.0)");
    radial_glow(88 + drift * 0.5, 42, 48, "rgba(232, 74, 174, 0.16)", "rgba(28, 10, 56, 0.0)");
    radial_glow(64, 78, 42, "rgba(255, 206, 102, 0.09)", "rgba(14, 14, 40, 0.0)");
}

fn draw_planet(i: i64, active: bool, time: f64) {
    let x = PX[i];
    let y = PY[i];
    let r = PR[i];

    // 1. Soft orbital gravity field rings (pulses brighter on active planetoid!)
    let ring_col = if active { "rgba(130, 238, 255, 0.42)" } else { "rgba(165, 195, 255, 0.14)" };
    let pulse = if active { 1.2 * sin(time * 4.5) } else { 0.0 };
    ring_w(x, y, r + 9.0 + pulse, ring_col, if active { 0.8 } else { 0.55 }, 2.6, 2.8);
    ring_w(x, y, r + 16.0 - pulse * 0.5, if active { "rgba(255, 224, 120, 0.22)" } else { "rgba(140, 170, 240, 0.07)" }, 0.5, 1.8, 3.6);

    // 2. Luminous atmospheric sky rim halo
    let halo_in = if i == 0 {
        "rgba(96, 226, 255, 0.34)"
    } else if i == 1 {
        "rgba(168, 236, 255, 0.38)"
    } else if i == 2 {
        "rgba(255, 178, 92, 0.32)"
    } else {
        "rgba(202, 134, 255, 0.34)"
    };
    radial_glow(x, y, r + 10.5, halo_in, "rgba(18, 22, 68, 0.0)");

    // 3. Richly 3D-shaded spherical miniature planetoid core & crust
    let crust_hi = if i == 0 { "#52e488" } else if i == 1 { "#dff6ff" } else if i == 2 { "#f5b05c" } else { "#c692f8" };
    let crust_mid = if i == 0 { "#2bb86a" } else if i == 1 { "#9fd8f8" } else if i == 2 { "#d8803c" } else { "#965ed8" };
    let soil = if i == 0 { "#8a563c" } else if i == 1 { "#4e8ee0" } else if i == 2 { "#a6542e" } else { "#5e3c9e" };
    let core_dark = if i == 0 { "#4b2c22" } else if i == 1 { "#2a4e96" } else if i == 2 { "#6c311c" } else { "#362066" };

    // Outer vivid rim crust
    ell(x, y, r, r, crust_mid);
    // Scalloped sunlit grass / snow / dune lip around planetoid
    let tufts = 14 + i * 2;
    for k in tufts {
        let a = k * 6.283185 / (tufts as f64) + i * 0.4;
        let tx = x + cos(a) * (r - 1.2);
        let ty = y + sin(a) * (r - 1.2);
        ell(tx, ty, 2.2, 2.2, crust_hi);
    }

    // Inner soil / rock layers
    ell(x, y, r - 2.6, r - 2.6, soil);
    ell(x + r * 0.14, y + r * 0.14, r * 0.72, r * 0.72, core_dark);

    // 3D spherical lighting: bright sunlit upper-left sheen + shaded lower-right crescent
    radial_glow(x - r * 0.34, y - r * 0.34, r * 1.05, "rgba(255, 252, 232, 0.34)", "rgba(255, 252, 232, 0.0)");
    radial_glow(x + r * 0.38, y + r * 0.38, r * 0.95, "rgba(8, 10, 34, 0.42)", "rgba(8, 10, 34, 0.0)");

    // Rocky surface craters with 3D inner shadows & bright rims
    for c in 4 {
        let ca = hash(i + 3, c) * 6.283;
        let cd = (0.28 + 0.38 * hash(c, i + 7)) * (r - 4.0);
        let cx = x + cos(ca) * cd;
        let cy = y + sin(ca) * cd;
        let cr = 1.6 + hash(i, c + 9) * 2.2;
        ell(cx + 0.35, cy + 0.35, cr, cr * 0.85, "rgba(255, 255, 255, 0.18)");
        ell(cx, cy, cr, cr * 0.85, "rgba(18, 14, 32, 0.34)");
        ell(cx + 0.3, cy + 0.3, cr * 0.68, cr * 0.56, "rgba(255, 240, 210, 0.10)");
    }

    // Crisp atmospheric Fresnel rim highlight arc on sunlit side
    arc_stroke(x, y, r - 0.6, 2.8, 5.2, "rgba(255, 255, 255, 0.48)", 1.0);

    // 4. Miniature Mario Galaxy surface landmarks pointing radially outward
    let count = 7 + i;
    for k in count {
        let a = hash(i, k) * 6.283 + k * 0.9;
        save();
        translate(x + cos(a) * r, y + sin(a) * r);
        rotate(a + PI / 2);
        if i == 0 {
            if k == 0 {
                // Cute miniature red-roofed Galaxy house/observatory!
                round_rect(-2.8, -4.4, 5.6, 4.5, 0.6, "#f4ebd4");
                tri(-3.8, -4.0, 0.0, -7.8, 3.8, -4.0, "#de3a48");
                rect(-0.8, -2.5, 1.6, 2.5, "#6b4028");
                ell(0.0, -5.0, 0.7, 0.7, "#ffe47a");
            } else {
                // Layered sunlit Galaxy pine trees & shrubs
                let th = 6.2 + hash(k, i) * 3.0;
                rect(-0.6, -3.2, 1.2, 3.3, "#6b422a");
                tri(-3.0, -2.6, 0.0, -th, 3.0, -2.6, "#1f7d4c");
                tri(-2.2, -4.2, 0.0, -th - 1.2, 2.2, -4.2, "#39b56a");
                tri(-1.4, -5.6, 0.0, -th - 1.5, 0.4, -5.6, "#7ef09c");
            }
        } else if i == 1 {
            // Faceted glowing glacier ice crystal spires
            let hgt = 4.2 + hash(k, i) * 4.2;
            quad(-1.6, 0, 1.6, 0, 0.4, -hgt, -0.4, -hgt, "#7cd2ff");
            quad(-1.4, 0, 0.1, 0, 0.0, -hgt, -0.4, -hgt, "#f2fbff");
            ell(0.0, -hgt * 0.7, 0.8, 0.8, "rgba(255, 255, 255, 0.7)");
        } else if i == 2 {
            // Sunlit terracotta sandstone pillars & rounded boulders
            let bh = 2.2 + hash(k, i) * 1.8;
            ell(0, -bh * 0.6, 2.5 + hash(k, i), bh, "#8c4224");
            ell(-0.6, -bh * 0.9, 1.5, bh * 0.65, "#d8804a");
        } else {
            // Luminous Galaxy Starshroom toadstools!
            rect(-0.65, -3.0, 1.3, 3.1, "#efe6ff");
            ell(0, -3.4, 2.8, 1.8, "#ff4f88");
            ell(-1.0, -3.8, 0.8, 0.55, "#fff4c2");
            ell(1.1, -3.4, 0.65, 0.5, "#fff4c2");
        }
        restore();
    }

    // Orbiting golden Star Bits hovering around the planetoid!
    for b in 2 {
        let oa = time * (0.65 + i * 0.12) + b * 3.14159 + i * 1.3;
        let ox = x + cos(oa) * (r + 8.0 + b * 4.0);
        let oy = y + sin(oa) * (r + 8.0 + b * 4.0);
        let bit_c = if (i + b) % 3 == 0 { "#ffd94a" } else if (i + b) % 3 == 1 { "#62e2ff" } else { "#ff70b8" };
        draw_star_bit(ox, oy, 1.65, bit_c, "#ffffff", time * 2.5 + b);
    }
}

// Expressive cap-wearing space explorer + glowing golden Luma star spirit!
fn draw_hero(h: Hero, time: f64) {
    let u = up_of(h);
    let turn = atan2(u[0], -u[1]);
    save();
    translate(h.x, h.y);
    rotate(turn);
    scale(1.42, 1.42);

    let moving = h.ground && abs(h.speed) > 4;
    let stride = if moving { sin(time * 20.0) } else { 0.0 };
    let air = !h.ground;
    let stretch = if air { 1.12 } else { 1.0 };

    // Floating golden Luma star companion orbiting behind shoulder
    let lx = -h.face * 6.4;
    let ly = -8.6 + sin(time * 5.2) * 1.3;
    radial_glow(lx, ly, 4.6, "rgba(255, 236, 128, 0.55)", "rgba(255, 210, 80, 0.0)");
    ell(lx, ly, 1.8, 1.7, "#ffe678");
    tri(lx - 1.2, ly - 1.0, lx, ly - 3.0, lx + 1.2, ly - 1.0, "#ffe678");
    ell(lx - 0.5, ly - 0.1, 0.3, 0.55, "#1a1828");
    ell(lx + 0.5, ly - 0.1, 0.3, 0.55, "#1a1828");

    // Surface contact shadow
    if h.ground {
        ell(0, 0.2, 3.6, 1.0, "rgba(4, 6, 18, 0.45)");
    }

    // Boots & blue denim overalls legs
    let leg_l = if air { -1.6 } else { -1.4 + stride * 1.5 };
    let leg_r = if air { 1.4 } else { 1.4 - stride * 1.5 };
    ell(leg_l, -1.1 - (if air { 0.6 } else { max(0.0, stride) * 0.8 }), 1.5, 1.1, "#5c341d");
    ell(leg_r, -1.1 - (if air { 0.0 } else { max(0.0, -stride) * 0.8 }), 1.5, 1.1, "#5c341d");
    rect(leg_l - 0.9, -3.6, 1.8, 2.3, "#2658c8");
    rect(leg_r - 0.9, -3.6, 1.8, 2.3, "#2658c8");

    // Trailing golden starlight scarf
    let sc_wave = sin(time * 14.0) * 0.7;
    quad(-h.face * 2.0, -6.5, -h.face * 5.8, -5.8 + sc_wave, -h.face * 5.6, -4.6 + sc_wave, -h.face * 2.0, -5.3, "#ffd447");

    // Crimson tunic & blue overalls torso with shiny gold buttons
    ell(0.0, -5.2, 2.9, 2.8 * stretch, "#de2b38");
    round_rect(-2.1, -6.1, 4.2, 3.1, 1.0, "#2658c8");
    ell(-0.9, -5.2, 0.55, 0.55, "#ffd84d");
    ell(0.9, -5.2, 0.55, 0.55, "#ffd84d");

    // Arms: heroic fist-pump straight up when leaping between planets!
    if air {
        line_w(h.face * 2.0, -6.0, h.face * 3.8, -10.8, "#de2b38", 1.7);
        ell(h.face * 3.9, -11.3, 1.25, 1.25, "#ffffff");
        line_w(-h.face * 2.0, -5.8, -h.face * 3.6, -3.8, "#de2b38", 1.6);
        ell(-h.face * 3.8, -3.6, 1.1, 1.1, "#ffffff");
    } else {
        line_w(h.face * 2.0, -5.6, h.face * (2.6 + stride * 1.2), -3.8, "#de2b38", 1.5);
        ell(h.face * (2.7 + stride * 1.2), -3.6, 1.05, 1.05, "#ffffff");
    }

    // Expressive head, eyes, mustache & iconic red cap with white emblem!
    let hy = -8.7 - (stretch - 1.0) * 3.5;
    ell(0.2 * h.face, hy, 2.7, 2.5, "#ffd7b0");
    // Eyes
    ell(h.face * 1.35, hy - 0.3, 0.5, 0.85, "#141628");
    ell(h.face * 0.25, hy - 0.3, 0.5, 0.85, "#141628");
    // Iconic rounded nose & dark mustache
    ell(h.face * 2.1, hy + 0.35, 0.85, 0.65, "#f5be92");
    ell(h.face * 1.4, hy + 1.05, 1.4, 0.55, "#3a2216");
    // Curved crimson explorer cap + visor + crisp white emblem circle
    ell(-0.2 * h.face, hy - 1.6, 3.0, 1.7, "#de2b38");
    quad(h.face * 0.6, hy - 1.5, h.face * 3.8, hy - 1.0, h.face * 3.4, hy - 0.3, h.face * 0.4, hy - 0.7, "#b41d29");
    ell(h.face * 1.1, hy - 1.9, 0.9, 0.85, "#ffffff");

    restore();
}

export "planet-gravity" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let gravity = number_control("gravity", 170);
    let follow = toggle("follow");
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World {};
        w.cam_turn = if follow { camera_angle(w.hero) } else { 0.0 };
        for i in 140 {
            star_x[i] = -110 + hash(i, 3) * 440;
            star_y[i] = -90 + hash(i, 7) * 340;
        }
    }
    for i in steps {
        step(tick(replay()), gravity, follow);
    }

    // 1. Deep-cosmos luminous starry nebula backdrop
    draw_cosmos_backdrop(time);

    // 2. Camera transform: center explorer and rotate world so local "up" stays upright
    save();
    translate(80, 54);
    rotate(-w.cam_turn);
    scale(ZOOM, ZOOM);
    translate(-w.cam_x, -w.cam_y);

    // Multi-depth shimmering starlight & distant nebula glints in world space
    for i in 140 {
        let tw = 0.55 + 0.45 * sin(time * (2.2 + hash(i, 5) * 3.0) + i * 1.7);
        let size = (0.35 + hash(i, 11) * 0.55) * (0.8 + 0.35 * tw);
        let scol = if i % 7 == 0 {
            "#ffe082"
        } else if i % 5 == 0 {
            "#96e6ff"
        } else if i % 11 == 0 {
            "#ffb4e6"
        } else {
            "#dbe4ff"
        };
        opacity(0.45 + 0.55 * tw);
        ell(star_x[i], star_y[i], size, size, scol);
        // 4-point starlight diamond sparkle on the brightest stars
        if i % 13 == 0 {
            let sp = size * 3.0;
            line_w(star_x[i] - sp, star_y[i], star_x[i] + sp, star_y[i], scol, 0.35);
            line_w(star_x[i], star_y[i] - sp, star_x[i], star_y[i] + sp, scol, 0.35);
        }
    }
    opacity(1.0);

    // 3. Four richly 3D-shaded spherical miniature planetoids
    for i in 4 {
        draw_planet(i, i == w.hero.planet, time);
    }

    // 4. Glowing golden gravity pull arrow while leaping through space!
    let h = w.hero;
    let u = up_of(h);
    if !h.ground {
        let tx = h.x - u[0] * 12.5;
        let ty = h.y - u[1] * 12.5;
        radial_glow(h.x, h.y, 11.0, "rgba(255, 226, 112, 0.25)", "rgba(255, 210, 70, 0.0)");
        opacity(0.92);
        line_w(h.x - u[0] * 3.2, h.y - u[1] * 3.2, tx, ty, "#ffd84d", 1.1);
        tri(tx - u[0] * 1.6, ty - u[1] * 1.6,
            tx + u[0] * 2.2 - u[1] * 2.1, ty + u[1] * 2.2 + u[0] * 2.1,
            tx + u[0] * 2.2 + u[1] * 2.1, ty + u[1] * 2.2 - u[0] * 2.1,
            "#fff29c");
        opacity(1.0);
    }

    draw_hero(h, time);
    restore();
}
