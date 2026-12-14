namespace point_scan_lesson;
import stage;
import std;
import math;

// Each sample is a point in a bent tunnel. Keep its depth through the
// perspective divide so a scan can travel down the passage.
export "point-scan" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    grad_rect(0, 0, 160, 100, "#060619", "#0b0d1e");
    let reach = if hover { 8 + px*0.54 } else { 8 + (t*22)%88 };
    let keep = toggle("persist");
    let samples = number_control("rays", 52) as i64;
    let colours = ["#ff6149", "#ffad47", "#fff58c", "#7dea94", "#33e3ea", "#479fff", "#916dfa", "#f874ee"];
    let eye = sin(t*0.55)*2;
    for layer in 88 {
        let z = 94.0 - layer;
        let age = reach - z;
        if age < 0 || (!keep && age > 12) { continue; }
        let k = 94/z;
        let bend = 7*sin(z*0.09) + 0.11*z;
        for i in samples {
            let a = (i + 0.38*scenic_seed(layer*99 + i))*2*PI/samples;
            let ridge = sin(z*0.4 + sin(a*5)) + 0.55*cos(8*a + z*0.31);
            let r = 12 + ridge + 1.6*scenic_seed(i*14 + layer*55);
            let x = r*cos(a) + bend;
            // Cut a flat floor through the lower part of each rock ring.
            let y = min(r*sin(a), 6 + 0.8*sin(z*0.18) + 0.32*cos(x*2));
            let u = 80 + (x - eye)*k;
            let v = 48 + y*k;
            if u < 0 || u > 160 || v < 0 || v > 100 { continue; }
            let size = clamp(k*0.15, 0.28, 1.26);
            let c = colours[min(7, floor((z - 7)/9) as i64)];
            ell(u, v, size, size, if age < 1.6 { WHITE } else { c });
        }
    }
    round_rect(6, 81, 148, 16, 2, "#080819c9");
    for i in 8 { rect(10 + i*17.5, 92, 17, 1.7, colours[i]); }
    let marker = 10 + (reach - 8)*140/88;
    rect(marker, 89, 1, 7, WHITE);
    label("NEAR", 9, 83, WHITE, 4);
    label("FAR", 150, 83, WHITE, 4, 2);
}
