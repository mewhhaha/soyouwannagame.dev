namespace cloth_cape_lesson;
import stage;
import kit;
import std;
import math;

// A cape is a grid of points joined by links that want to keep one length. Every step each
// point moves on its own (Verlet: its last move carries on, plus gravity and wind). Then the links
// are corrected, several times: each link pulls its two ends together or pushes them apart
// until it is the right length again. Fix the top row to the shoulders and the rest hangs.
// More correction rounds mean stiffer cloth, because each round undoes more of the stretch.

let RUN = 60.0;
let JUMP = 165.0;
let GRAVITY = 460.0;
let LOOP = 12.0;
let COLS = 9;
let ROWS = 9;
let COUNT = 81;
let DROP = 4.2;          // the length of a link running down the cape
let SHOULDERS = 39.2;    // how high the shoulders are above the feet
let GROUND = 78.0;

let LEVEL = [Solid { 0, 78, 160, 22 }];

struct World { body: Body = Body { x: 46, y: 78, w: 14, h: 40 } }
var w = World {};

// Where each point is now, and where it was one step ago.
var cx: f64[81] = [0.0; 81];
var cy: f64[81] = [0.0; 81];
var ox: f64[81] = [0.0; 81];
var oy: f64[81] = [0.0; 81];
var wind_on = true;
var rounds = 8;

// A link along the cape gets longer toward the hem, so the cape widens as it falls.
fn across(r: i64) -> f64 { return 1.45 + 0.38 * r; }

// Where the top row is pinned: spread along the shoulders.
fn pin_x(c: i64) -> f64 { return w.body.x + (c - (COLS - 1) / 2.0) * across(0); }
fn pin_y() -> f64 { return w.body.y - SHOULDERS; }

fn reset_cape() {
    for r in ROWS {
        for c in COLS {
            let i = r * COLS + c;
            cx[i] = w.body.x + (c - (COLS - 1) / 2.0) * across(r);
            cy[i] = pin_y() + r * DROP;
            ox[i] = cx[i];
            oy[i] = cy[i];
        }
    }
}

// The autopilot: run right, stop and let the cape swing, run left with a hop, and so on.
fn replay() -> Input {
    let t = sim_time() % LOOP;
    var dir = 0.0;
    if t >= 0.4 && t < 1.9 { dir = 1.0; }
    if t >= 3.6 && t < 5.4 { dir = -1.0; }
    if t >= 7.4 && t < 8.1 { dir = 1.0; }
    let jump = (t > 1.2 && t < 1.3) || (t > 4.5 && t < 4.6);
    return Input { x: dir, jump: jump };
}

// Pull one link back to its length. Both ends move half the error each, unless one is pinned.
fn fix_link(a: i64, b: i64, rest: f64) {
    let dx = cx[b] - cx[a];
    let dy = cy[b] - cy[a];
    let d = max(hypot(dx, dy), 0.0001);
    let k = (d - rest) / d * 0.5;
    let top_a = a < COLS;
    let top_b = b < COLS;
    let fa = if top_a { 0.0 } else if top_b { 2.0 } else { 1.0 };
    let fb = if top_b { 0.0 } else if top_a { 2.0 } else { 1.0 };
    cx[a] = cx[a] + dx * k * fa;
    cy[a] = cy[a] + dy * k * fa;
    cx[b] = cx[b] - dx * k * fb;
    cy[b] = cy[b] - dy * k * fb;
}

fn step_cloth(t: f64) {
    // 1. Every free point carries on with its last move, plus gravity and wind.
    for r in ROWS {
        for c in COLS {
            let i = r * COLS + c;
            if r == 0 { continue; }
            let vx = (cx[i] - ox[i]) * 0.995;
            let vy = (cy[i] - oy[i]) * 0.995;
            var ax = 0.0;
            var ay = GRAVITY;
            if wind_on {
                // A gust that comes and goes, a little different on every row so the hem ripples.
                let gust = 0.55 + 0.45 * sin(t * 1.7 + r * 0.45) + 0.25 * sin(t * 4.1 + c * 0.7 + r * 0.3);
                ax = 400.0 * gust;
                ay = ay - 140.0 * gust * r / ROWS;
            }
            ox[i] = cx[i];
            oy[i] = cy[i];
            cx[i] = cx[i] + vx + ax * STEP * STEP;
            cy[i] = cy[i] + vy + ay * STEP * STEP;
            // The ground stops the hem.
            if cy[i] > GROUND - 0.4 { cy[i] = GROUND - 0.4; }
        }
    }
    // 2. Pin the top row to the shoulders.
    for c in COLS {
        cx[c] = pin_x(c);
        cy[c] = pin_y();
        ox[c] = cx[c];
        oy[c] = cy[c];
    }
    // 3. Correct the links, over and over. Each round fixes some and spoils some,
    // and the more rounds there are the closer every link gets to its length.
    for round in rounds {
        for r in ROWS {
            for c in COLS {
                let i = r * COLS + c;
                if c + 1 < COLS { fix_link(i, i + 1, across(r)); }
                if r + 1 < ROWS { fix_link(i, i + COLS, DROP); }
                // Links that skip a point keep the cloth from crumpling into a heap.
                if c + 2 < COLS { fix_link(i, i + 2, across(r) * 2.0); }
                if r + 2 < ROWS { fix_link(i, i + 2 * COLS, DROP * 2.0); }
            }
        }
        for c in COLS {
            cx[c] = pin_x(c);
            cy[c] = pin_y();
        }
    }
    for i in COUNT {
        if cy[i] > GROUND - 0.4 { cy[i] = GROUND - 0.4; }
    }
}

fn step(ctrl: Pad) {
    var b .= w.body;
    b.vx = approach(b.vx, ctrl.x * RUN, 700 * STEP);
    if ctrl.jump_pressed && b.ground { b.vy = -JUMP; }
    b.vy += GRAVITY * STEP;
    move_body(b, LEVEL[..], STEP);
    if b.x > 150 { b.x = 150; }
    if b.x < 10 { b.x = 10; }
    step_cloth(sim_time());
}

fn draw_parapet(t: f64) {
    // Brooding nocturnal Gotham stone parapet ledge.
    grad_rect(0.0, GROUND, 160.0, 22.0, "#1d2433", "#0b0f18");
    // Top rain-slick coping stones with cold moonlight edge sheen.
    grad_rect(0.0, GROUND, 160.0, 4.2, "#354159", "#1d2433");
    rect(0.0, GROUND, 160.0, 1.0, "#7c98bd");
    opacity(0.35);
    rect(0.0, GROUND + 1.0, 160.0, 0.8, "#c2dcff");
    opacity(1.0);
    // Stone slab joints and recessed gothic parapet arches.
    for i in 8 {
        let bx = i * 20.0;
        line_w(bx, GROUND, bx, GROUND + 4.4, "#0f141f", 0.8);
        // Recessed carved gothic arch panels along the parapet face.
        round_rect(bx + 3.5, GROUND + 6.5, 13.0, 14.0, 4.0, "#101521");
        line_w(bx + 3.5, GROUND + 10.0, bx + 3.5, GROUND + 20.0, "#293347", 0.6);
        line_w(bx + 16.5, GROUND + 10.0, bx + 16.5, GROUND + 20.0, "#080b12", 0.6);
    }
    line_w(0.0, GROUND + 4.4, 160.0, GROUND + 4.4, "#090c14", 1.1);
    // Subtle drifting nocturnal rain streaks slanted with the Gotham wind.
    let slant = if wind_on { 5.5 } else { 0.8 };
    opacity(0.22);
    for i in 22 {
        let rx = ((i * 23.7 + t * (if wind_on { 48.0 } else { 8.0 })) % 176.0) - 8.0;
        let ry = ((i * 37.3 + t * 105.0) % 96.0) - 6.0;
        line_w(rx, ry, rx + slant, ry + 7.5, "#9ec2e8", 0.45);
    }
    opacity(1.0);
}

// The dramatic scalloped Arkham bat-cape, shaded by cloth compression, fold angle & moonlight rim.
fn draw_cape(mesh: bool) {
    // 1. Soft dark ambient drop-shadow cast onto the stone behind the cape.
    opacity(0.35);
    for r in (ROWS - 1) {
        for c in (COLS - 1) {
            let a = r * COLS + c;
            let b = a + 1;
            let d = a + COLS;
            let e = d + 1;
            quad(cx[a] + 1.4, cy[a] + 1.8, cx[b] + 1.4, cy[b] + 1.8, cx[e] + 1.4, cy[e] + 1.8, cx[d] + 1.4, cy[d] + 1.8, "#03050a");
        }
    }
    opacity(1.0);

    // 2. Smoothly shaded dark-indigo / obsidian bat-cloth patches.
    for r in (ROWS - 1) {
        for c in (COLS - 1) {
            let a = r * COLS + c;
            let b = a + 1;
            let d = a + COLS;
            let e = d + 1;
            // Rich nocturnal midnight-blue & slate-indigo bat-cloth rib panels so the billowing cape pops cleanly.
            let rib = c % 2 == 0;
            let lower = r >= 4;
            let base = if rib {
                if lower { "#1e2d52" } else { "#172340" }
            } else {
                if lower { "#273966" } else { "#1f2e54" }
            };
            quad(cx[a], cy[a], cx[b], cy[b], cx[e], cy[e], cx[d], cy[d], base);

            // Fold shadows (compressed cloth) & moonlight sheen (stretched/billowing ridges).
            let w0 = (across(r) + across(r + 1)) / 2.0;
            let rest = w0 * DROP;
            let area = abs((cx[b] - cx[a]) * (cy[d] - cy[a]) - (cx[d] - cx[a]) * (cy[b] - cy[a]));
            let ratio = area / rest;
            let tilt = (cx[d] - cx[a]) / max(DROP, 1.0);

            if ratio < 0.88 {
                opacity(min(0.65, (0.88 - ratio) * 1.45));
                quad(cx[a], cy[a], cx[b], cy[b], cx[e], cy[e], cx[d], cy[d], "#060914");
                opacity(1.0);
            } else if ratio > 1.04 {
                opacity(min(0.55, (ratio - 1.04) * 0.85));
                quad(cx[a], cy[a], cx[b], cy[b], cx[e], cy[e], cx[d], cy[d], "#6691d6");
                opacity(1.0);
            }
            // Pale moonlight grazing billowing folds.
            if abs(tilt) > 0.18 {
                opacity(min(0.45, (abs(tilt) - 0.18) * 0.42));
                quad(cx[a], cy[a], cx[b], cy[b], cx[e], cy[e], cx[d], cy[d], "#b0d4ff");
                opacity(1.0);
            }
        }
    }

    // 3. Dramatic pointed bat-wing scallops along the bottom hem!
    let bot_row = (ROWS - 1) * COLS;
    for c in (COLS - 1) {
        let a = bot_row + c;
        let b = a + 1;
        let pa = a - COLS;
        let pb = b - COLS;
        // Extend bat-wing points along the cloth's hanging tangent.
        let vx = ((cx[a] - cx[pa]) + (cx[b] - cx[pb])) * 0.5;
        let vy = ((cy[a] - cy[pa]) + (cy[b] - cy[pb])) * 0.5;
        let vlen = max(hypot(vx, vy), 0.1);
        let tip_scale = if c % 2 == 0 { 4.2 } else { 2.8 };
        let tx = (cx[a] + cx[b]) * 0.5 + vx / vlen * tip_scale;
        let ty = min(GROUND - 0.3, (cy[a] + cy[b]) * 0.5 + vy / vlen * tip_scale);
        tri(cx[a], cy[a], cx[b], cy[b], tx, ty, if c % 2 == 0 { "#182442" } else { "#22335c" });
        // Crisp moonlight silver-blue highlight edging the scalloped hem.
        opacity(0.88);
        line_w(cx[a], cy[a], tx, ty, "#98c2ff", 0.7);
        line_w(tx, ty, cx[b], cy[b], "#6c98db", 0.65);
        opacity(1.0);
    }

    // 4. Structured bat-wing vertical rib lines & bright moonlight outer edge rim.
    opacity(0.82);
    for c in COLS {
        if c == 0 || c == COLS - 1 || c % 2 == 0 {
            for r in (ROWS - 1) {
                let i = r * COLS + c;
                let col = if c == 0 || c == COLS - 1 { "#b5d6ff" } else { "#425c96" };
                let lw = if c == 0 || c == COLS - 1 { 1.05 } else { 0.55 };
                line_w(cx[i], cy[i], cx[i + COLS], cy[i + COLS], col, lw);
            }
        }
    }
    opacity(1.0);

    // 5. Optional Verlet constraint mesh overlay.
    if mesh {
        opacity(0.82);
        for r in ROWS {
            for c in COLS {
                let i = r * COLS + c;
                if c + 1 < COLS { line_w(cx[i], cy[i], cx[i + 1], cy[i + 1], "#7ef2ff", 0.45); }
                if r + 1 < ROWS { line_w(cx[i], cy[i], cx[i + COLS], cy[i + COLS], "#7ef2ff", 0.45); }
            }
        }
        opacity(1.0);
        for i in COUNT {
            let pinned = i < COLS;
            ell(cx[i], cy[i], if pinned { 1.15 } else { 0.75 }, if pinned { 1.15 } else { 0.75 }, if pinned { "#ffd447" } else { "#d8f8ff" });
        }
    }
}

fn draw_figure() {
    let b = w.body;
    let running = b.ground && abs(b.vx) > 4.0;
    let bob = if running { abs(sin(sim_time() * abs(b.vx) * 0.16)) * 1.4 } else { sin(sim_time() * 2.2) * 0.25 };
    let lean = clamp(b.vx * 0.0022, -0.14, 0.14);

    // Grounded contact shadow on the wet stone parapet (shrinks during jump).
    let height = max(0.0, GROUND - b.y);
    let sh_scale = clamp(1.0 - height / 45.0, 0.35, 1.0);
    opacity(0.6 * sh_scale);
    ell(b.x, GROUND + 0.6, 12.0 * sh_scale, 2.2 * sh_scale, "#04060c");
    opacity(1.0);

    // Subtle cool moonlight rim halo behind Batman's silhouette so he pops from the dark Gotham skyline.
    additive(true);
    opacity(0.28);
    radial_glow(b.x, b.y - 26.0, 22.0, "#7eb0f5", "#00000000");
    additive(false);
    opacity(1.0);

    // Render studio-grade Arkham vigilante sprite perched firmly on the parapet (natural aspect 0.375).
    let sh = 50.0;
    let sw = sh * 0.51;
    draw_frame("sprites/nightwatch.webp", 0.0, 0.0, 1.0, 1.0, b.x - sw * 0.5, b.y - 47.4 - bob, sw, sh, b.facing < 0, lean);

    // Mantle clasp anchoring the cape neatly across Batman's shoulders.
    line_w(b.x - 5.4, b.y - SHOULDERS + 0.6, b.x + 5.4, b.y - SHOULDERS + 0.6, "#161d2e", 1.6);
    line_w(b.x - 4.8, b.y - SHOULDERS + 0.2, b.x + 4.8, b.y - SHOULDERS + 0.2, "#6c8ec4", 0.55);
}

export "cloth-cape" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    rounds = clamp(number_control("rounds", 8) as i64, 1, 20);
    wind_on = toggle("wind");
    let mesh = toggle("mesh");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; reset_cape(); }
    for i in steps {
        step(tick(replay()));
    }

    // Nocturnal Gotham rooftop skyline.
    grad_rect(0.0, 0.0, 160.0, 100.0, "#080c16", "#162033");
    draw_image("bg/gotham-roof.webp", 0.0, 0.0, 160.0, 100.0);

    // Subtle moonlit atmospheric glow in upper sky.
    additive(true);
    opacity(0.24);
    radial_glow(52.0, 15.0, 32.0, "#9bc4ff", "#00000000");
    additive(false);
    opacity(1.0);

    draw_parapet(time);
    draw_cape(mesh);
    draw_figure();
}
