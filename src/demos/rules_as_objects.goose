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
let OX = 3.0;
let OY = 10.0;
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
let WORD_COLOURS = [MOSS, STONE, SUN, WHITE, "#ff9f4a", "#ff9f4a", "#ff9f4a", "#ff9f4a"];

struct Thing { kind: i64 = 0, x: i64 = 0, y: i64 = 0, word: i64 = 0 }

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
    time: f64 = 0, next: i64 = 0, won: f64 = -1, face: f64 = 1,
    dx: i64 = 0, dy: i64 = 0, repeat: f64 = 0,
}
var lv = Level {};

fn has(noun: i64, property: i64) -> bool {
    return (lv.props[noun] / (1 << (property - ME))) % 2 == 1;
}

fn add(kind: i64, x: i64, y: i64, word: i64 = 0) {
    lv.things[lv.n] = Thing { kind, x, y, word };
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
    if dx != 0 { lv.face = dx; }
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

fn step(ctrl: Pad, live: bool, pace: f64) {
    lv.time += STEP;
    if lv.won >= 0 { lv.won += STEP; }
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

fn newt(cx: f64, cy: f64, face: f64, me: bool) {
    // Four feet, a body, a head, a tail.
    for k in 4 {
        rect(cx + (k - 1.5) * 2.4 - 0.6, cy + 1.6, 1.4, 2.0, MOSS);
    }
    line(cx - face * 3.4, cy, cx - face * 5.2, cy - 1.8, MOSS);
    ell(cx, cy, 4.0, 2.7, MOSS);
    ell(cx + face * 3.2, cy - 0.7, 2.2, 2.0, "#5be3ab");
    rect(cx + face * 3.6 - 0.5, cy - 1.7, 1.0, 1.0, INK);
    if me { ring(cx, cy, 6.2, WHITE, 1.2, 1.4); }
}

fn stone(cx: f64, cy: f64, hard: bool) {
    let x = cx - 4.3;
    let y = cy - 4.3;
    if hard {
        rect(x, y, 8.6, 8.6, STONE2);
        rect(x, y, 8.6, 1.4, STONE);
        rect(x, y, 1.4, 8.6, STONE);
        rect(x + 1.4, y + 1.4, 5.8, 5.8, "#7a80a6");
    } else {
        // Not solid any more: drawn faint, with a dashed edge.
        opacity(0.3);
        rect(x, y, 8.6, 8.6, STONE2);
        opacity(1.0);
        dash_box(x, y, 8.6, 8.6, STONE, 1.5);
    }
}

fn star(cx: f64, cy: f64, time: f64) {
    let s = 1.0 + 0.12 * sin(time * 4.0);
    quad(cx, cy - 4.8 * s, cx + 1.6, cy, cx, cy + 4.8 * s, cx - 1.6, cy, SUN);
    quad(cx - 4.8 * s, cy, cx, cy - 1.6, cx + 4.8 * s, cy, cx, cy + 1.6, SUN);
    ell(cx, cy, 2.0, 2.0, "#fff0a8");
}

fn word_tile(word: i64, cx: f64, cy: f64, lit: bool) {
    let col = WORD_COLOURS[word];
    rect(cx - 4.6, cy - 4.6, 9.2, 9.2, if lit { col } else { "#1b1d33" });
    box(cx - 4.6, cy - 4.6, 9.2, 9.2, if lit { col } else { "#3a3d66" });
    label(WORD_NAMES[word], cx, cy - 1.6, if lit { INK } else { col }, 3.2, 1.0);
}

export "rules-as-objects" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let live = toggle("live");
    let pace = number_control("pace", 0.3);
    let steps, reset = advance(time, dt, LOOP);
    if reset { load_level(); }
    for i in steps {
        step(tick(Input {}), live, pace);
    }

    // The floor.
    rect(OX - 1, OY - 1, COLS * CELL + 2, ROWS * CELL + 2, BG2);
    for i in COLS * ROWS {
        if (i % COLS + i / COLS) % 2 == 0 {
            rect(OX + (i % COLS) * CELL, OY + (i / COLS) * CELL, CELL, CELL, "#1d1e2c");
        }
    }
    // Things, then words on top. Whether a stone is drawn hard depends on the rule table.
    for pass in 2 {
        for k in lv.n {
            let t = lv.things[k];
            let cx = OX + (t.x + 0.5) * CELL;
            let cy = OY + (t.y + 0.5) * CELL;
            if pass == 0 && t.kind == K_STONE { stone(cx, cy, has(K_STONE, SOLID) || has(K_STONE, LOOSE)); }
            if pass == 0 && t.kind == K_STAR { star(cx, cy, time); }
            if pass == 0 && t.kind == K_NEWT { newt(cx, cy, lv.face, has(K_NEWT, ME)); }
            if pass == 1 && t.kind == K_WORD { word_tile(t.word, cx, cy, lv.lit[t.y * COLS + t.x] == 1); }
        }
    }

    // The rule table, as the game currently believes it.
    label("RULES", 118, 10, STONE, 4.2);
    for i in lv.rule_count {
        let y = 18.0 + i * 7.0;
        label(WORD_NAMES[lv.rules[i * 2]], 118, y, WORD_COLOURS[lv.rules[i * 2]], 3.6);
        label("IS", 118 + 17.0, y, WHITE, 3.6);
        label(WORD_NAMES[lv.rules[i * 2 + 1]], 118 + 25.0, y, "#ff9f4a", 3.6);
    }
    if !live { label("RULES NEVER", 118, 76, RED, 3.6); label("REREAD", 118, 82, RED, 3.6); }
    if lv.won >= 0 {
        rect(117, 58, 40, 11, SUN);
        label("SOLVED", 137, 60.5, INK, 5.4, 1.0);
    }
}
