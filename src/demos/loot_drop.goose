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
let EX = 92.0;          // where the enemy stands (screen position of its feet)
let EY = 70.0;
let GRAVITY = 300.0;
let HOME_X = 34.0;      // where the player stands, and where collected items fly
let HOME_Y = 76.0;

// state 0 empty, 1 in the air, 2 resting on the floor, 3 flying to the player
struct Item { x: f64 = 0, y: f64 = 0, z: f64 = 0, vx: f64 = 0, vy: f64 = 0, vz: f64 = 0,
              state: i64 = 0, tier: i64 = 0, bounces: i64 = 0, rest: f64 = 0, age: f64 = 0, wait: f64 = 0 }

struct World {
    next_kill: f64 = 1.0,
    alive: bool = true,
    revive: f64 = 0,
    pop: f64 = 0,            // seconds since the enemy burst
    born: f64 = 9,           // seconds since the enemy came back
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

// Tier 0 common up to 4 legendary. Luck moves weight from the common tiers to the rare ones.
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
    // The player swings just before every kill.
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

// ---- drawing ----

fn tier_color(tier: i64) -> const u8[:] {
    if tier == 4 { return "#ffb020"; }
    if tier == 3 { return "#d65cff"; }
    if tier == 2 { return "#4fb8ff"; }
    if tier == 1 { return "#5be39a"; }
    return "#b9bccf";
}

// A column of light that fades toward the top. Only rare tiers get one, and the best are tallest.
fn draw_beam(it: Item) {
    if it.tier < 2 { return; }
    let height = 30.0 + (it.tier - 2) * 20.0;
    let pulse = 0.8 + 0.2 * sin(it.age * 5 + it.x);
    let col = tier_color(it.tier);
    additive(true);
    // Stack thin slices, each fainter than the one below it. A wide dim column sits behind a
    // narrow bright one, which makes the edges look soft.
    for k in 24 {
        let u = k / 24.0;
        let top = it.y - 2 - height * (u + 1.0 / 24);
        opacity(0.22 * pulse * (1 - u));
        rect(it.x - 3, top, 6, height / 24 + 0.3, col);
        opacity(0.5 * pulse * (1 - u));
        rect(it.x - 1.6, top, 3.2, height / 24 + 0.3, col);
    }
    opacity(0.55 * pulse);
    rect(it.x - 0.5, it.y - height * 0.7 - 2, 1, height * 0.7, WHITE);
    opacity(0.4 * pulse);
    ell(it.x, it.y, 8, 3, col);
    opacity(1);
    additive(false);
}

fn draw_item(it: Item) {
    let col = tier_color(it.tier);
    let s = 1.0 + it.tier * 0.18;
    var grow = 1.0;
    if it.state == 3 { grow = max(0.2, 1 - it.vx / 400); }
    if it.state == 2 && !burst { grow = min(1.0, it.rest * 6 + 0.2); }
    let y = it.y - it.z - 2 - (if it.state == 2 { 0.4 * sin(it.rest * 3 + it.x) } else { 0.0 });
    let r = 3.0 * s * grow;
    quad(it.x, y - r, it.x + r * 0.8, y, it.x, y + r, it.x - r * 0.8, y, col);
    quad(it.x, y - r, it.x + r * 0.35, y - r * 0.2, it.x, y + r * 0.1, it.x - r * 0.4, y - r * 0.2, "#ffffff90");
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

    // Floor and back wall.
    rect(0, 0, 160, 100, "#0e1020");
    rect(0, 0, 160, 52, "#151833");
    for i in 6 {
        rect(6 + i * 28, 8, 10, 44, "#1b1f40");
    }
    ell(80, 74, 78, 25, "#2a3058");
    ell(80, 73, 74, 23, "#1b2040");
    ell(80, 73, 56, 16, "#1f2446");

    // The player and the enemy.
    ell(HOME_X, HOME_Y + 1, 9, 3, "#00000070");
    ell(HOME_X, HOME_Y - 9, 7, 9, SKY);
    ell(HOME_X, HOME_Y - 18, 4.5, 4.5, GOLD);
    let ang = -0.7 + w.swing * 1.4;
    line(HOME_X + 4, HOME_Y - 10, HOME_X + 4 + cos(ang) * 14, HOME_Y - 10 + sin(ang) * 14, "#cfd3ee");

    if w.alive {
        // A new enemy grows in from nothing.
        let rise = min(1.0, w.born / 0.4);
        ell(EX, EY + 1, 13 * rise, 3.5 * rise, "#00000070");
        ell(EX, EY - 12 * rise, 11 * rise, 12 * rise, "#7a4ac6");
        ell(EX - 4, EY - 14 * rise, 2 * rise, 2 * rise, INK);
        ell(EX + 3, EY - 14 * rise, 2 * rise, 2 * rise, INK);
    } else if w.pop < 0.25 {
        // The burst: a quick white flash and a ring.
        let u = w.pop / 0.25;
        opacity(1 - u);
        ell(EX, EY - 10, 12 + u * 14, 12 + u * 14, WHITE);
        ring(EX, EY - 8, 6 + u * 40, WHITE);
        opacity(1);
    }

    // Shadows, then beams behind the items, then the items.
    for i in 32 {
        let it = w.items[i];
        if it.state > 0 && it.state < 3 {
            let sh = max(0.3, 1 - it.z / 60);
            ell(it.x, it.y, 3.5 * sh, 1.4 * sh, "#00000090");
        }
    }
    if beams {
        for i in 32 {
            if w.items[i].state == 2 { draw_beam(w.items[i]); }
        }
    }
    for i in 32 {
        if w.items[i].state > 0 { draw_item(w.items[i]); }
    }
    if w.dust_t < 0.25 {
        opacity(0.6 * (1 - w.dust_t / 0.25));
        ring(w.dust_x, w.dust_y, 2 + w.dust_t * 24, "#b9bccf");
        opacity(1);
    }

}
