namespace dynamic_split_screen_lesson;
import stage;
import kit;
import std;
import math;

// Two players, one screen. While they are close the camera sits between them. When they are
// too far apart, the screen splits along a line at right angles to the line between them,
// and each half follows its own player.

let LOOP = 16.0;
let WW = 400.0;       // the world is 400 x 260
let WH = 260.0;
let CX = 80.0;        // the middle of the screen
let CY = 50.0;
let SPEED = 50.0;

struct Guy { x: f64 = 0, y: f64 = 0, dir: f64 = 0 }
struct World { a: Guy = Guy { x: 330, y: 130, dir: -1.5 }, b: Guy = Guy { x: 340, y: 138, dir: -1.5 } }
var w = World {};

struct Rock { x: f64, y: f64, r: f64, tree: bool }
let ROCKS = [
    Rock { 200, 130, 9, false }, Rock { 168, 112, 5, false }, Rock { 236, 150, 6, false },
    Rock { 40, 40, 12, true }, Rock { 360, 220, 11, true }, Rock { 60, 215, 9, true },
    Rock { 345, 40, 9, true }, Rock { 130, 235, 6, false }, Rock { 270, 60, 10, true },
    Rock { 120, 60, 7, false }, Rock { 300, 175, 6, false }, Rock { 20, 130, 8, true },
];

// Walk toward a point and slow down on arrival.
fn steer(g: Guy, tx: f64, ty: f64) -> Input {
    let dx = tx - g.x;
    let dy = ty - g.y;
    let len = hypot(dx, dy);
    if len < 0.01 { return Input {}; }
    let k = min(1.0, len / 6.0) / len;
    return Input { x: dx * k, y: dy * k };
}

// Player one walks a slow oval. Player two walks the same oval, but a little ahead and then
// a little behind, so they start together, drift to opposite sides, and meet again.
fn target_a(t: f64) -> Guy {
    let a = 2 * PI * t / LOOP;
    return Guy { x: 200 + 130 * cos(a), y: 130 + 70 * sin(a) };
}
fn target_b(t: f64) -> Guy {
    let a = 2 * PI * t / LOOP;
    let b = a + PI * (1 - cos(a)) / 2;
    return Guy { x: 200 + 130 * cos(b), y: 130 + 70 * sin(b) };
}

fn walk_guy(g: Guy&, inp: Input) {
    if hypot(inp.x, inp.y) > 0.08 {
        g.dir = atan2(inp.y, inp.x);
    }
    g.x += inp.x * SPEED * STEP;
    g.y += inp.y * SPEED * STEP;
    for r in ROCKS {
        let dx = g.x - r.x;
        let dy = g.y - r.y;
        let d = hypot(dx, dy);
        if d < r.r + 3 && d > 0.001 {
            g.x = r.x + dx / d * (r.r + 3);
            g.y = r.y + dy / d * (r.r + 3);
        }
    }
    g.x = clamp(g.x, 4.0, WW - 4);
    g.y = clamp(g.y, 4.0, WH - 4);
}

fn step() {
    let t = sim_time();
    let a = tick(steer(w.a, target_a(t).x, target_a(t).y));
    walk_guy(w.a, Input { x: a.x, y: a.y });
    let tb = target_b(t);
    walk_guy(w.b, steer(w.b, tb.x, tb.y));
}

// ---- drawing the sunlit Tatooine desert cantina courtyard, once per view ----

fn draw_world(x0: f64, y0: f64) {
    let i0 = floor((x0 - CX) / 16) as i64;
    let j0 = floor((y0 - CY) / 16) as i64;
    for j in 0..9 {
        for i in 0..11 {
            let tx = (i0 + i) * 16;
            let ty = (j0 + j) * 16;
            let inside = tx >= 0 && ty >= 0 && tx < 400 && ty < 260;
            let light = (i0 + i + j0 + j) % 2 == 0;
            let col = if !inside { "#99693b" } else if light { "#e3c38f" } else { "#d9b57c" };
            rect(tx, ty, 16.1, 16.1, col);
            if inside {
                // Crisp sandstone flagstone seam lines
                line_w(tx, ty, tx + 16, ty, "rgba(145,102,52,0.32)", 0.55);
                line_w(tx, ty, tx, ty + 16, "rgba(145,102,52,0.32)", 0.55);
                // Occasional LEGO stud pads or desert pebble details
                let h = abs(((tx * 73 + ty * 151) / 16) % 7);
                if h == 0 {
                    ell(tx + 5, ty + 6, 1.4, 1.4, "#c99f65");
                    ell(tx + 4.7, ty + 5.7, 1.0, 1.0, "#edd09f");
                }
                if h == 3 {
                    round_rect(tx + 8, ty + 4, 4.5, 3.0, 0.8, "#cfa870");
                }
                if h == 5 {
                    // Faint desert moisture vaporator shadow streak across flagstone
                    quad(tx + 2, ty + 10, tx + 13, ty + 14, tx + 14, ty + 15.5, tx + 3, ty + 11.5, "rgba(122,82,38,0.16)");
                }
            } else {
                // Adobe cantina outer rim walls
                rect(tx + 2, ty + 2, 12, 12, "#8a5c32");
            }
        }
    }

    // Thick sunlit sandstone cantina courtyard border wall
    box(0.5, 0.5, 399.0, 259.0, "#7d5128");
    box(2.5, 2.5, 395.0, 255.0, "#f2d8a7");

    // Crossed polished Tatooine bazaar walkways
    rect(0, 124, 400, 12, "#c79e65");
    rect(0, 125.5, 400, 9, "#f0d9ad");
    rect(194, 0, 12, 260, "#c79e65");
    rect(195.5, 0, 9, 260, "#f0d9ad");

    // Sunken Mos Eisley speeder landing pad / blue-tiled courtyard fountain
    ell(110, 170, 27, 15, "#a87e49");
    ell(110, 170, 23.5, 12.5, "#2d6cb5");
    ell(110, 170, 19.5, 9.8, "#4da6eb");
    ell(106, 167, 9.0, 3.8, "rgba(255,255,255,0.28)");
    ring_w(110, 170, 11.0, "rgba(255,240,200,0.45)", 0.7, 2.0, 2.0);

    // LEGO Tatooine cantina domes (tree=true) & cargo crates / moisture vaporators (tree=false)!
    for r in ROCKS {
        // Long warm sunlit desert shadow cast diagonally
        opacity(0.28);
        ell(r.x + 3.4, r.y + 4.2, r.r * 1.05, r.r * 0.92, "#4d2f14");
        opacity(1.0);
        if r.tree {
            // Sunlit adobe Tatooine cantina dome turret with LEGO cap stud
            ell(r.x, r.y, r.r + 0.7, r.r + 0.7, "#6e4621");
            ell(r.x, r.y, r.r, r.r, "#d9b078");
            ell(r.x - r.r * 0.14, r.y - r.r * 0.18, r.r * 0.78, r.r * 0.78, "#efd3a3");
            ell(r.x - r.r * 0.25, r.y - r.r * 0.28, r.r * 0.42, r.r * 0.42, "#faebd0");
            // Top LEGO dome stud & sensor antenna
            ell(r.x, r.y, r.r * 0.26, r.r * 0.26, "#b5864e");
            ell(r.x - 0.3, r.y - 0.3, r.r * 0.18, r.r * 0.18, "#f2d8a7");
            ring_w(r.x, r.y, r.r * 0.68, "rgba(122,82,38,0.35)", 0.65);
        } else {
            // LEGO Star Wars metallic cargo crate / moisture vaporator hub
            let s = r.r * 0.88;
            round_rect(r.x - s - 0.6, r.y - s - 0.6, s * 2 + 1.2, s * 2 + 1.2, 1.8, "#303647");
            round_rect(r.x - s, r.y - s, s * 2, s * 2, 1.4, "#7e89a3");
            round_rect(r.x - s + 1.2, r.y - s + 1.2, s * 2 - 2.4, s * 2 - 2.4, 0.9, "#a3aec7");
            // 4 iconic LEGO studs on top of the crate!
            let o = s * 0.42;
            for sx in 2 {
                for sy in 2 {
                    let px = r.x + (if sx == 0 { -o } else { o });
                    let py = r.y + (if sy == 0 { -o } else { o });
                    ell(px + 0.3, py + 0.4, 1.35, 1.35, "#59637a");
                    ell(px, py, 1.25, 1.25, "#c9d4eb");
                }
            }
            // Glowing cyan energy core in center of the big courtyard vaporator
            if r.r >= 8.0 {
                ell(r.x, r.y, 2.2, 2.2, "#45e6ff");
                ell(r.x, r.y, 1.1, 1.1, WHITE);
            }
        }
    }
}

// Colorful stylized blocky LEGO mini-figure hero (Blue Jedi with cyan saber / Orange Rebel Pilot).
fn draw_minifig(g: Guy, jedi: bool, name: const u8[:], time: f64) {
    let bob = sin(time * 12.0 + (if jedi { 0.0 } else { 2.0 })) * 0.4;
    // Desert ground shadow
    opacity(0.32);
    ell(g.x + 1.4, g.y + 3.2, 6.2, 4.0, "#4a2c12");
    opacity(1.0);

    save();
    translate(g.x, g.y + bob);
    rotate(g.dir);

    if jedi {
        // ---- Blue Jedi LEGO Minifigure with glowing cyan lightsaber! ----
        // Blocky LEGO shoulders & cobalt-blue Jedi tunic
        round_rect(-3.6, -5.6, 7.2, 11.2, 1.5, "#0f1c38");
        round_rect(-2.8, -4.8, 5.6, 9.6, 1.1, "#2570e8");
        // Light Jedi shoulder highlight & tan sash stripe
        rect(-1.8, -4.4, 3.2, 8.8, "#4592ff");
        rect(-2.6, -1.2, 5.2, 2.4, "#8c572b");

        // Blocky LEGO yellow C-hands reaching forward
        ell(3.8, -4.0, 1.6, 1.5, "#1a1410");
        ell(3.8, -4.0, 1.1, 1.0, "#ffd83d");
        ell(4.0, 4.0, 1.6, 1.5, "#1a1410");
        ell(4.0, 4.0, 1.1, 1.0, "#ffd83d");

        // Silver lightsaber hilt & glowing cyan plasma blade!
        rect(3.2, 3.0, 3.2, 1.6, "#c2ccde");
        additive(true);
        line_w(6.2, 3.8, 17.5, 5.6, "rgba(72,224,255,0.48)", 4.2);
        line_w(6.2, 3.8, 17.5, 5.6, "#57e6ff", 2.0);
        additive(false);
        line_w(6.2, 3.8, 17.2, 5.5, WHITE, 0.9);

        // Classic cylindrical yellow LEGO head & swept dark Jedi hairpiece
        ell(0.0, 0.0, 3.9, 3.9, "#1c1510");
        ell(0.0, 0.0, 3.1, 3.1, "#ffd83d");
        arc_fill(-0.2, 0.0, 3.2, 1.5, 4.8, "#52321b");
        // Iconic LEGO head stud top glint
        ell(-0.4, 0.0, 1.4, 1.4, "#6b4326");
        ell(-0.7, -0.3, 0.65, 0.65, "#9c673e");
    } else {
        // ---- Orange Rebel Pilot LEGO Minifigure ----
        // Blocky LEGO orange flight suit torso & white harness vest
        round_rect(-3.6, -5.6, 7.2, 11.2, 1.5, "#2b1208");
        round_rect(-2.8, -4.8, 5.6, 9.6, 1.1, "#f26b21");
        rect(-2.0, -3.6, 4.0, 7.2, "#f0f3fa");
        // Tiny chest life-support control panel
        rect(-1.2, -1.6, 2.4, 3.2, "#394259");
        rect(-0.5, -1.0, 1.0, 1.0, "#ff4757");

        // Blocky black flight gloves & silver Rebel blaster
        ell(3.8, -4.0, 1.5, 1.4, "#1e2230");
        ell(3.8, 4.0, 1.5, 1.4, "#1e2230");
        rect(4.2, -4.6, 4.2, 1.3, "#363c4d");
        rect(6.5, -4.4, 1.6, 0.8, "#9aa5bd");

        // Iconic white Rebel Pilot flight helmet with crimson crest & amber visor!
        ell(0.0, 0.0, 4.2, 4.2, "#1c2030");
        ell(0.0, 0.0, 3.4, 3.4, "#f5f7ff");
        // Crimson squadron stripe along center of helmet
        rect(-3.2, -0.75, 5.2, 1.5, "#e03144");
        // Tinted orange-gold flight visor across front
        arc_fill(0.4, 0.0, 3.0, -0.95, 0.95, "#ffb833");
        ell(1.4, -0.6, 0.7, 0.7, "#fff4bd");
    }
    restore();

    // Crisp pill-backed P1 / P2 badge floating cleanly above minifigure
    let accent = if jedi { "#45d4ff" } else { "#ff9f43" };
    round_rect(g.x - 6.8, g.y - 16.4, 13.6, 6.4, 1.8, "rgba(12,14,24,0.84)");
    line_w(g.x - 5.2, g.y - 16.0, g.x + 5.2, g.y - 16.0, accent, 0.55);
    label(name, g.x, g.y - 14.8, WHITE, 4.1, 1.0);
}

// Show the world with its centre on (x0, y0), keeping only the side of the screen where
// side * (distance along the normal) is positive. The clip is done before moving anything.
fn draw_view(x0: f64, y0: f64, nx: f64, ny: f64, side: f64, clipped: bool, time: f64) {
    save();
    if clipped {
        let px = -ny * 400;
        let py = nx * 400;
        let ox = -side * nx * 400;
        let oy = -side * ny * 400;
        clip_out_quad(CX + px, CY + py, CX - px, CY - py, CX - px + ox, CY - py + oy, CX + px + ox, CY + py + oy);
    }
    save();
    translate(CX - x0, CY - y0);
    draw_world(x0, y0);
    draw_minifig(w.a, true, "P1", time);
    draw_minifig(w.b, false, "P2", time);
    restore();
    // Crisp colored viewport rim indicating each player's half when split
    if clipped {
        box(0.5, 0.5, 159, 99, if side < 0 { "#45d4ff" } else { "#ff9f43" });
    }
    restore();
}

// Glossy metallic LEGO Star Wars angled split-screen divider bar!
fn draw_metallic_divider(nx: f64, ny: f64, thickness: f64) {
    let px2 = -ny * 200.0;
    let py2 = nx * 200.0;
    // Outer dark bevel shadow
    let s = (thickness + 2.2) * 0.5;
    quad(CX + px2 - nx * s, CY + py2 - ny * s, CX - px2 - nx * s, CY - py2 - ny * s,
         CX - px2 + nx * s, CY - py2 + ny * s, CX + px2 + nx * s, CY + py2 + ny * s, "#101422");
    // Brushed steel gunmetal core
    let m = (thickness + 0.8) * 0.5;
    quad(CX + px2 - nx * m, CY + py2 - ny * m, CX - px2 - nx * m, CY - py2 - ny * m,
         CX - px2 + nx * m, CY - py2 + ny * m, CX + px2 + nx * m, CY + py2 + ny * m, "#6c7894");
    // Bright glossy chrome highlight streak
    let h = max(0.35, thickness * 0.36);
    quad(CX + px2 - nx * h, CY + py2 - ny * h, CX - px2 - nx * h, CY - py2 - ny * h,
         CX - px2 + nx * h, CY - py2 + ny * h, CX + px2 + nx * h, CY + py2 + ny * h, "#f2f7ff");

    // Gleaming metallic center hub rivet at (CX, CY)
    if thickness > 0.6 {
        ell(CX, CY, 3.0, 3.0, "#101422");
        ell(CX, CY, 2.2, 2.2, "#9ca9c7");
        ell(CX - 0.45, CY - 0.45, 0.9, 0.9, WHITE);
    }
}

fn keep_in_world(x: f64, y: f64) -> Guy {
    return Guy { x: clamp(x, CX, WW - CX), y: clamp(y, CY, WH - CY) };
}

export "dynamic-split-screen" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let dynamic = toggle("dynamic");
    let reach = number_control("reach", 60);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step();
    }

    let dx = w.b.x - w.a.x;
    let dy = w.b.y - w.a.y;
    let d = hypot(dx, dy);
    // The line between the players, and the line across the screen at right angles to it.
    let nx = if d > 0.001 { dx / d } else { 1.0 };
    let ny = if d > 0.001 { dy / d } else { 0.0 };

    let sim_t = sim_time();
    var is_split = false;

    if dynamic {
        if d <= reach {
            // Close: one view, centred between them.
            let m = keep_in_world((w.a.x + w.b.x) / 2, (w.a.y + w.b.y) / 2);
            draw_view(m.x, m.y, nx, ny, 1, false, sim_t);
        } else {
            is_split = true;
            // Apart: each half is centred so its player sits reach/2 from the middle of the
            // screen, exactly where it was while the two shared one view. Nothing jumps.
            let off = reach / 2;
            let ca = keep_in_world(w.a.x + nx * off, w.a.y + ny * off);
            let cb = keep_in_world(w.b.x - nx * off, w.b.y - ny * off);
            draw_view(ca.x, ca.y, nx, ny, -1, true, sim_t);
            draw_view(cb.x, cb.y, nx, ny, 1, true, sim_t);
            // Glossy metallic dynamic divider fades in smoothly as the split opens.
            let t = min(1.0, (d - reach) / 14.0) * 1.8;
            draw_metallic_divider(nx, ny, t);
        }
    } else {
        is_split = true;
        // Fixed: always a vertical split, player one on the left.
        let ca = keep_in_world(w.a.x + 40, w.a.y);
        let cb = keep_in_world(w.b.x - 40, w.b.y);
        draw_view(ca.x, ca.y, 1, 0, -1, true, sim_t);
        draw_view(cb.x, cb.y, 1, 0, 1, true, sim_t);
        draw_metallic_divider(1.0, 0.0, 1.8);
    }

    // Crisp compact dark-pill camera state badge in top-left corner
    round_rect(3.5, 3.0, 44.0, 7.2, 2.0, "rgba(10,12,22,0.82)");
    let badge_col = if !dynamic { "#ffba6b" } else if is_split { "#5ee6ff" } else { MOSS };
    line_w(5.5, 3.4, 45.5, 3.4, badge_col, 0.55);
    label(if !dynamic { "FIXED SPLIT" } else if is_split { "DYNAMIC SPLIT" } else { "SHARED VIEW" },
          25.5, 4.9, badge_col, 3.5, 1.0);
}
