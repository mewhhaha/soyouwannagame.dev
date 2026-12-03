namespace raycast_walls_lesson;
import stage;
import kit;
import std;
import math;

// A 3D maze from a flat grid. For every screen column, shoot one ray across the map until it
// hits a wall. The wall is drawn as one vertical strip, as tall as one divided by the distance.
// The picture is a 320 x 200 buffer, drawn at half size on the stage so the pixels stay chunky.

let SW = 320;
let SH = 200;
let LOOP = 90.0;
let SIZE = 16;
let SPEED = 2.6;     // cells per second
let TURN = 2.2;      // radians per second
let RADIUS = 0.25;   // how close the player may get to a wall

// 1 red brick, 2 blue stone, 3 green moss, 4 wood. A dot is open floor.
let MAP = [
    "1111111111111111",
    "1.....1........1",
    "1.222.1.333333.1",
    "1.2...1.3......1",
    "1.2.4...3.2222.1",
    "1...4...3......1",
    "1.3.444.3333.2.1",
    "1.3.....4....2.1",
    "1.3333..4.22.2.1",
    "1.......4....2.1",
    "1.2222..444444.1",
    "1.2..2.........1",
    "1.2..2.3333333.1",
    "1.2..2.3.......1",
    "1....2.........1",
    "1111111111111111",
];

// The autopilot's route: a loop through the open corridors.
let ROUTE = [7.5, 3.5, 7.5, 9.5, 1.5, 9.5, 1.5, 1.5, 5.5, 1.5, 5.5, 4.5, 7.5, 4.5, 7.5, 11.5,
             14.5, 11.5, 14.5, 1.5, 7.5, 1.5];

var pixels: u8[256000] = [0; 256000];
var tex: u8[49152] = [0; 49152];     // four 64 x 64 wall pictures, three bytes a pixel
var tex_ready = false;
var hit_x: f64[320] = [0.0; 320];    // where each column's ray landed, for the map
var hit_y: f64[320] = [0.0; 320];

struct Player { x: f64 = 7.5, y: f64 = 3.5, a: f64 = 1.5708, stop: i64 = 0 }
var me = Player {};

fn hash(a: i64, b: i64) -> i64 {
    var h = a * 374761393 + b * 668265263;
    h = (h ^ (h >> 13)) * 1274126177;
    return (h ^ (h >> 16)) & 255;
}

// Draw the four wall pictures once. Bricks, blocks, moss and planks, all made from rules.
fn make_textures() {
    for kind in 4 {
        for v in 64 {
            for u in 64 {
                var r = 0.0;
                var g = 0.0;
                var b = 0.0;
                var tone = 0.0;
                if kind == 0 {
                    // Rows of bricks, every other row shifted by half a brick.
                    let row = v / 8;
                    let col = ((u + (row % 2) * 8) / 16);
                    tone = 0.75 + 0.35 * hash(col, row) / 255.0;
                    let mortar = v % 8 == 0 || (u + (row % 2) * 8) % 16 == 0;
                    if mortar { r = 150.0; g = 140.0; b = 128.0; }
                    else { r = 178 * tone; g = 70 * tone; b = 54 * tone; }
                } else if kind == 1 {
                    // Big square blocks with dark seams.
                    let col = u / 32;
                    let row = (v + 16) / 32;
                    tone = 0.8 + 0.3 * hash(col + 7, row) / 255.0;
                    let seam = u % 32 < 2 || (v + 16) % 32 < 2;
                    if seam { r = 22.0; g = 30.0; b = 52.0; }
                    else { r = 70 * tone; g = 100 * tone; b = 168 * tone; }
                } else if kind == 2 {
                    // Rough stone with moss in patches.
                    let n = hash(u / 4, v / 4) * 0.5 + hash(u / 2 + 99, v / 2) * 0.5;
                    let patch = hash(u / 16 + 3, v / 16 + 5);
                    tone = 0.7 + 0.5 * n / 255.0;
                    if patch > 120 { r = 46 * tone; g = 120 * tone; b = 62 * tone; }
                    else { r = 96 * tone; g = 104 * tone; b = 92 * tone; }
                } else {
                    // Vertical planks with a grain line.
                    let plank = u / 16;
                    tone = 0.8 + 0.3 * hash(plank, 3) / 255.0;
                    let grain = 0.92 + 0.08 * hash(u, v / 6 + plank * 9) / 255.0;
                    let seam = u % 16 == 0;
                    if seam { r = 54.0; g = 34.0; b = 20.0; }
                    else { r = 168 * tone * grain; g = 118 * tone * grain; b = 64 * tone * grain; }
                }
                let i = (kind * 4096 + v * 64 + u) * 3;
                tex[i] = clamp(r, 0.0, 255.0) as u8;
                tex[i + 1] = clamp(g, 0.0, 255.0) as u8;
                tex[i + 2] = clamp(b, 0.0, 255.0) as u8;
            }
        }
    }
    tex_ready = true;
}

fn cell(x: i64, y: i64) -> i64 {
    if x < 0 || y < 0 || x >= SIZE || y >= SIZE { return 1; }
    let c = MAP[y][x] as i64;
    if c == 46 { return 0; }
    return c - 48;
}

// What one ray found.
struct Hit { dist: f64 = 0, tile: i64 = 0, side: i64 = 0, u: f64 = 0 }

// Walk the ray from cell to cell, always into whichever cell border it reaches first.
// It stops in the first cell that holds a wall.
fn cast(ox: f64, oy: f64, dx: f64, dy: f64) -> Hit {
    var mx = floor(ox) as i64;
    var my = floor(oy) as i64;
    // How far along the ray one whole cell in x, or in y, takes us.
    let step_x = if dx == 0 { 1000000.0 } else { abs(1 / dx) };
    let step_y = if dy == 0 { 1000000.0 } else { abs(1 / dy) };
    var dir_x = 1;
    var dir_y = 1;
    var next_x = (mx + 1 - ox) * step_x;
    var next_y = (my + 1 - oy) * step_y;
    if dx < 0 { dir_x = -1; next_x = (ox - mx) * step_x; }
    if dy < 0 { dir_y = -1; next_y = (oy - my) * step_y; }
    var side = 0;
    for i in 40 {
        if next_x < next_y { next_x += step_x; mx += dir_x; side = 0; }
        else { next_y += step_y; my += dir_y; side = 1; }
        if cell(mx, my) > 0 { break; }
    }
    // The distance to the wall measured straight ahead of the player, not along the ray.
    let dist = if side == 0 { next_x - step_x } else { next_y - step_y };
    let along = if side == 0 { oy + dist * dy } else { ox + dist * dx };
    var u = along - floor(along);
    if (side == 0 && dx > 0) || (side == 1 && dy < 0) { u = 1 - u; }
    return Hit { dist, cell(mx, my), side, u };
}

fn wall_rgb(tile: i64) -> f64[3] {
    if tile == 1 { return [178.0, 70.0, 54.0]; }
    if tile == 2 { return [70.0, 100.0, 168.0]; }
    if tile == 3 { return [60.0, 130.0, 80.0]; }
    return [168.0, 118.0, 64.0];
}

fn put(x: i64, y: i64, r: f64, g: f64, b: f64) {
    let i = 4 * (SW * y + x);
    pixels[i] = clamp(r, 0.0, 255.0) as u8;
    pixels[i + 1] = clamp(g, 0.0, 255.0) as u8;
    pixels[i + 2] = clamp(b, 0.0, 255.0) as u8;
    pixels[i + 3] = 255;
}

fn render(fix: bool, textured: bool, tan_half: f64) {
    let dir_x = cos(me.a);
    let dir_y = sin(me.a);
    // The camera plane runs across the view. Each column's ray is the direction plus some of it.
    let plane_x = -dir_y * tan_half;
    let plane_y = dir_x * tan_half;
    let focal = SW / 2 / tan_half;
    for col in SW {
        let across = 2.0 * col / SW - 1;
        let rx = dir_x + plane_x * across;
        let ry = dir_y + plane_y * across;
        let hit = cast(me.x, me.y, rx, ry);
        hit_x[col] = me.x + rx * hit.dist;
        hit_y[col] = me.y + ry * hit.dist;
        // The ray is longer than the straight-ahead distance towards the edges of the view.
        // Dividing by the long one makes straight walls bow: the fisheye.
        let length = if fix { hit.dist } else { hit.dist * hypot(rx, ry) };
        let tall = focal / length;
        let top = SH / 2 - tall / 2;
        let first = clamp(ceil(top), 0.0, SH as f64) as i64;
        let last = clamp(floor(top + tall), 0.0, SH as f64) as i64;
        for y in first {
            let k = 1 - y / 100.0;
            put(col, y, 18 + 26 * k, 20 + 28 * k, 34 + 40 * k);
        }
        // One side of every wall is darker, and far walls fade, so corners and depth read.
        let side_dark = if hit.side == 1 { 0.68 } else { 1.0 };
        let shade = clamp(1.25 - 0.075 * length, 0.35, 1.0) * side_dark;
        let flat = wall_rgb(hit.tile);
        let tx = floor(hit.u * 64) as i64;
        for y in first..last {
            if textured {
                let ty = clamp(floor((y - top) / tall * 64), 0.0, 63.0) as i64;
                let i = ((hit.tile - 1) * 4096 + ty * 64 + tx) * 3;
                put(col, y, tex[i] * shade, tex[i + 1] * shade, tex[i + 2] * shade);
            } else {
                put(col, y, flat[0] * shade, flat[1] * shade, flat[2] * shade);
            }
        }
        for y in last..SH {
            let k = (y - 100) / 100.0;
            put(col, y, 40 + 38 * k, 36 + 34 * k, 34 + 28 * k);
        }
    }
}

fn angle_gap(from: f64, to: f64) -> f64 { return atan2(sin(to - from), cos(to - from)); }

// With nobody at the keys, head for the next point on the route.
fn autopilot() -> Input {
    let n = ROUTE.len / 2;
    let tx = ROUTE[me.stop * 2];
    let ty = ROUTE[me.stop * 2 + 1];
    if hypot(tx - me.x, ty - me.y) < 0.35 { me.stop = (me.stop + 1) % n; }
    let gap = angle_gap(me.a, atan2(ty - me.y, tx - me.x));
    return Input { x: clamp(gap * 3, -1.0, 1.0), y: -clamp(1.4 - abs(gap) * 1.6, 0.0, 1.0) };
}

fn step(ctrl: Pad) {
    me.a += ctrl.x * TURN * STEP;
    let walk = -ctrl.y * SPEED * STEP;
    let nx = me.x + cos(me.a) * walk;
    let ny = me.y + sin(me.a) * walk;
    // Move on one axis at a time, so a wall stops you but lets you slide along it.
    let ax = if walk > 0 { RADIUS } else { -RADIUS };
    if cell(floor(nx + cos(me.a) * ax) as i64, floor(me.y) as i64) == 0 { me.x = nx; }
    if cell(floor(me.x) as i64, floor(ny + sin(me.a) * ax) as i64) == 0 { me.y = ny; }
}

// A little 3 x 5 pixel font, so labels need no text support.
let CHARS = "FISHEYX ONMAP";
let FONT = [31140, 29847, 14478, 23533, 31143, 23186, 23213, 0, 11114, 27501, 24557, 11245, 27556];

fn write(text: const u8[:], x: f64, y: f64, color: const u8[:]) {
    for n in 0..text.len {
        for k in 0..CHARS.len {
            if CHARS[k] == text[n] {
                for dot in 15 {
                    if (FONT[k] / (1 << (14 - dot))) % 2 == 1 {
                        rect(x + n * 4 + (dot % 3), y + (dot / 3), 1, 1, color);
                    }
                }
            }
        }
    }
}

// The map from above, with every eighth ray drawn from the player to its wall.
fn draw_map() {
    let c = 2.6;
    let ox = 160 - 3 - SIZE * c;
    let oy = 3.0;
    opacity(0.82);
    rect(ox - 1, oy - 1, SIZE * c + 2, SIZE * c + 2, "#07080f");
    opacity(1);
    for y in SIZE {
        for x in SIZE {
            let t = cell(x, y);
            if t > 0 {
                rect(ox + x * c, oy + y * c, c, c, if t == 1 { "#a8473a" } else if t == 2 { "#4663a6" } else if t == 3 { "#3c8250" } else { "#a87640" });
            }
        }
    }
    opacity(0.8);
    for col in 0..SW {
        if col % 6 == 3 {
            line(ox + me.x * c, oy + me.y * c, ox + hit_x[col] * c, oy + hit_y[col] * c, "#ffe27a");
        }
    }
    opacity(1);
    ell(ox + me.x * c, oy + me.y * c, 1.3, 1.3, "#ffffff");
    write("MAP", ox + 1, oy + SIZE * c + 3, "#c8cce8");
}

export "raycast-walls" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !tex_ready { make_textures(); }
    let fix = toggle("fix");
    let textured = toggle("textures");
    let fov = number_control("fov", 66);
    let steps, reset = advance(time, dt, LOOP);
    if reset { me = Player {}; }
    for i in steps {
        step(tick(if playing() { Input {} } else { autopilot() }));
    }
    render(fix, textured, tan(fov * PI / 360));
    save();
    scale(0.5, 0.5);
    pixel_buffer(pixels[..], SW, SH);
    restore();
    draw_map();
    if fix { write("FISHEYE FIX ON", 100, 92, "#8ae2cf"); } else { write("NO FIX", 124, 92, "#ff769d"); }
}
