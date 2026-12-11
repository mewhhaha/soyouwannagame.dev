namespace sword_trail_lesson;
import stage;
import std;
import math;

// A weapon trail is a ribbon. Every game frame, remember where the blade's base and tip are.
// Keep the last N of those pairs. Draw a quad between each pair and the next, and make it fainter
// toward the oldest, so the ribbon fades out behind the blade.
// The catch is that a fast swing moves a long way each frame. Straight quads between frames then
// make a fan of flat pieces. So draw a smooth curve through the stored points (a Catmull-Rom
// spline) and cut the ribbon along that curve instead.

let FPS = 60.0;
let LOOP = 220;        // frames in the whole animation
let CAP = 64;          // the most points the history can hold
let SHOULDER_X = 60.0;
let SHOULDER_Y = 46.0;
let ARM = 8.0;         // the hand is this far from the shoulder
let BASE = 12.0;       // the ribbon starts this far along the blade from the hand
let BLADE = 36.0;      // length of the blade from the hand
let DEG = PI / 180.0;

struct Blade { bx: f64 = 0, by: f64 = 0, tx: f64 = 0, ty: f64 = 0 }
var history: Blade[64] = [Blade {}; 64];   // a ring: frame f lives at f % 64
var last = -1;                             // the newest frame stored

fn ease(x: f64) -> f64 { let c = clamp(x, 0.0, 1.0); return c * c * (3 - 2 * c); }

// The blade's angle in degrees in each frame, 0 is pointing right and 90 is down.
// Two quick slashes with slow, plain movement around them.
fn angle_at(f: i64) -> f64 {
    if f < 40 { return mix_value(20.0, -140.0, ease(f / 40.0)); }
    if f < 47 { return mix_value(-140.0, 55.0, (f - 40) / 7.0); }       // slash one, seven frames
    if f < 90 { return mix_value(55.0, 45.0, (f - 47) / 43.0); }
    if f < 97 { return mix_value(45.0, -140.0, (f - 90) / 7.0); }       // slash two, seven frames
    if f < 150 { return mix_value(-140.0, -130.0, (f - 97) / 53.0); }
    if f < 190 { return mix_value(-130.0, 20.0, ease((f - 150) / 40.0)); }
    return 20.0;
}

// Where the blade is in a frame.
fn blade_at(f: i64) -> Blade {
    let a = angle_at(f % LOOP) * DEG;
    let hx = SHOULDER_X + ARM * cos(a);
    let hy = SHOULDER_Y + ARM * sin(a);
    return Blade { hx + BASE * cos(a), hy + BASE * sin(a), hx + BLADE * cos(a), hy + BLADE * sin(a) };
}

// Keep the history up to date. When the clock jumps (the timeline is scrubbed, or the demo
// restarts), rebuild it from the animation instead of trusting what was stored.
fn update_history(frame: i64) {
    if last < 0 || frame < last || frame - last > CAP {
        for k in CAP {
            let f = frame - CAP + 1 + k;
            if f >= 0 { history[f % CAP] = blade_at(f); }
        }
    } else {
        for k in frame - last { history[(last + 1 + k) % CAP] = blade_at(last + 1 + k); }
    }
    last = frame;
}

// The point `i` frames before the newest, kept inside what has really been stored.
fn stored(frame: i64, i: i64, count: i64) -> Blade {
    let k = clamp(i, 0, count - 1);
    return history[max(frame - (count - 1) + k, 0) % CAP];
}

fn catmull(p0: f64, p1: f64, p2: f64, p3: f64, t: f64) -> f64 {
    return 0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t * t * t);
}

// Luminous tapering sapphire-and-gold curved silk ribbon piece!
// Starts a little behind `a` (by `overlap`) so adjacent quads join seamlessly.
fn piece(a: Blade, b: Blade, fade: f64, overlap: f64) {
    if fade < 0.01 { return; }
    // Taper the inner base gracefully toward the tip as the tail gets older (silk ribbon look!).
    let taper = 0.55 * (1.0 - fade);
    let abx = mix_value(a.bx, a.tx, taper);
    let aby = mix_value(a.by, a.ty, taper);
    let bbx = mix_value(b.bx, b.tx, taper * 0.96);
    let bby = mix_value(b.by, b.ty, taper * 0.96);

    let bx = abx - overlap * (bbx - abx);
    let by = aby - overlap * (bby - aby);
    let tx = a.tx - overlap * (b.tx - a.tx);
    let ty = a.ty - overlap * (b.ty - a.ty);

    // 1. Rich deep translucent sapphire silk body.
    opacity(0.68 * fade);
    quad(bx, by, tx, ty, b.tx, b.ty, bbx, bby, "#1a56d6");

    // 2. Luminous azure-cyan inner silk sheen.
    additive(true);
    opacity(0.55 * fade);
    quad(
        mix_value(bx, tx, 0.35), mix_value(by, ty, 0.35),
        tx, ty, b.tx, b.ty,
        mix_value(bbx, b.tx, 0.35), mix_value(bby, b.ty, 0.35),
        "#3ecbff"
    );

    // 3. Bright golden-white Soulcalibur outer razor edge!
    opacity(0.88 * fade * fade);
    quad(
        mix_value(bx, tx, 0.78), mix_value(by, ty, 0.78),
        tx, ty, b.tx, b.ty,
        mix_value(bbx, b.tx, 0.78), mix_value(bby, b.ty, 0.78),
        "#ffe278"
    );
    opacity(0.92 * fade * fade);
    line_w(tx, ty, b.tx, b.ty, "#ffffff", 0.95);
    additive(false);
    opacity(1.0);
}

fn draw_trail(frame: i64, count: i64, smooth_it: bool) {
    let n = count - 1;
    for i in n {
        let a = stored(frame, i, count);
        let b = stored(frame, i + 1, count);
        if !smooth_it {
            // Straight quads, one flat piece per frame.
            piece(a, b, pow((i + 0.5) / n, 1.35), 0.06);
        } else {
            // Curve through four stored points, cut into small steps between a and b.
            let before = stored(frame, i - 1, count);
            let after = stored(frame, i + 2, count);
            let steps = 8;
            var from = a;
            for j in steps {
                let t = (j + 1.0) / steps;
                let to = Blade {
                    catmull(before.bx, a.bx, b.bx, after.bx, t), catmull(before.by, a.by, b.by, after.by, t),
                    catmull(before.tx, a.tx, b.tx, after.tx, t), catmull(before.ty, a.ty, b.ty, after.ty, t),
                };
                piece(from, to, pow((i + (j + 0.5) / steps) / n, 1.35), 0.35);
                from = to;
            }
        }
    }
}

// Agile Soulcalibur armored warrior silhouette standing on the sunlit stone castle terrace.
fn warrior(a: f64, swing_speed: f64) {
    let sx = SHOULDER_X;
    let sy = SHOULDER_Y;
    let billow = clamp(swing_speed * 0.25, -4.5, 4.5);

    // Crisp contact ground shadow on the castle terrace stones.
    opacity(0.45);
    ell(sx + 1.0, 86.0, 18.0, 3.2, "#0c101c");
    opacity(1.0);

    // Flowing crimson battle cloak billowing with the sword momentum!
    tri(sx - 4.0, sy + 2.0, sx - 20.0 - billow, 80.0, sx - 5.0, 77.0, "#7d1c2e");
    tri(sx - 3.0, sy + 2.0, sx - 16.0 - billow * 0.7, 78.0, sx - 2.0, 72.0, "#b82d46");

    // Wide martial stance armored greaves & dark steel boots.
    line_w(sx - 4.0, 67.0, sx - 10.0, 84.5, "#191e2e", 5.0);
    line_w(sx + 4.0, 67.0, sx + 10.5, 84.5, "#232a40", 5.0);
    line_w(sx - 4.5, 68.0, sx - 9.8, 83.5, "#596a8c", 1.2);
    line_w(sx + 4.5, 68.0, sx + 10.0, 83.5, "#7489b3", 1.2);

    // Armored dark-steel cuirass, royal blue surcoat & ornate gold belt sash.
    quad(sx - 9.0, 45.0, sx + 9.0, 45.0, sx + 7.5, 68.0, sx - 7.5, 68.0, "#1c243b");
    quad(sx - 6.5, 46.0, sx + 6.5, 46.0, sx + 5.2, 65.0, sx - 5.2, 65.0, "#2d4c8c");
    // Sunlit steel breastplate glint & gold waist belt.
    quad(sx - 6.0, 47.0, sx + 6.0, 47.0, sx + 4.5, 55.0, sx - 4.5, 55.0, "#7c91b8");
    rect(sx - 8.2, 62.0, 16.4, 2.8, "#f0c858");
    rect(sx - 2.0, 61.5, 4.0, 3.8, "#fff2a8");

    // Layered spiked steel pauldrons.
    ell(sx - 9.5, 46.5, 4.6, 3.6, "#2c364f");
    ell(sx - 9.5, 45.8, 3.5, 2.2, "#9cb2d6");
    ell(sx + 9.5, 46.5, 4.6, 3.6, "#2c364f");
    ell(sx + 9.5, 45.8, 3.5, 2.2, "#bdd2f5");

    // Crested Soulcalibur knight helmet with dark visor slit & crimson plume.
    tri(sx - 6.0, 33.0, sx - 17.0 - billow * 0.4, 29.0, sx - 9.0, 38.0, "#d9324b");
    ell(sx, 36.5, 6.8, 7.2, "#242c42");
    ell(sx + 0.6, 35.8, 5.6, 6.0, "#a8bddc");
    ell(sx - 1.2, 34.0, 2.4, 2.8, "#e6f0ff");
    rect(sx - 2.0, 36.0, 8.2, 2.0, "#121626");
    ell(sx + 3.2, 37.0, 0.9, 0.6, "#7ef4ff");

    // Articulated armored sword arm reaching cleanly to the grip.
    let hx = sx + ARM * cos(a);
    let hy = sy + ARM * sin(a);
    line_w(sx + 2.0, sy, hx, hy, "#1c243b", 4.6);
    line_w(sx + 2.0, sy, hx, hy, "#9eb3d6", 2.4);
    ell(hx, hy, 2.8, 2.8, "#28324a");
    ell(hx, hy, 1.8, 1.8, "#d4e2f7");
}

fn draw_steel_blade(a: f64, now: Blade, swing_speed: f64) {
    let hx = SHOULDER_X + ARM * cos(a);
    let hy = SHOULDER_Y + ARM * sin(a);
    let ca = cos(a);
    let sa = sin(a);
    let nx = -sa;
    let ny = ca;

    // Pommel & leather grip extending slightly behind the hand.
    line_w(hx - ca * 5.0, hy - sa * 5.0, hx + ca * 2.0, hy + sa * 2.0, "#3b2820", 1.8);
    ell(hx - ca * 5.5, hy - sa * 5.5, 1.5, 1.5, "#ffd452");

    // Ornate golden Soulcalibur crossguard.
    let gx = hx + ca * 2.5;
    let gy = hy + sa * 2.5;
    line_w(gx + nx * 4.8, gy + ny * 4.8, gx - nx * 4.8, gy - ny * 4.8, "#7a4e10", 2.4);
    line_w(gx + nx * 4.4, gy + ny * 4.4, gx - nx * 4.4, gy - ny * 4.4, "#ffe066", 1.4);

    // Gleaming double-edged steel longsword blade with light & shadow bevel facets!
    let b0x = hx + ca * 3.0;
    let b0y = hy + sa * 3.0;
    let midx = mix_value(b0x, now.tx, 0.82);
    let midy = mix_value(b0y, now.ty, 0.82);
    // Dark blade outline.
    tri(b0x + nx * 2.0, b0y + ny * 2.0, b0x - nx * 2.0, b0y - ny * 2.0, now.tx + ca * 1.0, now.ty + sa * 1.0, "#1c263b");
    // Lower cool steel-blue bevel facet.
    quad(b0x, b0y, b0x - nx * 1.45, b0y - ny * 1.45, midx - nx * 1.1, midy - ny * 1.1, now.tx, now.ty, "#7e9ac4");
    // Upper sunlit brilliant silver facet.
    quad(b0x, b0y, b0x + nx * 1.45, b0y + ny * 1.45, midx + nx * 1.1, midy + ny * 1.1, now.tx, now.ty, "#f2f8ff");
    // Razor centerline fuller glint.
    line_w(b0x, b0y, now.tx, now.ty, "#ffffff", 0.65);

    // Luminous sapphire-and-gold glowing tip flare during sweeping slashes!
    let flare = clamp(abs(swing_speed) / 14.0, 0.2, 1.0);
    additive(true);
    opacity(0.65 * flare);
    radial_glow(now.tx, now.ty, 6.0 + 7.0 * flare, "#5ce6ff", "#00000000");
    opacity(0.85 * flare);
    radial_glow(now.tx, now.ty, 3.0 + 3.5 * flare, "#fff4b0", "#00000000");
    if flare > 0.45 {
        let r = 4.0 + 4.5 * flare;
        line_w(now.tx - r, now.ty, now.tx + r, now.ty, "#ffffff", 1.1);
        line_w(now.tx, now.ty - r, now.tx, now.ty + r, "#ffe478", 1.1);
    }
    additive(false);
    opacity(1.0);
}

export "sword-trail" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let count = clamp(floor(number_control("length", 22) + 0.5), 3.0, 63.0) as i64;
    let smooth_it = toggle("smooth");
    let frame = floor(time * FPS) as i64;
    update_history(frame);

    // Sunlit stone castle terrace (Blender 3D scene).
    grad_rect(0.0, 0.0, W, H, "#2e5478", "#7d776c");
    draw_image("bg/shrine.webp", 0.0, 0.0, W, H);
    // Warm golden sunlit atmosphere glint from upper-left.
    additive(true);
    opacity(0.24);
    radial_glow(24.0, 12.0, 56.0, "#ffeec2", "#00000000");
    additive(false);
    opacity(1.0);

    let a_deg = angle_at(frame % LOOP);
    let prev_deg = angle_at((frame + LOOP - 1) % LOOP);
    let swing_speed = a_deg - prev_deg;
    let a = a_deg * DEG;

    draw_trail(frame, count, smooth_it);
    warrior(a, swing_speed);

    // Gleaming steel blade drawn on top of its own silk trail.
    let now = history[frame % CAP];
    draw_steel_blade(a, now, swing_speed);

    // Crisp stored tip sample dots (dark rim + golden core so they pop cleanly over bright stone!).
    for i in count {
        let p = stored(frame, i, count);
        let u = (i + 1.0) / (count * 1.0);
        opacity(0.45 + 0.55 * u);
        ell(p.tx, p.ty, 1.35, 1.35, "#0d1629");
        ell(p.tx, p.ty, 0.8, 0.8, "#ffe052");
    }
    opacity(1.0);

    // Clean dark translucent HUD pills.
    opacity(0.82);
    round_rect(3.0, 3.0, 53.0, 9.5, 2.0, "#0b1120");
    round_rect(109.0, 3.0, 48.0, 9.5, 2.0, "#0b1120");
    opacity(1.0);
    box(3.0, 3.0, 53.0, 9.5, "#6b88b8");
    box(109.0, 3.0, 48.0, 9.5, if smooth_it { "#52e8b8" } else { "#ff7aa8" });
    label("POINTS", 6.5, 5.6, "#a6bddb", 3.8);
    label_number(count, 0, 52.5, 5.4, WHITE, 4.2, 2.0);
    label(if smooth_it { "CURVE SPLINE" } else { "STRAIGHT" }, 133.0, 5.6, if smooth_it { "#6effcc" } else { "#ff8eb8" }, 3.7, 1.0);
}
