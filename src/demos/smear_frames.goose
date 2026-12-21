namespace smear_frames_lesson;
import stage;
import sparring;
import std;
import math;

// A quick attack is only a few frames long. At 60 frames a second a swing that takes 50
// milliseconds is three drawings, and each one is far from the last, so the blade seems to jump.
// A smear frame fixes that: the in-between drawing stretches the blade into the arc it crosses,
// and the eye joins the poses into one fast motion.
// The animation below is a plain list of poses, one per frame. Slow it down to see the frames.

let FPS = 60.0;
let LOOP = 40;       // frames in the whole animation
let SWING = 17;      // the swing is frames 17, 18 and 19
let DEG = PI / 180.0;

// Where the blade points in each frame, in degrees from straight up, clockwise.
fn blade_angle(f: i64) -> f64 {
    if f < SWING { return mix_value(-35.0, -55.0, ease_in_out(f / 16.0)); }  // wind up
    if f == 17 { return 5.0; }
    if f == 18 { return 70.0; }
    if f == 19 { return 125.0; }                                                // the hit
    if f < 33 { return mix_value(125.0, 105.0, (f - 19) / 13.0); }              // follow through
    return mix_value(105.0, -35.0, ease_in_out((f - 33) / 7.0));                // come back
}

// A thick line, drawn as a quad.
fn bar(x1: f64, y1: f64, x2: f64, y2: f64, w: f64, col: const u8[:]) {
    let len = max(0.001, hypot(x2 - x1, y2 - y1));
    let nx = -(y2 - y1) / len * w / 2;
    let ny = (x2 - x1) / len * w / 2;
    quad(x1 + nx, y1 + ny, x2 + nx, y2 + ny, x2 - nx, y2 - ny, x1 - nx, y1 - ny, col);
}

// Lush multi-layered painterly white / cyan / gold crescent smear arc!
// Thin and wispy where the blade came from, sweeping wide and blazing bright at the leading edge.
fn smear(hx: f64, hy: f64, from: f64, to: f64) {
    let slices = 30;
    // Layer 1: Wide painterly cyan-azure energy crescent sweep.
    for i in slices {
        let u0 = i / (slices * 1.0);
        let u1 = (i + 1.0) / slices;
        let a0 = mix_value(from, to, u0) * DEG;
        let a1 = mix_value(from, to, u1) * DEG;
        let k = u1;
        let inner = 32.5 - 22.0 * pow(k, 0.78);
        let outer = 34.5 + 1.2 * sin(k * PI);
        opacity(0.14 + 0.68 * k);
        quad(
            hx + inner * sin(a0), hy - inner * cos(a0),
            hx + outer * sin(a0), hy - outer * cos(a0),
            hx + outer * sin(a1), hy - outer * cos(a1),
            hx + inner * sin(a1), hy - inner * cos(a1),
            "#2cb8ff"
        );
    }
    // Layer 2: Painterly golden accent ribbon carved along the middle-outer arc!
    additive(true);
    for i in slices {
        let u0 = i / (slices * 1.0);
        let u1 = (i + 1.0) / slices;
        let a0 = mix_value(from, to, u0) * DEG;
        let a1 = mix_value(from, to, u1) * DEG;
        let k = u1;
        let r_in = 31.5 - 12.5 * pow(k, 0.9);
        let r_out = 33.8 - 2.5 * (1.0 - k);
        opacity(0.12 + 0.75 * k * k);
        quad(
            hx + r_in * sin(a0), hy - r_in * cos(a0),
            hx + r_out * sin(a0), hy - r_out * cos(a0),
            hx + r_out * sin(a1), hy - r_out * cos(a1),
            hx + r_in * sin(a1), hy - r_in * cos(a1),
            "#ffd95c"
        );
    }
    // Layer 3: Brilliant pure-white painterly smear crest right behind the leading steel edge!
    for i in slices {
        let u0 = i / (slices * 1.0);
        let u1 = (i + 1.0) / slices;
        if u1 < 0.22 { continue; }
        let a0 = mix_value(from, to, u0) * DEG;
        let a1 = mix_value(from, to, u1) * DEG;
        let k = (u1 - 0.22) / 0.78;
        let r_in = 33.0 - 15.0 * pow(k, 1.15);
        let r_out = 34.4;
        opacity(0.22 + 0.78 * k);
        quad(
            hx + r_in * sin(a0), hy - r_in * cos(a0),
            hx + r_out * sin(a0), hy - r_out * cos(a0),
            hx + r_out * sin(a1), hy - r_out * cos(a1),
            hx + r_in * sin(a1), hy - r_in * cos(a1),
            "#ffffff"
        );
    }
    // Painterly ink-brush speed streaks trailing along the outer crescent rim.
    let tip_a = to * DEG;
    opacity(0.75);
    radial_glow(hx + 32.0 * sin(tip_a), hy - 32.0 * cos(tip_a), 9.0, "#fff8d6", "#00000000");
    additive(false);
    opacity(1.0);
}

// Expressive stylized castle-dojo warrior, drawn with feet at (0, 0) in whatever scale the caller sets.
fn swordsman(f: i64, smeared: bool) {
    let a = blade_angle(f);
    let r = a * DEG;
    let lean = (a-35.0)/90.0;
    let arm = (25.0 + a*0.4)*DEG;
    let hx = 9+10*sin(arm);
    let hy = -24-10*cos(arm);
    let wave = 2.4*sin(f*PI/10)-0.025*(a-blade_angle((f+LOOP-4)%LOOP));
    if smeared && (f == 17 || f == 18) { smear(hx, hy, blade_angle(f-1), a); }
    sparring::duelist(hx,hy,lean,wave);

    // Ornate golden katana guard & gleaming two-tone steel blade.
    let tx = hx + 33.0 * sin(r);
    let ty = hy - 33.0 * cos(r);
    // Dark hilt grip behind hand.
    bar(hx - 4.5 * sin(r), hy + 4.5 * cos(r), hx, hy, 1.8, "#261d24");
    bar(hx - 3.6 * cos(r), hy - 3.6 * sin(r), hx + 3.6 * cos(r), hy + 3.6 * sin(r), 1.9, "#7d4f10");
    bar(hx - 3.2 * cos(r), hy - 3.2 * sin(r), hx + 3.2 * cos(r), hy + 3.2 * sin(r), 1.2, "#ffe066");
    // Dark outline + two-tone steel blade facets.
    tri(hx + 1.9 * cos(r), hy + 1.9 * sin(r), hx - 1.9 * cos(r), hy - 1.9 * sin(r), tx + 0.8 * sin(r), ty - 0.8 * cos(r), "#1b2438");
    tri(hx, hy, hx - 1.4 * cos(r), hy - 1.4 * sin(r), tx, ty, "#8da8cc");
    tri(hx, hy, hx + 1.4 * cos(r), hy + 1.4 * sin(r), tx, ty, "#ffffff");
}

export "smear-frames" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let smeared = toggle("smear");
    let speed = number_control("speed", 0.2);
    // The game clock: whole frames only. This is the whole trick of the lesson: there is no
    // frame between 17 and 18 to draw anything else in.
    let frame = (floor(time * speed * FPS) as i64) % LOOP;

    // Sunlit stone castle terrace (Blender 3D scene).
    grad_rect(0.0, 0.0, W, H, "#2e5478", "#7d776c");
    draw_image("bg/courtyard.webp", 0.0, 0.0, W, H);
    // Subtle sunlit warmth from upper-left.
    additive(true);
    opacity(0.22);
    radial_glow(24.0, 12.0, 52.0, "#ffefc4", "#00000000");
    additive(false);
    opacity(1.0);

    // Main warrior performing the lightning sword slash on the castle terrace!
    save();
    translate(68,60);
    scale(0.86,0.86);
    swordsman(frame, smeared);
    restore();

    // Crisp framed 5-frame cinema filmstrip breakdown along the bottom!
    opacity(0.92);
    rect(0.0, 63.0, W, 37.0, "#090c16");
    opacity(1.0);
    line_w(0.0, 63.0, W, 63.0, "#687a9e", 0.9);

    // Filmstrip sprocket holes along top and bottom rails.
    for s in 16 {
        let sx = 3.0 + s * 10.0;
        round_rect(sx, 64.2, 4.2, 1.5, 0.4, "#242c42");
        round_rect(sx, 97.6, 4.2, 1.5, 0.4, "#242c42");
    }

    // The 5 poses across the swing (frames 16..20), framed inside crisp film cells!
    for i in 5 {
        let f = 16 + i;
        let x = 9.0 + i * 29.5;
        let active = f == frame;
        let is_smear_cell = smeared && (f == 17 || f == 18);

        // Mini castle-terrace backdrop inside each filmstrip frame so the warrior & smear pop!
        grad_rect(x, 67.2, 26.5, 25.0, "#1d3152", "#2b3248");
        rect(x, 86.2, 26.5, 6.0, "#4b4a4c");
        line_w(x, 86.2, x + 26.5, 86.2, "#787882", 0.5);

        save();
        translate(x + 9.5, 90.0);
        scale(0.31, 0.31);
        swordsman(f, smeared);
        restore();

        // Crisp film frame border (glowing gold double-frame on the currently playing frame!).
        if active {
            box(x - 1.2, 66.0, 28.9, 27.4, "#ffd94a");
            box(x - 0.3, 66.9, 27.1, 25.6, "#fff7c2");
        } else {
            box(x, 67.2, 26.5, 25.0, if is_smear_cell { "#4ac8ff" } else { "#465475" });
        }

        // Tiny micro-badge highlighting the two smear frames!
        if is_smear_cell {
            opacity(0.84);
            rect(x + 1.0, 68.0, 15.0, 4.0, "#0b1a2e");
            opacity(1.0);
            label("SMEAR", x + 2.2, 68.7, "#6ee6ff", 2.6);
        }

        // Frame number centered neatly below each cell.
        label_number(f, 0, x + 13.25, 93.2, if active { "#ffe052" } else { "#9cb0d4" }, 3.5, 1.0);
    }

    // Clean top HUD pills.
    opacity(0.82);
    round_rect(3.0, 3.0, 40.0, 9.5, 2.0, "#0b1120");
    round_rect(109.0, 3.0, 48.0, 9.5, 2.0, "#0b1120");
    opacity(1.0);
    box(3.0, 3.0, 40.0, 9.5, "#6b88b8");
    box(109.0, 3.0, 48.0, 9.5, "#6b88b8");
    label("FRAME", 6.2, 5.5, "#a6bddb", 3.8);
    label_number(frame, 0, 39.5, 5.4, if frame == 17 || frame == 18 { "#ffe052" } else { WHITE }, 4.2, 2.0);
    label("SPEED", 112.5, 5.5, "#a6bddb", 3.8);
    label_number(speed, 2, 153.5, 5.4, WHITE, 4.2, 2.0);
}
