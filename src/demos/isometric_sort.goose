namespace isometric_sort_lesson;
import stage;
import std;
import math;

// Isometric ground: a tile step along x goes 10 pixels right and 5 down, along y 10 left and 5 down.
let CX = 78.0;
let CY = 17.0;
let UNIT = 11.0;          // pixels per unit of height
let LOOP = 9.6;          // seconds for the walker to go once round the wall
let SPEED = 1.9;         // walker speed, tiles per second

fn sx(x: f64, y: f64) -> f64 { return CX + (x - y) * 10.0; }
fn sy(x: f64, y: f64, h: f64) -> f64 { return CY + (x + y) * 5.0 - h * UNIT; }

// One thing standing on the ground. (x, y) is the corner nearest the top of the screen,
// w and d are its size on the ground, h is its height.
struct Item { x: f64, y: f64, w: f64, d: f64, h: f64, kind: i64 }

// The sort key: how far the feet are down the screen. Bigger means nearer the viewer.
fn key_of(it: Item) -> f64 { return it.x + it.w / 2 + it.y + it.d / 2; }

fn face(ax: f64, ay: f64, ah: f64, bx: f64, by: f64, bh: f64, cx: f64, cy: f64, ch: f64,
        dx: f64, dy: f64, dh: f64, color: const u8[:]) {
    quad(sx(ax, ay), sy(ax, ay, ah), sx(bx, by), sy(bx, by, bh), sx(cx, cy), sy(cx, cy, ch), sx(dx, dy), sy(dx, dy, dh), color);
}

fn draw_box(it: Item) {
    let x1 = it.x + it.w;
    let y1 = it.y + it.d;
    let wall = it.kind == 1;
    let top = if wall { "#f09a7e" } else { "#c6cdfb" };
    let lit = if wall { "#d4694f" } else { "#8e98d9" };
    let dark = if wall { "#a24c3a" } else { "#626cb0" };
    // Right face (x = x1), left face (y = y1), top.
    face(x1, it.y, 0.0, x1, y1, 0.0, x1, y1, it.h, x1, it.y, it.h, dark);
    face(it.x, y1, 0.0, x1, y1, 0.0, x1, y1, it.h, it.x, y1, it.h, lit);
    face(it.x, it.y, it.h, x1, it.y, it.h, x1, y1, it.h, it.x, y1, it.h, top);
    // Thin edges: the three vertical corners and the outline of the top.
    let edge = "#14142e";
    line(sx(x1, it.y), sy(x1, it.y, 0.0), sx(x1, it.y), sy(x1, it.y, it.h), edge);
    line(sx(x1, y1), sy(x1, y1, 0.0), sx(x1, y1), sy(x1, y1, it.h), edge);
    line(sx(it.x, y1), sy(it.x, y1, 0.0), sx(it.x, y1), sy(it.x, y1, it.h), edge);
    line(sx(it.x, y1), sy(it.x, y1, it.h), sx(x1, y1), sy(x1, y1, it.h), edge);
    line(sx(x1, y1), sy(x1, y1, it.h), sx(x1, it.y), sy(x1, it.y, it.h), edge);
}

// A small round-headed traveller. (x, y) are the feet.
fn walker(x: f64, y: f64, step: f64) {
    save();
    translate(sx(x, y), sy(x, y, 0.0) - 0.4 * abs(sin(step * 9.0)));
    scale(1.3, 1.3);
    let px = 0.0;
    let py = 0.0;
    ell(px, py + 0.5, 4.0, 1.6, "#00000066");
    quad(px - 3.4, py, px + 3.4, py, px + 2.2, py - 8.0, px - 2.2, py - 8.0, "#ffd447");
    rect(px - 2.2, py - 5.5, 4.4, 1.0, "#e07a2f");
    ell(px, py - 10.2, 3.0, 3.0, "#ffe9b0");
    rect(px - 3.0, py - 12.8, 6.0, 1.8, "#3a2f6b");
    rect(px - 1.8, py - 10.4, 0.9, 1.0, "#2a2450");
    rect(px + 0.9, py - 10.4, 0.9, 1.0, "#2a2450");
    restore();
}

// The walker goes once round the wall: along the front, up the east side, back along the behind, down the west side.
fn path(t: f64) -> f64, f64 {
    let w = 7.6;             // east-west run
    let n = 1.5;             // north-south run
    var s = (t * SPEED) % (2 * (w + n));
    if s < w { return 0.1 + s, 3.95; }
    s = s - w;
    if s < n { return 7.7, 3.95 - s; }
    s = s - n;
    if s < w { return 7.7 - s, 2.45; }
    s = s - w;
    return 0.1, 2.45 + s;
}

fn floor_tiles() {
    // The ground: a diamond with a faint grid.
    quad(sx(0.0, 0.0), sy(0.0, 0.0, 0.0), sx(8.0, 0.0), sy(8.0, 0.0, 0.0), sx(8.0, 7.0), sy(8.0, 7.0, 0.0), sx(0.0, 7.0), sy(0.0, 7.0, 0.0), "#233a5c");
    for i in 9 {
        let a = i * 1.0;
        line(sx(a, 0.0), sy(a, 0.0, 0.0), sx(a, 7.0), sy(a, 7.0, 0.0), "#3b5a86");
    }
    for j in 8 {
        let b = j * 1.0;
        line(sx(0.0, b), sy(0.0, b, 0.0), sx(8.0, b), sy(8.0, b, 0.0), "#3b5a86");
    }
}

export "isometric-sort" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let sort_on = toggle("sort");
    let split = toggle("split");
    let keys = toggle("keys");

    // The things in the order they were created: a front pillar, the wall, the two gate pillars, the walker last.
    var items = [Item { 0, 0, 0, 0, 0, 0 }; 14];
    var count = 0;
    items[count] = Item { 5.7, 5.9, 0.7, 0.7, 3.0, 0 };
    count = count + 1;
    if split {
        for i in 6 {
            items[count] = Item { 1.1 + 0.9 * i, 2.95, 0.9, 0.6, 1.2, 1 };
            count = count + 1;
        }
    } else {
        items[count] = Item { 1.1, 2.95, 5.4, 0.6, 1.2, 1 };
        count = count + 1;
    }
    items[count] = Item { 0.4, 2.9, 0.7, 0.7, 3.0, 0 };
    count = count + 1;
    items[count] = Item { 6.5, 2.9, 0.7, 0.7, 3.0, 0 };
    count = count + 1;
    let wx, wy = path(time % LOOP);
    items[count] = Item { wx, wy, 0.0, 0.0, 0.0, 2 };
    count = count + 1;

    // Sort by key, farthest first, so nearer things are drawn over them. Without it: creation order.
    if sort_on {
        for i in count {
            for j in count - 1 {
                if key_of(items[j]) > key_of(items[j + 1]) {
                    let tmp = items[j];
                    items[j] = items[j + 1];
                    items[j + 1] = tmp;
                }
            }
        }
    }

    rect(0, 0, 160, 100, "#12132e");
    floor_tiles();
    for i in count {
        let it = items[i];
        if it.kind == 2 { walker(it.x, it.y, time); } else { draw_box(it); }
    }

    if keys {
        for i in count {
            let it = items[i];
            let fx = it.x + it.w / 2;
            let fy = it.y + it.d / 2;
            let lx = sx(fx, fy);
            let ly = sy(fx, fy, 0.0);
            ell(lx, ly, 0.9, 0.9, "#ffd447");
            label_number(key_of(it), 1, lx, ly + 1.5, "#ffffff", 3.4, 1.0);
        }
    }

    if !sort_on {
        label("Creation order", 5, 91, "#ff7a7a", 5.0);
    } else if !split {
        label("Sorted, wall has one key", 5, 91, "#ffb35c", 5.0);
    } else {
        label("Sorted, wall split", 5, 91, "#8ae2cf", 5.0);
    }
    if keys { label("key = feet x + y", 155, 91, "#ffffffbb", 4.0, 2.0); }
}
