namespace shoreline_blend_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

// A palm beach seen from a few metres up. Each pixel sends out one ray that finds the ground, and works
// out where the flat water would be on the way there. The gap between the two is the water's depth, and
// the soft edge, the foam and the rings around the rocks all come from that one number.
let SHORE_FS = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_time;   // time, swash, rising, width
        vec4 u_ctl;    // soft, foamy, waves, hover
        vec4 u_ptr;    // where the dropped rock lies on the ground: x, z
    };
    const vec3 TO_SUN = vec3(-0.62, 0.66, 0.42);
    """, sculpt::TOOLS, sculpt::NATURE, """
    // How far up the beach this spot is, in metres. Negative is out at sea.
    float inland(vec2 p) {
        return -(p.x * 0.42 + p.y * 0.90) + 1.15 + 0.75 * sin(p.x * 0.55 + 0.6) + 0.25 * sin(p.x * 1.6 + 2.0);
    }
    // The height of the sand. Calm sea level is 0.
    float ground(vec2 p) {
        float s = inland(p);
        float h = s > 0.0 ? 0.105 * s + 0.012 * s * s : 0.13 * s - 0.018 * s * s;
        return max(h, -2.3) + 0.012 * sin(s * 9.0 + 2.0 * vnoise(p * 0.9)) * smoothstep(1.2, -0.5, s) + 0.05 * (vnoise(p * 1.1) - 0.5) + 0.02 * (vnoise(p * 4.0) - 0.5) * smoothstep(0.8, 2.5, s);
    }
    float boulder(vec3 p, float r, float seed) {
        p.y *= 1.35;
        float d = length(p) - r;
        if (d > 0.5) return d * 0.6;
        // Flat faces cut into a ball, then a rough skin.
        for (int i = 0; i < 6; i++) {
            float fi = float(i) + seed * 7.0;
            vec3 n = normalize(vec3(sin(fi * 2.4), 0.55 * sin(fi * 1.7 + 1.0) + 0.25, cos(fi * 2.4)));
            d = -blend(-d, -(dot(p, n) - r * (0.68 + 0.2 * hash11(fi))), 0.14);
        }
        return (d + 0.035 * vnoise(p.xz * 5.0 + p.y * 4.0) + 0.016 * vnoise(p.xy * 14.0 + p.z * 9.0)) * 0.62;
    }
    // 1 sand, 2 rock, 3 starfish, 4 shell, 5 white paint, 6 blue paint, 7 wood, 10 to 12 palm.
    vec2 scene(vec3 p) {
        vec2 hit = vec2((p.y - ground(p.xz)) * 0.8, 1.0);
        near(hit, boulder(p - vec3(-1.95, 0.05, 2.45), 0.62, 1.0), 2.0);
        near(hit, boulder(p - vec3(-1.05, -0.12, 2.75), 0.38, 4.0), 2.0);
        near(hit, boulder(p - vec3(1.75, -0.1, 1.55), 0.72, 2.0), 2.0);
        near(hit, boulder(p - vec3(2.7, -0.2, 1.15), 0.42, 5.0), 2.0);
        near(hit, boulder(p - vec3(3.6, -0.5, 3.7), 0.95, 3.0), 2.0);
        near(hit, boulder(p - vec3(-3.9, -0.45, 5.4), 1.0, 6.0), 2.0);
        if (u_ctl.w > 0.5) near(hit, boulder(p - vec3(u_ptr.x, ground(u_ptr.xy) + 0.16, u_ptr.y), 0.52, 8.0), 2.0);
        vec3 q;
        float d;
        // Two starfish and a few shells.
        for (int i = 0; i < 2; i++) {
            q = p - (i == 0 ? vec3(0.95, 0.0, -0.35) : vec3(-2.2, 0.0, 0.85));
            q.y = p.y - ground(p.xz);
            d = length(q) - 0.4;
            if (d < 0.1) {
                float a = atan(q.z, q.x) + float(i);
                a = abs(mod(a, 1.2566371) - 0.62831853);
                float r = length(q.xz);
                vec2 l = r * vec2(cos(0.62831853 - a), sin(0.62831853 - a));
                d = length(vec3(max(l.x - 0.21, 0.0), l.y, q.y * 1.4)) - 0.055 + 0.03 * clamp(l.x / 0.21, 0.0, 1.0);
            }
            near(hit, d * 0.7, 3.0);
        }
        for (int i = 0; i < 3; i++) {
            q = p - (i == 0 ? vec3(0.15, 0.0, 0.05) : i == 1 ? vec3(2.0, 0.0, -0.75) : vec3(-0.9, 0.0, 1.0));
            q.y = p.y - ground(p.xz);
            near(hit, egg(q, vec3(0.085, 0.045, 0.07)) + 0.006 * abs(sin(atan(q.z, q.x + 0.06) * 13.0)), 4.0);
        }
        // A small rowing boat pulled up on the sand.
        q = p - vec3(-0.75, 0.52, -1.35);
        d = length(q) - 1.35;
        if (d > 0.3) near(hit, d, 5.0);
        else {
            q.xz = turn(0.62) * q.xz;
            q.yz = turn(0.13) * q.yz;
            float f = clamp(q.x / 1.12, -1.0, 1.0), wide = 0.44 * sqrt(max(1.0 - f * f * (f > 0.0 ? 1.0 : 0.62), 0.0));
            float rail = 0.10 + 0.14 * f * f, low = clamp((q.y + 0.32) / 0.42, 0.0, 1.0);
            float side = wide * mix(0.55, 1.0, sqrt(low));
            float shell = max(max(abs(q.z) - side, abs(q.x) - 1.12), max(q.y - rail, -0.3 - q.y));
            shell = max(shell, -max(max(abs(q.z) - side + 0.045, abs(q.x) - 1.05), -0.24 - q.y));
            near(hit, shell * 0.6, abs(q.z) < side - 0.03 ? 7.0 : q.y > rail - 0.07 ? 5.0 : 6.0);
            near(hit, box(q - vec3(-0.12, 0.02, 0.0), vec3(0.11, 0.018, 0.40), 0.01), 7.0);
            near(hit, box(q - vec3(-0.68, 0.05, 0.0), vec3(0.11, 0.018, 0.36), 0.01), 7.0);
            near(hit, limb(q, vec3(-0.9, 0.12, 0.10), vec3(0.75, 0.16, -0.12), 0.022, 0.022), 7.0);
            near(hit, egg(q - vec3(0.86, 0.165, -0.135), vec3(0.2, 0.02, 0.06)), 7.0);
        }
        palm(hit, p - vec3(-4.9, 0.4, 0.4), 2.6, 0.5, 0.3, u_time.x);
        return hit;
    }
    """, sculpt::RAYS, """
    vec3 paint_of(float kind, vec3 p, float level) {
        if (kind < 1.5) {
            // Sand that was under water a moment ago is dark, and dries as the wave leaves.
            float h = ground(p.xz);
            float damp = smoothstep(0.10, 0.02, h - max(level, u_ctl.z > 0.5 ? 0.09 + 0.04 * u_time.y / 0.17 : 0.0) + 0.03 * vnoise(p.xz * 3.0));
            vec3 dry = vec3(0.86, 0.66, 0.42) * (0.82 + 0.26 * fbm(p.xz * 3.0)) * (0.93 + 0.14 * hash21(floor(p.xz * 90.0)));
            return mix(dry, dry * vec3(0.56, 0.52, 0.50), damp);
        }
        if (kind < 2.5) return mix(vec3(0.30, 0.25, 0.22), vec3(0.50, 0.42, 0.35), fbm(p.xy * 3.0 + p.z * 2.0)) * mix(vec3(0.42, 0.50, 0.38), vec3(1.0), smoothstep(level + 0.02, level + 0.20, p.y));
        if (kind < 3.5) return vec3(0.95, 0.24, 0.08) * (0.75 + 0.5 * hash21(floor(p.xz * 40.0)));
        if (kind < 4.5) return vec3(0.96, 0.76, 0.66);
        if (kind < 5.5) return vec3(0.90, 0.86, 0.78);
        if (kind < 6.5) return vec3(0.05, 0.30, 0.52);
        if (kind < 7.5) return vec3(0.50, 0.29, 0.15) * (0.7 + 0.5 * vnoise(vec2(p.x + p.z, p.x - p.z) * vec2(4.0, 26.0)));
        if (kind < 10.5) return vec3(0.40, 0.29, 0.19) * (0.75 + 0.25 * sin(p.y * 14.0));
        if (kind < 11.5) return mix(vec3(0.08, 0.30, 0.04), vec3(0.42, 0.56, 0.08), vnoise(p.xz * 2.0));
        return vec3(0.26, 0.15, 0.06);
    }
    vec3 sky(vec3 d) { return mix(vec3(0.62, 0.80, 0.95), vec3(0.10, 0.36, 0.78), sqrt(clamp(d.y, 0.0, 1.0))); }

    void main() {
        float t = u_time.x, width = u_time.w;
        bool soft = u_ctl.x > 0.5, foamy = u_ctl.y > 0.5, waves = u_ctl.z > 0.5;
        vec3 o = vec3(0.2, 5.4, -4.6);
        vec3 ahead = normalize(vec3(0.05, -0.80, 0.70)), side = normalize(cross(vec3(0.0, 1.0, 0.0), ahead)), above = cross(ahead, side);
        vec2 s = (uv - 0.5) * vec2(1.6, -1.0);
        vec3 d = normalize(ahead * 0.95 + side * s.x + above * s.y);

        vec2 hit = march(o, d, 0.8, 26.0, 120);
        vec3 p = o + d * hit.x;
        // Where this ray meets the water, and how much water lies between there and the ground.
        float level = u_time.y;
        vec3 w = o + d * (o.y - level) / -d.y;
        if (waves) level += 0.022 * sin(t * 1.35 + w.x * 1.2 + w.z * 0.5) + 0.010 * sin(t * 2.4 - w.x * 2.6);
        float to_water = (o.y - level) / -d.y;
        w = o + d * to_water;
        float gap = hit.x - to_water;       // along the view ray
        float depth = level - p.y;          // straight down

        vec3 n = facing(p, 0.003);
        vec3 paint = paint_of(hit.y, p, level);
        float open = (dot(n, TO_SUN) > 0.0 ? shadow(p + n * 0.02, TO_SUN, 7.0, 9.0) : 0.0), ao = corners(p, n, 0.07);
        float leaf = hit.y > 10.5 && hit.y < 11.5 ? 1.0 : 0.0, sunny = dot(n, TO_SUN);
        float net = gap > 0.0 ? 0.55 + 1.5 * caustic(p.xz * 0.17, t * 0.5) * smoothstep(0.0, 0.5, depth) : 1.0;
        vec3 lit = vec3(3.0, 2.45, 1.75) * open * mix(max(sunny, 0.0), 0.35 + 0.65 * abs(sunny), leaf) * mix(1.0, net, smoothstep(0.0, 0.25, depth));
        lit += vec3(0.34, 0.46, 0.66) * ao * (0.6 + 0.4 * n.y) + vec3(0.30, 0.20, 0.10) * ao * max(0.5 - n.y, 0.0);
        vec3 col = paint * lit;
        if (hit.y < 2.5) {
            // A thin film of water left on the sand shines.
            float film_left = smoothstep(0.07, 0.0, p.y - level) * step(gap, 0.0);
            col += film_left * (0.35 * sky(reflect(d, n)) * pow(1.0 - max(dot(n, -d), 0.0), 2.0) + 0.5 * shine(n, -d, TO_SUN, 0.28));
        }

        if (gap > 0.0) {
            vec2 q = w.xz;
            vec3 rn = normalize(vec3(0.05 * (sin(q.x * 3.1 + t * 1.5 + 1.5 * sin(q.y * 1.7)) + 1.4 * (vnoise(q * 4.0 + t * 0.7) - 0.5)), 1.0, 0.05 * (sin(q.y * 3.7 - t * 1.3 + 1.3 * sin(q.x * 1.9)) + 1.4 * (vnoise(q * 4.0 - t * 0.6 + 30.0) - 0.5))));
            // Soft: the sand fades out little by little, red first. Hard: the water is one flat sheet.
            vec3 lets = soft ? exp(-vec3(1.55, 0.42, 0.34) * gap * 1.25) : vec3(0.06, 0.18, 0.20);
            vec3 body = mix(vec3(0.02, 0.44, 0.48), vec3(0.004, 0.13, 0.30), smoothstep(0.25, 2.1, depth));
            vec3 back = reflect(d, rn);
            float fres = 0.02 + 0.98 * pow(1.0 - clamp(dot(rn, -d), 0.0, 1.0), 5.0);
            vec3 sea = mix(body, col, lets);
            sea = mix(sea, sky(back), fres * (soft ? smoothstep(0.0, 0.12, gap) : 1.0));
            sea += vec3(1.0, 0.9, 0.7) * min(shine(rn, -d, TO_SUN, 0.09) * 0.10, 1.2);
            if (foamy) {
                // Lace: noise that gets eaten away as the water gets deeper.
                float lace = 0.55 * vnoise(q * 7.0 + vec2(t * 0.25, -t * 0.2)) + 0.45 * vnoise(q * 17.0 - vec2(t * 0.3, 0.0));
                float bubbles = abs(vnoise(q * 5.0 + 1.5 * vnoise(q * 3.0) + t * 0.12) - 0.5) * 2.0;
                float edge = clamp(1.0 - depth / max(width, 0.01), 0.0, 1.0);
                float foam = smoothstep(0.0, 0.32, edge - lace * 0.75 + 0.22) * smoothstep(1.0, 0.75, 1.0 - edge);
                foam = max(foam, smoothstep(0.82, 1.0, 1.0 - depth / 0.03) * 0.9);
                // Bands that ride in with each wave: depth plus time.
                float ride = fract(depth * 1.35 + t * 0.143);
                float band = smoothstep(0.10, 0.0, abs(ride - 0.5)) * smoothstep(1.35, 0.35, depth) * smoothstep(width * 0.5, width * 1.6, depth);
                foam = max(foam, band * smoothstep(0.30, 0.12, bubbles + 0.25 * lace) * 0.95);
                foam = max(foam, smoothstep(0.15, 0.03, bubbles) * smoothstep(width * 4.5, width, depth) * 0.55);
                vec3 white = vec3(0.98, 1.0, 1.0) * (0.80 + 0.5 * open * lace + 0.25 * open);
                sea = mix(sea, white, clamp(foam, 0.0, 1.0));
            }
            col = sea;
        }
        col = film(vivid(col, 1.15));
        col *= 1.0 - 0.22 * dot(uv - 0.5, uv - 0.5) * 2.0;
        color = vec4(col + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers {
    u_time: float4,
    u_ctl: float4,
    u_ptr: float4,
}

var effect = gfx::Pipeline { 0 };
var built = false;

export "shoreline-blend" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(SHORE_FS);
        built = true;
    }

    let soft = toggle("soft");
    let foamy = toggle("foam");
    let waves = toggle("waves");
    let width = number_control("width", 0.14);

    let swash = if waves { 0.14 * sin(time * 0.9) + 0.03 * sin(time * 2.3 + 1.0) } else { 0.0 };
    let rising = if waves { 0.14 * 0.9 * cos(time * 0.9) + 0.03 * 2.3 * cos(time * 2.3 + 1.0) } else { 0.0 };

    // Send the pointer down the same way as the pixels, to the spot where it meets sea level.
    let norm = sqrt(0.05 * 0.05 + 0.80 * 0.80 + 0.70 * 0.70);
    let ax = 0.05 / norm;
    let ay = -0.80 / norm;
    let az = 0.70 / norm;
    let flat = hypot(ax, az);
    let sx = (px / 160.0 - 0.5) * 1.6;
    let sy = 0.5 - py / 100.0;
    let dx = ax * 0.95 + sx * az / flat - sy * ax * ay / flat;
    let dy = ay * 0.95 + sy * flat;
    let dz = az * 0.95 - sx * ax / flat - sy * az * ay / flat;
    let far = 5.4 / max(0 - dy, 0.05);

    fill_screen_smooth(effect, Numbers {
        float4 { time as f32, swash as f32, rising as f32, width as f32 },
        float4 {
            if soft { 1.0 } else { 0.0 },
            if foamy { 1.0 } else { 0.0 },
            if waves { 1.0 } else { 0.0 },
            if hover { 1.0 } else { 0.0 },
        },
        float4 { (0.2 + dx * far) as f32, (dz * far - 4.6) as f32, 0.0, 0.0 },
    });
}
