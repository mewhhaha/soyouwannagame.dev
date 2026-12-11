namespace impossible_geometry_lesson;
import stage;
import std;
import math;

let S = 7.0;             // screen pixels per world unit
let CX = 68.0;           // where world (0, 0, 0) lands on the stage
let CY = 50.0;
let SPEED = 2.4;         // walking speed, units per second
let LIFT = 3.0;          // walkway B is 3 units nearer, in x and z, and 3 higher than where A ends

// The view is a plain turn of the world about the vertical axis, then a fixed isometric
// projection. `turned` is how far the camera has left the one angle where A and B line up.
var turned = 0.0;
var turn_cos = 1.0;
var turn_sin = 0.0;

fn project(x: f64, y: f64, z: f64) -> f64, f64 {
    let u = x * turn_cos - z * turn_sin;
    let v = x * turn_sin + z * turn_cos;
    // Screen x is u - v, screen y is (u + v) / 2 - y. Moving by (1, 1, 1) changes neither.
    return CX + (u - v) * S, CY + ((u + v) * 0.5 - y) * S;
}

struct Block { x0: f64, y0: f64, z0: f64, x1: f64, y1: f64, z1: f64, far: bool }

// Walkway A is the sand-coloured one. Walkway B is the coral one: three units higher and
// three units nearer the camera along both ground axes, so it ends where A seems to end.
let BLOCKS = [
    Block { -6.0, -5.0, -1.3, -4.5, 0.0, 1.3, false },     // tower A
    Block { -4.5, -0.35, -0.5, 0.5, 0.0, 0.5, false },     // walkway A
    Block { 2.0, -2.0, -6.2, 4.0, 3.0, -4.0, true },       // tower B
    Block { 2.65, 2.65, -4.2, 3.35, 3.0, 3.5, true },      // walkway B
];

fn box_depth(b: Block) -> f64 {
    // Larger means nearer the camera: the sum of the turned ground axes and the height.
    let x = (b.x0 + b.x1) * 0.5;
    let z = (b.z0 + b.z1) * 0.5;
    let y = (b.y0 + b.y1) * 0.5;
    return (x * turn_cos - z * turn_sin) + (x * turn_sin + z * turn_cos) + y;
}

fn corner_quad(x0: f64, y0: f64, z0: f64, x1: f64, y1: f64, z1: f64, x2: f64, y2: f64, z2: f64,
               x3: f64, y3: f64, z3: f64, color: const u8[:]) {
    let ax, ay = project(x0, y0, z0);
    let bx, by = project(x1, y1, z1);
    let cx, cy = project(x2, y2, z2);
    let dx, dy = project(x3, y3, z3);
    quad(ax, ay, bx, by, cx, cy, dx, dy, color);
}

fn corner_line(x0: f64, y0: f64, z0: f64, x1: f64, y1: f64, z1: f64, color: const u8[:], w: f64 = 0.45) {
    let ax, ay = project(x0, y0, z0);
    let bx, by = project(x1, y1, z1);
    line_w(ax, ay, bx, by, color, w);
}

fn draw_box(x0: f64, y0: f64, z0: f64, x1: f64, y1: f64, z1: f64,
            top: const u8[:], lit: const u8[:], dark: const u8[:], rim: const u8[:]) {
    // Right face (x = x1), left face (z = z1), top (y = y1).
    corner_quad(x1, y0, z0, x1, y0, z1, x1, y1, z1, x1, y1, z0, dark);
    corner_quad(x0, y0, z1, x1, y0, z1, x1, y1, z1, x0, y1, z1, lit);
    corner_quad(x0, y1, z0, x1, y1, z0, x1, y1, z1, x0, y1, z1, top);
    // Crisp sunlit Monument Valley edge highlights.
    corner_line(x0, y1, z1, x1, y1, z1, rim, 0.4);
    corner_line(x1, y1, z0, x1, y1, z1, rim, 0.4);
    corner_line(x0, y1, z0, x0, y1, z1, rim, 0.3);
}

// Recessed Escher arched doorway / lancet window on a right (+x) face.
fn arch_on_x(x: f64, y0: f64, y1: f64, zc: f64, hw: f64, frame: const u8[:], deep: const u8[:], inner: const u8[:]) {
    let arch_base = y1 - hw * 1.15;
    // Outer stone recess shadow & dark interior opening.
    corner_quad(x, y0, zc - hw, x, y0, zc + hw, x, arch_base, zc + hw, x, arch_base, zc - hw, deep);
    // Pointed / rounded Gothic-Escher arch crown using 4 projected segments.
    let segs = 5;
    for s in segs {
        let a0 = PI * (s as f64) / (segs as f64);
        let a1 = PI * ((s + 1) as f64) / (segs as f64);
        let za = zc - hw * cos(a0);
        let ya = arch_base + hw * 1.15 * sin(a0);
        let zb = zc - hw * cos(a1);
        let yb = arch_base + hw * 1.15 * sin(a1);
        let p0x, p0y = project(x, arch_base, zc);
        let p1x, p1y = project(x, ya, za);
        let p2x, p2y = project(x, yb, zb);
        tri(p0x, p0y, p1x, p1y, p2x, p2y, deep);
    }
    // Inner glowing/depth jamb strip.
    corner_quad(x, y0, zc - hw * 0.65, x, y0, zc - hw * 0.25, x, arch_base, zc - hw * 0.25, x, arch_base, zc - hw * 0.65, inner);
    // Thin carved frame lip on the lit side.
    corner_line(x, y0, zc + hw, x, arch_base, zc + hw, frame, 0.4);
    corner_line(x, y0, zc - hw, x, y0, zc + hw, frame, 0.45);
}

// Recessed Escher arched doorway / lancet window on a left (+z) face.
fn arch_on_z(z: f64, y0: f64, y1: f64, xc: f64, hw: f64, frame: const u8[:], deep: const u8[:], inner: const u8[:]) {
    let arch_base = y1 - hw * 1.15;
    corner_quad(xc - hw, y0, z, xc + hw, y0, z, xc + hw, arch_base, z, xc - hw, arch_base, z, deep);
    let segs = 5;
    for s in segs {
        let a0 = PI * (s as f64) / (segs as f64);
        let a1 = PI * ((s + 1) as f64) / (segs as f64);
        let xa = xc - hw * cos(a0);
        let ya = arch_base + hw * 1.15 * sin(a0);
        let xb = xc - hw * cos(a1);
        let yb = arch_base + hw * 1.15 * sin(a1);
        let p0x, p0y = project(xc, arch_base, z);
        let p1x, p1y = project(xa, ya, z);
        let p2x, p2y = project(xb, yb, z);
        tri(p0x, p0y, p1x, p1y, p2x, p2y, deep);
    }
    corner_quad(xc + hw * 0.25, y0, z, xc + hw * 0.65, y0, z, xc + hw * 0.65, arch_base, z, xc + hw * 0.25, arch_base, z, inner);
    corner_line(xc - hw, y0, z, xc - hw, arch_base, z, frame, 0.4);
    corner_line(xc - hw, y0, z, xc + hw, y0, z, frame, 0.45);
}

fn draw_monument(b: Block, idx: i64) {
    let top = if b.far { "#ffb9a8" } else { "#f9ebd2" };
    let lit = if b.far { "#e37a72" } else { "#dfb884" };
    let dark = if b.far { "#a84a5b" } else { "#b08458" };
    let rim = if b.far { "#ffd9ce" } else { "#fff7e8" };
    let trim_lit = if b.far { "#f29d8f" } else { "#edd1a6" };
    let trim_dark = if b.far { "#8a364a" } else { "#8c643e" };

    // Base plinth entering the misty turquoise sea for the two towers.
    if idx == 0 {
        draw_box(b.x0 - 0.22, b.y0 - 0.8, b.z0 - 0.22, b.x1 + 0.22, b.y0 + 0.9, b.z1 + 0.22,
                 "#e6cfa8", "#c29b6c", "#8f6944", "#f5e3c6");
    } else if idx == 2 {
        draw_box(b.x0 - 0.22, b.y0 - 1.6, b.z0 - 0.22, b.x1 + 0.22, b.y0 + 0.7, b.z1 + 0.22,
                 "#e68d85", "#be5b60", "#843547", "#f8b4a8");
    }

    // Main architectural volume.
    draw_box(b.x0, b.y0, b.z0, b.x1, b.y1, b.z1, top, lit, dark, rim);

    if idx == 0 {
        // Tower A: ornate sandstone Monument Valley sanctuary.
        // Horizontal carved cornice bands & shadow reveals.
        corner_quad(b.x1, -0.52, b.z0, b.x1, -0.52, b.z1, b.x1, -0.22, b.z1, b.x1, -0.22, b.z0, trim_dark);
        corner_quad(b.x0, -0.52, b.z1, b.x1, -0.52, b.z1, b.x1, -0.22, b.z1, b.x0, -0.22, b.z1, trim_lit);
        corner_quad(b.x1, -2.5, b.z0, b.x1, -2.5, b.z1, b.x1, -2.28, b.z1, b.x1, -2.28, b.z0, trim_dark);
        corner_quad(b.x0, -2.5, b.z1, b.x1, -2.5, b.z1, b.x1, -2.28, b.z1, b.x0, -2.28, b.z1, trim_lit);
        // Twin carved Escher arches on the +x face and a tall portal arch on the +z face.
        arch_on_x(b.x1, -2.25, -0.78, -0.62, 0.32, "#e8cba0", "#223b4f", "#3a6578");
        arch_on_x(b.x1, -2.25, -0.78, 0.62, 0.32, "#e8cba0", "#223b4f", "#3a6578");
        arch_on_x(b.x1, -4.1, -2.75, 0.0, 0.42, "#d8b482", "#1c3345", "#2d5366");
        arch_on_z(b.z1, -2.25, -0.78, -5.25, 0.36, "#f7e5c6", "#29475c", "#47788c");
        // Parapet trim blocks framing the back edge of Tower A (behind Ida's start at x = -5.2).
        draw_box(-6.0, 0.0, -1.3, -5.65, 1.45, -0.65, top, lit, dark, rim);
        draw_box(-6.0, 0.0, 0.65, -5.65, 1.45, 1.3, top, lit, dark, rim);
        draw_box(-6.0, 1.45, -1.3, -5.65, 1.82, 1.3, top, lit, dark, rim);
        // Recessed doorway opening at the back arch of Tower A.
        arch_on_x(-5.65, 0.0, 1.35, 0.0, 0.48, "#f7e5c6", "#213a4d", "#396478");
        // Low corner finials on the outer corners of Tower A.
        draw_box(-4.82, 0.0, -1.3, -4.5, 0.38, -0.92, top, lit, dark, rim);
        draw_box(-4.82, 0.0, 0.92, -4.5, 0.38, 1.3, top, lit, dark, rim);
        // Carved courtyard diamond inlay on top of Tower A.
        let c0x, c0y = project(-5.25, 0.0, -0.55);
        let c1x, c1y = project(-4.72, 0.0, 0.0);
        let c2x, c2y = project(-5.25, 0.0, 0.55);
        let c3x, c3y = project(-5.60, 0.0, 0.0);
        quad(c0x, c0y, c1x, c1y, c2x, c2y, c3x, c3y, "#ead3ad");
    } else if idx == 1 {
        // Walkway A: sandstone flagstone steps & decorative underside shadow ribs.
        for s in 5 {
            let sx = -4.0 + (s as f64) * 0.95;
            corner_line(sx, 0.0, -0.5, sx, 0.0, 0.5, "#dfc496", 0.35);
            corner_quad(sx - 0.12, -0.58, 0.5, sx + 0.12, -0.58, 0.5, sx + 0.12, -0.35, 0.5, sx - 0.12, -0.35, 0.5, trim_dark);
        }
        // Subtle turquoise-gold geometric emblem near the illusion junction.
        let gx, gy = project(0.05, 0.0, 0.0);
        ell(gx, gy, 1.35, 0.68, "#72b8b6");
        ell(gx, gy, 0.65, 0.32, "#fff7e8");
    } else if idx == 2 {
        // Tower B: ornate coral-terracotta Escher tower with carved arches and summit shrine.
        corner_quad(b.x1, 2.42, b.z0, b.x1, 2.42, b.z1, b.x1, 2.72, b.z1, b.x1, 2.72, b.z0, trim_dark);
        corner_quad(b.x0, 2.42, b.z1, b.x1, 2.42, b.z1, b.x1, 2.72, b.z1, b.x0, 2.72, b.z1, trim_lit);
        corner_quad(b.x1, 0.35, b.z0, b.x1, 0.35, b.z1, b.x1, 0.58, b.z1, b.x1, 0.58, b.z0, trim_dark);
        corner_quad(b.x0, 0.35, b.z1, b.x1, 0.35, b.z1, b.x1, 0.58, b.z1, b.x0, 0.58, b.z1, trim_lit);
        // Tall recessed arches on the +x and +z faces.
        arch_on_x(b.x1, 0.62, 2.22, -5.1, 0.44, "#f5a59b", "#2a2042", "#4b3869");
        arch_on_z(b.z1, 0.62, 2.22, 3.0, 0.42, "#ffd0c4", "#32264d", "#554078");
        arch_on_x(b.x1, -1.2, 0.2, -5.1, 0.36, "#d97a78", "#231c38", "#3e2f59");
        // Ornate summit shrine pavilion at the far edge of Tower B (z: -6.2..-5.55, behind Ida's stop at -4.7).
        draw_box(2.15, 3.0, -6.2, 2.65, 4.7, -5.65, top, lit, dark, rim);
        draw_box(3.35, 3.0, -6.2, 3.85, 4.7, -5.65, top, lit, dark, rim);
        draw_box(2.05, 4.7, -6.25, 3.95, 5.12, -5.6, top, lit, dark, rim);
        // Stepped pyramid crown atop the shrine.
        draw_box(2.45, 5.12, -6.12, 3.55, 5.5, -5.72, "#ffe6d9", "#f2a599", "#c26270", rim);
        let sx0, sy0 = project(3.0, 6.25, -5.92);
        let sb0x, sb0y = project(2.65, 5.5, -5.72);
        let sb1x, sb1y = project(3.35, 5.5, -5.72);
        let sb2x, sb2y = project(3.35, 5.5, -6.12);
        tri(sx0, sy0, sb0x, sb0y, sb1x, sb1y, "#f7b2a4");
        tri(sx0, sy0, sb1x, sb1y, sb2x, sb2y, "#b85566");
        // Glowing golden diamond beacon floating inside the summit shrine arch.
        let bx, by = project(3.0, 3.95, -5.85);
        radial_glow(bx, by, 3.2, "#ffecc288", "#ffecc200");
        quad(bx, by - 1.5, bx + 0.9, by, bx, by + 1.5, bx - 0.9, by, "#fff6d8");
        // Small corner merlons on the front corners of Tower B.
        draw_box(2.0, 3.0, -4.35, 2.38, 3.36, -4.0, top, lit, dark, rim);
        draw_box(3.62, 3.0, -4.35, 4.0, 3.36, -4.0, top, lit, dark, rim);
    } else if idx == 3 {
        // Walkway B: coral flagstones, delicate stepped treads, and side corbels.
        for s in 7 {
            let sz = -3.4 + (s as f64) * 1.02;
            corner_line(2.65, 3.0, sz, 3.35, 3.0, sz, "#e88b82", 0.35);
            corner_quad(3.35, 2.42, sz - 0.12, 3.35, 2.42, sz + 0.12, 3.35, 2.65, sz + 0.12, 3.35, 2.65, sz - 0.12, trim_dark);
        }
        // Highlighted pale stone step marker at the walkway B join point.
        let jx, jy = project(3.0, 3.0, 3.05);
        ell(jx, jy, 1.35, 0.68, "#ffd9ce");
        ell(jx, jy, 0.62, 0.30, "#fff8f2");
    }
}

// Where the walker is `t` seconds into the loop: along A, a hop onto B, to the end, and back.
// The last number is 1 just after a hop and fades to 0, to mark where the walker landed.
fn walker(t: f64) -> f64, f64, f64, f64 {
    let len_a = 5.2 / SPEED;
    let len_b = 7.7 / SPEED;
    let forward = len_a + len_b;
    let pause = 0.6;
    let u = t % (2 * (forward + pause));
    var f = 0.0;
    var age = u - len_a;
    if u < forward {
        f = u;
    } else if u < forward + pause {
        f = forward;
    } else {
        f = max(0.0, forward - (u - forward - pause));
        age = u - (forward + pause + len_b);
    }
    var hop = 0.0;
    if age >= 0 && age < 0.5 { hop = 1.0 - age / 0.5; }
    if f < len_a {
        return -5.2 + SPEED * f, 0.0, 0.0, hop;
    }
    return 3.0, LIFT, LIFT - SPEED * (f - len_a), hop;
}

// Graceful Princess Ida: pure white cloak, slender silhouette legs, iconic tall conical hat,
// and expanding luminous turquoise-white step rings at the impossible seam.
fn princess_ida(x: f64, y: f64, lit: f64, time: f64) {
    let stride = sin(time * 9.5);
    let bob = abs(stride) * 0.42;

    // Expanding luminous Monument Valley step rings when crossing the optical junction.
    if lit > 0 {
        let u = 1.0 - lit;
        opacity(lit * 0.9);
        ring_w(x, y - 0.2, 2.2 + 7.5 * u, "#ffffff", 0.75);
        opacity(lit * 0.55);
        ring_w(x, y - 0.2, 1.0 + 11.5 * u, "#9cf5ea", 0.5);
        opacity(lit * 0.45);
        radial_glow(x, y - 2.2, 7.0 * (0.5 + 0.5 * u), "#fff8e8", "#fff8e800");
        opacity(1);
    }

    // Soft contact shadow on the stone.
    ell(x, y + 0.35, 2.3, 0.95, "#23364a66");

    // Slender dark silhouette legs stepping gently beneath the white cloak.
    let l_off = stride * 0.65;
    line_w(x - 0.55, y - 1.5 - bob, x - 0.65 + l_off, y + 0.1, "#1c1f35", 0.65);
    line_w(x + 0.55, y - 1.5 - bob, x + 0.65 - l_off, y + 0.1, "#1c1f35", 0.65);

    // Flowing pure-white triangular A-line cloak with subtle shadow fold.
    let cy = y - bob;
    quad(x - 2.35, cy - 1.15, x + 2.35, cy - 1.15, x + 1.0, cy - 5.5, x - 1.0, cy - 5.5, "#ffffff");
    // Shaded right-side cloak fold for sculptural 3D volume.
    tri(x + 0.15, cy - 5.45, x + 1.0, cy - 5.5, x + 2.35, cy - 1.15, "#dbe4f2");
    tri(x + 0.15, cy - 5.45, x + 2.35, cy - 1.15, x + 0.7, cy - 1.15, "#e6edf7");
    // Delicate slate-violet collar sash.
    quad(x - 1.1, cy - 5.3, x + 1.1, cy - 5.3, x + 0.85, cy - 5.85, x - 0.85, cy - 5.85, "#425078");

    // Small dark face / head shadow tucked under the iconic brim.
    ell(x, cy - 6.55, 1.05, 1.05, "#1a1f36");

    // Iconic tall conical white hat + sleek tilted brim.
    ell(x, cy - 7.1, 2.25, 0.65, "#dce5f2");
    tri(x - 1.95, cy - 7.15, x + 1.95, cy - 7.15, x + 0.08, cy - 11.4, "#ffffff");
    tri(x + 0.12, cy - 7.15, x + 1.95, cy - 7.15, x + 0.08, cy - 11.4, "#dde6f4");
    line_w(x - 1.9, cy - 7.15, x + 0.08, cy - 11.4, "#ffffff", 0.35);
}

// Monument Valley pastel sunrise sky, distant misty sanctuaries, and serene turquoise water.
fn draw_scenery(time: f64) {
    // Luminous sunrise sky gradient: #2e4b73 -> #6d9eb8 -> #f2c6b4.
    grad_rect(0, 0, 160, 26, "#2e4b73", "#507f9f");
    grad_rect(0, 25, 160, 24, "#507f9f", "#8cb6c4");
    grad_rect(0, 48, 160, 16, "#8cb6c4", "#f2c6b4");

    // Soft glowing sunrise halo behind the Escher architecture.
    radial_glow(44, 48, 42, "#ffe6ce88", "#ffe6ce00");
    radial_glow(112, 34, 34, "#ffdac244", "#ffdac200");

    // Subtle twinkling twilight stars high in the zenith.
    for i in 12 {
        let sx = ((i * 37 + 13) % 152) as f64 + 4.0;
        let sy = ((i * 19 + 5) % 24) as f64 + 3.0;
        let tw = 0.25 + 0.35 * (0.5 + 0.5 * sin(time * 1.6 + (i as f64) * 2.1));
        opacity(tw);
        ell(sx, sy, 0.42, 0.42, "#fff8eb");
    }
    opacity(1);

    // Distant serene misty pastel sanctuary spires on the horizon.
    opacity(0.28);
    rect(12, 42, 5.5, 21, "#5b7e99");
    tri(12, 42, 17.5, 42, 14.75, 36.5, "#6b8fa8");
    rect(18.5, 48, 3.2, 15, "#678aa3");
    rect(128, 39, 6.0, 24, "#63859e");
    tri(128, 39, 134, 39, 131, 33.5, "#7497ad");
    rect(135, 46, 4.2, 17, "#6c8ea6");
    opacity(1);

    // Soft drifting pastel clouds.
    let drift1 = (time * 0.9) % 190.0 - 20.0;
    let drift2 = (time * 0.55 + 95.0) % 190.0 - 20.0;
    opacity(0.32);
    ell(drift1, 21, 16, 2.8, "#ffe7d8");
    ell(drift1 + 9, 22.5, 11, 2.2, "#ffe7d8");
    ell(drift2, 34, 20, 2.6, "#ffdecb");
    ell(drift2 - 10, 35.5, 12, 2.0, "#ffdecb");
    opacity(1);

    // Serene misty turquoise sea below y = 62.
    grad_rect(0, 62, 160, 14, "#74b6b8", "#3e8599");
    grad_rect(0, 75, 160, 25, "#3e8599", "#1d4c63");

    // Soft luminous mist ribbon hugging the horizon.
    grad_rect(0, 56, 160, 8, "#f2c6b400", "#fae0ce88");
    grad_rect(0, 62, 160, 6, "#d9f0ea66", "#74b6b800");

    // Soft architectural water reflections beneath the towers.
    let r1x, r1y = project(-5.25, -5.0, 0.0);
    let r2x, r2y = project(3.0, -2.0, -5.1);
    opacity(0.22);
    grad_rect(r1x - 10, max(63.0, r1y - 1), 20, 22, "#e0b884", "#1d4c6300");
    grad_rect(r2x - 9, max(63.0, r2y - 1), 18, 22, "#e37a72", "#1d4c6300");
    opacity(1);

    // Gentle shimmering sunlit ripples gliding on the turquoise water.
    for i in 14 {
        let fi = i as f64;
        let ry = 65.0 + fi * 2.45;
        let rx = 18.0 + ((i * 47) % 124) as f64 + sin(time * 0.8 + fi * 1.3) * 3.5;
        let rw = 6.0 + (i % 4) as f64 * 3.2;
        opacity(0.22 * (1.0 - fi / 16.0));
        line_w(rx - rw, ry, rx + rw, ry, "#eafaf7", 0.45);
    }
    opacity(1);
}

// The real layout seen from above: where the two walkways are in the world, however the camera looks.
fn plan(wx: f64, wz: f64, eye: f64) {
    let ox = 117.0;
    let oy = 57.0;
    let k = 3.4;

    // Refined frosted glass card.
    opacity(0.76);
    round_rect(ox - 1.5, oy - 7.5, 41.5, 47.0, 3.0, "#152538");
    opacity(0.32);
    round_rect(ox - 1.5, oy - 7.5, 41.5, 8.0, 2.5, "#6fa8c4");
    opacity(1);
    box(ox - 1.5, oy - 7.5, 41.5, 47.0, "#dceff555");

    // Subtle schematic grid inside the frosted card.
    opacity(0.14);
    for g in 5 {
        let gx = ox + 3.0 + (g as f64) * 8.0;
        let gy = oy + 3.0 + (g as f64) * 8.0;
        line_w(gx, oy + 1.0, gx, oy + 37.5, "#bfe6f2", 0.35);
        line_w(ox + 1.0, gy, ox + 37.5, gy, "#bfe6f2", 0.35);
    }
    opacity(1);

    // Plan (x, z) -> stage.
    let a0 = ox + (-6.0 + 6.5) * k;
    let a1 = ox + (0.5 + 6.5) * k;
    let az0 = oy + (-0.5 + 6.5) * k;
    // Tower A footprint + walkway A.
    round_rect(ox + (-6.0 + 6.5) * k, oy + (-1.3 + 6.5) * k, 1.5 * k, 2.6 * k, 0.8, "#e6c594");
    round_rect(a0, az0, a1 - a0, 1.0 * k, 0.6, "#f9ebd2");

    // Tower B footprint + walkway B.
    let bx0 = ox + (2.65 + 6.5) * k;
    let bz0 = oy + (-4.2 + 6.5) * k;
    round_rect(ox + (2.0 + 6.5) * k, oy + (-6.2 + 6.5) * k, 2.0 * k, 2.2 * k, 0.8, "#e37a72");
    round_rect(bx0, bz0, 0.7 * k, 7.7 * k, 0.6, "#ffb9a8");

    // The optical link: only the walker's rule connects these two spots.
    line_w(ox + 7.0 * k, oy + 6.5 * k, ox + 9.5 * k, oy + 9.5 * k, "#9cf5ea", 0.65, 1.4, 1.4);

    // Ida's true top-down position.
    let ix = ox + (wx + 6.5) * k;
    let iz = oy + (wz + 6.5) * k;
    radial_glow(ix, iz, 3.2, "#ffffff99", "#ffffff00");
    ell(ix, iz, 1.55, 1.55, "#ffffff");

    // The camera eye: sits on the +x +z side and turns with the view.
    let ex = ox + 19.0 + 12.2 * cos(eye);
    let ez = oy + 19.5 + 12.2 * sin(eye);
    let dx = -cos(eye);
    let dz = -sin(eye);
    // Soft golden view cone.
    opacity(0.2);
    tri(ex, ez, ex + (dx * 8.5 - dz * 3.8), ez + (dz * 8.5 + dx * 3.8),
        ex + (dx * 8.5 + dz * 3.8), ez + (dz * 8.5 - dx * 3.8), "#ffe082");
    opacity(1);
    line_w(ex, ez, ex + 5.5 * dx, ez + 5.5 * dz, "#ffd447", 0.8);
    ell(ex, ez, 1.85, 1.85, "#ffd447");
    ell(ex, ez, 0.75, 0.75, "#fff8e0");

    label("Real layout", ox + 19.2, oy - 6.0, "#eef7fa", 3.8, 1.0);
}

export "impossible-geometry" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let turn_on = toggle("turn");
    let show_plan = toggle("plan");
    let goal = if turn_on { -0.4 } else { 0.0 };
    if time < 0.05 { turned = goal; }
    turned = turned + (goal - turned) * min(1.0, 7.0 * min(dt, 0.1));
    turn_cos = cos(turned);
    turn_sin = sin(turned);

    draw_scenery(time);

    // Draw far blocks first, so nearer blocks cover them.
    var order = [0, 1, 2, 3];
    for i in 4 {
        for j in 3 {
            if box_depth(BLOCKS[order[j]]) > box_depth(BLOCKS[order[j + 1]]) {
                let tmp = order[j];
                order[j] = order[j + 1];
                order[j + 1] = tmp;
            }
        }
    }
    for i in 4 { draw_monument(BLOCKS[order[i]], order[i]); }

    let wx, wy, wz, hop = walker(time);
    let sx, sy = project(wx, wy, wz);
    princess_ida(sx, sy, hop, time);

    if show_plan { plan(wx, wz, 0.7854 - turned); }

    // Frosted status pill in top-left.
    let aligned = abs(turned) < 0.08;
    opacity(0.68);
    round_rect(4.0, 4.0, 56.0, 9.5, 2.5, "#192d45");
    opacity(1);
    box(4.0, 4.0, 56.0, 9.5, if aligned { "#f9ebd277" } else { "#ffb9a877" });
    ell(8.6, 8.7, 1.45, 1.45, if aligned { "#9cf5ea" } else { "#ff9a8a" });
    if aligned {
        label("Looks connected", 12.2, 6.2, "#fdf2de", 4.6);
    } else {
        label("Not connected", 12.2, 6.2, "#ffc2b5", 4.6);
    }
}
