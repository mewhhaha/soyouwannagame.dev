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

fn graph_x(t: f64) -> f64 { 8 + 144 * t / LOOP }
fn graph_y(rank: f64) -> f64 { 96 - (rank - 1) / 9 * 36 }

fn crawler(x: f64, y: f64, glow: f64) {
    ell(x + 0.8, y + 0.8, 5.6, 4.6, "rgba(0,0,0,0.35)");
    ell(x, y, 5.4, 4.6, "#d9822b");
    ell(x - 0.8, y - 0.6, 3.6, 2.8, "#ffb55e");
    ell(x - 2.4, y - 1.0, 1.3, 1.3, if glow > 0 { WHITE } else { INK });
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

    // ---- the fight ----
    rect(0, 0, 160, 52, "#10121f");
    rect(0, 52, 160, 1, LINE);
    for k in 3 { line(0, 22.0 + 10 * k, 160, 22.0 + 10 * k, "rgba(255,255,255,0.05)"); }
    // Higher rank: enemies close in faster and hit harder.
    let arrive = 1.5 - 0.07 * rank;
    let px0 = 38.0;
    let hurt_flash = if result > 0 && u > arrive && u < arrive + 0.3 { 1.0 } else { 0.0 };
    for n in 6 {
        // Three lanes, two rows. They come from the right; clean wins shoot them down first.
        let y = 22.0 + 10 * (n % 3);
        let row = n / 3;
        let start = 175.0 + 24 * row;
        let stop = 52.0 + 12 * row;
        let kill = arrive * (0.6 + 0.07 * n);
        let x = start - (start - stop) * min(u / arrive, 1.0);
        let gone = (result == 0 && u > kill) || (result == 1 && u > arrive + 0.35) || u > FIGHT - 0.15;
        if !gone { crawler(x, y, if result == 0 && u > kill - 0.1 { 1.0 } else { 0.0 }); }
        if result == 0 && u > kill - 0.12 && u < kill {
            line(px0 + 5, 32, x, y, WHITE);
        }
        let blast = if result == 0 { kill } else { arrive + 0.35 };
        if result < 2 && u > blast && u < blast + 0.3 {
            opacity(1 - (u - blast) / 0.3);
            ring(x, y, 2 + 8 * (u - blast) / 0.3, WHITE);
            opacity(1);
        }
    }
    let dead = result == 2 && u > arrive;
    if dead {
        ell(px0, 32, 4.8, 4.8, "#4a4f78");
        line(px0 - 3, 29, px0 + 3, 35, RED);
        line(px0 - 3, 35, px0 + 3, 29, RED);
    } else {
        ell(px0 + 0.8, 32.8, 5, 5, "rgba(0,0,0,0.35)");
        ell(px0, 32, 4.8, 4.8, if hurt_flash > 0 { RED } else { SKY });
        ell(px0, 32, 3.2, 3.2, if hurt_flash > 0 { "#ffb3bd" } else { "#9ec4ff" });
        ell(px0 + 3.4, 32, 1.8, 1.8, INK);
    }
    if result > 0 && u > arrive && u < arrive + 0.8 {
        let a = (u - arrive) / 0.8;
        opacity(1 - a);
        label_number(-round(8 + 4 * rank), 0, px0, 39 + 5 * a, "#ff8f9b", 5, 1);
        opacity(1);
    }

    // What the rank is doing to the fight right now.
    rect(3, 3, 60, 14, "rgba(14,15,38,0.88)");
    label("SPEED x", 6, 5, "#9aa0c8", 3.8);
    label_number(0.7 + 0.1 * rank, 1, 60, 4.7, GOLD, 4.5, 2);
    label("DAMAGE x", 6, 10.6, "#9aa0c8", 3.8);
    label_number(0.6 + 0.16 * rank, 1, 60, 10.3, GOLD, 4.5, 2);

    // Deaths and clean wins so far.
    var deaths = 0;
    var clean = 0;
    for k in FIGHTS {
        let decided = k < i || (k == i && u >= VERDICT);
        if !decided { continue; }
        if results[k] == 2 { deaths += 1; }
        if results[k] == 0 { clean += 1; }
    }
    rect(105, 3, 52, 14, "rgba(14,15,38,0.88)");
    label("DEATHS", 108, 5, "#9aa0c8", 3.8);
    label_number(deaths, 0, 154, 4.7, if deaths > 0 { RED } else { MOSS }, 4.5, 2);
    label("CLEAN", 108, 10.6, "#9aa0c8", 3.8);
    label_number(clean, 0, 154, 10.3, MOSS, 4.5, 2);

    // ---- the graph ----
    rect(0, 53, 160, 47, "#0c0d18");
    for g in [1.0, 5.0, 10.0] {
        line(8, graph_y(g), 152, graph_y(g), LINE, 1, 2);
        label_number(g, 0, 5, graph_y(g) - 2, "#6c7199", 3.5, 2);
    }
    // The player's form: the game never sees it, but it explains the results.
    for k in 95 {
        let ta = (k + 0.5) / 95.0 * LOOP;
        let tb = (k + 1.5) / 95.0 * LOOP;
        if tb >= LOOP { continue; }
        let sa = SKILL[min(floor(ta / FIGHT), FIGHTS - 1.0) as i64];
        let sb = SKILL[min(floor(tb / FIGHT), FIGHTS - 1.0) as i64];
        line(graph_x(ta), graph_y(1 + (sa - 0.25) / 0.7 * 9), graph_x(tb), graph_y(1 + (sb - 0.25) / 0.7 * 9), "rgba(130,160,255,0.45)");
    }
    // The rank: dim for what is still to come, bright up to now.
    let steps = 240;
    for k in steps {
        let ta = k * LOOP / steps;
        let tb = (k + 1) * LOOP / steps;
        let bright = tb <= t;
        let c = if bright { GOLD } else { "rgba(255,218,131,0.25)" };
        line(graph_x(ta), graph_y(rank_at(ta)), graph_x(tb), graph_y(rank_at(min(tb, LOOP - 0.001))), c);
        if bright { line(graph_x(ta), graph_y(rank_at(ta)) + 0.7, graph_x(tb), graph_y(rank_at(min(tb, LOOP - 0.001))) + 0.7, c); }
    }
    // One dot per result, on the rank line at the moment of the verdict.
    for k in FIGHTS {
        let tk = k * FIGHT + VERDICT;
        if tk > t { continue; }
        ell(graph_x(tk), graph_y(rank_at(tk)), 1.9, 1.9, if results[k] == 0 { MOSS } else if results[k] == 1 { SUN } else { RED });
    }
    line(graph_x(t), 54, graph_x(t), 98, "rgba(243,244,255,0.35)");

    label("HIDDEN RANK", 10, 55, GOLD, 4);
    label_number(rank_at(t), 1, 68, 54.5, GOLD, 5, 0);
    label("PLAYER FORM", 154, 55, "#8aa6ff", 4, 2);
}
