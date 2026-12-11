namespace attack_tokens_lesson;
import stage;
import kit;
import std;
import math;

let LOOP = 8.0;
let CX = 80.0;
let CY = 54.0;
let RING = 32.0;      // where waiting enemies circle
let NEAR = 12.0;      // striking distance
let APPROACH = 0.45;  // seconds to close in
let WINDUP = 0.4;     // the telegraph the player can react to
let STRIKE = 0.15;
let RETREAT = 0.45;
let HIT = APPROACH + WINDUP;                 // the moment the fist lands
let ATTACK = HIT + STRIKE + RETREAT;
let HAND_OUT = 0.25;  // the director waits this long between handing out tokens
let ORBIT = PI / 12;  // radians per second; a third of a turn per loop, so the ring lines up again

struct Enemy { attack: f64 = -1 }  // seconds into its attack, or -1 while circling without a token
struct World {
    tokens: f64 = -1, free: i64 = 0, next: i64 = 0, wait: f64 = 0.3, aim: f64 = -PI / 2,
    enemies: Enemy[6] = [Enemy {}; 6], hits: f64[2][24] = [[-9.0, 0.0]; 24], hit_count: i64 = 0,
}
var w = World {};
var hero = CourierTurn {};

// The director: a free token goes to the next enemy in turn that is only circling.
// Holders close in, strike once, back off and hand the token back.
fn director_step() {
    w.wait -= STEP;
    if w.free > 0 && w.wait <= 0 {
        for tries in 6 {
            let i = w.next;
            w.next = (w.next + 1) % 6;
            if w.enemies[i].attack < 0 {
                w.enemies[i].attack = 0;
                w.free -= 1;
                w.wait = HAND_OUT;
                break;
            }
        }
    }
    for &e, i in w.enemies {
        if e.attack < 0 { continue; }
        let before = e.attack;
        e.attack += STEP;
        // The player turns to face each wind-up, and every strike lands.
        if before < APPROACH && e.attack >= APPROACH { w.aim = angle_of(i); }
        if before < HIT && e.attack >= HIT {
            w.hits[w.hit_count % 24] = [sim_time(), angle_of(i)];
            w.hit_count += 1;
        }
        if e.attack >= ATTACK {
            e.attack = -1;
            w.free += 1;
        }
    }
}

fn angle_of(i: i64) -> f64 { i * PI / 3 + ORBIT * sim_time() }

// Distance from the player `a` seconds into an attack.
fn reach(a: f64) -> f64 {
    if a < 0 { return RING; }
    if a < APPROACH { return mix_value(RING, NEAR, ease_in_out(a / APPROACH)); }
    if a < HIT { return NEAR + 2 * (a - APPROACH) / WINDUP; }  // lean back to swing
    if a < HIT + STRIKE { return NEAR - 2; }
    return mix_value(NEAR, RING, ease_in_out((a - HIT - STRIKE) / RETREAT));
}

// An inmate seen from above, facing +x: orange shoulders, dark hair, two fists.
fn inmate(x: f64, y: f64, facing: f64, punch: f64) {
    save();
    translate(x, y);
    rotate(facing);
    ell(0.8, 0.8, 4.2, 5.6, "rgba(0,0,0,0.35)");
    ell(2.4 + 2.5 * punch, -3.2, 1.3, 1.3, "#e8b08a");
    ell(2.4, 3.2, 1.3, 1.3, "#e8b08a");
    ell(0, 0, 3, 4.8, "#e07b39");
    ell(-0.6, 0, 1.6, 3.9, "#b95e25");
    ell(0.4, 0, 2.1, 2.1, "#2a1d1a");
    restore();
}

export "attack-tokens" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let tokens = number_control("tokens", 2);
    if tokens != w.tokens { clock.started = false; }  // replay from the start with the new count
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World { tokens: tokens, free: tokens as i64, .. }; }
    for i in steps {
        tick(Input {});
        director_step();
    }

    draw_image("bg/spires.webp");
    let t = sim_time();
    for e, i in w.enemies {
        let angle = angle_of(i);
        let r = reach(e.attack);
        let x = CX + r * cos(angle);
        let y = CY + r * sin(angle);
        if e.attack >= 0 { ring(x, y, 6.5, GOLD); }  // holds a token
        // The wind-up glows so the player can see the hit coming.
        let windup = clamp((e.attack - APPROACH) / WINDUP, 0.0, 1.0);
        if windup > 0 && e.attack < HIT + STRIKE {
            additive(true);
            opacity(0.9 * windup);
            glow(x, y, 10, 255, 212, 71);
            opacity(1);
            additive(false);
        }
        let punch = if e.attack >= HIT && e.attack < HIT + STRIKE { 1.0 } else { 0.0 };
        inmate(x, y, angle + PI, punch);
    }
    steer_courier(hero, time, CX, CY, 0, 0, w.aim);
    draw_steering_courier(hero);

    // Each hit flashes the player red and bursts where the fist landed.
    for h in w.hits {
        let age = t - h[0];
        if age < 0 || age > 0.2 { continue; }
        opacity(1 - age / 0.2);
        ell(CX, CY, 7, 7, "rgba(255,93,108,0.5)");
        ring(CX, CY, 6 + 30 * age, RED);
        save();
        translate(CX + 6 * cos(h[1]), CY + 6 * sin(h[1]));
        rotate(PI / 4);
        cross(0, 0, WHITE, 2 + 10 * age);
        restore();
        opacity(1);
    }
    // Pressure meter: one pip per recent hit, newest on the left, fading as it ages.
    rect(2, 2, 43, 10, "rgba(14,15,38,0.85)");
    var slot = 0;
    for n in min(w.hit_count, 24) {
        let age = t - w.hits[(w.hit_count - 1 - n) % 24][0];
        if age > 1.6 || slot > 7 { continue; }
        opacity(1 - age / 1.6);
        rect(4 + slot * 5, 4, 4, 6, RED);
        slot += 1;
    }
    opacity(1);
    // The director's tokens: lit while free, dim while an enemy holds one.
    let plate = 7 * tokens + 4;
    rect(156 - plate, 2, plate, 10, "rgba(14,15,38,0.85)");
    for k in tokens as i64 {
        let x = 152 - k * 7;
        ell(x, 7, 2.2, 2.2, if k < w.free { GOLD } else { "#5a4d2c" });
    }
}
