namespace paper_flip_lesson;
import stage;
import std;
import math;

let SIZE = 3.0;          // screen pixels per sprite pixel
let FEET = 81.0;
let TURN = 0.55;         // seconds a full turn takes at normal speed
let HOLD = 1.9;          // seconds the cards stand still between turns when nobody is pointing
let CARD_W = 12.0 * SIZE;
let CARD_H = 12.0 * SIZE;

// One card per side: the left one flips instantly, the right one turns like paper.
var turn = 0.0;          // 0 faces right, PI faces left
var goal = 0.0;
var wait_left = 1.0;
var shade = 0.5;

// The card turns about its vertical axis, so its screen width is cos(angle). It passes through
// zero (edge on) and comes out the other side mirrored, because the width goes negative.
fn paper_width(angle: f64) -> f64 { return cos(angle); }

// Paper Mario hanging painted cloud cut-out with white sticker rim and theater string.
fn draw_paper_cloud(x: f64, y: f64, s: f64) {
    // Suspension thread up to the theater flies
    line_w(x, 0.0, x, y - 4.0 * s, "rgba(255,255,255,0.45)", 0.45);
    // Soft cardboard shadow
    opacity(0.2);
    ell(x + 1.2, y + 1.2, 11.5 * s, 4.8 * s, "#235185");
    ell(x - 4.5 * s + 1.2, y + 1.8 * s + 1.2, 6.5 * s, 3.8 * s, "#235185");
    ell(x + 5.2 * s + 1.2, y + 1.6 * s + 1.2, 6.0 * s, 3.6 * s, "#235185");
    opacity(1.0);
    // Thick white paper cutout border
    ell(x, y, 11.5 * s, 5.2 * s, "#fffdf5");
    ell(x - 5.0 * s, y + 1.4 * s, 6.8 * s, 4.0 * s, "#fffdf5");
    ell(x + 5.4 * s, y + 1.3 * s, 6.4 * s, 3.8 * s, "#fffdf5");
    // Soft painted cloud interior tint
    ell(x, y + 0.4 * s, 9.8 * s, 3.9 * s, "#eaf6ff");
    ell(x - 4.5 * s, y + 1.6 * s, 5.4 * s, 2.8 * s, "#d8eeff");
    ell(x + 4.8 * s, y + 1.5 * s, 5.0 * s, 2.6 * s, "#d8eeff");
    // Cute tiny paper star rivet
    ell(x, y - 2.8 * s, 0.9 * s, 0.9 * s, "#ffe066");
}

// Cardboard storybook tree cutout pinned onto the pop-up hills.
fn draw_paper_tree(x: f64, y: f64, s: f64) {
    // Cardboard drop shadow
    opacity(0.25);
    ell(x + 1.4 * s, y - 9.0 * s, 6.5 * s, 7.2 * s, "#133d23");
    opacity(1.0);
    // White sticker rim
    round_rect(x - 2.3 * s, y - 5.5 * s, 4.6 * s, 6.0 * s, 1.0 * s, "#fffaf0");
    ell(x, y - 10.2 * s, 6.6 * s, 7.0 * s, "#fffaf0");
    // Painted trunk & lush leafy canopy
    round_rect(x - 1.5 * s, y - 5.0 * s, 3.0 * s, 5.2 * s, 0.6 * s, "#8c5228");
    ell(x, y - 10.2 * s, 5.6 * s, 6.0 * s, "#2ea84e");
    ell(x - 1.3 * s, y - 11.8 * s, 3.6 * s, 3.8 * s, "#5cd466");
    ell(x - 2.0 * s, y - 13.0 * s, 1.4 * s, 1.4 * s, "#a4f082");
}

// Charming sunlit Paper Mario pop-up storybook theater stage.
fn draw_storybook_stage(time: f64) {
    // Bright sunlit storybook sky gradient
    grad_rect(0, 0, 160, 68, "#3e9eff", "#b5e6ff");

    // Warm smiling storybook sun glowing softly behind the clouds
    additive(true);
    radial_glow(130.0, 18.0, 26.0, "rgba(255,244,160,0.65)", "rgba(255,220,100,0.0)");
    additive(false);
    ell(130.0, 18.0, 8.2, 8.2, "#fff9dc");
    ell(130.0, 18.0, 6.8, 6.8, "#ffe252");

    // Gentle swaying suspended cardboard clouds
    let sway = sin(time * 0.9) * 1.4;
    draw_paper_cloud(32.0 + sway, 18.0, 1.0);
    draw_paper_cloud(84.0 - sway * 0.7, 13.5, 0.82);
    draw_paper_cloud(134.0 + sway * 0.8, 22.0, 0.92);

    // Far pop-up cardboard hills with crisp white cutout edges
    ell(36.0, 72.0, 48.0, 29.0, "#fff8eb");
    ell(36.0, 73.2, 46.8, 27.8, "#60c492");
    ell(32.0, 64.0, 28.0, 14.0, "#7cd9a6");

    ell(126.0, 72.0, 50.0, 31.0, "#fff8eb");
    ell(126.0, 73.2, 48.8, 29.8, "#54ba8a");
    ell(120.0, 63.0, 28.0, 15.0, "#72d1a0");

    // Midground vibrant emerald storybook hill + cardboard trees
    opacity(0.22);
    ell(80.0, 73.0, 64.0, 21.5, "#154728");
    opacity(1.0);
    ell(80.0, 75.5, 62.0, 21.5, "#fffaf0");
    ell(80.0, 76.7, 60.6, 20.3, "#36b355");
    ell(76.0, 68.0, 36.0, 9.0, "#55cf64");

    draw_paper_tree(18.0, 67.5, 0.95);
    draw_paper_tree(66.0, 67.5, 0.78);
    draw_paper_tree(144.0, 67.5, 0.98);

    // Warm sunlit wooden theater stage floor (y = 66..100)
    grad_rect(0, 66.0, 160, 34.0, "#cf914e", "#874e20");
    // Crisp stage horizon trim molding
    rect(0, 65.2, 160, 1.8, "#5e3313");
    rect(0, 66.2, 160, 0.8, "#f0bd7d");

    // Perspective wooden stage planks
    for k in 1..4 {
        let py = 67.0 + k * 7.8;
        line_w(0, py, 160, py, "rgba(74,38,14,0.34)", 0.6);
        line_w(0, py + 0.7, 160, py + 0.7, "rgba(255,222,168,0.18)", 0.5);
    }
    for i in 11 {
        let tx = 8.0 + i * 14.4;
        let bx = 80.0 + (tx - 80.0) * 1.42;
        line_w(tx, 66.8, bx, 100.0, "rgba(74,38,14,0.28)", 0.65);
    }

    // Warm golden stage footlight washes illuminating both character cards!
    additive(true);
    radial_glow(40.0, 82.0, 29.0, "rgba(255,232,158,0.26)", "rgba(255,190,90,0.0)");
    radial_glow(120.0, 82.0, 29.0, "rgba(255,232,158,0.26)", "rgba(255,190,90,0.0)");
    additive(false);

    // Classic red velvet theater curtains framing left and right stage edges
    grad_rect(0, 0, 8.5, 100, "#9e1c2e", "#5e0e1b", true);
    grad_rect(151.5, 0, 8.5, 100, "#5e0e1b", "#9e1c2e", true);
    line_w(8.2, 0, 8.2, 100, "#ffd45e", 0.7);
    line_w(151.8, 0, 151.8, 100, "#ffd45e", 0.7);
    // Scalloped crimson top proscenium valance
    for v in 8 {
        ell(10.0 + v * 20.0, 1.5, 12.5, 4.8, "#8c1727");
        arc_stroke(10.0 + v * 20.0, 1.5, 12.2, 0.15, 2.98, "#ffd45e", 0.65);
    }

    // Cute glowing brass theater footlights along the bottom stage edge
    for f in 5 {
        let fx = 20.0 + f * 30.0;
        ell(fx, 98.5, 3.8, 2.0, "#4a2c12");
        ell(fx, 98.0, 2.4, 1.3, "#ffe885");
    }
}

// Die-cut Paper Mario character card with crisp thick white sticker border & 3D paper turn!
fn card(cx: f64, width: f64, frame: f64, instant: bool) {
    // The instant card ignores the angle: it is full width and switches side at the halfway point.
    let w = if instant { if width < 0 { -1.0 } else { 1.0 } } else { width };
    let top = FEET - CARD_H;
    let sx = if abs(w) < 0.001 { 0.001 } else { w };

    save();
    translate(cx, 0);
    // A negative scale mirrors the card: that is the whole flip.
    scale(sx, 1.0);

    // Subtle paper-cut rim shadow right behind the white die-cut sticker
    opacity(0.28);
    actor(0.8, FEET + 0.6, frame, SIZE, "shade", "courier-tail");
    opacity(1.0);

    // Crisp thick white Paper Mario sticker outline (8 radial offsets of pure white silhouette!)
    let border = 1.45;
    actor(-border, FEET, frame, SIZE, "white", "courier-tail");
    actor(border, FEET, frame, SIZE, "white", "courier-tail");
    actor(0.0, FEET - border, frame, SIZE, "white", "courier-tail");
    actor(0.0, FEET + border, frame, SIZE, "white", "courier-tail");
    let diag = border * 0.72;
    actor(-diag, FEET - diag, frame, SIZE, "white", "courier-tail");
    actor(diag, FEET - diag, frame, SIZE, "white", "courier-tail");
    actor(-diag, FEET + diag, frame, SIZE, "white", "courier-tail");
    actor(diag, FEET + diag, frame, SIZE, "white", "courier-tail");

    // Full-color character sprite seated cleanly inside the white sticker border
    actor(0, FEET, frame, SIZE, "base", "courier-tail");

    // Subtle glossy paper sheen sweep on the turning card as it catches stage light
    if !instant {
        let sheen = clamp(1.0 - abs(abs(w) - 0.55) * 3.2, 0.0, 1.0);
        if sheen > 0.02 {
            opacity(sheen * 0.22);
            actor(0, FEET, frame, SIZE, "white", "courier-tail");
            opacity(1.0);
        }
    }
    restore();

    if !instant {
        // Seen edge on, the thick die-cut cardstock shows as a crisp ivory paper edge!
        let edge = clamp(1.0 - abs(w) * 6.5, 0.0, 1.0);
        if edge > 0.0 {
            opacity(edge);
            round_rect(cx - 0.95, top + 2.0, 1.9, CARD_H - 2.5, 0.5, "#fffaf0");
            rect(cx - 0.25, top + 2.5, 0.5, CARD_H - 3.5, "#d8cbb0");
            opacity(1.0);
        }
    }
}

// The shadow is the card's footprint on the floor: as wide as the card is, so it thins with it.
fn shadow(cx: f64, width: f64, instant: bool) {
    let w = if instant { 1.0 } else { abs(width) };
    opacity(shade);
    ell(cx + 1.5, FEET + 1.4, max(1.0, 0.48 * CARD_W * w), 2.9, "#241106");
    opacity(shade * 0.55);
    ell(cx + 1.5, FEET + 1.4, max(1.6, 0.56 * CARD_W * w), 3.7, "#3b1c0a");
    opacity(1.0);
}

// Pointing makes both cards face the pointer. Otherwise they turn on their own, left then right.
fn steer(time: f64, dt: f64, px: f64, hover: bool, speed: f64) {
    if hover {
        goal = if px > 80.0 { 0.0 } else { PI };
        wait_left = 0.6;
    } else {
        wait_left -= dt * speed;
        if wait_left < 0 {
            goal = if goal < 1.0 { PI } else { 0.0 };
            wait_left = HOLD;
        }
    }
    let step = PI / TURN * dt * speed;
    turn = turn + clamp(goal - turn, -step, step);
}

export "paper-flip" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let speed = number_control("speed", 1);
    shade = number_control("shadow", 0.5);
    if time < 0.05 { turn = 0.0; goal = 0.0; wait_left = 0.7; }
    steer(time, min(dt, 0.05), px, hover, speed);

    // Charming Paper Mario pop-up storybook theater stage
    draw_storybook_stage(time);

    let w = paper_width(turn);
    shadow(40, w, true);
    shadow(120, w, false);
    card(40, w, STAND, true);
    card(120, w, STAND, false);

    // Subtle dashed center stage comparison divider
    line_w(80.0, 8.0, 80.0, 94.0, "rgba(255,250,235,0.45)", 0.75, 2.0, 2.2);

    // Crisp pill-backed header badges for both sides
    round_rect(14.0, 7.2, 52.0, 8.4, 2.4, "rgba(18,16,32,0.82)");
    line_w(16.5, 7.6, 63.5, 7.6, SKY, 0.6);
    label("INSTANT FLIP", 40.0, 9.5, "#d8ecff", 3.9, 1);

    round_rect(94.0, 7.2, 52.0, 8.4, 2.4, "rgba(18,16,32,0.82)");
    line_w(96.5, 7.6, 143.5, 7.6, SUN, 0.6);
    label("PAPER TURN", 120.0, 9.5, "#ffea99", 3.9, 1);

    // Sleek turn-width curve gauges under each card: step function on left, cosine on right!
    for i in 2 {
        let cx = 40.0 + 80.0 * i;
        round_rect(cx - 21.0, 85.8, 42.0, 10.6, 2.4, "rgba(16,12,24,0.84)");
        line_w(cx - 16.0, 91.2, cx + 16.0, 91.2, "rgba(255,255,255,0.22)", 0.5);
        // Plot reference curve (step for left, smooth cos for right)
        for s in 16 {
            let u0 = (s as f64) / 16.0;
            let u1 = (s as f64 + 1.0) / 16.0;
            let x0 = cx - 15.0 + 30.0 * u0;
            let x1 = cx - 15.0 + 30.0 * u1;
            let y0 = 91.2 - 3.2 * (if i == 0 { if u0 < 0.5 { 1.0 } else { -1.0 } } else { cos(u0 * PI) });
            let y1 = 91.2 - 3.2 * (if i == 0 { if u1 < 0.5 { 1.0 } else { -1.0 } } else { cos(u1 * PI) });
            line_w(x0, y0, x1, y1, if i == 0 { "rgba(111,168,255,0.55)" } else { "rgba(255,212,71,0.65)" }, 0.75);
        }
        // Riding marker dot
        let a = turn / PI;
        let x = cx - 15.0 + 30.0 * a;
        let ww = if i == 0 { if cos(turn) < 0 { -1.0 } else { 1.0 } } else { cos(turn) };
        let dy = 91.2 - 3.2 * ww;
        ell(x, dy, 2.1, 2.1, "#0d0f1a");
        ell(x, dy, 1.5, 1.5, if i == 0 { SKY } else { SUN });
    }
}
