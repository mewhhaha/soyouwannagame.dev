namespace loop_memory_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

// A clearing at dusk, seen from above at a slant. The floor is the picture: ten units to a metre.
let CLEARING = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_walker;   // x, z, heading, stride
        vec4 u_state;    // time, walking, has the key, how far the gate is open
        vec4 u_sky;      // how close the end of the loop is, 0 to 1, crystal reached
    };
    const vec3 EYE = vec3(0.0, 12.0, -8.4);
    const vec3 KEY = vec3(-3.5, 0.85, 2.1), GEM = vec3(6.2, 1.35, -1.8);
    """, sculpt::TOOLS, sculpt::PEOPLE, """
    // How far a place on the ground is from the path.
    float trail(vec2 p) {
        p += 0.16 * vec2(sin(p.y * 2.1), sin(p.x * 1.7));
        float a = max(abs(p.y + 1.8), max(-6.6 - p.x, p.x - 6.2));
        float b = max(abs(p.x + 3.5), max(p.y - 2.1, -1.8 - p.y));
        return min(min(a, b), length(p - vec2(-3.5, 2.1)) - 0.55);
    }
    // 1 grass, 2 path, 3 firs, 4 trunk, 5 plaster, 6 roof, 7 lit window, 8 timber, 9 stone, 10 gold, 11 crystal, 12 gate, 13 mushroom, 14 mushroom stalk, 20 up the walker.
    vec2 scene(vec3 p) {
        float road = trail(p.xz);
        float hills = 0.14 * vnoise(p.xz * 0.7) * smoothstep(0.7, 1.8, road);
        vec2 hit = vec2((p.y - hills + 0.05 * smoothstep(0.62, 0.40, road)) * 0.85, road < 0.5 + 0.08 * sin(p.x * 9.0) * sin(p.z * 8.0) ? 2.0 : 1.0);
        // Stepping stones.
        vec2 g = p.xz * vec2(1.7, 1.9), id = floor(g);
        if (trail((id + 0.5) / vec2(1.7, 1.9)) < 0.42) {
            vec2 c = (fract(g) - 0.5 + 0.18 * (vec2(hash21(id), hash21(id + 4.0)) - 0.5)) / vec2(1.7, 1.9);
            near(hit, can(vec3(c.x, p.y + 0.02, c.y * 1.2), 0.17 + 0.06 * hash21(id + 8.0), 0.05, 0.035), 9.0);
        }
        // Firs in a grid of cells. None grow near the path, the house or the gate.
        for (int i = 0; i < 2; i++) {
            float cell = 1.55;
            vec2 at = p.xz / cell + float(i) * 0.5 + float(i) * 13.0, k = floor(at);
            float h = hash21(k + 3.0);
            vec2 mid = (k + 0.5 - float(i) * 13.5) * cell + 0.42 * (vec2(hash21(k + 1.0), hash21(k + 2.0)) - 0.5);
            float room = min(trail(mid) - 1.0, length((mid - vec2(-6.7, 0.1)) * vec2(1.0, 0.9)) - 2.0);
            vec3 q = p - vec3(mid.x, 0.0, mid.y);
            if (room < 0.0 || h < 0.10) { near(hit, 0.30 + max(p.y - 2.0, 0.0), 0.0); continue; }
            float tall = 1.5 + 1.5 * h, r = length(q.xz);
            q.x -= 0.04 * sin(u_state.x * 1.3 + mid.x) * q.y;
            float tier = q.y / tall * 5.0, step_in = fract(tier), a = atan(q.z, q.x);
            float edge = (1.0 - q.y / tall) * 0.62 * (1.12 - 0.45 * step_in) + 0.05 * sin(a * 7.0 + floor(tier) * 2.0) * (1.0 - q.y / tall);
            near(hit, max(r - edge, max(0.28 - q.y, q.y - tall)) * 0.55, 3.0);
            near(hit, max(r - 0.09, q.y - 0.5), 4.0);
            // Never step past the next cell.
            vec2 e = (0.5 - abs(fract(at) - 0.5)) * cell;
            near(hit, min(e.x, e.y) + 0.14, 0.0);
        }
        // The cottage.
        vec3 q = p - vec3(-6.9, 0.0, 0.15);
        q.xz = turn(-0.14) * q.xz;
        float d = length(q - vec3(0.0, 1.1, 0.0)) - 2.3;
        if (d < 0.3) {
            near(hit, box(q - vec3(0.0, 0.62, 0.0), vec3(1.05, 0.62, 0.85), 0.04), 5.0);
            near(hit, box(q - vec3(0.0, 0.10, 0.0), vec3(1.12, 0.14, 0.92), 0.05), 9.0);
            vec3 m = vec3(q.x, q.y, abs(q.z));
            // A steep roof that sags a little, with rows of shingles.
            float slope = (m.z * 1.05 + (q.y - 2.32)) * 0.69 + 0.05 * cos(q.x * 1.4), row = fract(q.y * 5.0);
            near(hit, max(max(slope - 0.05 - 0.025 * row, -slope - 0.10), max(abs(q.x) - 1.28, 0.95 - q.y)) * 0.8, 6.0);
            near(hit, max(max(slope, abs(q.x) - 1.03), 1.2 - q.y), 5.0);
            near(hit, min(box(vec3(abs(q.x) - 1.05, q.y - 0.65, abs(q.z) - 0.85), vec3(0.07, 0.65, 0.07), 0.02), box(vec3(q.x, q.y - 1.22, abs(q.z) - 0.86), vec3(1.1, 0.06, 0.06), 0.02)), 8.0);
            vec3 w = vec3(abs(q.x - 0.0) - 0.62, q.y - 0.72, q.z + 0.86);
            near(hit, box(w, vec3(0.19, 0.22, 0.03), 0.01), 7.0);
            near(hit, max(box(w, vec3(0.24, 0.27, 0.05), 0.02), -box(w, vec3(0.19, 0.22, 0.2), 0.0)), 8.0);
            near(hit, min(box(w, vec3(0.02, 0.24, 0.05), 0.0), box(w, vec3(0.2, 0.02, 0.05), 0.0)), 8.0);
            near(hit, max(box(q - vec3(0.0, 0.52, -0.87), vec3(0.23, 0.50, 0.04), 0.03), length(q.xy - vec2(0.0, 0.5)) - 0.54), 8.0);
            near(hit, box(q - vec3(0.62, 2.0, 0.25), vec3(0.19, 0.62, 0.19), 0.04) + 0.02 * sin(q.y * 22.0), 9.0);
        } else near(hit, d, 6.0);
        // The key turns above a stump.
        if (u_state.z < 0.5) {
            q = p - KEY - vec3(0.0, 0.07 * sin(u_state.x * 2.4), 0.0);
            q.xz = turn(u_state.x * 1.4) * q.xz;
            near(hit, min(hoop((q - vec3(0.0, 0.26, 0.0)).xzy, 0.17, 0.05), limb(q, vec3(0.0, 0.10, 0.0), vec3(0.0, -0.42, 0.0), 0.042, 0.042)), 10.0);
            near(hit, min(box(q - vec3(0.11, -0.37, 0.0), vec3(0.09, 0.035, 0.03), 0.01), box(q - vec3(0.09, -0.24, 0.0), vec3(0.07, 0.03, 0.03), 0.01)), 10.0);
        }
        q = p - vec3(KEY.x, 0.0, KEY.z);
        near(hit, can(q - vec3(0.0, 0.10, 0.0), 0.34 + 0.05 * sin(atan(q.z, q.x) * 6.0) * (0.5 - q.y), 0.13, 0.03), 8.0);
        // The gate in its old wall.
        q = p - vec3(1.0, 0.0, -1.8);
        vec3 m = vec3(q.x, q.y, abs(q.z));
        near(hit, min(box(m - vec3(0.0, 0.85, 1.0), vec3(0.26, 0.85, 0.24), 0.05), box(m - vec3(0.0, 1.78, 1.0), vec3(0.34, 0.09, 0.32), 0.03)), 9.0);
        near(hit, length(m - vec3(0.0, 2.02, 1.0)) - 0.16, 7.0);
        float high = 0.66 + 0.12 * vnoise(vec2(floor(q.z * 2.2), 4.0)) - 0.10 * max(m.z - 2.2, 0.0);
        near(hit, box(m - vec3(0.0, high * 0.5, 2.15), vec3(0.16, high * 0.5, 0.95), 0.05) + 0.03 * vnoise(p.zy * 6.0), 9.0);
        d = max(abs(q.z) - 0.78, abs(q.x));
        if (d < 0.9) {
            // Two leaves of iron bars that swing away.
            vec3 b = vec3(q.x, q.y, m.z - 0.76);
            b.xz = turn(1.35 * u_state.w) * b.xz;
            float bar = abs(mod(-b.z, 0.19) - 0.095);
            near(hit, max(length(vec2(b.x, bar)) - 0.026, max(max(b.z, -0.74 - b.z), abs(q.y - 0.72) - 0.68)), 12.0);
            near(hit, max(min(length(vec2(b.x, q.y - 0.3)), length(vec2(b.x, q.y - 1.15))) - 0.035, max(b.z, -0.74 - b.z)), 12.0);
            if (u_state.w < 0.1) near(hit, box(q - vec3(0.0, 0.72, 0.0), vec3(0.06, 0.13, 0.12), 0.03), 10.0);
        }
        // The crystal in a ring of standing stones.
        q = p - vec3(GEM.x, 0.0, GEM.z);
        near(hit, can(q - vec3(0.0, 0.10, 0.0), 0.75, 0.12, 0.04), 9.0);
        float a = atan(q.z, q.x), w = 6.2831853 / 5.0, n = floor(a / w + 0.5);
        vec2 l = length(q.xz) * vec2(cos(a - n * w), sin(a - n * w));
        near(hit, box(vec3(l.x - 1.2, q.y - 0.45, l.y), vec3(0.13, 0.45 + 0.14 * sin(n * 2.0), 0.22), 0.06), 9.0);
        q = p - GEM - vec3(0.0, 0.09 * sin(u_state.x * 1.8), 0.0);
        q.xz = turn(u_state.x * 0.8) * q.xz;
        q = abs(q);
        float six = max(q.x * 0.866 + q.z * 0.5, q.z);
        near(hit, max(six - 0.33, (six * 1.2 + q.y) * 0.64 - 0.52), 11.0);
        // Mushrooms that glow, in the grass beside the path.
        vec2 mg = p.xz * 0.9 + 0.3, mk = floor(mg);
        float mh = hash21(mk + 60.0);
        vec2 mm = (mk + 0.5 - 0.3) / 0.9 + 0.35 * (vec2(mh, hash21(mk + 61.0)) - 0.5);
        if (mh > 0.52 && abs(trail(mm) - 0.85) < 0.24) {
            q = p - vec3(mm.x, 0.05, mm.y);
            near(hit, limb(q, vec3(0.0), vec3(0.0, 0.20, 0.0), 0.035, 0.03), 14.0);
            near(hit, max(egg(q - vec3(0.0, 0.18, 0.0), vec3(0.14, 0.13, 0.14)), 0.17 - q.y), 13.0);
        } else if (hit.x > 0.25) hit.x = min(hit.x, 0.25 + 0.3 * abs(p.y));
        q = p - vec3(u_walker.x, 0.0, u_walker.y);
        q.xz = turn(u_walker.z) * q.xz;
        person(hit, q, u_walker.w, u_state.y, true, 20.0);
        d = length(q - vec3(-0.2, 1.1, 0.0)) - 0.7;
        if (d < 0.2) {
            // A pack with a bedroll, and a lantern in the hand.
            near(hit, box(q - vec3(-0.30, 1.16, 0.0), vec3(0.11, 0.21, 0.17), 0.07), 26.0);
            near(hit, limb(q, vec3(-0.30, 1.43, -0.2), vec3(-0.30, 1.43, 0.2), 0.075, 0.075), 27.0);
            if (u_state.z > 0.5) near(hit, min(hoop((q - vec3(-0.44, 1.14, 0.0)).yxz, 0.075, 0.022), limb(q, vec3(-0.44, 1.07, 0.0), vec3(-0.44, 0.86, 0.0), 0.02, 0.02)), 10.0);
        }
        return hit;
    }
    """, sculpt::RAYS, """
    void main() {
        vec2 stage = uv * vec2(160.0, 100.0);
        vec3 o = EYE, d = normalize(vec3((stage.x - 80.0) * 0.1, 0.0, (50.0 - stage.y) * 0.1) - EYE);
        vec2 hit = march(o, d, 8.0, 26.0, 130);
        vec3 p = o + d * hit.x, n = facing(p, 0.005), paint = vec3(0.3), glow = vec3(0.0);
        float t = u_state.x, kind = hit.y, late = u_sky.x, shiny = 0.0;
        if (kind < 1.5) paint = mix(vec3(0.035, 0.10, 0.06), vec3(0.13, 0.25, 0.09), fbm(p.xz * 2.2)) * (0.75 + 0.5 * vnoise(p.xz * vec2(24.0, 11.0)));
        else if (kind < 2.5) paint = mix(vec3(0.30, 0.20, 0.12), vec3(0.46, 0.33, 0.19), fbm(p.xz * 4.0));
        else if (kind < 3.5) paint = mix(vec3(0.02, 0.08, 0.07), vec3(0.09, 0.22, 0.12), smoothstep(0.3, 2.6, p.y) * 0.7 + 0.4 * vnoise(p.xz * 9.0 + p.y * 7.0));
        else if (kind < 4.5) paint = vec3(0.14, 0.08, 0.05);
        else if (kind < 5.5) paint = vec3(0.66, 0.56, 0.42);
        else if (kind < 6.5) paint = mix(vec3(0.46, 0.10, 0.06), vec3(0.66, 0.20, 0.09), hash21(vec2(floor(p.x * 5.0 + 0.5 * mod(floor(p.y * 5.0), 2.0)), floor(p.y * 5.0))));
        else if (kind < 7.5) glow = vec3(3.0, 1.25, 0.22);
        else if (kind < 8.5) paint = vec3(0.24, 0.13, 0.07);
        else if (kind < 9.5) { paint = mix(vec3(0.24, 0.25, 0.29), vec3(0.44, 0.43, 0.44), fbm(p.xz * 3.0 + p.y * 4.0)); paint = mix(paint, vec3(0.10, 0.18, 0.06), 0.7 * smoothstep(0.45, 0.65, vnoise(p.xz * 4.0) * (0.4 + 0.6 * n.y))); }
        else if (kind < 10.5) { paint = vec3(0.95, 0.60, 0.14); glow = vec3(0.75, 0.38, 0.05); shiny = 1.5; }
        else if (kind < 11.5) { paint = vec3(0.10, 0.7, 0.7); glow = vec3(0.06, 1.15, 1.05) * (0.45 + 0.6 * fbm(p.xy * 4.0 + p.z * 3.0)) * (1.0 + 1.5 * u_sky.y) + vec3(0.8, 1.4, 1.4) * pow(1.0 - max(dot(n, -d), 0.0), 3.0); shiny = 1.0; }
        else if (kind < 12.5) { paint = vec3(0.09, 0.10, 0.13); shiny = 0.8; }
        else if (kind < 13.5) { paint = vec3(0.2, 0.7, 0.8); glow = vec3(0.10, 0.85, 1.1) * (0.8 + 0.3 * sin(t * 1.5 + p.x * 3.0)); }
        else if (kind < 14.5) paint = vec3(0.5, 0.6, 0.6);
        else {
            float k = kind - 20.0;
            paint = k < 0.5 ? vec3(0.56, 0.36, 0.18) : k < 1.5 ? vec3(0.88, 0.60, 0.44) : k < 2.5 ? vec3(0.22, 0.12, 0.07) : k < 3.5 ? vec3(0.20, 0.20, 0.28) : k < 5.5 ? vec3(0.80, 0.16, 0.07) : k < 6.5 ? vec3(0.34, 0.20, 0.10) : vec3(0.75, 0.66, 0.45);
        }
        float ao = corners(p, n, 0.12);
        // The sun goes down over the trip: low gold light turns red, then dim.
        vec3 sun = normalize(vec3(-0.70, mix(0.62, 0.34, late), 0.36));
        float open = (dot(n, sun) > 0.0 ? shadow(p + n * 0.015, sun, 7.0, 9.0) : 0.0);
        vec3 lit = mix(vec3(1.35, 0.92, 0.52), vec3(1.25, 0.30, 0.12), late) * mix(1.7, 0.9, late * late) * max(dot(n, sun), 0.0) * open;
        lit += mix(vec3(0.24, 0.30, 0.46), vec3(0.14, 0.13, 0.32), late) * ao * (0.7 + 0.3 * n.y);
        lit += vec3(0.20, 0.22, 0.36) * 0.7 * max(dot(n, normalize(vec3(0.35, 0.35, -0.85))), 0.0) * ao;
        for (int i = 0; i < 4; i++) {
            vec3 way = (i == 0 ? vec3(-6.7, 0.7, -1.4) : i == 1 ? GEM : i == 2 ? KEY : vec3(1.0, 2.1, -1.8)) - p;
            vec3 tint = i == 0 ? vec3(1.0, 0.48, 0.12) * 2.4 : i == 1 ? vec3(0.08, 0.95, 0.90) * (1.6 + 2.0 * u_sky.y) : i == 2 ? vec3(1.0, 0.62, 0.12) * 1.2 * (1.0 - u_state.z) : vec3(1.0, 0.5, 0.15) * 1.3;
            lit += tint * ao * (0.3 + 0.7 * max(dot(n, normalize(way)), 0.0)) / (0.5 + dot(way, way));
        }
        vec3 col = paint * lit + glow + shiny * mix(vec3(0.4), paint, 0.6) * shine(n, -d, sun, 0.35) * open * 1.5;
        if (kind > 19.5) col += vec3(1.0, 0.55, 0.25) * 0.20 * pow(1.0 - max(dot(n, -d), 0.0), 2.5);
        // Glare, then fireflies.
        float halo = length(cross(GEM - o, d));
        col += vec3(0.02, 0.30, 0.30) * exp(-halo * halo * 1.6);
        halo = length(cross(KEY - o, d));
        col += vec3(0.42, 0.24, 0.04) * exp(-halo * halo * 3.0) * (1.0 - u_state.z);
        for (int i = 0; i < 12; i++) {
            float h = float(i) * 1.7;
            vec2 at = vec2(fract(h * 0.37 + 0.02 * sin(t * 0.5 + h)), 0.16 + 0.74 * fract(h * 0.61 + 0.03 * cos(t * 0.4 + h * 2.0)));
            vec2 off = (uv - at) * vec2(160.0, 100.0);
            col += vec3(0.75, 0.9, 0.2) * 0.35 * (0.5 + 0.5 * sin(t * 2.0 + h * 5.0)) / (0.25 + dot(off, off) * 2.5);
        }
        col = film(vivid(col, 1.12));
        vec2 v = uv - 0.5;
        color = vec4(col * (1.0 - 0.85 * dot(v, v)) + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { u_walker: float4, u_state: float4, u_sky: float4 }
var effect = gfx::Pipeline { 0 };

struct Place { x: f64, y: f64 }
// Where the traveller is after walking `path` units. The branch to the key is 39 units long, so
// going there and back adds 78 units.
fn along(path: f64, kept: bool) -> Place {
    let extra = if kept { 0.0 } else { 78.0 };
    let x = if path < 29 { 16 + path } else { clamp(16 + path - extra, 45, 142) };
    let y = if kept { 68.0 } else { 68 - max(0, 39 - abs(path - 68)) };
    return Place { x, y };
}

// The first trip fetches a key. On the next trip the actor starts at
// the same house but can take the shortcut if the inventory survived.
export "loop-memory" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(CLEARING); }
    let limit = number_control("seconds", 3);
    let age = t%limit;
    let lap = floor(t/limit) as i64%2;
    let kept = toggle("remember") && lap == 1;
    let has_key = kept || age >= 1.55;
    let path = age*44;
    let here = along(path, kept);
    // Look at two nearby moments to see which way the walk goes, so that corners are rounded.
    let from = along(max(path - 5, 0), kept);
    let to = along(path + 5, kept);
    let done = here.x >= 141.9;
    let heading = if done { 0.0 } else { atan2(to.y - from.y, to.x - from.x) };
    fill_screen_smooth(effect, Numbers {
        float4 { (min(here.x, 133)*0.1 - 8) as f32, (5 - here.y*0.1) as f32, (0 - heading) as f32, (path*0.30) as f32 },
        float4 { t as f32, if done { 0.0 } else { 0.95 }, if has_key { 1.0 } else { 0.0 }, if has_key { ease_in_out(clamp((here.x - 66)/16, 0, 1)) as f32 } else { 0.0 } },
        float4 { (age/limit) as f32, if here.x >= 133 { 1.0 } else { 0.0 }, 0.0, 0.0 },
    });
    // The last moments of a trip go white, and the next one starts at the house.
    let fade = max(1 - (limit - age)*7, 1 - age*5);
    if fade > 0 {
        opacity(clamp(fade, 0, 1));
        rect(0, 0, 160, 100, "#eaf7ff");
        opacity(1);
    }
    round_rect(4, 4, 98, 10.5, 5.2, "rgba(10,14,34,0.80)");
    label("TRIP", 10, 6.9, "#cfe0ff", 4.6);
    label_number(lap + 1, 0, 25, 6.7, "#ffcf70", 5);
    round_rect(33, 8, 64, 2.6, 1.3, "#2c3558");
    round_rect(33, 8, max(2.6, 64*(1 - age/limit)), 2.6, 1.3, if age/limit > 0.75 { "#ff6f4d" } else { "#ffcf70" });
    round_rect(105, 4, 51, 10.5, 5.2, "rgba(10,14,34,0.80)");
    ring_w(112.5, 8.2, 1.7, if has_key { "#ffcf70" } else { "#4a5378" }, 0.9);
    line_w(112.5, 9.9, 112.5, 12.8, if has_key { "#ffcf70" } else { "#4a5378" }, 0.9);
    line_w(112.5, 12.4, 114.3, 12.4, if has_key { "#ffcf70" } else { "#4a5378" }, 0.8);
    label(if kept { "KEY KEPT" } else if has_key { "KEY FOUND" } else { "NO KEY" }, 118, 7.1, if has_key { "#ffe0a0" } else { "#8f9ac4" }, 4.3);
}
