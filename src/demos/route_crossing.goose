namespace route_crossing_lesson;
import stage;
import std;
import math;

// Signed area tells which side of a directed line a point lies on.
struct Point { x: f64, y: f64 }

fn side(a: Point, b: Point, p: Point) -> f64 {
    return (b.x - a.x)*(p.y - a.y) - (b.y - a.y)*(p.x - a.x);
}

fn crosses(a: Point, b: Point, c: Point, d: Point) -> bool {
    return side(a, b, c)*side(a, b, d) < 0 && side(c, d, a)*side(c, d, b) < 0;
}

fn planet(p: Point, r: f64, c: const u8[:]) {
    radial_glow(p.x, p.y, r*2.1, c, "#00000000");
    ell(p.x, p.y, r, r, c);
    ell(p.x + r*0.22, p.y + r*0.18, r*0.8, r*0.8, "#11192cb3");
    ell(p.x - r*0.38, p.y - r*0.54, r*0.2, r*0.11, "#ffffff99");
}

fn traffic(a: Point, b: Point, t: f64) {
    line_w(a.x, a.y, b.x, b.y, "#83ead8", 0.85);
    for i in 3 {
        let u = (t*0.26 + i/3.0)%1;
        let x = mix_value(a.x, b.x, u);
        let y = mix_value(a.y, b.y, u);
        radial_glow(x, y, 4, MINT, "#00000000");
        ell(x, y, 0.95, 0.95, WHITE);
    }
}

export "route-crossing" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    grad_rect(0, 0, 160, 100, "#100e29", "#242859");
    stage_stars(t);
    radial_glow(116, 65, 57, "#e567ff45", "#00000000");
    let a = Point {16, 66};
    let b = Point {if hover { px } else { 136.0 }, if hover { py } else { number_control("latitude", 31) }};
    let c = Point {58, 20}; let d = Point {97, 70};
    let blocked = toggle("block") && crosses(a, b, c, d);
    traffic(c, d, t);
    if blocked { line_w(a.x, a.y, b.x, b.y, RED, 1.4, 3, 2); }
    else { traffic(a, b, t + 1.5); }
    planet(a, 10, "#f9b350");
    planet(c, 7, "#7ddcca");
    planet(d, 11, "#9576ff");
    planet(b, 8, if blocked { RED } else { MINT });
    label(if blocked { "ROUTES CROSS" } else { "LINK OPEN" }, 80, 87, if blocked { PINK } else { MINT }, 5.5, 1);
}
