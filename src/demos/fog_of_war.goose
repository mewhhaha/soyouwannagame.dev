namespace fog_of_war_lesson;
import stage;
import std;
import math;

const SIGHT = 22.0;
let ROUTE = [[17.0, 75.0], [50.0, 75.0], [50.0, 28.0], [103.0, 28.0], [103.0, 66.0], [142.0, 66.0]];

// How far a tile is from one leg of the route. It was explored if that leg passed within sight.
fn from_leg(x: f64, y: f64, ax: f64, ay: f64, bx: f64, by: f64) -> f64 {
    let dx = bx - ax;
    let dy = by - ay;
    let length_sq = dx * dx + dy * dy;
    var along = 0.0;
    if length_sq > 0.0 {
        along = clamp(((x - ax) * dx + (y - ay) * dy) / length_sq, 0.0, 1.0);
    }
    return hypot(x - ax - along * dx, y - ay - along * dy);
}

// Distance to the nearest point of the whole route, to keep woods and lakes off the road.
fn from_road(x: f64, y: f64) -> f64 {
    var best = 999.0;
    for i in 5 { best = min(best, from_leg(x, y, ROUTE[i][0], ROUTE[i][1], ROUTE[i + 1][0], ROUTE[i + 1][1])); }
    return best;
}

fn land(x: f64, y: f64, i: i64) {
    let k = scenic_seed(i);
    let lake = hypot((x - 77) / 17, (y - 54) / 13) < 1;
    let road = from_road(x, y) < 4;
    let hill = hypot((x - 138) / 26, (y - 20) / 20) < 1;
    if lake {
        shape3(BLOCK, x, y, -4, 8, 8, 5, "#36a9d8", WAVES);
        return;
    }
    let high = if hill { 2 + 5 * k } else { 0.8 * k };
    shape3(BLOCK, x, y, -4 + high / 2, 7.9, 7.9, 8 + high, if road { "#e6bd79" } else if hill { "#a9a28f" } else if k < 0.5 { "#8dcc5b" } else { "#7cbf55" }, GRAIN);
    if road { return; }
    if hill {
        if k > 0.4 { shape3(PEAK, x, y, 6 + high, 9, 9, 9 + 7 * k, "#8d8a8c", GRAIN); shape3(PEAK, x, y, 9.4 + high + 3.6 * k, 4, 4, 5, "#ffffff"); }
    } else if k > 0.55 {
        pine3(x + 2 * k - 1, y, 0.6, 0.55 + 0.3 * k);
    }
}

// A cloud sits on every tile that nobody has seen, and thins out as sight reaches it.
fn cloud(x: f64, y: f64, i: i64, size: f64, t: f64) {
    if size < 0.04 { return; }
    let k = scenic_seed(i + 400);
    let puff = 0.4 * sin(t * 0.9 + i);
    shape3(ROCK, x, y, 9 + 3 * k + puff, 13 * size, 11.5 * size, 9 * size, if k < 0.5 { "#a9b6ea" } else { "#9fade4" }, GHOST, k * 6);
}

fn camp(x: f64, y: f64, t: f64, i: i64) {
    // Raiders move about, so memory cannot tell you where they are now.
    let a = t * 0.8 + i * 2;
    push3(x + 4 * cos(a), y + 2.4 * sin(a), 0.6, atan2(2.4 * cos(a), -4 * sin(a)), 0, 0, 0.62);
    scout3(t * 6, "#b8433f", "#6c9a48", true);
    carbine3();
    for s in 2 { shape3(CONE, 0, s * 7 - 3.5, 14, 2, 2, 4, "#fff0cc"); }
    pop3();
}

export "fog-of-war" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let progress = min((time + 2.0) % 6.0, 5.0);
    let leg = min(progress as i64, 4);
    let a = ROUTE[leg];
    let b = ROUTE[leg + 1];
    let x = mix_value(a[0], b[0], progress - leg);
    let y = mix_value(a[1], b[1], progress - leg);
    let memory = toggle("memory");

    scene3(time, 0, 0.98, 0.96, "#a9b7e6", "#a9b7e6", 80, 49, 0, 420);
    // Remembered ground is dim. Only the light around the scout shows the world as it is now.
    night3(0.5);
    for s in 2 { torch3(x, y, 24, 0, PI, SIGHT, "#fff3d6", 0.35); }
    shape3(BLOCK, 80, 52, -9, 420, 330, 4, "#7f8cc0");
    for i in 260 {
        let cx = i % 20 * 8 + 4.0;
        let cy = i / 20 * 8 + 4.0;
        var near = hypot(cx - x, cy - y);
        if memory {
            for k in 0..leg + 1 {
                let ex = if k == leg { x } else { ROUTE[k + 1][0] };
                let ey = if k == leg { y } else { ROUTE[k + 1][1] };
                near = min(near, from_leg(cx, cy, ROUTE[k][0], ROUTE[k][1], ex, ey));
            }
        }
        let hidden = clamp((near - SIGHT + 3) / 6, 0.0, 1.0);
        if hidden < 0.96 { land(cx, cy, i); }
        cloud(cx, cy, i, hidden, time);
    }
    for i in 46 {
        // Cloud rolls on past the edge of the map.
        let side = i % 2;
        let k = i / 2;
        if k < 12 { cloud(-2 + k * 15.0, side * 116 - 7.0, i, 1.5, time); } else { cloud(side * 174 - 7.0, (k - 12) * 11 - 2.0, i, 1.5, time); }
    }
    lodge3(145, 58, 0.6, 0.85, "#d2523f");
    lodge3(131, 76, 0.6, 0.8, "#3f7fc4");
    // Things that move are only drawn in sight.
    unseen3(true);
    camp(34, 60, time, 0);
    camp(66, 34, time, 1);
    camp(90, 14, time, 2);
    camp(116, 48, time, 3);
    camp(124, 72, time, 4);
    unseen3(false);

    let turn = atan2(b[1] - a[1], b[0] - a[0]);
    push3(x, y, 0.6, turn, 0, 0, 0.85);
    scout3((progress * 40) * 0.6, "#2f8fd8", "#ffd45c", false);
    rod3(-3, 0, 6, -3, 0, 19, 0.4, "#8a5a3a");
    shape3(BLOCK, -6, 0, 17, 6, 0.6, 4, "#ff5f6d", 0, 0.2 * sin(time * 8));
    pop3();
    hoop3(x, y, 1.2, SIGHT, 0.3, "#fff0b8", NEON);
    finish3();
    round_rect(3, 3, 53, 9.4, 2.4, "rgba(24,28,66,0.90)");
    label(if memory { "MEMORY ON" } else { "SIGHT ONLY" }, 29.5, 5.4, if memory { "#8df5c8" } else { "#ffd97c" }, 4.8, 1);
}
