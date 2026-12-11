namespace damage_numbers_lesson;
import stage;
import kit;
import std;
import math;

// Every hit throws a number out of the point it landed on. The number's size and colour say how
// big the hit was, and a little spread keeps a fast stream of them readable.

let LOOP = 12.0;
let EX = 112.0;      // the target's centre
let EY = 58.0;
let ERX = 15.0;
let ERY = 20.0;
let GUN_X = 30.0;
let LIFE = 1.0;      // seconds a number stays on screen

// kind 0 normal, 1 critical, 2 massive critical
struct Pop { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, age: f64 = 0, val: f64 = 0, kind: i64 = 0, on: bool = false }

struct World {
    aim: f64 = 0,
    cd: f64 = 0,
    flash: f64 = 0,
    shot_t: f64 = 9,
    hit_x: f64 = 0, hit_y: f64 = 0,
    hp: f64 = 600,
    total: f64 = 0,
    count: i64 = 0,
    seed: i64 = 5,
    pops: Pop[64] = [Pop {}; 64],
    head: i64 = 0,
    last: i64 = -1,          // the slot of the newest number
}
var w = World {};
var shown = true;
var spread = true;
var rate = 8.0;

fn rnd() -> f64 {
    w.seed = (w.seed * 1103515245 + 12345) % 2147483648;
    return ((w.seed / 65536) % 32768) / 32768.0;
}

// The autopilot holds fire and sweeps the aim up and down the target.
fn replay(world: World) -> Input {
    return Input { y: sin(sim_time() * 1.7), action: true };
}

// How big the number is drawn. It grows with the square root of the damage, so a hit ten times
// stronger is only about three times bigger and the largest still fits on screen.
fn pop_size(val: f64) -> f64 {
    return 2.8 + sqrt(val) * 1.0;
}

fn spawn(val: f64, kind: i64) {
    // With spread off every number starts on the same spot and rises straight up.
    var x = w.hit_x;
    var y = w.hit_y;
    var vx = 0.0;
    var vy = -40.0;
    if spread {
        // Merge a quick run of small hits into the newest number instead of piling up more.
        let n = w.pops[if w.last >= 0 { w.last } else { 0 }];
        if kind == 0 && w.last >= 0 && n.on && n.kind == 0 && n.age < 0.06 {
            w.pops[w.last].val = n.val + val;
            return;
        }
        // Jitter the start, then send each number off on its own arc. Left and right alternate.
        x += (rnd() - 0.5) * 10;
        y += (rnd() - 0.5) * 8;
        let side = if w.count % 2 == 0 { 1.0 } else { -1.0 };
        vx = side * (10 + rnd() * 26);
        vy = -(48 + rnd() * 24);
    }
    w.pops[w.head] = Pop { x, y, vx, vy, 0, val, kind, true };
    w.last = w.head;
    w.head = (w.head + 1) % 64;
}

fn fire() {
    w.cd += 1.0 / rate;
    w.flash = 0.05;
    w.shot_t = 0;
    w.count += 1;
    // Where the shot lands on the target's left edge.
    let ay = clamp(w.aim, -0.9, 0.9);
    w.hit_y = EY + ay * ERY;
    w.hit_x = EX - ERX * sqrt(1 - ay * ay);
    let roll = rnd();
    var val = 9 + floor(rnd() * 7);
    var kind = 0;
    if roll < 0.06 {
        val = 75 + floor(rnd() * 20);
        kind = 2;
    } else if roll < 0.22 {
        val = 26 + floor(rnd() * 12);
        kind = 1;
    }
    w.total += val;
    w.hp -= val;
    if w.hp <= 0 { w.hp = 600; }
    spawn(val, kind);
}

fn step(ctrl: Pad) {
    w.aim += (ctrl.y - w.aim) * 0.2;
    w.cd = max(0.0, w.cd - STEP);
    w.flash = max(0.0, w.flash - STEP);
    w.shot_t += STEP;
    if ctrl.action && w.cd <= 0 { fire(); }
    for i in 64 {
        if w.pops[i].on {
            w.pops[i].age += STEP;
            w.pops[i].vy += 55 * STEP;
            w.pops[i].x += w.pops[i].vx * STEP;
            w.pops[i].y += w.pops[i].vy * STEP;
            if w.pops[i].age > LIFE { w.pops[i].on = false; }
        }
    }
}

// ---- drawing ----

fn pop_color(kind: i64) -> const u8[:] {
    if kind == 2 { return "#ff4d24"; }
    if kind == 1 { return "#ffe23b"; }
    return "#ffffff";
}

fn draw_outlined_number(val: f64, x: f64, y: f64, col: const u8[:], size: f64) {
    let o = max(0.65, size * 0.075);
    label_number(val, 0, x - o, y, "#120d0e", size, 1.0);
    label_number(val, 0, x + o, y, "#120d0e", size, 1.0);
    label_number(val, 0, x, y - o, "#120d0e", size, 1.0);
    label_number(val, 0, x, y + o, "#120d0e", size, 1.0);
    label_number(val, 0, x + o * 1.1, y + o * 1.1, "#120d0e", size, 1.0);
    label_number(val, 0, x, y, col, size, 1.0);
}

fn draw_outlined_text(text: const u8[:], x: f64, y: f64, col: const u8[:], size: f64) {
    let o = max(0.55, size * 0.09);
    label(text, x - o, y, "#120d0e", size, 1.0);
    label(text, x + o, y, "#120d0e", size, 1.0);
    label(text, x, y - o, "#120d0e", size, 1.0);
    label(text, x, y + o, "#120d0e", size, 1.0);
    label(text, x, y, col, size, 1.0);
}

fn draw_pop(p: Pop) {
    let u = p.age / LIFE;
    // A quick pop in size at the start, and a fade over the last third.
    let pop = 1.0 + 0.6 * max(0.0, 1.0 - p.age / 0.12);
    let size = pop_size(p.val) * pop;
    let fade = clamp((1.0 - u) * 3.0, 0.0, 1.0);

    // Comic burst flash behind massive crits right when they pop!
    if p.kind == 2 && p.age < 0.18 {
        let bu = 1.0 - p.age / 0.18;
        opacity(bu * 0.85);
        for k in 6 {
            let a = k * 1.0472 + 0.2;
            let r1 = (7.5 + 5.0 * (1.0 - bu)) * bu + 4.0;
            tri(p.x + cos(a - 0.25) * 2.5, p.y + size * 0.4 + sin(a - 0.25) * 2.5,
                p.x + cos(a + 0.25) * 2.5, p.y + size * 0.4 + sin(a + 0.25) * 2.5,
                p.x + cos(a) * r1, p.y + size * 0.4 + sin(a) * r1, "#ffae24");
        }
        opacity(1.0);
    }

    opacity(fade);
    if p.kind == 2 {
        draw_outlined_text("CRIT!", p.x, p.y - size * 0.46, "#ffea47", max(4.2, size * 0.42));
    } else if p.kind == 1 && p.age < 0.42 && spread {
        draw_outlined_text("CRIT!", p.x, p.y - size * 0.48, "#ffd43b", max(3.4, size * 0.40));
    }
    draw_outlined_number(p.val, p.x, p.y, pop_color(p.kind), size);
    opacity(1.0);
}

fn draw_bandit(hit: bool) {
    // Ground contact shadow on the dusty Pandora canyon floor.
    opacity(0.45);
    ell(EX, 82.0, 19.0, 3.8, "#29140c");
    opacity(1.0);

    let ink = "#161010";
    let body = if hit { "#fff2cc" } else { "#c98b63" };
    let pants = if hit { "#ffe0b3" } else { "#c44d24" };
    let armor = if hit { "#ffffff" } else { "#6b5f58" };
    let mask = if hit { "#ffffff" } else { "#efe8d8" };

    // Cel-shaded ragged Pandora Psycho trousers & boots.
    quad(EX - 10.5, 67.0, EX - 1.5, 67.0, EX - 4.0, 81.0, EX - 12.0, 81.0, ink);
    quad(EX - 9.2, 68.0, EX - 2.6, 68.0, EX - 4.8, 79.8, EX - 10.7, 79.8, pants);
    quad(EX + 1.5, 67.0, EX + 10.5, 67.0, EX + 12.0, 81.0, EX + 4.0, 81.0, ink);
    quad(EX + 2.6, 68.0, EX + 9.2, 68.0, EX + 10.7, 79.8, EX + 4.8, 79.8, pants);

    // Muscular cel-shaded Psycho torso with dark comic ink contour.
    ell(EX, EY - 1.5, ERX + 0.8, ERY - 3.5, ink);
    ell(EX, EY - 1.5, ERX - 0.8, ERY - 5.0, body);
    // Warm canyon rim highlight & comic cross-hatch shadow.
    ell(EX + 3.5, EY - 4.5, 7.5, 9.5, if hit { "#ffffff" } else { "#dea37a" });
    // Diagonal ammo bandolier strap across chest.
    line_w(EX - 11.5, EY - 11.0, EX + 10.0, EY + 7.5, ink, 4.2);
    line_w(EX - 11.5, EY - 11.0, EX + 10.0, EY + 7.5, "#4a382c", 2.5);
    for b in 4 {
        let u = (b as f64 + 0.5) / 4.0;
        let bx = mix_value(EX - 9.0, EX + 8.0, u);
        let by = mix_value(EY - 8.8, EY + 5.5, u);
        ell(bx, by, 1.1, 1.1, "#e6b84c");
    }

    // Spiked rusted scrap-metal shoulder pauldron!
    ell(EX + 11.5, EY - 8.5, 6.2, 5.2, ink);
    ell(EX + 11.5, EY - 8.5, 4.9, 4.0, armor);
    tri(EX + 11.5, EY - 13.0, EX + 14.5, EY - 12.0, EX + 15.8, EY - 17.8, ink);
    tri(EX + 12.2, EY - 12.8, EX + 14.0, EY - 12.1, EX + 15.2, EY - 16.5, "#a6988d");
    tri(EX + 15.0, EY - 10.5, EX + 16.2, EY - 7.5, EX + 20.2, EY - 10.5, ink);
    tri(EX + 15.3, EY - 9.8, EX + 16.0, EY - 8.2, EX + 18.8, EY - 10.2, "#a6988d");

    // Iconic white Borderlands Psycho skull/gas mask with glowing electric-cyan lenses!
    ell(EX - 1.5, EY - 15.5, 8.8, 8.6, ink);
    ell(EX - 1.5, EY - 15.5, 7.5, 7.3, mask);
    // Respirator cheeks & dark grill.
    ell(EX - 5.2, EY - 11.8, 3.0, 2.5, ink);
    ell(EX - 5.2, EY - 11.8, 2.0, 1.6, "#574e4a");
    ell(EX + 1.8, EY - 11.8, 3.0, 2.5, ink);
    ell(EX + 1.8, EY - 11.8, 2.0, 1.6, "#574e4a");
    // Glowing cyan Psycho goggles!
    ell(EX - 5.2, EY - 16.2, 2.7, 2.1, ink);
    ell(EX - 5.2, EY - 16.2, 1.8, 1.3, "#36f2ff");
    ell(EX + 0.6, EY - 16.2, 2.7, 2.1, ink);
    ell(EX + 0.6, EY - 16.2, 1.8, 1.3, "#36f2ff");
    // Comic forehead Vault-bandit warpaint mark.
    line_w(EX - 4.0, EY - 20.8, EX + 1.0, EY - 19.6, "#b82e24", 1.1);

    // Comic impact starburst right at (w.hit_x, w.hit_y)!
    if hit {
        additive(true);
        opacity(0.95);
        radial_glow(w.hit_x, w.hit_y, 9.5, "#fff49e", "#ff4d1a00");
        additive(false);
        opacity(1.0);
        for k in 7 {
            let a = k * 0.897 + w.count * 0.5;
            let r = if k % 2 == 0 { 7.5 } else { 4.8 };
            tri(w.hit_x + cos(a - 0.26) * 1.6, w.hit_y + sin(a - 0.26) * 1.6,
                w.hit_x + cos(a + 0.26) * 1.6, w.hit_y + sin(a + 0.26) * 1.6,
                w.hit_x + cos(a) * r, w.hit_y + sin(a) * r, if k % 2 == 0 { "#ffe642" } else { "#ff6524" });
        }
        ell(w.hit_x, w.hit_y, 2.2, 2.2, "#ffffff");
    }

    // Cel-shaded Borderlands enemy health bar & nameplate.
    opacity(0.88);
    quad(EX - 17.0, EY - 39.0, EX + 19.0, EY - 39.0, EX + 17.2, EY - 33.0, EX - 18.8, EY - 33.0, "#141012");
    opacity(1.0);
    rect(EX - 15.2, EY - 37.5, 31.0, 3.2, "#36181c");
    grad_rect(EX - 15.2, EY - 37.5, 31.0 * clamp(w.hp / 600.0, 0.0, 1.0), 3.2, "#ff3b47", "#b51823");
    box(EX - 15.2, EY - 37.5, 31.0, 3.2, "#f0a832");
    draw_outlined_text("PSYCHO", EX, EY - 44.0, "#ffd86b", 3.8);
}

fn draw_vault_hunter() {
    let gx = GUN_X;
    let gy = 65.0;
    let ink = "#140f10";

    // Ground contact shadow.
    opacity(0.48);
    ell(gx, 81.2, 11.5, 2.6, "#29140c");
    opacity(1.0);

    // Cel-shaded Vault Hunter legs & combat boots.
    round_rect(gx - 6.5, 69.0, 5.2, 12.2, 1.4, ink);
    round_rect(gx - 5.6, 69.6, 3.4, 10.6, 1.0, "#2f3847");
    round_rect(gx + 1.0, 69.0, 5.2, 12.2, 1.4, ink);
    round_rect(gx + 1.9, 69.6, 3.4, 10.6, 1.0, "#252c38");

    // Cobalt-teal Vault Hunter coat, golden buckle & scarf.
    quad(gx - 8.2, 54.0, gx + 7.2, 54.0, gx + 6.4, 71.0, gx - 7.4, 71.0, ink);
    quad(gx - 6.8, 55.2, gx + 5.8, 55.2, gx + 5.2, 69.8, gx - 6.2, 69.8, "#266e9e");
    quad(gx - 5.2, 55.5, gx + 1.5, 55.5, gx + 0.8, 68.5, gx - 4.8, 68.5, "#3d94cc");
    // Flowing red-orange desert scarf.
    tri(gx - 5.5, 55.5, gx - 15.5, 61.0 + sin(sim_time() * 7.0) * 1.2, gx - 6.5, 62.0, ink);
    tri(gx - 6.0, 56.5, gx - 13.8, 60.5 + sin(sim_time() * 7.0) * 1.2, gx - 6.8, 60.8, "#e6532e");
    // Vault gold belt buckle.
    rect(gx - 5.8, 65.5, 11.2, 2.6, "#3b2c24");
    round_rect(gx - 2.0, 65.0, 4.2, 3.6, 0.8, "#f7c431");

    // Cel-shaded head with tactical visor & hair crest.
    ell(gx, 49.0, 5.6, 5.6, ink);
    ell(gx, 49.0, 4.4, 4.4, "#f0c29e");
    // Tactical hair / hood & glowing amber visor.
    arc_fill(gx, 48.2, 4.8, PI * 0.95, PI * 2.08, "#29303d");
    rect(gx + 0.6, 47.4, 4.2, 2.0, "#ff5c2b");
    rect(gx + 1.4, 47.8, 2.6, 1.0, "#ffe46b");

    // Pivoting Borderlands SMG/Rifle aimed directly along w.aim!
    let target_y = EY + clamp(w.aim, -0.9, 0.9) * ERY;
    let aim_ang = atan2(target_y - (gy - 3.0), (EX - ERX) - (gx + 4.0));
    let recoil = if w.shot_t < 0.05 { (1.0 - w.shot_t / 0.05) * 2.2 } else { 0.0 };

    save();
    translate(gx + 3.5 - cos(aim_ang) * recoil, gy - 3.5 - sin(aim_ang) * recoil);
    rotate(aim_ang);
    // Bold inked Hyperion-yellow rifle chassis!
    round_rect(-2.0, -3.2, 22.0, 6.2, 1.2, ink);
    round_rect(-1.0, -2.2, 20.0, 4.2, 0.8, "#3e4652");
    rect(2.5, -1.9, 12.0, 2.1, "#f7b928");
    rect(14.5, -1.4, 6.8, 2.4, "#7a8596");
    rect(6.0, 2.2, 3.6, 4.2, ink);
    rect(6.7, 2.4, 2.2, 3.4, "#c98e1e");
    // Muzzle flash star on shot.
    if w.shot_t < 0.045 {
        additive(true);
        opacity(0.92);
        radial_glow(22.5, -0.2, 8.0, "#ffe875", "#ff590000");
        tri(20.5, -3.4, 30.0, -0.2, 20.5, 3.0, "#ffad24");
        tri(20.5, -1.8, 26.5, -0.2, 20.5, 1.4, "#ffffff");
        additive(false);
        opacity(1.0);
    }
    restore();

    // Kinetic tracer burst flying from muzzle straight to hit point!
    if w.shot_t < 0.045 {
        let mx = gx + 3.5 + cos(aim_ang) * 21.0;
        let my = gy - 3.5 + sin(aim_ang) * 21.0;
        additive(true);
        opacity(0.85);
        line_w(mx, my, w.hit_x, w.hit_y, "#ff9924", 2.4);
        opacity(1.0);
        line_w(mx, my, w.hit_x, w.hit_y, "#fff7c2", 0.95);
        additive(false);
    }
}

export "damage-numbers" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    shown = toggle("numbers");
    spread = toggle("spread");
    rate = number_control("rate", 8);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)));
    }

    // Cel-shaded Pandora desert canyon backdrop.
    grad_rect(0.0, 0.0, 160.0, 100.0, "#1c80a6", "#f09943");
    draw_image("bg/pandora-desert.webp", 0.0, 0.0, 160.0, 100.0);

    // Subtle warm foreground canyon rim vignette for dramatic character contrast.
    opacity(0.18);
    grad_rect(0.0, 74.0, 160.0, 26.0, "#3b1b0c00", "#1f0d06");
    opacity(1.0);

    let hit = w.shot_t < 0.045;
    draw_bandit(hit);
    draw_vault_hunter();

    if shown {
        for i in 64 {
            if w.pops[i].on { draw_pop(w.pops[i]); }
        }
    }

    // Bold comic-inked Borderlands total damage HUD badge.
    opacity(0.88);
    round_rect(112.0, 2.5, 45.0, 13.5, 2.2, "#141012");
    opacity(1.0);
    rect(112.0, 2.5, 2.8, 13.5, "#f7be2e");
    box(112.0, 2.5, 45.0, 13.5, "#f7be2e");
    label("DAMAGE", 154.0, 3.8, "#f7c954", 3.6, 2.0);
    label_number(w.total, 0, 154.0, 8.2, WHITE, 6.0, 2.0);

    signal_jump(clock.prev.jump);
}
