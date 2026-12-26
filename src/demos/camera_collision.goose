namespace camera_collision_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;
import sculpt;

// A third-person camera on a spring arm. The camera wants to sit ARM units behind the hero.
// Each step, look along that arm from the hero: if a wall is in the way, put the camera just in
// front of the wall, and when the way is clear again let it ease back out.

let LOOP = 12.0;
let TILE = 6.0;
let SPEED = 32.0;
let PROBE = 2.0;       // how fat the camera is, so it does not sit in a wall's face
let FOV = 1.2;

// The corridors, as boxes of tiles: left, top, right, bottom (right and bottom excluded).
let FL = [1, 1, 7, 7, 12, 4, 4];
let FT = [12, 10, 5, 5, 1, 1, 3];
let FR = [3, 9, 9, 14, 14, 14, 6];
let FB = [15, 12, 12, 7, 7, 3, 5];
var grid: i64[256] = [1; 256];
var grid_ready = false;

// The hero walks to the far end of the corridors and back.
let WP_X = [12.0, 12.0, 48.0, 48.0, 78.0, 78.0, 30.0, 78.0, 78.0, 48.0, 48.0, 12.0, 12.0];
let WP_Y = [84.0, 66.0, 66.0, 36.0, 36.0, 12.0, 12.0, 12.0, 36.0, 36.0, 66.0, 66.0, 84.0];

struct World {
    x: f64 = 12, y: f64 = 82,
    heading: f64 = -1.5708,   // the way the hero faces
    yaw: f64 = -1.5708,       // the way the camera points. It trails behind the heading.
    reach: f64 = 5,           // the arm's length now
    wp: i64 = 1, stride: f64 = 0,
    hit: bool = false,        // the arm was cut short this step
}
var w = World {};

fn build_grid() {
    for i in 256 { grid[i] = 1; }
    for k in 7 {
        for ty in FT[k]..FB[k] {
            for tx in FL[k]..FR[k] {
                grid[ty * 16 + tx] = 0;
            }
        }
    }
    grid_ready = true;
}

fn wall_at(x: f64, y: f64) -> bool {
    let tx = floor(x / TILE) as i64;
    let ty = floor(y / TILE) as i64;
    if tx < 0 || ty < 0 || tx > 15 || ty > 15 { return true; }
    return grid[ty * 16 + tx] == 1;
}

// A camera is fat: test its middle and four points a PROBE away.
fn camera_blocked(x: f64, y: f64) -> bool {
    return wall_at(x, y) || wall_at(x - PROBE, y) || wall_at(x + PROBE, y)
        || wall_at(x, y - PROBE) || wall_at(x, y + PROBE);
}

// Walk from the hero toward the camera's wanted spot and stop at the first wall.
fn arm_length(x: f64, y: f64, yaw: f64, wanted: f64) -> f64 {
    let bx = -cos(yaw);
    let by = -sin(yaw);
    var s = 0.0;
    while s < wanted {
        s += 0.5;
        if camera_blocked(x + bx * s, y + by * s) { return max(s - 0.5, 1.0); }
    }
    return wanted;
}

fn wrap_angle(a: f64) -> f64 {
    var r = a;
    while r > PI { r -= 2 * PI; }
    while r < -PI { r += 2 * PI; }
    return r;
}

fn step(arm_on: bool, wanted: f64, ease: f64) {
    let dx = WP_X[w.wp] - w.x;
    let dy = WP_Y[w.wp] - w.y;
    let len = hypot(dx, dy);
    let c = tick(if len < 0.01 { Input {} } else { Input { x: dx / len, y: dy / len } });
    let before = w.x;
    let prev_y = w.y;
    let mx = c.x * SPEED * STEP;
    let my = c.y * SPEED * STEP;
    if !wall_at(w.x + mx + (if mx > 0 { 3.0 } else { -3.0 }), w.y) { w.x += mx; }
    if !wall_at(w.x, w.y + my + (if my > 0 { 3.0 } else { -3.0 })) { w.y += my; }
    w.stride += hypot(w.x-before, w.y-prev_y)*1.6;
    if c.x != 0 || c.y != 0 { w.heading = atan2(c.y, c.x); }
    if len < 2 { w.wp = (w.wp + 1) % 13; }

    // The camera turns after the hero, a little late.
    w.yaw += wrap_angle(w.heading - w.yaw) * (1 - exp(-STEP * 2));

    if arm_on {
        let reach = arm_length(w.x, w.y, w.yaw, wanted);
        w.hit = reach < wanted - 0.1;
        // Pulled in at once. Eased back out, so it does not jump when the wall is gone.
        w.reach = if reach < w.reach { reach } else { min(reach, w.reach + ease * STEP) };
    } else {
        w.hit = false;
        w.reach = wanted;
    }
}

let CRYPT = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_eye;      // where the camera is, and how long the arm is now
        vec4 u_look;     // which way it points, how far down, the hero's heading, stride
        vec4 u_hero;     // x, z, walking, seconds
    };
    """, sculpt::TOOLS, sculpt::PEOPLE, """
    // The corridors again, in metres. They overlap, so that no seam is left between them.
    const vec4 ROOMS[7] = vec4[7](
        vec4(1.2, 12.0, 3.6, 18.0), vec4(1.2, 12.0, 10.8, 14.4), vec4(8.4, 6.0, 10.8, 14.4), vec4(8.4, 6.0, 16.8, 8.4),
        vec4(14.4, 1.2, 16.8, 8.4), vec4(4.8, 1.2, 16.8, 3.6), vec4(4.8, 1.2, 7.2, 6.0));
    // Torches: x, z, and which way the wall faces.
    const vec4 TORCH[9] = vec4[9](
        vec4(1.2, 15.0, 1.0, 0.0), vec4(5.4, 14.4, 0.0, -1.0), vec4(10.8, 12.6, -1.0, 0.0), vec4(8.4, 9.0, 1.0, 0.0), vec4(12.6, 8.4, 0.0, -1.0),
        vec4(16.8, 5.4, -1.0, 0.0), vec4(12.6, 1.2, 0.0, 1.0), vec4(9.0, 3.6, 0.0, -1.0), vec4(4.8, 3.0, 1.0, 0.0));
    float room(vec2 p) {     // how far inside the corridors: negative is inside a wall
        float d = -1e5;
        for (int i = 0; i < 7; i++) {
            vec2 q = min(p - ROOMS[i].xy, ROOMS[i].zw - p);
            d = max(d, min(q.x, q.y));
        }
        return d;
    }
    // 1 floor, 2 wall, 3 pillar and beams, 4 iron, 5 flame, 20 the hero.
    vec2 scene(vec3 p) {
        vec2 at = vec2(p.x, -p.z);
        float wall = room(at);
        // Pillars stand out from the wall at every tile.
        vec2 g = abs(mod(at, 1.2) - 0.6);
        float rib = min(g.x, g.y) - 0.15;
        vec2 hit = vec2(p.y, 1.0);
        near(hit, wall, 2.0);
        near(hit, max(wall - 0.13, rib), 3.0);
        near(hit, max(wall - 0.08, p.y - 0.34), 3.0);
        // A low vault with ribs.
        float lift = 3.35 + 0.16 * min(wall, 1.2);
        near(hit, lift - p.y, 2.0);
        near(hit, max(lift - 0.20 - p.y, rib), 3.0);
        // Only the nearest torch matters here.
        int i = 0;
        float least = 1e5;
        for (int k = 0; k < 9; k++) {
            vec2 to = at - TORCH[k].xy;
            float far = dot(to, to);
            if (far < least) { least = far; i = k; }
        }
        float around = length(vec2(sqrt(least), p.y - 1.95)) - 0.6;
        if (around > 0.3) near(hit, around, 4.0);
        // Leave out a torch that would hang right in front of the camera.
        else if (distance(u_eye.xz, vec2(TORCH[i].x, -TORCH[i].y)) > 1.3) {
            vec3 q = p - vec3(TORCH[i].x, 1.95, -TORCH[i].y), w = vec3(TORCH[i].z, 0.0, -TORCH[i].w);
            near(hit, limb(q, w * 0.12 - vec3(0.0, 0.32, 0.0), w * 0.30, 0.025, 0.05), 4.0);
            near(hit, hoop(q - w * 0.29 - vec3(0.0, -0.02, 0.0), 0.06, 0.018), 4.0);
            near(hit, egg(q - w * 0.31 - vec3(0.0, 0.13, 0.0), vec3(0.055, 0.13, 0.055)), 5.0);
        }
        vec3 q = p - vec3(u_hero.x, 0.0, u_hero.y);
        q.xz = turn(u_look.z) * q.xz;
        person(hit, q, u_look.w, u_hero.z, true, 20.0);
        // A satchel on the back, and a rolled blanket.
        float d = length(q - vec3(0.0, 1.0, 0.0)) - 1.2;
        if (d < 0.3) {
            near(hit, box(q - vec3(-0.27 , 1.10, 0.0), vec3(0.09, 0.17, 0.15), 0.05), 22.0);
            near(hit, limb(q, vec3(-0.27, 1.33, -0.19), vec3(-0.27, 1.33, 0.19), 0.065, 0.065), 26.0);
        }
        return hit;
    }
    """, sculpt::RAYS, """
    vec3 stones(vec3 p, vec3 n, out float seam) {
        vec2 q = abs(n.y) > 0.6 ? p.xz * vec2(1.7, 1.7) : vec2(abs(n.x) > abs(n.z) ? p.z : p.x, p.y) * vec2(1.7, 3.4);
        float row = floor(q.y);
        q.x += 0.5 * mod(row, 2.0);
        vec2 f = abs(fract(q) - 0.5), id = floor(q);
        float rough = fbm(q * 3.0);
        seam = smoothstep(0.42, 0.49, max(f.x, f.y) + 0.06 * (rough - 0.5));
        return mix(vec3(0.30, 0.27, 0.27), vec3(0.50, 0.43, 0.38), hash21(id)) * (0.6 + 0.8 * rough) * (1.0 - 0.6 * seam);
    }
    void main() {
        vec2 s = (uv - 0.5) * vec2(1.6, -1.0);
        float t = u_hero.w, a = u_look.x, down = u_look.y;
        vec3 ahead = vec3(cos(a), 0.0, -sin(a)), right = vec3(-sin(a), 0.0, -cos(a));
        vec3 o = u_eye.xyz, d = normalize(right * s.x + vec3(0.0, 1.0, 0.0) * (s.y * cos(down) - 0.86 * sin(down)) + ahead * (0.86 * cos(down) + s.y * sin(down)));
        vec3 col;
        if (scene(o).x < 0.03) {
            // The camera is inside the wall. All it can see is the inside of the stone.
            vec2 q = s * 2.2 + vec2(a, 0.0);
            float m = fbm(q * 2.0 + fbm(q * 5.0)), crack = smoothstep(0.03, 0.0, abs(fbm(q * 1.5 + 9.0) - 0.47));
            col = mix(vec3(0.030, 0.026, 0.030), vec3(0.11, 0.09, 0.085), m) * (1.0 - 0.8 * crack);
            color = vec4(film(col), 1.0);
            return;
        }
        vec2 hit = march(o, d, 0.05, 26.0, 110);
        vec3 p = o + d * hit.x, n = facing(p, 0.005), paint = vec3(0.3), glow = vec3(0.0);
        float kind = hit.y, rough = 0.7, seam = 0.0;
        if (kind < 1.5) {
            paint = stones(p, n, seam) * 0.8;
            // A worn red carpet, and puddles.
            float in_wall = room(vec2(p.x, -p.z)), thread = 0.8 + 0.3 * vnoise(p.xz * 30.0);
            if (in_wall > 0.74) paint = mix(vec3(0.36, 0.035, 0.04) * thread, paint, smoothstep(0.55, 0.72, fbm(p.xz * 1.8)));
            if (abs(in_wall - 0.80) < 0.028) paint = vec3(0.62, 0.40, 0.12) * thread;
            rough = mix(0.8, 0.10, smoothstep(0.55, 0.63, fbm(p.xz * 0.9 + 3.0)) * step(in_wall, 0.74));
        }
        else if (kind < 3.5) {
            paint = stones(p, n, seam) * (kind < 2.5 ? 0.85 : 1.15);
            n = normalize(n + 0.25 * vec3(vnoise(p.zy * 9.0) - 0.5, vnoise(p.xz * 9.0 + 5.0) - 0.5, vnoise(p.xy * 9.0) - 0.5));
            paint = mix(paint, vec3(0.10, 0.14, 0.06), smoothstep(0.50, 0.68, fbm(vec2(p.x + p.z, p.y * 0.7) * 1.6)) * smoothstep(1.6, 0.0, p.y) * 0.8);
        }
        else if (kind < 4.5) { paint = vec3(0.05); rough = 0.3; }
        else if (kind < 5.5) glow = vec3(4.6, 1.9, 0.35);
        else {
            float part = kind - 20.0;
            if (part < 0.5) paint = vec3(0.30, 0.20, 0.13);
            else if (part < 1.5) paint = vec3(0.70, 0.45, 0.32);
            else if (part < 2.5) paint = vec3(0.30, 0.15, 0.06);
            else if (part < 3.5) paint = vec3(0.16, 0.14, 0.15);
            else if (part < 4.5) paint = vec3(0.02, 0.36, 0.36) * (0.8 + 0.4 * vnoise(p.xy * 40.0));
            else paint = vec3(0.72, 0.52, 0.26);
        }
        float ao = corners(p, n, 0.12);
        vec3 lit = vec3(0.050, 0.060, 0.10) * ao, spark = vec3(0.0);
        for (int i = 0; i < 9; i++) {
            vec3 at = vec3(TORCH[i].x + TORCH[i].z * 0.34, 2.10, -(TORCH[i].y + TORCH[i].w * 0.34)), to = at - p;
            float r2 = dot(to, to);
            if (r2 > 40.0) continue;
            vec3 l = to / sqrt(r2);
            float flick = 0.88 + 0.12 * vnoise(vec2(t * 7.0, float(i) * 3.0));
            float open = 1.0, far = sqrt(r2);
            // Close torches get a true shadow. For the rest it is enough to ask whether a wall is in the way.
            if (kind < 5.5 && r2 < 7.0) open = shadow(p + n * 0.02, l, far - 0.35, 7.0);
            else for (int k = 1; k < 8 && open > 0.0; k++) {
                vec3 on = p + n * 0.05 + l * far * float(k) * 0.12;
                open = min(open, smoothstep(-0.02, 0.10, room(vec2(on.x, -on.z))));
            }
            float power = flick * 1.35 / (0.5 + r2) * smoothstep(40.0, 15.0, r2) * open;
            lit += vec3(1.9, 0.78, 0.24) * power * (0.12 + 0.88 * max(dot(n, l), 0.0)) * (0.4 + 0.6 * ao);
            spark += vec3(1.9, 0.9, 0.35) * shine(n, -d, l, rough) * power * 0.4;
        }
        // The cold light of a lamp over the courier's shoulder keeps them readable.
        vec3 lamp = vec3(u_hero.x, 2.6, u_hero.y) - p;
        lit += vec3(0.42, 0.62, 0.80) * 0.45 * (0.35 + 0.65 * max(dot(n, normalize(lamp)), 0.0)) * 0.7 / (0.7 + dot(lamp, lamp));
        col = paint * lit + spark + glow;
        col += step(19.0, kind) * vec3(0.9, 0.42, 0.16) * pow(1.0 - max(dot(n, -d), 0.0), 3.0) * 0.30;
        // Light hangs in the dusty air round each torch.
        for (int i = 0; i < 9; i++) {
            vec3 at = vec3(TORCH[i].x + TORCH[i].z * 0.33, 2.12, -(TORCH[i].y + TORCH[i].w * 0.33)) - o;
            float k = dot(at, d);
            if (k < 0.0 || k > hit.x + 0.3) continue;
            vec3 off = d * k - at;
            float r = length(off * vec3(1.0, 0.7, 1.0)) + 2.0 * step(k, 1.3);
            col += vec3(1.5, 0.52, 0.10) * (0.05 * exp(-r * 2.2) + 0.9 * exp(-r * 12.0));
        }
        col = mix(col, vec3(0.040, 0.030, 0.045), smoothstep(5.0, 22.0, hit.x) * 0.7);
        vec2 v = uv - 0.5;
        color = vec4(film(vivid(col * 1.15, 1.08)) * (1.0 - 0.9 * dot(v, v)), 1.0);
    }
    """);

struct Numbers { u_eye: float4, u_look: float4, u_hero: float4 }
var effect = gfx::Pipeline { 0 };
let METRE = 5.0;     // units of the map to a metre

// The eye sits directly over the end of the tested arm. When the arm is short it looks over the
// hero's shoulder from higher up, so the next corner stays in view.
fn station(time: f64) {
    if effect.id == 0 { effect = screen_shader(CRYPT); }
    let back = w.reach / METRE;
    let high = 2.25 + 0.55 * exp(-back * 0.9);
    let pitch = atan2(high - 1.25, back + 0.9);
    fill_screen_smooth(effect, Numbers {
        float4 { ((w.x - cos(w.yaw) * w.reach) / METRE) as f32, high as f32, (-(w.y - sin(w.yaw) * w.reach) / METRE) as f32, back as f32 },
        float4 { w.yaw as f32, pitch as f32, (-w.heading) as f32, (w.stride * 0.62) as f32 },
        float4 { (w.x / METRE) as f32, (-w.y / METRE) as f32, 1.0, time as f32 },
    });
}

fn draw_map(cx: f64, cy: f64, arm_on: bool, wanted: f64) {
    for ty in 0..16 {
        for tx in 0..16 {
            let x = tx * TILE;
            let y = ty * TILE;
            if grid[ty * 16 + tx] == 1 {
                rect(x, y, TILE, TILE, "#1d1920");
            } else {
                rect(x, y, TILE, TILE, if (tx + ty) % 2 == 0 { "#6b5a4e" } else { "#625247" });
            }
        }
    }
    // The wall's edge, where the floor stops.
    for ty in 0..16 {
        for tx in 0..16 {
            if grid[ty * 16 + tx] == 1 {
                let x = tx * TILE;
                let y = ty * TILE;
                if ty < 15 && grid[(ty + 1) * 16 + tx] == 0 { rect(x, y + TILE - 1.2, TILE, 1.2, "#b9a083"); }
                if ty > 0 && grid[(ty - 1) * 16 + tx] == 0 { rect(x, y, TILE, 1.2, "#b9a083"); }
                if tx < 15 && grid[ty * 16 + tx + 1] == 0 { rect(x + TILE - 1.2, y, 1.2, TILE, "#b9a083"); }
                if tx > 0 && grid[ty * 16 + tx - 1] == 0 { rect(x, y, 1.2, TILE, "#b9a083"); }
            }
        }
    }
    let bx = -cos(w.yaw);
    let by = -sin(w.yaw);
    // Where the camera wants to be, and the whole arm.
    let wx = w.x + bx * wanted;
    let wy = w.y + by * wanted;
    line(w.x, w.y, wx, wy, WHITE, 1.5, 1.5);
    ring(wx, wy, PROBE, WHITE, 1.0, 1.0);
    // The part of the arm that is free.
    line(w.x, w.y, cx, cy, if arm_on { MINT } else { RED }, 0, 0);
    if arm_on && w.hit {
        // The first wall the arm touched.
        let hx = w.x + bx * (w.reach + PROBE + 0.5);
        let hy = w.y + by * (w.reach + PROBE + 0.5);
        cross(hx, hy, RED, 2.4);
    }
    // The camera, looking back at the hero.
    let aim = atan2(w.y - cy, w.x - cx);
    let inside = wall_at(cx, cy);
    let ccol = if inside { RED } else { GOLD };
    let fx = cos(aim);
    let fy = sin(aim);
    line(cx, cy, cx + cos(aim - FOV / 2) * 16, cy + sin(aim - FOV / 2) * 16, ccol, 1.0, 1.5);
    line(cx, cy, cx + cos(aim + FOV / 2) * 16, cy + sin(aim + FOV / 2) * 16, ccol, 1.0, 1.5);
    quad(cx - fx * 3 - fy * 3, cy - fy * 3 + fx * 3, cx - fx * 3 + fy * 3, cy - fy * 3 - fx * 3,
         cx + fx * 2.4 + fy * 3, cy + fy * 2.4 - fx * 3, cx + fx * 2.4 - fy * 3, cy + fy * 2.4 + fx * 3, ccol);
    // The hero, with a nose for the way it faces.
    ell(w.x, w.y + 1, 4, 4, "#0a0c14");
    ell(w.x, w.y, 3.8, 3.8, INK);
    ell(w.x, w.y, 3.1, 3.1, MINT);
    let hxn = cos(w.heading);
    let hyn = sin(w.heading);
    quad(w.x + hxn * 5.6, w.y + hyn * 5.6, w.x + hxn * 2 - hyn * 1.8, w.y + hyn * 2 + hxn * 1.8,
         w.x + hxn * 2 + hyn * 1.8, w.y + hyn * 2 - hxn * 1.8, w.x + hxn * 2.5, w.y + hyn * 2.5, WHITE);
}

export "camera-collision" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let arm_on = toggle("arm");
    let wanted = number_control("length", 26);
    let ease = number_control("ease", 30);
    if !grid_ready { build_grid(); }
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World {};
        w.reach = wanted;
        if arm_on {
            w.reach = arm_length(w.x,w.y,w.yaw,wanted);
            w.hit = w.reach < wanted;
        }
    }
    for i in steps {
        step(arm_on, wanted, ease);
    }
    let cx = w.x - cos(w.yaw) * w.reach;
    let cy = w.y - sin(w.yaw) * w.reach;

    if !gpu_ready() { return; }
    station(time);
    round_rect(3,3,44,57,2.4,"rgba(14,12,18,0.86)");
    save();
    translate(5,5);
    scale(0.415,0.415);
    draw_map(cx,cy,arm_on,wanted);
    restore();
    label_number(w.reach,1,8,54,WHITE,3.8);
    label("/",23,54,STONE,3.8);
    label_number(wanted,0,30,54,STONE,3.8);
    let inside = wall_at(cx, cy);
    if inside {
        label("INSIDE A WALL", 25, 47, RED, 3.5, 1.0);
    } else if camera_blocked(cx, cy) {
        label("CLIPPING A WALL", 25, 47, RED, 3.5, 1.0);
    } else if !arm_on && arm_length(w.x,w.y,w.yaw,wanted) < wanted {
        label("WALL IN WAY", 25, 47, RED, 3.5, 1.0);
    } else if arm_on && w.hit {
        label("ARM CUT SHORT", 25, 47, GOLD, 3.5, 1.0);
    } else {
        label("ARM CLEAR", 25, 47, MINT, 3.5, 1.0);
    }
}
