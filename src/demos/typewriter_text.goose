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
let LINE_Y = 61.5;
let LINE_H = 8.6;
let SIZE = 5.4;

fn style_colour(s: i64) -> const u8[:] {
    if s == 1 { return "#7fd4ff"; }
    if s == 2 { return "#ffe066"; }
    if s == 3 { return "#ff6e7a"; }
    return "#f5f8ff";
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
        if any {
            label(buf[0..width], BOX_X + 0.6, y + 0.7, "#030614", SIZE);
            label(buf[0..width], BOX_X, y, style_colour(s), SIZE);
        }
    }
    for i in shown {
        if line_of[i] == l && style[i] == 3 && ch[i] != 32 {
            for c in width { buf[c] = 32; }
            buf[col_of[i]] = ch[i];
            let dx = sin(fx * 47.0 + i * 2.3) * 0.75;
            let dy = sin(fx * 53.0 + i * 1.7) * 0.75;
            label(buf[0..width], BOX_X + dx + 0.6, y + dy + 0.7, "#030614", SIZE);
            label(buf[0..width], BOX_X + dx, y + dy, style_colour(3), SIZE);
        }
    }
}

// Crisp anime speed/shock lines bursting behind the witness on exclamation/shake!
fn draw_anime_shock_lines(age: f64, intensity: f64) {
    if intensity <= 0.02 { return; }
    // Subtle dramatic cyan-blue courtroom contrast wash behind the lines.
    opacity(0.28 * intensity);
    grad_rect(0.0, 0.0, 160.0, 62.0, "#0b2254", "#1b4ea8");
    additive(true);
    for k in 28 {
        let ang = k * 0.2244 + sin(age * 35.0 + k * 3.1) * 0.03;
        let inner = 22.0 + ((k * 17) % 14) as f64;
        let outer = 98.0;
        let cx = 80.0;
        let cy = 36.0;
        let ca = cos(ang);
        let sa = sin(ang);
        let nx = -sa;
        let ny = ca;
        let w_out = 0.8 + (k % 3) * 0.65;
        opacity((0.45 + (k % 2) * 0.35) * intensity);
        tri(
            cx + ca * inner, cy + sa * inner,
            cx + ca * outer + nx * w_out, cy + sa * outer + ny * w_out,
            cx + ca * outer - nx * w_out, cy + sa * outer - ny * w_out,
            if k % 3 == 0 { "#fff4b8" } else { "#d4eeff" }
        );
    }
    additive(false);
    opacity(1.0);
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

    // Dramatic warm mahogany wood Ace Attorney courtroom backdrop.
    rect(0.0, 0.0, 160.0, 100.0, "#1c100a");
    draw_image("bg/courtroom.webp", 0.0, 0.0, 160.0, 100.0);

    // Subtle animated sunbeam motes drifting across the courtroom.
    additive(true);
    for m in 10 {
        let mx = 85.0 + ((m * 13.0 + time * 3.0) % 68.0);
        let my = 8.0 + ((m * 9.0 + sin(time + m) * 4.0) % 44.0);
        opacity(0.28 + 0.2 * sin(time * 2.5 + m));
        ell(mx, my, 0.85, 0.85, "#ffe4a8");
    }
    additive(false);
    opacity(1.0);

    // Read speaker reactions from current character: blips, pauses, caps, & punctuation!
    var blip = 9.0;
    var cur_style = 0;
    var cur_ch: u8 = 32;
    var prev_ch: u8 = 32;
    if shown > 0 {
        blip = age - at[shown - 1];
        if skipped { blip = 9.0; }
        cur_style = style[shown - 1];
        cur_ch = ch[shown - 1];
        if shown > 1 { prev_ch = ch[shown - 2]; }
    }
    let shaking = cur_style == 3 && !done && blip < 0.35;
    let is_exclaim = (cur_ch == 33 || cur_ch == 63) && !done && blip < 0.32;
    let is_caps = (cur_ch >= 65 && cur_ch <= 90) && (prev_ch >= 65 && prev_ch <= 90) && !done && blip < 0.22;
    let is_pause = pauses && !done && !skipped && pause_after(cur_ch) > 0.0 && blip > 0.09 && blip < pause_after(cur_ch) + 0.1;
    let shock_amt = if shaking || is_exclaim { 1.0 } else if is_caps { 0.72 } else { 0.0 };

    // Anime radial speed/shock lines behind the character during shouting, caps, or exclamation!
    draw_anime_shock_lines(age, shock_amt);

    // Dynamic witness animation (talking bob, dramatic zoom-in during slow/shout, shock shake!).
    let talking = shown > 0 && !done && blip < 0.075 && cur_ch != 32;
    let bob = if talking { -1.6 } else if cur_style == 2 && !done { sin(age * 28.0) * 0.9 } else { 0.0 };
    let jitter_x = if shock_amt > 0.0 { sin(age * 78.0) * 1.9 * shock_amt } else { 0.0 };
    let jitter_y = if shock_amt > 0.0 { cos(age * 64.0) * 0.9 * shock_amt } else { 0.0 };
    let zoom = if shock_amt > 0.0 { 1.07 } else if cur_style == 1 && !done { 1.04 } else { 1.0 };
    let tilt = if shock_amt > 0.0 { sin(age * 52.0) * 0.045 } else if is_pause { -0.025 } else { 0.0 };

    let sh = 44.0 * zoom;
    let sw = sh * 1.255;
    let wx = 80.0 + jitter_x - sw * 0.5;
    let wy = 59.5 + bob + jitter_y - sh;

    // Dramatic halo behind witness on exclamation/shake.
    if shock_amt > 0.0 {
        additive(true);
        opacity(0.42 * shock_amt);
        radial_glow(80.0, 36.0, 26.0, "#ffcf66", "#00000000");
        additive(false);
        opacity(1.0);
    }

    draw_frame("sprites/counsel.webp", 0.0, 0.0, 1.0, 1.0, wx, wy, sw, sh, false, tilt);

    // Expressive anime pause sweatdrop / exclamation burst!
    if is_pause && shock_amt == 0.0 {
        let drop_y = 24.0 + min(3.5, blip * 10.0);
        tri(95.0, drop_y - 3.0, 93.2, drop_y + 0.5, 96.8, drop_y + 0.5, "#9eeaff");
        ell(95.0, drop_y + 0.8, 1.8, 1.6, "#7fd4ff");
        ell(94.4, drop_y + 0.3, 0.55, 0.55, "#ffffff");
    }
    if is_exclaim {
        additive(true);
        opacity(clamp(1.0 - blip / 0.32, 0.0, 1.0));
        ring_w(80.0, 34.0, 12.0 + blip * 58.0, "#ffe46b", 1.5);
        additive(false);
        opacity(1.0);
    }

    // Sleek Ace Attorney top Voice-Blip Waveform Strip (pauses appear as crisp gaps!).
    opacity(0.86);
    round_rect(18.0, 3.0, 138.0, 12.0, 2.0, "#081029");
    opacity(1.0);
    box(18.0, 3.0, 138.0, 12.0, "#b8cef5");
    box(19.0, 4.0, 136.0, 10.0, "#3f62ad");
    label("VOICE", 21.8, 6.8, "#9ec4ff", 3.6);
    line_w(41.0, 5.2, 41.0, 12.8, "#3f62ad", 0.6);
    // Faint waveform centerline.
    opacity(0.35);
    line_w(43.0, 9.0, 146.0, 9.0, "#5c84d6", 0.5);
    opacity(1.0);
    for i in shown {
        if ch[i] != 32 && !skipped {
            let a = age - at[i];
            if a < 2.1 {
                let x = 146.0 - a * 49.0;
                if x > 43.0 {
                    let st = style[i];
                    let amp = if st == 3 { 4.2 } else if st == 2 { 3.2 } else if st == 1 { 2.2 } else { 2.6 + ((i * 7) % 3) * 0.55 };
                    rect(x, 9.0 - amp, 1.15, amp * 2.0, style_colour(st));
                }
            }
        }
    }
    // Speaker pulse indicator on the right of the waveform bar.
    if blip < 0.12 && !skipped {
        additive(true);
        opacity(1.0 - blip / 0.12);
        ell(151.0, 9.0, 1.8 + blip * 24.0, 1.8 + blip * 24.0, "#ffe26a");
        additive(false);
        opacity(1.0);
    }
    ell(151.0, 9.0, 1.7, 1.7, "#ffe26a");

    // Authentic Translucent Deep-Navy Ace Attorney Dialogue Box with Crisp Silver Double Border!
    // Outer shadow.
    opacity(0.55);
    round_rect(5.8, 53.0, 150.0, 43.0, 2.4, "#02040a");
    opacity(1.0);
    // Translucent deep-navy gradient body.
    opacity(0.88);
    grad_rect(5.0, 52.0, 150.0, 43.0, "#0d1a42", "#050b1f");
    opacity(1.0);
    // Subtle translucent upper sheen strip inside dialogue box.
    opacity(0.18);
    rect(6.5, 53.2, 147.0, 4.0, "#8ebeff");
    opacity(1.0);
    // Crisp silver double border.
    box(5.0, 52.0, 150.0, 43.0, "#e6eeff");
    box(6.2, 53.2, 147.6, 40.6, "#628be0");
    // Decorative silver corner rivets.
    rect(4.6, 51.6, 2.4, 2.4, "#ffffff");
    rect(153.0, 51.6, 2.4, 2.4, "#ffffff");
    rect(4.6, 93.0, 2.4, 2.4, "#ffffff");
    rect(153.0, 93.0, 2.4, 2.4, "#ffffff");

    // Bold Ace Attorney Speaker Nameplate Tab anchored on top-left of the dialogue box!
    grad_rect(8.5, 44.5, 34.0, 8.5, "#2552b8", "#10286b");
    box(8.5, 44.5, 34.0, 8.5, "#e6eeff");
    box(9.5, 45.5, 32.0, 6.5, "#78a6ff");
    label("Rival", 25.5, 46.5, "#050a1c", 4.8, 1);
    label("Rival", 25.5, 46.0, "#ffffff", 4.8, 1);

    // Render revealed dialogue lines with style colors and shake.
    for l in 3 { draw_line(l, shown, age); }

    // Iconic bouncing Ace Attorney golden-orange continue arrow when done.
    if done {
        let bounce = sin(age * 10.0) * 1.1;
        let ax = 148.5;
        let ay = 87.5 + bounce;
        tri(ax - 3.2, ay, ax + 3.2, ay, ax, ay + 4.4, "#060b1c");
        tri(ax - 2.4, ay + 0.4, ax + 2.4, ay + 0.4, ax, ay + 3.6, "#ffae38");
        tri(ax - 1.3, ay + 0.7, ax + 1.3, ay + 0.7, ax, ay + 2.4, "#fff2a8");
    }
    signal_jump(press);
}
