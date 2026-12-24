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
fn graph_y(rank: f64) -> f64 { 94.5 - (rank - 1.0) / 9.0 * 22.0 }

// ---- drawing ----

// A village at dusk, lit by lanterns. The lanes run left to right.
fn lane_y(lane: i64) -> f64 { (lane - 1.0) * 14 }

fn pumpkin(x: f64, y: f64, d: f64, lit: bool) {
    for k in 3 { shape3(BALL, x + (k - 1.0) * d * 0.24, y, d * 0.42, d * 0.66, d * 0.86, d * 0.84, if k == 1 { "#ff9a3c" } else { "#f5842a" }); }
    rod3(x, y, d * 0.8, x + 0.4, y, d * 1.05, 0.5, "#5b8f3c");
    if lit {
        for s in 2 { shape3(GEM, x + (s - 0.5) * d * 0.36, y + d * 0.42, d * 0.5, d * 0.2, 0.6, d * 0.22, "#fff08a", NEON); }
        shape3(ROUND, x, y + d * 0.43, d * 0.24, d * 0.44, 0.6, d * 0.13, "#fff08a", NEON);
    }
}

fn lantern(x: f64, y: f64) {
    rod3(x, y, 0, x, y, 20, 0.8, "#6a4a4a");
    rod3(x, y, 19.4, x + 5, y, 19.4, 0.6, "#6a4a4a");
    shape3(ROUND, x + 5, y, 15.4, 3.6, 3.6, 5, "#ffd66b", NEON);
    shape3(CONE, x + 5, y, 19, 5, 5, 2.4, "#4a3546");
    light3(x + 5, y + 2, 13, 44);
}

fn village() {
    shape3(BLOCK, 80, 0, -3, 380, 240, 6, "#a8885c", GRAIN);
    // Cobbles down the street, and grass either side.
    for i in 60 {
        let x = 3 + (i % 15) * 11.6 + (i / 15 % 2) * 5;
        shape3(ROUND, x, -21 + (i / 15) * 14.0, -0.3, 9 + 2 * scenic_seed(i), 8, 1.6, if i % 3 == 0 { "#c9b8c4" } else { "#b5a4b4" }, GRAIN);
    }
    shape3(BLOCK, 80, -60, -2.6, 380, 58, 6, "#8f9a4a", GRAIN);
    lodge3(18, -52, 0.4, 2.3, "#c24f3c");
    lodge3(66, -58, 0.4, 2, "#7a5ab8");
    lodge3(142, -54, 0.4, 2.4, "#c2703c");
    for i in 12 {
        // A crooked fence.
        let x = -6 + i * 15.6;
        if i == 3 || i == 7 { continue; }
        for k in 2 { rod3(x, -33, 3 + k * 3.4, x + 12, -33, 3.4 + k * 3.2, 0.7, "#8a6248"); }
        for k in 2 { shape3(BLOCK, x + 2 + k * 8, -32.6, 4, 2, 1.4, 9 + 2 * scenic_seed(i + k), "#9a7052", 0, 0, 0, 0.12 * (scenic_seed(i * 3 + k) - 0.5)); }
    }
    for i in 5 {
        // Bare trees with crooked arms.
        let x = [42.0, 94.0, 112.0, 172.0, -14.0][i];
        rod3(x, -66, 0, x + 2, -66, 30, 1.8, "#5b3f52");
        for k in 4 { rod3(x + 1 + k * 0.2, -66, 13 + k * 4.6, x + (if k % 2 == 0 { -10.0 } else { 12.0 }), -65, 22 + k * 5, 0.8, "#5b3f52"); }
        for k in 5 { shape3(ROCK, x + 12 * cos(k * 1.9), -64, 27 + 9 * sin(k * 1.9), 6, 5, 4, if k % 2 == 0 { "#ff8f3c" } else { "#ffbe4a" }); }
    }
    lantern(6, -27);
    lantern(56, -30);
    lantern(112, -30);
    pumpkin(26, -26, 8, true);
    pumpkin(35, -28, 6, false);
    pumpkin(99, -28, 8, true);
    pumpkin(150, -27, 7, true);
}

// An angry villager with a straw hat. High ranks make them redder in the eye and quicker on their feet.
fn villager(x: f64, y: f64, phase: f64, flash: bool, rank: f64, n: i64) {
    push3(x, y, 0, PI - 0.6, 0.10 + rank * 0.02, 0.05 * sin(phase), 1.1);
    let coat = if flash { "#ffffff" } else { ["#6f8f4c", "#8a6bb0", "#b0744c"][n % 3] };
    let skin = if flash { "#ffffff" } else { "#a9d18a" };
    let stride = sin(phase);
    for s in 2 {
        let side = s * 2 - 1.0;
        rod3(0, side * 1.6, 5, side * stride * 2.6, side * 1.8, 0.8, 1.2, "#4d3a56");
        shape3(ROUND, side * stride * 2.6 + 0.6, side * 1.8, 0.8, 3.8, 2.6, 1.8, "#35263c");
        rod3(0.6, side * 3.2, 8.6, 5.6, side * 2.8, 8.4 + stride * side, 1.05, coat);
        shape3(BALL, 6, side * 2.8, 8.4 + stride * side, 2.3, 2.3, 2.3, skin);
    }
    shape3(ROUND, 0, 0, 7, 5.4, 6.8, 7.4, coat);
    shape3(BALL, 1.2, 0, 13, 6.8, 6.6, 6.8, skin);
    for s in 2 { shape3(BALL, 4.2, s * 2.8 - 1.4, 13.4, 1, 1.6, 1.7, if rank >= 7 { "#ff3a2f" } else { "#ffd23c" }, NEON); }
    shape3(ROUND, 4.2, 0, 11, 1, 3, 0.9, "#4a2440");
    shape3(DRUM, 0.8, 0, 16.2, 9, 9, 0.8, "#ffd98a");
    shape3(DRUM, 0.8, 0, 17.4, 5.6, 5.6, 2.8, "#f2c266");
    if n % 2 == 0 {
        // A pitchfork.
        rod3(6, -2.8, 4, 7, -2.8, 18, 0.5, "#b07a4c");
        for k in 3 { rod3(7, -4.2 + k * 1.4, 18, 7.4, -4.2 + k * 1.4, 21.5, 0.35, "#dfe6f5", METAL); }
        rod3(7, -4.2, 18, 7, -1.4, 18, 0.4, "#dfe6f5", METAL);
    } else {
        // A torch.
        rod3(6, -2.8, 6, 7.4, -2.8, 13, 0.6, "#8a5a3c");
        shape3(ROCK, 7.8, -2.8, 15 + sin(phase * 3) * 0.4, 3.4, 3.4, 4.4, "#ff9a2f", NEON, phase);
    }
    pop3();
}

fn survivor(dead: bool, hurt: bool, firing: bool, ax: f64, ay: f64, t: f64) {
    let aim = atan2(ay, ax - 36);
    if dead {
        push3(34, 0, 3, 0.4, 0, -PI / 2, 1.2);
        scout3(0, "#ff5f6c", "#ffd9b0", true);
        pop3();
        return;
    }
    push3(36, 0, 0, aim, 0, if hurt { -0.35 } else { 0.0 }, 1.2);
    scout3(0, if hurt { "#ff4a5c" } else { "#3f7fe0" }, if hurt { "#ffb0b8" } else { "#ffd9b0" }, true);
    // Swept hair and a pistol.
    shape3(ROUND, -0.8, 0, 14.6, 8, 8.6, 3, "#8a5a3c");
    shape3(ROUND, 5.6, 0, 6.8, 5, 1.4, 1.6, "#dfe6f5", METAL);
    pop3();
    let gx = 36 + 10 * cos(aim);
    let gy = 10 * sin(aim);
    rod3(gx, gy, 8.2, ax, ay, 9, if firing { 0.6 } else { 0.22 }, if firing { "#fff3b0" } else { "#ff3a50" }, NEON);
    if firing { for k in 6 { shape3(GEM, gx + 2.4 * cos(aim), gy, 8.2, 2.4, 2.4, 9, "#ffe27a", NEON, 0, 0, k * 0.524); } }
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

    scene3(time, 0, 0.5, 1.06, "#2c2a72", "#ff9a6a", 80, 24, 6, 420);
    village();

    // Higher rank: enemies close in faster and hit harder.
    let arrive = 1.5 - 0.07 * rank;
    let hurt = result > 0 && u > arrive && u < arrive + 0.3;
    let dead = result == 2 && u > arrive;

    var firing = false;
    var ax = 150.0;
    var ay = 0.0;
    var nearest = 999.0;
    for n in 6 {
        let y = lane_y(n % 3);
        let row = n / 3;
        let start = 175.0 + 24.0 * row;
        let stop = 52.0 + 12.0 * row;
        // A clean fight drops them one by one before they arrive.
        let kill = arrive * (0.6 + 0.07 * n);
        let x = start - (start - stop) * min(u / arrive, 1.0);
        let gone = (result == 0 && u > kill) || (result == 1 && u > arrive + 0.35) || u > FIGHT - 0.15;
        let flash = result == 0 && u > kill - 0.12 && u < kill;
        if flash {
            firing = true;
            ax = x - 2;
            ay = y;
        } else if !gone && !firing && x < nearest {
            nearest = x;
            ax = x - 2;
            ay = y;
        }
        if !gone { villager(x, y, time * (5.5 + rank * 0.7) + n * 1.7, flash, rank, n); }
        let blast = if result == 0 { kill } else { arrive + 0.35 };
        if result < 2 && u > blast && u < blast + 0.35 {
            // Beaten villagers leave a puff and their hat.
            let b = (u - blast) / 0.35;
            for k in 8 {
                let d = 5 * (1 - b);
                shape3(ROCK, x + 10 * b * cos(k * 0.785), y + 8 * b * sin(k * 0.785), 8 + 7 * b, d, d, d, if k % 2 == 0 { "#fff0d8" } else { "#c9a8e8" });
            }
            shape3(DRUM, x + 4 * b, y, 15 + 20 * b, 11 * (1 - b), 11 * (1 - b), 1, "#ffd98a", 0, 0, b * 5);
        }
    }
    survivor(dead, hurt, firing, ax, ay, time);
    finish3();

    if result > 0 && u > arrive && u < arrive + 0.8 {
        let a = (u - arrive) / 0.8;
        opacity(min(1.0, 2.4 - 2.4 * a));
        round_rect(24, 14 - 5 * a, 24, 8, 3, "rgba(178,24,52,0.95)");
        label_number(-round(8 + 4 * rank), 0, 36, 15.6 - 5 * a, WHITE, 5.4, 1);
        opacity(1.0);
    }

    // What the rank does to the enemies.
    round_rect(56, 3, 100, 9, 3, "rgba(30,20,66,0.90)");
    label("ENEMY SPEED x", 59.5, 5.6, "#d6c6ff", 3.6);
    label_number(0.7 + 0.1 * rank, 1, 103, 5.2, "#ffe27a", 4.6, 2);
    label("DAMAGE x", 110, 5.6, "#d6c6ff", 3.6);
    label_number(0.6 + 0.16 * rank, 1, 152, 5.2, "#ffe27a", 4.6, 2);

    // Deaths and clean wins so far.
    var deaths = 0;
    var clean = 0;
    for k in FIGHTS {
        let decided = k < i || (k == i && u >= VERDICT);
        if !decided { continue; }
        if results[k] == 2 { deaths += 1; }
        if results[k] == 0 { clean += 1; }
    }

    // The part the player never sees.
    round_rect(3, 61, 154, 37, 4, "rgba(26,18,62,0.95)");
    ell(8.6, 66, 1.6, 1.6, "#ffd23c");
    label("HIDDEN RANK", 12, 64.3, "#ffe27a", 3.7);
    label_number(rank_at(t), 1, 53, 63.7, WHITE, 5, 2);
    line_w(58, 66, 64, 66, "#8fb4ff", 1.2, 1.4, 1.2);
    label("FORM", 66, 64.3, "#a9c5ff", 3.7);
    label("CLEAN", 86, 64.3, "#7dffc0", 3.7);
    label_number(clean, 0, 111, 63.7, WHITE, 5, 2);
    label("DEATHS", 119, 64.3, "#ff9aa8", 3.7);
    label_number(deaths, 0, 149, 63.7, WHITE, 5, 2);

    // A bar under each fight: how high the rank stood.
    for k in FIGHTS {
        let x = graph_x(k * FIGHT);
        let y = graph_y(ranks[k]);
        let on = k == i;
        round_rect(x + 0.4, y, 6.3, 96 - y, 1, if on { "rgba(255,210,60,0.42)" } else if k < i { "rgba(255,210,60,0.18)" } else { "rgba(160,140,240,0.12)" });
    }
    // The player's form, which the game never reads.
    for k in FIGHTS {
        let ya = graph_y(1.0 + (SKILL[k] - 0.25) / 0.7 * 9.0);
        line_w(graph_x(k * FIGHT), ya, graph_x((k + 1) * FIGHT), ya, "#8fb4ff", 0.9, 1.4, 1.2);
    }
    // The rank: bright up to now, dim ahead.
    let steps = 160;
    for k in steps {
        let ta = k * LOOP / steps;
        let tb = (k + 1) * LOOP / steps;
        let past = tb <= t;
        line_w(graph_x(ta), graph_y(rank_at(ta)), graph_x(tb), graph_y(rank_at(min(tb, LOOP - 0.001))), if past { "#ffd23c" } else { "rgba(255,226,140,0.30)" }, if past { 1.5 } else { 0.8 });
    }
    // One dot per result: green clean, orange hurt, red dead.
    for k in FIGHTS {
        let tk = k * FIGHT + VERDICT;
        if tk > t { continue; }
        let dx = graph_x(tk);
        let dy = graph_y(rank_at(tk));
        ell(dx, dy, 2.3, 2.3, "#1a123e");
        ell(dx, dy, 1.7, 1.7, if results[k] == 0 { "#5dffb0" } else if results[k] == 1 { "#ffa03c" } else { "#ff4a60" });
    }
    let cx = graph_x(t);
    let cy = graph_y(rank_at(t));
    ell(cx, cy, 2.2, 2.2, WHITE);
    ell(cx, cy, 1.3, 1.3, "#ffb01f");
}
