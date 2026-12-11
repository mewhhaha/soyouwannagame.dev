namespace last_sliver_health_lesson;
import stage;
import std;
import math;

let LOOP = 48.0;     // thirty fights, then it starts over
let ROUND = 1.6;     // seconds per fight
let ROUNDS = 30;
let FIRST = 0.1;     // when the first hit lands, and the gap between hits
let GAP = 0.09;
let SLIVER = 15.0;   // the last 15% of the bar
let BAR_X = 31.0;
let BAR_W = 122.0;

// A tiny random number generator: the same seed always gives the same fight.
var seed = 1;
fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

fn hit_count(r: i64) -> i64 {
    seed = r * 7919 + 29;
    rnd();
    return 5 + (rnd() * 5) as i64;
}
// Damage of hit `i` in fight `r`, in percent of a full bar.
fn hit_damage(r: i64, i: i64) -> f64 {
    seed = r * 7919 + 29 + (i + 1) * 104729;
    rnd();
    rnd();
    return 5.0 + rnd() * 13.0;
}

// The trick. Above the sliver a hit costs what it says. Inside the sliver the bar
// still shows the same amount of drop per point, but the player really has `worth`
// times as many hit points there, so each hit drains the bar `worth` times slower.
fn take_hit(bar: f64, damage: f64, worth: f64) -> f64 {
    var b = bar;
    var d = damage;
    if b > SLIVER {
        if d <= b - SLIVER { return b - d; }
        d -= b - SLIVER;
        b = SLIVER;
    }
    return b - d / worth;
}

// What the shown bar reads in fight `r` after `shots` hits. Zero or less means dead.
fn bar_after(r: i64, shots: i64, worth: f64) -> f64 {
    var b = 100.0;
    for i in shots {
        b = take_hit(b, hit_damage(r, i), worth);
        if b <= 0 { return b; }
    }
    return b;
}

// 0 = clean win, 1 = close escape (alive with the shown bar in the sliver), 2 = dead.
fn outcome(r: i64, worth: f64) -> i64 {
    let b = bar_after(r, hit_count(r), worth);
    if b <= 0 { return 2; }
    if b <= SLIVER { return 1; }
    return 0;
}

// The real hit points left, counted in "ordinary" percent.
fn real_points(bar: f64, worth: f64) -> f64 {
    if bar > SLIVER { return bar + SLIVER * (worth - 1); }
    return max(bar, 0.0) * worth;
}

// Moody Florentine Renaissance twilight skyline with silhouetted domes, towers & spires.
fn draw_renaissance_skyline(time: f64) {
    // Rich dusk-to-twilight sky bands
    grad_rect(0, 0, 160, 36, "#0b1026", "#2c224c");
    grad_rect(0, 36, 160, 26, "#2c224c", "#7e3d56");
    grad_rect(0, 56, 160, 16, "#7e3d56", "#c96e4c");

    // Warm sunset horizon glow behind the Duomo dome
    additive(true);
    radial_glow(82.0, 62.0, 56.0, "rgba(255,152,92,0.34)", "rgba(255,100,68,0.0)");
    additive(false);

    // Subtle Animus faint cyan geometric shimmer in the upper sky
    opacity(0.08);
    for k in 6 {
        let ax = 12.0 + k * 28.0 + sin(time * 0.5 + k) * 2.0;
        let ay = 10.0 + (k % 3) * 11.0;
        quad(ax, ay - 3.5, ax + 5.0, ay, ax, ay + 3.5, ax - 5.0, ay, "#8ce8ff");
    }
    opacity(1.0);

    // Far silhouette layer: Renaissance Florence Duomo dome, campanile & spires
    let far = "#221a38";
    // Brunelleschi-style dome & lantern
    ell(84.0, 56.0, 19.0, 17.0, far);
    rect(65.0, 54.0, 38.0, 16.0, far);
    rect(81.5, 35.0, 5.0, 6.0, far);
    tri(81.0, 35.5, 87.0, 35.5, 84.0, 30.0, far);
    line_w(84.0, 30.0, 84.0, 27.5, far, 0.7);
    // Tall campanile bell tower beside the dome
    rect(107.0, 31.0, 7.5, 36.0, far);
    rect(106.2, 31.0, 9.1, 2.0, far);
    tri(107.0, 31.0, 114.5, 31.0, 110.75, 25.5, far);
    // Left palace spire & pitched roofs
    rect(14.0, 38.0, 8.0, 30.0, far);
    tri(13.5, 38.0, 22.5, 38.0, 18.0, 30.0, far);
    tri(0.0, 56.0, 26.0, 46.0, 48.0, 56.0, far);
    rect(0.0, 54.0, 160.0, 16.0, far);
    // Right chapel dome & gables
    ell(138.0, 54.0, 11.0, 9.5, far);
    tri(120.0, 56.0, 145.0, 47.0, 162.0, 56.0, far);

    // Near silhouette layer: crisp dark rooftops, chimneys & warm distant window lights
    let near = "#121022";
    tri(-4.0, 66.0, 18.0, 53.0, 40.0, 66.0, near);
    tri(116.0, 66.0, 142.0, 52.0, 166.0, 66.0, near);
    rect(0.0, 60.0, 36.0, 12.0, near);
    rect(124.0, 59.0, 36.0, 13.0, near);
    rect(46.0, 62.0, 68.0, 10.0, "#17142b");
    // Tiny warm candlelit Renaissance windows
    for w in 6 {
        let wx = 8.0 + w * 26.0;
        let wy = 61.5 + (w % 2) * 2.5;
        rect(wx, wy, 1.4, 2.2, "rgba(255,196,110,0.45)");
    }

    // Foreground rooftop stone parapet where the duel takes place (feet at y = 69)
    grad_rect(0, 67.5, 160, 6.0, "#24223a", "#121121");
    line_w(0, 67.6, 160, 67.6, "#554b70", 0.9);
    for m in 16 {
        let mx = m * 10.0;
        line_w(mx, 67.8, mx, 73.0, "rgba(8,8,16,0.45)", 0.6);
    }
}

// Iconic Assassin's Creed Animus diamond-segmented Synchronization bar.
fn draw_animus_bar(y: f64, tag: const u8[:], bar: f64, worth: f64, real: bool, time: f64) {
    // Dark translucent label pill on the left
    round_rect(3.0, y - 0.8, 25.0, 9.6, 1.8, "rgba(9,12,24,0.84)");
    line_w(4.5, y - 0.5, 26.5, y - 0.5, if real { "rgba(255,212,71,0.5)" } else { "rgba(165,230,255,0.5)" }, 0.5);
    label(tag, 15.5, y + 2.0, if real { GOLD } else { "#d4f2ff" }, 3.8, 1);

    let total = if real { 100.0 + SLIVER * (worth - 1.0) } else { 100.0 };
    let sliver_w = (if real { SLIVER * worth } else { SLIVER }) / total * BAR_W;
    let amount = (if real { real_points(bar, worth) } else { max(bar, 0.0) }) / total * BAR_W;

    // Sleek angled Animus housing
    quad(BAR_X - 2.0, y - 1.0, BAR_X + BAR_W + 2.5, y - 1.0,
         BAR_X + BAR_W + 0.5, y + 9.0, BAR_X - 4.0, y + 9.0, "rgba(8,10,20,0.88)");
    line_w(BAR_X - 2.0, y - 0.9, BAR_X + BAR_W + 2.5, y - 0.9, "rgba(180,226,255,0.4)", 0.55);
    line_w(BAR_X - 4.0, y + 8.9, BAR_X + BAR_W + 0.5, y + 8.9, "rgba(180,226,255,0.22)", 0.5);

    // Highlighted stretched sliver bay on the REAL bar
    if real && worth > 1.0 {
        grad_rect(BAR_X, y + 0.3, sliver_w, 7.4, "rgba(255,212,71,0.26)", "rgba(255,168,54,0.12)");
    }

    // 14 iconic slanted Animus white-diamond synchronization segments!
    let low = bar <= SLIVER;
    let pulse = if low { 0.8 + 0.2 * sin(time * 12.0) } else { 1.0 };
    let segs = 14;
    let pitch = BAR_W / (segs as f64);
    let sw = pitch - 1.3;
    for s in segs {
        let sx = BAR_X + s * pitch;
        let seg_fill = clamp((amount - s * pitch) / sw, 0.0, 1.0);
        // Empty Animus diamond cell
        quad(sx + 1.4, y + 0.6, sx + sw + 1.4, y + 0.6,
             sx + sw, y + 7.4, sx, y + 7.4, "rgba(44,54,84,0.62)");
        if seg_fill > 0.01 {
            let fw = sw * seg_fill;
            let fill_col = if low {
                if real { "#ff6b52" } else { "#ff4d5e" }
            } else {
                if real { "#88e6ff" } else { "#f0f8ff" }
            };
            let hi_col = if low { "#ffb8b8" } else { "#ffffff" };
            opacity(pulse);
            quad(sx + 1.4, y + 0.6, sx + fw + 1.4, y + 0.6,
                 sx + fw, y + 7.4, sx, y + 7.4, fill_col);
            // Crisp top specular gleam on each Animus diamond
            quad(sx + 1.4, y + 0.6, sx + fw + 1.4, y + 0.6,
                 sx + fw + 0.9, y + 2.7, sx + 0.9, y + 2.7, hi_col);
            opacity(1.0);
        }
    }

    // Golden Animus diamond marker showing where the last 15% sliver begins
    let mx = BAR_X + sliver_w;
    line_w(mx, y - 2.2, mx, y + 10.2, GOLD, 1.0);
    quad(mx, y - 3.3, mx + 1.8, y - 1.5, mx, y + 0.3, mx - 1.8, y - 1.5, GOLD);
}

// White-hooded Renaissance Assassin silhouette in fencing guard.
fn draw_assassin(x: f64, y: f64, jolt: f64, dead: bool, sink: f64, time: f64) {
    let cloth = if dead { "#545b78" } else if jolt > 0.0 { "#ffd6dc" } else { "#eef2ff" };
    let shade = if dead { "#31364d" } else { "#b5c2dc" };
    let sash = if dead { "#6e3844" } else { "#d92b45" };
    let ink = "#0c0e1c";
    let flutter = sin(time * 7.0) * 1.4;

    // Rooftop contact shadow
    opacity(0.45);
    ell(x, 69.0, 9.5, 2.0, "#05050d");
    opacity(1.0);

    save();
    translate(x, y + sink);
    if dead {
        rotate(-0.42 * min(1.0, sink / 4.5));
    } else if jolt > 0.0 {
        rotate(-0.14 * jolt);
    }

    // Flowing shoulder cape in dusk breeze
    tri(-2.0, -17.5, -12.5 - flutter, -6.0, -4.0, -3.5, ink);
    tri(-2.0, -17.0, -11.4 - flutter, -6.5, -4.4, -4.4, shade);

    // Agile split fencing legs
    line_w(-1.5, -7.5, -6.0, 0.0, ink, 2.8);
    line_w(1.5, -7.5, 5.5, 0.0, ink, 2.8);
    line_w(-1.5, -7.5, -5.6, -0.3, "#262c44", 1.5);
    line_w(1.5, -7.5, 5.2, -0.3, "#262c44", 1.5);

    // Split white assassin coat tails & torso
    quad(-4.2, -17.0, 3.4, -17.0, 5.2, -5.0, -5.6, -5.0, ink);
    quad(-3.4, -16.4, 2.8, -16.4, 4.2, -5.6, -4.6, -5.6, cloth);
    // Iconic crimson waist sash
    quad(-3.8, -10.8, 3.4, -10.8, 3.8, -8.5, -4.0, -8.5, sash);

    // Iconic beaked white hood
    tri(-4.5, -16.5, 3.6, -16.5, -0.8, -25.2, ink);
    tri(-3.7, -16.8, 2.9, -16.8, -0.6, -24.2, cloth);
    // Hood beak shadowing the face
    tri(-0.2, -21.8, 3.8, -19.2, 0.6, -17.5, ink);

    // Extended sword arm & silver rapier/blade
    let tip_x = 18.5;
    let tip_y = -14.8 + jolt * 1.5;
    line_w(2.2, -14.6, 8.0, -13.4, ink, 2.2);
    line_w(2.2, -14.6, 8.0, -13.4, cloth, 1.2);
    line_w(7.6, -13.4, tip_x, tip_y, "#d8f0ff", 1.2);
    line_w(8.0, -13.4, tip_x, tip_y, "#ffffff", 0.55);
    // Crossguard
    line_w(7.4, -15.2, 8.2, -11.4, GOLD, 1.0);

    // Animus red desync glitches when dead
    if dead {
        line_w(-8.0, -14.0, 7.0, -14.0, "rgba(255,70,88,0.65)", 0.7);
        line_w(-5.0, -9.0, 9.0, -9.0, "rgba(255,70,88,0.5)", 0.6);
    }
    restore();
}

// Plumed Renaissance city guard / Templar knight lunging from the right.
fn draw_guard(x: f64, y: f64, lunge: f64, time: f64) {
    let ink = "#0c0a16";
    let armor = "#3d3b54";
    let tabard = "#a8243a";
    let steel = "#bcc6de";

    opacity(0.45);
    ell(x, 69.0, 10.0, 2.1, "#05050d");
    opacity(1.0);

    save();
    translate(x, y);
    if lunge > 0.0 { rotate(-0.12 * (lunge / 9.0)); }

    // Flowing crimson cloak behind guard
    let flap = sin(time * 6.5 + 1.2) * 1.2;
    tri(2.0, -17.5, 11.5 + flap, -4.0, 3.0, -3.5, "#591322");

    // Heavy armored boots & stance
    line_w(-1.5, -8.0, -5.8, 0.0, ink, 3.0);
    line_w(1.8, -8.0, 6.2, 0.0, ink, 3.0);
    line_w(-1.5, -8.0, -5.4, -0.3, armor, 1.6);
    line_w(1.8, -8.0, 5.8, -0.3, armor, 1.6);

    // Armored cuirass & red Templar surcoat
    quad(-4.0, -18.0, 4.4, -18.0, 5.0, -6.0, -4.6, -6.0, ink);
    quad(-3.2, -17.2, 3.6, -17.2, 4.0, -6.6, -3.8, -6.6, tabard);
    quad(-2.8, -17.2, 2.4, -17.2, 2.2, -12.0, -2.8, -12.0, armor);

    // Morion steel helmet with dramatic crimson plume
    ell(0.0, -21.2, 3.6, 3.2, ink);
    ell(-0.3, -21.4, 2.8, 2.4, steel);
    quad(-5.2, -20.5, 5.2, -20.5, 3.5, -19.2, -3.5, -19.2, ink);
    tri(0.5, -24.2, 6.8 + flap * 0.5, -26.5, 4.2, -21.8, "#d92b45");

    // Lunging broadsword reaching left to clash with the assassin's blade!
    let tip_x = -20.0 - lunge * 0.35;
    let tip_y = -14.2 + lunge * 0.2;
    line_w(-2.5, -14.8, -9.2, -13.6, ink, 2.4);
    line_w(-2.5, -14.8, -9.2, -13.6, armor, 1.3);
    line_w(-8.8, -13.6, tip_x, tip_y, "#c7d3eb", 1.5);
    line_w(-9.2, -13.6, tip_x, tip_y, WHITE, 0.55);
    line_w(-8.4, -15.6, -9.2, -11.5, GOLD, 1.1);

    restore();
}

export "last-sliver-health" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let worth = if toggle("sliver") { max(1.0, number_control("worth", 2)) } else { 1.0 };
    let t = time % LOOP;
    let r = min((t / ROUND) as i64, ROUNDS - 1);
    let local = t - r * ROUND;

    // Replay the current fight up to now.
    let total_hits = hit_count(r);
    var shots = 0;
    for i in total_hits {
        if local >= FIRST + i * GAP { shots = i + 1; }
    }
    let bar = bar_after(r, shots, worth);
    let dead = bar <= 0;
    let last_hit = FIRST + (shots - 1) * GAP;
    let since = local - last_hit;

    // Count the fights that are over.
    var escapes = 0;
    var deaths = 0;
    for k in r {
        let o = outcome(k, worth);
        if o == 1 { escapes += 1; }
        if o == 2 { deaths += 1; }
    }

    // ---- Moody Renaissance twilight skyline ----
    draw_renaissance_skyline(time);

    // ---- Animus Synchronization / Health Bars ----
    draw_animus_bar(4.5, "SHOWN", bar, worth, false, time);
    draw_animus_bar(17.5, "REAL", bar, worth, true, time);

    // Subtle Animus gold connector linking the shown 15% sliver to the real stretched sliver!
    let shown_mx = BAR_X + SLIVER / 100.0 * BAR_W;
    let real_total = 100.0 + SLIVER * (worth - 1.0);
    let real_mx = BAR_X + (SLIVER * worth) / real_total * BAR_W;
    if worth > 1.0 {
        line_w(shown_mx, 14.5, real_mx, 15.8, "rgba(255,212,71,0.55)", 0.7, 1.0, 1.0);
    }

    // ---- Rooftop duel: Assassin vs Guard clashing with steel sparks ----
    let jolt = if shots > 0 && since < 0.08 && !dead { 1.0 - since / 0.08 } else { 0.0 };
    let hx = 59.0 - 3.5 * jolt;
    let sink = if dead { min(1.0, since * 3.0) * 5.0 } else { 0.0 };
    let lunge = if shots > 0 && since < 0.08 { 9.0 * (1.0 - since / 0.08) } else { 0.0 };

    draw_assassin(hx, 68.5, jolt, dead, sink, time);
    draw_guard(103.0 - lunge, 68.5, lunge, time);

    // Steel clash sparks flying from crossed blades!
    if jolt > 0.0 {
        let sx = hx + 18.0;
        let sy = 53.5;
        additive(true);
        radial_glow(sx, sy, 10.5 * jolt + 3.0, "rgba(255,248,200,0.95)", "rgba(255,148,54,0.0)");
        for k in 7 {
            let ang = -2.6 + k * 0.88 + (shots as f64) * 0.4;
            let len = (4.5 + (k % 3) * 2.4) * (1.2 - 0.5 * jolt);
            line_w(sx + cos(ang) * 1.5, sy + sin(ang) * 1.5,
                   sx + cos(ang) * (1.5 + len), sy + sin(ang) * (1.5 + len),
                   if k % 2 == 0 { "#fff7c2" } else { "#ff9c3b" }, 0.85);
        }
        cross(sx, sy, WHITE, 3.0 + 3.5 * jolt);
        additive(false);
    }

    // Survived on a sliver: glowing golden Animus synchronization halo + badge!
    if local > FIRST + total_hits * GAP && !dead && bar <= SLIVER {
        let pulse = sin(time * 9.0);
        additive(true);
        radial_glow(59.0, 56.0, 17.0 + pulse * 2.0, "rgba(255,212,71,0.32)", "rgba(255,212,71,0.0)");
        additive(false);
        ring_w(59.0, 56.0, 13.5 + pulse, GOLD, 1.1);
        round_rect(44.0, 32.0, 30.0, 8.2, 2.0, "rgba(10,12,24,0.88)");
        line_w(45.5, 32.3, 72.5, 32.3, GOLD, 0.7);
        label("PHEW!", 59.0, 34.0, GOLD, 4.5, 1);
    }
    if local > FIRST + total_hits * GAP && dead {
        round_rect(45.0, 32.0, 28.0, 8.2, 2.0, "rgba(18,8,14,0.88)");
        line_w(46.5, 32.3, 71.5, 32.3, RED, 0.7);
        label("DEAD", 59.0, 34.0, RED, 4.5, 1);
    }

    // ---- Bottom 30-fight history & counters panel ----
    grad_rect(0, 73, 160, 27, "#0b0d1c", "#101428");
    line_w(0, 73.2, 160, 73.2, "rgba(170,218,255,0.32)", 0.75);

    // One crisp beveled pip per fight: green clean win, gold close escape, red dead.
    for k in ROUNDS {
        let x = 5.5 + k * 5.0;
        var colour = "#232842";
        if k < r {
            let o = outcome(k, worth);
            colour = if o == 2 { RED } else if o == 1 { GOLD } else { MOSS };
        }
        round_rect(x, 76.5, 4.0, 6.2, 0.9, colour);
        if k == r {
            box(x - 0.5, 76.0, 5.0, 7.2, "#d8f2ff");
        }
    }

    // Crisp dark-pill counter readouts
    round_rect(5.0, 86.2, 71.0, 10.4, 2.2, "rgba(18,22,42,0.88)");
    line_w(7.0, 86.5, 74.0, 86.5, "rgba(255,212,71,0.5)", 0.55);
    label("CLOSE ESCAPES", 9.0, 89.2, GOLD, 4.1);
    label_number(escapes, 0, 72.5, 88.6, WHITE, 5.0, 2);

    round_rect(84.0, 86.2, 71.0, 10.4, 2.2, "rgba(18,22,42,0.88)");
    line_w(86.0, 86.5, 153.0, 86.5, "rgba(255,93,108,0.5)", 0.55);
    label("DEATHS", 88.5, 89.2, RED, 4.1);
    label_number(deaths, 0, 151.5, 88.6, WHITE, 5.0, 2);
}
