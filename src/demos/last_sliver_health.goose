namespace last_sliver_health_lesson;
import stage;
import std;
import math;

let ROUND = 3.0;     // seconds per fight
let ROUNDS = 30;
let LOOP = ROUND*ROUNDS;
let FIRST = 0.24;     // time of the first hit
let GAP = 0.24;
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

fn health_bar(y: f64, tag: const u8[:], bar: f64, worth: f64, real: bool, time: f64) {
    // Dark translucent label pill on the left
    round_rect(3.0, y - 0.8, 25.0, 9.6, 1.8, "rgba(9,12,24,0.84)");
    line_w(4.5, y - 0.5, 26.5, y - 0.5, if real { "rgba(255,212,71,0.5)" } else { "rgba(165,230,255,0.5)" }, 0.5);
    label(tag, 15.5, y + 2.0, if real { GOLD } else { "#d4f2ff" }, 3.8, 1);

    let total = if real { 100.0 + SLIVER * (worth - 1.0) } else { 100.0 };
    let sliver_w = (if real { SLIVER * worth } else { SLIVER }) / total * BAR_W;
    let amount = (if real { real_points(bar, worth) } else { max(bar, 0.0) }) / total * BAR_W;

    // Sleek angled housing
    quad(BAR_X - 2.0, y - 1.0, BAR_X + BAR_W + 2.5, y - 1.0,
         BAR_X + BAR_W + 0.5, y + 9.0, BAR_X - 4.0, y + 9.0, "rgba(8,10,20,0.88)");
    line_w(BAR_X - 2.0, y - 0.9, BAR_X + BAR_W + 2.5, y - 0.9, "rgba(180,226,255,0.4)", 0.55);
    line_w(BAR_X - 4.0, y + 8.9, BAR_X + BAR_W + 0.5, y + 8.9, "rgba(180,226,255,0.22)", 0.5);

    // Highlighted stretched sliver bay on the REAL bar
    if real && worth > 1.0 {
        grad_rect(BAR_X, y + 0.3, sliver_w, 7.4, "rgba(255,212,71,0.26)", "rgba(255,168,54,0.12)");
    }

    // The shown and actual bars use the same segment count.
    let low = bar <= SLIVER;
    let pulse = if low { 0.8 + 0.2 * sin(time * 12.0) } else { 1.0 };
    let segs = 14;
    let pitch = BAR_W / (segs as f64);
    let sw = pitch - 1.3;
    for s in segs {
        let sx = BAR_X + s * pitch;
        let seg_fill = clamp((amount - s * pitch) / sw, 0.0, 1.0);
        // Empty diamond cell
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
            // Crisp top specular gleam on each diamond
            quad(sx + 1.4, y + 0.6, sx + fw + 1.4, y + 0.6,
                 sx + fw + 0.9, y + 2.7, sx + 0.9, y + 2.7, hi_col);
            opacity(1.0);
        }
    }

    // Golden diamond marker showing where the last 15% sliver begins
    let mx = BAR_X + sliver_w;
    line_w(mx, y - 2.2, mx, y + 10.2, GOLD, 1.0);
    quad(mx, y - 3.3, mx + 1.8, y - 1.5, mx, y + 0.3, mx - 1.8, y - 1.5, GOLD);
}

// Mirror a single rig. The lead knee bends and the back foot stays planted.
fn duelist(side: i64, drive: f64, recoil: f64, fall: f64, t: f64) {
    save();
    translate(59+42*side,68);
    scale(1-2*side,1);
    ell(0,0,12,1.3,"#1c1028");
    translate(0,-fall*6);
    rotate(-fall*1.52);
    let coat = if side == 0 { "#2795b8" } else { "#b92c52" };
    let hip = 3*drive-3*recoil;
    let rise = 0.6*sin(t*7)+drive;
    for j in 2 {
        let s = 2*j-1;
        let foot = s*6+j*4*drive;
        line_w(hip,-10+rise,foot+1,-5,"#20162e",4.2);
        line_w(foot+1,-5,foot,-1,"#30233c",3.3);
        line_w(foot,-1,foot+2,-1,"#120e22",2.4);
        line_w(foot,-3,foot+1,-5,coat,2.4);
    }
    translate(hip,rise);
    let tail = 2*sin(9*t+side);
    quad(-2,-18,-15,-19+tail,-11,-15+tail,0,-15,coat);
    draw_frame("sprites/duel.svg",side,0,2,1,-7,-24,14,17);
    let hand = 7+4*drive;
    line_w(-2,-14,2,-10,coat,3.8);
    line_w(2,-10,hand,-12,"#34273f",3.3);
    ell(-2,-14,2.8,2.5,coat);
    translate(hand,-12);
    rotate(-0.88+0.69*drive-0.33*recoil);
    quad(1,-1,15,-0.8,18,0,1,1,"#ceebff");
    line_w(1,-0.85,17,-0.3,WHITE,0.65);
    line_w(1,-2.8,1,2.8,GOLD,1.35);
    ell(-0.6,0,1.6,1.6,"#b9744d");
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

    rect(0,0,160,100,"#100e21");
    draw_image("bg/sunset-belfry.webp",0,16,160,54);
    for j in 16 {
        rect(j*10,67.8,9.85,6,"#4c253c");
        rect(j*10,67.8,9.85,1.2,"#f1996a");
    }
    health_bar(4.5, "SHOWN", bar, worth, false, time);
    health_bar(17.5, "REAL", bar, worth, true, time);

    // Subtle gold connector linking the shown 15% sliver to the real stretched sliver!
    let shown_mx = BAR_X + SLIVER / 100.0 * BAR_W;
    let real_total = 100.0 + SLIVER * (worth - 1.0);
    let real_mx = BAR_X + (SLIVER * worth) / real_total * BAR_W;
    if worth > 1.0 {
        line_w(shown_mx, 14.5, real_mx, 15.8, "rgba(255,212,71,0.55)", 0.7, 1.0, 1.0);
    }

    // Wind up before each scheduled hit and recover after it.
    let next = FIRST+shots*GAP-local;
    var drive = 0.0;
    if shots < total_hits { drive = clamp(1-next/0.14,0,1); }
    if shots > 0 { drive = max(drive,clamp(1-since/0.16,0,1)); }
    let recoil = if shots > 0 { clamp(1-since/0.18,0,1) } else { 0.0 };
    let fall = if dead { ease_in_out(clamp(since/0.42,0,1)) } else { 0.0 };
    duelist(0,0.38*drive,recoil,fall,time);
    duelist(1,ease_in_out(drive),0,0,time);
    if shots > 0 && since >= 0 && since < 0.19 {
        draw_frame("motion/impact.webp",floor(since*8/0.19),0,8,1,60,37,29,29);
    }

    // Survived on a sliver: glowing golden synchronization halo + badge!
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
