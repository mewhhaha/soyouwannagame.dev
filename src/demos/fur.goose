namespace fur_lesson;
import stage;
import tabletop;
import std;
import math;
import vec;
import gfx;

// Nobody moves a hundred thousand hairs one at a time. A coarse net of springs under the skin
// remembers which way the fur leans, and every hair copies the spring nearest to its root.

// ---- how it moves ----
// The body is a cube blown up into a ball, so hairs are spread evenly with no bald pole.
let SIDE = 22;                         // points along each edge of a cube face
let COUNT = 6 * 22 * 22;
let LOOP = 13.0;
let MIDDLE = double3 { 0.0, 0.66, 0.0 };

fn skin() -> double3[:] { tabletop::spots[..COUNT] }
fn out() -> double3[:] { tabletop::spots[COUNT..2 * COUNT] }
fn lean() -> double3[:] { tabletop::spots[2 * COUNT..3 * COUNT] }      // how far the tips lean, along the skin
fn speed() -> double3[:] { tabletop::spots[3 * COUNT..4 * COUNT] }
fn groom() -> double3[:] { tabletop::spots[4 * COUNT..5 * COUNT] }     // where they lean when left alone
fn styled() -> double3[:] { tabletop::spots[5 * COUNT..6 * COUNT] }    // where they lean since the last stroke

var springy = 0.5;
var stays = 0.5;
var brush = double3_0;
var brush_out = double3 { 0.0, 1.0, 0.0 };
var brush_way = double3 { 1.0, 0.0, 0.0 };
var brush_on = 0.0;                     // 0 lifted, 1 down in the fur
var bliss = 0.0;                        // how much it is enjoying this

fn body(d: double3) -> double3 {
    // Round, a bit wider at the bottom, with a flat seat.
    let fat = 1 + 0.10 * (1 - d.y) * 0.5;
    var p = double3 { d.x * 0.74 * fat, d.y * 0.62, d.z * 0.68 * fat };
    p.y = max(p.y, -0.50 + 0.10 * (p.y + 0.5));
    return MIDDLE + p;
}
fn grow() {
    tabletop::spots.resize(6 * COUNT, double3_0);
    let at = skin();
    let up = out();
    let g = groom();
    let l = lean();
    let v = speed();
    let s = styled();
    for f in 6 {
        for j in SIDE {
            for i in SIDE {
                // Even steps along the angle keep the cells the same size toward the corners.
                let a = tan((i / (SIDE - 1.0) - 0.5) * PI / 2);
                let b = tan((j / (SIDE - 1.0) - 0.5) * PI / 2);
                let q = if f == 0 { double3 { a, b, 1.0 } } else if f == 1 { double3 { -a, b, -1.0 } } else if f == 2 { double3 { 1.0, b, -a } }
                        else if f == 3 { double3 { -1.0, b, a } } else if f == 4 { double3 { a, 1.0, -b } } else { double3 { a, -1.0, b } };
                let d = normalize(q);
                let k = (f * SIDE + j) * SIDE + i;
                at[k] = body(d);
                up[k] = normalize(double3 { d.x / 0.74, d.y / 0.62, d.z / 0.68 });
                // Fur grows away from the nose and hangs down.
                let away = d - normalize(double3 { 0.0, 0.10, 1.0 });
                var w = normalize(away + double3 { 0.0, -0.55, 0.0 }) * (0.42 + 0.12 * sin(d.x * 9 + 2 * sin(d.y * 7)));
                w -= up[k] * dot(w, up[k]);
                g[k] = w;
                l[k] = w;
                s[k] = w;
                v[k] = double3_0;
            }
        }
    }
    bliss = 0;
    brush_on = 0;
}

fn step(t: f64) {
    let at = skin();
    let up = out();
    let g = groom();
    let l = lean();
    let v = speed();
    let s = styled();
    let h = tabletop::TICK;
    let pull = 60.0 + 340.0 * springy;
    let forget = h * (1.3 - 1.28 * stays);
    bliss = clamp(bliss + (if brush_on > 0.5 { 1.4 } else { -0.45 }) * h, 0.0, 1.0);
    for k in COUNT {
        let d = at[k] - brush;
        let far = dot(d, d) / 0.052;
        if brush_on > 0.3 && far < 1 {
            // Under the brush the hairs lie down along the stroke.
            let w = min(1.0, (1 - far) * 2) * brush_on;
            var flat = brush_way * 0.94;
            flat -= up[k] * dot(flat, up[k]);
            s[k] += (flat - s[k]) * (0.14 * w);
            l[k] += (flat - l[k]) * (0.16 * w);
            v[k] = v[k] * (1 - 0.3 * w);
        }
        // Each patch of fur is a spring. It swings past its rest a few times, then settles.
        s[k] += (g[k] - s[k]) * forget;
        v[k] += ((s[k] - l[k]) * pull - v[k] * 7.0) * h;
        l[k] += v[k] * h;
        let size = length(l[k]);
        if size > 0.96 { l[k] = l[k] * (0.96 / size); }
    }
}

// Where the script strokes: down the back, against the fur, and round the belly.
fn follow_script(t: f64) {
    let u = [0.6, 3.2, 6.0, 8.4];
    brush_on = 0;
    for from, n in u {
        let k = (t - from) / 1.9;
        if k < -0.15 || k > 1.15 { continue; }
        let e = clamp(k, 0.0, 1.0);
        var d = double3_0;
        if n == 0 { d = double3 { -0.85 + 1.5 * e, 0.62 - 0.35 * e, 0.55 }; }
        if n == 1 { d = double3 { 0.75 - 0.10 * e, -0.45 + 1.25 * e, 0.60 }; }
        if n == 2 { d = double3 { -0.65 + 0.1 * e, 0.9 - 1.35 * e, 0.62 }; }
        if n == 3 { d = double3 { 0.72 - 1.45 * e, -0.38 - 0.10 * sin(e * PI), 0.75 }; }
        d = normalize(d);
        let next = body(d);
        let way = next - brush;
        brush = next;
        brush_out = normalize(double3 { d.x / 0.74, d.y / 0.62, d.z / 0.68 });
        if length(way) > 0.00001 && length(way) < 0.1 { brush_way = normalize(way); }
        brush_on = tabletop::ramp(k, -0.15, 0.0) - tabletop::ramp(k, 1.0, 1.15);
    }
}

// ---- how it looks ----
// The skin is drawn many times, each copy a little further out. A copy keeps only the dots where
// it cuts through a hair. Stacked up, the dots become hairs.
let FUR_VS = embed_shader("vert", tabletop::VERT_HEAD, tabletop::BLOCK, """
    layout(location = 0) in vec4 at;       // skin, face of the cube
    layout(location = 1) in vec4 facing;   // out of the skin
    layout(location = 2) in vec4 lean;     // how the hairs lean here, the place on the face
    layout(set = 1, binding = 1) uniform Coat { mat4 onto; vec4 coat; };   // copies, length, height of a single copy, 1 for many
    layout(location = 0) out vec3 world;
    layout(location = 1) out vec3 along;
    layout(location = 2) out vec3 skin_n;
    layout(location = 3) out vec3 root;
    layout(location = 4) out vec4 place;   // on the face, face, height
    void main() {
        int copy = gl_InstanceIndex;
        // Outer copies first: whatever they cover never has to be drawn.
        float k = coat.w > 0.5 ? 1.0 - float(copy) / coat.x : coat.z;
        vec3 n = facing.xyz, b = lean.xyz;
        // Short fur on the face, long on the back and the top.
        float face = smoothstep(0.62, 0.98, dot(normalize(at.xyz - vec3(0.0, 0.70, 0.0)), normalize(vec3(0.0, 0.05, 1.0))));
        float far = coat.y * mix(1.0, 0.34, face) * (1.0 + 0.35 * smoothstep(0.6, 1.0, n.y));
        // A hair keeps its length: the further it leans, the lower its tip.
        float s = min(length(b), 0.96), rise = sqrt(1.0 - s * s);
        // The root stands up and the tip does the leaning.
        world = at.xyz + far * (n * mix(k, k * rise, k) + b * k * k);
        along = normalize(n * mix(1.0, rise, k) + b * 2.0 * k);
        world.y = max(world.y, 0.015 + 0.03 * k);
        skin_n = n;
        root = at.xyz;
        place = vec4(floor(lean.w) / 1024.0, fract(lean.w) * 1.024, at.w, k);
        gl_Position = onto * vec4(world, 1.0);
    }
""");
let FUR_FS = embed_shader("frag", tabletop::FRAG_HEAD, tabletop::BLOCK, tabletop::TOOLS, """
    layout(location = 0) in vec3 world;
    layout(location = 1) in vec3 along;
    layout(location = 2) in vec3 skin_n;
    layout(location = 3) in vec3 root;
    layout(location = 4) in vec4 place;
    layout(set = 3, binding = 1) uniform Hair { vec4 look; };   // thickness, show springs, show layers
    void main() {
        float k = place.w;
        // One hair for each small square of skin, not quite in its middle.
        vec2 q = place.xy * 62.0, c = floor(q);
        vec2 id = c + floor(place.z + 0.5) * 71.0;
        float r1 = hash(id), r2 = hash(id + 31.0), r3 = hash(id + 57.0);
        // Neighbours lean together toward the tip, which makes tufts.
        vec2 tuft = (floor(q / 4.0) + 0.5) * 4.0;
        vec2 dot_at = c + 0.5 + 0.95 * (vec2(r1, r2) - 0.5) + (tuft - q) * 0.10 * k * k;
        float tall = 0.55 + 0.45 * r3;
        float thick = look.x * pow(max(1.0 - k / tall, 0.0), 0.75);
        if (k > 0.03 && length(q - dot_at) > thick) discard;

        // Ginger, with darker stripes across the back and a cream front.
        vec3 d = normalize(root - vec3(0.0, 0.66, 0.0));
        float wave = sin(d.y * 13.0 + 2.6 * abs(d.x) + 1.6 * noise(d.xy * 4.0 + 3.0));
        float stripe = smoothstep(0.15, 0.55, wave) * smoothstep(0.25, 0.65, abs(d.x) + 0.35 * max(d.y, 0.0) + 0.6 * max(-d.z, 0.0));
        vec3 paint = mix(vec3(0.66, 0.255, 0.060), vec3(0.24, 0.070, 0.018), stripe);
        float belly = smoothstep(0.62, 0.34, length((d.xy - vec2(0.0, -0.42)) * vec2(1.0, 1.05))) * step(0.0, d.z);
        float muzzle = smoothstep(0.34, 0.22, length((d.xy - vec2(0.0, -0.05)) * vec2(0.85, 1.4))) * step(0.0, d.z);
        paint = mix(paint, vec3(0.80, 0.68, 0.50), max(belly, muzzle));
        paint *= 0.72 + 0.50 * r1;
        // Tips are paler than roots, and little light gets down to the skin.
        paint = mix(paint, paint * 1.25 + 0.03, k);
        float deep = mix(0.13, 1.0, pow(k, 1.1));

        vec3 t = normalize(along), v = normalize(eye.xyz - world), l = toward.xyz, n = normalize(skin_n);
        // The copies pile up many deep, so each one gets only a quick look at the shadow map.
        vec4 s = sun * vec4(world + n * 0.06, 1.0);
        float turn = speckle() * 6.283, open = 0.0;
        for (int i = 0; i < 3; i++) { open += texture(sun_map, vec3(s.xy * vec2(0.5, -0.5) + 0.5 + 0.004 * vec2(cos(turn), sin(turn)), s.z - 0.003)) / 3.0; turn += 2.09; }
        float seen = 0.35 + 0.65 * smoothstep(0.0, 0.9, world.y);
        // A hair has no single tilt. It is lit most when the light comes from its side, and it
        // shines in two bands: a white one, and one further along in its own colour.
        float tl = dot(t, l), side = sqrt(max(1.0 - tl * tl, 0.0));
        float wrap = clamp((dot(n, l) + 0.45) / 1.45, 0.0, 1.0);
        vec3 h = normalize(l + v);
        float th1 = dot(normalize(t + n * (0.10 + 0.12 * (r2 - 0.5))), h), th2 = dot(normalize(t - n * 0.22), h);
        float white = pow(max(1.0 - th1 * th1, 0.0), 60.0), own = pow(max(1.0 - th2 * th2, 0.0), 14.0);
        vec3 col = paint * (sunshine() * wrap * side * open + skylight() * (0.60 + 0.40 * n.y) * seen) * deep;
        col += (vec3(0.20) * white + paint * 0.55 * own) * sunshine() * wrap * open * k * 0.9;
        col += paint * sunshine() * pow(max(dot(-v, l), 0.0), 3.0) * k * 0.6;
        col += paint * pow(1.0 - max(dot(n, v), 0.0), 3.0) * k * skylight() * 0.9 * seen;
        if (look.z > 0.5) col = mix(vec3(0.05, 0.10, 0.30), mix(vec3(0.05, 0.65, 0.55), vec3(1.0, 0.75, 0.10), k), k) * (0.4 + 0.6 * wrap * open) * (0.6 + 0.4 * r1);
        color = vec4(film(col), 1.0);
    }
""");

struct Coat { onto: gfx::mat4, coat: float4 }
struct Tuft { p: float4, n: float4, lean: float4 }
let LAYERS = 44;
var fur_pass = gfx::Pipeline { 0 };
var fur_depth = gfx::Pipeline { 0 };
var hide = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var face = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var lid = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var tool = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var seat = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var coat_length = 0.20;

fn build() {
    fur_pass = tabletop::solid_shader(FUR_VS, FUR_FS);
    fur_depth = tabletop::solid_shader(FUR_VS, tabletop::DEPTH_FS);
    tabletop::shape_begin();
    for f in 6 { tabletop::grid_order(SIDE, SIDE, false, f * SIDE * SIDE); }
    let order .= tabletop::order;
    hide = tabletop::Mesh { gfx::buffer(gfx::BUFFER_VERTEX, COUNT * 48, []), gfx::index_buffer(bytes_of(order[..])), order.len };
    // Eyes and a nose, with ears that stick out of the fur.
    tabletop::shape_begin();
    for k in 2 {
        let s = k * 2 - 1;
        let p = double3 { s * 0.255, 0.80, 0.665 };
        tabletop::add_ball(p, double3 { 0.082, 0.092, 0.060 }, 0);
        tabletop::add_ball(p + double3 { -0.024, 0.034, 0.050 }, double3 { 0.021, 0.021, 0.012 }, 1, 8, 12);
        tabletop::add_ball(double3 { s * 0.72 / 2 + s * 0.16, 1.27, -0.02 }, double3 { 0.13, 0.20, 0.075 }, 3);
        tabletop::add_ball(double3 { s * 0.72 / 2 + s * 0.155, 1.255, 0.045 }, double3 { 0.085, 0.15, 0.045 }, 4);
        tabletop::add_ball(double3 { s * 0.27, 0.075, 0.70 }, double3 { 0.165, 0.095, 0.20 }, 5);
    }
    tabletop::add_ball(double3 { 0.0, 0.665, 0.775 }, double3 { 0.058, 0.040, 0.034 }, 2);
    face = tabletop::bake();
    // Closed eyes: two curved lines, for when it is being stroked.
    tabletop::shape_begin();
    for k in 2 {
        let s = k * 2 - 1;
        for i in 10 {
            let a = PI * (0.12 + 0.76 * i / 10);
            let b = PI * (0.12 + 0.76 * (i + 1) / 10);
            tabletop::add_rod(double3 { s * 0.255 + 0.090 * cos(a), 0.765 + 0.060 * sin(a), 0.735 - 0.02 * abs(cos(a)) }, double3 { s * 0.255 + 0.090 * cos(b), 0.765 + 0.060 * sin(b), 0.735 - 0.02 * abs(cos(b)) }, 0.013, 0, 8);
        }
    }
    tabletop::add_ball(double3 { 0.0, 0.665, 0.775 }, double3 { 0.058, 0.040, 0.034 }, 2);
    for k in 2 {
        let s = k * 2 - 1;
        tabletop::add_ball(double3 { s * 0.52, 1.27, -0.02 }, double3 { 0.13, 0.20, 0.075 }, 3);
        tabletop::add_ball(double3 { s * 0.515, 1.255, 0.045 }, double3 { 0.085, 0.15, 0.045 }, 4);
        tabletop::add_ball(double3 { s * 0.27, 0.075, 0.70 }, double3 { 0.165, 0.095, 0.20 }, 5);
    }
    lid = tabletop::bake();
    // A brush: an oval of wood with a row of soft bristles under it. It lies along +Z.
    tabletop::shape_begin();
    tabletop::add_ball(double3 { 0.0, 0.17, 0.0 }, double3 { 0.135, 0.042, 0.22 }, 0, 16, 32);
    tabletop::add_lathe(double3 { 0.0, 0.185, 0.17 }, normalize(double3 { 0.0, 0.18, 1.0 }), [double2 { 0.0, 0.035 }, double2 { 0.12, 0.032 }, double2 { 0.34, 0.046 }, double2 { 0.52, 0.040 }, double2 { 0.56, 0.0 }][..], 0, 20, 1.0, 4);
    for j in 7 {
        for i in 5 {
            let x = (i - 2) * 0.044;
            let z = (j - 3) * 0.052;
            if x * x / 0.0128 + z * z / 0.036 < 1 { tabletop::add_rod(double3 { x, 0.02, z }, double3 { x * 0.95, 0.15, z * 0.95 }, 0.011, 1, 6); }
        }
    }
    tool = tabletop::bake();
    // A round cushion.
    tabletop::shape_begin();
    let cushion = [double2 { 0.0, 0.0 }, double2 { 0.0, 1.05 }, double2 { 0.06, 1.17 }, double2 { 0.13, 1.12 }, double2 { 0.15, 0.95 }, double2 { 0.10, 0.6 }, double2 { 0.09, 0.0 }];
    tabletop::add_lathe(double3 { 0.0, -0.12, 0.0 }, double3 { 0.0, 1.0, 0.0 }, cushion[..], 0, 64, 1.0, 4);
    seat = tabletop::bake();
}

fn send_hide(time: f64) {
    let at = skin();
    let up = out();
    let l = lean();
    var tufts: Tuft[2904] = [Tuft { float4_0, float4_0, float4_0 }; 2904];
    // It breathes.
    let breath = 0.010 * sin(time * 2.1);
    for f in 6 {
        for j in SIDE {
            for i in SIDE {
                let k = (f * SIDE + j) * SIDE + i;
                let u = floor(i / (SIDE - 1.0) * 1023);
                let v = j / (SIDE - 1.0) * 0.976;
                tufts[k] = Tuft { tabletop::wide(at[k] + up[k] * breath, f), tabletop::wide(up[k], 0), tabletop::wide(l[k], u + v) };
            }
        }
    }
    gfx::update_buffer(hide.points, bytes_of(tufts));
}
fn draw_fur(onto: gfx::mat4, layers: i64, height: f64) {
    tabletop::share();
    gfx::uniforms(gfx::VERTEX, 1, Coat { onto, tabletop::four(max(layers - 1, 1), coat_length, height, if layers > 1 { 1 } else { 0 }) });
    tabletop::draw_mesh(hide, layers);
}

export "fur" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if fur_pass.id == 0 { build(); }
    springy = number_control("springy", 0.5);
    stays = number_control("stays", 0.5);
    coat_length = number_control("length", 0.2);

    let eye = double3 { 0.30 * sin(time * 0.3), 1.30, 3.30 };
    let cam = tabletop::camera(eye, double3 { 0.0, 0.63, 0.0 }, 0.312);
    let look = tabletop::ray(cam, px, py);
    let pressing = hover && pointer_down();
    let steps, reset = tabletop::advance(time, dt, LOOP, pressing, 7.0);
    if reset { grow(); }
    if tabletop::someone_plays() {
        // Find where the pointer touches the body, on the side that faces the camera.
        let at = skin();
        var best = 0.16;
        var found = -1;
        for k in COUNT {
            let d = at[k] - eye;
            let off = length(d - look * dot(d, look));
            if off < best && dot(out()[k], look) < 0.05 { best = off; found = k; }
        }
        if pressing && found >= 0 {
            // Between the points of the net, slide along the line of sight.
            let d = at[found] - eye;
            let next = eye + look * dot(d, look);
            let way = next - brush;
            if brush_on > 0.5 && length(way) > 0.002 { brush_way = normalize(brush_way * 0.4 + normalize(way) * 0.6); }
            brush = if brush_on > 0.5 { brush + way * 0.6 } else { next };
            brush_out = normalize(brush_out * 0.6 + out()[found] * 0.4);
            brush_on = 1;
        } else {
            brush_on = max(0.0, brush_on - dt * 5);
        }
    }
    for i in steps {
        let t = tabletop::script_time();
        if !tabletop::someone_plays() { follow_script(t); }
        step(t);
        tabletop::step_script();
    }
    send_hide(time);

    tabletop::begin(cam, tabletop::Light { toward: double3 { -0.72, 0.78, 0.36 }, sun: 2.0, sky: 0.75 }, tabletop::WALNUT, time, -2.7);
    let ink = float4 { 0.012, 0.010, 0.010, 1.0 };
    let paints = [ink, float4 { 1.0, 1.0, 1.0, 0.2 }, float4 { 0.50, 0.12, 0.10, 0.7 }, float4 { 0.42, 0.15, 0.040, 0.0 }, float4 { 0.72, 0.36, 0.28, 0.0 }, float4 { 0.46, 0.20, 0.065, 0.0 }, float4_0, float4_0];
    let wood = [float4 { 0.55, 0.30, 0.13, -0.5 }, float4 { 0.80, 0.70, 0.52, 0.1 }, float4_0, float4_0, float4_0, float4_0, float4_0, float4_0];
    let cloth = [float4 { 0.075, 0.17, 0.22, 0.0 }, float4_0, float4_0, float4_0, float4_0, float4_0, float4_0, float4_0];
    let shown = brush_on > 0.02;
    let lift = coat_length * 0.30 + 0.75 * (1 - brush_on);
    var handle = double3 { 0.55, -0.15, 0.6 } + brush_out * 0.2;
    let place = tabletop::stand(brush + brush_out * lift, brush_out, handle, 1.0);
    let happy = bliss > 0.35;
    for m in 2 {
        let onto = tabletop::shadow_begin(m);
        tabletop::draw_solid(seat, onto, cloth, false);
        tabletop::draw_solid(face, onto, paints, false);
        if shown { tabletop::draw_solid(tool, onto, wood, false, place); }
        gfx::bind(fur_depth);
        // For shadows, one copy of the skin at two thirds of the height is enough.
        draw_fur(onto, 1, 0.62);
        tabletop::shadow_end();
    }
    tabletop::shadow_begin(2);
    tabletop::shadow_end();
    let onto = tabletop::picture_begin();
    tabletop::draw_solid(seat, onto, cloth, true);
    tabletop::draw_solid(if happy { lid } else { face }, onto, paints, true);
    if shown { tabletop::draw_solid(tool, onto, wood, true, place); }
    gfx::bind(fur_pass);
    tabletop::maps();
    let few = toggle("layers");
    gfx::uniforms(gfx::FRAGMENT, 1, tabletop::four(0.62, 0, tabletop::on("layers"), 0));
    draw_fur(onto, if few { 9 } else { LAYERS }, 0.0);
    tabletop::finish();
}
