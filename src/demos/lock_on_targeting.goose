namespace lock_on_targeting_lesson;
import stage;
import kit;
import std;
import math;

// Lock-on, seen from above. While locked, the stick no longer means north, east, south and west.
// It means "around the target" (left and right) and "closer or further" (up and down). The
// knight always faces the target, and the camera keeps both of them in the picture.

let LOOP = 24.0;
let SPEED = 46.0;
let SWING = 0.26;      // seconds a sword swing lasts
let REACH = 17.0;      // how far the sword reaches from the knight's middle
let ARC = 1.0;         // half the width of the swing, in radians

struct Hero {
    x: f64 = -40, y: f64 = 24, face: f64 = -0.5,
    cam_x: f64 = 0, cam_y: f64 = 0, zoom: f64 = 0.8,
    bars: f64 = 0,         // black bars slide in while locked, 0 to 1
    swing: f64 = -1,       // seconds into a swing, or -1
    checked: bool = false, // this swing has already been tested for a hit
    hits: i64 = 0, flash: f64 = 0, push_x: f64 = 0, push_y: f64 = 0,
}
var hero = Hero {};
var locked = true;
var framing = true;

// The enemy drifts in a slow figure of eight. It is a function of time, so scrubbing is free.
fn enemy_x(t: f64) -> f64 { return 44 * sin(0.45 * t) + hero.push_x; }
fn enemy_y(t: f64) -> f64 { return 22 * sin(0.9 * t) + hero.push_y; }

fn angle_gap(from: f64, to: f64) -> f64 { return atan2(sin(to - from), cos(to - from)); }

// The knight's sword hits if the enemy is in front of it, inside the swing's arc.
fn swing_hits(ex: f64, ey: f64) -> bool {
    let dx = ex - hero.x;
    let dy = ey - hero.y;
    return hypot(dx, dy) < REACH + 8 && abs(angle_gap(hero.face, atan2(dy, dx))) < ARC;
}

fn step(ctrl: Pad) {
    let t = sim_time();
    let ex = enemy_x(t);
    let ey = enemy_y(t);
    let dx = ex - hero.x;
    let dy = ey - hero.y;
    let dist = max(hypot(dx, dy), 0.001);
    if locked {
        // Up and down change the distance. Left and right slide round the target, staying the
        // same distance away, so the knight circles it while still facing it.
        let ahead = -ctrl.y;
        let dir_x = dx / dist;
        let dir_y = dy / dist;
        // Right-hand side of someone facing the target, on a screen where y points down.
        let side_x = -dir_y;
        let side_y = dir_x;
        let nx = hero.x + (side_x * ctrl.x + dir_x * ahead) * SPEED * STEP;
        let ny = hero.y + (side_y * ctrl.x + dir_y * ahead) * SPEED * STEP;
        let round = clamp(dist - ahead * SPEED * STEP, 13.0, 120.0);
        let ox = nx - ex;
        let oy = ny - ey;
        let on = max(hypot(ox, oy), 0.001);
        hero.x = ex + ox / on * round;
        hero.y = ey + oy / on * round;
        hero.face = atan2(ey - hero.y, ex - hero.x);
    } else {
        // Free movement: the stick is a direction on the map, and the knight faces the way it walks.
        let len = hypot(ctrl.x, ctrl.y);
        if len > 0.05 {
            let k = if len > 1 { 1 / len } else { 1.0 };
            hero.x += ctrl.x * k * SPEED * STEP;
            hero.y += ctrl.y * k * SPEED * STEP;
            let want = atan2(ctrl.y, ctrl.x);
            hero.face += clamp(angle_gap(hero.face, want), -16 * STEP, 16 * STEP);
        }
    }
    hero.x = clamp(hero.x, -104.0, 104.0);
    hero.y = clamp(hero.y, -64.0, 64.0);

    if ctrl.action_pressed && hero.swing < 0 { hero.swing = 0; hero.checked = false; }
    if hero.swing >= 0 {
        hero.swing += STEP;
        if !hero.checked && hero.swing > 0.08 {
            hero.checked = true;
            if swing_hits(ex, ey) {
                hero.hits += 1;
                hero.flash = 0.22;
            }
        }
        if hero.swing > SWING { hero.swing = -1; }
    }
    hero.flash = max(0.0, hero.flash - STEP);

    // The camera: on the knight, or, while locked, in the middle of both and zoomed to fit them.
    var tx = hero.x;
    var ty = hero.y;
    var tz = 0.8;
    if locked && framing {
        tx = (hero.x + ex) / 2;
        ty = (hero.y + ey) / 2;
        tz = clamp(min(96 / max(abs(hero.x - ex), 1.0), 54 / max(abs(hero.y - ey), 1.0)), 0.5, 1.05);
    }
    let ease = 1 - exp(-5 * STEP);
    hero.cam_x += (tx - hero.cam_x) * ease;
    hero.cam_y += (ty - hero.cam_y) * ease;
    hero.zoom += (tz - hero.zoom) * ease;
    hero.bars += ((if locked { 1.0 } else { 0.0 }) - hero.bars) * (1 - exp(-8 * STEP));
}

// With nobody at the keys, play the same plan whether or not the lock is on: circle the enemy,
// step in, swing while circling, back off, circle the other way. The plan is turned into the
// stick for the current mode, so the lock changes what the same plan looks like.
fn autopilot() -> Input {
    let t = sim_time();
    let p = t % 8.0;
    var strafe = 1.0;
    var radius = 36.0;
    var swing = false;
    if p >= 3.5 && p < 5.9 { strafe = 0.55; radius = 17.0; }
    if p >= 5.9 && p < 6.6 { strafe = 0.0; radius = 36.0; }
    if p >= 6.6 { strafe = -1.0; }
    if (p > 4.5 && p < 4.54) || (p > 5.0 && p < 5.04) || (p > 5.5 && p < 5.54) { swing = true; }
    let dx = enemy_x(t) - hero.x;
    let dy = enemy_y(t) - hero.y;
    let dist = max(hypot(dx, dy), 0.001);
    let ahead = clamp((dist - radius) * 0.2, -1.0, 1.0);
    if locked { return Input { x: strafe, y: -ahead, action: swing }; }
    // The same plan as a direction on the map.
    let vx = dx / dist * ahead + -dy / dist * strafe;
    let vy = dy / dist * ahead + dx / dist * strafe;
    return Input { x: vx, y: vy, action: swing };
}

// ---- Zelda: Ocarina of Time Hyrule Courtyard rendering ----

fn draw_floor() {
    // Lush dark castle-grounds perimeter outside the sunlit stone courtyard.
    rect(-420, -320, 840, 640, "#1d261e");
    // 3D Blender sunlit Hyrule stone courtyard with central Triforce inlay!
    draw_image("blender/hyrule-courtyard.webp", -114, -80, 228, 160);

    // Sunlit stone parapet walls bounding the arena cleanly.
    rect(-116, -83, 232, 4.5, "#7e7663");
    rect(-116, 78.5, 232, 4.5, "#5c5649");
    rect(-116, -83, 4.5, 166, "#7e7663");
    rect(111.5, -83, 4.5, 166, "#5c5649");
    box(-112, -79, 224, 158, "rgba(255,244,210,0.45)");

    // Four carved Hyrule stone pillars at the arena corners with warm sunlight highlights & long shadows.
    for i in 4 {
        let px = if i % 2 == 0 { -111.0 } else { 111.0 };
        let py = if i < 2 { -78.0 } else { 78.0 };
        ell(px + 4.0, py + 4.5, 9.5, 7.0, "rgba(12,16,22,0.45)");
        round_rect(px - 7.0, py - 7.0, 14.0, 14.0, 2.0, "#756d5c");
        round_rect(px - 5.8, py - 5.8, 11.6, 11.6, 1.4, "#b8ad94");
        round_rect(px - 3.6, py - 3.6, 7.2, 7.2, 1.0, "#dcd3be");
    }
}

// Armored dark horned boss / Stalfos warrior with shield, broadsword & glowing eyes.
fn draw_enemy(ex: f64, ey: f64, t: f64) {
    let hit = hero.flash > 0;
    let pulse = 1.0 + 0.04 * sin(t * 5.0);
    let look = atan2(hero.y - ey, hero.x - ex);

    // Contact shadow + menacing dark shadow aura.
    ell(ex + 2.2, ey + 3.2, 12.5, 9.5, "rgba(8,10,16,0.52)");
    if !hit {
        radial_glow(ex, ey, 16.0, "rgba(74,26,110,0.28)", "rgba(74,26,110,0.0)");
    }

    save();
    translate(ex, ey);
    rotate(look);
    scale(pulse, pulse);

    // Tattered dark crimson/violet battle cape fluttering behind the boss.
    let flap = sin(t * 5.5) * 1.4;
    tri(-3.0, -7.0, -3.0, 7.0, -14.5, flap, if hit { "#ffffff" } else { "#3b1730" });
    tri(-3.0, -5.0, -3.0, 5.0, -12.0, flap * 0.7, if hit { "#f0f4ff" } else { "#5e2144" });

    // Heavy strapped round iron shield on left arm (-Y side).
    ell(3.2, -9.2, 5.4, 2.8, if hit { "#ffffff" } else { "#2c3140" });
    ell(3.4, -9.2, 4.0, 1.8, if hit { "#e8f0ff" } else { "#5c6478" });
    ell(3.5, -9.2, 1.2, 1.1, if hit { "#ffffff" } else { "#c9a048" });

    // Wicked dark serrated greatsword held on right arm (+Y side).
    line_w(2.0, 8.6, 16.5, 6.2, if hit { "#ffffff" } else { "#262b38" }, 2.6);
    line_w(3.5, 8.3, 15.8, 6.3, if hit { "#ffffff" } else { "#9fa9c2" }, 1.1);
    // Gold crossguard.
    line_w(3.0, 6.2, 4.2, 11.0, if hit { "#ffffff" } else { "#d4a644" }, 1.4);

    // Broad iron-armored shoulders & spiked pauldrons.
    ell(-0.8, 0, 7.5, 10.2, if hit { "#ffffff" } else { "#222634" });
    ell(-0.4, -7.2, 4.2, 3.8, if hit { "#ffffff" } else { "#464d63" });
    ell(-0.4, 7.2, 4.2, 3.8, if hit { "#ffffff" } else { "#464d63" });
    ell(0.0, 0, 5.4, 7.0, if hit { "#e8ecff" } else { "#3c4357" });

    // Dark horned skull/helm with sweeping curved ivory-bone horns!
    let horn_col = if hit { "#ffffff" } else { "#e6dec8" };
    tri(1.0, -4.5, -2.5, -12.5, 3.8, -7.0, horn_col);
    tri(1.0, 4.5, -2.5, 12.5, 3.8, 7.0, horn_col);
    ell(1.4, 0, 5.2, 5.0, if hit { "#ffffff" } else { "#231d30" });
    ell(2.0, 0, 4.0, 3.8, if hit { "#f0f4ff" } else { "#3b324f" });

    // Glowing fierce amber-crimson eyes locked onto Link!
    additive(true);
    radial_glow(4.4, -2.0, 3.2, "rgba(255,190,40,0.85)", "rgba(255,60,30,0.0)");
    radial_glow(4.4, 2.0, 3.2, "rgba(255,190,40,0.85)", "rgba(255,60,30,0.0)");
    additive(false);
    ell(4.2, -2.0, 1.3, 1.0, "#ffea70");
    ell(4.2, 2.0, 1.3, 1.0, "#ffea70");
    ell(4.7, -2.0, 0.55, 0.55, "#ff3b30");
    ell(4.7, 2.0, 0.55, 0.55, "#ff3b30");
    restore();

    // Hit spark shockwave when Link's sword connects!
    if hit {
        let u = 1.0 - hero.flash / 0.22;
        additive(true);
        opacity(1.0 - u);
        radial_glow(ex, ey, 14 + u * 10, "rgba(255,244,170,0.8)", "rgba(255,180,50,0.0)");
        ring_w(ex, ey, 9 + u * 16, "#ffe880", 1.4);
        opacity(1);
        additive(false);
    }
}

// Link rendered via crisp vector SVG sprite + glowing Master Sword slash crescent!
fn draw_hero() {
    ell(hero.x + 1.8, hero.y + 2.8, 8.2, 6.6, "rgba(10,14,20,0.42)");

    // Glowing Master Sword crescent slash arc during a swing.
    if hero.swing >= 0 {
        let u = hero.swing / SWING;
        let head_a = hero.face - ARC + 2.0 * ARC * u;
        let tail_a = max(hero.face - ARC, head_a - 1.15);
        additive(true);
        opacity(0.45 * (1.0 - u * 0.45));
        arc_stroke(hero.x, hero.y, REACH - 1.5, tail_a, head_a, "#7ef5ff", 5.8);
        opacity(0.85 * (1.0 - u * 0.35));
        arc_stroke(hero.x, hero.y, REACH - 0.5, tail_a + 0.15, head_a, "#ffffff", 2.2);
        opacity(1);
        additive(false);
        // Sweeping Master Sword blade along the leading edge of the arc.
        line_w(hero.x + cos(head_a) * 5.0, hero.y + sin(head_a) * 5.0,
               hero.x + cos(head_a) * (REACH + 1.5), hero.y + sin(head_a) * (REACH + 1.5), "#eef8ff", 1.8);
    }

    // Crisp top-down Link sprite facing right at angle = 0 (natural aspect 1.3913)!
    let lh = 17.5;
    let lw = lh * 1.3913;
    draw_frame("sprites/scout.webp", 0, 0, 1, 1, hero.x - lw * 0.5, hero.y - lh * 0.5, lw, lh, false, hero.face);
}

// Iconic Ocarina of Time spinning golden Z-targeting reticle triangles, orbit guide & tether line!
fn draw_lock(ex: f64, ey: f64, t: f64) {
    let r = hypot(hero.x - ex, hero.y - ey);
    // Dashed golden strafe orbit circle around the boss.
    ring_w(ex, ey, r, "rgba(255,216,74,0.46)", 0.9, 3.0, 3.2);
    // Subtle luminous golden Z-targeting tether line between Link and the boss.
    line_w(hero.x, hero.y, ex, ey, "rgba(255,218,84,0.34)", 1.0, 2.4, 2.4);

    // Spinning inward-pointing golden Z-targeting triangles!
    let rad = 14.5 + 1.8 * sin(t * 7.0);
    save();
    translate(ex, ey);
    rotate(t * 1.6);
    for i in 4 {
        save();
        rotate(i * PI / 2.0 + PI / 4.0);
        // Dark crisp shadow backing under each golden triangle.
        tri(rad - 0.8, 0, rad + 6.4, -4.4, rad + 6.4, 4.4, "rgba(20,12,0,0.75)");
        // Vibrant Ocarina gold triangle + bright specular core.
        tri(rad, 0, rad + 5.6, -3.5, rad + 5.6, 3.5, "#ffd43b");
        tri(rad + 1.4, 0, rad + 4.7, -1.8, rad + 4.7, 1.8, "#fff4b0");
        restore();
    }
    restore();

    // Hovering Navi-inspired glowing cyan-gold fairy target spark!
    let fx = ex + cos(t * 2.8) * 14.0;
    let fy = ey - 13.0 + sin(t * 4.2) * 2.5;
    additive(true);
    radial_glow(fx, fy, 6.2, "rgba(130,235,255,0.78)", "rgba(80,190,255,0.0)");
    ell(fx, fy, 1.6, 1.6, "#ffffff");
    additive(false);
}

export "lock-on-targeting" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let was = locked;
    locked = toggle("lock");
    framing = toggle("frame");
    let steps, reset = advance(time, dt, LOOP);
    if reset { hero = Hero {}; hero.cam_x = hero.x; hero.cam_y = hero.y; }
    for i in steps {
        step(tick(if playing() { Input {} } else { autopilot() }));
    }
    let t = sim_time();
    let ex = enemy_x(t);
    let ey = enemy_y(t);

    rect(0, 0, 160, 100, "#1a221b");
    save();
    translate(80, 50);
    scale(hero.zoom, hero.zoom);
    translate(-hero.cam_x, -hero.cam_y);
    draw_floor();
    if locked { draw_lock(ex, ey, t); }
    draw_enemy(ex, ey, t);
    draw_hero();
    restore();

    // Dramatic Ocarina of Time black cinematic letterbox bars sliding in while Z-locked!
    let bar_h = 10.5 * hero.bars;
    if bar_h > 0.2 {
        rect(0, 0, 160, bar_h, "#040406");
        rect(0, 100 - bar_h, 160, bar_h, "#040406");
        opacity(0.55 * hero.bars);
        rect(0, bar_h - 0.5, 160, 0.5, "#d8af46");
        rect(0, 100 - bar_h, 160, 0.5, "#d8af46");
        opacity(1);
    }

    // Crisp HD HUD pills positioned cleanly just below the letterbox bar.
    let hud_y = 3.0 + bar_h * 0.9;
    let mode_w = if locked { 42.0 } else { 36.0 };
    round_rect(3.5, hud_y, mode_w, 8.6, 2.0, "rgba(8,10,16,0.84)");
    box(3.7, hud_y + 0.2, mode_w - 0.4, 8.2, if locked { "rgba(255,212,71,0.65)" } else { "rgba(180,192,220,0.35)" });
    if locked {
        // Mini golden Z-target triangle emblem.
        tri(8.8, hud_y + 2.4, 11.4, hud_y + 6.2, 6.2, hud_y + 6.2, "#ffd43b");
        label("Z-LOCK", 14.0, hud_y + 2.3, "#ffe066", 4.1, 0);
    } else {
        label("FREE CAM", 21.5, hud_y + 2.3, "#cfd6ec", 3.9, 1);
    }

    round_rect(118.5, hud_y, 38.0, 8.6, 2.0, "rgba(8,10,16,0.84)");
    box(118.7, hud_y + 0.2, 37.6, 8.2, if hero.flash > 0 { "#ffe066" } else { "rgba(180,192,220,0.35)" });
    label("HITS", 122.5, hud_y + 2.4, "#b8c2dc", 3.9, 0);
    label_number(hero.hits, 0, 152.5, hud_y + 2.0, if hero.flash > 0 { "#ffe066" } else { "#ffffff" }, 4.6, 2);
}
