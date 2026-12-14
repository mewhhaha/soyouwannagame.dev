namespace ink_reveal_lesson;
import stage;
import std;
import math;

// A white model on white paper. Test the distance to the paint in
// model space, then project just the marked samples into the picture.
fn height(x: f64, z: f64) -> f64 {
    let tower = abs(abs(x) - 22) < 8 && abs(z) < 8;
    if tower { return 31 + max(0, 11 - 1.6*abs(abs(x) - 22)); }
    if abs(x) < 32 && abs(z) < 5 { return 18.0; }
    return 0;
}

export "ink-reveal" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    rect(0, 0, 160, 100, "#fff9e9");
    let radius = number_control("size", 15);
    let count = number_control("drops", 8) as i64;
    let progress = (t*2.7)%(count + 3);
    let X = [22.0, -24, 0, -12, 28, 14, -26, 22, -36, 38, -14, 48, 4, -43];
    let Y = [24.0, 12, 6, 19, -6, 9, 31, 34, 2, 18, -6, 1, 18, 4];
    let total = min(count, 1 + floor(progress) as i64);
    // Each column faces the viewer. Draw from the back to hide marks
    // on the ground behind the walls.
    for ix in 146 {
        let x = ix*0.8 - 58;
        var prev = 0.0;
        for iz in 70 {
            let z = iz*1.1 - 36;
            let h = height(x, z);
            if h > prev { rect(80 + x*1.4, 64 + z*0.8 - h, 1.2, h, "#fff9e9"); }
            let rise = max(0.0, prev - h);
            for j in (1 + rise as i64) {
                let y = h + j;
                let noise = scenic_seed(ix*131 + iz*7 + j);
                var ink = false;
                for d in total {
                    let cx = if hover && d == 0 { (px - 80)/1.4 } else { X[d] };
                    let cy = if hover && d == 0 { max(0, 69 - py) } else { Y[d] };
                    let r = radius*(0.78 + 0.35*noise);
                    let dx = x - cx;
                    let dy = y - cy;
                    let dz = z - 6;
                    if dx*dx + dy*dy + dz*dz < r*r { ink = true; break; }
                }
                if ink {
                    // Cut a pale arch and windows into the painted facade.
                    let arch = abs(x) < 5 && y < 7 + sqrt(max(0, 25 - x*x));
                    let window = abs(abs(x) - 22) < 1.9 && y > 19 && y < 25;
                    if j > 0 && (arch || window) { continue; }
                    let c = if j == 0 { "#415077" } else { "#151531" };
                    rect(80 + 1.4*x, 64 + z*0.8 - y, 1.25, 1.3, if noise < 0.09 { "#ba4831" } else { c });
                }
            }
            prev = h;
        }
    }
    label("INK", 6, 6, INK, 4);
    label_number(total, 0, 6, 12, "#be4631", 8);
}
