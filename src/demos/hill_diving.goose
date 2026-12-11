namespace hill_diving_lesson;
import stage;
import kit;
import std;
import math;

let GRAVITY = 130.0;
let DRAG = 0.12;
let MIN_SPEED = 22.0;     // never stall in a valley
let CAM = 46.0;           // where the creature stands on screen
let LOOP = 11.0;

// The hills: a smooth curve of height against x, with y pointing down.
fn hill(x: f64) -> f64 {
    return 68.0 - (10.0 + 5.0 * sin(x * 0.019)) * sin(x * 0.065 + 1.2) - 2.5 * sin(x * 0.17 + 0.6);
}
// Slope: positive means the ground goes down toward the right.
fn slope(x: f64) -> f64 { return (hill(x + 0.6) - hill(x - 0.6)) / 1.2; }

struct Spark { x: f64 = 0, y: f64 = 0, born: f64 = -9 }

struct Mover { x: f64 = 0, y: f64 = 0, vx: f64 = 45, vy: f64 = 0, grounded: bool = true }

struct World {
    me: Mover = Mover {},
    pace: Mover = Mover {},       // the same creature that never holds the button
    hold: bool = false,
    sparks: Spark[16] = [Spark {}; 16], head: i64 = 0, spark_clock: f64 = 0,
}
var w = World {};
var autopilot_good = true;

// Hold while the ground goes down, let go while it goes up. The wrong timing does the opposite.
fn replay(world: World) -> Input {
    let down = slope(world.me.x) > 0.03;
    return Input { jump: down == autopilot_good };
}

fn speed(m: Mover) -> f64 { return hypot(m.vx, m.vy); }

fn fly(m: Mover&, hold: bool, dive: f64) {
    // The whole trick: holding makes gravity stronger.
    let g = if hold { GRAVITY * dive } else { GRAVITY };
    m.vy += g * STEP;
    m.vx -= m.vx * DRAG * STEP;
    m.vy -= m.vy * DRAG * STEP;
    m.x += m.vx * STEP;
    m.y += m.vy * STEP;
    let ground = hill(m.x);
    if m.y >= ground {
        // On the ground the creature keeps its speed but turns to follow the slope.
        // Pulled harder into a downhill it gains speed; on an uphill the strong gravity would take it away.
        let s = slope(m.x);
        let len = sqrt(1.0 + s * s);
        let along = max(MIN_SPEED, (m.vx + m.vy * s) / len);
        m.vx = along / len;
        m.vy = along * s / len;
        m.y = ground;
        m.grounded = true;
    } else {
        m.grounded = false;
    }
}

fn step(ctrl: Pad, dive: f64) {
    let hold = ctrl.jump || ctrl.action || ctrl.y > 0.5;
    w.hold = hold;
    fly(w.me, hold, dive);
    fly(w.pace, false, dive);
    if hold {
        w.spark_clock += STEP;
        if w.spark_clock > 0.03 {
            w.spark_clock = 0;
            w.sparks[w.head] = Spark { w.me.x, w.me.y, sim_time() };
            w.head = (w.head + 1) % 16;
        }
    }
}

// Plump painterly storybook cloud.
fn draw_cloud(cx: f64, cy: f64, sc: f64) {
    ell(cx, cy + 1.2 * sc, 11.0 * sc, 3.2 * sc, "#ffd5c2");
    ell(cx, cy, 11.2 * sc, 3.8 * sc, "#fff6eb");
    ell(cx - 5.2 * sc, cy + 0.5 * sc, 6.2 * sc, 3.0 * sc, "#fff6eb");
    ell(cx + 5.6 * sc, cy + 0.6 * sc, 6.4 * sc, 2.8 * sc, "#fff6eb");
    ell(cx - 1.5 * sc, cy - 2.0 * sc, 6.0 * sc, 3.4 * sc, "#ffffff");
    ell(cx + 3.2 * sc, cy - 1.2 * sc, 4.6 * sc, 2.6 * sc, "#ffffff");
}

// Adorable glossy feathered Tiny Wings songbird!
fn draw_bird(sx: f64, sy: f64, ang: f64, diving: bool, flap: f64, ghost: bool) {
    save();
    translate(sx, sy);
    rotate(ang);

    let ry = if diving { 3.5 } else { 4.6 };
    let rx = if diving { 6.0 } else { 5.0 };

    // Little fanned tail feathers at the back.
    tri(-rx + 0.6, -ry, -rx - 3.6, -ry - 2.0, -rx - 2.6, -ry + 0.2, "#1f8ea8");
    tri(-rx + 0.8, -ry + 0.4, -rx - 3.2, -ry + 1.8, -rx - 2.2, -ry - 0.2, "#2bb3cc");

    // Plump glossy feathered body: vibrant turquoise-teal back & warm golden-cream belly.
    ell(0.0, -ry, rx + 0.35, ry + 0.35, "#19536e");
    ell(0.0, -ry, rx, ry, "#2ec0db");
    // Sunlit golden-apricot breast & soft cream belly patch.
    ell(0.8, -ry + 1.2, rx - 1.2, ry - 1.2, "#ffcf54");
    ell(1.2, -ry + 1.8, rx - 2.1, ry - 1.9, "#fff4c7");
    // Cute Tiny Wings chevron belly stripes!
    opacity(0.65);
    line_w(-0.5, -ry + 1.5, 1.5, -ry + 2.3, "#f08556", 0.65);
    line_w(-1.8, -ry + 0.9, 0.0, -ry + 1.7, "#f08556", 0.65);
    opacity(1);
    // Glossy sunlit top feather highlight.
    ell(-0.6, -ry - ry * 0.48, rx * 0.52, ry * 0.28, "#9ef0ff");

    // Playful little head-crest feather tufts!
    tri(-0.8, -ry * 2.0 + 0.4, 0.8, -ry * 2.0 + 0.4, -2.0, -ry * 2.0 - 2.3, "#2ec0db");
    tri(0.2, -ry * 2.0 + 0.3, 1.6, -ry * 2.0 + 0.5, -0.3, -ry * 2.0 - 1.8, "#6ee8ff");

    // Cheerful tangerine beak.
    tri(rx - 0.6, -ry - 0.8, rx + 3.0, -ry + 0.1, rx - 0.6, -ry + 0.9, "#ff8b33");
    tri(rx - 0.6, -ry - 0.8, rx + 2.8, -ry + 0.1, rx - 0.4, -ry - 0.05, "#ffc061");

    // Big glossy expressive eye with sparkle catchlight + rosy storybook cheek!
    ell(2.3, -ry - 0.8, 1.55, 1.55, "#ffffff");
    ell(2.65, -ry - 0.75, 0.95, 1.0, "#151a30");
    ell(2.35, -ry - 1.15, 0.38, 0.38, "#ffffff");
    if !ghost {
        opacity(0.55);
        ell(1.4, -ry + 0.65, 1.0, 0.62, "#ff788a");
        opacity(1);
    }

    // Expressive animated feathered wing: tucked tight while diving, fluttering while soaring!
    if diving {
        ell(-1.0, -ry + 0.2, 3.8, 1.45, "#19809c");
        ell(-1.0, -ry - 0.1, 3.2, 0.95, "#67e0f5");
        // Aerodynamic white dive-swoosh lines trailing past the wing!
        if !ghost {
            opacity(0.75);
            line_w(-rx - 1.0, -ry - 2.2, -rx - 6.5, -ry - 2.6, "#fff8d6", 0.6);
            line_w(-rx - 0.5, -ry + 1.8, -rx - 5.2, -ry + 2.1, "#fff8d6", 0.55);
            opacity(1);
        }
    } else {
        let lift = 3.8 * sin(flap * 16.0);
        // Outer blue wing + bright sky-gold inner feathers.
        quad(-0.8, -ry - 0.6, -7.2, -ry - 3.0 - lift, -6.2, -ry + 0.6 - lift * 0.4, -0.8, -ry + 1.1, "#1e93b3");
        quad(-1.0, -ry - 0.4, -5.8, -ry - 2.1 - lift * 0.85, -5.0, -ry + 0.1 - lift * 0.35, -1.0, -ry + 0.7, "#74e8ff");
    }
    restore();
}

export "hill-diving" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    autopilot_good = toggle("good");
    let dive = number_control("dive", 2.2);
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World {};
        w.me.y = hill(0);
        w.pace.y = hill(0);
    }
    for i in steps { step(tick(replay(w)), dive); }

    let cam = w.me.x - CAM;
    let v = speed(w.me);

    // 1. Iconic Tiny Wings vibrant pastel storybook sunrise sky!
    grad_rect(0, 0, 160, 24, "#5faee0", "#c29fd6");
    grad_rect(0, 23, 160, 24, "#c29fd6", "#f7a8b4");
    grad_rect(0, 46, 160, 24, "#f7a8b4", "#ffd599");
    grad_rect(0, 69, 160, 31, "#ffd599", "#fff2bd");

    // Radiant sunrise sun with gentle rotating pastel sunbeams!
    let sun_x = 122.0;
    let sun_y = 33.0;
    additive(true);
    radial_glow(sun_x, sun_y, 38.0, "#fff1ad88", "#fff1ad00");
    for r in 10 {
        let a = (r as f64) * PI / 5.0 + time * 0.14;
        opacity(0.11);
        tri(sun_x, sun_y, sun_x + cos(a - 0.11) * 95.0, sun_y + sin(a - 0.11) * 95.0,
            sun_x + cos(a + 0.11) * 95.0, sun_y + sin(a + 0.11) * 95.0, "#fff6c7");
    }
    additive(false);
    opacity(1);
    ell(sun_x, sun_y, 11.2, 11.2, "#fff5c4");
    ell(sun_x - 1.5, sun_y - 1.5, 7.6, 7.6, "#ffffff");

    // Soft drifting storybook clouds at slow parallax.
    for c in 4 {
        let fc = c as f64;
        let cx = 180.0 - ((cam * 0.12 + fc * 48.0 + time * 1.4) % 200.0);
        let cy = 17.0 + ((c * 11) % 20) as f64;
        let sc = 0.72 + (c % 2) as f64 * 0.32;
        opacity(0.84);
        draw_cloud(cx, cy, sc);
    }
    opacity(1);

    // 2. Two layers of dreamy pastel parallax background hills!
    var fx = 0.0;
    while fx < 162 {
        let step_f = 2.6;
        let wx1 = fx + cam * 0.25;
        let a = 57.0 + 9.5 * sin(wx1 * 0.028 + 2.0);
        let b = 57.0 + 9.5 * sin((wx1 + step_f) * 0.028 + 2.0);
        quad(fx, a, fx + step_f + 0.3, b, fx + step_f + 0.3, 100, fx, 100, "#d98eb0");
        quad(fx, a, fx + step_f + 0.3, b, fx + step_f + 0.3, b + 1.4, fx, a + 1.4, "#f5bcc7");

        let wx2 = fx + cam * 0.52;
        let c = 66.0 + 7.5 * sin(wx2 * 0.044 + 0.5);
        let d = 66.0 + 7.5 * sin((wx2 + step_f) * 0.044 + 0.5);
        quad(fx, c, fx + step_f + 0.3, d, fx + step_f + 0.3, 100, fx, 100, "#bd6c99");
        quad(fx, c, fx + step_f + 0.3, d, fx + step_f + 0.3, d + 1.5, fx, c + 1.5, "#e894ab");
        fx += step_f;
    }

    // 3. Iconic Tiny Wings Lush Multi-Striped Painterly Rolling Playable Hills!
    var sx = -1.0;
    while sx < 162.0 {
        let dx = 2.0;
        let wx_a = cam + sx;
        let wx_b = wx_a + dx;
        let a = hill(wx_a);
        let b = hill(wx_b);
        // Organic painterly stripe undulation tied to world x so you feel blazing downhill speed!
        let wv_a = 1.6 * sin(wx_a * 0.11);
        let wv_b = 1.6 * sin(wx_b * 0.11);

        // Layer 5: Deep painterly ocean-teal hill base.
        quad(sx, a + 18.0 + wv_a, sx + dx + 0.3, b + 18.0 + wv_b, sx + dx + 0.3, 100, sx, 100, "#246e7a");
        // Layer 4: Vibrant turquoise-mint contour stripe.
        quad(sx, a + 11.5 + wv_a * 0.8, sx + dx + 0.3, b + 11.5 + wv_b * 0.8,
             sx + dx + 0.3, b + 19.0 + wv_b, sx, a + 19.0 + wv_a, "#3ca399");
        // Layer 3: Warm coral-terracotta Tiny Wings contour stripe!
        quad(sx, a + 6.2 + wv_a * 0.5, sx + dx + 0.3, b + 6.2 + wv_b * 0.5,
             sx + dx + 0.3, b + 12.2 + wv_b * 0.8, sx, a + 12.2 + wv_a * 0.8, "#eb7c65");
        // Layer 2: Sunlit buttercup-gold contour stripe!
        quad(sx, a + 2.1, sx + dx + 0.3, b + 2.1,
             sx + dx + 0.3, b + 6.8 + wv_b * 0.5, sx, a + 6.8 + wv_a * 0.5, "#f7c760");
        // Layer 1: Lush curved mint-lime grassy hill rim + crisp sunlit highlight lip!
        quad(sx, a, sx + dx + 0.3, b, sx + dx + 0.3, b + 2.6, sx, a + 2.6, "#4ec46f");
        quad(sx, a, sx + dx + 0.3, b, sx + dx + 0.3, b + 1.2, sx, a + 1.2, "#a8f794");

        // Decorative storybook scallop sheen along the deep hill fabric.
        if ((floor(wx_a / 6.0) as i64) % 2) == 0 {
            opacity(0.16);
            quad(sx, a + 22.0 + wv_a, sx + dx + 0.3, b + 22.0 + wv_b,
                 sx + dx + 0.3, b + 26.5 + wv_b, sx, a + 26.5 + wv_a, "#8cf0dc");
            opacity(1);
        }
        sx += dx;
    }

    // Little storybook daisy flowers sprouting along hill crests (in world space).
    let first_f = floor(cam / 26.0) as i64;
    for k in 8 {
        let wx = ((first_f + k) as f64) * 26.0 + 9.0;
        let fx_s = wx - cam;
        if fx_s > -4.0 && fx_s < 164.0 {
            let fy = hill(wx);
            line_w(fx_s, fy + 0.5, fx_s, fy - 2.6, "#379c56", 0.55);
            ell(fx_s, fy - 2.8, 1.35, 1.35, if (first_f + k) % 2 == 0 { "#fff8e8" } else { "#ffe169" });
            ell(fx_s, fy - 2.8, 0.55, 0.55, "#ff7a6b");
        }
    }

    // 4. Sparkling golden dive speed trail!
    additive(true);
    for i in 16 {
        let s = w.sparks[i];
        let age = sim_time() - s.born;
        if age >= 0 && age < 0.45 {
            let life = 1.0 - age / 0.45;
            let spx = s.x - cam;
            let spy = s.y - 3.2;
            opacity(0.55 * life);
            radial_glow(spx, spy, 4.5 * life + 1.0, "#ffe466", "#ffe46600");
            opacity(0.95 * life);
            let r = 2.4 * life + 0.4;
            quad(spx, spy - r, spx + r * 0.75, spy, spx, spy + r, spx - r * 0.75, spy, "#fff8c4");
        }
    }
    // High-speed breeze streaks when soaring fast!
    if v > 62.0 {
        let wind = clamp((v - 62.0) / 45.0, 0.0, 1.0);
        for k in 4 {
            let fk = k as f64;
            let wx = 160.0 - ((time * (120.0 + fk * 22.0) + fk * 47.0) % 180.0);
            let wy = 16.0 + fk * 14.0;
            opacity(0.28 * wind);
            line_w(wx, wy, wx + 14.0 + 8.0 * wind, wy, "#ffffff", 0.55);
        }
    }
    additive(false);
    opacity(1);

    // 5. The ghost comparison bird (never dives), then our glossy Tiny Wings hero!
    let pace_x = w.pace.x - cam;
    if pace_x > -10 && pace_x < 170 {
        opacity(0.45);
        draw_bird(pace_x, w.pace.y, atan2(w.pace.vy, w.pace.vx) * 0.8, false, sim_time(), true);
        opacity(1);
    }
    var ang = atan2(w.me.vy, w.me.vx);
    if !w.me.grounded { ang = clamp(ang, -0.9, 0.9) * 0.8; }
    draw_bird(CAM, w.me.y, ang, w.hold, sim_time(), false);

    // 6. Crisp translucent storybook HUD pills at top.
    opacity(0.58);
    round_rect(19, 2.2, 139, 7.6, 2.4, "#242c4d");
    opacity(1);
    box(19, 2.2, 139, 7.6, "#ffffff44");
    label("speed", 22, 4, "#dceeff", 4.0);
    label_number(v, 0, 46, 4, if v > 70 { GOLD } else { WHITE }, 4.0);
    label("ahead", 68, 4, "#dceeff", 4.0);
    label_number(w.me.x - w.pace.x, 0, 96, 4, if w.me.x > w.pace.x { GOLD } else { WHITE }, 4.0);
    label("hold", 154, 4, if w.hold { GOLD } else { "#ffd8e4" }, 4.0, 2.0);
    if w.hold {
        ell(131.5, 6.0, 1.35, 1.35, GOLD);
    }
    signal_jump(clock.prev.jump);
}
