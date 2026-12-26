namespace night_vision_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

// A freight yard at night, and somebody on patrol in it. The shader first works out how much light
// really arrives, from nearly none to far past white. What you see then depends on what does the seeing:
// the bare eye, or a tube that multiplies the light, turns it green and adds its own noise.

let NVG_FS = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_view;    // time, gain, goggles_on, bloom_on
        vec4 u_guard;   // x, z, heading, stride
    };
    const vec3 LAMP_A = vec3(-4.3, 4.1, 5.6), LAMP_B = vec3(5.4, 3.3, 8.2);
    """, sculpt::TOOLS, sculpt::PEOPLE, """
    // A shipping container with ribbed sides.
    float freight(vec3 p, vec3 size) {
        float d = box(p, size, 0.03);
        if (d > 0.2) return d;
        float rib = abs(p.x) / size.x > abs(p.z) / size.z ? p.z : p.x;
        float inside = smoothstep(0.0, 0.05, min(size.y - 0.12 - abs(p.y), 0.05));
        return d + 0.05 * inside * smoothstep(0.35, 0.65, abs(fract(rib * 2.2) - 0.5) * 2.0);
    }
    // 1 wet ground, 2 and 3 containers, 4 steel, 5 lamp, 6 crate, 7 fence, 8 wall, 9 tyre, 10 glass, 11 van; 40 up the guard.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(p.y + 0.015 * vnoise(p.xz * 3.0), 1.0);
        vec3 q;
        // Stacked containers on both sides make a lane.
        q = p - vec3(-5.6, 1.25, 8.6);
        near(hit, freight(q, vec3(1.25, 1.25, 3.2)), 2.0);
        q = p - vec3(-5.2, 3.78, 9.4);
        q.xz = turn(0.10) * q.xz;
        near(hit, freight(q, vec3(1.25, 1.25, 3.2)), 3.0);
        q = p - vec3(6.6, 1.25, 11.0);
        q.xz = turn(-0.12) * q.xz;
        near(hit, freight(q, vec3(1.3, 1.25, 3.4)), 3.0);
        q = p - vec3(1.6, 1.25, 14.6);
        near(hit, freight(q, vec3(3.3, 1.25, 1.25)), 2.0);
        q = p - vec3(2.3, 3.78, 14.8);
        near(hit, freight(q, vec3(3.3, 1.25, 1.25)), 3.0);
        // Doors have locking bars.
        q = p - vec3(-5.6, 1.25, 5.36);
        near(hit, max(length(vec2(abs(abs(q.x) - 0.55) - 0.28, q.z)) - 0.035, abs(q.y) - 1.1), 4.0);
        // A crane far behind it all.
        q = p - vec3(-2.6, 0.0, 26.0);
        near(hit, min(min(limb(q, vec3(-1.6, 0.0, 0.0), vec3(-1.2, 11.0, 0.0), 0.22, 0.2), limb(q, vec3(1.6, 0.0, 0.0), vec3(1.2, 11.0, 0.0), 0.22, 0.2)), min(limb(q, vec3(-6.0, 11.4, 0.0), vec3(9.0, 11.4, 0.0), 0.35, 0.22), min(limb(q, vec3(0.0, 14.0, 0.0), vec3(8.6, 11.5, 0.0), 0.07, 0.07), limb(q, vec3(0.0, 14.0, 0.0), vec3(0.0, 11.0, 0.0), 0.25, 0.25)))), 4.0);
        // The lamp posts.
        near(hit, min(limb(p, vec3(-4.3, 0.0, 5.75), vec3(-4.3, 4.35, 5.75), 0.07, 0.05), limb(p, vec3(-4.3, 4.35, 5.75), LAMP_A + vec3(0.0, 0.13, 0.0), 0.05, 0.05)), 4.0);
        near(hit, can(p - LAMP_A - vec3(0.0, 0.08, 0.0), 0.22, 0.05, 0.03), 4.0);
        near(hit, length(p - LAMP_A) - 0.11, 5.0);
        near(hit, box(p - LAMP_B - vec3(0.12, 0.14, 0.0), vec3(0.25, 0.05, 0.2), 0.02), 4.0);
        near(hit, length(p - LAMP_B) - 0.10, 5.0);
        // Crates and a barrel close by.
        q = p - vec3(3.15, 0.48, 5.0);
        q.xz = turn(0.3) * q.xz;
        vec3 a = abs(q);
        float d = box(q, vec3(0.5, 0.48, 0.5), 0.02);
        d = max(d, -box(vec3(a.x, a.y, a.z - 0.5), vec3(0.37, 0.35, 0.05), 0.01));
        d = max(d, -box(vec3(a.x - 0.5, a.y, a.z), vec3(0.05, 0.35, 0.37), 0.01));
        near(hit, d, 6.0);
        q = p - vec3(3.3, 1.28, 5.05);
        q.xz = turn(-0.2) * q.xz;
        near(hit, box(q, vec3(0.34, 0.31, 0.34), 0.02), 6.0);
        q = p - vec3(4.15, 0.42, 4.6);
        near(hit, can(q, 0.31, 0.42, 0.03) + 0.012 * smoothstep(0.03, 0.0, abs(abs(q.y) - 0.15)), 3.0);
        q = p - vec3(-2.9, 0.17, 4.7);
        near(hit, length(vec2(length(q.xz) - 0.3, max(abs(q.y) - 0.04, 0.0))) - 0.13, 9.0);
        q -= vec3(0.09, 0.3, 0.05);
        near(hit, length(vec2(length(q.xz) - 0.3, max(abs(q.y) - 0.04, 0.0))) - 0.13, 9.0);
        // The guard, with a rifle.
        q = p - vec3(u_guard.x, 0.0, u_guard.y);
        q.xz = turn(u_guard.z) * q.xz;
        person(hit, q, u_guard.w, 0.85, false, 40.0);
        near(hit, max(egg(q - vec3(0.035, 1.68, 0.0), vec3(0.15, 0.135, 0.135)), 1.655 - q.y), 45.0);
        near(hit, limb(q, vec3(-0.06, 1.12, 0.17), vec3(0.52, 1.02, -0.02), 0.035, 0.022), 44.0);
        near(hit, box(q - vec3(-0.21, 1.2, 0.0), vec3(0.09, 0.2, 0.15), 0.05), 45.0);
        return hit;
    }
    """, sculpt::RAYS, """
    vec3 paint_of(float kind, vec3 p) {
        float dirt = 0.6 + 0.6 * fbm(vec2(p.x + p.z, p.y) * 2.0);
        if (kind < 1.5) return vec3(0.16, 0.15, 0.14) * (0.5 + 0.9 * fbm(p.xz * 1.7)) * (abs(p.x - 0.1) < 0.06 && fract(p.z * 0.35) < 0.6 ? 3.5 : 1.0);
        if (kind < 2.5) return vec3(0.42, 0.13, 0.08) * dirt;
        if (kind < 3.5) return vec3(0.09, 0.22, 0.34) * dirt;
        if (kind < 4.5) return vec3(0.16);
        if (kind < 6.5) return vec3(0.42, 0.28, 0.15) * dirt;
        if (kind < 9.5) return vec3(0.04);
        if (kind < 40.5) return vec3(0.20, 0.21, 0.16);
        if (kind < 41.5) return vec3(0.62, 0.44, 0.34);
        if (kind < 43.5) return vec3(0.13, 0.12, 0.10);
        return vec3(0.09, 0.09, 0.08);
    }
    float buzz(float t) { return 0.88 + 0.12 * step(0.15, fract(sin(floor(t * 11.0)) * 43.7)); }

    void main() {
        float t = u_view.x, gain = u_view.y;
        bool goggles = u_view.z > 0.5, bloom = u_view.w > 0.5;
        vec2 s = (uv - 0.5) * vec2(1.6, -1.0);
        // Held by hand: it is never quite still.
        s += 0.004 * vec2(sin(t * 0.9), cos(t * 0.7));
        vec3 o = vec3(0.35 + 0.08 * sin(t * 0.3), 1.62, -0.6), d = normalize(vec3(s.x - 0.03, s.y + 0.07, 0.98));
        vec2 hit = march(o, d, 1.5, 60.0, 110);
        // Light in the yard, in real units: 1 is a white wall by day.
        vec3 col;
        vec3 moon = normalize(vec3(0.35, 0.72, -0.42));
        if (hit.y < 0.5 || hit.x > 59.0) {
            col = vec3(0.0036, 0.0050, 0.0085) * (1.6 - 1.2 * clamp(d.y * 1.6, 0.0, 1.0)) * (0.6 + 0.9 * fbm(d.xy * 5.0 + vec2(t * 0.02, 0.0)));
            vec2 q = d.xy / d.z * 70.0;
            float star = hash21(floor(q));
            col += 0.09 * step(0.985, star) * smoothstep(0.22, 0.02, length(fract(q) - 0.5)) * (0.5 + 0.5 * sin(t * 3.0 + star * 90.0));
        } else if (hit.y > 4.5 && hit.y < 5.5) col = vec3(5.0, 3.6, 2.0);
        else {
            vec3 p = o + d * hit.x, n = facing(p, 0.003);
            vec3 paint = paint_of(hit.y, p);
            float ao = corners(p, n, 0.12);
            vec3 lit = vec3(0.020, 0.026, 0.040) * max(dot(n, moon), 0.0) * (dot(n, moon) > 0.0 ? shadow(p + n * 0.03, moon, 6.0, 8.0) : 0.0) + vec3(0.0062, 0.0078, 0.0115) * ao * (0.6 + 0.4 * n.y);
            vec3 back = reflect(d, n);
            for (int i = 0; i < 2; i++) {
                vec3 way = (i == 0 ? LAMP_A : LAMP_B) - vec3(0.0, 0.14, 0.0) - p;
                float far = length(way);
                way /= far;
                float bright = i == 0 ? 1.0 : buzz(t);
                float open = shadow(p + n * 0.03, way, far - 0.7, 12.0) * smoothstep(0.05, 0.35, way.y);
                vec3 tint = i == 0 ? vec3(1.0, 0.72, 0.42) : vec3(0.75, 0.88, 1.0);
                lit += tint * bright * open * max(dot(n, way), 0.0) * 7.0 / (1.0 + far * far);
                if (hit.y < 1.5) lit += tint * bright * open * 0.35 * pow(max(dot(back, way), 0.0), 30.0) * (0.4 + fbm(p.xz * 1.7));
            }
            col = paint * lit;
            // Mist between here and there.
            col = mix(col, vec3(0.0042, 0.0056, 0.0085), 1.0 - exp(-0.022 * hit.x));
        }
        // Haze round the lamps, as wide as the tube smears it when bloom is on.
        float halo = 0.0;
        vec3 warm = vec3(0.0);
        for (int i = 0; i < 2; i++) {
            vec3 at = (i == 0 ? LAMP_A : LAMP_B) - o;
            float along = dot(at, d), miss = length(cross(d, at)) / length(at);
            float seen = along > 0.0 ? 1.0 : 0.0, bright = i == 0 ? 1.0 : buzz(t);
            warm += (i == 0 ? vec3(1.0, 0.72, 0.42) : vec3(0.75, 0.88, 1.0)) * bright * seen * (0.0016 / (0.004 + miss * miss * 6.0));
            halo += bright * seen * (0.034 / (0.0035 + miss * miss) * 0.028 + 0.055 * exp(-miss * 7.0) + 0.10 * smoothstep(0.012, 0.0, abs(miss - 0.15)) * 0.35);
        }
        col += warm * 0.10;

        if (!goggles) {
            // The bare eye: hardly any colour is left in light this weak.
            float grey = dot(col, vec3(0.30, 0.59, 0.11));
            col = mix(vec3(grey) * vec3(0.8, 0.95, 1.25), col, smoothstep(0.0, 0.16, grey));
            col = film(col * 1.0);
            col += (hash21(gl_FragCoord.xy + fract(t) * 91.0) - 0.5) * 0.012;
        } else {
            // One: multiply. Two: a single brightness, on a curve that never clips. Three: noise, most where it works hardest.
            float light = dot(col, vec3(0.42, 0.44, 0.14)) * gain * 5.5;
            if (bloom) light += halo * gain * 0.22;
            vec2 cell = floor(gl_FragCoord.xy / 1.6);
            float frame = floor(t * 30.0);
            float noise = hash21(cell + vec2(frame * 17.3, frame * 9.1)) + hash21(cell * 0.5 + vec2(frame * 5.7, frame * 21.0)) - 1.0;
            light += noise * (0.010 + 0.0030 * gain + 0.10 * sqrt(max(light, 0.0)) * (0.5 + gain * 0.03));
            // Now and then a single electron makes a bright spark.
            light += 0.8 * step(0.99965, hash21(cell + frame * 3.1)) * min(gain * 0.06, 1.0);
            float v = 1.0 - exp(-max(light, 0.0) * 1.35);
            col = mix(vec3(0.0, 0.045, 0.02), vec3(0.16, 1.0, 0.36), v) * (0.10 + 1.05 * v) + vec3(0.62, 0.35, 0.45) * pow(v, 5.0);
            // Four: scan lines, and a slow bar.
            float row = gl_FragCoord.y / 600.0 * 200.0;
            col *= 0.90 + 0.10 * sin(row * 6.2831853);
            col *= 1.0 + 0.09 * exp(-pow((fract(uv.y - t * 0.13) - 0.5) * 9.0, 2.0));
            // Five: two round lenses side by side.
            vec2 e = (uv - vec2(0.5)) * vec2(1.6, 1.0);
            float lens = min(length(e - vec2(0.27, 0.0)), length(e + vec2(0.27, 0.0)));
            col *= smoothstep(0.482, 0.470, lens) * (1.0 - 0.62 * smoothstep(0.22, 0.48, lens));
            col += vec3(0.02, 0.16, 0.07) * exp(-pow((lens - 0.477) * 120.0, 2.0));
        }
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_view: float4,
    u_guard: float4,
}

var effect = gfx::Pipeline { 0 };
var built = false;

// The guard walks across the yard, turns round and walks back.
let REACH = 2.5;
let PACE = 0.95;

fn ease_turn(k: f64) -> f64 { k * k * (3.0 - 2.0 * k) }

export "night-vision" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(NVG_FS);
        built = true;
    }

    let gain = number_control("gain", 14);
    let goggles_on = toggle("goggles");
    let across = 2 * REACH / PACE;
    let c = (time + 1.2) % (2 * (across + 1.0));
    let back = c >= across + 1.0;
    let u = if back { c - across - 1.0 } else { c };
    let gone = min(u, across) * PACE;
    let turned = PI * ease_turn(clamp(u - across, 0.0, 1.0));
    let gx = if back { REACH - gone } else { gone - REACH };
    let heading = if back { PI + turned } else { turned };
    fill_screen_smooth(effect, Numbers {
        float4 { time as f32, gain as f32, if goggles_on { 1.0 } else { 0.0 }, if toggle("bloom") { 1.0 } else { 0.0 } },
        float4 { gx as f32, (7.2 + 0.25 * gx) as f32, heading as f32, ((gone / 1.22 * 2 * PI) % (2 * PI)) as f32 },
    });

    // Tactical phosphor-green battery & gain HUD readout tucked cleanly inside the binocular optics
    if goggles_on {
        opacity(0.6);
        round_rect(29.5, 80.4, 33.5, 6.6, 1.6, "#021207");
        round_rect(101.5, 80.4, 24.5, 6.6, 1.6, "#021207");
        opacity(0.9);
        // Bottom-left tube: Gain readout
        label("NVG  GAIN", 32.0, 82.0, "#6dff92", 3.2, 0.0);
        label_number(gain, 0, 54.0, 82.0, "#b8ffc8", 3.2, 0.0);
        label("X", if gain >= 9.5 { 59.0 } else { 56.5 }, 82.0, "#6dff92", 3.2, 0.0);

        // Bottom-right tube: Tactical battery indicator
        let bx = 104.0;
        let by = 82.2;
        box(bx, by, 10.5, 4.0, "#6dff92");
        rect(bx + 10.5, by + 1.0, 1.1, 2.0, "#6dff92");
        for seg in 4 {
            rect(bx + 1.1 + seg * 2.2, by + 0.9, 1.6, 2.2, "#8cffaa");
        }
        label("94%", bx + 13.5, 82.0, "#6dff92", 3.2, 0.0);
        opacity(1.0);
    }
}
