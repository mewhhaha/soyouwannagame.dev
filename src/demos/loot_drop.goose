namespace loot_drop_lesson;
import stage;
import kit;
import wayfarer;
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

// ---- the crypt ----

// The items live on a flat floor in stage units. This is the same floor in the 3D scene.
fn deep(y: f64) -> f64 { return 50 + (y - 70) * 1.9; }
let LOOK = 0.60;

fn column3(x: f64, y: f64) {
    shape3(BLOCK, x, y, 2, 17, 17, 6, "#5b5166", GRAIN);
    shape3(BLOCK, x, y, 6.5, 14.5, 14.5, 3, "#6d6178", GRAIN);
    shape3(DRUM, x, y, 34, 10.5, 10.5, 54, "#655a72", GRAIN);
    for j in 8 {
        let a = j * PI / 4;
        shape3(DRUM, x + 5.3 * cos(a), y + 5.3 * sin(a), 34, 2.6, 2.6, 54, "#746882", GRAIN);
    }
    shape3(DRUM, x, y, 9.5, 14, 14, 2.4, "#857893");
}

fn brazier3(x: f64, y: f64, t: f64) {
    for j in 3 {
        let a = j * 2.094 + 0.4;
        rod3(x + 5 * cos(a), y + 5 * sin(a), 0, x + 1.5 * cos(a), y + 1.5 * sin(a), 9, 0.7, "#3a3140", METAL);
    }
    shape3(DRUM, x, y, 9.4, 9, 9, 2.2, "#c08a3e", METAL);
    shape3(DRUM, x, y, 10.8, 10.4, 10.4, 1, "#e2ad58", METAL);
    for j in 7 {
        let u = (t * 1.5 + j * 0.143) % 1.0;
        let a = j * 2.4;
        let r = (1 - u) * 2.6;
        let s = 4.6 * (1 - u) + 0.6;
        shape3(GEM, x + r * cos(a) + sin(t * 7 + j) * u, y + r * sin(a), 11.5 + u * 11, s, s, s * 1.7,
               if u < 0.35 { "#ffe08a" } else if u < 0.7 { "#ff9a32" } else { "#e2501c" }, NEON, t * 2 + j);
    }
}

fn crypt3(t: f64) {
    // Uneven flagstones, a round dais with a ring of brass, and the back wall in shadow.
    for i in 17 {
        for j in 13 {
            let k = scenic_seed(i * 13.0 + j);
            let c = if k < 0.3 { "#4c4560" } else if k < 0.65 { "#564e6b" } else { "#615976" };
            shape3(BLOCK, i * 14 - 32.0, j * 14 - 46.0, -3 + k * 0.7, 13.6, 13.6, 4, c, GRAIN);
        }
    }
    shape3(DRUM, 86, 52, -0.6, 108, 84, 1.6, "#6b5f7b", GRAIN);
    shape3(DRUM, 86, 52, 0.1, 100, 77, 1.2, "#b98a45", METAL);
    shape3(DRUM, 86, 52, 0.25, 96, 73, 1.3, "#4a4260", GRAIN);
    for j in 24 {
        let a = j * PI / 12;
        shape3(GEM, 86 + 44 * cos(a), 52 + 33 * sin(a), 1, 2.4, 2.4, 1, "#d8a558", METAL);
    }
    shape3(BLOCK, 80, -46, 26, 300, 6, 66, "#3c3550", GRAIN);
    for j in 5 {
        let x = 80 + (j - 2) * 38.0;
        shape3(BLOCK, x, -42.4, 24, 21, 2, 44, "#2b2540", GRAIN);
        shape3(DRUM, x, -42.4, 45, 21, 21, 2, "#2b2540", 0, 0, PI / 2);
        // Stained glass, lit from outside.
        for m in 3 {
            for n in 5 {
                let c = if (m + n) % 3 == 0 { "#5b3f9a" } else if (m * n) % 2 == 0 { "#2f5e9e" } else { "#8a3560" };
                shape3(BLOCK, x + (m - 1) * 5.4, -41.2, 13 + n * 8.0, 4.8, 0.6, 7.2, c, NEON);
            }
        }
    }
    for j in 4 { column3(80 + (j - 1.5) * 44, -28); }
    column3(-14, 34);
    column3(176, 30);
    brazier3(36, -12, t);
    brazier3(131, -12, t + 0.4);
}

// A horned hoarder, stuffed with everything it ever stole.
fn ogre3(t: f64, hurt: f64, grow: f64) {
    if grow < 0.05 { return; }
    let breath = 1 + 0.03 * sin(t * 3);
    let skin = if hurt > 0.1 { "#ffd9c8" } else { "#b5402f" };
    let dark = if hurt > 0.1 { "#ffb9a4" } else { "#7d2431" };
    push3(EX + hurt * 4, 50, 0, 0.35, 0, hurt * 0.2, 1.25 * grow);
    for i in 2 {
        let s = i * 2 - 1.0;
        rod3(s * 3.6, 0, 7, s * 4.2, 1, 1.5, 2.3, dark);
        shape3(ROUND, s * 4.4, 2, 1.2, 4.6, 6, 2.6, "#4d1826");
        shape3(BALL, s * 8, 0, 14.5, 6.4, 6, 6, skin);
        rod3(s * 8.4, 0, 14, s * 10.6, 3.5, 8, 2.1, skin);
        shape3(BALL, s * 10.8, 4, 7.4, 5.2, 5.2, 5, dark);
        shape3(ROUND, s * 9.6, 1.8, 10.6, 5, 5, 2, "#d9a04a", METAL);
        for j in 3 { shape3(CONE, s * 10.8 + (j - 1) * 1.5, 6.4, 6, 1, 1, 2.4, "#f4e3c4", 0, 0, -1.9); }
    }
    shape3(BALL, 0, 0, 10, 15 * breath, 12.5 * breath, 13.5, skin);
    shape3(BALL, 0, 2.6, 9.6, 11 * breath, 9.5 * breath, 10.5, "#e08a5c");
    shape3(ROUND, 0, 0, 5.8, 13.5, 11.5, 2.4, "#53301f");
    shape3(DRUM, 0, 6.2, 5.8, 4, 4, 1, "#ffcf5a", METAL, 0, PI / 2);
    push3(0, 2, 18.6, 0, 0.12 + 0.04 * sin(t * 2.2));
    shape3(BALL, 0, 0, 0, 10, 9, 8.6, skin);
    shape3(ROUND, 0, 3.4, -2.6, 8, 3.8, 3, dark);
    for i in 2 {
        let s = i * 2 - 1.0;
        rod3(s * 3.4, 0, 2.8, s * 6.6, 0.4, 4.4, 1.4, "#e9d5ae");
        rod3(s * 6.6, 0.4, 4.4, s * 7.2, 0.6, 8.2, 0.95, "#f7ead0");
        shape3(BALL, s * 1.9, 4, 0.9, 2.1, 1.2, 1.8, "#ffd23c", NEON);
        shape3(BALL, s * 1.8, 4.6, 0.8, 0.7, 0.6, 1.3, "#2c0b14");
        rod3(s * 0.7, 4.4, 1.7, s * 3.2, 3.8, 2.8, 0.55, dark);
        shape3(CONE, s * 2.4, 4.9, -1, 1.2, 1.2, 2.6, "#fff3d6");
    }
    pop3();
    // The sack on its back spills coins.
    shape3(BALL, -1, -6, 13, 12, 9, 13, "#8a6238", GRAIN);
    shape3(DRUM, -1, -6, 19.6, 4, 4, 2.4, "#6b4826");
    for j in 6 { shape3(DRUM, -4 + j * 1.3, -5, 20.4 + (j % 3) * 0.5, 2.4, 2.4, 0.5, "#ffce4d", METAL, 0, 0.5 + j, 0.4 * j); }
    pop3();
}

// What dropped. The shape says what it is and the glowing rim says how rare.
fn thing3(it: Item, i: i64, t: f64) {
    let c = tier_color(it.tier);
    let fly = it.state != 2;
    var s = 0.95 + 0.11 * it.tier;
    if it.state == 3 { s *= max(0.3, 1.0 - it.vx / 400.0); }
    if it.state == 2 && !burst { s *= min(1.0, it.rest * 6.0 + 0.2); }
    let y = deep(it.y);
    let bob = if fly { 0.0 } else { 0.5 + 0.35 * sin(t * 3 + i) };
    let spin = if fly { it.age * 7 + i } else { t * 0.7 + i };
    if !fly && it.tier > 0 {
        shape3(DRUM, it.x, y, 1.15, 9.5 * s, 9.5 * s, 0.25, c, NEON);
        shape3(DRUM, it.x, y, 1.25, 8.1 * s, 8.1 * s, 0.25, "#2c2540");
    }
    push3(it.x, y, 3.4 + it.z * 0.75 + bob, spin, 0, if fly { it.age * 5 } else { 0.0 }, s);
    let kind = if it.tier == 0 { i % 2 } else { 2 + (i * 7 + it.tier) % 5 };
    if kind == 0 {
        for j in 5 { shape3(DRUM, (j % 3) * 1.6 - 1.6, (j % 2) * 1.6 - 0.8, -1.4 + j * 0.45, 3.2, 3.2, 0.6, "#ffcb45", METAL, 0, 0.15 * j); }
    } else if kind == 1 {
        shape3(BALL, 0, 0, 0, 4.4, 4.4, 4.2, "#e23a4e", METAL);
        shape3(DRUM, 0, 0, 2.7, 1.7, 1.7, 2, "#cfe6ee");
        shape3(DRUM, 0, 0, 3.9, 2, 2, 0.9, "#8a5a34");
    } else if kind == 2 {
        // Sword.
        shape3(BLOCK, 0, 0, 4.6, 1.9, 0.6, 10, "#eef4ff", METAL);
        shape3(PEAK, 0, 0, 10.3, 1.9, 0.6, 1.8, "#eef4ff", METAL);
        shape3(BLOCK, 0, 0, 4.4, 0.6, 0.8, 8, c, NEON);
        shape3(ROUND, 0, 0, -0.6, 6, 1.4, 1.2, "#e0a243", METAL);
        rod3(0, 0, -0.8, 0, 0, -3.6, 0.6, "#5c3424");
        shape3(BALL, 0, 0, -4, 1.6, 1.6, 1.6, c, NEON);
    } else if kind == 3 {
        // Shield.
        shape3(DRUM, 0, 0, 1.4, 8.4, 8.4, 1.4, "#b9c3da", METAL, 0, PI / 2);
        shape3(DRUM, 0, 0.5, 1.4, 6.8, 6.8, 1.2, "#37406a", 0, 0, PI / 2);
        shape3(GEM, 0, 1.4, 1.4, 4, 2, 4.6, c, NEON);
    } else if kind == 4 {
        // Ring.
        for j in 14 {
            let a = j * PI / 7;
            let b = a + PI / 7;
            rod3(2.7 * cos(a), 0, 2.7 * sin(a), 2.7 * cos(b), 0, 2.7 * sin(b), 0.6, "#ffd05e", METAL);
        }
        shape3(GEM, 0, 0, 4, 3, 3, 3.6, c, NEON);
    } else if kind == 5 {
        // Helm.
        shape3(BALL, 0, 0, 1.2, 6.6, 7, 7, "#cdd5e6", METAL);
        shape3(ROUND, 0, 2.6, 0.6, 4.6, 2.4, 1.4, "#1b1a2c");
        shape3(BLOCK, 0, 0, 4.6, 0.9, 7, 2.6, c, NEON);
        shape3(DRUM, 0, 0, -1.8, 6.8, 7, 1.4, "#e0a243", METAL);
    } else {
        // Book of spells.
        shape3(BLOCK, 0, 0, 1, 6, 2.2, 7.6, "#f1e6c8");
        shape3(BLOCK, 0, 1.2, 1, 6.6, 0.6, 8.2, "#5a2c4a");
        shape3(BLOCK, 0, -1.2, 1, 6.6, 0.6, 8.2, "#5a2c4a");
        shape3(GEM, 0, 1.8, 1, 3.4, 1.2, 4.4, c, NEON);
    }
    pop3();
}

fn hero3(t: f64) {
    // Raise the sword, then bring it down on the frame of the kill.
    let u = clamp(1 - (w.next_kill - sim_time()) / 0.42, 0.0, 1.0);
    let raised = if w.alive { smoothly(0.0, 0.55, u) - 1.25 * smoothly(0.72, 1.0, u) } else { -1.25 * exp(-w.pop * 5) };
    let run = if w.alive && w.born < 0.2 { 0.0 } else { u * (1 - u) * 2 };
    let near = 24 * smoothly(0.25, 0.95, u) * (if w.alive { 1.0 } else { 0.0 }) + (if w.alive { 0.0 } else { 24 * (1 - smoothly(0.35, 1.2, w.pop)) });
    let x = HOME_X + near;
    let y = 60.0;
    push3(x, y, 0.8, -0.18, 0, 0, 1.5);
    let hz = 3.2 + 6.5 * raised;
    let hx = 4.4 - 1.6 * max(0.0, raised);
    traveller3(Pose { phase: near / 17.4, stride: min(1.0, run * 3), lean: -0.16 * raised, right: 1, rx: hx, ry: 3, rz: hz,
                      left: 1, lx: 3.4, ly: -3.4, lz: 2.6, blink: if t % 3.1 < 0.12 { 1.0 } else { 0.0 } }, "#3f62b8", "#d8433b", "#6e3b22");
    push3(hx + 0.2, 3.2, 6.3 + hz, 0, 0, 0.75 - 1.2 * raised);
    shape3(BLOCK, 0, 0, 6.8, 1.9, 0.5, 11, "#f2f7ff", METAL);
    shape3(PEAK, 0, 0, 13.2, 1.9, 0.5, 2, "#f2f7ff", METAL);
    shape3(ROUND, 0, 0, 1, 4.8, 1.3, 1.1, "#e8ad4a", METAL);
    pop3();
    push3(4.4, -3.8, 8.6, 0.25);
    shape3(DRUM, 0, 0, 0, 7.4, 7.4, 1, "#d8dff0", METAL, 0, 0, PI / 2);
    shape3(DRUM, 0.4, 0, 0, 6, 6, 0.9, "#c93b3b", 0, 0, 0, PI / 2);
    shape3(GEM, 1, 0, 0, 1, 2.4, 3.4, "#ffd46a", METAL);
    pop3();
    pop3();
}

// One hue per tier:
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

// A turning star at the foot of a beam.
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

// A column of light, drawn over the finished 3D picture. (x, y) is where the item rests on screen.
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

    // 1. A pool of light on the floor.
    save();
    translate(it.x, it.y);
    scale(1.0, 0.36);
    opacity(pulse * appear);
    radial_glow(0, 0, outer_w * 1.45, strong, zero);
    radial_glow(0, 0, outer_w * 0.65, "rgba(255,255,255,0.65)", zero);
    restore();

    // 2. The column: a wide soft edge, a bright shaft and a white spine.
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

    // 4. The star at the foot.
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

    // The camera jumps with the burst.
    let jolt = if w.alive || !burst { 0.0 } else { exp(-w.pop * 7) };
    scene3(time, 0.03 * sin(time * 0.3), LOOK, 1.18 + 0.05 * jolt, "#130f22", "#2a2038", 84 + jolt * sin(time * 80), 44 + jolt * cos(time * 71), 9, 260);
    night3(0.62);
    let flick = 0.92 + 0.08 * sin(time * 11) * sin(time * 4.3);
    torch3(36, -12, 15, 0, 2 * PI, 88 * flick, "#ff9a48", 0.9);
    torch3(131, -12, 15, 0, 2 * PI, 88 * flick, "#ff9a48", 0.9);
    torch3(84, 90, 40, 0, 2 * PI, 130, "#8f9ad8", 0.25);
    if !w.alive && burst { torch3(EX, 52, 14, 0, 2 * PI, 90 * exp(-w.pop * 2.4) + 1, "#ffd27a", 1.6 * exp(-w.pop * 3)); }
    crypt3(time);
    hero3(time);
    if w.alive {
        ogre3(time, 0, smoothly(0.0, 0.45, w.born));
    } else if burst && w.pop < 0.5 {
        // Bits of armour and smoke where it stood.
        for i in 22 {
            let a = i * 2.4;
            let r = 5 + w.pop * (30 + 26 * scenic_seed(i));
            let s = 6.5 * (1 - w.pop * 2) * (0.5 + scenic_seed(i + 9));
            shape3(BALL, EX + r * cos(a), 50 + r * sin(a) * 0.8, 6 + 34 * w.pop * scenic_seed(i + 30), s, s, s, if i % 3 == 0 { "#ffcf74" } else { "#9a4a56" }, if i % 3 == 0 { NEON } else { 0.0 });
        }
    }
    for i in 32 { if w.items[i].state > 0 { thing3(w.items[i], i, time); } }
    if w.dust_t < 0.3 {
        hoop3(w.dust_x, deep(w.dust_y), 1.4, 3 + w.dust_t * 24, 0.35 * (1 - w.dust_t / 0.3), "#d9cbb4");
    }
    finish3();

    // The columns of light go over the finished picture.
    if beams {
        for i in 32 {
            var it = w.items[i];
            if it.state != 2 { continue; }
            let sx = screen3(0, it.x, deep(it.y), 1);
            let sy = screen3(1, it.x, deep(it.y), 1);
            it.x = sx;
            it.y = sy;
            draw_beam(it, time);
        }
    }
    if !w.alive && burst && w.pop < 0.3 { fire_frame(screen3(0, EX, 50, 12), screen3(1, EX, 50, 12), 62, 1 + w.pop * 10, true); }
    additive(true);
    for i in 14 {
        let u = (time * 0.32 + i * 0.137) % 1.0;
        let x = if i % 2 == 0 { 36.0 } else { 131.0 };
        opacity((1 - u) * 0.8);
        ell(screen3(0, x, -12, 14) + sin(time * 2 + i * 1.7) * (2 + 6 * u), screen3(1, x, -12, 16) - u * 30, 0.45, 0.45, "#ffc56a");
    }
    opacity(1);
    additive(false);

    let names = ["LEGEND", "SET", "RARE", "MAGIC"];
    round_rect(4, 3.5, 84, 7, 3.5, "rgba(10,7,20,0.72)");
    for i in 4 {
        let x = 9.0 + i * 20.5;
        ell(x, 7, 1.5, 1.5, tier_color(4 - i));
        label(names[i], x + 3, 5.4, tier_color(4 - i), 3.4);
    }
}
