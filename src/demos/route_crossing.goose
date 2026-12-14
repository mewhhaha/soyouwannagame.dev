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
    shape3(BALL, p.x, p.y, 0, r*2, r*2, r*2, c, PLANET);
    push3(p.x, p.y, 0, 0.3, 1.14);
    hoop3(0, 0, 0, r*1.35, 0.26, c, NEON);
    pop3();
}

fn traffic(a: Point, b: Point, t: f64) {
    rod3(a.x, a.y, 0, b.x, b.y, 0, 0.39, "#72efee", NEON);
    for j in 3 {
        let u = (t*0.26 + j/3.0)%1;
        let x = mix_value(a.x, b.x, u);
        let y = mix_value(a.y, b.y, u);
        shape3(GEM, x, y, 0, 3.8, 2, 2, WHITE, NEON, atan2(b.y - a.y, b.x - a.x));
    }
}

export "route-crossing" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(t, -0.06, 1.22 + angle3(), 0.98, "#0a0b27", "#482858", 80, 49, 0, 465);
    stars3(t);
    for j in 76 {
        let x = scenic_seed(j)*185;
        let y = 126 - x*0.46 + 18*scenic_seed(j + 90);
        let r = 1 + 6*scenic_seed(j + 140);
        shape3(ROCK, x, y, -55 + 12*sin(j*2.3), r, r*0.7, r, "#735470", GRAIN, j*2.0, t*0.25);
    }
    let a = Point {16, 66};
    let b = Point {if hover { pick3(0, px, py) } else { 136.0 }, if hover { pick3(1, px, py) } else { number_control("latitude", 31) }};
    let c = Point {58, 20}; let d = Point {97, 70};
    let blocked = toggle("block") && crosses(a, b, c, d);
    traffic(c, d, t);
    if blocked {
        for j in 23 {
            let u = j/23.0;
            let v = u + 0.026;
            rod3(mix_value(a.x, b.x, u), mix_value(a.y, b.y, u), 0, mix_value(a.x, b.x, v), mix_value(a.y, b.y, v), 0, 0.68, RED, NEON);
        }
    }
    else { traffic(a, b, t + 1.5); }
    planet(a, 10, "#f9b350");
    planet(c, 7, "#7ddcca");
    planet(d, 11, "#9576ff");
    planet(b, 8, if blocked { RED } else { MINT });
    finish3();
    label(if blocked { "ROUTES CROSS" } else { "LINK OPEN" }, 80, 87, if blocked { PINK } else { MINT }, 5.5, 1);
}
