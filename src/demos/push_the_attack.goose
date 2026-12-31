namespace push_the_attack_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// The enemies say what they will do before you move. Each attack is stored as a direction, not as a
// target, so when you push the attacker, the attack comes along and hits something else.

let LOOP = 18.0;
let N = 8;
let S = 12.0;
let TURN = 9.0;          // one turn: aim, move, strike

struct Beetle { x: i64 = 0, y: i64 = 0, dx: i64 = 0, dy: i64 = 0, life: i64 = 2, sx: f64 = 0, sy: f64 = 0, hurt: f64 = -9, shift: f64 = -9 }
struct World {
    all: Beetle[4] = [Beetle {}; 4], mech: i64[2] = [3, 5], mx: f64 = 3, my: f64 = 5, house: i64[5] = [2; 5], hit: f64[5] = [-9.0; 5],
    clock: f64 = 0, moves: i64 = 3, struck: bool = false, punch: f64 = -9, px: i64 = 0, py: i64 = 0, face: f64 = 0, turn: i64 = 0, wet: f64 = -9, wx: f64 = 0, wy: f64 = 0,
}
var w = World {};
let HOUSES = [[1, 2], [1, 3], [4, 6], [6, 1], [6, 4]];

fn at_x(c: f64) -> f64 { return 80 + (c - 3.5) * S; }
fn at_y(r: f64) -> f64 { return 54 + (r - 3.5) * S * 0.98; }
// 0 land, 1 water, 2 rock
fn ground_at(x: i64, y: i64) -> i64 {
    if (y == 7 && x > 5) || (x == 7 && y > 5) || (x == 0 && y == 0) { return 1; }
    if (x == 3 && y == 1) || (x == 0 && y == 6) { return 2; }
    return 0;
}
fn house_at(x: i64, y: i64) -> i64 { for h, i in HOUSES { if h[0] == x && h[1] == y && w.house[i] > 0 { return i; } } return -1; }
fn beetle_at(x: i64, y: i64) -> i64 { for b, i in w.all { if b.life > 0 && b.x == x && b.y == y { return i; } } return -1; }

fn new_turn() {
    // Attackers next to things you care about: tile, direction and life.
    let set = [[[2, 2, -1, 0, 2], [5, 4, 1, 0, 2], [5, 6, -1, 0, 2], [1, 1, 0, 1, 1]], [[1, 4, 0, -1, 2], [6, 5, 0, -1, 2], [3, 6, 1, 0, 2], [0, 7, 0, 0, 0]]];
    for i in 4 {
        let s = set[w.turn % 2][i];
        w.all[i] = Beetle { x: s[0], y: s[1], dx: s[2], dy: s[3], life: s[4], sx: s[0], sy: s[1], .. };
    }
    w.clock = 0; w.moves = 3; w.struck = false;
    w.mech = [3, 4];
}
fn start() { w = World {}; new_turn(); }

fn hurt_at(x: i64, y: i64) {
    let now = sim_time();
    let h = house_at(x, y);
    if h >= 0 { w.house[h] -= 1; w.hit[h] = now; }
    let b = beetle_at(x, y);
    if b >= 0 { w.all[b].life -= 1; w.all[b].hurt = now; }
}

fn push_beetle(i: i64, dx: i64, dy: i64, turns: bool) {
    var b .= w.all[i];
    let nx = b.x + dx;
    let ny = b.y + dy;
    b.shift = sim_time();
    // Something in the way: nobody moves, and both get hurt.
    if nx < 0 || ny < 0 || nx >= N || ny >= N || ground_at(nx, ny) == 2 || house_at(nx, ny) >= 0 || beetle_at(nx, ny) >= 0 {
        b.life -= 1; b.hurt = sim_time();
        hurt_at(nx, ny);
        return;
    }
    if !turns {
        // Without the trick, an attack is glued to the tile it was aimed at.
        b.dx -= dx; b.dy -= dy;
    }
    b.x = nx; b.y = ny;
    if ground_at(nx, ny) == 1 { b.life = 0; w.wet = sim_time(); w.wx = at_x(nx); w.wy = at_y(ny); }
}

fn step(ctrl: Pad, was: Input, turns: bool) {
    let now = sim_time();
    w.clock += STEP;
    w.mx += clamp(w.mech[0] - w.mx, -7 * STEP, 7 * STEP);
    w.my += clamp(w.mech[1] - w.my, -7 * STEP, 7 * STEP);
    for &b in w.all { b.sx += clamp(b.x - b.sx, -8 * STEP, 8 * STEP); b.sy += clamp(b.y - b.sy, -8 * STEP, 8 * STEP); }
    if w.struck {
        if w.clock > 2.4 { w.turn += 1; new_turn(); }
        return;
    }
    let tx = if ctrl.x != was.x { ctrl.x as i64 } else { 0 };
    let ty = if ctrl.y != was.y && tx == 0 { ctrl.y as i64 } else { 0 };
    if tx != 0 || ty != 0 {
        let nx = w.mech[0] + tx;
        let ny = w.mech[1] + ty;
        w.face = atan2(ty * 1.0, tx * 1.0);
        let b = beetle_at(nx, ny);
        // Walking into a beetle punches it one tile away.
        if b >= 0 { if w.moves > 0 { w.moves -= 1; w.punch = now; w.px = tx; w.py = ty; push_beetle(b, tx, ty, turns); } }
        else if nx >= 0 && ny >= 0 && nx < N && ny < N && ground_at(nx, ny) == 0 && house_at(nx, ny) < 0 { w.mech = [nx, ny]; }
    }
    // The end of the turn: everybody strikes where they point now.
    if ctrl.action_pressed || ctrl.jump_pressed || w.clock > (if playing() { 40.0 } else { TURN - 2.45 }) {
        w.struck = true; w.clock = 0;
        // One after the other, so a beetle that falls first never strikes.
        for i in 4 { let b = w.all[i]; if b.life > 0 { hurt_at(b.x + b.dx, b.y + b.dy); } }
    }
}

let ORDERS = [[1.20, -1, 0], [1.68, 0, -1], [2.16, 0, -1], [2.64, 0, 1], [3.12, 1, 0], [3.60, 1, 0], [4.08, 0, 1], [4.56, 1, 0], [5.04, 0, -1], [5.52, 0, 1], [10.20, -1, 0], [10.68, -1, 0], [11.16, 1, 0], [11.64, 0, 1], [12.12, 0, 1], [12.60, 1, 0], [13.08, 1, 0], [13.56, 1, 0]];
fn pilot(t: f64) -> Input {
    for o in ORDERS { if t >= o[0] && t < o[0] + 0.12 { return Input { x: o[1], y: o[2] }; } }
    return Input {};
}

fn beetle3(b: Beetle, t: f64, strike: f64, seed: f64) {
    let a = atan2(b.dy * 1.0, b.dx * 1.0);
    let jab = max(0.0, 1 - abs(strike - 0.15) / 0.15) * 4;
    push3(at_x(b.sx) + jab * cos(a), at_y(b.sy) + jab * sin(a), 1, a);
    let c = if t - b.hurt < 0.12 && b.hurt > 0 { "#ffffff" } else { "#d6455a" };
    for k in 6 { let s = (k % 2) * 2 - 1.0; let x = (k / 2) * 2.6 - 2.6; rod3(x, s * 2, 2.6, x + 0.6 * sin(t * 6 + k + seed), s * 4.8, 0.2, 0.5, "#4a2338"); }
    shape3(BALL, -0.6, 0, 3.4, 8.6, 6.6, 5.4, c, METAL);
    rod3(-4, 0, 5.6, 2.4, 0, 5.4, 0.3, "#7a2340");
    shape3(BALL, 4, 0, 2.8, 4, 4.4, 3.6, "#5a2a48");
    for k in 2 { let s = k * 2 - 1.0; rod3(5.4, s * 1.2, 2.6, 8, s * 0.4, 2.8, 0.6, "#fff0d0"); shape3(BALL, 5.2, s * 1.3, 4, 1.2, 1.2, 1.2, "#ffe45c", NEON); }
    pop3();
}

export "push-the-attack" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let turns = toggle("turns");
    let shown = toggle("intent");
    let steps, reset = advance(time, dt, LOOP);
    if reset { start(); }
    for i in steps { let was = clock.prev; step(tick(pilot(sim_time())), was, turns); }
    let t = sim_time();
    scene3(t, PI / 4 - 0.12, 0.88, 0.92, "#233a5e", "#3f6b88", 80, 54, 0, 460);
    shape3(BLOCK, 80, 50, -14, 700, 700, 6, "#2f7fa8", WAVES);
    shape3(BLOCK, 80, 54, -6, N * S, N * S, 11, "#8a6a4e", GRAIN);
    for i in N * N {
        let x = i % N;
        let y = i / N;
        let g = ground_at(x, y);
        if g == 1 { shape3(CUBE, at_x(x), at_y(y), -0.2, S, S, 1, "#3fa8d8", WAVES); continue; }
        shape3(BLOCK, at_x(x), at_y(y), 0, S - 0.3, S - 0.4, 2, if (x + y) % 2 == 0 { "#a6cf7a" } else { "#99c46e" }, GRAIN);
        if g == 2 { shape3(ROCK, at_x(x), at_y(y), 4, 10, 10, 11, "#9a94a4", GRAIN, 1); shape3(ROCK, at_x(x) + 2, at_y(y) + 2, 3, 7, 7, 6, "#aea8b8", GRAIN, 2); }
    }
    for h, i in HOUSES {
        let x = at_x(h[0]);
        let y = at_y(h[1]);
        if w.house[i] <= 0 {
            for k in 6 { shape3(ROCK, x + 3 * cos(k * 1.1), y + 3 * sin(k * 1.1), 1.6, 3.4, 3, 3, "#8c8494", GRAIN, k); }
            burst3(x, y, 5, (t - w.hit[i]) / 0.8, 20, "#ff9a4d", 16);
            continue;
        }
        let shake = if t - w.hit[i] < 0.3 { sin(t * 70) } else { 0.0 };
        push3(x + shake, y, 1, PI / 4 * 0);
        shape3(BLOCK, -1.8, -1, 6, 5, 6, 11, "#f2efe6"); shape3(BLOCK, 2.6, 1, 4, 4.4, 6.4, 7, "#e2dccd");
        shape3(BLOCK, -1.8, -1, 11.8, 5.6, 6.6, 0.9, "#4f8fd8"); shape3(BLOCK, 2.6, 1, 7.8, 5, 7, 0.8, "#e8a13c");
        for k in 6 { shape3(CUBE, -3 + (k % 2) * 2.2, 2.1, 3.4 + (k / 2) * 2.8, 1.2, 0.4, 1.6, "#ffd98a", NEON); }
        pop3();
        if w.house[i] == 1 { for k in 3 { let u = (t * 0.6 + k / 3.0) % 1; shape3(ROCK, x + 2 * sin(k * 2.0), y, 12 + 14 * u, 4 * (1 - u) + 1, 4 * (1 - u) + 1, 4 * (1 - u) + 1, "#6a6474"); } }
    }
    let strike = if w.struck { w.clock } else { 9.0 };
    for b, i in w.all {
        if b.life <= 0 { burst3(at_x(b.sx), at_y(b.sy), 4, (t - b.hurt) / 0.5, 14, "#ff8d98", 10); continue; }
        beetle3(b, t, strike, i);
        let tx = b.x + b.dx;
        let ty = b.y + b.dy;
        if shown && !w.struck && tx >= 0 && ty >= 0 && tx < N && ty < N {
            // The mark on the tile that will be hit.
            let bad = house_at(tx, ty) >= 0;
            let c = if bad { "#ff3b4a" } else { "#ffc53d" };
            for e in 4 { let a = e * PI / 2; shape3(CUBE, at_x(tx) + S * 0.42 * cos(a), at_y(ty) + S * 0.42 * sin(a), 1.7, 1.1, S * 0.86, 0.8, c, NEON, a); }
            arrow3(at_x(b.sx) + b.dx * 5, at_y(b.sy) + b.dy * 5, at_x(tx), at_y(ty), 2.2, 1.5, c);
        }
        if w.struck && strike > 0.1 && strike < 0.6 { burst3(at_x(tx), at_y(ty), 4, (strike - 0.1) / 0.5, 12, "#ffd98a", 9); }
    }
    if t - w.wet < 0.7 { burst3(w.wx, w.wy, 0, (t - w.wet) / 0.7, 14, "#aee8ff", 14); }
    // The mech.
    let jab = max(0.0, 1 - abs(t - w.punch - 0.08) / 0.1);
    let going = hypot(w.mech[0] - w.mx, w.mech[1] - w.my) > 0.02;
    push3(at_x(w.mx) + jab * 4 * w.px, at_y(w.my) + jab * 4 * w.py, 1, w.face, 0, 0, 0.92);
    for k in 2 {
        let s = k * 2 - 1.0;
        let sw = if going { sin(t * 16 + k * PI) * 1.6 } else { 0.0 };
        rod3(0, s * 2.4, 6, sw, s * 3, 1.4, 1.1, "#39426e", METAL);
        shape3(BLOCK, sw + 0.6, s * 3, 0.9, 4, 2.6, 1.8, "#4f5d92", METAL);
        rod3(0, s * 4.4, 10, 3 + jab * 5, s * 4.6, 7.4, 1.2, "#4f5d92", METAL);
        shape3(ROUND, 4.4 + jab * 5, s * 4.6, 7.4, 3.8, 3, 3, "#ffc53d");
    }
    shape3(ROUND, 0, 0, 9.4, 6.4, 8, 6.4, "#3f86ff");
    shape3(ROUND, 1, 0, 12, 5, 5, 3.4, "#dff4ff", METAL);
    shape3(BLOCK, 3.2, 0, 11.8, 1, 3.4, 1.4, "#5fe0ff", NEON);
    for k in 2 { shape3(DRUM, -3.4, k * 3.6 - 1.8, 10, 2, 2, 6, "#ff7a4a", METAL); }
    pop3();
    finish3();
    var standing = 0;
    for h in w.house { standing += h; }
    counter("CITY", standing, 4, 3, 30, if standing < 10 { "#ff8d98" } else { "#7df7a8" });
    counter("PUNCHES", w.moves, 122, 3, 34);
    plate(if w.struck { "THEY STRIKE" } else { "YOUR TURN" }, 56, 3, 48, if w.struck { "#ff8d98" } else { "#8fe8ff" });
}
