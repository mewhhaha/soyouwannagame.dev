namespace drift_boost_lesson;
import stage;
import kit;
import std;
import math;

// A kart that charges a mini-turbo while it drifts. Holding the drift button through a corner
// fills a charge meter. The meter has stages, and the sparks change colour as each one is
// reached. Letting go gives a burst of speed that is longer for a higher stage.

let LOOP = 22.0;
let VIEW = 2.3;          // zoom of the follow camera
let HALF = 13.0;         // half the road width
let CRUISE = 76.0;
let BOOSTED = 118.0;
let PER = 11;            // curve points between two corners
let N = 143;             // points on the track centre line (13 corners)

// Charge needed for each stage, in seconds of drifting at charge speed 1.
let STAGE_AT = [0.0, 0.5, 1.1, 1.8];
// How long the burst lasts after releasing at each stage.
let BURST = [0.0, 0.6, 1.1, 1.7];
let SPARK_COLOUR = ["#fff4cc", "#38b6ff", "#ff8c1a", "#d252ff"];
let SPARK_GLOW = ["rgba(255,244,200,0.45)", "rgba(56,182,255,0.65)", "rgba(255,140,26,0.72)", "rgba(210,82,255,0.78)"];

// The track: a closed loop through these points, smoothed with a Catmull-Rom curve.
let CORNERS = [
    -2.0, 0.0, 100.0, -10.0, 190.0, 10.0, 232.0, 70.0, 190.0, 130.0, 112.0, 138.0, 82.0, 178.0,
    112.0, 224.0, 62.0, 262.0, -20.0, 242.0, -52.0, 182.0, -42.0, 110.0, -30.0, 50.0,
];
var track_x: f64[143] = [0.0; 143];
var track_y: f64[143] = [0.0; 143];
var norm_x: f64[143] = [0.0; 143];   // which way is sideways at each point, length 1
var norm_y: f64[143] = [0.0; 143];
var built = false;

// Precomputed scenic wildflowers & cozy Mario Kart trees guaranteed outside the road.
struct Prop { x: f64 = 0, y: f64 = 0, r: f64 = 0, kind: i64 = 0 }
var props: Prop[96] = [Prop {}; 96];
var prop_n = 0;

struct Kart {
    x: f64 = 0, y: f64 = 0, heading: f64 = 0, speed: f64 = 70,
    drift: f64 = 0,          // 0 = driving, -1 or 1 = drifting to that side
    charge: f64 = 0,         // seconds of drifting, scaled by charge speed
    burst: f64 = 0,          // seconds of boost left
    spin: f64 = 0,           // how far the body is turned out of line with the path
    spawn: i64 = 0,
}
var k = Kart {};
var near = 0;                // index of the closest track point

struct Spark { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, life: f64 = 0, colour: i64 = 0 }
var sparks: Spark[72] = [Spark {}; 72];
var next_spark = 0;

// Passive visual rubber drift skidmarks (2 rear wheels x 128 points)
var skid_x: f64[256] = [0.0; 256];
var skid_y: f64[256] = [0.0; 256];
var skid_born: f64[256] = [-1.0; 256];

fn noise(n: i64) -> f64 {
    let s = sin(n * 12.9898 + 4.1414) * 43758.5453;
    return s - floor(s);
}

fn catmull(a: f64, b: f64, c: f64, d: f64, t: f64) -> f64 {
    return 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t * t * t);
}

fn min_track_dist(x: f64, y: f64) -> f64 {
    var best = 1.0e9;
    for i in N {
        let d = hypot(track_x[i] - x, track_y[i] - y);
        if d < best { best = d; }
    }
    return best;
}

fn build_track() {
    let corners = 13;
    var n = 0;
    for i in corners {
        for j in PER {
            if n < N {
                let t = j as f64 / PER;
                let p0 = (i + corners - 1) % corners;
                let p1 = i;
                let p2 = (i + 1) % corners;
                let p3 = (i + 2) % corners;
                track_x[n] = catmull(CORNERS[p0 * 2], CORNERS[p1 * 2], CORNERS[p2 * 2], CORNERS[p3 * 2], t);
                track_y[n] = catmull(CORNERS[p0 * 2 + 1], CORNERS[p1 * 2 + 1], CORNERS[p2 * 2 + 1], CORNERS[p3 * 2 + 1], t);
                n += 1;
            }
        }
    }
    // Sideways at each point comes from its two neighbours, so the road has no gaps in a bend.
    for i in N {
        let dx = track_x[(i + 1) % N] - track_x[(i + N - 1) % N];
        let dy = track_y[(i + 1) % N] - track_y[(i + N - 1) % N];
        let len = hypot(dx, dy);
        norm_x[i] = -dy / len;
        norm_y[i] = dx / len;
    }
    // Scatter sunlit Mario Kart wildflowers & trees safely away from the circuit curbs
    prop_n = 0;
    for idx in 220 {
        if prop_n >= 96 { break; }
        let px = -85.0 + noise(idx * 7 + 1) * 355.0;
        let py = -45.0 + noise(idx * 7 + 2) * 345.0;
        let d = min_track_dist(px, py);
        let is_tree = idx % 4 == 0;
        if is_tree && d > HALF + 10.5 {
            props[prop_n] = Prop { px, py, 4.2 + noise(idx * 7 + 3) * 2.4, 0 };
            prop_n += 1;
        } else if !is_tree && d > HALF + 4.8 {
            props[prop_n] = Prop { px, py, 1.0 + noise(idx * 7 + 4) * 0.6, 1 + (idx % 3) };
            prop_n += 1;
        }
    }
    built = true;
}

fn start_over() {
    k = Kart { x: track_x[0], y: track_y[0] };
    k.heading = atan2(track_y[3] - track_y[0], track_x[3] - track_x[0]);
    near = 0;
    for i in 72 { sparks[i] = Spark {}; }
    for i in 256 { skid_born[i] = -1.0; }
}

fn stage_of(charge: f64) -> i64 {
    var s = 0;
    for i in 4 {
        if charge >= STAGE_AT[i] && i > 0 { s = i; }
    }
    return s;
}

// The angle between where the kart points and the track point `ahead` steps further on.
fn bend_to(ahead: i64) -> f64 {
    let i = (near + ahead) % N;
    return angle_delta(k.heading, atan2(track_y[i] - k.y, track_x[i] - k.x));
}

// The autopilot: steer at a point on the track a little ahead. Hold the drift button when a bend
// is coming, and let go once it has gone by.
fn autopilot() -> Input {
    let aim = bend_to(4);
    var steer = clamp(aim * 2.6, -1.0, 1.0);
    let bend = bend_to(11);
    var hold = false;
    if k.drift == 0 {
        if abs(bend) > 0.5 && k.speed > 40 {
            hold = true;
            steer = (if bend > 0 { 1.0 } else { -1.0 }) * max(abs(steer), 0.5);
        }
    } else {
        hold = bend * k.drift > 0.12;
    }
    return Input { x: steer, jump: hold };
}

fn burst_sparks(x: f64, y: f64, vx: f64, vy: f64, colour: i64, life: f64) {
    sparks[next_spark] = Spark { x, y, vx, vy, life, colour };
    next_spark = (next_spark + 1) % 72;
}

fn step(ctrl: Pad, boost_on: bool, rate: f64) {
    // Start a drift: the button plus a steering direction.
    if ctrl.jump && k.drift == 0 && abs(ctrl.x) > 0.25 && k.speed > 40 {
        k.drift = if ctrl.x > 0 { 1.0 } else { -1.0 };
        k.charge = 0;
    }
    // Let go: the stage reached decides how long the burst lasts.
    if k.drift != 0 && !ctrl.jump {
        if boost_on {
            let got = stage_of(k.charge);
            if got > 0 { k.burst = BURST[got]; }
        }
        k.drift = 0;
        k.charge = 0;
    }

    // Steering. A drift turns at its own rate, and steering into the bend tightens it.
    var turn = ctrl.x * 1.9;
    if k.drift != 0 {
        turn = k.drift * (1.5 + 0.8 * ctrl.x * k.drift);
        k.charge += STEP * rate;
    }
    k.heading += turn * STEP;
    k.spin = approach(k.spin, k.drift * 0.45, 3.0 * STEP);

    // Speed eases toward cruising, or toward the boosted speed while the burst lasts.
    var want = CRUISE;
    if k.burst > 0 {
        want = BOOSTED;
        k.burst -= STEP;
    }
    k.speed = approach(k.speed, want, (if want > k.speed { 150.0 } else { 40.0 }) * STEP);
    k.x += cos(k.heading) * k.speed * STEP;
    k.y += sin(k.heading) * k.speed * STEP;

    // Closest point on the track, and a wall at the edge of the road.
    var best = 1.0e9;
    for i in N {
        let d = hypot(track_x[i] - k.x, track_y[i] - k.y);
        if d < best { best = d; near = i; }
    }
    if best > HALF - 2 {
        let push = (best - (HALF - 2)) / best;
        k.x += (track_x[near] - k.x) * push;
        k.y += (track_y[near] - k.y) * push;
        k.speed = max(k.speed * 0.985, 50.0);
    }

    // Sparks from both rear wheels while drifting, in the colour of the stage reached.
    k.spawn += 1;
    let back_x = -cos(k.heading);
    let back_y = -sin(k.heading);
    let body_ang = k.heading + k.spin;
    let bbx = -cos(body_ang);
    let bby = -sin(body_ang);

    // Record rubber drift skidmarks passively for both rear tires
    if k.spawn % 2 == 0 {
        for side in 2 {
            let s = if side == 0 { -1.0 } else { 1.0 };
            let idx = (k.spawn / 2) % 128 + side * 128;
            skid_x[idx] = k.x + bbx * 3.1 - bby * s * 2.5;
            skid_y[idx] = k.y + bby * 3.1 + bbx * s * 2.5;
            skid_born[idx] = if k.drift != 0 { sim_time() } else { -1.0 };
        }
    }

    if k.drift != 0 && k.spawn % 2 == 0 {
        let colour = stage_of(k.charge);
        for side in 2 {
            let s = (if side == 0 { -1.0 } else { 1.0 });
            let jitter = noise(k.spawn * 2 + side);
            let wx = k.x + bbx * 3.2 - bby * s * 2.5;
            let wy = k.y + bby * 3.2 + bbx * s * 2.5;
            // Sparks fly out sideways on the outside of the bend, and a little backward.
            let out = -k.drift * 0.65 + (jitter - 0.5) * 0.85;
            let vx = back_x * (16 + 24 * jitter) - back_y * out * 32;
            let vy = back_y * (16 + 24 * jitter) + back_x * out * 32;
            burst_sparks(wx, wy, vx, vy, colour, 0.25 + 0.22 * noise(k.spawn * 3 + side));
        }
    }
    // Flames from the exhaust during the burst.
    if k.burst > 0 && k.spawn % 2 == 0 {
        let jitter = noise(k.spawn + 7);
        burst_sparks(k.x + bbx * 4.5, k.y + bby * 4.5, bbx * (52 + 32 * jitter), bby * (52 + 32 * jitter), 4, 0.22);
    }
    for i in 72 {
        var p = sparks[i];
        if p.life > 0 {
            p.x += p.vx * STEP;
            p.y += p.vy * STEP;
            p.vx *= 0.97;
            p.vy *= 0.97;
            p.life -= STEP;
            sparks[i] = p;
        }
    }
}

fn draw_meadow(cx: f64, cy: f64) {
    // World-space mowed sunlit Mario Kart lawn stripes
    let band = 14.0;
    let base_s = floor((cx + cy) / (band * 2.0)) * (band * 2.0);
    for m in -6..7 {
        let off = base_s + (m as f64) * band * 2.0;
        let x0 = cx - 90.0;
        let x1 = cx + 90.0;
        let y0 = off - x0;
        let y1 = off - x1;
        quad(x0, y0, x1, y1, x1, y1 + band, x0, y0 + band, "#56bd4b");
    }

    // Wildflowers & stylized Mario Kart trees outside the circuit
    for i in prop_n {
        let p = props[i];
        if abs(p.x - cx) < 60.0 && abs(p.y - cy) < 42.0 {
            if p.kind == 0 {
                // Cozy round sunlit Mario Kart tree with soft shadow
                ell(p.x + 1.4, p.y + 1.6, p.r * 1.05, p.r * 0.92, "rgba(22,52,24,0.32)");
                ell(p.x, p.y, p.r, p.r, "#1f7530");
                ell(p.x - p.r * 0.22, p.y - p.r * 0.22, p.r * 0.72, p.r * 0.72, "#39a841");
                ell(p.x - p.r * 0.34, p.y - p.r * 0.34, p.r * 0.38, p.r * 0.38, "#7ce05e");
            } else {
                // Vibrant wildflower cluster
                let petal = if p.kind == 1 { "#fffdf5" } else if p.kind == 2 { "#ffd647" } else { "#ff7aa8" };
                ell(p.x, p.y, p.r * 1.15, p.r * 1.15, petal);
                ell(p.x, p.y, p.r * 0.45, p.r * 0.45, if p.kind == 2 { "#ff7b24" } else { "#ffd447" });
            }
        }
    }
}

fn draw_road(cx: f64, cy: f64) {
    // Pass 1: warm gravel/dirt verge shoulder beneath the curbs
    for i in N {
        let j = (i + 1) % N;
        if abs(track_x[i] - cx) < 90 && abs(track_y[i] - cy) < 60 {
            let ax = track_x[i]; let ay = track_y[i];
            let bx = track_x[j]; let by = track_y[j];
            let sx = norm_x[i] * (HALF + 1.6); let sy = norm_y[i] * (HALF + 1.6);
            let tx = norm_x[j] * (HALF + 1.6); let ty = norm_y[j] * (HALF + 1.6);
            quad(ax - sx, ay - sy, ax + sx, ay + sy, bx + tx, by + ty, bx - tx, by - ty, "#c9b382");
        }
    }
    // Pass 2: textured dark asphalt, subtle sunlit center sheen, bold red/white curbs & dashed lane line
    for i in N {
        let j = (i + 1) % N;
        if abs(track_x[i] - cx) < 90 && abs(track_y[i] - cy) < 60 {
            let ax = track_x[i]; let ay = track_y[i];
            let bx = track_x[j]; let by = track_y[j];
            let nx = norm_x[i] * HALF; let ny = norm_y[i] * HALF;
            let mx2 = norm_x[j] * HALF; let my2 = norm_y[j] * HALF;
            let inx = norm_x[i] * (HALF - 3.6); let iny = norm_y[i] * (HALF - 3.6);
            let imx = norm_x[j] * (HALF - 3.6); let imy = norm_y[j] * (HALF - 3.6);
            let ex = norm_x[i] * 2.3; let ey = norm_y[i] * 2.3;
            let fx = norm_x[j] * 2.3; let fy = norm_y[j] * 2.3;

            // Main dark textured asphalt
            quad(ax - nx, ay - ny, ax + nx, ay + ny, bx + mx2, by + my2, bx - mx2, by - my2, "#323745");
            // Subtle sunlit mid-track asphalt sheen
            quad(ax - inx, ay - iny, ax + inx, ay + iny, bx + imx, by + imy, bx - imx, by - imy, "#3d4354");
            // Bold Mario Kart red-and-white striped curbs
            let kerb = if i % 2 == 0 { "#f7f8fc" } else { "#e63946" };
            quad(ax + nx, ay + ny, ax + nx - ex, ay + ny - ey, bx + mx2 - fx, by + my2 - fy, bx + mx2, by + my2, kerb);
            quad(ax - nx, ay - ny, ax - nx + ex, ay - ny + ey, bx - mx2 + fx, by - my2 + fy, bx - mx2, by - my2, kerb);
            // Crisp white track-limit pinstripes inside the curbs
            line_w(ax + nx - ex, ay + ny - ey, bx + mx2 - fx, by + my2 - fy, "rgba(255,255,255,0.62)", 0.45);
            line_w(ax - nx + ex, ay - ny + ey, bx - mx2 + fx, by - my2 + fy, "rgba(255,255,255,0.62)", 0.45);
            // Dashed center markings
            if i % 3 == 0 {
                line_w(ax, ay, (ax + bx) * 0.5, (ay + by) * 0.5, "rgba(255,244,210,0.45)", 0.65);
            }
        }
    }
    // Checkered Start/Finish line at segment 0
    if abs(track_x[0] - cx) < 85 && abs(track_y[0] - cy) < 55 {
        let ax = track_x[0]; let ay = track_y[0];
        let tx = track_x[1] - ax; let ty = track_y[1] - ay;
        let tl = max(hypot(tx, ty), 0.001);
        let fx = tx / tl; let fy = ty / tl;
        let nx = norm_x[0]; let ny = norm_y[0];
        for r in 10 {
            let s0 = -HALF + 2.3 + (r as f64) * ((HALF - 2.3) * 2.0 / 10.0);
            let s1 = s0 + ((HALF - 2.3) * 2.0 / 10.0);
            for c in 2 {
                let f0 = (c as f64) * 1.8 - 1.8;
                let f1 = f0 + 1.8;
                let col = if (r + c) % 2 == 0 { "#f7f8fc" } else { "#171923" };
                quad(
                    ax + nx * s0 + fx * f0, ay + ny * s0 + fy * f0,
                    ax + nx * s1 + fx * f0, ay + ny * s1 + fy * f0,
                    ax + nx * s1 + fx * f1, ay + ny * s1 + fy * f1,
                    ax + nx * s0 + fx * f1, ay + ny * s0 + fy * f1,
                    col
                );
            }
        }
    }
}

fn draw_skids() {
    for side in 2 {
        for n in 127 {
            let a = side * 128 + n;
            let b = a + 1;
            let age = sim_time() - skid_born[a];
            if skid_born[a] >= 0 && skid_born[b] >= skid_born[a] && age < 4.5 {
                opacity(0.68 * (1.0 - age / 4.5));
                line_w(skid_x[a], skid_y[a], skid_x[b], skid_y[b], "#14161f", 1.15);
            }
        }
    }
    opacity(1.0);
}

fn draw_kart() {
    let ang = k.heading + k.spin;
    let kw = 15.2;
    let kh = kw / 1.4491;

    // Blazing twin exhaust turbo jet plume during mini-turbo burst
    if k.burst > 0 {
        let bx = -cos(ang);
        let by = -sin(ang);
        let nx = -by;
        let ny = bx;
        let flick = 4.5 + 2.4 * sin(sim_time() * 48.0);
        additive(true);
        for side in 2 {
            let s = if side == 0 { -1.25 } else { 1.25 };
            let px = k.x + bx * 4.8 + nx * s;
            let py = k.y + by * 4.8 + ny * s;
            radial_glow(px + bx * 1.5, py + by * 1.5, 4.6, "rgba(255,175,45,0.8)", "rgba(255,90,10,0.0)");
            tri(px - nx * 0.9, py - ny * 0.9, px + nx * 0.9, py + ny * 0.9, px + bx * flick, py + by * flick, "#ff9a2e");
            tri(px - nx * 0.45, py - ny * 0.45, px + nx * 0.45, py + ny * 0.45, px + bx * (flick * 0.6), py + by * (flick * 0.6), "#fff8c4");
        }
        additive(false);
    }

    // Iconic red Mario Kart sprite rotating cleanly into the drift lean
    draw_frame("sprites/kart-red.webp", 0, 0, 1, 1, k.x - kw * 0.5, k.y - kh * 0.5, kw, kh, false, ang);

    // Vivid glowing rear-tire spark halo while charging a drift
    if k.drift != 0 {
        let got = stage_of(k.charge);
        let bx = -cos(ang);
        let by = -sin(ang);
        let nx = -by;
        let ny = bx;
        additive(true);
        for side in 2 {
            let s = if side == 0 { -2.5 } else { 2.5 };
            let wx = k.x + bx * 3.1 + nx * s;
            let wy = k.y + by * 3.1 + ny * s;
            let rad = 2.6 + (got as f64) * 1.2 + 0.5 * sin(sim_time() * 35.0);
            radial_glow(wx, wy, rad, SPARK_GLOW[got], "rgba(0,0,0,0)");
        }
        additive(false);
    }
}

export "drift-boost" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !built { build_track(); start_over(); }
    let boost_on = toggle("boost");
    let rate = number_control("rate", 1.0);
    let steps, reset = advance(time, dt, LOOP);
    if reset { start_over(); }
    for i in steps {
        step(tick(autopilot()), boost_on, rate);
    }

    // Lush sunlit meadow grass, then the world seen by the follow camera
    rect(0, 0, 160, 100, "#49ad40");
    let cx = k.x + cos(k.heading) * 10;
    let cy = k.y + sin(k.heading) * 10;
    save();
    translate(80, 50);
    scale(VIEW, VIEW);
    translate(-cx, -cy);
    draw_meadow(cx, cy);
    draw_road(cx, cy);
    draw_skids();
    draw_kart();

    // Vivid glowing blue -> orange -> purple mini-turbo spark fountains
    additive(true);
    for i in 72 {
        let p = sparks[i];
        if p.life > 0 {
            let a = min(1.0, p.life * 4.5);
            opacity(a);
            let is_flame = p.colour == 4;
            let col = if is_flame { "#ff8a2a" } else { SPARK_COLOUR[p.colour] };
            let glow_col = if is_flame { "rgba(255,140,40,0.7)" } else { SPARK_GLOW[p.colour] };
            let r = if is_flame { 2.3 } else { 1.4 + 0.48 * (p.colour as f64) };
            radial_glow(p.x, p.y, r * 2.0, glow_col, "rgba(0,0,0,0)");
            // Dynamic streaking spark tail
            line_w(p.x, p.y, p.x - p.vx * 0.045, p.y - p.vy * 0.045, col, r * 0.65);
            ell(p.x, p.y, r * 0.42, r * 0.42, "#ffffff");
        }
    }
    additive(false);
    opacity(1.0);
    restore();

    // Sleek Mario Kart mini-turbo drift charge gauge HUD
    let got = stage_of(k.charge);
    let top = STAGE_AT[3] * 1.1;
    let fill = if k.drift != 0 { min(k.charge / top, 1.0) } else { 0.0 };

    round_rect(41.0, 81.0, 78.0, 16.5, 4.0, "rgba(11,14,26,0.82)");
    // Stage status header
    if k.burst > 0 {
        label("MINI-TURBO!", 80.0, 82.8, "#ffd447", 4.4, 1);
    } else if k.drift != 0 {
        let tier = if got == 3 { "ULTRA DRIFT" } else if got == 2 { "SUPER DRIFT" } else if got == 1 { "MINI DRIFT" } else { "CHARGING..." };
        label(tier, 80.0, 82.8, SPARK_COLOUR[got], 4.2, 1);
    } else {
        label("DRIFT CHARGE", 80.0, 82.8, "#9aa5c4", 3.9, 1);
    }

    // Segmented charge trough & glowing fill bar
    round_rect(46.0, 89.5, 68.0, 5.4, 2.2, "#1c2236");
    if fill > 0.01 {
        let fw = max(3.0, 66.0 * fill);
        round_rect(47.0, 90.3, fw, 3.8, 1.5, SPARK_COLOUR[got]);
        opacity(0.42);
        round_rect(47.0, 90.3, fw, 1.5, 0.8, "#ffffff");
        opacity(1.0);
    }
    // Crisp stage threshold ticks colored Blue / Orange / Purple
    for i in 3 {
        let tx = 47.0 + 66.0 * STAGE_AT[i + 1] / top;
        rect(tx - 0.5, 89.2, 1.0, 6.0, "#0b0e1a");
        ell(tx, 95.3, 1.0, 1.0, SPARK_COLOUR[i + 1]);
    }
    signal_jump(clock.prev.jump);
}
