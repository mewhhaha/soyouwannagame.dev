namespace particles_lesson;
import stage;
import std;
import math;

struct Particle { x: f64, y: f64, vx: f64, vy: f64, life: f64 }
var particles: Particle[>..] = [];
fn advance(x: f64, y: f64, dt: f64) {
    for i in 3 { particles.push(Particle { x, y, random_unit() * 60 - 30, -50 - random_unit() * 50, 1.0 }); }
    var alive = 0;
    for p in particles {
        var q = p;
        q.vy += 170 * dt;
        q.x += q.vx * dt;
        q.y += q.vy * dt;
        q.life -= dt * 0.9;
        if q.life > 0 {
            particles[alive] = q;
            alive += 1;
        }
    }
    particles.pop_n(particles.len - alive);
}

export "particles" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let x = if hover { px } else { 80 + sin(time) * 30 };
    let y = if hover { py } else { 66.0 };
    if dt > 0 {
        advance(x, y, dt);
    }
    else if particles.len == 0 { for i in 40 { advance(x, y, 0.03); } }
    for p in particles {
        opacity(clamp(p.life * 1.5, 0.0, 1.0));
        rect(p.x, p.y, 2, 2, if p.life > 0.65 { WHITE } else if p.life > 0.35 { SUN } else { MAG });
    }
    opacity(1);
    ring(x, y, 5, LINE, 2, 2);
    cross(floor(x + 0.5), floor(y + 0.5), WHITE, 2);
}
