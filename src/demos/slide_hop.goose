namespace slide_hop_lesson;
import stage;
import kit;
import std;
import math;

let RUN = 50.0;            // top running speed, in units per second
let ACC = 220.0;
let RUN_FRICTION = 100.0;  // on foot, speed above the run limit bleeds away quickly
let SLIDE_FRICTION = 7.0;  // in a slide it hardly bleeds at all
let DRAG = 0.035;          // a little air and ground drag, so the speed cannot grow forever
let MIN_SLIDE = 38.0;      // too slow to start a slide
let COOLDOWN = 1.1;        // seconds before a slide gives its boost again
let JUMP = 105.0;
let GRAVITY = 420.0;
let LOOP = 9.0;
let GY = 80.0;             // the ground line on screen
let CAM = 52.0;            // where the runner stands on screen

// Ground, slide and air, with the speed carried between them.
struct Spark { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, born: f64 = -9 }

struct World {
    x: f64 = 0, v: f64 = 0, h: f64 = 0, vh: f64 = 0,
    state: i64 = 0,            // 0 running, 1 sliding, 2 in the air
    st: f64 = 0, cool: f64 = 0,
    pace: f64 = 0, pace_v: f64 = 0,
    hist: f64[60] = [0.0; 60], hist_n: i64 = 0, hist_clock: f64 = 0,
    sparks: Spark[24] = [Spark {}; 24], head: i64 = 0, spark_clock: f64 = 0,
}
var w = World {};

// Run, crouch as soon as there is speed, and jump when the slide has had its moment.
fn replay(world: World) -> Input {
    let t = sim_time();
    if t < 0.7 { return Input { x: 1 }; }
    // With the slide off, the same inputs end up hopping on foot instead.
    let ready = world.state != 2 && world.st > 0.62;
    return Input { x: 1, y: 1, jump: ready };
}

fn start_slide(boost: f64) {
    w.state = 1;
    w.st = 0;
    // The boost: a small push the first time you slide, then a cooldown.
    if w.cool <= 0 {
        w.v += boost;
        w.cool = COOLDOWN;
    }
}

fn step(ctrl: Pad, on: bool, boost: f64) {
    let crouch = ctrl.y > 0.5;
    w.st += STEP;
    w.cool = max(0.0, w.cool - STEP);
    if w.state == 2 {
        // In the air nothing slows you but drag, so a jump out of a slide keeps the speed.
        w.vh -= GRAVITY * STEP;
        w.h += w.vh * STEP;
        w.v -= w.v * DRAG * STEP;
        if w.h <= 0 && w.vh < 0 {
            w.h = 0;
            w.vh = 0;
            w.state = 0;
            w.st = 0;
            // Land with crouch held and the next slide starts at once, before the run friction bites.
            if on && crouch && w.v > MIN_SLIDE { start_slide(boost); }
        }
    } else {
        if w.state == 0 {
            if ctrl.x > 0 && w.v < RUN {
                w.v = min(RUN, w.v + ACC * STEP);
            } else if w.v > RUN {
                w.v = max(RUN, w.v - RUN_FRICTION * STEP);
            }
            if on && crouch && w.v > MIN_SLIDE { start_slide(boost); }
        } else {
            w.v -= SLIDE_FRICTION * STEP + w.v * DRAG * STEP;
            if !crouch || w.v < MIN_SLIDE * 0.7 {
                w.state = 0;
                w.st = 0;
            }
        }
        if ctrl.jump_pressed {
            w.vh = JUMP;
            w.state = 2;
            w.st = 0;
        }
    }
    w.x += w.v * STEP;
    // The pace runner: plain running, no tricks, for comparison.
    w.pace_v = min(RUN, w.pace_v + ACC * STEP);
    w.pace += w.pace_v * STEP;
    if w.state == 1 {
        w.spark_clock += STEP;
        if w.spark_clock > 0.025 {
            w.spark_clock = 0;
            let k = w.head;
            w.sparks[k] = Spark { w.x - 6, 0, -20 - 25 * ((k * 7) % 5) / 4.0, 18 + 6 * ((k * 3) % 4), sim_time() };
            w.head = (k + 1) % 24;
        }
    }
    w.hist_clock += STEP;
    if w.hist_clock >= 0.1 {
        w.hist_clock = 0;
        if w.hist_n < 60 {
            w.hist[w.hist_n] = w.v;
            w.hist_n += 1;
        } else {
            for i in 59 { w.hist[i] = w.hist[i + 1]; }
            w.hist[59] = w.v;
        }
    }
}

fn draw_thruster(tx: f64, ty: f64, len: f64, angle: f64) {
    save();
    translate(tx, ty);
    rotate(angle);
    additive(true);
    opacity(0.7);
    radial_glow(-len * 0.4, 0.0, len * 0.9, "#2beeff", "#0088ff00");
    opacity(0.95);
    tri(0.0, -2.5, 0.0, 2.5, -len * 1.15, 0.0, "#2be8ff");
    tri(0.0, -1.3, 0.0, 1.3, -len * 0.75, 0.0, "#ffffff");
    additive(false);
    opacity(1.0);
    restore();
}

// Sleek armored Titanfall 2 SRS Pilot with cyan T-visor helmet & jump-kit thruster flames!
fn draw_pilot(x: f64, h: f64, state: i64, run_clock: f64, ghost: bool) {
    let y = GY - h;
    let suit = if ghost { "#5c6c7d" } else { "#202a36" };
    let plate = if ghost { "#8ea2b5" } else { "#d4e0eb" };
    let accent = if ghost { "#7a8fa3" } else { "#4e6375" };
    let visor = if ghost { "#a8c6db" } else { "#36f2ff" };

    // Ground shadow beneath the Pilot.
    let sh = clamp(1.0 - h / 55.0, 0.3, 1.0);
    opacity((if ghost { 0.22 } else { 0.5 }) * sh);
    ell(x, GY + 1.0, (if state == 1 { 12.0 } else { 7.5 }) * sh, 1.8 * sh, "#04080e");
    opacity(if ghost { 0.45 } else { 1.0 });

    if state == 1 {
        // Low aggressive Titanfall power-slide with blazing jump-kit thruster jet!
        if !ghost {
            let flame = 10.0 + sin(run_clock * 48.0) * 2.5;
            draw_thruster(x - 7.5, y - 4.4, flame, 0.14);
        }
        // Extended front armored leg & tucked trailing knee skimming the floor.
        line_w(x + 1.0, y - 3.6, x + 13.5, y - 1.6, suit, 3.2);
        line_w(x + 5.0, y - 3.0, x + 12.5, y - 1.8, plate, 1.8);
        line_w(x - 1.0, y - 3.2, x - 8.0, y - 1.6, suit, 2.8);
        // Low reclined armored Pilot torso & jump-kit pack.
        quad(x - 8.5, y - 5.6, x + 4.0, y - 7.8, x + 5.2, y - 3.2, x - 7.0, y - 2.0, suit);
        quad(x - 4.5, y - 6.0, x + 3.4, y - 7.2, x + 4.0, y - 4.2, x - 3.8, y - 3.4, plate);
        // Waist jump-kit pod.
        round_rect(x - 9.0, y - 6.8, 4.2, 3.6, 0.9, accent);
        // Signature Pilot helmet with glowing cyan visor.
        ell(x + 6.8, y - 7.8, 3.6, 3.4, plate);
        ring_w(x + 6.8, y - 7.8, 3.6, "#141c24", 0.65);
        quad(x + 6.8, y - 9.2, x + 10.6, y - 8.4, x + 10.2, y - 6.5, x + 6.4, y - 7.2, visor);
    } else if state == 2 {
        // Airborne tucked slide-hop with glowing jump-kit exhaust!
        if !ghost {
            let flame = 9.0 + sin(run_clock * 52.0) * 2.2;
            draw_thruster(x - 4.5, y - 11.5, flame, 0.35);
        }
        // Tucked parkour legs.
        line_w(x - 0.5, y - 8.0, x + 6.0, y - 5.2, suit, 3.0);
        line_w(x + 6.0, y - 5.2, x + 3.0, y - 1.8, plate, 2.2);
        line_w(x - 1.5, y - 8.0, x - 5.5, y - 3.5, suit, 2.8);
        // Forward-leaning armored torso & jump-kit.
        quad(x - 4.5, y - 16.5, x + 4.8, y - 15.8, x + 3.5, y - 7.5, x - 4.2, y - 8.0, suit);
        quad(x - 2.8, y - 15.8, x + 4.2, y - 15.2, x + 3.2, y - 10.0, x - 2.2, y - 10.5, plate);
        round_rect(x - 6.4, y - 13.8, 3.6, 4.4, 0.9, accent);
        // Pilot helmet & glowing cyan T-visor.
        ell(x + 2.8, y - 19.5, 3.6, 3.5, plate);
        ring_w(x + 2.8, y - 19.5, 3.6, "#141c24", 0.65);
        quad(x + 3.0, y - 20.8, x + 6.6, y - 20.2, x + 6.2, y - 18.2, x + 2.8, y - 18.8, visor);
    } else {
        // Sprinting Pilot stride.
        let s = sin(run_clock * 14.0);
        let lift1 = abs(cos(run_clock * 14.0)) * 2.2;
        let lift2 = abs(sin(run_clock * 14.0)) * 2.2;
        if !ghost {
            draw_thruster(x - 4.8, y - 12.5, 4.8, 0.08);
        }
        // Articulated sprinting legs.
        line_w(x, y - 7.5, x + 5.5 * s, y - 1.0 - lift1, suit, 2.9);
        line_w(x, y - 7.5, x - 5.5 * s, y - 1.0 - lift2, accent, 2.8);
        // Torso & armor breastplate.
        quad(x - 4.2, y - 17.5, x + 4.4, y - 17.0, x + 3.2, y - 7.2, x - 3.6, y - 7.5, suit);
        quad(x - 2.5, y - 16.8, x + 3.8, y - 16.3, x + 2.8, y - 10.4, x - 2.0, y - 10.8, plate);
        round_rect(x - 6.0, y - 14.5, 3.4, 4.6, 0.8, accent);
        // Helmet & visor.
        ell(x + 2.0, y - 20.6, 3.6, 3.5, plate);
        ring_w(x + 2.0, y - 20.6, 3.6, "#141c24", 0.65);
        quad(x + 2.2, y - 21.8, x + 5.8, y - 21.2, x + 5.4, y - 19.3, x + 2.0, y - 19.8, visor);
    }
    opacity(1.0);
}

fn draw_gauntlet_floor(fast: f64) {
    // Subtle scrolling holographic distance gates inside the corridor for strong velocity parallax.
    for k in 6 {
        let gx = ((k * 42.0 - w.x * 0.65) % 252.0 + 252.0) % 252.0 - 30.0;
        opacity(0.24);
        line_w(gx, 26.0, gx, GY, "#3be8ff", 1.1);
        line_w(gx, GY - 10.0, gx + 4.0, GY - 10.0, "#ffaa33", 0.9);
    }
    opacity(1.0);

    // Metallic titanium Gauntlet floor deck at GY = 80.
    grad_rect(0.0, GY, 160.0, 20.0, "#1d2733", "#0b1017");
    // Glowing cyan deck edge rail.
    additive(true);
    opacity(0.35 + 0.25 * fast);
    rect(0.0, GY - 1.2, 160.0, 3.4, "#2be8ff");
    additive(false);
    opacity(1.0);
    rect(0.0, GY, 160.0, 1.3, "#6bf6ff");

    // Scrolling metallic panel seams & glowing Titanfall floor speed chevrons (>>>)!
    let chev_col = if w.v > RUN + 2.0 { "#ffd647" } else { "#36e8ff" };
    for k in 14 {
        let px = ((k * 18.0 - w.x) % 252.0 + 252.0) % 252.0 - 30.0;
        line_w(px, GY + 1.5, px - 7.0, 100.0, "#101720", 0.8);
        // Illuminated floor speed chevron.
        let cy = GY + 9.5;
        opacity(0.65 + 0.3 * fast);
        line_w(px + 2.0, cy - 3.0, px + 6.5, cy, chev_col, 1.3);
        line_w(px + 2.0, cy + 3.0, px + 6.5, cy, chev_col, 1.3);
        opacity(0.32 + 0.25 * fast);
        line_w(px - 2.5, cy - 3.0, px + 2.0, cy, chev_col, 1.0);
        line_w(px - 2.5, cy + 3.0, px + 2.0, cy, chev_col, 1.0);
    }
    opacity(1.0);
}

fn draw_hud() {
    // Top-Right Sci-Fi Titanfall Speedometer & Live Velocity Graph HUD!
    let gx = 82.0;
    let gy = 3.0;
    let gw = 75.0;
    let gh = 34.0;
    opacity(0.86);
    round_rect(gx, gy, gw, gh, 2.2, "#071018");
    opacity(1.0);
    box(gx, gy, gw, gh, "#24546b");
    // Crisp cyan tactical corner brackets.
    line_w(gx, gy, gx + 6.0, gy, "#38f0ff", 1.2);
    line_w(gx + gw - 6.0, gy, gx + gw, gy, "#38f0ff", 1.2);
    line_w(gx, gy + gh, gx + 6.0, gy + gh, "#38f0ff", 1.2);
    line_w(gx + gw - 6.0, gy + gh, gx + gw, gy + gh, "#38f0ff", 1.2);

    // Graph area inside telemetry glass.
    let plot_x = gx + 3.0;
    let plot_w = gw - 6.0;
    let plot_bot = gy + gh - 3.0;
    let plot_h = 22.0;
    let top = 150.0;

    // Subtle horizontal gridlines + dashed RUN speed limit line.
    opacity(0.28);
    line_w(plot_x, plot_bot - plot_h * 0.5, plot_x + plot_w, plot_bot - plot_h * 0.5, "#3685a3", 0.5);
    opacity(1.0);
    let run_y = plot_bot - RUN / top * plot_h;
    line_w(plot_x, run_y, plot_x + plot_w, run_y, "#8fa8bf", 0.7, 2.2, 2.0);

    // Glowing velocity history curve: emerald at/below RUN, blazing gold above RUN!
    for i in 1..w.hist_n {
        let a = w.hist[i - 1];
        let b = w.hist[i];
        let col = if b > RUN + 2.0 { "#ffd84d" } else { "#3ef09a" };
        let x0 = plot_x + (i - 1) * plot_w / 59.0;
        let y0 = plot_bot - clamp(a / top, 0.0, 1.0) * plot_h;
        let x1 = plot_x + i * plot_w / 59.0;
        let y1 = plot_bot - clamp(b / top, 0.0, 1.0) * plot_h;
        line_w(x0, y0, x1, y1, col, 1.35);
    }
    if w.hist_n > 0 {
        let last_v = w.hist[w.hist_n - 1];
        let hx = plot_x + (w.hist_n - 1) * plot_w / 59.0;
        let hy = plot_bot - clamp(last_v / top, 0.0, 1.0) * plot_h;
        ell(hx, hy, 1.5, 1.5, if last_v > RUN + 2.0 { "#fff09e" } else { "#9effcc" });
    }

    // Header telemetry text.
    label("SPEED", gx + 4.0, gy + 2.6, "#6befff", 3.8);
    label_number(w.v, 0, gx + gw - 4.0, gy + 2.0, if w.v > RUN + 2.0 { "#ffe059" } else { WHITE }, 5.0, 2.0);

    // Top-Left Lead Distance Telemetry Pill!
    opacity(0.86);
    round_rect(17.0, 3.0, 50.0, 10.5, 2.2, "#071018");
    opacity(1.0);
    rect(17.0, 3.0, 2.4, 10.5, if w.x > w.pace + 2.0 { "#ffd84d" } else { "#36e8ff" });
    box(17.0, 3.0, 50.0, 10.5, "#24546b");
    label("AHEAD", 22.0, 5.4, "#80dfff", 3.8);
    label_number(w.x - w.pace, 0, 64.0, 4.7, if w.x > w.pace + 1.0 { "#ffe059" } else { WHITE }, 5.0, 2.0);
}

export "slide-hop" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let on = toggle("slide");
    let boost = number_control("boost", 22);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(replay(w)), on, boost); }

    // Futuristic Titanfall 2 Pilot Gauntlet corridor backdrop.
    grad_rect(0.0, 0.0, 160.0, 100.0, "#101720", "#1b2633");
    draw_image("bg/titanfall-gauntlet.webp", 0.0, 0.0, 160.0, 100.0);
    // Subtle dark tactical contrast glaze so cyan thrusters, Pilot & telemetry pop cleanly.
    opacity(0.24);
    rect(0.0, 0.0, 160.0, 100.0, "#060c14");
    opacity(1.0);

    let fast = clamp((w.v - RUN) / 60.0, 0.0, 1.0);
    draw_gauntlet_floor(fast);

    // Kinetic slipstream speed lines streaming past as Pilot breaks past run speed!
    additive(true);
    for k in 8 {
        let lx = ((k * 37.0 - w.x * 1.8) % 210.0 + 210.0) % 210.0 - 30.0;
        let ly = 22.0 + (k * 17) % 52;
        opacity(0.12 + 0.45 * fast);
        line_w(lx, ly, lx + 8.0 + 30.0 * fast, ly, if k % 2 == 0 { "#6bf6ff" } else { "#ffffff" }, 0.75);
    }
    additive(false);
    opacity(1.0);

    // Holographic Pace Pilot (plain runner for comparison).
    let pace_x = CAM + (w.pace - w.x);
    if pace_x > -14.0 && pace_x < 174.0 {
        draw_pilot(pace_x, 0.0, 0, sim_time(), true);
    }

    // Bright sliding friction sparks flying backward off the Pilot's armored greaves!
    additive(true);
    for i in 24 {
        let s = w.sparks[i];
        let age = sim_time() - s.born;
        if age >= 0 && age < 0.4 {
            let fade = 1.0 - age / 0.4;
            let sx = CAM + (s.x - w.x) + s.vx * age;
            let sy = GY - 1.0 - (s.vy * age - 200.0 * age * age);
            if sy < GY + 1.0 {
                opacity(fade * 0.95);
                line_w(sx, sy, sx + 3.2, sy + 0.6, if i % 3 == 0 { "#5ef6ff" } else { "#ffcf4d" }, 1.2 * fade + 0.4);
                ell(sx, sy, 0.9 * fade + 0.3, 0.9 * fade + 0.3, "#ffffff");
            }
        }
    }
    additive(false);
    opacity(1.0);

    // Active Titanfall 2 Pilot!
    draw_pilot(CAM, w.h, w.state, sim_time(), false);

    draw_hud();
    signal_jump(clock.prev.jump);
}
