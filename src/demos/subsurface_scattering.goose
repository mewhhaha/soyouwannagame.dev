namespace subsurface_scattering_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Gummy bears in front of a lamp. Light goes in at the back, loses some colours on the way and
// comes out of the front, so thin parts glow brighter than thick ones.
let GUMMIES = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 lamp;    // position, time
        vec4 knobs;   // light gets through, how far, coloured shadows
    };

    float hash21(vec2 p) {
        vec3 q = fract(vec3(p.xyx) * 0.1031);
        q += dot(q, q.yzx + 33.33);
        return fract((q.x + q.y) * q.z);
    }

    // Smooth random hills between 0 and 1.
    float vnoise(vec2 p) {
        vec2 i = floor(p), f = fract(p);
        f = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
                   mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
    }

    float fbm(vec2 p) {
        float sum = 0.0, size = 0.5;
        for (int i = 0; i < 4; i++) {
            sum += size * vnoise(p);
            p = mat2(0.8, 0.6, -0.6, 0.8) * p * 2.03 + 11.7;
            size *= 0.5;
        }
        return sum;
    }

    mat2 turn(float a) { return mat2(cos(a), -sin(a), sin(a), cos(a)); }

    // Join two shapes with a soft seam.
    float blend(float a, float b, float k) {
        float h = max(k - abs(a - b), 0.0) / k;
        return min(a, b) - h * h * k * 0.25;
    }

    float box(vec3 p, vec3 size, float round_by) {
        vec3 q = abs(p) - size + round_by;
        return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - round_by;
    }

    // A limb from a to b that is ra thick at one end and rb at the other.
    float limb(vec3 p, vec3 a, vec3 b, float ra, float rb) {
        vec3 pa = p - a, ba = b - a;
        float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
        return length(pa - ba * h) - mix(ra, rb, h);
    }

    float egg(vec3 p, vec3 r) {
        float k = length(p / r);
        return k * (k - 1.0) / max(length(p / (r * r)), 0.0001);
    }

    float can(vec3 p, float r, float h, float round_by) {
        vec2 q = vec2(length(p.xz) - r, abs(p.y) - h) + round_by;
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - round_by;
    }

    // One bear, one unit tall, standing on the table.
    float gummy(vec3 p) {
        vec3 m = vec3(abs(p.x), p.yz);
        float d = egg(p - vec3(0.0, 0.36, 0.02), vec3(0.235, 0.29, 0.19));
        d = blend(d, egg(p - vec3(0.0, 0.33, -0.12), vec3(0.15, 0.17, 0.10)), 0.08);
        vec3 h = p - vec3(0.0, 0.74, -0.01);
        float head = egg(h, vec3(0.205, 0.185, 0.18));
        head = blend(head, egg(h - vec3(0.0, -0.045, -0.155), vec3(0.085, 0.065, 0.07)), 0.05);
        head = blend(head, egg(h - vec3(0.0, -0.015, -0.225), vec3(0.03, 0.022, 0.02)), 0.02);
        vec3 e = vec3(abs(h.x), h.yz);
        float ear = egg(e - vec3(0.155, 0.155, 0.02), vec3(0.075, 0.075, 0.055));
        ear = max(ear, -(length(e - vec3(0.158, 0.16, -0.055)) - 0.045));
        head = blend(head, ear, 0.04);
        // Pressed-in eyes.
        head = max(head, -(length(e - vec3(0.072, 0.045, -0.178)) - 0.022));
        d = blend(d, head, 0.07);
        d = blend(d, limb(m, vec3(0.18, 0.50, -0.05), vec3(0.155, 0.40, -0.20), 0.08, 0.072), 0.045);
        d = blend(d, limb(m, vec3(0.125, 0.12, -0.02), vec3(0.14, 0.09, -0.18), 0.105, 0.088), 0.05);
        return max(d, -p.y + 0.005);
    }

    vec3 place(int i) {
        return i == 0 ? vec3(-0.82, 0.0, 0.16) : i == 1 ? vec3(0.0, 0.0, -0.12) : i == 2 ? vec3(0.83, 0.0, 0.22) : vec3(0.52, 0.0, -0.78);
    }

    // Bear number i in its own space: moved, turned, and squeezed a little as it wobbles.
    vec3 into(vec3 p, int i) {
        p -= place(i);
        float a = i == 0 ? 0.35 : i == 1 ? -0.08 : i == 2 ? -0.45 : 0.9;
        p.xz = turn(a) * p.xz;
        float w = 0.035 * sin(lamp.w * 2.1 + float(i) * 1.9);
        p.x -= 0.10 * w * p.y * p.y * 4.0;
        if (i == 3) {
            // This one fell on its back.
            p.y -= 0.19;
            p.yz = vec2(-p.z, p.y);
            p.y += 0.45;
        }
        return p;
    }

    // What is nearest: 1 table, 2 to 5 the bears.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(p.y, 1.0);
        for (int i = 0; i < 4; i++) {
            // Far from a bear, the ball around it is close enough.
            float d = length(p - place(i) - vec3(0.0, i == 3 ? 0.2 : 0.47, 0.0)) - 0.68;
            if (d < 0.30) d = gummy(into(p, i)) * 0.9;
            if (d < hit.x) hit = vec2(d, 2.0 + float(i));
        }
        return hit;
    }

    // What the jelly swallows on the way through. Red jelly swallows green and blue.
    vec3 swallow(float kind) {
        if (kind < 2.5) return vec3(0.35, 5.6, 7.5);
        if (kind < 3.5) return vec3(0.25, 1.75, 9.0);
        if (kind < 4.5) return vec3(4.6, 0.55, 5.6);
        return vec3(0.55, 6.0, 1.9);
    }
    vec3 paint_of(float kind) { return exp(-0.42 * swallow(kind)); }

    // Step along a ray until it touches something. Returns the distance and what it touched.
    vec2 march(vec3 o, vec3 d, float far) {
        float t = 0.05;
        vec2 hit = vec2(0.0);
        for (int i = 0; i < 140; i++) {
            hit = scene(o + d * t);
            if (hit.x < 0.0012 * t) break;
            t += hit.x * 0.9;
            if (t > far) return vec2(far, 0.0);
        }
        return vec2(t, hit.y);
    }

    vec3 facing(vec3 p, float e) {
        vec3 n = vec3(0.0);
        for (int i = 0; i < 4; i++) {
            vec3 k = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
            n += k * scene(p + k * e).x;
        }
        return normalize(n + vec3(0.0, 1e-7, 0.0));
    }

    // How much of the light gets here. Near misses leave a soft edge.
    float shadow(vec3 p, vec3 l, float far, float hard) {
        float open = 1.0, t = 0.03;
        for (int i = 0; i < 36; i++) {
            float h = scene(p + l * t).x;
            open = min(open, 0.5 + 0.5 * hard * h / t);
            if (open < 0.0 || t > far) break;
            t += clamp(h, 0.015 + 0.03 * t, 0.5);
        }
        open = clamp(open, 0.0, 1.0);
        return open * open * (3.0 - 2.0 * open);
    }

    // Corners see less of the sky.
    float corners(vec3 p, vec3 n) {
        float hidden = 0.0, w = 1.0;
        for (int i = 1; i < 5; i++) {
            float h = 0.07 * float(i);
            hidden += (h - scene(p + n * h).x) * w;
            w *= 0.75;
        }
        return clamp(1.0 - 1.9 * hidden, 0.0, 1.0);
    }

    // The highlight a light leaves on a surface. Low roughness: small and bright. High: wide and dim.
    float shine(vec3 n, vec3 v, vec3 l, float rough) {
        vec3 h = normalize(v + l);
        float a = rough * rough, a2 = a * a;
        float nh = max(dot(n, h), 0.0), nl = max(dot(n, l), 0.0), nv = max(dot(n, v), 0.05);
        float k = nh * nh * (a2 - 1.0) + 1.0;
        return nl * a2 / (12.6 * k * k * mix(nl * nv, 0.5 * (nl + nv), a) + 0.0001);
    }

    // Fit bright light onto the screen, then encode it for the display.
    vec3 film(vec3 x) {
        x = clamp(x * (2.51 * x + 0.03) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
        return pow(x, vec3(1.0 / 2.2));
    }

    // Walk from a point towards the lamp and add up how much jelly is in the way.
    vec3 through(vec3 p, vec3 l, float far, float first) {
        vec3 lost = vec3(0.0);
        float jitter = hash21(gl_FragCoord.xy + 9.0);
        float stride = far / 24.0;
        for (int i = 0; i < 24; i++) {
            vec2 h = scene(p + l * (first + stride * (float(i) + jitter)));
            if (h.y > 1.5) lost += swallow(h.y) * smoothstep(0.02, -0.02, h.x) * stride;
        }
        return lost;
    }

    // The table: pale wood with the light, the bears' shadows and the colours that leak into them.
    vec3 table(vec3 p, bool full, out float dark) {
        dark = 1.0;
        vec3 to = lamp.xyz - p;
        float far = length(to);
        to /= far;
        vec3 power = vec3(1.0, 0.90, 0.76) * 13.0 / (0.7 + far * far);
        vec3 paint = vec3(0.66, 0.60, 0.54) * (0.93 + 0.1 * fbm(p.xz * vec2(3.0, 24.0)));
        vec3 open = vec3(1.0);
        // Skip the slow part when no bear stands between here and the lamp.
        bool near = false;
        for (int i = 0; i < 4; i++) {
            vec3 c = place(i) + vec3(0.0, i == 3 ? 0.2 : 0.47, 0.0) - p;
            near = near || length(c - to * max(dot(c, to), 0.0)) < 0.95;
        }
        if (full && near) {
            dark = shadow(p + vec3(0.0, 0.004, 0.0), to, far, 11.0);
            // Rounded jelly also gathers light like a lens, so the middle of the shadow is bright.
            vec3 leak = exp(-through(p, to, min(far, 2.2), 0.01) * 0.75 / knobs.y) * 0.85;
            open = mix(vec3(dark), max(vec3(dark), leak), knobs.z * knobs.x);
        }
        return paint * (power * 0.32 * max(to.y, 0.0) * open + vec3(0.085, 0.10, 0.15));
    }

    void main() {
        vec3 o = vec3(0.10 * sin(lamp.w * 0.21), 1.32, -3.2);
        vec3 look = normalize(vec3(0.05, 0.47, 0.0) - o);
        vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), look));
        vec2 s = (uv - 0.5) * vec2(1.6, -1.0);
        vec3 d = normalize(look * 1.62 + side * s.x + cross(look, side) * s.y);
        vec2 hit = march(o, d, 14.0);
        vec3 p = o + d * hit.x;
        float kind = hit.y;
        vec3 back = vec3(0.028, 0.040, 0.062);
        vec3 col = back;

        vec3 to = lamp.xyz - p;
        float far = length(to);
        to /= far;
        vec3 power = vec3(1.0, 0.90, 0.76) * 13.0 / (0.7 + far * far);

        if (kind > 0.5 && kind < 1.5) {
            float dark = 1.0;
            col = table(p, true, dark) * mix(0.35, 1.0, corners(p, vec3(0.0, 1.0, 0.0)));
            // The varnish shows a dim reflection of the bears.
            vec3 r = reflect(d, vec3(0.0, 1.0, 0.0));
            float edge = 0.03 + 0.5 * pow(1.0 - max(-d.y, 0.0), 5.0);
            vec2 seen = edge > 0.004 && p.z > -1.7 && p.z < 1.0 ? march(p + vec3(0.0, 0.01, 0.0), r, 1.6) : vec2(0.0);
            if (seen.y > 1.5) col = mix(col, paint_of(seen.y) * (knobs.x > 0.5 ? 1.0 : 0.35), edge * 1.6);
            col += power * 0.05 * shine(vec3(0.0, 1.0, 0.0), -d, to, 0.33) * dark;
            col = mix(back, col, exp(-0.016 * hit.x * hit.x * max(hit.x - 3.0, 0.0)));
        } else if (kind > 1.5) {
            vec3 n = facing(p, 0.0015);
            vec3 paint = paint_of(kind);
            vec3 eats = swallow(kind);
            float ao = corners(p, n);
            float open = shadow(p + n * 0.012, to, far, 12.0);

            // Plain plastic: light stops at the surface.
            vec3 solid = paint * (power * 0.32 * max(dot(n, to), 0.0) * open + vec3(0.10, 0.12, 0.17) * (0.6 + 0.4 * n.y) * ao);

            // Jelly. First, light that went in on the lamp's side and came out here.
            vec3 lost = through(p - n * 0.015, to, min(far, 1.5), 0.0);
            // Every ray is bent and bounced, so even thin parts pick up some colour.
            vec3 stain = exp(-eats * 0.13);
            vec3 glow = stain * exp(-lost * 0.95 / knobs.y) * power * 0.30;
            // Light bounces around inside, so even the shaded side is not black.
            glow += paint * power * 0.085 * (0.5 + 0.5 * dot(n, to));

            // Second, what can be seen through it: bend the view ray and follow it out the other side.
            vec3 in_d = refract(d, n, 0.72);
            float t = 0.03;
            for (int i = 0; i < 26; i++) {
                float h = -scene(p + in_d * t).x;
                if (h < 0.002) break;
                t += max(h, 0.008);
            }
            vec3 out_p = p + in_d * t;
            vec3 out_d = normalize(mix(in_d, d, 0.4));
            vec3 behind = back * 2.0;
            if (out_d.y < -0.02) {
                vec3 f = out_p + out_d * (out_p.y / -out_d.y);
                float unused;
                behind = mix(table(f, false, unused), back, smoothstep(2.0, 6.0, f.z));
            }
            glow += stain * behind * exp(-eats * t * 0.9 / knobs.y) * 0.55;
            col = mix(solid, glow * (0.55 + 0.45 * ao), knobs.x);

            // A wet skin on top: the lamp, a window, and brighter edges.
            float edge = pow(1.0 - max(dot(n, -d), 0.0), 5.0);
            vec3 r = reflect(d, n);
            vec2 w = abs(vec2(r.x + 0.35, r.y - 0.55)) - vec2(0.24, 0.20);
            float window = smoothstep(0.05, -0.03, max(w.x, w.y)) * smoothstep(0.0, 0.02, abs(r.x + 0.35)) * step(r.z, 0.2);
            col += power * 0.05 * shine(n, -d, to, 0.16) * open;
            col += vec3(0.65, 0.80, 1.0) * window * (0.22 + 0.5 * edge) + vec3(0.25, 0.30, 0.40) * edge * ao;
        }

        // The lamp itself: a small bright ball with a halo.
        vec3 l = lamp.xyz - o;
        float along = dot(l, d);
        float off = length(l - d * along);
        if (along < hit.x || kind < 0.5) col = mix(col, vec3(5.0, 4.3, 3.2), smoothstep(0.075, 0.065, off));
        col += vec3(1.0, 0.80, 0.55) * (0.10 * exp(-off * 3.2) + 0.35 * exp(-off * 14.0));

        col = film(col * 1.05);
        col *= 1.0 - 0.45 * dot(s, s);
        color = vec4(col + (hash21(gl_FragCoord.xy + 5.0) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { lamp: float4, knobs: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;
var lamp_x = 0.0;
var lamp_y = 1.0;

export "subsurface-scattering" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(GUMMIES);
        built = true;
    }
    // The lamp hangs behind the bears. It swings by itself, or follows the pointer.
    let to_x = if hover { (px / 160.0 - 0.5) * 4.6 } else { 0.42 + 0.9 * sin(time * 0.6) };
    let to_y = if hover { max(0.35, 2.05 - py / 100.0 * 2.0) } else { 1.22 + 0.15 * sin(time * 0.9) };
    let k = if dt == 0.0 { 1.0 } else { min(1.0, dt * 8.0) };
    lamp_x += (to_x - lamp_x) * k;
    lamp_y += (to_y - lamp_y) * k;
    fill_screen_smooth(effect, Numbers {
        float4 { lamp_x as f32, lamp_y as f32, 1.45, time as f32 },
        float4 {
            if toggle("through") { 1.0 } else { 0.0 },
            max(number_control("reach", 0.6), 0.05) as f32,
            if toggle("tint") { 1.0 } else { 0.0 },
            0.0,
        },
    });
}
