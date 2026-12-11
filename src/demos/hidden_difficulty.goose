namespace hidden_difficulty_lesson;
import stage;
import std;
import math;

// A hidden rank from 1 to 10 sits behind the game. Winning cleanly pushes it up, taking damage
// pulls it down and dying pulls it down hard. The rank scales how fast and how hard enemies
// hit. A simulated player fights twenty skirmishes; the graph shows the rank, the player's
// form and each result. All of it is computed from the time, so scrubbing is safe.

let FIGHTS = 20;
let FIGHT = 2.0;               // seconds per skirmish
let LOOP = FIGHT * FIGHTS;
let VERDICT = 1.6;             // when the skirmish is decided
let SKILL = [0.85, 0.9, 0.85, 0.9, 0.9, 0.85, 0.9, 0.8, 0.65, 0.5, 0.38, 0.32, 0.3, 0.32, 0.4, 0.55, 0.7, 0.85, 0.9, 0.9];
let LUCK = [0.05, -0.08, 0.1, -0.05, 0.02, -0.1, 0.08, -0.03, 0.06, -0.09, 0.04, -0.06, 0.09, -0.02, 0.07, -0.1, 0.03, -0.04, 0.1, -0.07];

// 0 = clean win, 1 = won but hurt, 2 = died.
var ranks: f64[21] = [5.0; 21];
var results: i64[20] = [0; 20];

// How the rank moves after each result, scaled by the "rate" control.
fn nudge(result: i64) -> f64 {
    if result == 0 { return 0.7; }
    if result == 1 { return -1.2; }
    return -3.0;
}

// Run every skirmish in order. A higher rank makes the same player do worse.
fn play_out(adjust: bool, rate: f64) {
    var rank = 5.0;
    for i in FIGHTS {
        ranks[i] = rank;
        let score = SKILL[i] + LUCK[i] - 0.07 * (rank - 5);
        results[i] = if score >= 0.6 { 0 } else if score >= 0.35 { 1 } else { 2 };
        if adjust { rank = clamp(rank + rate * nudge(results[i]), 1.0, 10.0); }
    }
    ranks[FIGHTS] = rank;
}

// The rank at time t: held through a skirmish, then eased to its next value at the verdict.
fn rank_at(t: f64) -> f64 {
    let i = min(floor(t / FIGHT), FIGHTS - 1.0) as i64;
    let u = t - i * FIGHT;
    let k = clamp((u - VERDICT) / (FIGHT - VERDICT), 0.0, 1.0);
    return mix_value(ranks[i], ranks[i + 1], ease_in_out(k));
}

fn graph_x(t: f64) -> f64 { 10.0 + 142.0 * t / LOOP }
fn graph_y(rank: f64) -> f64 { 95.5 - (rank - 1.0) / 9.0 * 32.0 }

fn draw_pill(x: f64, y: f64, w: f64, h: f64, border: const u8[:]) {
    round_rect(x, y, w, h, 2.2, "rgba(8,10,18,0.84)");
    line_w(x + 2.0, y + 0.4, x + w - 2.0, y + 0.4, border, 0.55);
}

// Stalking RE4 Ganado villager silhouette shambling out of the autumn mist.
fn draw_ganado(x: f64, y: f64, stride: f64, flash: f64, rank: f64, variant: i64) {
    let sway = sin(stride) * 0.9;
    let bob = abs(cos(stride)) * 0.65;
    let lean = 1.4 + (rank - 1.0) * 0.12;
    let ink = if flash > 0.0 { "#fff4e2" } else { "#110f14" };
    let coat = if flash > 0.0 { "#ffd6a0" } else { "#241d22" };
    let rim = if flash > 0.0 { "#ffffff" } else { "#5e463a" };

    // Wet cobblestone shadow
    opacity(0.45);
    ell(x + 0.5, y + 4.4, 4.6, 1.5, "#05060a");
    opacity(1.0);

    // Shambling legs
    let lfoot = sin(stride) * 1.8;
    line_w(x - 0.8, y + 1.0 - bob, x - 1.4 - lfoot, y + 4.4, ink, 1.5);
    line_w(x + 1.1, y + 1.0 - bob, x + 1.6 + lfoot, y + 4.4, ink, 1.5);

    // Hunched villager torso & tattered farm coat
    quad(x - 2.6 - lean * 0.3, y - 4.2 - bob, x + 2.5, y - 4.0 - bob,
         x + 3.0, y + 1.8 - bob, x - 2.4, y + 1.8 - bob, ink);
    quad(x - 1.9 - lean * 0.3, y - 3.6 - bob, x + 1.7, y - 3.4 - bob,
         x + 2.1, y + 1.2 - bob, x - 1.8, y + 1.2 - bob, coat);
    // Warm lantern rim on the front-facing left edge
    line_w(x - 2.2 - lean * 0.3, y - 3.8 - bob, x - 2.1, y + 1.0 - bob, rim, 0.7);

    // Reaching arm & rustic weapon (pitchfork / sickle / axe)
    let arm_x = x - 5.2 - lean * 0.4;
    let arm_y = y - 2.4 - bob + sway * 0.5;
    line_w(x - 1.2, y - 3.2 - bob, arm_x, arm_y, ink, 1.4);
    if variant % 2 == 0 {
        // Sickle / hand axe
        line_w(arm_x, arm_y + 1.2, arm_x - 1.6, arm_y - 3.6, "#4a3728", 0.75);
        arc_stroke(arm_x - 2.2, arm_y - 3.0, 2.0, -2.5, -0.3, if flash > 0.0 { WHITE } else { "#9fa6b5" }, 0.85);
    } else {
        // Raised pitchfork
        line_w(arm_x + 1.5, arm_y + 2.2, arm_x - 3.2, arm_y - 2.8, "#523b2a", 0.7);
        line_w(arm_x - 2.8, arm_y - 2.4, arm_x - 4.8, arm_y - 3.2, "#9ca4b3", 0.65);
        line_w(arm_x - 3.4, arm_y - 3.0, arm_x - 4.4, arm_y - 4.6, "#9ca4b3", 0.65);
    }

    // Hunched head & eerie glowing Plaga eyes
    let hx = x - 1.0 - lean * 0.45;
    let hy = y - 6.0 - bob;
    ell(hx, hy, 2.3, 2.4, ink);
    ell(hx - 0.5, hy - 0.3, 1.5, 1.6, coat);
    // Menacing amber-red eye gleam (brighter at high rank!)
    let eye_col = if flash > 0.0 { WHITE } else if rank >= 7.0 { "#ff4d3d" } else { "#ffb84d" };
    ell(hx - 1.1, hy - 0.2, 0.75, 0.55, eye_col);
}

// Lantern-lit RE4 survivor standing watch in the misty village lane.
fn draw_survivor(x: f64, y: f64, dead: bool, hurt_flash: f64, firing: bool, aim_x: f64, aim_y: f64, time: f64) {
    // Warm amber lantern glow radiating from the survivor's hip into the village mist
    if !dead {
        let flicker = 1.0 + 0.06 * sin(time * 19.0) + 0.04 * cos(time * 31.0);
        additive(true);
        radial_glow(x + 2.0, y - 1.5, 22.0 * flicker, "rgba(255,180,82,0.34)", "rgba(255,120,36,0.0)");
        radial_glow(x + 1.0, y - 1.0, 9.5 * flicker, "rgba(255,226,150,0.28)", "rgba(255,160,64,0.0)");
        additive(false);
    }

    opacity(0.5);
    ell(x, y + 5.2, 6.2, 1.8, "#04050a");
    opacity(1.0);

    if dead {
        // Fallen silhouette on the wet cobblestones
        ell(x - 1.0, y + 3.2, 6.4, 2.2, "rgba(155,22,34,0.52)");
        quad(x - 6.0, y + 1.8, x + 3.5, y + 2.2, x + 4.0, y + 4.4, x - 5.5, y + 4.2, "#191c2b");
        ell(x + 4.2, y + 2.8, 2.1, 1.9, "#24283b");
        line_w(x - 3.2, y - 2.6, x + 3.2, y + 3.8, RED, 1.4);
        line_w(x - 3.2, y + 3.8, x + 3.2, y - 2.6, RED, 1.4);
        return;
    }

    let jacket = if hurt_flash > 0.0 { "#d9414e" } else { "#2c221d" };
    let fur = if hurt_flash > 0.0 { "#ffccd2" } else { "#d4c3a3" };
    let pants = if hurt_flash > 0.0 { "#8c2a35" } else { "#1a1f2e" };
    let outline = "#0b0c12";

    // Grounded tactical stance legs
    line_w(x - 1.4, y + 0.5, x - 2.8, y + 5.0, outline, 2.4);
    line_w(x - 1.4, y + 0.5, x - 2.8, y + 5.0, pants, 1.4);
    line_w(x + 1.2, y + 0.5, x + 2.4, y + 5.0, outline, 2.4);
    line_w(x + 1.2, y + 0.5, x + 2.4, y + 5.0, pants, 1.4);

    // Shearling bomber jacket torso
    quad(x - 3.4, y - 5.2, x + 3.0, y - 5.2, x + 2.5, y + 1.2, x - 2.6, y + 1.2, outline);
    quad(x - 2.7, y - 4.7, x + 2.4, y - 4.7, x + 1.9, y + 0.6, x - 2.0, y + 0.6, jacket);
    // Warm lantern rim on jacket front & iconic pale shearling collar
    line_w(x + 2.1, y - 4.5, x + 1.8, y + 0.4, "#f0b467", 0.75);
    ell(x + 0.1, y - 4.8, 2.9, 1.3, fur);

    // Hip lantern glowing warm amber
    ell(x - 2.3, y - 0.6, 1.3, 1.6, "#ffba4d");
    ell(x - 2.3, y - 0.6, 0.7, 0.9, "#fff4cc");

    // Head & swept hair silhouette
    ell(x + 0.2, y - 7.5, 2.4, 2.5, outline);
    ell(x + 0.5, y - 7.4, 1.9, 2.0, if hurt_flash > 0.0 { "#ff9ea8" } else { "#d9b391" });
    // Swept dark-brown hair bang
    tri(x - 2.3, y - 8.2, x + 2.8, y - 9.4, x + 0.4, y - 10.3, "#3a291f");
    quad(x - 2.2, y - 8.6, x + 2.2, y - 9.2, x + 1.0, y - 7.2, x - 2.0, y - 6.8, "#4d3729");

    // Aiming arm & pistol
    let gun_x = x + 6.4;
    let gun_y = y - 3.6;
    line_w(x + 1.2, y - 3.8, gun_x - 1.2, gun_y, outline, 2.0);
    line_w(x + 1.2, y - 3.8, gun_x - 1.2, gun_y, jacket, 1.2);
    rect(gun_x - 1.4, gun_y - 0.8, 3.0, 1.2, "#8e96a8");
    rect(gun_x - 1.2, gun_y + 0.2, 1.1, 1.1, "#454a57");

    // Iconic RE4 red laser sight beam!
    let lx = if aim_x > gun_x + 2.0 { aim_x } else { 150.0 };
    let ly = if aim_x > gun_x + 2.0 { aim_y } else { gun_y };
    opacity(if firing { 0.85 } else { 0.42 });
    line_w(gun_x + 1.6, gun_y - 0.2, lx, ly, "#ff3344", 0.45);
    opacity(1.0);

    // Muzzle flash & crisp tracer when shooting
    if firing {
        additive(true);
        radial_glow(gun_x + 2.4, gun_y - 0.2, 6.5, "rgba(255,244,180,0.95)", "rgba(255,140,40,0.0)");
        line_w(gun_x + 1.8, gun_y - 0.2, lx, ly, "#fff6cc", 0.9);
        additive(false);
        cross(gun_x + 2.4, gun_y - 0.2, "#fff9d6", 2.6);
    }

    if hurt_flash > 0.0 {
        additive(true);
        radial_glow(x, y - 2.0, 11.0, "rgba(255,60,76,0.55)", "rgba(255,60,76,0.0)");
        additive(false);
    }
}

export "hidden-difficulty" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let adjust = toggle("adjust");
    let rate = number_control("rate", 1.0);
    play_out(adjust, rate);
    let t = time % LOOP;
    let i = min(floor(t / FIGHT), FIGHTS - 1.0) as i64;
    let u = t - i * FIGHT;
    let rank = ranks[i];
    let result = results[i];

    // ---- RE4 misty autumn village arena ----
    draw_image("bg/re4-village.webp", 0, -6, 160, 68);
    // Smooth dark atmospheric grade for strong figure-ground contrast
    grad_rect(0, 0, 160, 52, "rgba(6,8,14,0.46)", "rgba(7,9,16,0.74)");

    // Subtle warm village lantern glows from left and right cottages
    let lamp_pulse = 0.88 + 0.12 * sin(time * 7.5);
    additive(true);
    radial_glow(14.0, 21.0, 15.0 * lamp_pulse, "rgba(255,168,68,0.28)", "rgba(255,120,30,0.0)");
    radial_glow(149.0, 16.0, 16.0 * lamp_pulse, "rgba(255,168,68,0.28)", "rgba(255,120,30,0.0)");
    // Drifting ground mist across the cobblestone lanes
    opacity(0.14);
    ell(88.0 + sin(time * 0.6) * 14.0, 44.0, 46.0, 8.0, "#b8c7d9");
    ell(42.0 - sin(time * 0.45) * 10.0, 48.0, 38.0, 6.5, "#9fb4cc");
    additive(false);
    opacity(1.0);

    // Subtle cobblestone lane guides
    for k in 3 {
        line_w(24.0, 25.0 + 9.5 * k, 158.0, 25.0 + 9.5 * k, "rgba(255,228,185,0.08)", 0.5, 2.5, 3.5);
    }

    // Higher rank: enemies close in faster and hit harder.
    let arrive = 1.5 - 0.07 * rank;
    let px0 = 36.0;
    let py0 = 33.5;
    let hurt_flash = if result > 0 && u > arrive && u < arrive + 0.3 { 1.0 } else { 0.0 };

    // Track if the survivor is firing this frame and at which Ganado
    var firing = false;
    var aim_x = 148.0;
    var aim_y = 30.0;
    var nearest_x = 999.0;
    for n in 6 {
        let y = 24.0 + 9.5 * (n % 3);
        let row = n / 3;
        let start = 175.0 + 24.0 * row;
        let stop = 52.0 + 12.0 * row;
        let kill = arrive * (0.6 + 0.07 * n);
        let x = start - (start - stop) * min(u / arrive, 1.0);
        let gone = (result == 0 && u > kill) || (result == 1 && u > arrive + 0.35) || u > FIGHT - 0.15;
        if result == 0 && u > kill - 0.12 && u < kill {
            firing = true;
            aim_x = x - 1.0;
            aim_y = y - 4.0;
        } else if !gone && !firing && x < nearest_x {
            nearest_x = x;
            aim_x = x - 1.0;
            aim_y = y - 4.0;
        }
    }

    let dead = result == 2 && u > arrive;
    draw_survivor(px0, py0, dead, hurt_flash, firing, aim_x, aim_y, time);

    // Draw the 6 stalking Ganados ordered back-to-front by lane
    for lane in 3 {
        for row in 2 {
            let n = row * 3 + lane;
            let y = 24.0 + 9.5 * lane;
            let start = 175.0 + 24.0 * row;
            let stop = 52.0 + 12.0 * row;
            let kill = arrive * (0.6 + 0.07 * n);
            let x = start - (start - stop) * min(u / arrive, 1.0);
            let gone = (result == 0 && u > kill) || (result == 1 && u > arrive + 0.35) || u > FIGHT - 0.15;
            if !gone {
                let speed_mul = 5.5 + rank * 0.7;
                draw_ganado(x, y, time * speed_mul + n * 1.7, if result == 0 && u > kill - 0.1 { 1.0 } else { 0.0 }, rank, n);
            }
            let blast = if result == 0 { kill } else { arrive + 0.35 };
            if result < 2 && u > blast && u < blast + 0.3 {
                let bu = (u - blast) / 0.3;
                additive(true);
                opacity(0.85 * (1.0 - bu));
                radial_glow(x - 1.0, y - 3.5, 4.0 + 5.5 * bu, "#ffe3a3", "#ff4a3d00");
                ring_w(x - 1.0, y - 3.5, 2.0 + 7.5 * bu, "#fff0c4", 0.9);
                additive(false);
                opacity(1.0);
            }
        }
    }

    // Floating damage readout on hurt/death
    if result > 0 && u > arrive && u < arrive + 0.8 {
        let a = (u - arrive) / 0.8;
        opacity(1.0 - a);
        label_number(-round(8 + 4 * rank), 0, px0 + 0.5, 39.5 + 4.5 * a, "#07080f", 5.2, 1);
        label_number(-round(8 + 4 * rank), 0, px0, 39.0 + 4.5 * a, "#ff7885", 5.2, 1);
        opacity(1.0);
    }

    // Top HUD readouts in crisp dark RE4-style glass pills
    draw_pill(3.0, 2.8, 58.0, 14.4, "rgba(255,204,112,0.55)");
    label("SPEED x", 6.2, 4.8, "#c2c7de", 3.7);
    label_number(0.7 + 0.1 * rank, 1, 58.0, 4.4, GOLD, 4.4, 2);
    label("DAMAGE x", 6.2, 10.6, "#c2c7de", 3.7);
    label_number(0.6 + 0.16 * rank, 1, 58.0, 10.2, GOLD, 4.4, 2);

    // Deaths and clean wins so far.
    var deaths = 0;
    var clean = 0;
    for k in FIGHTS {
        let decided = k < i || (k == i && u >= VERDICT);
        if !decided { continue; }
        if results[k] == 2 { deaths += 1; }
        if results[k] == 0 { clean += 1; }
    }
    draw_pill(105.0, 2.8, 52.0, 14.4, if deaths > 0 { "rgba(255,93,108,0.6)" } else { "rgba(62,213,152,0.55)" });
    label("DEATHS", 108.2, 4.8, "#c2c7de", 3.7);
    label_number(deaths, 0, 154.0, 4.4, if deaths > 0 { RED } else { MOSS }, 4.4, 2);
    label("CLEAN", 108.2, 10.6, "#c2c7de", 3.7);
    label_number(clean, 0, 154.0, 10.2, MOSS, 4.4, 2);

    // ---- sleek RE4 adaptive tension rank graph ----
    grad_rect(0, 52, 160, 48, "#0a0c16", "#0e1120");
    line_w(0, 52.2, 160, 52.2, "rgba(255,202,115,0.45)", 0.8);
    // Subtle dark frame behind the plot area
    round_rect(9.0, 62.0, 144.0, 35.0, 2.0, "rgba(18,22,38,0.55)");

    for g in [1.0, 5.0, 10.0] {
        let gy = graph_y(g);
        line_w(10.0, gy, 152.0, gy, "rgba(130,145,190,0.22)", 0.55, 1.4, 2.2);
        label_number(g, 0, 7.6, gy - 1.9, "#8a91b8", 3.4, 2);
    }

    // The player's form: dotted blue curve (hidden from the game, explains results).
    for k in 95 {
        let ta = (k + 0.5) / 95.0 * LOOP;
        let tb = (k + 1.5) / 95.0 * LOOP;
        if tb >= LOOP { continue; }
        let sa = SKILL[min(floor(ta / FIGHT), FIGHTS - 1.0) as i64];
        let sb = SKILL[min(floor(tb / FIGHT), FIGHTS - 1.0) as i64];
        line_w(graph_x(ta), graph_y(1.0 + (sa - 0.25) / 0.7 * 9.0),
               graph_x(tb), graph_y(1.0 + (sb - 0.25) / 0.7 * 9.0),
               "rgba(125,172,255,0.58)", 0.85, 1.0, 1.2);
    }

    // The hidden rank curve: dim preview ahead, luminous gold with soft underglow up to now.
    let steps = 220;
    for k in steps {
        let ta = k * LOOP / steps;
        let tb = (k + 1) * LOOP / steps;
        let xa = graph_x(ta);
        let xb = graph_x(tb);
        let ya = graph_y(rank_at(ta));
        let yb = graph_y(rank_at(min(tb, LOOP - 0.001)));
        let bright = tb <= t;
        if bright {
            // Subtle warm gold area tint beneath the live rank line
            quad(xa, ya, xb, yb, xb, 96.2, xa, 96.2, "rgba(255,212,102,0.08)");
            line_w(xa, ya, xb, yb, GOLD, 1.35);
        } else {
            line_w(xa, ya, xb, yb, "rgba(255,218,131,0.24)", 0.8);
        }
    }

    // One crisp bordered dot per result, on the rank line at each verdict.
    for k in FIGHTS {
        let tk = k * FIGHT + VERDICT;
        if tk > t { continue; }
        let dx = graph_x(tk);
        let dy = graph_y(rank_at(tk));
        let col = if results[k] == 0 { MOSS } else if results[k] == 1 { SUN } else { RED };
        ell(dx, dy, 2.35, 2.35, "#090b14");
        ell(dx, dy, 1.75, 1.75, col);
        ell(dx - 0.45, dy - 0.45, 0.55, 0.55, WHITE);
    }

    // Playhead scanner line & glowing live rank marker
    let cur_x = graph_x(t);
    let cur_y = graph_y(rank_at(t));
    line_w(cur_x, 61.5, cur_x, 97.5, "rgba(243,244,255,0.38)", 0.65);
    additive(true);
    radial_glow(cur_x, cur_y, 5.2, "rgba(255,222,120,0.85)", "rgba(255,210,90,0.0)");
    additive(false);
    ell(cur_x, cur_y, 1.8, 1.8, WHITE);
    ell(cur_x, cur_y, 1.1, 1.1, GOLD);

    // Graph header pills for crisp legibility
    draw_pill(3.5, 53.6, 74.5, 7.2, "rgba(255,218,131,0.5)");
    ell(7.2, 57.2, 1.3, 1.3, GOLD);
    label("HIDDEN RANK", 10.5, 55.2, GOLD, 3.8);
    label_number(rank_at(t), 1, 75.5, 54.6, WHITE, 4.7, 2);

    draw_pill(104.0, 53.6, 52.5, 7.2, "rgba(125,172,255,0.45)");
    line_w(107.2, 57.2, 113.5, 57.2, "#8aa6ff", 1.0, 1.2, 1.0);
    label("PLAYER FORM", 154.0, 55.2, "#9bb8ff", 3.7, 2);
}
