namespace climb_stamina_lesson;
import stage;
import kit;
import std;
import math;

let WALK = 34.0;
let CLIMB = 12.0;        // climbing speed, units per second
let DRAIN = 24.0;        // stamina spent per second of climbing
let LEAP_COST = 18.0;    // a leap is a chunk, taken all at once
let LEAP_RISE = 11.0;    // and carries you this far up
let REFILL = 25.0;       // stamina regained per second on flat ground
let LOOP = 15.0;

// A cliff of three faces. FACE is where each wall stands, FLOOR is the height of each flat part:
// the ground, two ledges and the top.
let FACE = [58.0, 92.0, 124.0];
let FLOOR = [88.0, 66.0, 44.0, 24.0];

struct World {
    mode: i64 = 0,           // 0 on flat ground, 1 on a wall, 2 falling
    k: i64 = 0,              // which flat part (or which face) we are on
    x: f64 = 12, y: f64 = 88, vy: f64 = 0,
    stamina: f64 = 60, size: f64 = 60,
    tired: bool = false,     // after running out, the wheel has to fill before you can climb again
    leap_left: f64 = 0, leaps: i64 = 0, slips: i64 = 0, age: f64 = 0, moving: f64 = 0,
}
var w = World {};

// Where this flat part starts and ends along x.
fn flat_from(k: i64) -> f64 { if k == 0 { return 0.0; } return FACE[k - 1] + 3.0; }
fn flat_to(k: i64) -> f64 { if k == 3 { return 157.0; } return FACE[k] - 3.0; }

// The autopilot climbs, leaps once, runs dry on the first ledge because it will not stop to rest,
// then learns and rests to a full wheel before every climb.
fn replay(world: World) -> Input {
    if world.mode == 0 {
        let k = world.k;
        if k == 3 { return Input {}; }
        let patient = world.slips > 0 || k != 1;
        if patient && world.stamina < world.size - 0.5 { return Input {}; }
        if world.x < flat_to(k) - 0.5 { return Input { x: 1 }; }
        return Input { y: -1 };
    }
    if world.mode == 1 {
        let leap = world.k == 0 && world.leaps == 0 && world.y < 82;
        return Input { y: -1, jump: leap };
    }
    return Input {};
}

fn step(ctrl: Pad, limit: bool, size: f64) {
    w.age += STEP;
    w.moving = 0;
    // The size slider changes how big the wheel is; the same drain empties a small one sooner.
    if size != w.size {
        w.stamina = w.stamina * size / w.size;
        w.size = size;
    }
    if w.mode == 0 {
        // Flat ground: walk, and the wheel refills.
        let before = w.x;
        w.x = clamp(w.x + ctrl.x * WALK * STEP, flat_from(w.k), flat_to(w.k));
        w.moving = w.x - before;
        w.stamina = min(w.size, w.stamina + REFILL * STEP);
        if w.stamina >= w.size { w.tired = false; }
        let at_wall = w.k < 3 && w.x >= flat_to(w.k) - 0.5;
        if at_wall && ctrl.y < 0 && !w.tired {
            w.mode = 1;
        }
    } else if w.mode == 1 {
        // On a wall: any wall is climbable, but moving costs stamina.
        w.x = FACE[w.k] - 3.0;
        var rise = 0.0;
        if w.leap_left > 0 {
            rise = 55.0;
            w.leap_left -= STEP;
        } else if ctrl.y < 0 {
            rise = CLIMB;
        } else if ctrl.y > 0 {
            rise = -CLIMB;
        }
        if ctrl.jump_pressed && w.leap_left <= 0 && (w.stamina >= LEAP_COST || !limit) {
            w.leap_left = LEAP_RISE / 55.0;
            w.leaps += 1;
            if limit { w.stamina -= LEAP_COST; }
        }
        w.y -= rise * STEP;
        if rise > 0 {
            if limit { w.stamina -= DRAIN * STEP; }
        }
        // Out of stamina: let go and fall to the ledge below.
        if w.stamina <= 0 && limit {
            w.stamina = 0;
            w.tired = true;
            w.mode = 2;
            w.vy = 0;
            w.slips += 1;
        }
        // The top of the wall: pull up onto the flat part.
        if w.y <= FLOOR[w.k + 1] {
            w.y = FLOOR[w.k + 1];
            w.k += 1;
            w.x = flat_from(w.k) + 2;
            w.mode = 0;
        }
        if w.y >= FLOOR[w.k] && ctrl.y > 0 {
            w.y = FLOOR[w.k];
            w.mode = 0;
            w.x = flat_to(w.k);
        }
    } else {
        w.vy += 320.0 * STEP;
        w.y += w.vy * STEP;
        if w.y >= FLOOR[w.k] {
            w.y = FLOOR[w.k];
            w.vy = 0;
            w.mode = 0;
            w.x = flat_to(w.k);
        }
    }
}

fn draw_cliffs() {
    for k in 4 {
        let x = if k == 0 { 0.0 } else { FACE[k - 1] };
        let end = if k == 3 { W } else { FACE[k] };
        let y = FLOOR[k];
        let width = end - x;
        for i in 3 {
            draw_frame("expedition/cliff.webp", 0, 0, 1, 1, x, y + i*34, width + 0.1, 34.2, (k + i)%2 == 0);
        }
        grad_rect(x, y, width, H - y, "#21183700", "#171136b0");
        draw_frame("expedition/turf.webp", 0, 0, 1, 2, x, y - 2, width, 8, k%2 == 0);
        if k > 0 {
            let bottom = FLOOR[k - 1];
            line_w(x, y, x, bottom, "#312443", 0.8);
            for j in 4 {
                let v = y + 4 + j*4.8;
                line_w(x - 0.6, v + 0.5, x + 1.7, v, "#34203a", 1.4);
                line_w(x - 0.6, v, x + 1.7, v - 0.5, "#ffdc8a", 0.8);
            }
        }
    }

    // Summit shrine-style beacon pennant so the goal reads clearly.
    let gx = 147.0;
    let gy = FLOOR[3];
    additive(true);
    opacity(0.45);
    radial_glow(gx, gy - 14.5, 9.0, "#5cf2ff", "#5cf2ff00");
    additive(false);
    opacity(1.0);
    line_w(gx, gy - 0.5, gx, gy - 15.0, "#232a36", 1.4);
    line_w(gx, gy - 0.5, gx, gy - 15.0, "#d9c28a", 0.7);
    let wave = sin(w.age * 5.0) * 0.9;
    tri(gx + 0.5, gy - 14.8, gx + 10.2, gy - 11.8 + wave, gx + 0.5, gy - 8.5, "#22a8e6");
    tri(gx + 0.5, gy - 13.5, gx + 7.2, gy - 11.8 + wave * 0.7, gx + 0.5, gy - 10.0, "#7df2ff");
    ell(gx, gy - 15.2, 1.4, 1.4, "#ffd859");
}

fn draw_climber() {
    let run = "expedition/trail-run.gif";
    let climb = "expedition/wall-climb.gif";
    let rest = "expedition/rest.webp";
    // Warm both loops before the first change of pose.
    art_ready(run);
    art_ready(climb);
    art_ready(rest);
    let x = w.x;
    let y = w.y;
    if w.mode == 1 {
        // Distance drives the GIF. Stop on the current hold or retrace it on descent.
        let rise = FLOOR[w.k] - y;
        let frame = floor(rise/(CLIMB*0.16))%4;
        draw_frame(climb, frame, 0, 4, 1, x - 9, y - 19, 15, 20);
        if w.leap_left > 0 {
            for j in 6 { ell(x + sin(j*4.0)*2, y + j*1.6, 0.45, 0.7, "#fff3c9"); }
        }
        return;
    }
    if w.mode == 2 {
        draw_frame(climb, 1, 0, 4, 1, x - 9, y - 18, 15, 20, false, -0.32);
        return;
    }
    ell(x, y, 5, 1, "#1c331973");
    if w.moving != 0 {
        let distance = if w.moving < 0 { W - x } else { x };
        let frame = floor(distance/(WALK*0.1))%4;
        draw_frame(run, frame, 0, 4, 1, x - 7.5, y - 18.4, 15, 20, w.moving < 0);
    } else {
        draw_image(rest, x - 9, y - 17, 18, 18);
    }
}

fn draw_stamina_wheel(limit: bool) {
    let frac = clamp(w.stamina / w.size, 0.0, 1.0);
    let wx = if w.x < 25 { w.x + 14 } else { w.x - 14 };
    let wy = clamp(w.y - 12.5, 11.5, 86.0);

    if !limit {
        opacity(0.84);
        round_rect(clamp(w.x - 18.0, 3.0, 126.0), clamp(w.y - 28.0, 3.0, 88.0), 30.0, 8.2, 2.5, "#0d1a24");
        opacity(1.0);
        let px = clamp(w.x - 18.0, 3.0, 126.0);
        let py = clamp(w.y - 28.0, 3.0, 88.0);
        line_w(px + 2.0, py + 0.5, px + 28.0, py + 0.5, "#56f068", 0.65);
        label("NO LIMIT", px + 15.0, py + 2.1, "#c8ffd0", 4.0, 1.0);
        return;
    }

    let low = frac < 0.28;
    let flash = w.tired && (((w.age * 8.0) as i64) % 2 == 0);
    // Scale radius slightly with the size slider so larger stamina vessels read at a glance.
    let rad = 4.4 + clamp((w.size - 45.0) / 75.0, 0.0, 1.0) * 2.0;

    let col = if flash || w.tired {
        "#ff3d47"
    } else if low {
        "#ff5733"
    } else if frac < 0.52 {
        "#d7ef3a"
    } else {
        "#48f052"
    };
    let glow_col = if flash || w.tired || low { "#ff3d4766" } else { "#48f05255" };

    // Soft BotW green/red outer radiance behind the wheel.
    additive(true);
    radial_glow(wx, wy, rad + 4.8, glow_col, "#00000000");
    additive(false);

    // Translucent dark bezel & recessed empty wheel groove.
    opacity(0.76);
    ell(wx, wy, rad + 2.2, rad + 2.2, "#0d1b18");
    opacity(1.0);
    ring_w(wx, wy, rad + 2.0, "#1d382f", 0.7);
    ring_w(wx, wy, rad, "#1c3329", 2.8);

    // Crisp anti-aliased BotW circular stamina arc filling clockwise from 12 o'clock.
    if frac > 0.005 {
        let a0 = -PI * 0.5;
        let a1 = a0 + frac * 2.0 * PI;
        arc_stroke(wx, wy, rad, a0, a1, col, 2.7);
        // Inner luminous highlight ribbon along the live stamina arc.
        opacity(0.75);
        arc_stroke(wx, wy, rad + 0.45, a0, a1, if low || w.tired { "#ffc2b8" } else { "#d4ffad" }, 0.75);
        opacity(1.0);
    }

    // Subtle dark inner hole ring & warning pulse when exhausted.
    ring_w(wx, wy, rad - 1.5, "#0d1b18", 0.65);
    if flash {
        ring_w(wx, wy, rad + 3.0, "#ff4d57", 1.0);
    }
}

export "climb-stamina" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let limit = toggle("limit");
    let size = number_control("size", 60);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; w.size = size; w.stamina = size; }
    for i in steps { step(tick(replay(w)), limit, size); }

    // Sunlit Hyrule mountains backdrop.
    grad_rect(0.0, 0.0, 160.0, 100.0, "#2f90e8", "#bce6ff");
    draw_image("bg/botw-cliff.webp", 0.0, 0.0, 160.0, 100.0);

    // Gentle sunlit mist veil behind the playable cliffs for crisp figure-ground separation.
    opacity(0.16);
    grad_rect(0.0, 35.0, 160.0, 65.0, "#c8eeff00", "#1e3a4a");
    opacity(1.0);

    draw_cliffs();
    draw_climber();
    draw_stamina_wheel(limit);

    signal_jump(clock.prev.jump);
}
