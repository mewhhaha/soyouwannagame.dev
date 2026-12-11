namespace forced_perspective_lesson;
import stage;
import std;
import math;

// Left: the room from the side. Right: what the eye sees. Distances are in world units
// along the way the eye looks, so "depth" is how far in front of the eye something is.
let EYE = 2.0;           // eye height above the floor
let C = 0.18;            // how big the box looks on screen: its size divided by its depth
let HELD = 3.6;          // depth the box is held at, close in front of the eye
let K = 4.4;             // side view: pixels per unit
let DX = 6.0;            // side view: where the eye is
let FLOOR_Y = 66.0;      // side view: the floor line
let F = 100.0;           // first person: focal length in pixels
let CX = 120.0;          // first person: screen centre
let HORIZON = 30.0;

// Superliminal architectural chess-block / ivory-terracotta monument palette.
let BLOCK_FACE = "#f0e3c8";
let BLOCK_SHADE = "#d4be98";
let BLOCK_TOP = "#fff9eb";
let BLOCK_TRIM = "#e06055";
let BLOCK_DARK = "#6b4736";

fn lerp(a: f64, b: f64, t: f64) -> f64 { return a + (b - a) * t; }

// The pointer, the slider or the sweep chooses where the aim lands. u runs from 0 (at the feet) to 1 (far off).
fn aim_amount(time: f64, py: f64, hover: bool) -> f64 {
    if hover { return clamp(1.0 - (py - 24.0) / 58.0, 0.0, 1.0); }
    if toggle("sweep") { return 0.5 - 0.5 * cos(time * 0.6); }
    return number_control("far", 0.7);
}

// Side view of a square block of side `size` whose floor contact is at depth `depth`.
fn side_box(depth: f64, bottom: f64, size: f64, fill: const u8[:], accent: const u8[:], dashed: bool) {
    let x = DX + (depth - size / 2) * K;
    let y = FLOOR_Y - (bottom + size) * K;
    let px = size * K;
    if dashed {
        dash_box(x, y, px, px, fill, 1.5);
    } else {
        rect(x, y, px, px, fill);
        rect(x + px * 0.18, y + px * 0.22, px * 0.64, px * 0.14, accent);
        rect(x + px * 0.42, y, px * 0.16, px, accent);
        box(x, y, px, px, "#142238");
    }
}

fn side_view(tn: f64, depth: f64, size: f64, scale_on: bool) {
    // Crisp Pierce Institute architectural blueprint card.
    round_rect(2, 16, 76, 76, 2.5, "#0f2238");
    grad_rect(3, 17, 74, FLOOR_Y - 17, "#112842", "#173454");
    // Fine blueprint drafting grid.
    opacity(0.16);
    for gx in 9 {
        let x = 6.0 + (gx as f64) * 8.8;
        line_w(x, 17, x, FLOOR_Y, "#6ec6ff", 0.35);
    }
    for gy in 6 {
        let y = 22.0 + (gy as f64) * 8.8;
        if y < FLOOR_Y { line_w(3, y, 77, y, "#6ec6ff", 0.35); }
    }
    opacity(1);

    let eye_y = FLOOR_Y - EYE * K;

    // Cross-hatched architectural floor slab.
    grad_rect(3, FLOOR_Y, 74, 91 - FLOOR_Y, "#213c5c", "#14263d");
    opacity(0.24);
    for h in 12 {
        let hx = 4.0 + (h as f64) * 6.5;
        line_w(hx, FLOOR_Y + 1, hx - 5.0, 91, "#82c8f5", 0.4);
    }
    opacity(1);
    line_w(3, FLOOR_Y, 77, FLOOR_Y, "#94d2ff", 0.9);

    // Horizon sightline and the optical frustum rays enclosing the top and bottom of the object.
    line_w(DX, eye_y, 77, eye_y, "#9cd6ff55", 0.5, 1.6, 1.8);
    let top_slope = tn - C / 2;
    let bottom_slope = tn + C / 2;
    let reach = min(depth * K, 70.0);

    // Luminous optical projection cone.
    opacity(0.22);
    tri(DX, eye_y, DX + reach, eye_y + top_slope * reach, DX + reach, eye_y + bottom_slope * reach, "#ffe17d");
    opacity(1);
    line_w(DX, eye_y, DX + reach, eye_y + top_slope * reach, "#ffd447", 0.75);
    line_w(DX, eye_y, DX + reach, eye_y + bottom_slope * reach, "#ffd447", 0.75);
    // Faint optical center ray.
    line_w(DX, eye_y, DX + reach, eye_y + tn * reach, "#ffd44766", 0.4, 1.2, 1.6);

    // The held miniature block close to the eye, fitting tightly inside the two optical rays.
    let held_size = C * HELD;
    let held_cx = DX + HELD * K;
    let held_cy = FLOOR_Y - (EYE - tn * HELD) * K;
    radial_glow(held_cx, held_cy, 6.0, "#75e2ff44", "#75e2ff00");
    side_box(HELD, EYE - tn * HELD - held_size / 2, held_size, "#fff8e8", "#e06055", false);
    label("held", held_cx + 3.5, held_cy - 8.5, "#fff4d6", 3.8, 1.0);

    // Reference hotel ottoman stool at depth 6.5 (height 0.7).
    let sx = DX + (6.5 - 0.35) * K;
    let sy = FLOOR_Y - 0.7 * K;
    rect(sx, sy, 0.7 * K, 0.7 * K, "#2d9c8a");
    rect(sx, sy, 0.7 * K, 1.1, "#7ae8d4");
    box(sx, sy, 0.7 * K, 0.7 * K, "#0d2230");

    // Placed block on the floor at `depth` with real physical size `size`.
    let px_sz = size * K;
    let bx = DX + (depth - size / 2) * K;
    let by = FLOOR_Y - px_sz;
    if bx + px_sz < 77.5 {
        side_box(depth, 0.0, size, BLOCK_FACE, BLOCK_TRIM, false);
        // Clean architectural height dimension ticks right beside the placed block.
        let dim_x = min(75.5, bx + px_sz + 2.2);
        line_w(dim_x, by, dim_x, FLOOR_Y, "#8fe6ff88", 0.45);
        line_w(dim_x - 1.0, by, dim_x + 1.0, by, "#8fe6ffaa", 0.45);
        line_w(dim_x - 1.0, FLOOR_Y, dim_x + 1.0, FLOOR_Y, "#8fe6ffaa", 0.45);
    } else {
        side_box(depth, 0.0, size, BLOCK_FACE, BLOCK_TRIM, false);
    }

    // Crisp camera/eye glyph on the left wall.
    radial_glow(DX, eye_y, 4.5, "#ffe48f55", "#ffe48f00");
    ell(DX, eye_y, 2.5, 2.5, "#fff7e2");
    ell(DX + 0.65, eye_y, 1.1, 1.1, "#183354");
    ell(DX + 0.9, eye_y - 0.35, 0.35, 0.35, "#ffffff");

    box(2, 16, 76, 76, "#88c8f566");

    // Neat architectural telemetry box in upper-left of blueprint.
    opacity(0.65);
    round_rect(4.5, 18.2, 37.5, 14.2, 1.8, "#091829");
    opacity(1);
    label("scale", 6.5, 19.6, "#95c7eb", 3.8);
    label_number(size / (C * HELD), 1, 31.0, 19.6, "#ffe07d", 3.8);
    label("x", 37.8, 19.6, "#ffe07d", 3.6);
    label("depth", 6.5, 25.8, "#95c7eb", 3.8);
    label_number(depth, 0, 31.0, 25.8, "#ffffff", 3.8);

    label("Side view", 40, 7.5, "#e8f6ff", 4.5, 1.0);
}

fn ground_x(lateral: f64, depth: f64) -> f64 { return CX + F * lateral / depth; }
fn ground_y(height: f64, depth: f64) -> f64 { return HORIZON + F * (EYE - height) / depth; }

// Brass & mahogany hotel corridor stanchion/column (1 unit tall) for clean scale comparison.
fn post(lateral: f64, depth: f64) {
    let x = ground_x(lateral, depth);
    if x < 82.5 || x > 157.5 { return; }
    let w = max(1.0, F * 0.28 / depth);
    let y0 = ground_y(0.0, depth);
    let y1 = ground_y(1.0, depth);
    // Contact shadow & marble base plinth.
    ell(x, y0, w * 0.85, max(0.5, w * 0.25), "#24222844");
    rect(x - w * 0.65, y0 - max(0.6, w * 0.45), w * 1.3, max(0.6, w * 0.45), "#543222");
    // Fluted warm-gold brass post + finial cap.
    rect(x - w * 0.42, y1, w * 0.84, y0 - y1, "#c79a4b");
    rect(x - w * 0.24, y1, w * 0.26, y0 - y1, "#f7dc96");
    ell(x, y1, w * 0.52, max(0.5, w * 0.52), "#ffe9ad");
}

// Emerald velvet Superliminal hotel ottoman stool (0.7 units tall) for unmistakable size contrast.
fn stool(lateral: f64, depth: f64) {
    let x0 = ground_x(lateral - 0.36, depth);
    let x1 = ground_x(lateral + 0.36, depth);
    let y0 = ground_y(0.0, depth);
    let y1 = ground_y(0.7, depth);
    let sw = x1 - x0;
    let sh = y0 - y1;
    // Floor shadow.
    ell((x0 + x1) * 0.5, y0 + 0.3, sw * 0.62, max(0.9, sh * 0.14), "#1c222e44");
    // Carved walnut legs.
    rect(x0 + sw * 0.12, y1 + sh * 0.55, sw * 0.14, sh * 0.45, "#593320");
    rect(x1 - sw * 0.26, y1 + sh * 0.55, sw * 0.14, sh * 0.45, "#422416");
    // Velvet tufted emerald seat cushion.
    round_rect(x0, y1, sw, sh * 0.62, max(0.6, sw * 0.12), "#269e8a");
    rect(x0 + 0.5, y1 + 0.4, max(0.5, sw - 1.0), max(1.2, sh * 0.22), "#5ce0c8");
    // Subtle gold trim piping.
    line_w(x0 + 0.4, y1 + sh * 0.58, x1 - 0.4, y1 + sh * 0.58, "#e6c473", 0.55);
    box(x0, y1, sw, sh * 0.62, "#15473e");
}

// Draw bright, surreal Superliminal hotel corridor architecture inside (82..158, 16..92).
fn draw_hotel_corridor() {
    let vx0 = 82.0;
    let vx1 = 158.0;
    let vy0 = 16.0;
    let vy1 = 92.0;
    let wall_lat = 3.6;
    let ceil_h = 3.5;

    // Back hotel corridor wall around vanishing point.
    grad_rect(vx0, vy0, vx1 - vx0, vy1 - vy0, "#e9dec9", "#d4c3a7");

    // Perspective corridor geometry at back depth `z_back = 28.0`.
    let z_back = 28.0;
    let bx_l = ground_x(-wall_lat, z_back);
    let bx_r = ground_x(wall_lat, z_back);
    let by_t = ground_y(ceil_h, z_back);
    let by_b = ground_y(0.0, z_back);
    let z_ceil_edge = F * (ceil_h - EYE) / (HORIZON - vy0);
    let cx_l = max(vx0, ground_x(-wall_lat, z_ceil_edge));
    let cx_r = min(vx1, ground_x(wall_lat, z_ceil_edge));

    // Ceiling plane (warm matte hotel plaster).
    quad(cx_l, vy0, cx_r, vy0, bx_r, by_t, bx_l, by_t, "#f5eee0");
    // Recessed ceiling light panels marching down the corridor!
    var lz = 4.8;
    for i in 5 {
        let z0 = lz;
        let z1 = lz * 1.24;
        let cy0 = ground_y(ceil_h, z0);
        let cy1 = ground_y(ceil_h, z1);
        if cy1 > vy0 + 0.5 && cy0 < HORIZON {
            let cy0c = max(vy0 + 0.4, cy0);
            let lx0 = clamp(ground_x(-0.9, z0), cx_l + 1.0, cx_r - 1.0);
            let rx0 = clamp(ground_x(0.9, z0), cx_l + 1.0, cx_r - 1.0);
            let lx1 = clamp(ground_x(-0.9, z1), bx_l + 0.5, bx_r - 0.5);
            let rx1 = clamp(ground_x(0.9, z1), bx_l + 0.5, bx_r - 0.5);
            quad(lx0, cy0c, rx0, cy0c, rx1, cy1, lx1, cy1, "#fffdf2");
            radial_glow(CX, (cy0c + cy1) * 0.5, max(2.0, (rx0 - lx0) * 0.55), "#fff4cc55", "#fff4cc00");
        }
        lz = lz * 1.48;
    }

    // Left & right hotel walls with warm cream striped wallpaper + mahogany wainscoting!
    let z_edge = F * wall_lat / 38.0; // depth where wall hits viewport left/right edge
    let ey_rail = ground_y(1.05, z_edge);
    let ey_base = ground_y(0.18, z_edge);
    let ey_flr = ground_y(0.0, z_edge);
    let by_rail = ground_y(1.05, z_back);
    let by_base = ground_y(0.18, z_back);

    // Left wall (from viewport top-left corner through ceiling seam to back wall).
    quad(vx0, vy0, cx_l, vy0, bx_l, by_t, vx0, ey_flr, "#ebdcb9");
    quad(vx0, ey_flr, bx_l, by_t, bx_l, by_b, vx0, vy1, "#ebdcb9");
    // Right wall (slightly cooler warm shadow for crisp 3D depth).
    quad(vx1, vy0, cx_r, vy0, bx_r, by_t, vx1, ey_flr, "#dfcba4");
    quad(vx1, ey_flr, bx_r, by_t, bx_r, by_b, vx1, vy1, "#dfcba4");

    // Wainscoting wooden lower wall & mahogany chair rail along left and right walls.
    quad(vx0, ey_rail, bx_l, by_rail, bx_l, by_b, vx0, min(vy1, ey_flr), "#784930");
    quad(vx0, ey_base, bx_l, by_base, bx_l, by_b, vx0, min(vy1, ey_flr), "#4d2b1b");
    line_w(vx0, ey_rail, bx_l, by_rail, "#a86d49", 0.85);

    // Right wainscoting & baseboard.
    quad(vx1, ey_rail, bx_r, by_rail, bx_r, by_b, vx1, min(vy1, ey_flr), "#663c26");
    quad(vx1, ey_base, bx_r, by_base, bx_r, by_b, vx1, min(vy1, ey_flr), "#422416");
    line_w(vx1, ey_rail, bx_r, by_rail, "#965f3e", 0.85);

    // Subtle vintage vertical wallpaper stripes & glowing warm wall sconces on both walls.
    var wz = z_edge * 1.15;
    for i in 6 {
        let xl = ground_x(-wall_lat, wz);
        let xr = ground_x(wall_lat, wz);
        let yt = max(vy0, ground_y(ceil_h, wz));
        let yr = ground_y(1.05, wz);
        let yb = min(vy1, ground_y(0.0, wz));
        if xl > vx0 && xl < bx_l {
            opacity(0.28);
            line_w(xl, yt, xl, yr, "#c7ab7c", 0.45);
            opacity(1);
            // Warm hotel wall sconce light on alternating bays.
            if i % 2 == 0 {
                let sy = ground_y(2.15, wz);
                radial_glow(xl + 0.6, sy, max(2.2, 22.0 / wz), "#ffebb055", "#ffebb000");
                ell(xl + 0.4, sy, max(0.5, 4.5 / wz), max(0.8, 7.5 / wz), "#fff8dc");
            }
        }
        if xr < vx1 && xr > bx_r {
            opacity(0.28);
            line_w(xr, yt, xr, yr, "#b39567", 0.45);
            opacity(1);
            if i % 2 == 0 {
                let sy = ground_y(2.15, wz);
                radial_glow(xr - 0.6, sy, max(2.2, 22.0 / wz), "#ffebb055", "#ffebb000");
                ell(xr - 0.4, sy, max(0.5, 4.5 / wz), max(0.8, 7.5 / wz), "#fff8dc");
            }
        }
        wz = wz * 1.32;
    }

    // Back corridor wall & iconic Superliminal wooden hotel double doors + glowing green EXIT sign.
    rect(bx_l, by_t, bx_r - bx_l, by_b - by_t, "#cbb694");
    rect(bx_l, by_rail, bx_r - bx_l, by_b - by_rail, "#5e3824");
    let dw = (bx_r - bx_l) * 0.42;
    let dh = (by_b - by_t) * 0.66;
    rect(CX - dw * 0.5, by_b - dh, dw, dh, "#522f1d");
    rect(CX - dw * 0.42, by_b - dh + 0.8, dw * 0.36, dh - 1.2, "#6e422a");
    rect(CX + dw * 0.06, by_b - dh + 0.8, dw * 0.36, dh - 1.2, "#6e422a");
    // Tiny glowing green EXIT sign above the far corridor door.
    radial_glow(CX, by_b - dh - 2.0, 3.8, "#47ff9c66", "#47ff9c00");
    rect(CX - 2.2, by_b - dh - 2.8, 4.4, 1.5, "#195c3c");
    rect(CX - 1.5, by_b - dh - 2.4, 3.0, 0.7, "#6bffb0");

    // Crisp perspective checkered marble hotel floor!
    let bottom_depth = F * EYE / (vy1 - HORIZON);
    // Base marble tone.
    quad(vx0, min(vy1, ey_flr), bx_l, by_b, bx_r, by_b, vx1, min(vy1, ey_flr), "#efe6d5");
    rect(vx0, min(vy1, ey_flr), vx1 - vx0, max(0.0, vy1 - ey_flr), "#efe6d5");

    // Draw crisp perspective checkerboard tiles row by row from far to near.
    var z_far = z_back;
    for r in 11 {
        let z_near = z_far / 1.24;
        let yf = ground_y(0.0, z_far);
        let yn = min(vy1, ground_y(0.0, z_near));
        if yn > yf + 0.15 && yf < vy1 {
            for c in 8 {
                if (r + c) % 2 == 0 {
                    let lat0 = -3.6 + (c as f64) * 0.9;
                    let lat1 = lat0 + 0.9;
                    let x0f = clamp(ground_x(lat0, z_far), vx0, vx1);
                    let x1f = clamp(ground_x(lat1, z_far), vx0, vx1);
                    let x0n = clamp(ground_x(lat0, z_near), vx0, vx1);
                    let x1n = clamp(ground_x(lat1, z_near), vx0, vx1);
                    if x1n > x0n + 0.1 && x1f > x0f + 0.1 {
                        quad(x0f, yf, x1f, yf, x1n, yn, x0n, yn, "#425466");
                    }
                }
            }
        }
        z_far = z_near;
    }

    // Subtle warm glossy specular carpet-aisle reflection down the center of the marble floor.
    opacity(0.14);
    quad(bx_l + 6, by_b, bx_r - 6, by_b, CX + 22, vy1, CX - 22, vy1, "#fff8dc");
    opacity(1);

    // Subtle crown molding & corner crease lines defining the hotel corridor box.
    line_w(cx_l, vy0, bx_l, by_t, "#bfa782", 0.55);
    line_w(cx_r, vy0, bx_r, by_t, "#b09671", 0.55);
    line_w(vx0, min(vy1, ey_flr), bx_l, by_b, "#3b2316", 0.65);
    line_w(vx1, min(vy1, ey_flr), bx_r, by_b, "#3b2316", 0.65);
}

// Brightly shaded 3D ivory/terracotta Superliminal architectural chess-rook block.
fn draw_superliminal_block(bx: f64, by: f64, size_px: f64, size: f64, scale_on: bool) {
    // Ground contact shadow on the checkered marble floor.
    ell(CX, by + size_px + 0.3, size_px * 0.65, max(1.0, size_px * 0.14), "#1b243055");

    // Top face bevel visible whenever the eye is above the block.
    if EYE > size {
        let t = size_px * 0.22 * clamp((EYE - size) / EYE, 0.25, 1.0);
        quad(bx, by, bx + size_px, by, bx + size_px - t * 0.62, by - t, bx + t * 0.62, by - t, BLOCK_TOP);
        // Subtle recessed inner crown on top of the block.
        let m = size_px * 0.16;
        quad(bx + m, by - t * 0.25, bx + size_px - m, by - t * 0.25,
             bx + size_px - m - t * 0.36, by - t * 0.72, bx + m + t * 0.36, by - t * 0.72, "#e5d5b5");
        line_w(bx, by, bx + t * 0.62, by - t, "#bda886", 0.45);
        line_w(bx + size_px, by, bx + size_px - t * 0.62, by - t, "#bda886", 0.45);
        line_w(bx + t * 0.62, by - t, bx + size_px - t * 0.62, by - t, "#ffffff", 0.45);
    }

    // Main sunlit front face of the ivory architectural block with right-side 3D shading.
    grad_rect(bx, by, size_px, size_px, BLOCK_FACE, BLOCK_SHADE, true);

    // Sculpted terracotta band & recessed architectural arch / chess emblem.
    rect(bx, by + size_px * 0.08, size_px, size_px * 0.13, BLOCK_TRIM);
    rect(bx, by + size_px * 0.08, size_px * 0.55, size_px * 0.05, "#ff9285");
    // Central vertical pillar/stripe & arch cutout motif.
    let aw = size_px * 0.36;
    let ah = size_px * 0.48;
    let ax = bx + (size_px - aw) * 0.5;
    let ay = by + size_px - ah - size_px * 0.10;
    round_rect(ax, ay, aw, ah, aw * 0.45, "#a6403a");
    round_rect(ax + aw * 0.18, ay + ah * 0.12, aw * 0.64, ah * 0.88, aw * 0.3, "#e06055");
    // Highlight bevel along top-left edges.
    line_w(bx + 0.4, by + 0.4, bx + size_px - 0.4, by + 0.4, "#fffdf5", 0.55);
    line_w(bx + 0.4, by + 0.4, bx + 0.4, by + size_px - 0.4, "#fffdf5", 0.55);
    box(bx, by, size_px, size_px, BLOCK_DARK);

    // Crisp Superliminal grab/focus corner brackets around the block.
    let br = clamp(size_px * 0.16, 1.5, 4.0);
    let margin = 1.6;
    let bc = if scale_on { "#4ce8ff" } else { "#ff8a8a" };
    opacity(0.85);
    line_w(bx - margin, by - margin, bx - margin + br, by - margin, bc, 0.7);
    line_w(bx - margin, by - margin, bx - margin, by - margin + br, bc, 0.7);
    line_w(bx + size_px + margin, by - margin, bx + size_px + margin - br, by - margin, bc, 0.7);
    line_w(bx + size_px + margin, by - margin, bx + size_px + margin, by - margin + br, bc, 0.7);
    line_w(bx - margin, by + size_px + margin, bx - margin + br, by + size_px + margin, bc, 0.7);
    line_w(bx - margin, by + size_px + margin, bx - margin, by + size_px + margin - br, bc, 0.7);
    line_w(bx + size_px + margin, by + size_px + margin, bx + size_px + margin - br, by + size_px + margin, bc, 0.7);
    line_w(bx + size_px + margin, by + size_px + margin, bx + size_px + margin, by + size_px + margin - br, bc, 0.7);
    opacity(1);
}

fn first_person(tn: f64, depth: f64, size: f64, scale_on: bool) {
    draw_hotel_corridor();

    // Brass corridor stanchions (1 unit tall) along both sides to judge true physical scale.
    for i in 6 {
        let d = 6.0 * pow(1.3, i * 1.0 + 1.0);
        post(-3.0, d);
        post(3.0, d);
    }

    // Emerald velvet hotel stool (0.7 units tall). A block deeper than the stool draws behind it!
    let stool_depth = 6.5;
    if depth <= stool_depth { stool(1.2, stool_depth); }

    let size_px = F * size / depth;
    let bx = CX - size_px / 2;
    let by = ground_y(0.0, depth) - size_px;
    draw_superliminal_block(bx, by, size_px, size, scale_on);

    if depth > stool_depth { stool(1.2, stool_depth); }

    // Clean architectural viewport frame.
    box(82, 16, 76, 76, "#f7e9cc88");

    label("First person", 120, 7.5, "#fff4dd", 4.5, 1.0);
    if scale_on {
        label("Same size on screen", 120, 93.8, "#ffd447", 4.0, 1.0);
    } else {
        label("Smaller the farther it goes", 120, 93.8, "#ff938a", 4.0, 1.0);
    }
}

export "forced-perspective" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let scale_on = toggle("scale");
    let u = aim_amount(time, py, hover);
    // The aim is a slope: how far the ray drops for each unit it travels forward.
    let tn = lerp(0.466, 0.05, u);
    // The box is as far as the ray goes before the box, scaled to look the same, touches the floor.
    let depth = EYE / (tn + C / 2);
    let size = if scale_on { C * depth } else { C * HELD };

    // Clean deep slate architectural presentation mat.
    grad_rect(0, 0, 160, 100, "#142136", "#1d2d45");
    side_view(tn, depth, size, scale_on);
    first_person(tn, depth, size, scale_on);
}
