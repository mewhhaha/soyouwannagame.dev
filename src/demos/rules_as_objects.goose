namespace rules_as_objects_lesson;
import stage;
import kit;
import std;
import math;

// The rules are words lying on the board. After every move the game scans each row and column
// for NOUN IS PROPERTY and rebuilds its rule table, so pushing a word changes what the world does.

let COLS = 11;
let ROWS = 8;
let CELL = 10.0;
let OX = 0.0;
let OY = 0.0;
let LOOP = 300.0;

// Things on the board. Words are the kind 3; their `word` says which one.
let K_NEWT = 0;
let K_STONE = 1;
let K_STAR = 2;
let K_WORD = 3;

// Words: three nouns, IS, and four properties.
let IS = 3;
let ME = 4;      // you steer it
let SOLID = 5;   // nothing walks into it
let LOOSE = 6;   // it can be pushed
let HOME = 7;    // touching it wins
let WORD_NAMES = ["NEWT", "STONE", "STAR", "IS", "ME", "SOLID", "LOOSE", "HOME"];
let WORD_COLOURS = ["#3fd68f", "#a9b8d6", "#ffcf3f", "#ffffff", "#ff8b3d", "#ff8b3d", "#ff8b3d", "#ff8b3d"];

struct Thing {
    kind: i64 = 0, x: i64 = 0, y: i64 = 0, word: i64 = 0,
    // Where it is drawn. These two glide after x and y, and no rule ever reads them.
    sx: f64 = 0, sy: f64 = 0,
}

struct Level {
    things: Thing[40] = [Thing {}; 40],
    n: i64 = 0,
    // The rule table: for each noun, which properties it has now (one bit per property).
    props: i64[3] = [0; 3],
    // Rules found by the last scan: noun, then property, three numbers for each.
    rules: i64[24] = [0; 24],
    rule_count: i64 = 0,
    // Which words are part of a rule right now, by cell.
    lit: i64[88] = [0; 88],
    time: f64 = 0, next: i64 = 0, won: f64 = -1,
    // For the picture: which way the newt faces, how far it has walked, how solid stone looks,
    // and how brightly each word glows.
    angle: f64 = 0, aim: f64 = 0, walk: f64 = 0, hard: f64 = 1, glow: f64[88] = [0.0; 88],
    dx: i64 = 0, dy: i64 = 0, repeat: f64 = 0,
}
var lv = Level {};

fn has(noun: i64, property: i64) -> bool {
    return (lv.props[noun] / (1 << (property - ME))) % 2 == 1;
}

fn add(kind: i64, x: i64, y: i64, word: i64 = 0) {
    lv.things[lv.n] = Thing { kind: kind, x: x, y: y, word: word, sx: x as f64, sy: y as f64 };
    lv.n += 1;
}

// Scan every row (left to right) and column (top to bottom) for NOUN IS PROPERTY.
fn scan_rules() {
    var words = [-1; 88];
    for i in lv.n {
        let t = lv.things[i];
        if t.kind == K_WORD { words[t.y * COLS + t.x] = t.word; }
    }
    for i in 3 { lv.props[i] = 0; }
    for i in 88 { lv.lit[i] = 0; }
    lv.rule_count = 0;
    for d in 2 {
        let stride = if d == 0 { 1 } else { COLS };
        for y in ROWS {
            for x in COLS {
                let reach = if d == 0 { x + 2 < COLS } else { y + 2 < ROWS };
                if reach {
                    let at = y * COLS + x;
                    let noun = words[at];
                    let verb = words[at + stride];
                    let prop = words[at + 2 * stride];
                    if noun >= 0 && noun < 3 && verb == IS && prop >= ME {
                        lv.props[noun] = lv.props[noun] | (1 << (prop - ME));
                        lv.rules[lv.rule_count * 2] = noun;
                        lv.rules[lv.rule_count * 2 + 1] = prop;
                        lv.rule_count += 1;
                        for k in 3 { lv.lit[at + k * stride] = 1; }
                    }
                }
            }
        }
    }
}

fn load_level() {
    lv = Level {};
    // The rules: NEWT IS ME across the top, STONE IS SOLID in the middle, STAR IS HOME top right.
    add(K_WORD, 1, 0, 0); add(K_WORD, 2, 0, IS); add(K_WORD, 3, 0, ME);
    add(K_WORD, 2, 2, 1); add(K_WORD, 3, 2, IS); add(K_WORD, 4, 2, SOLID);
    add(K_WORD, 8, 0, 2); add(K_WORD, 9, 0, IS); add(K_WORD, 10, 0, HOME);
    add(K_WORD, 3, 5, LOOSE);
    for y in ROWS { add(K_STONE, 6, y); }
    add(K_STAR, 8, 4);
    add(K_NEWT, 1, 4);
    scan_rules();
}

fn pushable(t: Thing) -> bool { t.kind == K_WORD || (t.kind < 3 && has(t.kind, LOOSE)) }
fn solid(t: Thing) -> bool { t.kind < 3 && has(t.kind, SOLID) }

// Can something move into this cell? Pushable things ahead must be able to move on in turn.
recursive fn open(x: i64, y: i64, dx: i64, dy: i64) -> bool {
    if x < 0 || y < 0 || x >= COLS || y >= ROWS { return false; }
    for k in lv.n {
        let t = lv.things[k];
        if t.x == x && t.y == y {
            if pushable(t) {
                if !open(x + dx, y + dy, dx, dy) { return false; }
            } else if solid(t) {
                return false;
            }
        }
    }
    return true;
}

// Push everything pushable in this cell one step on, the far end of the line first.
recursive fn shove(x: i64, y: i64, dx: i64, dy: i64) {
    for k in lv.n {
        let t = lv.things[k];
        if t.x == x && t.y == y && pushable(t) {
            shove(x + dx, y + dy, dx, dy);
            lv.things[k].x = t.x + dx;
            lv.things[k].y = t.y + dy;
        }
    }
}

// One turn: everything that is ME steps once, pushing what it can.
fn move_me(dx: i64, dy: i64) {
    for k in lv.n {
        let t = lv.things[k];
        if t.kind < 3 && has(t.kind, ME) {
            if open(t.x + dx, t.y + dy, dx, dy) {
                shove(t.x + dx, t.y + dy, dx, dy);
                lv.things[k].x = t.x + dx;
                lv.things[k].y = t.y + dy;
            }
        }
    }
    lv.aim = atan2(dy as f64, dx as f64);
}

fn check_win() {
    for k in lv.n {
        let m = lv.things[k];
        if m.kind < 3 && has(m.kind, ME) {
            for j in lv.n {
                let h = lv.things[j];
                if j != k && h.kind < 3 && has(h.kind, HOME) && h.x == m.x && h.y == m.y && lv.won < 0 {
                    lv.won = 0;
                }
            }
        }
    }
}

fn turn(dx: i64, dy: i64, live: bool) {
    move_me(dx, dy);
    // The whole trick: read the rules again from the words as they now lie.
    if live { scan_rules(); }
    check_win();
}

// Right, left, up, down: the autopilot's moves. Push SOLID out of its row, then walk through the wall.
let MOVES = [0, 0, 0, 2, 2, 0, 0, 0, 0, 3, 3];
let DX = [1, -1, 0, 0];
let DY = [0, 0, -1, 1];

// Move the picture a little closer to the board.
fn glide() {
    let k = 0.11;
    for i in lv.n {
        let t = lv.things[i];
        let dx = t.x - t.sx;
        let dy = t.y - t.sy;
        lv.things[i].sx = t.sx + dx * k;
        lv.things[i].sy = t.sy + dy * k;
        if t.kind == K_NEWT { lv.walk += k * hypot(dx, dy); }
    }
    var turn = (lv.aim - lv.angle) % TAU;
    if turn > PI { turn -= TAU; }
    if turn < -PI { turn += TAU; }
    lv.angle += turn * 0.12;
    let hard = if has(K_STONE, SOLID) || has(K_STONE, LOOSE) { 1.0 } else { 0.0 };
    lv.hard += (hard - lv.hard) * 0.05;
    for i in 88 { lv.glow[i] = lv.glow[i] + (lv.lit[i] - lv.glow[i]) * 0.08; }
}
let TAU = 6.2831853;

fn step(ctrl: Pad, live: bool, pace: f64) {
    lv.time += STEP;
    if lv.won >= 0 { lv.won += STEP; }
    glide();
    if playing() {
        if ctrl.jump_pressed || ctrl.action_pressed { load_level(); return; }
        let dx = if ctrl.x > 0.5 { 1 } else if ctrl.x < -0.5 { -1 } else { 0 };
        let dy = if ctrl.y > 0.5 { 1 } else if ctrl.y < -0.5 { -1 } else { 0 };
        let changed = dx != lv.dx || dy != lv.dy;
        lv.dx = dx;
        lv.dy = dy;
        lv.repeat -= STEP;
        if (dx != 0 || dy != 0) && (changed || lv.repeat <= 0) && lv.won < 0 {
            turn(dx, if dx != 0 { 0 } else { dy }, live);
            lv.repeat = 0.2;
        }
    } else if lv.next < 11 && lv.time >= 0.9 + lv.next * pace {
        let m = MOVES[lv.next];
        turn(DX[m], DY[m], live);
        lv.next += 1;
    }
    // After a win, or once the script has run out, start over.
    if lv.won > 1.8 || (!playing() && lv.time > 0.9 + 11 * pace + 2.0) { load_level(); }
}

// ---- the picture ----
fn mid(v: f64) -> f64 { (v + 0.5) * CELL }

fn newt(x: f64, y: f64, time: f64, me: bool) {
    let stride = lv.walk * 9;
    let joy = if lv.won >= 0 { abs(sin(lv.won * 9)) * 6 * max(0.0, 1 - lv.won / 1.8) } else { 0.0 };
    if me {
        hoop3(x, y, 0.5, 5.6 + 0.3 * sin(time * 4), 0.3, "#eafff4", NEON);
    }
    push3(x, y, joy, lv.angle, 0, 0.05 * sin(stride), 1.12);
    // Four feet on opposite beats, then the tail, body and head from back to front.
    for j in 4 {
        let side = j % 2 * 2 - 1;
        let front = j / 2 * 2 - 1;
        let beat = sin(stride + side * front * 1.57);
        rod3(front * 1.7, side * 1.2, 1.8, front * 2 + beat, side * 2.9, 0.6, 0.6, "#25a870");
        shape3(BALL, front * 2.2 + beat, side * 3.1, 0.5, 2, 1.5, 0.9, "#ff9446");
    }
    for j in 7 {
        let u = j / 6.0;
        let sway = sin(time * 3 + stride - u * 2.4) * u * 1.7;
        let w = 2.7 * (1 - u * 0.75);
        shape3(BALL, -2.2 - u * 4.0, sway, 1.9 + u * u * 1.2, w, w, w, "#2fc381");
        if j < 5 { shape3(CONE, -2.2 - u * 4.0, sway, 2.9 + w * 0.3, 0.9, 0.9, 1.5, "#ff8f3d"); }
    }
    shape3(BALL, 0, 0, 2.1, 7, 4.3, 3.7, "#34d08b");
    shape3(BALL, 0.3, 0, 1.6, 6.2, 3.9, 3, "#ffb066");
    for j in 4 { shape3(CONE, 1.8 - j * 1.35, 0, 4.2, 1.2, 0.8, 1.9, "#ff8f3d"); }
    for j in 5 { shape3(BALL, 1.5 - j * 0.9, (j % 2 * 2 - 1) * 1.45, 3.1, 0.9, 0.7, 0.6, "#147a55"); }
    push3(3.7, 0, 3.4 + 0.15 * sin(time * 2.6));
    shape3(BALL, 0, 0, 0, 4.4, 4.5, 3.3, "#3fe09a");
    shape3(BALL, 0.5, 0, -0.7, 3.9, 4.0, 2, "#ffb066");
    let open = if time % 3.1 > 2.96 { 0.25 } else { 1.0 };
    for j in 2 {
        let side = j * 2 - 1;
        shape3(BALL, 0.5, side * 1.45, 1.5, 1.9, 1.7, 1.9, "#ffffff");
        shape3(BALL, 1.15, side * 1.6, 1.65, 1.0, 1.1, 1.3 * open, "#13202c");
        shape3(BALL, 1.5, side * 1.45, 2.0, 0.35, 0.35, 0.35, WHITE, NEON);
        shape3(BALL, 1.3, side * 1.7, 0, 0.7, 0.7, 0.5, "#ff7d86");
    }
    pop3();
    pop3();
}

fn stone(i: i64, x: f64, y: f64) {
    // While the rules call it solid it is a boulder. When they stop, it sinks into the grass
    // and only its outline is left.
    let up = lv.hard;
    if up > 0.03 {
        push3(x, y, -7 * (1 - up), scenic_seed(i) * 0.3 - 0.15);
        shape3(ROUND, 0, 0, 3.0, 9.4, 9.2, 6.6, "#7f8cab", GRAIN);
        shape3(ROUND, -0.5 + scenic_seed(i + 5), 0, 6.4, 7.0, 6.8, 2.6, "#a7b3cd", GRAIN);
        shape3(ROCK, 2.9, 3.7, 1.6, 3.6, 2.6, 3.4, "#6c7897", GRAIN, i * 1.3);
        shape3(BALL, -2.6, 2.4, 7.4, 3.6, 3.0, 1.0, "#5fb45a", GRAIN);
        shape3(BALL, 2.8, -1.7, 7.3, 2.6, 3.2, 0.9, "#73c566", GRAIN);
        pop3();
    }
    if up < 0.97 {
        let g = 4.1 * (1 - up);
        shape3(ROUND, x, y, 0.4, 2 * g, 2 * g, 0.7, "#a9d98a", GRAIN);
        for j in 4 {
            let a = [-g, g, g, -g][j];
            let b = [-g, -g, g, g][j];
            let c = [g, g, -g, -g][j];
            let d = [-g, g, g, -g][j];
            rod3(x + a, y + b, 1, x + c, y + d, 1, 0.16, "#f2f7ff", NEON);
            rod3(x + a, y + b, 1.6 * g, x + c, y + d, 1.6 * g, 0.16, "#f2f7ff", NEON);
            rod3(x + a, y + b, 1, x + a, y + b, 1.6 * g, 0.16, "#f2f7ff", NEON);
        }
    }
}

fn star(x: f64, y: f64, time: f64) {
    // Winning makes it grow, rise and spin.
    let won = max(0.0, lv.won);
    let size = 1.35 + 0.08 * sin(time * 4) + min(1.0, won * 2);
    push3(x, y, 7.4 + sin(time * 2) + min(8.0, won * 12), sin(time * 1.3) * 0.7 + won * 9, 0.15, 0, size);
    for j in 5 {
        let a = j * TAU / 5;
        shape3(CONE, sin(a) * 2.5, 0, cos(a) * 2.5, 3.7, 1.9, 4.4, "#ffd23d", 0, 0, 0, a);
    }
    shape3(BALL, 0, 0, 0, 4.3, 2.5, 4.3, "#ffe37a");
    for j in 2 { shape3(BALL, j * 1.5 - 0.75, 1.25, 0.3, 0.5, 0.4, 1.0, "#4a2d18"); }
    pop3();
    for j in 6 {
        let a = time * 1.6 + j * TAU / 6;
        shape3(GEM, x + cos(a) * 5.2, y + sin(a) * 5.2, 5 + 2.5 * sin(time * 2 + j * 2), 0.7, 0.7, 1.1, "#fff0a0", NEON);
    }
}

fn word_block(t: Thing, glow: f64, face: const u8[:]) {
    // A lit block rises a little and wears its own colour.
    let x = mid(t.sx);
    let y = mid(t.sy);
    let z = glow * 1.6;
    shape3(ROUND, x, y, 2.6 + z, 9.5, 9.3, 5.6, if glow > 0.5 { "#fff7e6" } else { "#4a4362" });
    shape3(ROUND, x, y, 5.5 + z, 8.9, 8.7, 1.6, face);
    if glow > 0.05 { shape3(ROUND, x, y, 0.4, 9.6 + glow * 0.8, 9.4 + glow * 0.8, 0.8, face, NEON); }
}

fn garden(time: f64) {
    // A raised lawn with a hedge around it, floating in a pond.
    shape3(BLOCK, 60, 40, -9, 420, 320, 6, "#2f9fc0", WAVES);
    shape3(ROUND, 55, 40, -3.4, 128, 98, 7, "#a9754a", GRAIN);
    shape3(ROUND, 55, 40, -2.25, 126, 96, 4.6, "#5fae4d", GRAIN);
    for i in COLS * ROWS {
        let x = i % COLS;
        let y = i / COLS;
        shape3(ROUND, mid(x), mid(y), 0, 9.8, 9.8, 0.9, if (x + y) % 2 == 0 { "#8fd45f" } else { "#7cc654" }, GRAIN);
    }
    for i in 58 {
        // Hedge and flowers along the four sides.
        let top = i < 32;
        let k = if top { i / 2 } else { (i - 32) / 2 };
        let far = i % 2;
        let x = if top { k * 7.5 - 1 } else { -4.5 + far * 119 };
        let y = if top { -4.5 + far * 89 } else { k * 7.0 - 1 };
        if top && far == 1 || !top && far == 0 && k % 3 == 0 {
            // Low flowers in front, so nothing on the lawn is hidden.
            for j in 3 {
                let fx = x + scenic_seed(i * 3 + j) * 6 - 3;
                let fy = y + scenic_seed(i * 5 + j) * 3 - 1;
                rod3(fx, fy, 0, fx + 0.2 * sin(time * 2 + i), fy, 2, 0.18, "#2f7d3c");
                shape3(BALL, fx + 0.2 * sin(time * 2 + i), fy, 2.3, 1.9, 1.9, 1.1, if j == 0 { "#ff6f91" } else if j == 1 { "#fff3d6" } else { "#ffc93c" });
                shape3(BALL, fx + 0.2 * sin(time * 2 + i), fy, 2.8, 0.8, 0.8, 0.6, "#f08a2c");
            }
        } else {
            let s = 6.6 + 1.6 * scenic_seed(i);
            shape3(BALL, x, y, 1.8, s + 1.5, s, s * 0.9, if i % 3 == 0 { "#3f9b4c" } else { "#35894a" }, GRAIN);
        }
    }
    for i in 7 {
        let x = [-24, -20, 134, 128, 30, 72, 141][i];
        let y = [4, 58, 74, -6, -28, -31, 30][i];
        shape3(BALL, x, y, -6.4, 17, 14, 6, "#74bd55", GRAIN);
        if i % 3 != 2 { pine3(x, y, -4, 0.9 + 0.3 * scenic_seed(i)); } else { shape3(ROCK, x, y, -3, 6, 6, 6, "#8d97ad", GRAIN, i); }
    }
    for i in 9 {
        // Lily pads.
        let x = -30 + 190 * scenic_seed(i + 40);
        shape3(DRUM, x, 97 + 14 * scenic_seed(i + 60), -5.8 + 0.2 * sin(time * 1.4 + i), 7, 6, 0.5, "#3fa35c");
        if i % 2 == 0 { shape3(BALL, x, 97 + 14 * scenic_seed(i + 60), -5, 2.4, 2.4, 1.8, "#ff9cc2"); }
    }
}

export "rules-as-objects" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let live = toggle("live");
    let pace = number_control("pace", 0.3);
    let steps, reset = advance(time, dt, LOOP);
    if reset { load_level(); }
    for i in steps {
        step(tick(Input {}), live, pace);
    }

    scene3(time, -0.07 + 0.03 * sin(time * 0.4) + angle3(), 1.02, 1.0, "#8fdcf2", "#e8fbe0", 74, 41, 2, 420);
    garden(time);
    var lamps = 0;
    for k in lv.n {
        let t = lv.things[k];
        let x = mid(t.sx);
        let y = mid(t.sy);
        if t.kind == K_STONE { stone(k, x, y); }
        if t.kind == K_STAR { star(x, y, time); }
        if t.kind == K_NEWT { newt(x, y, time, has(K_NEWT, ME)); }
        if t.kind == K_WORD {
            let glow = lv.glow[t.y * COLS + t.x];
            word_block(t, glow, if glow > 0.5 { WORD_COLOURS[t.word] } else { "#2b2740" });
        }
    }
    if lv.won >= 0 {
        // Confetti from the star.
        for i in 90 {
            let a = scenic_seed(i) * TAU;
            let v = 10 + 40 * scenic_seed(i + 100);
            let z = 8 + (30 + 40 * scenic_seed(i + 200)) * lv.won - 48 * lv.won * lv.won;
            shape3(BLOCK, mid(8) + cos(a) * v * lv.won, mid(4) + sin(a) * v * lv.won, max(z, 0.6), 1.7, 1.1, 0.3, WORD_COLOURS[i % 5], NEON, i + time * 6, time * 8 + i);
        }
    }
    finish3();

    for k in lv.n {
        let t = lv.things[k];
        if t.kind == K_WORD {
            let glow = lv.glow[t.y * COLS + t.x];
            let name = WORD_NAMES[t.word];
            let size = if t.word >= 4 && t.word < 7 && t.word != ME || t.word == 1 { 2.8 } else if t.word == IS || t.word == ME { 4.4 } else { 3.4 };
            label3(name, mid(t.sx), mid(t.sy), 6.4 + glow * 1.6, size, if glow > 0.5 { "#1d1830" } else { WORD_COLOURS[t.word] });
        }
    }

    // The rule table, as the game currently believes it.
    opacity(0.86);
    round_rect(123, 5, 34, 11 + 8 * max(lv.rule_count, 1), 2.4, "#1c1a2e");
    opacity(1);
    label("RULES NOW", 140, 8, "#a9b3d8", 3.4, 1.0);
    for i in lv.rule_count {
        let y = 15.5 + i * 8.0;
        label(WORD_NAMES[lv.rules[i * 2]], 126, y, WORD_COLOURS[lv.rules[i * 2]], 3.0);
        label("IS", 137.2, y, WHITE, 3.0);
        label(WORD_NAMES[lv.rules[i * 2 + 1]], 143, y, "#ff9f4a", 3.0);
    }
    if !live {
        round_rect(116, 86, 41, 10, 2.4, "#b3303f");
        label("RULES NEVER REREAD", 136.5, 89.5, WHITE, 3.0, 1.0);
    }
    if lv.won >= 0 {
        let pop = min(1.0, lv.won * 5);
        opacity(pop);
        round_rect(42, 78, 50, 15, 3, SUN);
        label("SOLVED", 67, 81.4, INK, 8.6, 1.0);
        opacity(1);
    }
}
