namespace pickup_magnet_lesson;
import stage;
import kit;
import std;
import math;

// Gems drop around the player. Any gem that comes inside the magnet radius is hooked: from then
// on it flies at the player and speeds up every step, so nothing has to be stepped on exactly.

let LOOP = 22.85;       // the autopilot's path repeats after this long
let SPEED = 38.0;
let TOUCH = 3.6;        // how close a gem must be to count when there is no magnet
let LIFE = 5.0;         // seconds a gem waits on the ground
let EVERY = 0.25;       // seconds between drops
let SLOTS = 24;

struct Gem { x: f64 = 0, y: f64 = 0, life: f64 = 0, hooked: f64 = -1, vx: f64 = 0, vy: f64 = 0, spin: f64 = 0 }
struct World {
    x: f64 = 80, y: f64 = 50, facing: f64 = 1.0,
    gems: Gem[24] = [Gem {}; 24],
    next: i64 = 0, drop: f64 = 0.2, seed: i64 = 7,
    got: i64 = 0, lost: i64 = 0, pop: f64[3][8] = [[-9.0, 0.0, 0.0]; 8], pops: i64 = 0,
}
var w = World {};

// A small random number generator: the same seed always gives the same drops.
fn rnd() -> f64 {
    w.seed = (w.seed * 1103515245 + 12345) % 2147483648;
    return ((w.seed / 65536) % 32768) / 32768.0;
}

// A figure of eight across the field, close to the gems but never exactly on them.
fn replay() -> Input {
    let t = sim_time();
    return Input { x: 0.8 * cos(0.55 * t), y: 0.7 * cos(0.825 * t) };
}

fn step(ctrl: Pad, magnet: bool, radius: f64) {
    if ctrl.x > 0.08 { w.facing = 1.0; } else if ctrl.x < -0.08 { w.facing = -1.0; }
    w.x = clamp(w.x + ctrl.x * SPEED * STEP, 6.0, 154.0);
    w.y = clamp(w.y + ctrl.y * SPEED * STEP, 6.0, 94.0);
    let t = sim_time();

    // Drop a gem somewhere around the player every so often.
    w.drop -= STEP;
    if w.drop <= 0 {
        w.drop += EVERY;
        let a = rnd() * 2 * PI;
        let d = 14 + rnd() * 52;
        let g = Gem {
            x: clamp(w.x + d * cos(a), 8.0, 152.0), y: clamp(w.y + 0.8 * d * sin(a), 8.0, 92.0),
            life: LIFE, spin: rnd() * 6,
        };
        if w.gems[w.next].life > 0 && w.gems[w.next].hooked < 0 { w.lost += 1; }
        w.gems[w.next] = g;
        w.next = (w.next + 1) % SLOTS;
    }

    for &g in w.gems {
        if g.life <= 0 { continue; }
        let d = hypot(w.x - g.x, w.y - g.y);
        if d < TOUCH {
            g.life = 0;
            w.got += 1;
            w.pop[w.pops % 8] = [t, g.x, g.y];
            w.pops += 1;
            continue;
        }
        // The trick: inside the radius a gem is hooked, and a hooked gem speeds up every step.
        if magnet && g.hooked < 0 && d < radius { g.hooked = 0; }
        if g.hooked >= 0 {
            g.hooked += STEP;
            let speed = 20 + 330 * g.hooked * g.hooked;
            g.x += (w.x - g.x) / d * min(speed * STEP, d);
            g.y += (w.y - g.y) / d * min(speed * STEP, d);
        } else {
            g.life -= STEP;
            if g.life <= 0 { w.lost += 1; }
        }
    }
}

// Atmospheric gothic Vampire Survivors twilight meadow with stone ruins & faint moonlight halo.
fn draw_gothic_meadow(time: f64) {
    // Moonlit gothic midnight-moss meadow ground
    grad_rect(0, 0, 160, 100, "#101b22", "#162627");

    // Subtle organic meadow tile variation & grass tufts
    for j in 7 {
        for i in 10 {
            let x = i * 16.0;
            let y = j * 16.0;
            let h = (i * 19 + j * 31) % 5;
            if h == 0 || h == 2 {
                ell(x + 8.0, y + 8.0, 10.0, 7.5, "rgba(28,50,46,0.38)");
            }
            if h == 1 || h == 4 {
                // Dark grass blade clusters
                line_w(x + 4.0, y + 10.0, x + 3.2, y + 7.2, "#1f3d36", 0.7);
                line_w(x + 5.5, y + 10.2, x + 6.4, y + 7.4, "#24473e", 0.7);
            }
        }
    }

    // Weathered mossy stone ruin flagstones across the clearing center
    let stones = [
        [24.0, 26.0, 12.0, 7.0], [134.0, 24.0, 14.0, 8.0], [18.0, 76.0, 15.0, 8.0],
        [136.0, 78.0, 14.0, 7.5], [76.0, 48.0, 16.0, 9.0], [92.0, 56.0, 11.0, 6.5],
        [52.0, 68.0, 12.0, 6.5], [108.0, 32.0, 13.0, 7.0],
    ];
    for st in stones {
        round_rect(st[0] - st[2] * 0.5, st[1] - st[3] * 0.5, st[2], st[3], 1.6, "rgba(38,48,58,0.52)");
        line_w(st[0] - st[2] * 0.4, st[1] - st[3] * 0.42, st[0] + st[2] * 0.35, st[1] - st[3] * 0.42, "rgba(130,154,176,0.2)", 0.55);
    }

    // Broken gothic stone ruins & pillars anchoring the outer meadow edges
    // Top-left ruined stone arch & mossy pillar
    round_rect(6.0, 18.0, 8.0, 13.0, 1.2, "#232c3b");
    round_rect(5.0, 16.5, 10.0, 3.0, 0.9, "#364257");
    ell(10.0, 29.5, 6.5, 2.2, "rgba(6,10,14,0.45)");
    // Bottom-right weathered obelisk / tombstone ruins
    ell(148.0, 88.0, 7.5, 2.5, "rgba(6,10,14,0.48)");
    round_rect(144.0, 74.0, 7.5, 13.0, 2.5, "#252f3f");
    line_w(147.8, 76.5, 147.8, 82.0, "#46566e", 0.8);
    line_w(145.8, 78.5, 149.8, 78.5, "#46566e", 0.8);
    // Bottom-left mossy broken pillar drum
    ell(14.0, 88.0, 7.0, 2.6, "rgba(6,10,14,0.45)");
    ell(14.0, 84.5, 5.2, 3.5, "#2d384a");
    ell(14.0, 83.2, 4.4, 2.4, "#425066");
    ell(12.2, 83.4, 2.0, 1.1, "#2a694e");

    // Faint silver-blue gothic moonlight halo bathing the meadow clearing
    additive(true);
    radial_glow(82.0, 48.0, 68.0, "rgba(140,196,255,0.12)", "rgba(60,110,180,0.0)");
    radial_glow(132.0, 16.0, 36.0, "rgba(180,220,255,0.10)", "rgba(90,140,210,0.0)");
    // Drifting pale gothic meadow fireflies
    for f in 8 {
        let fx = 16.0 + f * 18.0 + sin(time * 0.9 + f * 2.1) * 6.0;
        let fy = 20.0 + ((f * 37) % 62) + cos(time * 1.1 + f * 1.7) * 4.0;
        let glow_a = 0.25 + 0.25 * sin(time * 3.0 + f * 1.4);
        opacity(glow_a);
        ell(fx, fy, 0.85, 0.85, "#9cf0e0");
    }
    additive(false);
    opacity(1.0);
}

// Sparkling faceted Vampire Survivors cyan / emerald / gold XP diamond gem!
fn draw_xp_gem(x: f64, y: f64, size: f64, hot: bool, spin: f64, tier: i64) {
    let s = size + 0.35 * sin(spin);
    let w_half = s * 0.76;

    // Tier palette: 0 cyan (classic VS blue-cyan), 1 emerald, 2 gleaming gold
    let dark = if hot { "#96fff2" } else if tier == 2 { "#d98c1a" } else if tier == 1 { "#199e63" } else { "#178ad6" };
    let mid = if hot { "#d4fffa" } else if tier == 2 { "#ffd947" } else if tier == 1 { "#38eb9b" } else { "#45e6ff" };
    let hi = if hot { WHITE } else if tier == 2 { "#fff7ba" } else if tier == 1 { "#baffdf" } else { "#c9f9ff" };

    // Ground shadow
    ell(x, y + s + 0.7, w_half * 0.95, s * 0.36, "rgba(4,8,12,0.42)");

    // Subtle magical gem glow halo
    additive(true);
    radial_glow(x, y, s * (if hot { 2.6 } else { 1.6 }),
                if hot { "rgba(185,255,248,0.52)" } else if tier == 2 { "rgba(255,215,75,0.34)" } else if tier == 1 { "rgba(62,235,160,0.32)" } else { "rgba(72,225,255,0.35)" },
                "rgba(0,0,0,0.0)");
    additive(false);

    // Crisp dark ink diamond silhouette + faceted planes
    quad(x, y - s - 0.55, x + w_half + 0.55, y, x, y + s + 0.55, x - w_half - 0.55, y, "#07101c");
    quad(x, y - s, x + w_half, y, x, y + s, x - w_half, y, dark);
    // Upper sunlit crystal facets
    tri(x, y - s, x + w_half, y, x, y, mid);
    tri(x, y - s, x - w_half, y, x, y, hi);
    // Lower left refracted facet
    tri(x - w_half, y, x, y + s, x, y, mid);
    // Crisp specular sparkle glint
    if hot || sin(spin * 1.4) > 0.65 {
        cross(x - w_half * 0.3, y - s * 0.38, WHITE, 1.35);
    }
}

// Expressive dark-cloaked Vampire Survivors gothic hunter!
fn draw_hunter(x: f64, y: f64, facing: f64, time: f64) {
    let bob = sin(time * 9.5) * 0.6;
    let cape_wave = sin(time * 7.0) * 1.3;

    // Ground contact shadow
    opacity(0.48);
    ell(x, y + 6.2, 6.2, 2.2, "#05090e");
    opacity(1.0);

    save();
    translate(x, y + bob);
    scale(facing, 1.0);

    // Billowing gothic midnight cloak with rich crimson inner lining
    tri(-1.5, -5.2, -7.8 - cape_wave * 0.5, 5.2, 2.5, 5.2, "#0a0c18");
    tri(-1.0, -4.6, -6.5 - cape_wave * 0.5, 4.6, 1.8, 4.6, "#212642");
    tri(-1.2, -3.0, -4.8 - cape_wave * 0.3, 4.4, 1.2, 4.4, "#9e1c36");

    // Hunter tunic, silver cross-belt & high collar
    quad(-3.2, -4.2, 3.0, -4.2, 3.6, 4.8, -3.6, 4.8, "#0b0d1a");
    quad(-2.4, -3.6, 2.3, -3.6, 2.8, 4.2, -2.8, 4.2, "#2b3252");
    line_w(-2.2, -3.2, 2.5, 2.6, "#c9d4eb", 0.85);
    rect(-2.8, 0.6, 5.6, 1.2, "#6e3824");
    rect(0.2, 0.5, 1.3, 1.4, GOLD);

    // Expressive hooded head + wide-brimmed gothic vampire hunter hat!
    ell(0.0, -6.6, 3.0, 2.8, "#0a0c18");
    ell(0.4, -6.5, 2.2, 2.0, "#1c2138");
    // Glowing determined pale cyan-white hunter eyes under hat brim
    ell(1.2, -6.4, 0.7, 0.45, "#d8f8ff");
    // Iconic gothic wide-brimmed hunter hat
    ell(0.0, -8.3, 5.4, 1.5, "#0b0d1a");
    ell(0.0, -8.5, 4.6, 1.05, "#2b314f");
    quad(-2.8, -11.4, 2.6, -11.4, 3.2, -8.5, -3.2, -8.5, "#15192e");
    rect(-2.9, -9.2, 5.8, 0.9, "#c4233f");

    restore();
}

export "pickup-magnet" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let magnet = toggle("magnet");
    let radius = number_control("radius", 24);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay()), magnet, radius);
    }

    let t = sim_time();
    draw_gothic_meadow(t);

    // Crisp glowing arcane magnet radius ring around the hunter
    if magnet && radius > 0.5 {
        additive(true);
        radial_glow(w.x, w.y, radius, "rgba(76,240,214,0.16)", "rgba(45,190,180,0.02)");
        additive(false);
        ring_w(w.x, w.y, radius, "#63f5dc", 0.95, 3.2, 2.4);
        opacity(0.32);
        ring_w(w.x, w.y, max(2.0, radius - 2.2), "#b5fff2", 0.5);
        opacity(1.0);
    }

    // Sparkling XP gems & magnetic swoop trails!
    for g in w.gems {
        if g.life <= 0 { continue; }
        let hot = g.hooked >= 0;
        let tier_raw = (floor(g.spin * 10.0) as i64) % 7;
        let tier = if tier_raw == 0 { 2 } else if tier_raw <= 2 { 1 } else { 0 };
        if hot {
            // Glowing swooping magnetic pickup trail behind accelerating gem!
            let d = hypot(w.x - g.x, w.y - g.y);
            let back = min(2.5 + 42.0 * g.hooked * g.hooked, 16.0);
            if d > 1.0 {
                let tx = g.x - (w.x - g.x) / d * back;
                let ty = g.y - (w.y - g.y) / d * back;
                let trail_c = if tier == 2 { "rgba(255,222,102,0.55)" } else if tier == 1 { "rgba(92,255,182,0.55)" } else { "rgba(128,248,255,0.6)" };
                additive(true);
                line_w(g.x, g.y, tx, ty, trail_c, 2.4);
                line_w(g.x, g.y, (g.x + tx) * 0.5, (g.y + ty) * 0.5, "rgba(255,255,255,0.85)", 1.0);
                additive(false);
            }
        }
        let fade = if hot { 1.0 } else { clamp(g.life / 1.2, 0.0, 1.0) };
        opacity(fade);
        draw_xp_gem(g.x, g.y, 3.2, hot, g.spin + 6.0 * t, tier);
        opacity(1.0);
    }

    // Collection pickup shockwave rings
    for p in w.pop {
        let age = t - p[0];
        if age < 0 || age > 0.3 { continue; }
        let u = age / 0.3;
        additive(true);
        opacity(1.0 - u);
        radial_glow(p[1], p[2], 3.0 + 7.5 * u, "rgba(180,255,244,0.75)", "rgba(80,220,255,0.0)");
        ring_w(p[1], p[2], 2.0 + 9.0 * u, "#d4fff9", 0.95);
        additive(false);
        opacity(1.0);
    }

    // Dark-cloaked vampire hunter
    draw_hunter(w.x, w.y, w.facing, t);

    // ---- Crisp dark-pill gothic HUD counters ----
    round_rect(3.0, 3.0, 56.0, 12.2, 2.4, "rgba(10,12,24,0.88)");
    line_w(5.5, 3.4, 56.5, 3.4, "rgba(99,245,220,0.58)", 0.55);
    draw_xp_gem(9.5, 9.2, 2.8, false, t * 4.0, 0);
    label("COLLECTED", 15.0, 6.2, "#c8d0f0", 3.6);
    label_number(w.got, 0, 56.5, 5.2, MINT, 5.2, 2);

    round_rect(101.0, 3.0, 56.0, 12.2, 2.4, "rgba(10,12,24,0.88)");
    line_w(103.5, 3.4, 154.5, 3.4, "rgba(255,93,108,0.58)", 0.55);
    label("LEFT BEHIND", 104.5, 6.2, "#c8d0f0", 3.6);
    label_number(w.lost, 0, 154.5, 5.2, RED, 5.2, 2);
}
