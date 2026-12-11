namespace ai_director_lesson;
import stage;
import kit;
import std;
import math;

let LOOP = 40.0;
let TOP = 15.0;      // the wet city street runs from y 15 to y 51
let BOTTOM = 51.0;
let GROUP_X = 34.0;  // where the four survivors hold formation
let GROUP_Y = 33.0;
let SPEED = 6.0;     // how fast the street scrolls past as they push forward
let PEAK_AT = 0.8;   // intensity that ends the build-up
let PEAK_HOLD = 3.5; // seconds to keep the pressure on at the top
let RELAX_FOR = 6.0; // seconds of quiet, at least
let RANGE = 50.0;    // how far the survivors can shoot

// The director's four moods, plus a plain constant stream for comparison.
let BUILD = 0;
let PEAK = 1;
let FADE = 2;
let RELAX = 3;
let CONSTANT = 4;
let NAMES = ["BUILD UP", "PEAK", "FADE", "RELAX", "CONSTANT"];
let TINT = ["#ff9f4a", "#ff5263", "#b87cff", "#3ed598", "#8896b3"];
let FILL_TINT = [
    "rgba(255,159,74,0.22)",
    "rgba(255,82,99,0.28)",
    "rgba(184,124,255,0.22)",
    "rgba(62,213,152,0.20)",
    "rgba(136,150,179,0.20)",
];
let AREA_TINT = [
    "rgba(255,159,74,0.48)",
    "rgba(255,82,99,0.58)",
    "rgba(184,124,255,0.45)",
    "rgba(62,213,152,0.42)",
    "rgba(136,150,179,0.38)",
];
// Four distinct survivor accents: Bill (amber-olive), Zoey (rose), Louis (sky), Francis (mint).
let SURV_ACCENT = ["#e8be5a", "#ff6b8b", "#6fb4ff", "#4de0aa"];
let SURV_COAT = ["#45503a", "#5c2537", "#2b3d57", "#244743"];

struct Zed { x: f64 = 0, y: f64 = 0, alive: bool = false, speed: f64 = 10, bite: f64 = 0, kind: i64 = 0 }
struct Splat { x: f64 = 0, y: f64 = 0, age: f64 = 9.0 }

struct World {
    director: bool = true, phase: i64 = 0, phase_time: f64 = 0, spawn_wait: f64 = 0.5,
    intensity: f64 = 0, seed: i64 = 1, flash: f64 = 0,
    aim: f64[4] = [0.1, 0.4, 0.7, 0.9], tracer: f64[4] = [0.0; 4],
    target_y: f64[4] = [0.0; 4], target_x: f64[4] = [0.0; 4],
    zs: Zed[24] = [Zed {}; 24],
    splats: Splat[16] = [Splat {}; 16],
    splat_head: i64 = 0,
}
var w = World {};
var history: f64[400] = [0.0; 400];
var phases: u8[400] = [0; 400];

fn rnd() -> f64 {
    w.seed = (w.seed * 48271) % 2147483647;
    return w.seed / 2147483647.0;
}

fn spawn(count: i64) {
    for n in count {
        for &z in w.zs {
            if !z.alive {
                z.alive = true;
                z.x = 165.0 + rnd() * 10.0;
                z.y = TOP + 4.0 + rnd() * (BOTTOM - TOP - 8.0);
                z.speed = 15.0 + rnd() * 8.0;
                z.bite = 0.0;
                z.kind = (w.seed % 3) as i64;
                break;
            }
        }
    }
}

fn enter(phase: i64) {
    w.phase = phase;
    w.phase_time = 0.0;
}

// The director watches how intense things are for the players and decides what to spawn.
// Build up until it peaks, hold the peak briefly, let it fade, then leave the players alone.
fn director_step() {
    w.phase_time += STEP;
    if w.phase == BUILD {
        w.spawn_wait -= STEP;
        if w.spawn_wait <= 0.0 {
            spawn(2 + (rnd() * 3.0) as i64);
            w.spawn_wait = 0.6 + rnd() * 0.4;
        }
        if w.intensity >= PEAK_AT { enter(PEAK); }
    } else if w.phase == PEAK {
        if w.phase_time >= PEAK_HOLD { enter(FADE); }
    } else if w.phase == FADE {
        if w.intensity < 0.35 { enter(RELAX); }
    } else if w.phase == RELAX {
        if w.phase_time >= RELAX_FOR && w.intensity < 0.15 {
            enter(BUILD);
            w.spawn_wait = 0.3;
        }
    }
}

// The same enemies, with no director: a steady stream whatever is happening.
fn constant_step() {
    w.spawn_wait -= STEP;
    if w.spawn_wait <= 0.0 {
        spawn(2 + (rnd() * 3.0) as i64);
        w.spawn_wait = 1.2;
    }
}

fn world_step() {
    if w.director { director_step(); } else { constant_step(); }
    let t = sim_time();
    for &z in w.zs {
        if !z.alive { continue; }
        z.x -= z.speed * STEP;
        if z.x < GROUP_X + 12.0 {
            z.x = max(z.x, GROUP_X + 12.0);
            z.y += (GROUP_Y - z.y) * 2.0 * STEP;
            z.bite += STEP;
            // A zombie in reach bites now and then, and that is what drives intensity up.
            if z.bite >= 0.8 {
                z.bite = 0.0;
                w.flash = 0.14;
            }
        }
    }
    // Survivors shoot the nearest zombie in range; each shot is about a coin flip.
    for s in 4 {
        w.aim[s] -= STEP;
        if w.aim[s] > 0.0 { continue; }
        var best = -1;
        var best_x = 1000.0;
        for z, i in w.zs {
            if z.alive && z.x < GROUP_X + RANGE && z.x < best_x { best = i; best_x = z.x; }
        }
        if best >= 0 {
            w.aim[s] = 0.8 + rnd() * 0.3;
            w.tracer[s] = 0.08;
            w.target_x[s] = w.zs[best].x;
            w.target_y[s] = w.zs[best].y;
            if rnd() < 0.45 {
                w.splats[w.splat_head] = Splat { x: w.zs[best].x, y: w.zs[best].y, age: 0.0 };
                w.splat_head = (w.splat_head + 1) % 16;
                w.zs[best].alive = false;
            }
        } else {
            w.aim[s] = 0.1;
        }
    }
    for s in 4 { w.tracer[s] = max(0.0, w.tracer[s] - STEP); }
    w.flash = max(0.0, w.flash - STEP);
    for &sp in w.splats {
        if sp.age < 8.0 {
            sp.age += STEP;
            sp.x -= SPEED * STEP;
        }
    }

    // Intensity chases the threat: enemies close to the group. It climbs fast and falls slowly.
    var threat = 0.0;
    for z in w.zs {
        if z.alive { threat += clamp(1.0 - (z.x - GROUP_X) / 60.0, 0.0, 1.0); }
    }
    threat = min(1.0, threat / 2.5);
    if threat > w.intensity {
        w.intensity = min(1.0, w.intensity + 1.2 * STEP * (threat - w.intensity + 0.1));
    } else {
        w.intensity = max(0.0, w.intensity - 0.25 * STEP);
    }
    let slot = (t * 10.0) as i64;
    if slot < 400 {
        history[slot] = w.intensity;
        phases[slot] = (if w.director { w.phase } else { CONSTANT }) as u8;
    }
}

fn survivor_pos(s: i64) -> f64, f64 {
    let dx = [1.0, -7.5, 4.0, -5.0];
    let dy = [-10.0, -2.5, 4.5, 11.0];
    return GROUP_X + dx[s], GROUP_Y + dy[s];
}

fn survivor_aim_angle(s: i64, t: f64) -> f64 {
    let sx, sy = survivor_pos(s);
    if w.tracer[s] > 0.0 {
        return atan2(w.target_y[s] - sy, max(6.0, w.target_x[s] - sx));
    }
    let base = [-0.14, -0.04, 0.06, 0.15];
    let sweep = sin(t * (1.35 + (s as f64) * 0.27) + (s as f64) * 1.9) * 0.11;
    return base[s] + sweep;
}

// ---- Left 4 Dead rain-lit dark city street & safehouse corridor ----

fn draw_street(t: f64) {
    // Deep stormy night canvas base.
    grad_rect(0.0, 0.0, 160.0, 100.0, "#070a10", "#0b1018");

    // Top and bottom weathered brick rooftops / alley walls flanking the street.
    grad_rect(0.0, 10.5, 160.0, 4.5, "#151a24", "#222938");
    grad_rect(0.0, BOTTOM, 160.0, 5.5, "#232a3a", "#111620");

    // Wet rain-soaked asphalt road.
    grad_rect(0.0, TOP, 160.0, BOTTOM - TOP, "#0e131c", "#18202e");
    grad_rect(0.0, TOP + 10.0, 160.0, 16.0, "#141c28", "#101621");

    // Scrolling sidewalk slabs, curbs & storm drains.
    let slab_shift = (t * SPEED) % 14.0;
    for i in 14 {
        let sx = (i as f64) * 14.0 - slab_shift;
        line_w(sx, 10.5, sx, TOP, "#0c1018", 0.55);
        line_w(sx, BOTTOM, sx, BOTTOM + 5.5, "#0c1018", 0.55);
    }
    // Crisp wet curb highlight bevels.
    line_w(0.0, TOP, 160.0, TOP, "#3c4861", 0.8);
    line_w(0.0, TOP + 0.9, 160.0, TOP + 0.9, "#070a10", 0.6);
    line_w(0.0, BOTTOM, 160.0, BOTTOM, "#3c4861", 0.8);
    line_w(0.0, BOTTOM - 0.8, 160.0, BOTTOM - 0.8, "#070a10", 0.6);

    // Worn yellow dashed center road markings sliding past.
    let dash_shift = (t * SPEED) % 18.0;
    for i in 11 {
        let dx = (i as f64) * 18.0 - dash_shift;
        round_rect(dx, 32.3, 8.5, 1.3, 0.4, "rgba(180,152,72,0.28)");
    }

    // Wet asphalt puddles with raindrop ripples catching streetlamp sheen.
    let pud_shift = (t * SPEED) % 48.0;
    for i in 5 {
        let px = (i as f64) * 48.0 - pud_shift + 18.0;
        let py = if i % 2 == 0 { 22.5 } else { 42.0 };
        ell(px, py, 11.5, 3.2, "rgba(6,10,16,0.58)");
        ell(px - 1.5, py - 0.5, 7.5, 1.7, "rgba(86,122,168,0.16)");
        let rip = (t * 2.2 + (i as f64) * 0.37) % 1.0;
        opacity((1.0 - rip) * 0.28);
        ring_w(px + 2.0, py, 0.8 + rip * 4.2, "#9ec4f2", 0.45);
        opacity(1.0);
    }

    // Faded blood / infected splatter marks left on the wet asphalt.
    for sp in w.splats {
        if sp.age < 7.0 && sp.x > 6.0 && sp.x < 158.0 {
            let fade = clamp(1.0 - sp.age / 7.0, 0.0, 1.0);
            opacity(fade * 0.45);
            ell(sp.x, sp.y + 1.2, 4.2, 1.8, "#290d14");
            ell(sp.x + 1.8, sp.y + 0.5, 2.2, 1.1, "#4a141e");
            opacity(1.0);
        }
    }

    // Overhead sodium-vapor streetlamp pools scrolling along top & bottom curbs.
    let lamp_shift = (t * SPEED) % 52.0;
    for i in 4 {
        let lx = (i as f64) * 52.0 - lamp_shift + 22.0;
        let top_lamp = i % 2 == 0;
        let ly = if top_lamp { TOP + 2.0 } else { BOTTOM - 2.0 };
        let post_y = if top_lamp { 11.2 } else { BOTTOM + 4.2 };
        additive(true);
        radial_glow(lx, ly, 21.0, "rgba(255,176,84,0.22)", "rgba(255,140,40,0.0)");
        radial_glow(lx, ly, 8.5, "rgba(255,222,150,0.24)", "rgba(255,176,84,0.0)");
        additive(false);
        // Streetlamp arm & glowing lantern head on the sidewalk curb.
        line_w(lx, post_y, lx, ly, "#1e2430", 1.2);
        ell(lx, post_y, 1.4, 1.4, "#0d1118");
        ell(lx, ly, 1.2, 1.0, "#ffe4a8");
    }

    // Left safehouse steel door threshold & warm sanctuary beacon.
    grad_rect(0.0, TOP, 8.5, BOTTOM - TOP, "rgba(180,62,48,0.26)", "rgba(0,0,0,0.0)", true);
    rect(0.0, TOP + 4.0, 2.6, BOTTOM - TOP - 8.0, "#6e2724");
    line_w(2.6, TOP + 4.0, 2.6, BOTTOM - 4.0, "#c2483c", 0.8);
    additive(true);
    radial_glow(3.5, GROUP_Y, 14.0, "rgba(255,130,72,0.22)", "rgba(0,0,0,0.0)");
    additive(false);

    // Far-right horror mist & infected spawn archway.
    grad_rect(134.0, TOP, 26.0, BOTTOM - TOP, "rgba(5,7,12,0.0)", "rgba(4,5,10,0.92)", true);
    let danger_pulse = 0.55 + 0.45 * sin(t * 5.2);
    let horde_glow = if w.phase == PEAK || !w.director { 0.34 } else if w.phase == BUILD { 0.22 } else { 0.08 };
    additive(true);
    let horde_col = if horde_glow > 0.25 { "rgba(255,58,68,0.30)" } else { "rgba(255,58,68,0.14)" };
    radial_glow(158.0, GROUP_Y, 22.0, horde_col, "rgba(0,0,0,0.0)");
    opacity(danger_pulse * horde_glow);
    radial_glow(156.0, TOP + 6.0, 9.0, "#ff4b5c", "#00000000");
    radial_glow(156.0, BOTTOM - 6.0, 9.0, "#ff4b5c", "#00000000");
    additive(false);
    opacity(1.0);
}

// ---- Warm volumetric flashlight cones sweeping down the dark street ----

fn draw_flashlights(t: f64) {
    additive(true);
    for s in 4 {
        let sx, sy = survivor_pos(s);
        let ang = survivor_aim_angle(s, t);
        let spread_outer = 0.24;
        let spread_inner = 0.11;
        let reach = 64.0;
        let fx = sx + cos(ang) * 4.2;
        let fy = sy + sin(ang) * 4.2;

        // Soft wide outer volumetric scatter cone.
        let ox1 = fx + cos(ang - spread_outer) * reach;
        let oy1 = fy + sin(ang - spread_outer) * reach;
        let ox2 = fx + cos(ang + spread_outer) * reach;
        let oy2 = fy + sin(ang + spread_outer) * reach;
        tri(fx, fy, ox1, oy1, ox2, oy2, "rgba(255,232,175,0.09)");

        // Focused mid beam.
        let mx1 = fx + cos(ang - spread_inner) * (reach * 0.78);
        let my1 = fy + sin(ang - spread_inner) * (reach * 0.78);
        let mx2 = fx + cos(ang + spread_inner) * (reach * 0.78);
        let my2 = fy + sin(ang + spread_inner) * (reach * 0.78);
        tri(fx, fy, mx1, my1, mx2, my2, "rgba(255,244,210,0.12)");

        // Tight hot lens flare right at the weapon light.
        radial_glow(fx + cos(ang) * 3.0, fy + sin(ang) * 3.0, 7.5, "rgba(255,246,214,0.28)", "rgba(255,220,140,0.0)");
    }
    additive(false);
}

// ---- Silhouetted infected horde swarming from the darkness ----

fn draw_infected(z: Zed, t: f64) {
    let stride = sin(t * 17.0 + z.y * 0.7 + (z.kind as f64) * 2.1);
    let reach = 3.2 + stride * 1.1;
    let lit = clamp(1.0 - (z.x - GROUP_X - 10.0) / 72.0, 0.0, 1.0);
    let lunge = if z.x <= GROUP_X + 16.0 { sin(t * 24.0 + z.y) * 1.4 } else { 0.0 };

    // Grounded contact shadow on wet asphalt.
    opacity(0.62);
    ell(z.x + 0.6, z.y + 2.8, 3.6, 1.4, "#030508");
    opacity(1.0);

    // Hunched outstretched clawing arms lunging left toward the survivors.
    let arm_c = if lit > 0.45 { "#2c3734" } else { "#171d20" };
    let body_c = if lit > 0.45 { "#1e2725" } else { "#101419" };
    let rim_c = if lit > 0.5 { "#7fa68a" } else { "#3e524a" };

    line_w(z.x - 0.5, z.y - 2.1, z.x - reach - lunge, z.y - 2.7 + stride * 0.7, "#07090d", 2.0);
    line_w(z.x - 0.5, z.y - 2.1, z.x - reach - lunge, z.y - 2.7 + stride * 0.7, arm_c, 1.1);
    line_w(z.x - 0.5, z.y + 2.1, z.x - reach + lunge * 0.6, z.y + 2.6 - stride * 0.7, "#07090d", 2.0);
    line_w(z.x - 0.5, z.y + 2.1, z.x - reach + lunge * 0.6, z.y + 2.6 - stride * 0.7, arm_c, 1.1);

    // Hunched ragged silhouette torso & shoulders.
    ell(z.x + 0.5, z.y, 2.7, 3.3, "#06080c");
    ell(z.x + 0.3, z.y, 2.1, 2.7, body_c);

    // Flashlight rim-highlight along the infected's leading silhouette edge!
    if lit > 0.15 {
        opacity(0.25 + 0.6 * lit);
        arc_stroke(z.x - 0.1, z.y, 2.3, 2.15, 4.15, rim_c, 0.75);
        opacity(1.0);
    }

    // Craned head silhouette & pale eerie infected eyes peeking from the dark.
    ell(z.x - 1.1, z.y, 1.9, 1.7, "#06080c");
    ell(z.x - 1.2, z.y, 1.35, 1.25, arm_c);
    let eye_c = if z.x < GROUP_X + 24.0 { "#ff695e" } else { "#d9f09c" };
    ell(z.x - 2.0, z.y - 0.55, 0.38, 0.38, eye_c);
    ell(z.x - 2.0, z.y + 0.55, 0.38, 0.38, eye_c);
}

// ---- 4 Distinct L4D Survivor Silhouettes with rifles & muzzle flashes ----

fn draw_survivor(s: i64, t: f64) {
    let sx, sy = survivor_pos(s);
    let ang = survivor_aim_angle(s, t);
    let bob = sin(t * 7.5 + (s as f64) * 1.6) * 0.45;
    let firing = w.tracer[s] > 0.0;
    let recoil = if firing { (w.tracer[s] / 0.08) * 1.3 } else { 0.0 };

    // Contact shadow on wet asphalt.
    opacity(0.65);
    ell(sx - 0.5, sy + 2.9, 4.1, 1.5, "#04060b");
    opacity(1.0);

    // Tracer streak & bullet impact sparks when firing.
    if firing {
        let mu_x = sx + cos(ang) * 7.0;
        let mu_y = sy + sin(ang) * 7.0;
        let alpha = clamp(w.tracer[s] / 0.08, 0.0, 1.0);
        additive(true);
        opacity(alpha * 0.9);
        line_w(mu_x, mu_y, w.target_x[s], w.target_y[s], "#ffcf66", 1.5);
        line_w(mu_x, mu_y, w.target_x[s], w.target_y[s], "#ffffff", 0.55);
        // Dramatic golden muzzle flash bloom!
        radial_glow(mu_x + cos(ang) * 1.5, mu_y + sin(ang) * 1.5, 6.2, "rgba(255,232,140,0.9)", "rgba(255,140,32,0.0)");
        ell(mu_x + cos(ang) * 1.6, mu_y + sin(ang) * 1.6, 2.5, 1.4, "#fffce0");
        // Impact flash at target zombie!
        radial_glow(w.target_x[s], w.target_y[s], 4.5, "rgba(255,215,120,0.85)", "rgba(255,90,40,0.0)");
        additive(false);
        opacity(1.0);
    }

    save();
    translate(sx - cos(ang) * recoil, sy + bob - sin(ang) * recoil);
    rotate(ang);

    // Tactical backpack silhouette.
    round_rect(-4.2, -2.5, 2.6, 5.0, 0.8, "#080b12");
    round_rect(-3.8, -2.1, 1.9, 4.2, 0.5, "#232a38");

    // Broad survivor shoulders & distinct jacket silhouette.
    ell(0.0, 0.0, 3.0, 3.7, "#070a10");
    ell(0.0, 0.0, 2.4, 3.1, SURV_COAT[s]);
    // Crisp survivor team rim trim so each of the 4 silhouettes pops immediately.
    arc_stroke(0.0, 0.0, 2.5, -1.25, 1.25, SURV_ACCENT[s], 0.95);

    // Arms gripping assault rifle / tactical shotgun.
    line_w(0.5, 2.3, 4.2, 0.8, "#070a10", 2.0);
    line_w(0.5, 2.3, 4.2, 0.8, SURV_COAT[s], 1.1);
    line_w(0.5, -2.2, 3.4, -0.5, "#070a10", 1.9);
    line_w(0.5, -2.2, 3.4, -0.5, SURV_COAT[s], 1.0);

    // Weapon silhouette (receiver, stock, barrel & tactical flashlight rail).
    rect(1.0, -0.75, 6.2, 1.5, "#080b12");
    rect(1.4, -0.45, 5.5, 0.9, "#7d889c");
    rect(5.4, -0.35, 2.0, 0.7, "#cdd6e8");

    // Survivor head & distinct headgear accent (cap/bandana/hair).
    ell(0.4, 0.0, 2.1, 2.0, "#070a10");
    ell(0.5, 0.0, 1.55, 1.5, SURV_ACCENT[s]);
    ell(0.9, -0.2, 0.75, 0.65, "#fff2d6");

    restore();
}

// ---- Drifting atmospheric rain streaks ----

fn draw_rain(t: f64) {
    for i in 38 {
        let seed_x = ((i as f64) * 37.7 + 11.0) % 168.0;
        let speed = 36.0 + ((i % 4) as f64) * 9.0;
        let phase = (t * speed + (i as f64) * 19.3) % 48.0;
        let ry = 10.5 + phase;
        let rx = ((seed_x - phase * 0.42) % 166.0 + 166.0) % 166.0 - 3.0;
        if ry < BOTTOM + 4.0 {
            let bright = rx > GROUP_X && rx < GROUP_X + 62.0;
            opacity(if bright { 0.30 } else { 0.14 });
            line_w(rx, ry, rx - 1.5, ry + 3.6, if bright { "#e6f0ff" } else { "#9cb8d9" }, 0.45);
        }
    }
    opacity(1.0);
}

// ---- Sleek Tactical L4D Header & Intensity Monitor Graph ----

fn draw_hud_and_graph(t: f64) {
    let phase = if w.director { w.phase } else { CONSTANT };

    // Top tactical dark bar.
    grad_rect(0.0, 0.0, 160.0, 10.5, "#0c1018", "#070a10");
    line_w(0.0, 10.5, 160.0, 10.5, "#263145", 0.6);

    // Left mode pill: AI DIRECTOR vs CONSTANT SPAWNS.
    let mode_c = if w.director { "#ffd166" } else { "#8f9db8" };
    round_rect(3.5, 1.8, if w.director { 45.0 } else { 58.0 }, 7.0, 1.8, "rgba(18,24,36,0.92)");
    ell(7.2, 5.3, 1.3, 1.3, mode_c);
    label(if w.director { "AI DIRECTOR" } else { "CONSTANT SPAWNS" }, 10.5, 3.5, mode_c, 3.8);

    // Right live director mood pill.
    round_rect(108.0, 1.8, 48.5, 7.0, 1.8, "rgba(18,24,36,0.92)");
    let pulse = 0.65 + 0.35 * sin(t * 7.0);
    additive(true);
    opacity(0.45 * pulse);
    radial_glow(112.5, 5.3, 3.6, TINT[phase], "#00000000");
    additive(false);
    opacity(1.0);
    ell(112.5, 5.3, 1.35, 1.35, TINT[phase]);
    label(NAMES[phase], 116.2, 3.5, TINT[phase], 3.8);

    // ---- Tactical Intensity Monitor Console (bottom half) ----
    let gx = 5.0;
    let gw = 150.0;
    let gy = 60.5;
    let gh = 29.0;

    // Console bezel & recessed CRT screen.
    round_rect(gx - 2.0, gy - 2.2, gw + 4.0, gh + 10.2, 2.4, "#0b0f18");
    box(gx - 2.0, gy - 2.2, gw + 4.0, gh + 10.2, "#283347");
    grad_rect(gx, gy, gw, gh, "#0c121f", "#090d16");

    // Subtle horizontal telemetry grid lines (25%, 50%, 75%).
    for g in 3 {
        let ly = gy + gh * (0.25 * ((g + 1) as f64));
        line_w(gx, ly, gx + gw, ly, "rgba(120,145,185,0.14)", 0.4);
    }
    // Subtle vertical time markers every 10 seconds.
    for v in 3 {
        let vx = gx + gw * (0.25 * ((v + 1) as f64));
        line_w(vx, gy, vx, gy + gh, "rgba(120,145,185,0.12)", 0.4);
    }

    // Mood-colored backdrop bands & shaded area under the intensity curve.
    let now = (t * 10.0) as i64;
    let dx = gw / 400.0;
    for i in 400 {
        if i > now { break; }
        let x = gx + (i as f64) * dx;
        let p = phases[i] as i64;
        rect(x, gy, dx + 0.35, gh, FILL_TINT[p]);
        let h = history[i] * gh;
        if h > 0.2 {
            rect(x, gy + gh - h, dx + 0.35, h, AREA_TINT[p]);
        }
    }

    // Dashed PEAK threshold line (ends Build-Up).
    let peak_y = gy + gh * (1.0 - PEAK_AT);
    line_w(gx, peak_y, gx + gw, peak_y, "rgba(255,184,96,0.72)", 0.65, 2.4, 2.0);
    label("PEAK", gx + gw - 1.5, peak_y - 4.0, "rgba(255,196,120,0.8)", 3.1, 2.0);

    // Smooth glowing intensity polyline connecting samples.
    var prev_x = gx;
    var prev_y = gy + gh - history[0] * gh;
    for i in 1..400 {
        if i > now { break; }
        let x = gx + (i as f64) * dx;
        let y = gy + gh - history[i] * gh;
        line_w(prev_x, prev_y, x, y, "rgba(255,244,210,0.28)", 2.0);
        line_w(prev_x, prev_y, x, y, "#f7f9ff", 0.95);
        prev_x = x;
        prev_y = y;
    }

    // Pulsing live telemetry cursor at the current sample.
    if now >= 0 && now < 400 {
        let cur_x = gx + (now as f64) * dx;
        let cur_y = gy + gh - history[now] * gh;
        line_w(cur_x, gy, cur_x, gy + gh, "rgba(255,255,255,0.25)", 0.5);
        additive(true);
        radial_glow(cur_x, cur_y, 4.5, TINT[phase], "#00000000");
        additive(false);
        ell(cur_x, cur_y, 1.5, 1.5, WHITE);
        ell(cur_x, cur_y, 0.85, 0.85, TINT[phase]);
    }

    // Clean baseline & graph frame.
    line_w(gx, gy + gh, gx + gw, gy + gh, "#4c5c7a", 0.7);
    box(gx, gy, gw, gh, "#2d3a52");

    // Bottom legend strip inside console footer.
    label("INTENSITY", gx + 0.5, 92.2, "#9aa9c4", 3.6);
    label_number(round(w.intensity * 100.0), 0, gx + 31.0, 92.2, WHITE, 3.6, 2.0);
    label("%", gx + 31.5, 92.2, "#9aa9c4", 3.6);

    // Compact mood phase legend pills (active mood highlighted).
    let leg_x = [53.0, 81.5, 102.5, 123.5];
    let leg_lbl = ["BUILD", "PEAK", "FADE", "RELAX"];
    for k in 4 {
        let active = w.director && w.phase == k;
        let lx = leg_x[k];
        ell(lx, 94.0, if active { 1.35 } else { 0.95 }, if active { 1.35 } else { 0.95 }, TINT[k]);
        label(leg_lbl[k], lx + 2.6, 92.2, if active { TINT[k] } else { "#5e6c85" }, 3.4);
    }
}

export "ai-director" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let director = toggle("director");
    if director != w.director { clock.started = false; }  // replay from the start with the new mode
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World { director: director, .. };
        for i in 400 { history[i] = 0.0; phases[i] = 0; }
    }
    for i in steps {
        tick(Input {});
        world_step();
    }
    let t = sim_time();

    draw_street(t);
    draw_flashlights(t);

    for &z in w.zs {
        if !z.alive { continue; }
        draw_infected(z, t);
    }
    for s in 4 {
        draw_survivor(s, t);
    }

    // Crimson bite flash vignette around the survivors when bitten.
    if w.flash > 0.0 {
        let a = clamp(w.flash / 0.14, 0.0, 1.0);
        additive(true);
        opacity(a * 0.65);
        radial_glow(GROUP_X, GROUP_Y, 24.0, "rgba(255,58,76,0.7)", "rgba(255,30,50,0.0)");
        additive(false);
        opacity(a * 0.25);
        box(1.0, TOP, 158.0, BOTTOM - TOP, "#ff4757");
        opacity(1.0);
    }

    draw_rain(t);
    draw_hud_and_graph(t);
}
