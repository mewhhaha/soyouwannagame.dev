import stage;
import std;
import math;

// Side views built from miniatures. X runs along the stage, z is height (100 at the top of the
// stage, 0 at the bottom) and y comes out toward the viewer. The front plane, y = 0, lines up
// with the flat stage, so a game that runs in stage units can be drawn without converting.

// The world leans back by this angle and the camera leans with it. Nothing moves on screen,
// but the sun, which comes from above and behind, now reaches the fronts of things.
let LEAN = 0.95;
var side_look = 0.18;

fn high(y: f64) -> f64 { return 100 - y; }
fn lean_y(y: f64, z: f64) -> f64 { return y * cos(LEAN) - z * sin(LEAN); }
fn lean_z(y: f64, z: f64) -> f64 { return y * sin(LEAN) + z * cos(LEAN); }

// Start a side view. look is how far the camera looks down, which shows the tops of things.
fn side3(t: f64, look: f64, sky: const u8[:], horizon: const u8[:]) {
    side_look = look;
    scene3(t, 0, look + LEAN, 1.0 / cos(look), sky, horizon, 80, lean_y(0, 50), lean_z(0, 50), 1400);
    push3(0, 0, 0, 0, LEAN);
}
fn finish_side3() { pop3(); finish3(); }

fn side_light(x: f64, y: f64, z: f64, reach: f64) { light3(x, lean_y(y, z), lean_z(y, z), reach); }

// The camera zooms in a touch to keep heights exact, so x needs a small correction.
fn side_x(x: f64) -> f64 { return 80 + (x - 80) / cos(side_look); }
fn unside_x(px: f64) -> f64 { return 80 + (px - 80) * cos(side_look); }

// ---- Turning a grid of cells into few blocks ----

struct Slab { x: i64 = 0, y: i64 = 0, w: i64 = 0, h: i64 = 0, kind: i64 = 0 }
var slabs: Slab[6000] = [Slab {}; 6000];
var slab_count = 0;
var taken: u8[16000] = [0; 16000];

// Cover every cell that is not 0 with rectangles of one kind: run right as far as the kind
// lasts, then down as long as the whole row matches. No row is taller than most.
fn find_slabs(cells: const u8[:], cols: i64, rows: i64, most: i64) {
    slab_count = 0;
    for i in cols * rows { taken[i] = 0; }
    for y in rows {
        var x = 0;
        while x < cols {
            let i = y * cols + x;
            let k = cells[i];
            if k == 0 || taken[i] == 1 || slab_count >= 6000 { x += 1; continue; }
            var wide = 1;
            while x + wide < cols && cells[i + wide] == k && taken[i + wide] == 0 { wide += 1; }
            var tall = 1;
            while y + tall < rows && tall < most {
                var same = true;
                for n in wide {
                    let j = i + tall * cols + n;
                    if cells[j] != k || taken[j] == 1 { same = false; break; }
                }
                if !same { break; }
                tall += 1;
            }
            for m in tall { for n in wide { taken[i + m * cols + n] = 1; } }
            slabs[slab_count] = Slab { x, y, wide, tall, k };
            slab_count += 1;
            x += wide;
        }
    }
}
