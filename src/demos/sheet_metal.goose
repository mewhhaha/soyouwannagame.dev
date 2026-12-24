namespace sheet_metal_lesson;
import stage;
import tabletop;
import std;
import math;
import vec;
import gfx;

// Sheet metal is a drum skin that can be bent for good. A blow sends a ripple across it. Where
// the ripple bends the metal gently it springs back, and where it bends too far the dent stays.

// ---- how it moves ----
let ACROSS = 150;
let DOWN = 96;
let COUNT = 150 * 96;
let CELL = 0.0200;
let LOOP = 15.0;

fn high() -> f64[:] { tabletop::cells[..COUNT] }                  // where the metal is
fn speed() -> f64[:] { tabletop::cells[COUNT..2 * COUNT] }
fn rest() -> f64[:] { tabletop::cells[2 * COUNT..3 * COUNT] }     // where it wants to be
fn new() -> f64[:] { tabletop::cells[3 * COUNT..4 * COUNT] }      // where it was made to be

var gives = 0.5;             // how easily it bends for good
var strike = double3_0;      // where the hammer is going: across, down, strength
var swing = -1.0;            // seconds into the swing, -1 for no swing
var behind = false;
var beat = 0;

// The bonnet of a small car: a gentle dome with a raised middle, folded down at the rim.
fn shape(x: f64, z: f64) -> f64 {
    let u = x / 1.49;
    let v = z / 0.95;
    let dome = 0.25 * (1 - u * u * 0.8) * (1 - 0.55 * v * v);
    let rib = 0.040 * (tabletop::ramp(abs(x), 0.62 - 0.12 * v, 0.50 - 0.12 * v));
    let rim = pow(abs(u), 9.0) + pow(abs(v), 9.0);
    return dome + rib - 0.19 * min(rim, 1.6);
}
fn new_panel() {
    tabletop::cells.resize(4 * COUNT, 0.0);
    let h = high();
    let r = rest();
    let made = new();
    let v = speed();
    for j in DOWN {
        for i in ACROSS {
            let k = j * ACROSS + i;
            made[k] = shape((i - (ACROSS - 1) / 2.0) * CELL, (j - (DOWN - 1) / 2.0) * CELL);
            h[k] = made[k];
            r[k] = made[k];
            v[k] = 0;
        }
    }
    swing = -1;
}

fn hit(x: f64, z: f64, power: f64) {
    let v = speed();
    let ci = x / CELL + (ACROSS - 1) / 2.0;
    let cj = z / CELL + (DOWN - 1) / 2.0;
    for j in max(1, cj as i64 - 24)..min(DOWN - 1, cj as i64 + 25) {
        for i in max(1, ci as i64 - 24)..min(ACROSS - 1, ci as i64 + 25) {
            let d = ((i - ci) * (i - ci) + (j - cj) * (j - cj)) / 62.0;
            v[j * ACROSS + i] -= power * exp(-d);
        }
    }
}

fn step() {
    let h = high();
    let v = speed();
    let r = rest();
    let made = new();
    let dt = tabletop::TICK / 2;
    let limit = 0.030 - 0.026 * gives;       // how far it can bend and still spring back
    for round in 2 {
        for j in 1..DOWN - 1 {
            for i in 1..ACROSS - 1 {
                let k = j * ACROSS + i;
                // How far each spot is from where it wants to be, compared with its neighbours.
                let off = h[k] - r[k];
                let bend = h[k - 1] - r[k - 1] + h[k + 1] - r[k + 1] + h[k - ACROSS] - r[k - ACROSS] + h[k + ACROSS] - r[k + ACROSS] - 4 * off;
                v[k] += (bend * 9500 - off * 900 - v[k] * 7.5) * dt;
            }
        }
        for j in 1..DOWN - 1 {
            for i in 1..ACROSS - 1 {
                let k = j * ACROSS + i;
                h[k] += v[k] * dt;
                // Bent too far: the part beyond the limit becomes its new shape.
                let off = h[k] - r[k];
                let over = abs(off) - limit;
                if over > 0 { r[k] += copysign(over * 0.5, off); }
                // While the metal still shakes, a sharp bend spreads into the metal beside it.
                if abs(v[k]) > 0.10 {
                    let dent = r[k] - made[k];
                    let beside = r[k - 1] - made[k - 1] + r[k + 1] - made[k + 1] + r[k - ACROSS] - made[k - ACROSS] + r[k + ACROSS] - made[k + ACROSS];
                    r[k] += (beside * 0.25 - dent) * 0.10;
                }
            }
        }
    }
}

// ---- how it looks ----
let METAL_FS = embed_shader("frag", tabletop::FRAG_HEAD, tabletop::BLOCK, tabletop::TOOLS, """
    layout(location = 0) in vec3 world;
    layout(location = 1) in vec3 normal;
    layout(location = 2) in vec4 local;
    layout(location = 3) flat in int paint_number;
    struct Tool { vec4 a; vec4 b; };
    layout(set = 3, binding = 1) uniform Metal { vec4 look; Tool hammer; };  // mirror, bare metal, show dents

    // A repair shop has a board of bright strips over the car. Straight strips mean straight
    // metal. The strips are close, so where on the panel you look matters as well as the tilt.
    vec3 shop(vec3 p, vec3 d, float blur) {
        vec3 col = mix(vec3(0.030, 0.034, 0.042), vec3(0.11, 0.12, 0.14), smoothstep(-0.2, 0.9, d.y));
        col += vec3(0.16, 0.075, 0.03) * smoothstep(0.35, -0.1, d.y);
        if (d.y > 0.02) {
            float t = (3.1 - p.y) / d.y;
            vec2 q = p.xz + d.xz * t;
            float soft = 0.018 + blur * t + 0.010 * t;
            float strip = smoothstep(0.17 + soft, 0.17 - soft, abs(fract(q.y / 0.95 + 0.18) - 0.5) * 0.95);
            float board = smoothstep(4.0 + soft, 4.0 - soft, abs(q.x)) * smoothstep(-7.4 - soft, -7.4 + soft, q.y) * smoothstep(2.4 + soft, 2.4 - soft, q.y);
            col += strip * board * vec3(1.0, 0.96, 0.90) * 2.6;
            // A big door stands open on the left, with evening light behind it.
            float door = smoothstep(-5.4, -6.2, q.x) * smoothstep(3.5, 2.5, abs(q.y + 1.0)) * smoothstep(-15.0, -9.0, q.x);
            col += door * vec3(1.0, 0.55, 0.26) * 1.1;
        }
        return col;
    }
    // The hammer shows in the paint too. It is a round head, so a ball is close enough.
    float hammer_there(vec3 p, vec3 d) {
        vec3 m = p - hammer.a.xyz;
        float b = dot(m, d), c = dot(m, m) - hammer.a.w * hammer.a.w;
        float handle = 0.0;
        vec3 w = hammer.b.xyz - hammer.a.xyz;
        vec3 u = cross(d, w);
        float s = abs(dot(m, normalize(u))), z = dot(cross(-m, d), u) / max(dot(u, u), 1e-5);
        if (z > 0.0 && z < 1.0 && dot(hammer.a.xyz + w * z - p, d) > 0.0) handle = smoothstep(0.050, 0.036, s);
        return max(b < 0.0 && b * b > c ? 1.0 : 0.0, handle);
    }
    void main() {
        vec3 n = normalize(normal), v = normalize(eye.xyz - world), l = toward.xyz;
        if (n.y < 0.0) n = -n;
        n = normalize(n - v * min(dot(n, v) * 1.05, 0.0));
        float open = sunlight(world + n * 0.02), seen = open_sky(world + n * 0.03);
        vec3 d = reflect(-v, n);
        bool bare = look.y > 0.5;
        vec3 paint = bare ? vec3(0.62, 0.64, 0.67) : vec3(0.36, 0.008, 0.010);
        float facing = max(dot(n, v), 0.0), edge = pow(1.0 - facing, 5.0);
        vec3 col;
        vec3 mirror = shop(world, d, bare ? 0.035 : 0.002);
        mirror = mix(mirror, vec3(0.016, 0.014, 0.013), hammer_there(world, d));
        if (bare) {
            float brush = noise(vec2(world.x * 9.0, world.z * 420.0));
            col = paint * (mirror * (0.80 + 0.35 * brush) + skylight() * 0.10 * seen);
            col += paint * sunshine() * pow(max(dot(n, normalize(l + v)), 0.0), 40.0) * open * 0.5;
        } else {
            // Colour under a clear, hard skin, with tiny flakes that wink in the colour.
            float flake = hash(floor(world.xz * 520.0));
            col = paint * (sunshine() * max(dot(n, l), 0.0) * open * 0.55 + skylight() * 0.5 * seen) * (0.55 + 0.45 * facing);
            col += paint * vec3(1.6, 1.2, 1.0) * pow(facing, 3.0) * step(0.93, flake) * 0.10 * (open + 0.4);
            col += mirror * look.x * (0.17 + 0.83 * edge);
            col += look.x * sunshine() * pow(max(dot(n, normalize(l + v)), 0.0), 700.0) * open * 2.5;
        }
        if (look.z > 0.5) {
            float dent = local.w;
            vec3 tint = dent < 0.0 ? mix(vec3(0.16, 0.17, 0.19), vec3(1.0, 0.40, 0.03), clamp(-dent * 14.0, 0.0, 1.0)) : mix(vec3(0.16, 0.17, 0.19), vec3(0.05, 0.55, 1.0), clamp(dent * 14.0, 0.0, 1.0));
            col = tint * (0.45 + 1.0 * max(dot(n, l), 0.0)) + 0.10 * mirror;
        }
        color = vec4(film(col), 1.0);
    }
""");

struct Look { look: float4, a: float4, b: float4 }
var metal_pass = gfx::Pipeline { 0 };
var panel = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var things = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var hammer = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
let LIFT = 0.42;             // how high the panel stands on its blocks

fn build() {
    metal_pass = tabletop::solid_shader(tabletop::SOLID_VS, METAL_FS);
    panel = tabletop::grid_mesh(ACROSS, DOWN, false);
    tabletop::shape_begin();
    for k in 4 {
        let x = if k % 2 == 0 { -1.05 } else { 1.05 };
        let z = if k < 2 { -0.55 } else { 0.55 };
        tabletop::add_box(double3 { x, 0.17, z }, double3 { 0.16, 0.17, 0.16 }, 0.02, 0);
        tabletop::add_box(double3 { x, 0.38, z }, double3 { 0.19, 0.045, 0.19 }, 0.03, 1);
    }
    // A tin of polish, a cloth and two bolts.
    tabletop::add_lathe(double3 { -1.95, 0.0, 0.55 }, double3 { 0.0, 1.0, 0.0 }, [double2 { 0.0, 0.0 }, double2 { 0.0, 0.22 }, double2 { 0.015, 0.235 }, double2 { 0.15, 0.235 }, double2 { 0.155, 0.25 }, double2 { 0.215, 0.25 }, double2 { 0.225, 0.235 }, double2 { 0.225, 0.0 }][..], 2, 48);
    for k in 3 {
        let p = double3 { 1.80 + 0.16 * k, 0.0, 0.80 - 0.20 * (k % 2) };
        tabletop::add_lathe(p, double3 { 0.0, 1.0, 0.0 }, [double2 { 0.0, 0.0 }, double2 { 0.0, 0.075 }, double2 { 0.05, 0.075 }, double2 { 0.055, 0.068 }, double2 { 0.055, 0.0 }][..], 3, 6);
    }
    things = tabletop::bake();
    // The hammer points down -Y. Its handle runs along +Z.
    tabletop::shape_begin();
    let head = [double2 { -0.012, 0.0 }, double2 { -0.012, 0.060 }, double2 { 0.0, 0.092 }, double2 { 0.03, 0.100 }, double2 { 0.09, 0.098 }, double2 { 0.13, 0.066 }, double2 { 0.22, 0.066 },
                double2 { 0.25, 0.088 }, double2 { 0.36, 0.088 }, double2 { 0.39, 0.060 }, double2 { 0.42, 0.060 }];
    tabletop::add_lathe(double3_0, double3 { 0.0, 1.0, 0.0 }, head[..], 0, 40);
    tabletop::add_ball(double3 { 0.0, 0.47, 0.0 }, double3 { 0.085, 0.085, 0.085 }, 0);
    tabletop::add_lathe(double3 { 0.0, 0.30, -0.13 }, double3 { 0.0, 0.0, 1.0 }, [double2 { 0.0, 0.0 }, double2 { 0.0, 0.040 }, double2 { 0.25, 0.040 }, double2 { 0.8, 0.034 }, double2 { 1.35, 0.052 }, double2 { 1.80, 0.055 }, double2 { 1.86, 0.045 }, double2 { 1.88, 0.0 }][..], 1, 24, 1.0, 3);
    hammer = tabletop::bake();
}

fn send_panel() {
    let h = high();
    let made = new();
    let verts .= tabletop::verts;
    verts.clear();
    for j in DOWN {
        for i in ACROSS {
            let k = j * ACROSS + i;
            verts.push(tabletop::Vert { tabletop::four((i - (ACROSS - 1) / 2.0) * CELL, LIFT + h[k], (j - (DOWN - 1) / 2.0) * CELL, 0), tabletop::four(0, 0, 0, h[k] - made[k]) });
        }
    }
    tabletop::grid_normals(verts[..], ACROSS, DOWN, false);
    tabletop::send(panel);
}

struct Blow { t: f64, x: f64, z: f64, power: f64, behind: bool }
let BLOWS = [Blow { 1.0, -0.55, 0.10, 0.9, false }, Blow { 3.0, 0.42, 0.30, 1.15, false }, Blow { 5.0, 0.62, -0.38, 0.75, false }, Blow { 6.2, 0.10, -0.12, 0.75, false },
             Blow { 7.4, -0.95, 0.42, 1.0, false }, Blow { 9.6, -0.55, 0.10, 1.05, true }, Blow { 11.2, 0.42, 0.30, 1.2, true }];
let DROP = 0.26;             // seconds from the top of the swing to the metal

export "sheet-metal" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if metal_pass.id == 0 { build(); }
    gives = number_control("soft", 0.5);

    let eye = double3 { 0.35 * sin(time * 0.35), 2.45, 2.75 };
    let cam = tabletop::camera(eye, double3 { 0.0, 0.50, 0.02 }, 0.340);
    let tapped = press_x() >= 0;
    let steps, reset = tabletop::advance(time, dt, LOOP, tapped, 9.0);
    if reset { new_panel(); }
    if tapped {
        let look = tabletop::ray(cam, press_x(), press_y());
        // Walk along the line of sight until it goes under the metal.
        var p = eye + look * ((LIFT + 0.45 - eye.y) / look.y);
        for i in 60 { if p.y > LIFT + shape(p.x, p.z) { p += look * 0.02; } }
        strike = double3 { clamp(p.x, -1.32, 1.32), clamp(p.z, -0.80, 0.80), 0.4 + 1.3 * number_control("power", 0.5) };
        behind = toggle("behind");
        swing = 0;
    }
    for i in steps {
        let t = tabletop::script_time();
        if !tabletop::someone_plays() {
            for b in BLOWS {
                if abs(t - (b.t - DROP)) < 0.0042 && (swing < 0 || swing > DROP) {
                    strike = double3 { b.x, b.z, b.power * (0.35 + 1.3 * number_control("power", 0.5)) };
                    behind = b.behind;
                    swing = 0;
                }
            }
        }
        if swing >= 0 {
            let before = swing;
            swing += tabletop::TICK;
            if before < DROP && swing >= DROP { hit(strike.x, strike.y, strike.z * (if behind { -2.6 } else { 2.6 })); }
            if swing > 1.0 { swing = -1; }
        }
        step();
        tabletop::step_script();
    }
    send_panel();

    tabletop::begin(cam, tabletop::Light { toward: double3 { -0.45, 0.90, -0.10 }, sun: 1.5, sky: 0.55, colour: double3 { 1.0, 0.93, 0.84 } }, tabletop::BENCH, time, -2.9);
    let paints = [float4 { 0.42, 0.24, 0.11, -0.1 }, float4 { 0.05, 0.05, 0.055, 0.1 }, float4 { 0.06, 0.24, 0.42, 0.8 }, float4 { 0.62, 0.62, 0.64, 1.8 }, float4_0, float4_0, float4_0, float4_0];
    let tool = [float4 { 0.66, 0.67, 0.70, 1.86 }, float4 { 0.50, 0.27, 0.11, -0.4 }, float4_0, float4_0, float4_0, float4_0, float4_0, float4_0];
    // The hammer comes down fast, bounces and lifts away. From behind, it works out of sight.
    let shown = swing >= 0 && !behind;
    let k = swing / DROP;
    let after = swing - DROP;
    let up = if after < 0 { 1 - k * k } else { min(1.0, after * 2.4) * (1 - 0.35 * exp(-after * 8)) };
    let ground = LIFT + shape(strike.x, strike.y) - (if after > 0 { 0.03 * exp(-after * 9) } else { 0.0 });
    let tilt = 1.0 * up;
    let head = double3 { strike.x + 0.25 * up, ground + 1.05 * up, strike.y + 0.10 * up };
    let place = tabletop::stand(head, double3 { 0.25 * tilt, cos(tilt * 0.8), -sin(tilt * 0.8) }, double3 { 0.75, 0.0, 1.0 }, 1.0);
    for m in 2 {
        let onto = tabletop::shadow_begin(m);
        tabletop::draw_solid(things, onto, paints, false);
        tabletop::draw_solid(panel, onto, paints, false);
        if shown { tabletop::draw_solid(hammer, onto, tool, false, place); }
        tabletop::shadow_end();
    }
    tabletop::shadow_begin(2);
    tabletop::shadow_end();
    let onto = tabletop::picture_begin();
    tabletop::draw_solid(things, onto, paints, true);
    if shown { tabletop::draw_solid(hammer, onto, tool, true, place); }
    gfx::bind(metal_pass);
    tabletop::share();
    tabletop::maps();
    let head_middle = gfx::mul(place, float4 { 0.0, 0.10, 0.0, 1.0 });
    let far_end = gfx::mul(place, float4 { 0.0, 0.30, 1.75, 1.0 });
    gfx::uniforms(gfx::VERTEX, 1, tabletop::Place { gfx::mat4_identity, onto });
    gfx::uniforms(gfx::FRAGMENT, 1, Look {
        tabletop::four(tabletop::on("mirror"), tabletop::on("bare"), tabletop::on("dents"), 0),
        if shown { float4 { head_middle.x, head_middle.y, head_middle.z, 0.12 } } else { float4 { 0.0, -9.0, 0.0, 0.0 } },
        if shown { far_end } else { float4 { 0.0, -9.0, 1.0, 0.0 } },
    });
    tabletop::draw_mesh(panel);
    tabletop::finish();
}
