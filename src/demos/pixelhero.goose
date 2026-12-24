import std;
import math;

// A 16 by 16 pixel explorer, facing right, for lessons about pixel art. Each letter is one
// colour and a dot is empty. The legs have a second pose for walking.
let HERO = [
    "................",
    ".....RRRRRR.....",
    "....RRRRRRRR....",
    "....RRRRRRWWWW..",
    "....HHHSSSSS....",
    "...HHHSSKSSK....",
    "...HHHSSKSSK....",
    "....HHSSSSSSS...",
    ".....SSSSPPS....",
    "..YYYBBBBBB.....",
    ".YYOYBBBBBBB....",
    ".YYOYBBGGBBSS...",
    "..YYYBBBBBB.....",
    ".....DDDDDD.....",
    ".....DDD.DD.....",
    ".....KKKK.KKK...",
];
let STRIDE = [
    ".....DDDDDD.....",
    "....DDD..DDD....",
    "...KKKK...KKKK..",
];

fn hero_letter(x: i64, y: i64, stride: bool) -> u8 {
    if x < 0 || x > 15 || y < 0 || y > 15 { return '.'; }
    if stride && y >= 13 { return STRIDE[y - 13][x]; }
    return HERO[y][x];
}

// The colour of one letter as 0xRRGGBB, or -1 for an empty pixel.
fn letter_rgb(c: u8) -> i64 {
    if c == 'R' { return 0x35d68a; }
    if c == 'W' { return 0xffe066; }
    if c == 'H' { return 0x8a4a2e; }
    if c == 'S' { return 0xffba8c; }
    if c == 'K' { return 0x3a2456; }
    if c == 'P' { return 0xff8a9e; }
    if c == 'Y' { return 0xffb428; }
    if c == 'O' { return 0xffe48a; }
    if c == 'B' { return 0xff6f5a; }
    if c == 'G' { return 0xffe066; }
    if c == 'D' { return 0x5a5ce0; }
    return -1;
}
fn hero_rgb(x: i64, y: i64, stride: bool) -> i64 { return letter_rgb(hero_letter(x, y, stride)); }

// Write a colour the way the drawing calls want it, such as "#ff8800". Rounded to 32 levels a
// channel, and every colour keeps its own place in the table, because the browser side remembers
// a text by where it is stored.
var hex_table: u8[229376] = [0; 229376];
fn hex(r: f64, g: f64, b: f64) -> const u8[:] {
    let digits = "0123456789abcdef";
    let parts = [r, g, b];
    var level: i64[3] = [0; 3];
    for i in 3 { level[i] = min((clamp(parts[i], 0.0, 255.0) / 8.2258 + 0.5) as i64, 31); }
    let at = (level[0] * 1024 + level[1] * 32 + level[2]) * 7;
    if hex_table[at] == 0 {
        hex_table[at] = '#';
        for i in 3 {
            let v = level[i] * 255 / 31;
            hex_table[at + 1 + i * 2] = digits[v / 16];
            hex_table[at + 2 + i * 2] = digits[v % 16];
        }
    }
    return hex_table[at..at + 7];
}
// The same from 0xRRGGBB, made brighter by gain to make up for the light in the scene.
fn hex_of(rgb: i64, gain: f64 = 1.0) -> const u8[:] {
    return hex(((rgb >> 16) & 255) * gain, ((rgb >> 8) & 255) * gain, (rgb & 255) * gain);
}
