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
        w.x = clamp(w.x + ctrl.x * WALK * STEP, flat_from(w.k), flat_to(w.k));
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
            w.moving = 1;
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

fn draw_cliff_tier(x: f64, y: f64, width: f64, h: f64, top_col: const u8[:], bot_col: const u8[:], hi_col: const u8[:], sh_col: const u8[:], seed: f64) {
    grad_rect(x, y, width, h, top_col, bot_col);
    // Angular cel-shaded Hyrule rock facets and weathered strata.
    var sx = x + 3.0;
    var idx = 0;
    while sx < x + width - 2.0 {
        let bw = 8.0 + ((idx * 5 + (seed as i64)) % 4) * 3.0;
        let bh = 7.0 + ((idx * 3 + (seed as i64)) % 3) * 4.5;
        let sy = y + 4.5 + ((idx * 7 + (seed as i64)) % 5) * 4.2;
        if sy < 98.0 {
            let ex = min(x + width, sx + bw);
            let ey = min(100.0, sy + bh);
            quad(sx, sy, ex, sy + 1.2, ex - 1.5, ey, sx + 0.8, ey - 1.0, if idx % 2 == 0 { hi_col } else { sh_col });
            line_w(sx, sy, ex, sy + 1.2, "#3a2b22", 0.45);
        }
        sx += bw + 3.5;
        idx += 1;
    }
}

fn draw_grass_ledge(fx: f64, tx: f64, y: f64) {
    let span = tx - fx;
    // Soft underside shadow cast by the turf overhang onto the rock.
    opacity(0.45);
    rect(fx, y + 2.4, span, 2.2, "#241b16");
    opacity(1.0);
    // Sculpted layered emerald turf.
    grad_rect(fx, y - 0.3, span, 3.2, "#7ee04f", "#2f8f3b");
    rect(fx, y - 0.5, span, 1.0, "#a9f264");
    // Scalloped grass edge tufts hanging over the stone lip.
    var gx = fx + 1.5;
    var k = 0;
    while gx < tx - 1.5 {
        let th = 1.6 + (k % 3) * 0.55;
        tri(gx - 1.6, y + 2.2, gx + 1.6, y + 2.2, gx, y + 2.2 + th, if k % 2 == 0 { "#399e42" } else { "#2b7c35" });
        // Tiny sunlit grass blades & wildflowers along the top.
        if k % 3 == 0 {
            tri(gx - 0.6, y - 0.3, gx + 0.4, y - 0.3, gx + 0.2, y - 2.3, "#6bd94a");
        }
        if k % 7 == 2 {
            ell(gx + 0.5, y - 1.1, 0.75, 0.75, if k % 2 == 0 { "#ffe666" } else { "#7fd8ff" });
        }
        gx += 4.2;
        k += 1;
    }
    line_w(fx, y - 0.4, tx, y - 0.4, "#24572a", 0.55);
}

fn draw_cliffs() {
    // Ground terrace on the left.
    draw_cliff_tier(0.0, FLOOR[0], FACE[0], 100.0 - FLOOR[0], "#94714c", "#59412e", "#ad875d", "#6e5139", 1.0);
    // Three stepped Hyrule limestone cliffs rising to the summit.
    draw_cliff_tier(FACE[0], FLOOR[1], 160.0 - FACE[0], 100.0 - FLOOR[1], "#c7a373", "#70533b", "#dbb887", "#8a6849", 3.0);
    draw_cliff_tier(FACE[1], FLOOR[2], 160.0 - FACE[1], 100.0 - FLOOR[2], "#b89364", "#624833", "#cfa978", "#7d5d41", 7.0);
    draw_cliff_tier(FACE[2], FLOOR[3], 160.0 - FACE[2], 100.0 - FLOOR[3], "#ab8659", "#543d2c", "#c49e6e", "#6e5138", 11.0);

    // Climbable cliff walls: sunlit stone edge, weathered fissures, and grippable rock holds.
    for k in 3 {
        let fx = FACE[k];
        let top = FLOOR[k + 1];
        let bot = FLOOR[k];
        // Bright sunlit left rim on each vertical rock face.
        rect(fx, top + 2.0, 2.2, bot - top - 2.0, "#e2c391");
        // Weathered climbing holds & dark diagonal rock cracks.
        var yy = top + 4.0;
        var step_i = 0;
        while yy < bot - 2.0 {
            let hx = fx + 1.8 + (step_i % 2) * 2.4;
            round_rect(hx, yy, 2.8, 1.3, 0.5, "#edd2a4");
            line_w(hx, yy + 1.4, hx + 2.8, yy + 1.4, "#4b3628", 0.55);
            if step_i % 2 == 0 {
                line_w(fx + 0.6, yy + 2.5, fx + 5.0, yy + 4.4, "#4e392b", 0.45);
            } else {
                ell(fx + 3.2, yy + 2.8, 1.2, 0.7, "#4d9e44");
            }
            yy += 5.2;
            step_i += 1;
        }
        // Crisp cel-shaded contour line along the vertical climbing face.
        line_w(fx, top, fx, bot, "#2f221a", 1.1);
    }

    // Lush emerald grass caps along every resting ledge and summit.
    for k in 4 {
        let fx = if k == 0 { 0.0 } else { FACE[k - 1] };
        let tx = if k == 3 { 160.0 } else { FACE[k] };
        draw_grass_ledge(fx, tx, FLOOR[k]);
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

fn draw_climber(x: f64, y: f64, mode: i64, clock: f64) {
    let sh = 21.5;
    let sw = sh * 0.4406;
    if mode == 1 {
        // Climbing wall: cycle cleanly through all 6 animated hand-over-hand climbing frames!
        let col = (floor(abs(y) * 0.65) % 6.0);
        let sway = if w.moving > 0 { sin(y * 0.6) * 0.04 } else { 0.0 };
        // Leap burst streaks and rock dust when jumping up the cliff.
        if w.leap_left > 0 {
            opacity(0.7);
            line_w(x - 3.0, y + 1.0, x - 3.0, y + 8.0, "#e6fff8", 0.8);
            line_w(x + 1.5, y + 2.0, x + 1.5, y + 9.5, "#7df2ff", 0.7);
            ell(x + 2.0, y + 2.0, 2.6, 1.6, "#efe0c4");
            opacity(1.0);
        }
        // Subtle shadow cast on the cliff face beside the climber.
        opacity(0.28);
        ell(x + 2.0, y - 9.0, 2.4, 6.8, "#241a14");
        opacity(1.0);
        draw_frame("sprites/climber-botw-sheet.webp", col, 0.0, 6.0, 1.0, x - sw * 0.55, y - sh + 1.4, sw, sh, false, sway);
    } else if mode == 2 {
        // Exhausted fall back to the ledge below.
        opacity(0.55);
        line_w(x - 4.0, y - 16.0, x - 4.0, y - 24.0, "#ffffff", 0.65);
        line_w(x + 4.0, y - 14.0, x + 4.0, y - 21.0, "#ffffff", 0.65);
        opacity(1.0);
        draw_frame("sprites/climber-botw-sheet.webp", 2.0, 0.0, 6.0, 1.0, x - sw * 0.5, y - sh + 1.5, sw, sh, false, -0.32);
    } else {
        // Walking / resting on the grassy ledge.
        let walking = x > flat_from(w.k) + 0.4 && x < flat_to(w.k) - 0.4 && w.k < 3;
        let bob = if walking { abs(sin(x * 0.7)) * 1.1 } else { sin(clock * 2.5) * 0.25 };
        let tilt = if walking { sin(x * 0.7) * 0.07 } else { 0.0 };
        opacity(0.32);
        ell(x, y + 0.3, 5.2, 1.3, "#1c3319");
        opacity(1.0);
        draw_frame("sprites/climber-botw-sheet.webp", 0.0, 0.0, 6.0, 1.0, x - sw * 0.5, y - sh + 1.1 - bob, sw, sh, false, tilt);
    }
}

fn draw_stamina_wheel(limit: bool) {
    let frac = clamp(w.stamina / w.size, 0.0, 1.0);
    let wx = clamp(w.x - 13.5, 11.5, 146.0);
    let wy = clamp(w.y - 16.5, 11.5, 86.0);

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
    let rad = 5.6 + clamp((w.size - 45.0) / 75.0, 0.0, 1.0) * 2.0;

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
    draw_climber(w.x, w.y, w.mode, w.age);
    draw_stamina_wheel(limit);

    signal_jump(clock.prev.jump);
}
