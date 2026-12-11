namespace truss_bridge_lesson;
import stage;
import std;
import math;

// A truss bridge is joints and beams. A beam is a spring between two joints: when the joints
// are further apart than the beam's own length it pulls them together (tension), and when
// they are closer it pushes them apart (compression). Its stress is how far it is stretched
// or squeezed, as a fraction of its length. Colour the beam by that number, and when it goes
// past the beam's limit, snap it. Whatever it was holding up is now held by the rest.

let STEP = 1.0 / 600.0;  // springs this stiff need small steps
let LOOP = 18.0;
let LEFT = 36.0;         // the cliffs: the bridge spans from x = 36 to x = 124
let DECK = 62.0;
let TOP = 46.0;
let PANEL = 11.0;
let NODES = 16;
let MAXB = 32;
let STIFF = 90000.0;     // force for a beam stretched by its whole length
let MASS = 1.0;
let GRAV = 120.0;
let LIMIT = 0.075;       // a beam snaps when stretched or squeezed by this fraction of its length
let TRUCK = 2400.0;      // the weight of the truck, in force units
let SPEED = 14.0;        // how fast the truck drives

var nx: f64[16] = [0.0; 16];
var ny: f64[16] = [0.0; 16];
var vx: f64[16] = [0.0; 16];
var vy: f64[16] = [0.0; 16];
var fx: f64[16] = [0.0; 16];
var fy: f64[16] = [0.0; 16];
var fixed: u8[16] = [0; 16];

var ba: i64[32] = [0; 32];
var bb: i64[32] = [0; 32];
var rest: f64[32] = [0.0; 32];
var alive: u8[32] = [0; 32];
var strain: f64[32] = [0.0; 32];
var beams = 0;

var tick = 0;
var ready = false;
var last_strong = true;
var load = 1.0;
var truck_fall = false;
var truck_y = 0.0;
var truck_vy = 0.0;
var truck_x = 0.0;

fn add_beam(a: i64, b: i64) {
    ba[beams] = a;
    bb[beams] = b;
    rest[beams] = hypot(nx[a] - nx[b], ny[a] - ny[b]);
    alive[beams] = 1;
    beams += 1;
}

// Joints 0 to 8 run along the road, 9 to 15 along the top. Joint 8 + i is the one above road joint i.
fn build(strong: bool) {
    for i in 9 {
        nx[i] = LEFT + PANEL * i;
        ny[i] = DECK;
        fixed[i] = if i == 0 || i == 8 { 1 } else { 0 };
    }
    for i in 1..8 {
        nx[8 + i] = LEFT + PANEL * i;
        ny[8 + i] = TOP;
        fixed[8 + i] = 0;
    }
    for i in NODES {
        vx[i] = 0.0;
        vy[i] = 0.0;
    }
    beams = 0;
    // The road, the top, and the posts between them.
    for i in 8 { add_beam(i, i + 1); }
    for i in 1..7 { add_beam(8 + i, 9 + i); }
    for i in 1..8 { add_beam(i, 8 + i); }
    // The ends lean in to the first top joints.
    add_beam(0, 9);
    add_beam(8, 15);
    // Diagonals, leaning toward the middle. These are what keep a bridge from folding sideways.
    add_beam(9, 2);
    add_beam(10, 3);
    add_beam(15, 6);
    add_beam(14, 5);
    add_beam(11, 4);
    if strong { add_beam(13, 4); }
    tick = 0;
    truck_fall = false;
    truck_y = 0.0;
    truck_vy = 0.0;
}

fn truck_at(t: f64) -> f64 { return 12.0 + SPEED * (t - 1.0); }

// Height of the road at x, from the joints along it.
fn road_y(x: f64) -> f64 {
    let f = clamp((x - LEFT) / PANEL, 0.0, 7.999);
    let k = floor(f) as i64;
    let u = f - k;
    return ny[k] * (1.0 - u) + ny[k + 1] * u;
}

fn step_world(t: f64) {
    for i in NODES {
        fx[i] = 0.0;
        fy[i] = MASS * GRAV;
    }
    // The truck presses on the two road joints under it, more on the nearer one.
    let tx = truck_at(t);
    truck_x = tx;
    if !truck_fall && tx > LEFT && tx < LEFT + 8 * PANEL {
        let f = (tx - LEFT) / PANEL;
        let k = floor(f) as i64;
        let u = f - k;
        // The truck falls once the road beneath it has snapped.
        var road_ok = false;
        for b in beams {
            if alive[b] == 1 && ba[b] == k && bb[b] == k + 1 { road_ok = true; }
        }
        if road_ok {
            fy[k] = fy[k] + TRUCK * load * (1.0 - u);
            fy[k + 1] = fy[k + 1] + TRUCK * load * u;
            truck_y = road_y(tx);
        } else {
            truck_fall = true;
            truck_vy = 0.0;
        }
    }
    if truck_fall {
        truck_vy += GRAV * STEP;
        truck_y += truck_vy * STEP;
    }
    // Every beam: pull or push its two joints, and soak up some of their motion along the beam.
    for b in beams {
        if alive[b] == 0 { continue; }
        let a = ba[b];
        let c = bb[b];
        let dx = nx[c] - nx[a];
        let dy = ny[c] - ny[a];
        let len = max(hypot(dx, dy), 0.0001);
        let s = (len - rest[b]) / rest[b];
        strain[b] = s;
        if abs(s) > LIMIT {
            alive[b] = 0;
            continue;
        }
        let ux = dx / len;
        let uy = dy / len;
        let along = (vx[c] - vx[a]) * ux + (vy[c] - vy[a]) * uy;
        let force = STIFF * s + 60.0 * along;
        fx[a] = fx[a] + ux * force;
        fy[a] = fy[a] + uy * force;
        fx[c] = fx[c] - ux * force;
        fy[c] = fy[c] - uy * force;
    }
    for i in NODES {
        if fixed[i] == 1 { continue; }
        vx[i] = (vx[i] + fx[i] / MASS * STEP) * 0.998;
        vy[i] = (vy[i] + fy[i] / MASS * STEP) * 0.998;
        nx[i] = nx[i] + vx[i] * STEP;
        ny[i] = ny[i] + vy[i] * STEP;
    }
    tick += 1;
}

// ---- Poly Bridge Visuals ----

fn beam_quad(x0: f64, y0: f64, x1: f64, y1: f64, half: f64, color: const u8[:]) {
    let dx = x1 - x0;
    let dy = y1 - y0;
    let len = max(hypot(dx, dy), 0.0001);
    let ox = -dy / len * half;
    let oy = dx / len * half;
    quad(x0 + ox, y0 + oy, x1 + ox, y1 + oy, x1 - ox, y1 - oy, x0 - ox, y0 - oy, color);
}

// Vivid Poly Bridge stress ramp: emerald (safe) -> gold (loaded) -> crimson (near snap!).
fn stress_color(u: f64) -> const u8[:] {
    if u < 0.25 { return "#2ee67a"; }
    if u < 0.45 { return "#82ee4a"; }
    if u < 0.65 { return "#ffd43b"; }
    if u < 0.82 { return "#ff7b29"; }
    return "#ff2442";
}

fn draw_beams(colours: bool) {
    // Draw truss web members first, then the wooden road deck on top so joinery looks crisp.
    for pass in 2 {
        for b in beams {
            if alive[b] == 0 { continue; }
            let is_road = b < 8;
            if (pass == 0 && is_road) || (pass == 1 && !is_road) { continue; }
            let a = ba[b];
            let c = bb[b];
            let x0 = nx[a];
            let y0 = ny[a];
            let x1 = nx[c];
            let y1 = ny[c];

            if is_road {
                // Textured wooden road deck with dark steel underside & asphalt top strip.
                beam_quad(x0, y0 + 0.5, x1, y1 + 0.5, 2.0, "#242836");
                beam_quad(x0, y0, x1, y1, 1.55, "#8f5e38");
                beam_quad(x0, y0 - 0.55, x1, y1 - 0.55, 0.72, "#3f4654");
                // Crisp yellow dashed lane line on the deck.
                line_w(x0, y0 - 0.55, x1, y1 - 0.55, "#ffd95e", 0.35, 1.6, 1.6);
            } else {
                // Beveled timber/steel Poly Bridge truss member.
                beam_quad(x0, y0, x1, y1, 1.35, "#2d2118");
                beam_quad(x0, y0, x1, y1, 0.92, "#cfa063");
                line_w(x0, y0 - 0.25, x1, y1 - 0.25, "#f5d7a3", 0.35);
            }

            if colours {
                let u = clamp(abs(strain[b]) / (LIMIT * 0.92), 0.0, 1.0);
                let sc = stress_color(u);
                // Vivid translucent stress tint over every active member.
                opacity(0.32 + 0.68 * u);
                beam_quad(x0, y0, x1, y1, if is_road { 1.6 } else { 1.05 }, sc);
                if u > 0.62 {
                    // Glowing warning bloom as member approaches breaking limit!
                    additive(true);
                    opacity(0.55 * (u - 0.55));
                    beam_quad(x0, y0, x1, y1, if is_road { 2.5 } else { 1.85 }, sc);
                    additive(false);
                }
                opacity(1.0);
            }
        }
    }

    // Dark bolted steel joint pins (with red-collared fixed cliff anchor shoes at joints 0 & 8).
    for i in NODES {
        if i >= 9 || i == 0 || i == 8 || ny[i] < 150.0 {
            let x = nx[i];
            let y = ny[i];
            if fixed[i] == 1 {
                ell(x, y, 2.7, 2.7, "#161a26");
                ell(x, y, 2.0, 2.0, "#e63946");
                ell(x, y, 0.95, 0.95, "#edf2ff");
            } else {
                ell(x, y, 2.1, 2.1, "#141824");
                ell(x, y, 1.45, 1.45, "#596882");
                ell(x - 0.3, y - 0.3, 0.55, 0.55, "#d8e4f7");
            }
        }
    }
}

fn draw_truck() {
    let x = truck_x;
    if x < -18.0 || x > 178.0 { return; }
    var y = 0.0;
    var angle = 0.0;
    if x > LEFT && x < LEFT + 8.0 * PANEL && !truck_fall {
        y = road_y(x);
        let f = clamp((x - LEFT) / PANEL, 0.0, 7.999);
        let k = floor(f) as i64;
        angle = atan2(ny[k + 1] - ny[k], nx[k + 1] - nx[k]);
    } else if truck_fall {
        y = truck_y;
        angle = 0.55 * min(1.0, truck_vy / 75.0);
    } else {
        y = DECK;
    }

    save();
    translate(x, y - 1.6);
    rotate(angle);

    // Subtle wheel shadow on the road deck.
    opacity(0.32);
    ell(0.0, 1.2, 8.8, 1.3, "#090c14");
    opacity(1.0);

    // Dark undercarriage chassis & silver exhaust pipe.
    rect(-8.2, -2.2, 16.2, 1.6, "#1f2433");
    rect(1.4, -8.5, 0.9, 6.2, "#9aa8bf");

    // Crisp red cargo box trailer with corrugated panels & trim.
    round_rect(-8.8, -10.0, 10.6, 8.0, 0.9, "#1c1218");
    round_rect(-8.4, -9.6, 9.8, 7.2, 0.6, "#d92b3a");
    rect(-8.4, -9.6, 9.8, 1.4, "#ff5c6a");
    rect(-8.4, -3.6, 9.8, 1.2, "#9e1925");
    // Corrugated cargo wall ribs & crisp white racing stripe.
    for r in 4 {
        line_w(-6.8 + r * 2.3, -8.0, -6.8 + r * 2.3, -3.8, "#b01e2c", 0.6);
    }
    rect(-8.4, -5.6, 9.8, 0.9, "#f5f7ff");

    // Detailed red truck cab, sloped sky-reflective windshield & chrome bumper.
    round_rect(2.0, -8.0, 6.2, 6.0, 1.0, "#1c1218");
    round_rect(2.3, -7.6, 5.5, 5.2, 0.7, "#eb3646");
    rect(2.3, -7.6, 4.6, 1.1, "#ff7884");
    // Windshield glass with diagonal glare.
    quad(4.2, -7.1, 6.7, -7.1, 7.3, -4.8, 4.2, -4.8, "#9ee6ff");
    line_w(4.8, -6.9, 6.2, -5.0, "#ffffff", 0.65);
    // Chrome front grille, bumper & bright headlight.
    rect(7.3, -4.3, 0.8, 2.0, "#dce6f5");
    rect(7.4, -2.5, 1.2, 1.1, "#c8d4e8");
    ell(7.9, -3.8, 0.75, 0.65, "#fff4a8");

    // Spinning rubber tires with bright alloy rims.
    let spin = x * 0.42;
    let wx_list = [-4.8, 5.0];
    for i in 2 {
        let wx = wx_list[i];
        ell(wx, -0.5, 2.4, 2.4, "#151824");
        ell(wx, -0.5, 1.25, 1.25, "#c4d0e6");
        ell(wx, -0.5, 0.5, 0.5, "#3a4259");
        line_w(wx + cos(spin) * 1.0, -0.5 + sin(spin) * 1.0, wx - cos(spin) * 1.0, -0.5 - sin(spin) * 1.0, "#5c6882", 0.45);
    }
    restore();

    // River splash if the truck plunges into the gorge water!
    if truck_fall && y > 82.0 && y < 104.0 {
        let su = clamp((y - 82.0) / 22.0, 0.0, 1.0);
        opacity(1.0 - su);
        ell(x, 87.0, 5.0 + su * 14.0, 2.2 + su * 2.0, "#e2f8ff");
        ring_w(x, 88.0, 3.0 + su * 15.0, "#ffffff", 0.9);
        opacity(1.0);
    }
}

fn draw_abutments() {
    let right_x = LEFT + 8.0 * PANEL;
    // Left low-poly gorge bridge abutment & road approach aligned cleanly at y = DECK (62).
    quad(0.0, DECK, LEFT + 0.5, DECK, LEFT - 4.0, 100.0, 0.0, 100.0, "#687382");
    quad(0.0, DECK + 3.0, LEFT - 0.5, DECK + 3.0, LEFT - 4.0, 100.0, 0.0, 100.0, "#535d6b");
    tri(LEFT + 0.5, DECK, LEFT - 6.0, DECK + 12.0, LEFT - 2.0, 78.0, "#8c98a8");
    // Emerald grassy verge & wooden road barrier posts.
    rect(0.0, DECK + 1.8, LEFT - 0.5, 3.2, "#5cb83b");
    rect(0.0, DECK + 1.8, LEFT - 0.5, 1.1, "#8ae05a");
    // Asphalt road approach deck.
    rect(0.0, DECK - 1.4, LEFT + 0.5, 3.2, "#39404d");
    line_w(0.0, DECK - 0.2, LEFT - 1.0, DECK - 0.2, "#ffd95e", 0.45, 3.0, 2.5);
    line_w(0.0, DECK - 1.4, LEFT + 0.5, DECK - 1.4, "#808c9e", 0.5);

    // Right low-poly gorge bridge abutment & road approach at x = 124, y = DECK (62).
    quad(right_x - 0.5, DECK, 160.0, DECK, 160.0, 100.0, right_x + 4.0, 100.0, "#5c6675");
    quad(right_x + 0.5, DECK + 3.0, 160.0, DECK + 3.0, 160.0, 100.0, right_x + 4.0, 100.0, "#495261");
    tri(right_x - 0.5, DECK, right_x + 6.0, DECK + 12.0, right_x + 2.0, 78.0, "#7c8899");
    rect(right_x + 0.5, DECK + 1.8, 160.0 - right_x, 3.2, "#52a834");
    rect(right_x + 0.5, DECK + 1.8, 160.0 - right_x, 1.1, "#82d656");
    rect(right_x - 0.5, DECK - 1.4, 160.5 - right_x, 3.2, "#39404d");
    line_w(right_x + 1.0, DECK - 0.2, 160.0, DECK - 0.2, "#ffd95e", 0.45, 3.0, 2.5);
    line_w(right_x - 0.5, DECK - 1.4, 160.0, DECK - 1.4, "#808c9e", 0.5);
}

fn draw_scene(colours: bool, strong: bool, time: f64) {
    // Bright sunlit Poly Bridge daytime river gorge backdrop.
    grad_rect(0.0, 0.0, 160.0, 100.0, "#7ec8f2", "#d8f2ff");
    draw_image("bg/poly-bridge-gorge.webp", 0.0, 0.0, 160.0, 100.0);

    // Animated glints on the turquoise river flowing through the gorge.
    for k in 5 {
        let sx = 62.0 + ((k * 13.0 + sin(time * 1.4 + k) * 5.0) % 36.0);
        let sy = 84.0 + k * 2.8;
        opacity(0.45 + 0.35 * sin(time * 3.5 + k * 1.9));
        line_w(sx, sy, sx + 5.5, sy, "#ffffff", 0.65);
    }
    opacity(1.0);

    draw_abutments();
    draw_beams(colours);
    draw_truck();

    // Clean top-left HUD pill: Stress Legend + Load readout.
    opacity(0.82);
    round_rect(3.0, 3.0, 56.0, if colours { 15.5 } else { 9.5 }, 1.8, "#0f1726");
    opacity(1.0);
    box(3.0, 3.0, 56.0, if colours { 15.5 } else { 9.5 }, "#6c84a8");
    label("LOAD", 6.0, 5.4, "#b8cbe6", 3.6);
    label_number(load, 1, 24.5, 5.4, "#ffe26a", 3.8);
    label(if strong { "BRACED" } else { "WEAK" }, 56.0, 5.4, if strong { "#5effa8" } else { "#ff707d" }, 3.6, 2);
    if colours {
        label("STRESS", 6.0, 12.2, "#9cb2d4", 3.1);
        grad_rect(26.0, 12.5, 15.0, 2.8, "#2ee67a", "#ffd43b", true);
        grad_rect(41.0, 12.5, 15.0, 2.8, "#ffd43b", "#ff2442", true);
        box(26.0, 12.5, 30.0, 2.8, "#dce8ff");
    }
}

export "truss-bridge" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    load = number_control("load", 1.0);
    let strong = toggle("braced");
    let colours = toggle("stress");
    if !ready || strong != last_strong {
        build(strong);
        ready = true;
        last_strong = strong;
    }

    // Follow the timeline: start over when it loops or jumps back, and catch up when it jumps ahead.
    let target = time % LOOP;
    if target < tick * STEP - 0.05 { build(strong); }
    let behind = floor((target - tick * STEP) / STEP) as i64;
    let cap = if dt == 0 { 9000 } else { 200 };
    for n in min(behind, cap) { step_world(tick * STEP); }

    draw_scene(colours, strong, time);
}
