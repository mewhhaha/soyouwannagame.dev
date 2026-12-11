namespace loot_drop_lesson;
import stage;
import kit;
import std;
import math;

// A defeated enemy bursts into loot. Each item flies out on its own little arc, bounces and
// settles. Rarity is read from colour first, and from a column of light for the rare ones,
// so a whole pile can be judged at a glance.

let LOOP = 12.0;
let PERIOD = 4.0;       // seconds between kills
let FIRST = 1.0;        // when the first kill lands
let EX = 92.0;          // where the chest / target sits (screen position of its base)
let EY = 70.0;
let GRAVITY = 300.0;
let HOME_X = 34.0;      // where the hero stands, and where collected items fly
let HOME_Y = 76.0;

// state 0 empty, 1 in the air, 2 resting on the floor, 3 flying to the player
struct Item { x: f64 = 0, y: f64 = 0, z: f64 = 0, vx: f64 = 0, vy: f64 = 0, vz: f64 = 0,
              state: i64 = 0, tier: i64 = 0, bounces: i64 = 0, rest: f64 = 0, age: f64 = 0, wait: f64 = 0 }

struct World {
    next_kill: f64 = 1.0,
    alive: bool = true,
    revive: f64 = 0,
    pop: f64 = 0,            // seconds since the burst
    born: f64 = 9,           // seconds since the chest respawned
    swing: f64 = 0,
    seed: i64 = 3,
    items: Item[32] = [Item {}; 32],
    head: i64 = 0,
    dust_x: f64 = 0, dust_y: f64 = 0, dust_t: f64 = 9,
}
var w = World {};
var luck = 0.4;
var beams = true;
var burst = true;

fn rnd() -> f64 {
    w.seed = (w.seed * 1103515245 + 12345) % 2147483648;
    return ((w.seed / 65536) % 32768) / 32768.0;
}

// Tier 0 common, 1 Violet Magic, 2 Sapphire Rare, 3 Emerald Set, 4 Orange Legendary.
fn roll_tier() -> i64 {
    let r = rnd();
    let t4 = 0.012 + 0.16 * luck;
    let t3 = t4 + 0.04 + 0.18 * luck;
    let t2 = t3 + 0.10 + 0.14 * luck;
    let t1 = t2 + 0.25;
    if r < t4 { return 4; }
    if r < t3 { return 3; }
    if r < t2 { return 2; }
    if r < t1 { return 1; }
    return 0;
}

fn spawn_item(order: i64) {
    let a = rnd() * 6.2832;
    let speed = 26 + rnd() * 42;
    var it = Item { EX, EY, 8.0, cos(a) * speed, sin(a) * speed * 0.45, 80 + rnd() * 50, 1, roll_tier(), 0, 0, 0, 2.2 + 0.12 * order };
    if !burst {
        // No burst: the item just appears on the floor nearby.
        it.x = EX + cos(a) * (10 + rnd() * 22);
        it.y = EY + sin(a) * (4 + rnd() * 9);
        it.z = 0;
        it.vx = 0;
        it.vy = 0;
        it.vz = 0;
        it.state = 2;
    }
    w.items[w.head] = it;
    w.head = (w.head + 1) % 32;
}

fn kill() {
    w.alive = false;
    w.pop = 0;
    w.revive = 2.4;
    let n = 6 + (rnd() * 3) as i64;
    for i in n { spawn_item(i); }
}

fn step() {
    let t = sim_time();
    if t >= w.next_kill {
        kill();
        w.next_kill += PERIOD;
    }
    w.pop += STEP;
    w.dust_t += STEP;
    // The hero swings just before every chest burst.
    w.swing = max(0.0, w.swing - 6 * STEP);
    if w.alive && w.next_kill - t < 0.3 { w.swing = 1; }
    w.born += STEP;
    if !w.alive {
        w.revive -= STEP;
        if w.revive <= 0 {
            w.alive = true;
            w.born = 0;
        }
    }

    for i in 32 {
        var it = w.items[i];
        if it.state == 1 {
            it.age += STEP;
            it.vz -= GRAVITY * STEP;
            it.x += it.vx * STEP;
            it.y += it.vy * STEP;
            it.z += it.vz * STEP;
            it.x = clamp(it.x, 10.0, 150.0);
            it.y = clamp(it.y, 56.0, 92.0);
            if it.z <= 0 {
                // Land: keep a share of the speed as a bounce, and lose more sideways each time.
                it.z = 0;
                it.bounces += 1;
                it.vz = -it.vz * 0.42;
                it.vx = it.vx * 0.55;
                it.vy = it.vy * 0.55;
                if it.bounces >= 3 || it.vz < 14 {
                    it.state = 2;
                    it.vz = 0;
                    it.vx = 0;
                    it.vy = 0;
                    w.dust_x = it.x;
                    w.dust_y = it.y;
                    w.dust_t = 0;
                }
            }
        } else if it.state == 2 {
            it.rest += STEP;
            it.age += STEP;
            if it.rest > it.wait { it.state = 3; it.vx = 0; }
        } else if it.state == 3 {
            // Collected: speed up toward the player and shrink away.
            it.age += STEP;
            it.vx += 520 * STEP;
            let dx = HOME_X - it.x;
            let dy = HOME_Y - 10 - it.y;
            let d = max(hypot(dx, dy), 0.001);
            it.x += dx / d * it.vx * STEP;
            it.y += dy / d * it.vx * STEP;
            if d < 4 { it.state = 0; }
        }
        w.items[i] = it;
    }
}

// ---- Diablo III gothic cathedral, armored hero, chest & towering sky-beams ----

// Authentic Diablo III rarity palette:
// 4 Orange Legendary, 3 Emerald Set, 2 Sapphire Rare, 1 Violet Magic, 0 Common
fn tier_color(tier: i64) -> const u8[:] {
    if tier == 4 { return "#ff8c1a"; }
    if tier == 3 { return "#26f080"; }
    if tier == 2 { return "#38a8ff"; }
    if tier == 1 { return "#b866ff"; }
    return "#cfd4e6";
}

fn tier_rgba_strong(tier: i64) -> const u8[:] {
    if tier == 4 { return "rgba(255,140,26,0.72)"; }
    if tier == 3 { return "rgba(38,240,128,0.68)"; }
    if tier == 2 { return "rgba(56,168,255,0.62)"; }
    if tier == 1 { return "rgba(184,102,255,0.48)"; }
    return "rgba(207,212,230,0.0)";
}

fn tier_rgba_soft(tier: i64) -> const u8[:] {
    if tier == 4 { return "rgba(255,112,16,0.34)"; }
    if tier == 3 { return "rgba(32,220,114,0.30)"; }
    if tier == 2 { return "rgba(48,148,255,0.26)"; }
    if tier == 1 { return "rgba(176,88,255,0.20)"; }
    return "rgba(207,212,230,0.0)";
}

fn tier_rgba_zero(tier: i64) -> const u8[:] {
    if tier == 4 { return "rgba(255,140,26,0.0)"; }
    if tier == 3 { return "rgba(38,240,128,0.0)"; }
    if tier == 2 { return "rgba(56,168,255,0.0)"; }
    return "rgba(184,102,255,0.0)";
}

// Rotating radiant star flare at the base of rare / set / legendary pillars.
fn draw_star_flare(x: f64, y: f64, radius: f64, rot: f64, col: const u8[:], rays: i64) {
    save();
    translate(x, y);
    rotate(rot);
    for k in rays {
        save();
        rotate(k * PI / (rays as f64));
        tri(-radius, 0, 0, -radius * 0.14, radius, 0, col);
        tri(-radius, 0, 0, radius * 0.14, radius, 0, col);
        tri(-radius * 0.6, 0, 0, -radius * 0.07, radius * 0.6, 0, "#ffffff");
        tri(-radius * 0.6, 0, 0, radius * 0.07, radius * 0.6, 0, "#ffffff");
        restore();
    }
    restore();
}

// Dramatic towering Diablo III vertical sky-beam with ground light pool & rotating radiant star flare!
fn draw_beam(it: Item, time: f64) {
    if it.tier < 1 { return; }
    var height = 18.0;
    var outer_w = 5.0;
    var mid_w = 2.2;
    if it.tier == 2 { height = 38.0; outer_w = 7.5; mid_w = 3.2; }
    if it.tier == 3 { height = 58.0; outer_w = 9.5; mid_w = 4.2; }
    if it.tier == 4 { height = 76.0; outer_w = 12.5; mid_w = 5.4; }

    let appear = clamp(it.rest * 5.0 + 0.15, 0.0, 1.0);
    let h = height * appear;
    let pulse = 0.84 + 0.16 * sin(time * 5.5 + it.x * 0.4);
    let col = tier_color(it.tier);
    let strong = tier_rgba_strong(it.tier);
    let soft = tier_rgba_soft(it.tier);
    let zero = tier_rgba_zero(it.tier);

    additive(true);

    // 1. Lush ground light pool squashed in perspective on the cathedral tiles.
    save();
    translate(it.x, it.y);
    scale(1.0, 0.36);
    opacity(pulse * appear);
    radial_glow(0, 0, outer_w * 1.45, strong, zero);
    radial_glow(0, 0, outer_w * 0.65, "rgba(255,255,255,0.65)", zero);
    restore();

    // 2. Towering soft-edged vertical sky-beam (wide outer aura -> bright shaft -> blazing white spine).
    opacity(pulse * appear);
    grad_rect(it.x - outer_w * 0.5, it.y - h, outer_w, h, zero, soft, false);
    grad_rect(it.x - mid_w * 0.5, it.y - h * 0.92, mid_w, h * 0.92, zero, strong, false);
    if it.tier >= 2 {
        let core_w = if it.tier == 4 { 1.6 } else if it.tier == 3 { 1.2 } else { 0.85 };
        grad_rect(it.x - core_w * 0.5, it.y - h * 0.82, core_w, h * 0.82, "rgba(255,255,255,0.0)", "rgba(255,255,255,0.88)", false);
    }

    // 3. Rising glowing spark motes floating upward inside the light pillar.
    if it.tier >= 2 {
        let motes = if it.tier == 4 { 5 } else { 3 };
        for m in motes {
            let phase = (time * 0.65 + m * 0.27 + it.x * 0.07) % 1.0;
            let my = it.y - 2.0 - phase * h * 0.85;
            let mx = it.x + sin(time * 3.0 + m * 2.1 + it.x) * (mid_w * 0.55);
            opacity((1.0 - phase) * 0.85 * appear);
            ell(mx, my, 0.75, 0.75, "#ffffff");
            ell(mx, my, 1.4, 1.4, col);
        }
    }

    // 4. Rotating radiant Diablo III Star Flare at the beam origin (most dramatic for Legendary & Set!).
    opacity(0.92 * pulse * appear);
    if it.tier == 4 {
        draw_star_flare(it.x, it.y - 2.5, 11.5 * pulse, time * 1.15 + it.x, col, 4);
        draw_star_flare(it.x, it.y - 2.5, 6.8 * pulse, -time * 1.8 + it.x, "#ffe4a8", 2);
        ring_w(it.x, it.y, 4.5 + (time * 10.0 + it.x) % 9.0, "rgba(255,180,70,0.42)", 0.6);
    } else if it.tier == 3 {
        draw_star_flare(it.x, it.y - 2.2, 8.8 * pulse, time * 0.9 + it.x, col, 3);
    } else if it.tier == 2 {
        draw_star_flare(it.x, it.y - 2.0, 6.2 * pulse, time * 0.7 + it.x, col, 2);
    } else {
        draw_star_flare(it.x, it.y - 1.8, 3.8 * pulse, time * 0.6 + it.x, col, 2);
    }

    opacity(1);
    additive(false);
}

// Sparkling bouncing loot silhouettes tailored per rarity tier.
fn draw_item(it: Item, time: f64) {
    let col = tier_color(it.tier);
    let s = 1.0 + it.tier * 0.16;
    var grow = 1.0;
    if it.state == 3 { grow = max(0.25, 1.0 - it.vx / 400.0); }
    if it.state == 2 && !burst { grow = min(1.0, it.rest * 6.0 + 0.2); }
    let hover_bob = if it.state == 2 { 0.65 * sin(time * 4.2 + it.x) } else { 0.0 };
    let y = it.y - it.z - 2.2 - hover_bob;
    let r = 2.9 * s * grow;

    // Subtle crisp dark outline backing so items pop against bright stone & beams.
    ell(it.x, y, r * 0.95, r * 0.95, "rgba(8,6,14,0.65)");

    if it.tier == 4 {
        // Blazing Orange Legendary relic crest / star-blade.
        quad(it.x, y - r * 1.15, it.x + r * 0.95, y, it.x, y + r * 1.15, it.x - r * 0.95, y, "#ff7700");
        quad(it.x, y - r * 0.85, it.x + r * 0.65, y, it.x, y + r * 0.85, it.x - r * 0.65, y, "#ffd278");
        ell(it.x, y, r * 0.32, r * 0.32, "#ffffff");
    } else if it.tier == 3 {
        // Ornate Emerald Set amulet/cuirass shard.
        quad(it.x, y - r * 1.05, it.x + r * 0.9, y - r * 0.15, it.x, y + r * 1.05, it.x - r * 0.9, y - r * 0.15, "#19cc66");
        quad(it.x, y - r * 0.72, it.x + r * 0.55, y - r * 0.1, it.x, y + r * 0.68, it.x - r * 0.55, y - r * 0.1, "#9effc8");
    } else if it.tier == 2 {
        // Faceted Sapphire Rare blade crystal.
        quad(it.x, y - r, it.x + r * 0.78, y, it.x, y + r, it.x - r * 0.78, y, "#2e96f5");
        quad(it.x, y - r, it.x + r * 0.35, y - r * 0.2, it.x, y + r * 0.2, it.x - r * 0.38, y - r * 0.2, "#bfe6ff");
    } else if it.tier == 1 {
        // Violet Magic gem ring.
        quad(it.x, y - r * 0.95, it.x + r * 0.8, y, it.x, y + r * 0.95, it.x - r * 0.8, y, "#a654f5");
        ell(it.x - r * 0.18, y - r * 0.2, r * 0.32, r * 0.32, "#ecd4ff");
    } else {
        // Glinting silver/gold common coin.
        ell(it.x, y, r * 0.72, r * 0.72, "#a8b0c6");
        ell(it.x - r * 0.15, y - r * 0.15, r * 0.38, r * 0.38, "#eef2ff");
    }

    // Sparkle glint on higher-tier items bouncing or resting!
    if it.tier >= 2 && it.state < 3 {
        let twinkle = max(0.0, sin(time * 9.0 + it.x * 1.3));
        if twinkle > 0.35 {
            additive(true);
            opacity(twinkle);
            line_w(it.x - 2.6, y - r * 0.6, it.x + 2.6, y - r * 0.6, "#ffffff", 0.55);
            line_w(it.x, y - r * 0.6 - 2.6, it.x, y - r * 0.6 + 2.6, col, 0.55);
            opacity(1);
            additive(false);
        }
    }
}

// Detailed gothic armored Crusader / Barbarian hero standing beside the treasure chest.
fn draw_hero(time: f64) {
    let x = HOME_X;
    let y = HOME_Y;
    let breathe = sin(time * 2.8) * 0.45;
    ell(x, y + 1.4, 10.5, 3.6, "rgba(0,0,0,0.58)");

    // Flowing crimson cloak behind armor.
    tri(x - 3.5, y - 16.5 + breathe, x - 11.0, y - 0.5, x + 2.0, y - 1.5, "#6b1522");
    tri(x - 2.5, y - 15.5 + breathe, x - 8.5, y - 1.5, x + 0.8, y - 2.0, "#9c2234");

    // Armored greaves & steel boots.
    round_rect(x - 4.4, y - 7.5, 3.3, 7.6, 1.0, "#3a4254");
    round_rect(x + 1.1, y - 7.5, 3.3, 7.6, 1.0, "#4b556b");
    rect(x - 4.8, y - 1.6, 4.0, 1.8, "#222733");
    rect(x + 0.9, y - 1.6, 4.0, 1.8, "#222733");

    // Heavy gothic steel breastplate & gold-trimmed pauldrons.
    round_rect(x - 6.0, y - 16.5 + breathe, 12.0, 10.2, 2.4, "#2d3445");
    round_rect(x - 4.8, y - 15.6 + breathe, 9.6, 8.4, 1.8, "#58637d");
    // Gold filigree chest cross & belt.
    rect(x - 0.7, y - 15.0 + breathe, 1.4, 6.8, "#d9ad4e");
    rect(x - 3.6, y - 12.5 + breathe, 7.2, 1.3, "#d9ad4e");
    rect(x - 5.2, y - 8.0 + breathe, 10.4, 1.6, "#754c24");
    // Spiked shoulder pauldrons with warm torch rim highlight.
    ell(x - 5.8, y - 14.8 + breathe, 3.2, 2.8, "#454f66");
    ell(x - 5.8, y - 15.6 + breathe, 2.1, 1.5, "#a6b2cc");
    ell(x + 5.8, y - 14.8 + breathe, 3.2, 2.8, "#454f66");
    ell(x + 5.8, y - 15.6 + breathe, 2.1, 1.5, "#f0c878");

    // Visored knight helmet + crimson crest plume.
    tri(x - 1.0, y - 22.8 + breathe, x - 6.5, y - 19.5 + breathe, x + 0.5, y - 18.8 + breathe, "#b8283c");
    ell(x, y - 19.6 + breathe, 4.2, 4.4, "#3a4254");
    ell(x + 0.6, y - 20.0 + breathe, 3.2, 3.4, "#7a86a3");
    rect(x + 0.5, y - 20.2 + breathe, 3.2, 1.0, "#121520");
    // Heater shield on off-hand.
    round_rect(x - 8.8, y - 13.5 + breathe, 4.6, 7.2, 1.4, "#4b556b");
    box(x - 8.6, y - 13.3 + breathe, 4.2, 6.8, "#d9ad4e");

    // Gleaming broadsword swinging cleanly before each loot explosion!
    let ang = -0.85 + w.swing * 1.75;
    let hx = x + 5.8;
    let hy = y - 11.8 + breathe;
    if w.swing > 0.15 {
        additive(true);
        opacity(w.swing * 0.7);
        arc_stroke(hx, hy, 14.5, -1.0, ang, "#ffdfa0", 3.6);
        arc_stroke(hx, hy, 15.2, -0.7, ang, "#ffffff", 1.2);
        opacity(1);
        additive(false);
    }
    line_w(hx, hy, hx + cos(ang) * 16.5, hy + sin(ang) * 16.5, "#b8c6e0", 2.0);
    line_w(hx + cos(ang) * 2.0, hy + sin(ang) * 2.0, hx + cos(ang) * 16.2, hy + sin(ang) * 16.2, "#ffffff", 0.7);
    // Golden sword hilt crossguard.
    line_w(hx - sin(ang) * 2.8, hy + cos(ang) * 2.8, hx + sin(ang) * 2.8, hy - cos(ang) * 2.8, "#e6b84c", 1.35);
}

// Ornate golden Diablo III treasure chest that bursts open in a blazing flash of light!
fn draw_chest(time: f64) {
    if w.alive {
        let rise = min(1.0, w.born / 0.4);
        let pulse = 0.85 + 0.15 * sin(time * 4.5);
        save();
        translate(EX, EY);
        scale(rise, rise);
        // Warm golden aura pulsing softly beneath the ornate chest.
        additive(true);
        radial_glow(0, -8, 18.0 * pulse, "rgba(255,196,68,0.34)", "rgba(255,140,20,0.0)");
        additive(false);
        // Contact shadow.
        ell(0, 1.5, 13.5, 4.2, "rgba(0,0,0,0.62)");
        // Chest dark-oak body + heavy iron-and-gold straps.
        round_rect(-11.0, -12.0, 22.0, 12.5, 1.6, "#3a2214");
        grad_rect(-10.2, -11.2, 20.4, 11.0, "#6e4222", "#3d2212", false);
        // Arched golden-trimmed lid.
        round_rect(-11.6, -18.5, 23.2, 8.2, 3.4, "#59341b");
        grad_rect(-10.8, -17.8, 21.6, 6.8, "#9c6230", "#543018", false);
        // Radiant seam glow peeking out from inside the chest!
        additive(true);
        rect(-10.2, -11.2, 20.4, 1.2, "rgba(255,224,110,0.85)");
        additive(false);
        // Ornate gilded vertical bands & corner brackets.
        rect(-11.2, -17.8, 2.4, 17.8, "#d4a038");
        rect(8.8, -17.8, 2.4, 17.8, "#d4a038");
        rect(-10.8, -17.4, 0.9, 17.0, "#ffe494");
        rect(9.2, -17.4, 0.9, 17.0, "#ffe494");
        rect(-11.4, -11.4, 22.8, 1.8, "#c28c2c");
        // Glowing golden lockplate & ruby clasp.
        round_rect(-2.4, -13.0, 4.8, 5.2, 1.0, "#f0c250");
        box(-2.4, -13.0, 4.8, 5.2, "#785012");
        ell(0, -10.4, 1.1, 1.3, "#26120a");
        restore();
    } else {
        // Opened chest base remaining briefly while fading out after the burst.
        if w.pop < 1.9 {
            let fade = clamp(1.0 - max(0.0, w.pop - 1.2) / 0.7, 0.0, 1.0);
            opacity(fade);
            ell(EX, EY + 1.5, 13.0, 4.0, "rgba(0,0,0,0.48)");
            round_rect(EX - 10.5, EY - 9.0, 21.0, 9.5, 1.4, "#2d1a0f");
            rect(EX - 10.5, EY - 9.0, 2.2, 9.5, "#b8862c");
            rect(EX + 8.3, EY - 9.0, 2.2, 9.5, "#b8862c");
            // Open glowing interior.
            additive(true);
            radial_glow(EX, EY - 9.5, 12.0 * fade, "rgba(255,204,80,0.42)", "rgba(255,140,20,0.0)");
            additive(false);
            opacity(1);
        }
        // Dramatic golden burst shockwave & star flash!
        if w.pop < 0.35 {
            let u = w.pop / 0.35;
            additive(true);
            opacity(1.0 - u);
            radial_glow(EX, EY - 10, 16.0 + u * 26.0, "rgba(255,244,185,0.95)", "rgba(255,150,24,0.0)");
            draw_star_flare(EX, EY - 10, 12.0 + u * 22.0, u * 1.4, "#ffd86b", 4);
            ring_w(EX, EY - 8, 6.0 + u * 44.0, "#ffe496", 1.5);
            opacity(1);
            additive(false);
        }
    }
}

export "loot-drop" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    luck = number_control("luck", 40) / 100.0;
    beams = toggle("beams");
    burst = toggle("burst");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        tick(Input {});
        step();
    }

    // Torchlit Diablo III Gothic Cathedral 3D Blender diorama!
    draw_image("blender/diablo-cathedral.webp", 0, 0, W, H);

    // Flickering gothic brazier flames & warm rising ember motes on the flanking golden braziers.
    let f1 = 0.85 + 0.15 * sin(time * 9.0) * cos(time * 5.3);
    let f2 = 0.85 + 0.15 * sin(time * 8.3 + 1.9) * cos(time * 6.1);
    additive(true);
    radial_glow(22.5, 29.0, 26.0 * f1, "rgba(255,168,54,0.34)", "rgba(255,90,16,0.0)");
    radial_glow(137.5, 29.0, 26.0 * f2, "rgba(255,168,54,0.34)", "rgba(255,90,16,0.0)");
    // Subtle drifting ember sparks rising from the braziers.
    for e in 10 {
        let side_x = if e % 2 == 0 { 22.5 } else { 137.5 };
        let eu = (time * 0.45 + e * 0.19) % 1.0;
        let ex = side_x + sin(time * 2.5 + e * 1.7) * 5.0;
        let ey = 28.0 - eu * 24.0;
        opacity((1.0 - eu) * 0.65);
        ell(ex, ey, 0.7, 0.7, "#ffcf70");
    }
    opacity(1);
    additive(false);

    // Armored hero & bursting golden treasure chest.
    draw_hero(time);
    draw_chest(time);

    // Ground shadows under all airborne & resting items.
    for i in 32 {
        let it = w.items[i];
        if it.state > 0 && it.state < 3 {
            let sh = max(0.3, 1.0 - it.z / 60.0);
            ell(it.x, it.y, 3.8 * sh, 1.5 * sh, "rgba(0,0,0,0.62)");
        }
    }

    // Towering glowing Diablo III vertical sky-beams behind the resting loot!
    if beams {
        for i in 32 {
            if w.items[i].state == 2 { draw_beam(w.items[i], time); }
        }
    }

    // Sparkling bouncing loot items drawn crisp in front of beams.
    for i in 32 {
        if w.items[i].state > 0 { draw_item(w.items[i], time); }
    }

    // Landing dust ring.
    if w.dust_t < 0.28 {
        let u = w.dust_t / 0.28;
        opacity(0.65 * (1.0 - u));
        ring_w(w.dust_x, w.dust_y, 2.0 + w.dust_t * 26.0, "#e6d8c0", 0.7);
        opacity(1);
    }

    // Sleek dark cathedral rarity key pill at top-left & luck readout at top-right.
    round_rect(3.0, 2.5, 86.0, 7.6, 1.8, "rgba(8,6,14,0.84)");
    box(3.2, 2.7, 85.6, 7.2, "rgba(218,166,78,0.42)");
    ell(7.0, 6.3, 1.4, 1.4, "#ff8c1a");
    label("LEGEND", 9.6, 4.6, "#ffb25c", 3.2, 0);
    ell(31.0, 6.3, 1.4, 1.4, "#26f080");
    label("SET", 33.6, 4.6, "#7affb4", 3.2, 0);
    ell(48.0, 6.3, 1.4, 1.4, "#38a8ff");
    label("RARE", 50.6, 4.6, "#85ccff", 3.2, 0);
    ell(68.0, 6.3, 1.4, 1.4, "#b866ff");
    label("MAGIC", 70.6, 4.6, "#d7a8ff", 3.2, 0);

    round_rect(121.0, 2.5, 36.0, 7.6, 1.8, "rgba(8,6,14,0.84)");
    box(121.2, 2.7, 35.6, 7.2, "rgba(218,166,78,0.42)");
    label("LUCK", 124.5, 4.6, "#d6c29a", 3.3, 0);
    label_number(luck * 100.0, 0, 151.0, 4.4, "#ffd466", 3.8, 2);
    label("%", 154.2, 4.6, "#ffd466", 3.3, 2);
}
