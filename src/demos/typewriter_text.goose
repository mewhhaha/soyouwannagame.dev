namespace typewriter_text_lesson;
import stage;
import std;
import math;

// Talking text. The message is one string with a few tags in it. Before drawing, a pass over the
// string works out WHEN each letter appears. Everything after that is "show the letters whose
// time has come", which is why the text can be scrubbed, skipped or restarted at any moment.
//   [s] slow   [f] fast   [!] shake   [/] back to normal   | next line
// Commas and full stops add a pause after the letter. Every letter that is not a space blips.

let TEXT = "Well, well. Look who finally came.|I have waited [s]a very long time...[/]|[!]You are LATE![/] [f]Do you know the hour?";
let HOLD = 2.6;       // seconds the finished message stays up
let SKIP_AT = 1.8;    // when the autopilot presses the button on its second run

// One entry per letter: the letter, when it appears, its style, and where it sits.
var ch: u8[160] = [0; 160];
var at: f64[160] = [0.0; 160];
var style: i64[160] = [0; 160];
var line_of: i64[160] = [0; 160];
var col_of: i64[160] = [0; 160];
var count = 0;
var total = 0.0;

fn pause_after(c: u8) -> f64 {
    if c == 44 { return 0.2; }                    // ,
    if c == 46 { return 0.3; }                    // .
    if c == 33 || c == 63 { return 0.38; }       // ! ?
    return 0.0;
}

// Walk the string once. `speed` is letters per second at normal pace.
fn schedule(speed: f64, pauses: bool) {
    var t = 0.0;
    var mode = 0;
    var row = 0;
    var col = 0;
    var n = 0;
    var i = 0;
    while i < TEXT.len {
        let c = TEXT[i];
        if c == 91 {                               // [x] sets the style for what follows
            let tag = TEXT[i + 1];
            if tag == 115 { mode = 1; }
            if tag == 102 { mode = 2; }
            if tag == 33 { mode = 3; }
            if tag == 47 { mode = 0; }
            i += 3;
        } else if c == 124 {                       // | starts a new line
            row += 1;
            col = 0;
            i += 1;
        } else {
            ch[n] = c;
            at[n] = t;
            style[n] = mode;
            line_of[n] = row;
            col_of[n] = col;
            let pace = if mode == 1 { 2.8 } else if mode == 2 { 0.45 } else { 1.0 };
            t += pace / speed + (if pauses { pause_after(c) } else { 0.0 });
            n += 1;
            col += 1;
            i += 1;
        }
    }
    count = n;
    total = t;
}

// How many letters are showing at `age` seconds.
fn revealed(age: f64) -> i64 {
    var n = 0;
    for i in count {
        if at[i] <= age { n = i + 1; }
    }
    return n;
}

var buf: u8[64] = [0; 64];
let BOX_X = 11.0;
let LINE_Y = 61.0;
let LINE_H = 8.6;
let SIZE = 5.4;

fn style_colour(s: i64) -> const u8[:] {
    if s == 1 { return "#8ec7ff"; }
    if s == 2 { return GOLD; }
    if s == 3 { return "#ff7d88"; }
    return WHITE;
}

// The font is monospace, so a letter's place is its column. Text of one style is drawn as a
// whole line with every other letter swapped for a space, and a shaking letter is drawn
// alone, nudged.
fn draw_line(l: i64, shown: i64, fx: f64) {
    var width = 0;
    for i in shown {
        if line_of[i] == l { width = col_of[i] + 1; }
    }
    if width == 0 { return; }
    let y = LINE_Y + l * LINE_H;
    for s in 3 {
        var any = false;
        for c in width { buf[c] = 32; }
        for i in shown {
            if line_of[i] == l && style[i] == s {
                buf[col_of[i]] = ch[i];
                any = true;
            }
        }
        if any { label(buf[0..width], BOX_X, y, style_colour(s), SIZE); }
    }
    for i in shown {
        if line_of[i] == l && style[i] == 3 && ch[i] != 32 {
            for c in width { buf[c] = 32; }
            buf[col_of[i]] = ch[i];
            let dx = sin(fx * 47 + i * 2.3) * 0.7;
            let dy = sin(fx * 53 + i * 1.7) * 0.7;
            label(buf[0..width], BOX_X + dx, y + dy, style_colour(3), SIZE);
        }
    }
}

// Pressing the button while someone plays. One press skips; a second press starts it again.
var held = false;
var live_age = 0.0;
var live_was = false;

export "typewriter-text" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let speed = number_control("speed", 28.0);
    let pauses = toggle("pauses");
    schedule(speed, pauses);

    // Where we are in the message, and whether the button has skipped it.
    let live = pad_live();
    var age = 0.0;
    var skipped = false;
    var press = false;
    if live {
        let down = pad_action();
        if !live_was { live_age = 0; held = down; }
        live_was = true;
        live_age += dt;
        if down && !held {
            if live_age < total { live_age = total; } else { live_age = 0; }
        }
        held = down;
        if live_age > total + HOLD { live_age = 0; }
        age = live_age;
        press = down;
    } else {
        live_was = false;
        // Two runs: one typed out, one where the autopilot presses the button part way.
        let run = total + HOLD;
        let t = time % (2 * run);
        if t < run {
            age = t;
        } else {
            age = t - run;
            if age >= SKIP_AT { skipped = true; }
            press = age >= SKIP_AT && age < SKIP_AT + 0.25;
        }
    }
    let shown = if skipped || age >= total { count } else { revealed(age) };
    let done = shown >= count;

    artwork("hall");
    opacity(0.55);
    rect(0, 0, 160, 100, "#0a0c1e");
    opacity(1);

    // The speaker bobs on every blip and shakes while the shake tag is showing.
    var blip = 9.0;
    var shaking = false;
    if shown > 0 {
        blip = age - at[shown - 1];
        if skipped { blip = 9.0; }
        shaking = style[shown - 1] == 3 && !done && blip < 0.25;
    }
    let bob = if blip < 0.07 && ch[shown - 1] != 32 { -1.2 } else { 0.0 };
    let jitter = if shaking { sin(age * 70) * 1.2 } else { 0.0 };
    opacity(0.45);
    ell(80, 49, 9, 2, "#000000");
    opacity(1);
    actor(80 + jitter, 48 + bob, if shown > 0 && !done { REACH } else { STAND }, 2, "rose", "plain", false);

    // The blip strip: one tick per letter, scrolling left, so pauses show up as gaps.
    opacity(0.7);
    rect(22, 4, 132, 11, "#05060f");
    opacity(1);
    label("blips", 25, 6.2, "#7b83b8", 4);
    for i in shown {
        if ch[i] != 32 && !skipped {
            let a = age - at[i];
            if a < 2.2 {
                let x = 148 - a * 50;
                if x > 42 { rect(x, 6, 1.1, 7, style_colour(style[i])); }
            }
        }
    }
    // The speaker pulse at the strip's right edge.
    if blip < 0.12 && !skipped {
        opacity(1 - blip / 0.12);
        ell(151, 9.5, 2 + blip * 25, 2 + blip * 25, GOLD);
        opacity(1);
    }
    ell(151, 9.5, 1.6, 1.6, "#ffda83");

    // The text box.
    opacity(0.9);
    rect(5, 52, 150, 43, "#0b1030");
    opacity(1);
    box(5, 52, 150, 43, SKY);
    rect(8, 47, 28, 8, "#1b2a6a");
    box(8, 47, 28, 8, SKY);
    label("Rival", 22, 48.4, WHITE, 5, 1);
    for l in 3 { draw_line(l, shown, age); }
    if done && (age * 3) % 1.0 < 0.6 {
        quad(147, 87, 153, 87, 150, 91, 150, 91, GOLD);
    }
    signal_jump(press);
}
