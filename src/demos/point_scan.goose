namespace point_scan_lesson;
import stage;
import std;
import math;

// Each sample is a point in a bent tunnel. Keep its depth through the
// perspective divide so a scan can travel down the passage.
export "point-scan" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    // Look down the tunnel. A focal length of 94 projects a sample to 94*x/z.
    let eye = sin(t*0.55)*2 + 22*angle3();
    scene3(t, 0, 0, 94.0/44, "#050621", "#0a0a18", eye, -44, 0, 44);
    let reach = if hover { 8 + px*0.54 } else { 8 + (t*22)%88 };
    let keep = toggle("persist");
    let samples = number_control("rays", 52) as i64;
    let colours = ["#ff6149", "#ffad47", "#fff58c", "#7dea94", "#33e3ea", "#479fff", "#916dfa", "#f874ee"];
    for layer in 88 {
        let z = 94.0 - layer;
        let age = reach - z;
        if age < 0 || (!keep && age > 12) { continue; }
        let bend = 7*sin(z*0.09) + 0.11*z;
        for i in samples {
            let a = (i + 0.38*scenic_seed(layer*99 + i))*2*PI/samples;
            let ridge = sin(z*0.4 + sin(a*5)) + 0.55*cos(8*a + z*0.31);
            let r = 12 + ridge + 1.6*scenic_seed(i*14 + layer*55);
            let x = r*cos(a) + bend;
            // Cut a flat floor through the lower part of each rock ring.
            let y = min(r*sin(a), 6 + 0.8*sin(z*0.18) + 0.32*cos(x*2));
            let diameter = clamp(0.35, 0.0058*z, 0.032*z);
            let c = colours[min(7, floor((z - 7)/9) as i64)];
            shape3(GEM, x, -z, -y, diameter, diameter, diameter, if age < 1.6 { WHITE } else { c }, NEON);
        }
    }
    finish3();
    round_rect(6, 81, 148, 16, 2, "#080819c9");
    for i in 8 { rect(10 + i*17.5, 92, 17, 1.7, colours[i]); }
    let marker = 10 + (reach - 8)*140/88;
    rect(marker, 89, 1, 7, WHITE);
    label("NEAR", 9, 83, WHITE, 4);
    label("FAR", 150, 83, WHITE, 4, 2);
}
