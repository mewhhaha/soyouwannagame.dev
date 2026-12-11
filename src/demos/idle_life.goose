namespace idle_life_lesson;
import stage;
import std;
import math;

// One loop: walk in, stand still, breathe, look, tap a foot, yawn, walk off.
// Powered by studio-grade gpt-image animated sprite sheets combined with live
// breathing/blinking, damped-spring secondary motion scarf, and interactive gaze/fidgets!
let WALK = 1.4;        // seconds spent walking in
let STAND_X = 62.0;
let FLOOR_Y = 80.0;
let TAP_AT = 0.0;      // fidget times, counted from the patience delay
let YAWN_AT = 3.6;
let LEAVE_AT = 6.6;

let LINE2 = "#141234";
let SCARF = "#ff8a1f";
let SCARF_HI = "#ffd25a";
let SCARF_DARK = "#c9461a";

// The idle timer: it restarts on any input. Here, fast pointer movement counts as input.
var last_input = -1000.0;
var last_time = 0.0;
var last_px = 0.0;
var last_py = 0.0;
var was_hover = false;

fn hash(n: f64) -> f64 {
    let s = sin(n * 127.1 + 311.7) * 43758.5453;
    return s - floor(s);
}
fn smooth01(x: f64) -> f64 {
    let c = clamp(x, 0.0, 1.0);
    return c * c * (3.0 - 2.0 * c);
}
fn pulse(x: f64, a: f64, b: f64, c: f64, d: f64) -> f64 {
    return smooth01((x - a) / (b - a)) * (1.0 - smooth01((x - c) / (d - c)));
}

// Blinks come from a seeded hash, one per 4 s slot, so the gaps run 2 to 6 s and
// about one in three is a double blink. Nothing is stored, so scrubbing is safe.
fn eye_open(time: f64) -> f64 {
    let slot = floor(time / 4.0);
    let start = slot * 4.0 + 2.0 * hash(slot * 3.7 + 1.0);
    let twice = hash(slot * 5.1 + 9.0) < 0.33;
    var open = 1.0;
    for j in 2 {
        if j == 0 || twice {
            let u = (time - start - 0.3 * j) / 0.16;
            if u > 0.0 && u < 1.0 {
                open = min(open, abs(2.0 * u - 1.0));
            }
        }
    }
    return open;
}

// A damped spring: 1 at the moment of the stop, then swings past zero and settles.
fn settle(u: f64) -> f64 {
    return exp(-3.0 * u) * cos(8.5 * u);
}

// How far a loose part trails: -1 streaming behind, 0 hanging, positive overshoots forward.
fn trail(tl: f64, leave: f64, delay: f64) -> f64 {
    let t = tl - delay;
    if t < WALK { return -1.0; }
    if t < leave { return -settle(t - WALK); }
    return -(1.0 - settle(t - leave));
}

// Iconic Green Hill Zone checkered ochre-and-brown cliff ledge + animated golden ring!
fn draw_green_hill_ledge(time: f64) {
    let tile = 5.0;
    for r in 4 {
        for c in 32 {
            let x = c * tile;
            let y = FLOOR_Y + r * tile;
            let light = (c + r) % 2 == 0;
            let col = if r >= 2 {
                if light { "#a85418" } else { "#5e290c" }
            } else {
                if light { "#cc7220" } else { "#753510" }
            };
            rect(x, y, tile + 0.1, tile + 0.1, col);
        }
    }
    for r in 1..4 {
        line_w(0, FLOOR_Y + r * tile, 160, FLOOR_Y + r * tile, "rgba(40,14,4,0.22)", 0.5);
    }

    // Lush emerald Green Hill grass crust & hanging zig-zag turf teeth!
    rect(0, FLOOR_Y + 2.6, 160, 2.0, "#14591f");
    grad_rect(0, FLOOR_Y - 0.5, 160, 3.4, "#40e04c", "#1ca830");
    rect(0, FLOOR_Y - 0.6, 160, 1.1, "#9eff57");
    for ix in 26 {
        let tx = ix * 6.4;
        tri(tx - 0.5, FLOOR_Y + 2.6, tx + 6.4, FLOOR_Y + 2.6, tx + 3.0, FLOOR_Y + 5.7, "#1ca830");
        tri(tx + 0.6, FLOOR_Y + 2.6, tx + 5.2, FLOOR_Y + 2.6, tx + 3.0, FLOOR_Y + 4.8, "#29c93c");
    }
    for ix in 16 {
        let gx = 4.0 + ix * 10.0;
        let sway = sin(time * 3.4 + gx * 0.25) * 0.65;
        tri(gx - 0.9, FLOOR_Y, gx + 0.9, FLOOR_Y, gx + sway, FLOOR_Y - 2.6, "#3ce047");
    }

    // Iconic Green Hill sunflower blooming on the left cliff edge
    let fx = 14.0;
    let fy = FLOOR_Y;
    line_w(fx, fy, fx, fy - 8.5, "#1b8529", 1.2);
    ell(fx - 2.0, fy - 3.8, 2.0, 0.9, "#2cc73e");
    ell(fx + 2.0, fy - 5.0, 2.0, 0.9, "#2cc73e");
    for p in 6 {
        let ang = p * 1.0472 + sin(time * 2.2) * 0.1;
        ell(fx + cos(ang) * 2.6, fy - 9.8 + sin(ang) * 2.6, 1.4, 1.4, "#ffe038");
    }
    ell(fx, fy - 9.8, 1.8, 1.8, "#753812");
    ell(fx - 0.4, fy - 10.2, 0.55, 0.55, "#ffea80");

    // Gleaming 8-frame animated golden Green Hill Ring floating on the right!
    let rx = 138.0;
    let ry = FLOOR_Y - 14.0 + sin(time * 3.2) * 1.8;
    additive(true);
    radial_glow(rx, ry, 9.0, "rgba(255,228,85,0.34)", "rgba(255,200,40,0.0)");
    additive(false);
    let ring_f = floor(time * 10.0) % 8.0;
    draw_frame("sprites/sonic-ring-sheet.webp", ring_f, 0.0, 8.0, 1.0, rx - 6.6, ry - 7.0, 13.3, 14.0, false, 0.0);
}

// Smooth tapered flowing hero scarf driven by secondary damped-spring physics!
fn draw_spring_scarf(ax: f64, ay: f64, tl: f64, leave_abs_t: f64, time: f64, spring_on: bool) {
    let rigid = -0.82;
    var px0 = ax;
    var py0 = ay;
    var pts_x = [0.0; 7];
    var pts_y = [0.0; 7];
    pts_x[0] = px0;
    pts_y[0] = py0;
    for i in 1..7 {
        var d = rigid;
        if spring_on {
            d = trail(tl, leave_abs_t, 0.065 * i) + 0.09 * sin(time * 3.4 - i * 0.85);
        }
        // When d=-1 streams backward (left, angle=PI); when d=0 drapes neatly back above sneakers!
        let rest_a = PI * 0.66;
        let stream_a = PI - 0.08;
        let ang = rest_a + (stream_a - rest_a) * (-d);
        let seg = 2.15;
        px0 = px0 + seg * cos(ang);
        py0 = py0 + seg * sin(ang);
        pts_x[i] = px0;
        pts_y[i] = py0;
    }
    // Crisp dark outline pass
    for i in 0..6 {
        let w = 3.6 - 0.35 * i;
        line_w(pts_x[i], pts_y[i], pts_x[i + 1], pts_y[i + 1], LINE2, w + 1.5);
    }
    // Vibrant orange-gold ribbon core pass
    for i in 0..6 {
        let w = 3.4 - 0.35 * i;
        let c = if i >= 4 { SCARF_HI } else if i >= 2 { SCARF } else { SCARF_DARK };
        line_w(pts_x[i], pts_y[i], pts_x[i + 1], pts_y[i + 1], c, w);
    }
    // Swallowtail gold trim tip
    let tip_x = pts_x[6];
    let tip_y = pts_y[6];
    ell(tip_x, tip_y, 1.1, 1.1, SCARF_HI);
}

export "idle-life" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let breath_on = toggle("breath");
    let spring_on = toggle("spring");
    let fidget_on = toggle("fidget");
    let patience = number_control("patience", 2.5);
    let tap_t = patience + TAP_AT;
    let yawn_t = patience + YAWN_AT;
    let leave_t = patience + LEAVE_AT;
    let period = WALK + leave_t + 2.0;

    // Idle timer: fast pointer movement counts as input and resets it.
    if time < last_time - 0.0001 { last_input = -1000.0; }
    if dt > 0.0 && hover && was_hover && hypot(px - last_px, py - last_py) / dt > 50.0 {
        last_input = time;
    }
    last_time = time;
    last_px = px;
    last_py = py;
    was_hover = hover;

    let tl = time % period;
    let since_stop = tl - WALK;
    let leave_abs = time - since_stop + leave_t;
    let waiting = last_input > leave_abs - leave_t && last_input <= leave_abs;
    let leaving = since_stop >= leave_t && !waiting;
    let u = since_stop - leave_t;
    let standing = since_stop >= 0.0 && !leaving;
    var idle = 0.0;
    if standing { idle = max(0.0, min(since_stop, time - last_input)); }

    // 1. Lush Green Hill Zone backdrop + checkered cliff ledge + spinning golden ring!
    draw_image("bg/green-hill.webp", 0, 0, 160, 100);
    draw_green_hill_ledge(time);

    // Character X position along ledge
    var x = STAND_X;
    if since_stop < 0.0 { x = -22.0 + (STAND_X + 22.0) * tl / WALK; }
    if leaving { x = STAND_X + 64.0 * u; }
    let walking = !standing;
    let alive = breath_on || spring_on || fidget_on;

    // Layer 1: Breathing & random blinking (with double-blinks).
    let breath = if breath_on { 0.5 + 0.5 * sin(2.0 * PI * time / 3.2) } else { 0.0 };
    let open = if breath_on { eye_open(time) } else { 1.0 };

    // Layer 3: Looking & fidget states driven by the idle timer.
    let bx = 114.0 + 13.0 * sin(time * 0.85) + 4.5 * sin(time * 2.2);
    let by = 33.0 + 7.5 * sin(time * 1.15 + 0.8) + 2.8 * sin(time * 3.1);

    var in_tap = false;
    var in_yawn = false;
    var tap_i = 0.0;
    var yawn_i = 0.0;
    if fidget_on && standing {
        tap_i = idle - tap_t;
        yawn_i = idle - yawn_t;
        if yawn_i >= 0.0 && yawn_i < 2.1 {
            in_yawn = true;
        } else if tap_i >= 0.0 && yawn_i < 0.0 {
            in_tap = true;
        }
    }

    // Gaze direction toward pointer (on hover) or toward fluttering Flicky bird!
    let head_x = x + 3.0;
    let head_y = FLOOR_Y - 26.0;
    var gx = 0.0;
    var gy = 0.0;
    let tracking = fidget_on && standing && !in_tap && !in_yawn;
    if tracking {
        if hover {
            gx = clamp((px - head_x) / 36.0, -1.0, 1.0);
            gy = clamp((py - head_y) / 28.0, -1.0, 1.0);
        } else if idle > 0.35 {
            gx = clamp((bx - head_x) / 40.0, -1.0, 1.0);
            gy = clamp((by - head_y) / 30.0, -1.0, 1.0);
        }
    }

    // Ground contact shadow beneath sneakers
    opacity(0.38);
    ell(x + 0.5, FLOOR_Y + 0.8, 13.5, 2.5, "#0d3814");
    opacity(1.0);

    // ---- Draw Studio-Grade Mascot + Live Damped-Spring Scarf & Blinking/Breathing ----
    let spr_h = 37.5;
    let breath_w = if standing && breath_on { smooth01(since_stop / 0.25) } else { 0.0 };
    let sx_breath = 1.0 + 0.026 * breath * breath_w;
    let sy_breath = 1.0 - 0.036 * breath * breath_w;
    let walk_lean = if walking { 0.055 } else { 0.055 * (1.0 - smooth01(since_stop / 0.22)) };
    let track_w = if hover { smooth01(since_stop / 0.25) } else { pulse(idle, 0.30, 0.70, tap_t - 0.30, tap_t) };
    let lean_ang = walk_lean + (if tracking { gx * 0.048 * track_w } else { 0.0 });

    // Draw trailing secondary-motion hero scarf BEHIND mascot shoulder!
    let scarf_y = FLOOR_Y - 19.5 * sy_breath;
    draw_spring_scarf(x - 7.0, scarf_y, tl, leave_t + WALK, time, spring_on);

    save();
    translate(x, FLOOR_Y + 1.2);
    rotate(lean_ang);
    scale(sx_breath, sy_breath);

    // Two poses per beat. Hold the lifted foot longer than the contact pose.
    let stride = walking && sin(time * 26) > 0;
    let tap = in_tap && (tap_i * 3.0) % 1.0 < 0.68;
    let yawn = in_yawn && yawn_i > 0.25 && yawn_i < 1.85;
    let pose = if stride || !alive { 1 } else if tap { 2 } else if yawn { 3 } else { 0 };
    if tracking && hover && px < x - 14.0 { scale(-1.0, 1.0); }
    draw_frame("sprites/hare.webp", pose, 0, 4, 1, -spr_h * 0.5, -spr_h, spr_h, spr_h);
    if pose == 0 && open < 0.85 {
        let lid = 4.4 * (1 - open);
        rect(6.2, -28, 4, lid, "#b8e547");
        line_w(6, -28 + lid, 10.3, -28 + lid, LINE2, 0.65);
    }
    if yawn {
        opacity(sin((yawn_i - 0.25) * PI / 1.6));
        label("Z", 12, -spr_h - yawn_i * 3, "#fff2a8", 5.2);
        label("z", 17, -spr_h - 4 - yawn_i * 4, WHITE, 3.8);
        opacity(1);
    }
    restore();

    // Subtle subtle gaze-sparkle indicator when hovering pointer & mascot tracks cursor
    if tracking && hover {
        let tx = px;
        let ty = py;
        additive(true);
        radial_glow(tx, ty, 6.0, "rgba(255,244,160,0.45)", "rgba(255,220,90,0.0)");
        additive(false);
        ring_w(tx, ty, 2.8, "rgba(255,244,160,0.7)", 0.65);
    }

    // 2. Fluttering 6-frame animated Green Hill Flicky songbird!
    let fframe = floor(time * 12.0) % 6.0;
    let flicky_h = 15.0;
    let flicky_w = flicky_h * 0.9909;
    let flicky_vx = 13.0 * 0.85 * cos(time * 0.85) + 4.5 * 2.2 * cos(time * 2.2);
    additive(true);
    radial_glow(bx, by, 7.5, "rgba(255,244,165,0.35)", "rgba(255,220,90,0.0)");
    additive(false);
    draw_frame("sprites/sonic-flicky-sheet.webp", fframe, 0.0, 6.0, 1.0, bx - flicky_w * 0.5, by - flicky_h * 0.5, flicky_w, flicky_h, flicky_vx > 0.0, 0.0);

    // 3. Sleek dark-pill idle timer bar along bottom cliff
    round_rect(3.5, 86.2, 153.0, 11.4, 2.8, "rgba(10,14,32,0.88)");
    line_w(6.0, 86.6, 154.0, 86.6, "rgba(138,226,255,0.45)", 0.55);

    label("IDLE", 6.5, 90.0, "#c8dcff", 3.9);
    label_number(idle, 1, 37.5, 89.5, SUN, 4.6, 2);
    label("s", 38.2, 90.2, SUN, 3.7);

    let bar_scale = leave_t + 0.4;
    let x0 = 46.0;
    let wide = 105.5;
    round_rect(x0, 89.8, wide, 4.6, 1.5, "#1b2142");
    let fill_w = wide * min(idle / bar_scale, 1.0);
    if fill_w > 0.5 {
        let bar_c0 = if idle >= tap_t && fidget_on { "#ffe66b" } else { "#6ef0c8" };
        let bar_c1 = if idle >= tap_t && fidget_on { "#ff9f2e" } else { "#2ac49a" };
        grad_rect(x0, 90.0, fill_w, 4.2, bar_c0, bar_c1, true);
    }
    for m in 3 {
        let at = if m == 0 { tap_t } else if m == 1 { yawn_t } else { leave_t };
        let lit = idle >= at && fidget_on;
        let mx = x0 + wide * at / bar_scale;
        line_w(mx, 88.2, mx, 96.0, if lit { WHITE } else { "#7e8cc4" }, 0.95);
        if m < 2 {
            ell(mx, 87.8, 1.25, 1.25, if lit { SUN } else { "#7e8cc4" });
        }
    }
}
