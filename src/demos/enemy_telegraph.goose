namespace enemy_telegraph_lesson;
import stage;
import kit;
import std;
import math;

let LOOP = 24.0;
let ACTIVE = 0.12;    // the moment the blow can land
let RECOVERY = 0.6;   // afterwards the opponent is open
let GAP = 0.7;        // quiet between attacks
let REACT = 0.2;      // how long the autopilot takes to notice a tell

// Three attacks, each with its own tell, and each beaten by a different move.
let LEFT = 0;   // left hook: beaten by stepping right
let RIGHT = 1;  // right hook: beaten by stepping left
let SLAM = 2;   // overhead slam: beaten by jumping
let ORDER = [0, 1, 2, 1, 0, 0, 2, 1, 2, 0, 1, 2];

let IDLE = 0;
let WINDUP = 1;
let STRIKE = 2;
let OPEN = 3;

struct World {
    windup: f64 = -1, tell: bool = true,
    phase: i64 = 0, t: f64 = 0, n: i64 = 0, kind: i64 = 0, judged: bool = false,
    lane: f64 = 0, want: f64 = 0, air: f64 = 0,
    hits: i64 = 0, dodges: i64 = 0, counters: i64 = 0, hurt: f64 = -9, struck: f64 = -9,
    countered: bool = false, flinch: f64 = -9,
}
var w = World {};

fn phase_length() -> f64 {
    if w.phase == IDLE { return GAP; }
    if w.phase == WINDUP { return w.windup; }
    if w.phase == STRIKE { return ACTIVE; }
    return RECOVERY;
}

// What the autopilot presses. With the tell it reads the attack; without, it can only guess.
fn replay(world: World) -> Input {
    var out = Input {};
    if (world.phase == WINDUP && world.t >= REACT) || (world.phase == STRIKE && world.windup > REACT) {
        let read = if world.tell { world.kind } else { (world.n * 7 + 1) % 3 };
        if read == LEFT { out.x = 1; }
        if read == RIGHT { out.x = -1; }
        if read == SLAM { out.jump = true; }
    }
    // The opponent is open: one counter punch.
    if world.phase == OPEN && world.t > 0.15 && world.t < 0.2 { out.action = true; }
    return out;
}

fn step(ctrl: Pad) {
    // The player: slide to a lane, jump, or punch.
    w.want = ctrl.x;
    w.lane = approach(w.lane, w.want, 10 * STEP);
    if ctrl.jump_pressed && w.air <= 0 { w.air = 0.55; }
    if w.air > 0 { w.air -= STEP; }
    if ctrl.action_pressed && w.phase == OPEN && !w.countered {
        w.countered = true;
        w.counters += 1;
        w.flinch = sim_time();
    }

    // The opponent: wait, wind up, strike, recover. Every phase has a fixed length.
    w.t += STEP;
    if w.phase == STRIKE && !w.judged && w.t >= ACTIVE / 2 {
        w.judged = true;
        let high = w.air > 0.12 && w.air < 0.45;
        var hit = false;
        if w.kind == LEFT { hit = w.lane < 0.4; }
        if w.kind == RIGHT { hit = w.lane > -0.4; }
        if w.kind == SLAM { hit = !high; }
        w.struck = sim_time();
        if hit { w.hits += 1; w.hurt = sim_time(); } else { w.dodges += 1; }
    }
    if w.t >= phase_length() {
        w.t = 0;
        w.phase = (w.phase + 1) % 4;
        if w.phase == WINDUP {
            w.kind = ORDER[w.n % 12];
            w.judged = false;
            w.countered = false;
        }
        if w.phase == IDLE { w.n += 1; }
    }
}

// Where each glove is: 0 to 1 along its wind-up, strike and return, for one attack.
struct Fists { lx: f64, ly: f64, rx: f64, ry: f64, lglow: f64, rglow: f64, lscale: f64, rscale: f64 }

fn pose() -> Fists {
    var f = Fists { 57.0, 44.0, 103.0, 44.0, 0.0, 0.0, 1.0, 1.0 };
    let p = if w.phase == WINDUP { clamp(w.t / w.windup, 0.0, 1.0) } else { 0.0 };
    let e = ease_in_out(p);
    let strike = if w.phase == STRIKE { clamp(w.t / ACTIVE, 0.0, 1.0) } else if w.phase == OPEN { 1.0 } else { 0.0 };
    let back = if w.phase == OPEN { ease_in_out(clamp(w.t / RECOVERY, 0.0, 1.0)) } else { 0.0 };
    let draw = if w.phase == WINDUP { e } else if w.phase == STRIKE { 1.0 - strike } else { 0.0 };
    let out = if w.phase == STRIKE { strike } else if w.phase == OPEN { 1.0 - back } else { 0.0 };
    let shown = if w.tell { draw } else { 0.0 };
    if w.phase != IDLE {
        if w.kind == LEFT {
            f.lx = mix_value(mix_value(57.0, 18.0, shown), 66.0, out);
            f.ly = mix_value(mix_value(44.0, 29.0, shown), 74.0, out);
            f.lglow = shown;
            f.lscale = 1.0 + 0.65 * out;
        } else if w.kind == RIGHT {
            f.rx = mix_value(mix_value(103.0, 142.0, shown), 94.0, out);
            f.ry = mix_value(mix_value(44.0, 29.0, shown), 74.0, out);
            f.rglow = shown;
            f.rscale = 1.0 + 0.65 * out;
        } else {
            f.lx = mix_value(mix_value(57.0, 56.0, shown), 58.0, out);
            f.rx = mix_value(mix_value(103.0, 104.0, shown), 102.0, out);
            f.ly = mix_value(mix_value(44.0, 10.0, shown), 73.0, out);
            f.ry = f.ly;
            f.lglow = shown;
            f.rglow = shown;
            f.lscale = 1.0 + 0.55 * out;
            f.rscale = 1.0 + 0.55 * out;
        }
    }
    return f;
}

// ---- Punch-Out!! Boxing Ring Arena ----

fn draw_boxing_arena(t: f64) {
    // Deep stadium roof & spotlight arena sky.
    grad_rect(0.0, 0.0, 160.0, 56.0, "#0b1026", "#1f2c59");

    // Bright overhead arena lighting trusses & volumetric spotlights.
    rect(24.0, 0.0, 112.0, 3.2, "#1c233a");
    additive(true);
    opacity(0.22);
    tri(38.0, 2.0, 12.0, 58.0, 74.0, 58.0, "#fff5c4");
    tri(80.0, 2.0, 44.0, 58.0, 116.0, 58.0, "#e0eeff");
    tri(122.0, 2.0, 86.0, 58.0, 148.0, 58.0, "#fff5c4");
    opacity(0.65);
    radial_glow(38.0, 2.5, 11.0, "#fff8d6", "#00000000");
    radial_glow(80.0, 2.5, 13.0, "#ffffff", "#00000000");
    radial_glow(122.0, 2.5, 11.0, "#fff8d6", "#00000000");
    additive(false);
    opacity(1.0);

    // Silhouetted arena spectator stands & camera flashbulbs.
    grad_rect(0.0, 26.0, 160.0, 30.0, "#141a38", "#0c1024");
    for row in 3 {
        let ry = 31.0 + row * 7.5;
        let col = if row == 0 { "#1d254a" } else if row == 1 { "#171d3d" } else { "#111630" };
        for s in 22 {
            let sx = s * 7.6 + (row % 2) * 3.8;
            let bounce = sin(t * 5.0 + s * 1.7 + row) * 0.6;
            ell(sx, ry + bounce, 2.5, 2.5, col);
            rect(sx - 3.0, ry + 1.8 + bounce, 6.0, 5.0, col);
        }
    }
    // Occasional camera flashbulbs in the stands.
    additive(true);
    for k in 3 {
        let ph = (t * 1.7 + k * 0.37) % 1.0;
        if ph < 0.08 {
            let fx = 14.0 + ((k * 53 + floor(t * 1.7 + k) as i64 * 31) % 132) as f64;
            let fy = 28.0 + ((k * 17) % 14) as f64;
            opacity(1.0 - ph / 0.08);
            radial_glow(fx, fy, 6.0, "#ffffff", "#00000000");
        }
    }
    additive(false);
    opacity(1.0);

    // Corner ring posts (red left, blue right) & taut red/white/blue boxing ropes.
    rect(4.0, 24.0, 6.0, 34.0, "#c72a3b");
    rect(5.2, 24.0, 2.0, 34.0, "#f25a6a");
    rect(150.0, 24.0, 6.0, 34.0, "#245bc2");
    rect(151.2, 24.0, 2.0, 34.0, "#5c92f5");
    ell(7.0, 24.0, 3.4, 1.8, "#f0f4ff");
    ell(153.0, 24.0, 3.4, 1.8, "#f0f4ff");

    // Three classic ring ropes stretching behind the heavyweight boxer.
    line_w(10.0, 32.0, 150.0, 32.0, "#e63946", 1.7);
    line_w(10.0, 31.6, 150.0, 31.6, "#ff99a2", 0.5);
    line_w(10.0, 41.0, 150.0, 41.0, "#edf2ff", 1.7);
    line_w(10.0, 50.0, 150.0, 50.0, "#2e75eb", 1.7);
    line_w(10.0, 49.6, 150.0, 49.6, "#87b8ff", 0.5);

    // Canvas boxing ring mat with perspective lane guides.
    grad_rect(0.0, 55.0, 160.0, 31.0, "#5e7fb8", "#32497a");
    line_w(0.0, 55.2, 160.0, 55.2, "#dce8ff", 1.4);
    // Perspective ring aprons & subtle lane markings for left / center / right dodge.
    opacity(0.28);
    line_w(35.0, 56.0, 16.0, 86.0, "#cfe0ff", 1.0, 2.5, 2.0);
    line_w(65.0, 56.0, 56.0, 86.0, "#cfe0ff", 1.0, 2.5, 2.0);
    line_w(95.0, 56.0, 104.0, 86.0, "#cfe0ff", 1.0, 2.5, 2.0);
    line_w(125.0, 56.0, 144.0, 86.0, "#cfe0ff", 1.0, 2.5, 2.0);
    opacity(1.0);
    // Bright overhead canvas spotlight pool.
    additive(true);
    opacity(0.2);
    ell(80.0, 68.0, 58.0, 13.0, "#d8ebff");
    additive(false);
    opacity(1.0);
}

fn draw_boxing_arm(sx: f64, sy: f64, fx: f64, fy: f64, glow_amt: f64) {
    // Muscular forearm bridging shoulder to punching glove.
    line_w(sx, sy, fx, fy, "#1a1218", 7.8);
    line_w(sx, sy, fx, fy, if glow_amt > 0.3 { "#f5c26b" } else { "#e8a47c" }, 5.6);
    line_w(sx, sy - 0.8, fx, fy - 0.8, "#ffd4b0", 1.8);
}

fn draw_glove(x: f64, y: f64, sc: f64, lit: f64, tell_col: const u8[:], is_strike: bool) {
    // Unmistakably bright golden-yellow Punch-Out!! telegraph flash during wind-up!
    if lit > 0.02 {
        let pulse = 0.65 + 0.35 * sin(sim_time() * 42.0);
        additive(true);
        opacity(0.88 * lit * pulse);
        radial_glow(x, y, 17.5 * sc, "#ffe43b", "#00000000");
        opacity(0.55 * lit);
        radial_glow(x, y, 11.0 * sc, tell_col, "#00000000");
        // Crisp flashing golden anime telegraph star glint!
        let r = (7.5 + 4.5 * pulse) * lit;
        line_w(x - r, y, x + r, y, "#fff9c4", 1.5);
        line_w(x, y - r, x, y + r, "#fff9c4", 1.5);
        additive(false);
        opacity(1.0);
    }

    // Giant glossy red leather boxing glove with dark ink outline & white tape cuff.
    let rx = 7.2 * sc;
    let ry = 6.4 * sc;
    ell(x, y, rx + 1.0, ry + 1.0, "#1a1218");
    ell(x, y, rx, ry, if lit > 0.35 && ((sim_time() * 24.0) % 1.0 < 0.5) { "#ffe24a" } else { "#e62e3d" });
    ell(x - rx * 0.22, y - ry * 0.24, rx * 0.42, ry * 0.32, "#ff8b94");
    // White boxing wrist tape.
    round_rect(x - rx * 0.45, y + ry * 0.55, rx * 0.9, 2.6 * sc, 0.8, "#f3f6ff");
    if is_strike {
        additive(true);
        opacity(0.75);
        ring_w(x, y, rx + 3.2, "#ffe45e", 1.4);
        additive(false);
        opacity(1.0);
    }
}

fn draw_little_mac(x: f64, lift: f64, hurt: f64, punch_t: f64) {
    // Ground contact shadow on boxing ring canvas.
    opacity(0.5);
    ell(x, 84.5, 9.5 - lift * 0.14, 2.3, "#090d1c");
    opacity(1.0);

    let y = 78.5 - lift;
    let counter_ext = if punch_t >= 0.0 && punch_t < 0.22 { sin(PI * punch_t / 0.22) * 14.0 } else { 0.0 };

    // Over-the-shoulder silhouetted Little Mac: athletic back, black tank top, iconic green gloves!
    let skin = if hurt > 0 { "#ff6b78" } else { "#c98b68" };
    let tank = if hurt > 0 { "#ff3b4a" } else { "#181d2b" };
    let glove = if hurt > 0 { "#ffffff" } else { "#22c968" };
    let glove_hi = if hurt > 0 { "#ffccd0" } else { "#7affb0" };

    // Athletic back & black boxing tank top.
    quad(x - 7.2, y + 5.5, x + 7.2, y + 5.5, x + 9.2, y - 4.5, x - 9.2, y - 4.5, tank);
    // Muscular shoulders & back highlight.
    ell(x - 7.8, y - 3.6, 3.0, 2.6, skin);
    ell(x + 7.8, y - 3.6, 3.0, 2.6, skin);
    // Back of Little Mac's head & black spiky hair.
    ell(x, y - 9.0, 4.4, 4.6, "#17141f");
    ell(x, y - 6.8, 3.4, 2.0, skin);
    // Iconic raised emerald-green boxing gloves!
    let lx = x - 8.2;
    let ly = y - 6.5;
    let rx = x + 8.2 - counter_ext * 0.25;
    let ry = y - 6.5 - counter_ext;
    ell(lx, ly, 4.4, 4.0, "#0b2416");
    ell(lx, ly, 3.6, 3.2, glove);
    ell(lx - 1.0, ly - 1.0, 1.4, 1.0, glove_hi);
    ell(rx, ry, 4.4 + counter_ext * 0.1, 4.0 + counter_ext * 0.1, "#0b2416");
    ell(rx, ry, 3.6 + counter_ext * 0.08, 3.2 + counter_ext * 0.08, glove);
    ell(rx - 1.0, ry - 1.0, 1.4, 1.0, glove_hi);
    if counter_ext > 4.0 {
        additive(true);
        opacity(0.8);
        radial_glow(rx, ry - 2.0, 10.0, "#6effa8", "#00000000");
        additive(false);
        opacity(1.0);
    }
}

export "enemy-telegraph" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let windup = number_control("windup", 0.45);
    let tell = toggle("tell");
    if windup != w.windup || tell != w.tell { clock.started = false; }
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World { windup: windup, tell: tell, .. }; }
    for i in steps {
        step(tick(replay(w)));
    }

    let t = sim_time();
    draw_boxing_arena(t);

    // Towering Punch-Out!! Heavyweight Opponent.
    let f = pose();
    var lean = 0.0;
    var wind_u = 0.0;
    if w.tell && w.phase == WINDUP {
        wind_u = ease_in_out(clamp(w.t / w.windup, 0.0, 1.0));
        lean = if w.kind == LEFT { -5.5 * wind_u } else if w.kind == RIGHT { 5.5 * wind_u } else { 0.0 };
    }
    let flinch_age = t - w.flinch;
    let hit_back = if flinch_age >= 0.0 && flinch_age < 0.24 { 3.5 * sin(flinch_age * 36.0) } else { 0.0 };
    let bob = sin(t * 6.5) * 1.1;
    let dazed_sway = if w.phase == OPEN { sin(t * 9.0) * 3.0 } else { 0.0 };
    let bx = 80.0 + lean + hit_back + dazed_sway;
    let by = 62.5 + bob;

    // Ground shadow under heavyweight boxer.
    opacity(0.5);
    ell(bx, 63.5, 22.0, 4.2, "#090d1c");
    opacity(1.0);

    // Unmistakable golden-yellow Punch-Out!! telegraph flash aura behind the boxer during wind-up!
    if w.tell && w.phase == WINDUP {
        let flash_on = ((t * 18.0) % 1.0) < 0.58;
        additive(true);
        opacity((0.45 + 0.45 * wind_u) * (if flash_on { 1.0 } else { 0.45 }));
        radial_glow(bx, by - 25.0, 32.0 + 10.0 * wind_u, "#ffe030", "#00000000");
        if flash_on {
            // Sharp radial Punch-Out!! flash rays bursting behind the boxer!
            for r in 8 {
                let a = r * 0.7854 + 0.2;
                line_w(bx + cos(a) * 16.0, by - 26.0 + sin(a) * 14.0, bx + cos(a) * 34.0, by - 26.0 + sin(a) * 26.0, "#fff49c", 1.3);
            }
        }
        additive(false);
        opacity(1.0);
    }

    // Draw studio-grade Punch-Out heavyweight boxer sprite (natural aspect 0.6198)!
    let bh = 56.0;
    let bw = bh * 0.6198;
    let tilt = lean * 0.016 + (if w.phase == OPEN { dazed_sway * 0.025 } else { 0.0 });
    draw_frame("sprites/boxer-opponent.webp", 0.0, 0.0, 1.0, 1.0, bx - bw * 0.5, by - bh, bw, bh, false, tilt);

    // Golden-yellow flash wash directly over the boxer silhouette on wind-up pulses!
    if w.tell && w.phase == WINDUP && ((t * 18.0) % 1.0) < 0.45 {
        additive(true);
        opacity(0.32 * wind_u);
        ell(bx, by - 26.0, 21.0, 22.0, "#ffe43b");
        additive(false);
        opacity(1.0);
    }

    // White counter-punch impact flash when Little Mac lands a counter!
    if flinch_age >= 0.0 && flinch_age < 0.2 {
        additive(true);
        opacity(0.85 * (1.0 - flinch_age / 0.2));
        radial_glow(bx, by - 30.0, 18.0, "#ffffff", "#00000000");
        ring_w(bx, by - 30.0, 6.0 + flinch_age * 45.0, "#7effb2", 1.5);
        additive(false);
        opacity(1.0);
    }

    // Orbiting Punch-Out!! dizzy stars when opponent is OPEN for a counter!
    if w.phase == OPEN {
        for k in 4 {
            let a = t * 7.0 + k * 1.57;
            let sx = bx + 13.0 * cos(a);
            let sy = by - bh - 1.5 + 3.0 * sin(a);
            cross(sx, sy, "#ffe44d", 2.2);
            ell(sx, sy, 1.0, 1.0, "#ffffff");
        }
    }

    // Dynamic animated punching arms & huge red boxing gloves launching forward!
    let hot = w.kind == SLAM;
    let is_strike = w.phase == STRIKE;
    let show_punch = w.phase == STRIKE || w.phase == OPEN || (w.phase == WINDUP && w.tell);
    if show_punch {
        if w.kind == LEFT || w.kind == SLAM {
            draw_boxing_arm(bx - 16.0, by - 29.0, f.lx, f.ly, f.lglow);
            draw_glove(f.lx, f.ly, f.lscale, f.lglow, if hot { "#ff4d5e" } else { "#5fb6ff" }, is_strike);
        }
        if w.kind == RIGHT || w.kind == SLAM {
            draw_boxing_arm(bx + 16.0, by - 29.0, f.rx, f.ry, f.rglow);
            draw_glove(f.rx, f.ry, f.rscale, f.rglow, if hot { "#ff4d5e" } else { "#ffa447" }, is_strike);
        }
    }

    // Silhouetted green-gloved Little Mac in the lower foreground!
    let hurt = if t - w.hurt < 0.3 { 1.0 } else { 0.0 };
    let lift = 14.0 * sin(PI * clamp(1.0 - w.air / 0.55, 0.0, 1.0)) * (if w.air > 0 { 1.0 } else { 0.0 });
    let px_mac = 80.0 + w.lane * 30.0;
    draw_little_mac(px_mac, lift, hurt, flinch_age);

    if hurt > 0 {
        let hu = (t - w.hurt) / 0.3;
        additive(true);
        opacity(1.0 - hu);
        ring_w(px_mac, 74.0, 6.0 + 28.0 * hu, "#ff4d5e", 1.8);
        radial_glow(px_mac, 74.0, 14.0, "#ff4d5e", "#00000000");
        additive(false);
        opacity(1.0);
    }

    // Scoreboard pill in top-left.
    opacity(0.84);
    round_rect(3.0, 3.0, 44.0, 15.5, 2.0, "#090c1a");
    opacity(1.0);
    box(3.0, 3.0, 44.0, 15.5, "#d8b44c");
    label("HIT", 5.5, 4.6, "#ff6b78", 4.2);
    label_number(w.hits, 0, 44.5, 4.6, WHITE, 4.2, 2);
    label("DODGED", 5.5, 11.0, "#5effb2", 4.2);
    label_number(w.dodges, 0, 44.5, 11.0, WHITE, 4.2, 2);

    // Phase callout pill in top-right.
    let status = if w.phase == WINDUP {
        if w.tell { "TELEGRAPH!" } else { "NO TELL!" }
    } else if w.phase == STRIKE {
        "STRIKE!"
    } else if w.phase == OPEN {
        "OPEN!"
    } else {
        "READY"
    };
    let scol = if w.phase == WINDUP { "#ffe24a" } else if w.phase == STRIKE { "#ff5c6c" } else if w.phase == OPEN { "#69c8ff" } else { "#b0bddb" };
    opacity(0.84);
    round_rect(114.0, 3.0, 43.0, 9.5, 2.0, "#090c1a");
    opacity(1.0);
    box(114.0, 3.0, 43.0, 9.5, scol);
    label(status, 135.5, 5.4, scol, 4.0, 1);

    // Crisp Wind-Up / Hit / Open Timing Bar tray along the bottom.
    opacity(0.92);
    rect(0.0, 84.5, 160.0, 15.5, "#0a0d1c");
    opacity(1.0);
    line_w(0.0, 84.5, 160.0, 84.5, "#596a99", 0.9);

    let span = 1.6;
    let x0 = 6.0;
    let sw = 148.0;
    let wx = windup / span * sw;
    let ax = ACTIVE / span * sw;
    let rx = RECOVERY / span * sw;
    let live = w.phase != IDLE;

    // Bar track backing.
    round_rect(x0 - 0.5, 89.2, sw + 1.0, 5.6, 1.0, "#151a30");
    opacity(if live { 1.0 } else { 0.48 });
    grad_rect(x0, 89.8, wx, 4.4, "#ffe24a", "#c9971a");
    grad_rect(x0 + wx, 89.8, ax, 4.4, "#ff4d5e", "#b81d2c");
    grad_rect(x0 + wx + ax, 89.8, rx, 4.4, "#58b0ff", "#2c66b8");
    opacity(1.0);
    box(x0, 89.8, wx + ax + rx, 4.4, "#8899c4");

    label("WIND-UP", x0 + wx / 2.0, 95.2, "#ffe25c", 3.4, 1);
    label("HIT", x0 + wx + ax / 2.0, 85.4, "#ff6b78", 3.4, 1);
    label("OPEN", x0 + wx + ax + rx / 2.0, 95.2, "#6ec0ff", 3.4, 1);

    if live {
        var at = 0.0;
        if w.phase == WINDUP { at = w.t; }
        if w.phase == STRIKE { at = windup + w.t; }
        if w.phase == OPEN { at = windup + ACTIVE + w.t; }
        let px_bar = x0 + at / span * sw;
        rect(px_bar - 0.8, 87.8, 1.6, 8.4, "#ffffff");
        ell(px_bar, 87.8, 1.4, 1.4, "#ffe45e");
    }
}
