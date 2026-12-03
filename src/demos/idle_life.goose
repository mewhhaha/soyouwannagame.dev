namespace idle_life_lesson;
import stage;
import std;
import math;

// One loop: walk in, stand still, breathe, look, tap a foot, yawn, walk off.
let WALK = 1.4;        // seconds spent walking in
let STAND_X = 62.0;
let FLOOR_Y = 80.0;
let TAP_AT = 0.0;      // fidget times, counted from the patience delay
let YAWN_AT = 3.6;
let LEAVE_AT = 6.6;
let SKIN = "#ffb23e";
let SKIN2 = "#e58a2a";
let CREAM = "#fff1d0";
let SCARF = "#ff5a93";
let SHOE = "#35c5b0";
let LINE2 = "#2b1b3d";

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
// Rises from a to b, holds, falls from c to d.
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

// A damped spring: 1 at the moment of the stop, then it swings past zero and settles.
fn settle(u: f64) -> f64 {
    return exp(-3.2 * u) * cos(8.0 * u);
}
// How far a loose part trails: -1 streaming behind, 0 hanging, positive overshoots forward.
// Parts further along the chain react `delay` seconds later.
fn trail(tl: f64, leave: f64, delay: f64) -> f64 {
    let t = tl - delay;
    if t < WALK { return -1.0; }
    if t < leave { return -settle(t - WALK); }
    return -(1.0 - settle(t - leave));
}

fn blob(x: f64, y: f64, rx: f64, ry: f64, col: const u8[:]) {
    ell(x, y, rx + 1.0, ry + 1.0, LINE2);
    ell(x, y, rx, ry, col);
}
fn limb(x: f64, y: f64, angle: f64, len: f64, col: const u8[:]) {
    save();
    translate(x, y);
    rotate(angle);
    blob(len / 2.0 - 1.0, 0.0, len / 2.0 + 1.0, 2.6, col);
    restore();
}
fn leg(hx: f64, ph: f64, amp: f64, toe: f64) {
    let fx = hx + 6.0 * amp * sin(ph);
    let fy = -3.2 * amp * max(0.0, cos(ph));
    quad(hx - 3.2, -12, hx + 3.2, -12, fx + 3.0, fy - 2, fx - 3.0, fy - 2, LINE2);
    quad(hx - 2.0, -12, hx + 2.0, -12, fx + 1.8, fy - 2, fx - 1.8, fy - 2, SKIN2);
    save();
    translate(fx - 1.0, fy);
    rotate(-toe);
    blob(2.5, -1.8, 4.2, 2.1, SHOE);
    restore();
}
fn digit(n: i64, x: f64, y: f64, colour: const u8[:]) {
    let masks = [0x7B6F, 0x2C97, 0x73E7, 0x73CF, 0x5BC9, 0x79CF, 0x79EF, 0x7249, 0x7BEF, 0x7BCF];
    glyph(masks[n], x, y, colour);
}
fn glyph(mask: i64, x: f64, y: f64, colour: const u8[:]) {
    for r in 5 {
        for c in 3 {
            if ((mask >> (14 - (r * 3 + c))) & 1) == 1 {
                rect(x + c, y + r, 1, 1, colour);
            }
        }
    }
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

    // Idle timer. Moving the pointer fast is input and restarts it.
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

    // Backdrop: dusk sky, hills, ground.
    for i in 10 {
        rect(0, 8 * i, 160, 9, if i < 3 { "#2a2565" } else if i < 6 { "#4a3a8c" } else if i < 8 { "#8a55a8" } else { "#e0789a" });
    }
    for i in 7 {
        rect(10 + 23 * i + 9 * hash(i * 2.0), 6 + 20 * hash(i * 5.0 + 1.0), 1, 1, "#f3e9ff");
    }
    ell(132, 18, 6, 6, "#ffe9b0");
    ell(30, 84, 60, 22, "#33295f");
    ell(130, 86, 50, 20, "#2a2255");
    rect(0, FLOOR_Y, 160, 20, "#3b2f6e");
    rect(0, FLOOR_Y, 160, 2, "#5a4a9c");

    // Position and walk cycle. The stride freezes where the walk stopped.
    var x = STAND_X;
    if since_stop < 0.0 { x = -24.0 + (STAND_X + 24.0) * tl / WALK; }
    if leaving { x = STAND_X + 58.0 * u; }
    let ph = 2.0 * PI * 2.32 * (min(tl, WALK) + max(0.0, u));
    let alive = breath_on || spring_on || fidget_on;
    var amp = 1.0;
    if leaving { amp = smooth01(u / 0.25); }
    else if standing && alive { amp = 1.0 - smooth01(since_stop / 0.3); }
    let walking = !standing;

    // Layer 1: breathing and blinking.
    let breath = if breath_on { 0.5 + 0.5 * sin(2.0 * PI * time / 3.4) } else { 0.0 };
    let open = if breath_on { eye_open(time) } else { 1.0 };

    // Layer 5: the fidgets, all read from the idle timer.
    var tap_i = -1.0;
    var look_view = 0.0;
    var yawn = 0.0;
    var toe = 0.0;
    var butterfly = 0.0;
    if fidget_on && standing {
        tap_i = idle - tap_t;
        look_view = pulse(tap_i, 0.0, 0.3, 2.3, 2.8);
        if tap_i > 0.3 && tap_i < 1.9 {
            let s = sin(PI * ((tap_i - 0.3) / 0.4 % 1.0));
            toe = 0.6 * s * s;
        }
        yawn = pulse(idle - yawn_t, 0.0, 0.5, 1.3, 1.8);
        butterfly = pulse(idle, 0.5, 1.1, tap_t - 0.5, tap_t);
    }

    // Layer 4: looking. The butterfly, or the pointer when you hover.
    let bx = 112.0 + 12.0 * sin(time * 0.8) + 5.0 * sin(time * 2.1);
    let by = 40.0 + 7.0 * sin(time * 1.1 + 1.0) + 3.0 * sin(time * 3.3);
    let head_x = x + 4.0;
    let head_y = FLOOR_Y - 37.0;
    var gx = 0.6;
    var gy = 0.0;
    let follow = hover && fidget_on && standing;
    if follow {
        gx = clamp((px - head_x) / 25.0, -1.0, 1.0);
        gy = clamp((py - head_y) / 20.0, -1.0, 1.0);
    } else if fidget_on && !walking {
        let w = butterfly;
        gx = mix_value(0.6, clamp((bx - head_x) / 25.0, -1.0, 1.0), w);
        gy = mix_value(0.0, clamp((by - head_y) / 20.0, -1.0, 1.0), w);
    }
    gx = gx * (1.0 - look_view) * (1.0 - yawn);
    gy = gy * (1.0 - look_view) - 0.8 * yawn;

    // Layer 3: loose parts trail the body, and keep swinging after it stops.
    let rigid = -0.5;

    // Draw the character in its own space, feet at the origin.
    ell(x + 1.0, FLOOR_Y + 2.0, 13.0, 2.6, "#2a2255");
    save();
    translate(x, FLOOR_Y);

    let bob = if walking { -1.4 * abs(cos(ph)) * amp } else { 0.0 };
    let rise = -1.3 * breath + bob - 1.5 * yawn;

    // Tail
    var tx = -9.0;
    var ty = -15.0 + 0.5 * rise;
    for i in 4 {
        var d = rigid;
        if spring_on { d = trail(tl, leave_t + WALK, 0.07 * i) + 0.07 * sin(time * 2.1 - i * 0.9); }
        let a = PI + 0.95 + (0.15 - 0.95) * (-d);
        tx = tx + 5.0 * cos(a);
        ty = ty + 5.0 * sin(a);
        blob(tx, ty, 4.4 - 0.5 * i, 3.8 - 0.4 * i, if i == 3 { CREAM } else { SKIN });
    }

    // Back arm and legs
    let swing = 0.7 * sin(ph) * amp;
    limb(-3.0, -24.0 + rise, PI / 2.0 - swing, 9.0, SKIN2);
    leg(-3.2, ph + PI, amp, 0.0);
    // Body
    blob(0.0, -20.0 + rise * 0.5, 10.0 + 0.5 * breath, 10.5 + 1.0 * breath, SKIN);
    ell(4.0, -18.0 + rise * 0.5, 6.0 + 0.4 * breath, 7.5 + 0.8 * breath, CREAM);
    leg(3.2, ph, amp, toe);

    // Scarf: a band round the neck and a tail that streams out and settles.
    var sx = -6.0;
    var sy = -29.0 + rise;
    for i in 3 {
        var d = rigid;
        if spring_on { d = trail(tl, leave_t + WALK, 0.09 * i) + 0.06 * sin(time * 2.6 - i * 1.1); }
        let a = (PI / 2.0 + 0.3) + ((PI - 0.15) - (PI / 2.0 + 0.3)) * (-d);
        sx = sx + 4.6 * cos(a);
        sy = sy + 4.6 * sin(a);
        blob(sx, sy, 3.6, 2.4, SCARF);
    }
    blob(0.0, -29.0 + rise, 9.0, 3.0, SCARF);

    // Front arm: swings in the walk, stretches out in the yawn.
    limb(3.0, -25.0 + rise, mix_value(PI / 2.0 + swing, -0.5, yawn), 9.0, SKIN);

    // Head
    var ear = rigid;
    if spring_on { ear = trail(tl, leave_t + WALK, 0.05) + 0.05 * sin(time * 1.7); }
    let hx = 0.0 + gx * 1.3 - look_view * 1.2;
    let hy = -37.0 + rise * 1.4 - yawn * 1.5;
    for i in 2 {
        let bx2 = hx - 6.0 + 7.0 * i;
        let by2 = hy - 8.0;
        let tipx = bx2 + 1.5 + 4.5 * ear;
        let tipy = by2 - 11.0 + 2.0 * abs(ear);
        quad(bx2 - 4.4, by2 + 1, bx2 + 4.4, by2 + 1, tipx + 0.5, tipy - 1.0, tipx - 0.5, tipy - 1.0, LINE2);
        quad(bx2 - 3.2, by2 + 1, bx2 + 3.2, by2 + 1, tipx + 0.3, tipy, tipx - 0.3, tipy, SKIN);
        quad(bx2 - 1.6, by2, bx2 + 1.6, by2, tipx + 0.2, tipy + 3.0, tipx - 0.2, tipy + 3.0, SCARF);
    }
    blob(hx, hy, 12.5, 10.0, SKIN);
    ell(hx + 5.0 + gx * 0.8, hy + 4.0, 7.0, 4.5, CREAM);
    ell(hx + 8.0, hy + 1.5, 1.8, 1.4, LINE2);

    // Eyes: two, in three-quarter view. They shift with the gaze; the lids close for blinks.
    let ex = hx + 2.0 + gx * 2.0 - look_view * 3.5;
    let ey = hy - 2.0 + gy * 1.2;
    let squint = if yawn > 0.2 { 0.0 } else { open };
    for i in 2 {
        let cx = ex + 6.5 * i;
        if squint < 0.3 {
            rect(cx - 2.5, ey, 5, 1, LINE2);
        } else {
            ell(cx, ey, 2.9, 3.4 * squint + 0.6, LINE2);
            ell(cx, ey, 2.4, 3.0 * squint, WHITE);
            let pgx = mix_value(gx, -0.2, look_view);
            let pgy = mix_value(gy, 0.5, look_view);
            ell(cx + pgx * 1.6, ey + pgy * 1.3, 1.4, 1.6 * squint + 0.2, LINE2);
        }
    }
    // Mouth: a small smile, or open in the yawn.
    if yawn > 0.15 {
        ell(hx + 7.0, hy + 5.5, 2.6 * yawn + 0.5, 3.8 * yawn, LINE2);
        ell(hx + 7.0, hy + 6.8, 1.6 * yawn, 1.6 * yawn, SCARF);
    } else {
        rect(hx + 5.0, hy + 5.0, 3, 1, LINE2);
    }
    ell(hx + 1.0, hy + 3.0, 2.2, 1.4, "#ff9a8a");
    restore();

    // The butterfly, which the character may notice.
    let flap = abs(sin(time * 20.0));
    ell(bx - 2.0, by, 1.0 + 2.4 * flap, 2.0, "#ffe27a");
    ell(bx + 2.0, by, 1.0 + 2.4 * flap, 2.0, "#ffe27a");
    rect(bx - 0.5, by - 1.5, 1, 3, LINE2);

    // Idle timer bar, with a mark where each fidget starts.
    let scale = leave_t + 0.4;
    let x0 = 46.0;
    let wide = 106.0;
    rect(x0 - 1, 89, wide + 2, 6, "#1a1440");
    rect(x0, 90, wide * min(idle / scale, 1.0), 4, if idle >= tap_t && fidget_on { SUN } else { MINT });
    for m in 3 {
        let at = if m == 0 { tap_t } else if m == 1 { yawn_t } else { leave_t };
        let lit = idle >= at && fidget_on;
        rect(x0 + wide * at / scale - 0.5, 87, 1, 10, if lit { WHITE } else { "#8a7fc8" });
        if m < 2 { rect(x0 + wide * at / scale - 1.0, 85, 2, 2, if lit { SUN } else { "#8a7fc8" }); }
    }
    glyph(0x7497, 6.0, 90.0, WHITE);
    glyph(0x6B6E, 10.0, 90.0, WHITE);
    glyph(0x4927, 14.0, 90.0, WHITE);
    glyph(0x79E7, 18.0, 90.0, WHITE);
    let tenths = min(floor(idle * 10.0), 99.0) as i64;
    digit(tenths / 10, 24.0, 90.0, SUN);
    rect(28.0, 94.0, 1, 1, SUN);
    digit(tenths % 10, 30.0, 90.0, SUN);
    glyph(0x79CF, 35.0, 90.0, SUN);
}
