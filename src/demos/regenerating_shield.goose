namespace regenerating_shield_lesson;
import stage;
import kit;
import std;
import math;

// Halo regenerating MJOLNIR energy shield:
// Damage hits the cyan energy shield first, then the health underneath. Every hit resets
// a quiet delay timer. Duck behind the Forerunner cover pillar for `delay` seconds and the
// shield surges back with a golden hum; health never regenerates on its own.

let LOOP = 12.0;
let SHIELD = 60.0;
let VITAL = 40.0;      // health under the shield
let PLAIN = 100.0;     // the same total, as one bar
let HIT = 15.0;        // damage of one bolt
let RUN = 60.0;
let BOLT = 150.0;
let EVERY = 0.3;       // seconds between the enemy's shots

// The wall, the two places the player stands, and the gunman.
let WALL = Solid { 66, 24, 8, 28 };
let SAFE_X = 46.0;
let SAFE_Y = 38.0;
let OPEN_Y = 10.0;
let GUN_X = 138.0;
let GUN_Y = 36.0;

struct Bolt { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, live: bool = false, mine: bool = false }
struct Spark { x: f64 = 0, y: f64 = 0, born: f64 = -9 }
struct World {
    x: f64 = SAFE_X, y: f64 = SAFE_Y,
    shield: f64 = SHIELD, health: f64 = VITAL,
    regen: bool = true,
    last_hit: f64 = -99, down: f64 = -1, flash: f64 = -9, eflash: f64 = -9,
    fire: f64 = 0.1, shoot: f64 = 0,
    bolts: Bolt[24] = [Bolt {}; 24], head: i64 = 0,
    sparks: Spark[8] = [Spark {}; 8], spark_head: i64 = 0,
    t: f64 = 0,
    shield_log: f64[148] = [0.0; 148], health_log: f64[148] = [0.0; 148], upto: i64 = 0,
}
var w = World {};

fn start(regen: bool) {
    w = World {};
    w.regen = regen;
    w.shield = if regen { SHIELD } else { 0.0 };
    w.health = if regen { VITAL } else { PLAIN };
}

fn add_bolt(x: f64, y: f64, vx: f64, vy: f64, mine: bool) {
    w.bolts[w.head] = Bolt { x, y, vx, vy, true, mine };
    w.head = (w.head + 1) % 24;
}
fn add_spark(x: f64, y: f64) {
    w.sparks[w.spark_head] = Spark { x, y, w.t };
    w.spark_head = (w.spark_head + 1) % 8;
}

// The trick: damage goes to the shield first, and every hit restarts the wait.
fn hurt(amount: f64) {
    let soaked = min(w.shield, amount);
    w.shield -= soaked;
    w.health = max(0.0, w.health - (amount - soaked));
    w.last_hit = w.t;
    w.flash = w.t;
    if w.health <= 0 && w.down < 0 { w.down = w.t; }
}

// Nobody playing: step out for a while, get back behind the wall, wait, step out again.
fn pilot() -> Input {
    let t = w.t;
    let open = (t > 0.8 && t < 2.9) || (t > 7.5 && t < 9.6);
    let goal = if open { OPEN_Y } else { SAFE_Y };
    let gap = goal - w.y;
    if abs(gap) < 1.0 { return Input {}; }
    return Input { y: sign(gap) };
}

fn step(ctrl: Pad, delay: f64, rate: f64) {
    let alive = w.down < 0;
    if alive {
        w.x = clamp(w.x + ctrl.x * RUN * STEP, 6.0, 62.0);
        w.y = clamp(w.y + ctrl.y * RUN * STEP, 6.0, 64.0);
    }

    // The gunman shoots at wherever you are standing when he fires.
    w.fire -= STEP;
    if w.fire <= 0 {
        w.fire += EVERY;
        let dx = w.x - GUN_X;
        let dy = w.y - GUN_Y;
        let len = hypot(dx, dy);
        add_bolt(GUN_X - 5, GUN_Y, dx / len * BOLT, dy / len * BOLT, false);
        w.eflash = w.t;
    }
    // You shoot back whenever you can see him.
    w.shoot -= STEP;
    if alive && w.y < 22 && w.shoot <= 0 {
        w.shoot = 0.3;
        let dx = GUN_X - w.x;
        let dy = GUN_Y - w.y;
        let len = hypot(dx, dy);
        add_bolt(w.x + 4, w.y, dx / len * 200, dy / len * 200, true);
    }

    for i in 24 {
        if w.bolts[i].live {
            let b = w.bolts[i];
            let nx = b.x + b.vx * STEP;
            let ny = b.y + b.vy * STEP;
            w.bolts[i].x = nx;
            w.bolts[i].y = ny;
            let in_wall = nx > WALL.x && nx < WALL.x + WALL.w && ny > WALL.y && ny < WALL.y + WALL.h;
            if in_wall {
                w.bolts[i].live = false;
                add_spark(nx, ny);
            } else if b.mine && nx > GUN_X - 5 {
                w.bolts[i].live = false;
                w.eflash = w.t;
            } else if !b.mine && alive && hypot(nx - w.x, ny - w.y) < 4.5 {
                w.bolts[i].live = false;
                hurt(HIT);
            } else if nx < 0 || nx > 160 || ny < 0 || ny > 70 {
                w.bolts[i].live = false;
            }
        }
    }

    // The other half of the trick: a quiet spell and the shield comes back.
    if w.regen && alive && w.t - w.last_hit >= delay {
        w.shield = min(SHIELD, w.shield + rate * STEP);
    }
    w.t += STEP;
    let col = min(147, floor(w.t / LOOP * 148) as i64);
    w.shield_log[col] = w.shield;
    w.health_log[col] = w.health;
    w.upto = col;
}

// ---- Halo Forerunner Corridor, Spartan, Covenant Turret & MJOLNIR HUD ----

fn draw_forerunner_corridor(time: f64) {
    // Sleek brushed titanium-gunmetal corridor deck
    grad_rect(0, 0, 160, 70, "#101826", "#192434", false);
    grad_rect(0, 22, 160, 28, "#141f2e", "#1c2b3e", true);

    // Angular Forerunner deck plate seams & architectural wall buttresses
    for i in 0..8 {
        let bx = i * 22.0;
        line_w(bx, 0, bx, 70, "rgba(72, 108, 145, 0.16)", 0.55);
        // Chamfered 45-degree Forerunner rib plates along bottom & top wall trim
        quad(bx + 2.0, 65.0, bx + 16.0, 65.0, bx + 19.0, 70.0, bx - 1.0, 70.0, "#1f2e42");
        quad(bx + 4.0, 0.0, bx + 14.0, 0.0, bx + 11.0, 4.0, bx + 1.0, 4.0, "#1d2b3d");
    }
    for k in 0..7 {
        line_w(0, k * 10.0 + 5.0, 160, k * 10.0 + 5.0, "rgba(86, 134, 178, 0.10)", 0.5);
    }

    // Glowing cyan Forerunner energy conduits running along the corridor deck
    let pulse = 0.78 + 0.22 * sin(time * 3.2);
    opacity(0.22 * pulse);
    rect(0, 17.5, 160, 3.0, "#2ee6ff");
    rect(0, 54.5, 160, 3.0, "#2ee6ff");
    opacity(0.85 * pulse);
    line_w(0, 19.0, 160, 19.0, "#66f2ff", 0.75);
    line_w(0, 56.0, 160, 56.0, "#66f2ff", 0.75);
    // Glowing Forerunner diamond emitter nodes along conduit
    for n in 0..5 {
        let nx = 16.0 + n * 32.0;
        radial_glow(nx, 19.0, 7.0, "rgba(64, 232, 255, 0.28)", "rgba(64, 232, 255, 0.0)");
        radial_glow(nx, 56.0, 7.0, "rgba(64, 232, 255, 0.28)", "rgba(64, 232, 255, 0.0)");
        quad(nx, 17.6, nx + 1.8, 19.0, nx, 20.4, nx - 1.8, 19.0, "#b8fbff");
        quad(nx, 54.6, nx + 1.8, 56.0, nx, 57.4, nx - 1.8, 56.0, "#b8fbff");
    }
    opacity(1.0);

    // Subtle tactical "COVER" floor zone behind the Forerunner pillar
    round_rect(34, 26, 24, 24, 2.0, "rgba(56, 224, 255, 0.05)");
    box(34, 26, 24, 24, "rgba(56, 224, 255, 0.16)");

    // Metallic Forerunner Cover Pillar (exact WALL collision rect: 66, 24, 8, 28)
    rect(WALL.x + 1.6, WALL.y + 1.4, WALL.w, WALL.h, "rgba(4, 7, 12, 0.55)");
    grad_rect(WALL.x, WALL.y, WALL.w, WALL.h, "#4a5a72", "#283344", true);
    // Angular Forerunner armor bevels & glowing cyan power core slot
    rect(WALL.x, WALL.y, WALL.w, 2.4, "#8aa0bc");
    rect(WALL.x, WALL.y + WALL.h - 2.4, WALL.w, 2.4, "#232d3c");
    rect(WALL.x, WALL.y, 1.4, WALL.h, "#7c92ae");
    rect(WALL.x + WALL.w - 1.3, WALL.y, 1.3, WALL.h, "#1d2633");
    radial_glow(WALL.x + WALL.w * 0.5, WALL.y + WALL.h * 0.5, 11.0, "rgba(62, 232, 255, 0.25)", "rgba(62, 232, 255, 0.0)");
    round_rect(WALL.x + 3.0, WALL.y + 5.0, 2.0, WALL.h - 10.0, 0.8, "#56eeff");
    rect(WALL.x + 3.5, WALL.y + 6.0, 1.0, WALL.h - 12.0, "#d8fdff");
}

fn draw_covenant_gunner(eflash: f64, t: f64) {
    let eflare = t - eflash < 0.07;
    let hurt_flash = t - eflash < 0.10 && eflash > 0.0;

    // Ground hover glow & shadow
    ell(GUN_X + 0.5, GUN_Y + 3.5, 8.5, 5.2, "rgba(6, 4, 14, 0.5)");
    radial_glow(GUN_X, GUN_Y, 13.0, "rgba(216, 62, 255, 0.24)", "rgba(180, 40, 255, 0.0)");

    // Curved iridescent violet Covenant plasma turret / Elite silhouette
    let body_c = if hurt_flash { "#ffffff" } else { "#6b2e94" };
    let rim_c = if hurt_flash { "#ffe6ff" } else { "#b05ce0" };
    // Twin swept Covenant wing fins
    quad(GUN_X - 1.0, GUN_Y - 7.5, GUN_X + 7.5, GUN_Y - 4.5, GUN_X + 5.5, GUN_Y - 1.0, GUN_X - 3.5, GUN_Y - 2.8, body_c);
    quad(GUN_X - 1.0, GUN_Y + 7.5, GUN_X + 7.5, GUN_Y + 4.5, GUN_X + 5.5, GUN_Y + 1.0, GUN_X - 3.5, GUN_Y + 2.8, body_c);
    // Main curved carapace & forward plasma rifle emitter forks
    ell(GUN_X + 0.5, GUN_Y, 5.8, 5.6, body_c);
    ell(GUN_X + 1.2, GUN_Y - 1.2, 3.6, 3.0, rim_c);
    quad(GUN_X - 10.0, GUN_Y - 2.6, GUN_X - 2.0, GUN_Y - 3.2, GUN_X - 2.0, GUN_Y - 1.0, GUN_X - 9.2, GUN_Y - 1.1, "#4c226b");
    quad(GUN_X - 10.0, GUN_Y + 2.6, GUN_X - 2.0, GUN_Y + 3.2, GUN_X - 2.0, GUN_Y + 1.0, GUN_X - 9.2, GUN_Y + 1.1, "#4c226b");
    // Glowing magenta Covenant energy core
    ell(GUN_X - 1.2, GUN_Y, 2.2, 2.2, "#ff48dc");
    ell(GUN_X - 1.4, GUN_Y, 1.0, 1.0, "#fff0ff");

    if eflare {
        radial_glow(GUN_X - 10.5, GUN_Y, 7.5, "rgba(255, 110, 245, 0.92)", "rgba(255, 40, 200, 0.0)");
        ell(GUN_X - 10.5, GUN_Y, 2.2, 2.2, "#ffffff");
    }
}

fn draw_hex_shield(x: f64, y: f64, r: f64, frac: f64, hit: bool, recharging: bool, time: f64) {
    // Translucent MJOLNIR shield sphere aura
    let aura_c = if hit {
        "rgba(255, 255, 255, 0.55)"
    } else if recharging {
        "rgba(255, 218, 96, 0.42)"
    } else {
        "rgba(64, 232, 255, 0.34)"
    };
    radial_glow(x, y, r + 4.2, aura_c, "rgba(40, 180, 255, 0.0)");

    // Golden-hum expanding recharge wave pulse!
    if recharging {
        let wave = (time * 2.6) % 1.0;
        opacity(0.75 * (1.0 - wave));
        ring_w(x, y, r * (0.65 + 0.65 * wave), "#ffe26a", 1.1);
        opacity(1.0);
    }

    // Shimmering hexagonal energy shield lattice around the Spartan
    let rot_off = time * 0.45;
    let edge_col = if hit { "#ffffff" } else if recharging { "#ffe680" } else { "#5ef0ff" };
    opacity(0.32 + 0.62 * frac);
    for k in 6 {
        let a0 = rot_off + k * 1.0472;
        let a1 = rot_off + (k + 1) * 1.0472;
        let x0 = x + cos(a0) * r;
        let y0 = y + sin(a0) * r;
        let x1 = x + cos(a1) * r;
        let y1 = y + sin(a1) * r;
        line_w(x0, y0, x1, y1, edge_col, if hit { 1.4 } else { 0.95 });
        // Faint internal hexagonal energy tessellation lines
        if k % 2 == 0 {
            let ix = x + cos(a0) * (r * 0.52);
            let iy = y + sin(a0) * (r * 0.52);
            line_w(x0, y0, ix, iy, "rgba(180, 252, 255, 0.38)", 0.45);
        }
    }
    ring_w(x, y, r * 0.86, if recharging { "rgba(255, 236, 140, 0.45)" } else { "rgba(120, 245, 255, 0.32)" }, 0.5);
    opacity(1.0);
}

fn draw_spartan(x: f64, y: f64, alive: bool, hit: bool, shield: f64, regen: bool, recharging: bool, time: f64) {
    let aim = atan2(GUN_Y - y, GUN_X - x) * 0.35;

    // Ground shadow
    ell(x + 0.6, y + 2.2, 5.2, 3.6, "rgba(4, 7, 12, 0.52)");

    // Spartan armored silhouette
    save();
    translate(x, y);
    rotate(aim);

    let armor = if !alive { "#4f5568" } else if hit { "#ffffff" } else { "#4e6d3e" };
    let armor_hi = if !alive { "#687086" } else if hit { "#ffffff" } else { "#769c60" };

    // Wide armored MJOLNIR shoulder pauldrons & dark undersuit
    ell(-0.8, 0.0, 3.6, 5.2, "#1c2420");
    ell(-0.5, -3.5, 2.3, 1.9, armor);
    ell(-0.5, 3.5, 2.3, 1.9, armor);
    ell(-0.3, -3.7, 1.3, 1.0, armor_hi);
    ell(-0.3, 3.3, 1.3, 1.0, armor_hi);

    // UNSC Assault Rifle braced forward
    rect(1.6, 0.2, 7.6, 1.8, "#252c38");
    rect(2.4, 0.5, 4.6, 0.7, "#64728a");

    // Iconic Spartan MJOLNIR helmet & reflective gold visor!
    ell(0.4, 0.0, 3.1, 2.8, armor);
    ell(0.0, -0.5, 2.0, 1.5, armor_hi);
    // Gold reflective visor faceplate facing enemy
    quad(1.6, -1.9, 3.6, -1.2, 3.6, 1.2, 1.6, 1.9, if !alive { "#7a6638" } else { "#f4b830" });
    quad(2.0, -1.2, 3.2, -0.7, 3.0, 0.2, 1.9, -0.1, if !alive { "#998556" } else { "#fff4b0" });

    restore();

    // Shimmering hexagonal MJOLNIR energy shield around the Spartan
    if alive && shield > 0.0 {
        draw_hex_shield(x, y, 7.2, shield / SHIELD, hit, recharging, time);
    } else if alive && regen {
        // Broken-shield crackling electric warning sparks when depleted!
        let sp_a = time * 11.0;
        opacity(0.7);
        line_w(x + cos(sp_a) * 4.5, y + sin(sp_a) * 4.5, x + cos(sp_a + 0.5) * 6.8, y + sin(sp_a + 0.5) * 6.8, "#ff6878", 0.75);
        line_w(x - cos(sp_a) * 4.5, y - sin(sp_a) * 4.5, x - cos(sp_a - 0.4) * 6.5, y - sin(sp_a - 0.4) * 6.5, "#ffd447", 0.75);
        opacity(1.0);
    }
    if !alive {
        label("DOWN", x, y + 6.5, "#ff5d6c", 4.6, 1.0);
    }
}

// Iconic Halo curved glowing cyan MJOLNIR visor shield bar & segmented health pips at top!
fn draw_mjolnir_hud(regen: bool, shield: f64, health: f64, waiting: bool, wait_frac: f64, full: bool, alive: bool, time: f64) {
    // Translucent curved MJOLNIR visor HUD housing in top-right
    quad(93.0, 2.0, 156.5, 2.0, 154.0, 22.5, 96.5, 22.5, "rgba(8, 18, 30, 0.74)");
    line_w(93.0, 2.0, 156.5, 2.0, "rgba(84, 228, 255, 0.55)", 0.7);
    line_w(96.5, 22.5, 154.0, 22.5, "rgba(84, 228, 255, 0.35)", 0.55);

    if regen {
        let s_frac = clamp(shield / SHIELD, 0.0, 1.0);
        let recharging = !waiting && !full && alive;
        let low_pulse = s_frac <= 0.01 && sin(time * 14.0) > 0.0;

        // Curved Halo shield bar channel (subtle arched outer border)
        let bx = 99.0;
        let bw = 53.0;
        quad(bx, 4.4, bx + bw, 4.4, bx + bw - 2.2, 10.0, bx + 2.2, 10.0, "#0b1a28");
        line_w(bx, 4.4, bx + bw, 4.4, if low_pulse { "#ff5068" } else { "#4ce8ff" }, 0.75);
        line_w(bx + 2.2, 10.0, bx + bw - 2.2, 10.0, if low_pulse { "#ff5068" } else { "#2c98b8" }, 0.65);

        // Glowing cyan (or golden-white recharging) angled shield fill!
        if s_frac > 0.005 {
            let fw = (bw - 3.6) * s_frac;
            let fill_c = if recharging { "#ffe87a" } else { "#3ce6ff" };
            let hi_c = if recharging { "#ffffff" } else { "#c8fbff" };
            if recharging {
                radial_glow(bx + 2.0 + fw, 7.2, 8.0, "rgba(255, 224, 102, 0.55)", "rgba(255, 210, 60, 0.0)");
            } else {
                radial_glow(bx + bw * 0.5, 7.2, 18.0, "rgba(54, 224, 255, 0.22)", "rgba(54, 224, 255, 0.0)");
            }
            quad(bx + 1.2, 5.2, bx + 1.2 + fw, 5.2, bx + 2.4 + fw - 1.2, 9.2, bx + 2.4, 9.2, fill_c);
            rect(bx + 2.0, 5.5, max(0.0, fw - 1.4), 1.2, hi_c);
        }

        // Classic Halo CE segmented health pips directly below shield bar
        let segs = 8;
        let hp_frac = clamp(health / VITAL, 0.0, 1.0);
        for s in segs {
            let sx = 102.0 + s * 6.0;
            let thresh = (s as f64 + 0.5) / (segs as f64);
            let lit = hp_frac >= thresh - 0.05 && health > 0.0;
            let pcol = if !lit { "#1a2230" } else if hp_frac <= 0.35 { "#ff4d5c" } else { "#48dfcc" };
            round_rect(sx, 12.2, 4.8, 3.6, 0.6, pcol);
        }

        // Labels & recharge status readout
        label("SHIELD", 91.0, 4.6, "#66f0ff", 3.8, 2.0);
        label("HEALTH", 91.0, 12.0, "#ff7888", 3.8, 2.0);
        if !full && alive {
            if waiting {
                // Subtle delay-countdown progress bar & WAITING readout
                round_rect(102.0, 17.6, 20.0, 1.8, 0.7, "#162230");
                round_rect(102.0, 17.6, 20.0 * clamp(wait_frac, 0.0, 1.0), 1.8, 0.7, "#ff8866");
                label("WAITING", 152.0, 17.0, "#9ab4cc", 3.7, 2.0);
            } else {
                label("RECHARGING", 152.0, 17.0, "#ffe46a", 3.7, 2.0);
            }
        }
    } else {
        // Plain single health bar (regen off)
        let hp_frac = clamp(health / PLAIN, 0.0, 1.0);
        let segs = 10;
        for s in segs {
            let sx = 100.0 + s * 5.2;
            let lit = hp_frac >= (s as f64 + 0.4) / (segs as f64) && health > 0.0;
            round_rect(sx, 7.0, 4.2, 6.2, 0.7, if lit { "#ff5264" } else { "#1c2230" });
        }
        label("HEALTH", 91.0, 7.8, "#ff6878", 4.0, 2.0);
        label("NO SHIELD", 152.0, 16.2, "#8a94ad", 3.6, 2.0);
    }
}

export "regenerating-shield" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let regen = toggle("regen");
    let delay = number_control("delay", 3);
    let rate = number_control("rate", 40);
    let steps, reset = advance(time, dt, LOOP);
    if reset || regen != w.regen { start(regen); }
    for i in steps {
        if playing() && w.t >= LOOP { start(regen); }
        step(tick(pilot()), delay, rate);
    }

    // 1. Sleek Sci-Fi Forerunner Metallic Corridor & Cover Pillar
    draw_forerunner_corridor(time);

    // 2. Covenant Plasma Gunner
    draw_covenant_gunner(w.eflash, w.t);

    // 3. Plasma impact sparks on Forerunner pillar
    for i in 8 {
        let age = w.t - w.sparks[i].born;
        if age >= 0 && age < 0.22 {
            let a = 1.0 - age / 0.22;
            let sx = w.sparks[i].x;
            let sy = w.sparks[i].y;
            opacity(a);
            radial_glow(sx, sy, 3.0 + age * 26.0, "rgba(255, 130, 245, 0.85)", "rgba(80, 220, 255, 0.0)");
            for k in 5 {
                let ang = k * 1.25 + i * 0.7;
                let r1 = 1.0 + age * 20.0;
                line_w(sx, sy, sx + cos(ang) * r1, sy + sin(ang) * r1, "#ffe680", 0.8);
            }
            opacity(1.0);
        }
    }

    // 4. Glowing Magenta Covenant Plasma Bolts & UNSC Tracer Rounds
    for i in 24 {
        let b = w.bolts[i];
        if b.live {
            let len = max(hypot(b.vx, b.vy), 0.001);
            let tx = b.x - b.vx / len * 7.5;
            let ty = b.y - b.vy / len * 7.5;
            if b.mine {
                line_w(b.x, b.y, tx, ty, "#ffd85c", 1.15);
                ell(b.x, b.y, 1.3, 1.3, "#ffffff");
            } else {
                radial_glow(b.x, b.y, 4.6, "rgba(255, 64, 220, 0.72)", "rgba(180, 30, 255, 0.0)");
                line_w(b.x, b.y, tx, ty, "#ff4ad8", 1.8);
                line_w(b.x, b.y, tx, ty, "#ffd4ff", 0.75);
                ell(b.x, b.y, 1.5, 1.5, "#ffffff");
            }
        }
    }

    // 5. Armored Spartan Silhouette & Shimmering Hexagonal MJOLNIR Energy Shield
    let alive = w.down < 0;
    let hit = w.t - w.flash < 0.13;
    let waiting = w.t - w.last_hit < delay;
    let wait_frac = clamp((w.t - w.last_hit) / max(delay, 0.001), 0.0, 1.0);
    let full = w.shield >= SHIELD - 0.01;
    let recharging = w.regen && alive && !waiting && !full;

    draw_spartan(w.x, w.y, alive, hit, w.shield, w.regen, recharging, time);

    // 6. Iconic Curved Glowing Cyan Halo MJOLNIR Visor HUD Bar at Top
    draw_mjolnir_hud(w.regen, w.shield, w.health, waiting, wait_frac, full, alive, time);

    // 7. Stacked Shield & Health Over Time Telemetry Strip (y = 71..100)
    rect(0, 70, 160, 30, "#0b111c");
    line_w(0, 70.5, 160, 70.5, "#3388a8", 0.8);
    line_w(6, 78.0, 154, 78.0, "rgba(80, 140, 180, 0.16)", 0.45);
    line_w(6, 87.0, 154, 87.0, "rgba(80, 140, 180, 0.16)", 0.45);
    for i in 148 {
        if i <= w.upto {
            let hh = w.health_log[i] * 0.24;
            let ss = w.shield_log[i] * 0.24;
            if hh > 0.01 {
                rect(6 + i, 96 - hh, 1.05, hh, "#df485c");
            }
            if ss > 0.01 {
                rect(6 + i, 96 - hh - ss, 1.05, ss, "#36d8e8");
                rect(6 + i, 96 - hh - ss, 1.05, 0.75, "#b6fcff");
            }
        }
    }
    // Crisp playhead scan line
    line_w(6 + w.upto, 72.0, 6 + w.upto, 96.5, "rgba(255, 255, 255, 0.55)", 0.6);
    line_w(6, 96.5, 154, 96.5, "#3e5876", 0.75);
    signal_jump(clock.prev.jump);
}
