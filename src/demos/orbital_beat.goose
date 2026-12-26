namespace orbital_beat_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

// An orrery that keeps time. The floor is the picture, so an angle on the stage is the real angle.
let ORRERY = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_beat;   // time, angle of the fire planet, angle where the beat lands, how far through the beat
        vec4 u_hit;    // glow left over from the last beat
    };
    const vec3 EYE = vec3(0.0, 13.0, -5.2);
    const vec3 MID = vec3(0.0, 0.0, 0.25);
    """, sculpt::TOOLS, """
    vec3 fire_at() { return MID + vec3(3.2 * cos(u_beat.y), 0.75, -3.2 * sin(u_beat.y)); }

    // A toothed wheel lying flat.
    float gear(vec3 p, float r, float teeth, float spin) {
        float a = atan(p.z, p.x) + spin, w = 6.2831853 / teeth;
        a = mod(a + 0.5 * w, w) - 0.5 * w;
        float d = length(p.xz);
        vec3 l = vec3(d * cos(a), p.y, d * sin(a));
        float body = min(can(p, r, 0.05, 0.02), box(l - vec3(r + 0.05, 0.0, 0.0), vec3(0.10, 0.05, r * w * 0.22), 0.02));
        // Spokes: cut five windows out of the wheel.
        float b = atan(p.z, p.x) + spin;
        b = mod(b + 0.6283185, 1.2566371) - 0.6283185;
        l = vec3(d * cos(b), 0.0, d * sin(b));
        return max(body, -(length(l.xz - vec2(r * 0.58, 0.0)) - r * 0.25));
    }
    // 1 brass, 2 enamel dial, 3 fire planet, 4 ice planet, 5 small moon, 6 jewel.
    vec2 scene(vec3 p) {
        vec3 q = p - MID;
        float r = length(q.xz);
        vec2 hit = vec2(can(q - vec3(0.0, -0.25, 0.0), 4.25, 0.20, 0.03), 2.0);
        near(hit, max(abs(r - 4.28) - 0.16, abs(q.y + 0.18) - 0.26) - 0.02, 1.0);
        near(hit, hoop(q - vec3(0.0, 0.10, 0.0), 4.28, 0.05), 1.0);
        // Beads all round the rim.
        float a = atan(q.z, q.x), w = 6.2831853 / 72.0, id = floor(a / w + 0.5);
        float al = a - id * w;
        near(hit, length(vec3(r * cos(al) - 4.05, q.y + 0.03, r * sin(al))) - (mod(id, 6.0) == 0.0 ? 0.085 : 0.042), mod(id, 6.0) == 0.0 ? 6.0 : 1.0);
        near(hit, hoop(q - vec3(0.0, -0.02, 0.0), 2.35, 0.035), 1.0);
        near(hit, hoop(q - vec3(0.0, -0.02, 0.0), 1.55, 0.05), 1.0);
        // Clockwork round the middle.
        near(hit, gear(q - vec3(0.0, 0.10, 0.0), 1.05, 24.0, u_beat.y), 1.0);
        for (int i = 0; i < 3; i++) {
            float b = float(i) * 2.0943951 + 0.6;
            near(hit, gear(q - vec3(1.52 * cos(b), 0.05, 1.52 * sin(b)), 0.36, 9.0, -u_beat.y * 2.67 + b * 2.67), 1.0);
        }
        near(hit, limb(q, vec3(0.0), vec3(0.0, 0.7, 0.0), 0.16, 0.10), 1.0);
        // The arm that carries the fire planet.
        vec3 f = fire_at() - MID;
        near(hit, limb(q, vec3(0.0, 0.42, 0.0), vec3(f.x * 0.9, 0.40, f.z * 0.9), 0.06, 0.035), 1.0);
        near(hit, limb(q, vec3(f.x * 0.9, 0.40, f.z * 0.9), f, 0.05, 0.03), 1.0);
        near(hit, length(q - vec3(f.x * 0.55, 0.40, f.z * 0.55)) - 0.10, 6.0);
        near(hit, limb(q, vec3(0.0, 0.42, 0.0), vec3(-f.x * 0.25, 0.42, -f.z * 0.25), 0.05, 0.07), 1.0);
        near(hit, length(q - vec3(-f.x * 0.27, 0.42, -f.z * 0.27)) - 0.17, 1.0);
        near(hit, length(q - f) - 0.52, 3.0);
        near(hit, length(q - vec3(0.0, 1.0, 0.0)) - 0.72, 4.0);
        float m = u_beat.x * 0.7;
        near(hit, length(q - vec3(1.12 * cos(m), 1.0, 1.12 * sin(m))) - 0.12, 5.0);
        return hit;
    }
    """, sculpt::RAYS, """
    vec3 space(vec2 q) {
        float cloud = fbm(q * 0.42 + 0.5 * fbm(q * 0.8 + u_beat.x * 0.02)), dust = fbm(q * 0.9 + 17.0);
        vec3 col = mix(vec3(0.010, 0.012, 0.040), vec3(0.16, 0.04, 0.22), smoothstep(0.35, 0.75, cloud));
        col += vec3(0.02, 0.20, 0.28) * smoothstep(0.45, 0.8, fbm(q * 0.36 + 31.0)) + vec3(0.42, 0.10, 0.10) * pow(smoothstep(0.45, 0.85, cloud), 2.0);
        col *= 1.0 - 0.6 * smoothstep(0.45, 0.7, dust);
        for (int i = 0; i < 2; i++) {
            vec2 g = q * (4.0 + 4.0 * float(i)), id = floor(g);
            float h = hash21(id + 3.0 * float(i));
            vec2 at = vec2(hash21(id + 11.0), hash21(id + 23.0)) * 0.7 + 0.15;
            col += vec3(0.8, 0.9, 1.0) * step(0.72, h) * smoothstep(0.11, 0.0, length(fract(g) - at)) * (0.5 + 0.5 * sin(u_beat.x * 2.0 + h * 60.0)) * (h - 0.6) * 4.0;
        }
        return col;
    }
    void main() {
        vec2 stage = uv * vec2(160.0, 100.0);
        vec3 ground = vec3((stage.x - 80.0) * 0.1, 0.0, (50.0 - stage.y) * 0.1);
        vec3 o = EYE, d = normalize(ground - EYE), fire = fire_at();
        vec2 hit = march(o, d, 9.0, 21.0, 90);
        vec3 p = o + d * hit.x, col;
        float beat = u_hit.x;
        if (hit.y < 0.5) col = space(ground.xz);
        else {
            vec3 n = facing(p, 0.003), paint = vec3(0.5), glow = vec3(0.0), q = p - MID;
            float metal = 0.0, rough = 0.3;
            if (hit.y < 1.5) { paint = vec3(0.92, 0.57, 0.22); metal = 1.0; rough = 0.26; }
            else if (hit.y < 2.5) {
                // Midnight enamel with gold lines: one tick every five degrees, and the arc of this beat.
                float r = length(q.xz), a = atan(-q.z, q.x);
                paint = mix(vec3(0.002, 0.005, 0.022), vec3(0.006, 0.020, 0.060), fbm(q.xz * 1.8));
                float k = (a + 3.1415927) / 0.0872665, tick = abs(fract(k + 0.5) - 0.5) * 0.0872665 * r;
                bool large = mod(floor(k + 0.5), 3.0) < 0.5;
                float gold = smoothstep(0.022, 0.010, tick) * step(large ? 3.52 : 3.68, r) * step(r, 3.86);
                gold = max(gold, max(smoothstep(0.022, 0.012, abs(r - 3.90)), smoothstep(0.018, 0.008, abs(r - 2.62))));
                // A star with twelve points.
                float s = abs(fract(a / 6.2831853 * 12.0) - 0.5) * 2.0;
                gold = max(gold, smoothstep(0.03, 0.0, abs(r - mix(1.75, 2.28, s))) * 0.8);
                paint = mix(paint, vec3(0.95, 0.62, 0.25), gold);
                metal = gold;
                float swept = mod(u_beat.y - 3.1415927, 6.2831853), span = u_beat.z - 3.1415927, here = mod(a - 3.1415927 + 12.566371, 6.2831853);
                if (here < span) {
                    float lane = smoothstep(0.42, 0.36, abs(r - 3.12)), line = smoothstep(0.045, 0.02, abs(r - 3.2));
                    bool done = here < swept;
                    glow += (done ? vec3(1.5, 0.30, 0.03) : vec3(0.12, 0.22, 0.42)) * (lane * 0.16 + line * (done ? 1.6 : 1.0));
                }
            }
            else if (hit.y < 3.5) {
                vec3 c = normalize(p - fire);
                float lava = fbm(vec2(atan(c.z, c.x) * 2.0 + u_beat.x * 0.4, c.y * 3.0) + 2.0 * fbm(c.xz * 3.0 + u_beat.x * 0.3));
                paint = vec3(0.10, 0.02, 0.01);
                glow = mix(vec3(0.45, 0.02, 0.0), vec3(3.6, 0.80, 0.06), smoothstep(0.35, 0.65, lava));
            }
            else if (hit.y < 4.5) {
                vec3 c = normalize(q - vec3(0.0, 1.0, 0.0));
                c.xz = turn(u_beat.x * 0.15) * c.xz;
                vec2 at = vec2(atan(c.z, c.x) * 1.6, c.y * 2.2);
                float ice = fbm(at * 2.0 + 1.5 * fbm(at * 1.7));
                float crack = pow(1.0 - abs(2.0 * fbm(at * 3.0 + 5.0) - 1.0), 14.0);
                paint = mix(vec3(0.05, 0.28, 0.62), vec3(0.75, 0.92, 1.0), smoothstep(0.35, 0.62, ice));
                glow = vec3(0.10, 0.65, 1.2) * (0.25 * crack + beat * 0.9 * pow(1.0 - max(dot(n, -d), 0.0), 2.0)) + vec3(0.05, 0.25, 0.5) * pow(1.0 - max(dot(n, -d), 0.0), 3.0);
                rough = 0.35;
            }
            else if (hit.y < 5.5) paint = vec3(0.62, 0.55, 0.60);
            else { paint = vec3(0.35, 0.02, 0.10); glow = vec3(0.35, 0.01, 0.05) * (0.3 + beat); rough = 0.12; }

            float ao = corners(p, n, 0.07);
            vec3 key = normalize(vec3(-0.45, 0.75, 0.42)), way = fire - p;
            float far = length(way);
            way /= max(far, 0.001);
            float open = (dot(n, key) > 0.0 ? shadow(p + n * 0.01, key, 4.0, 10.0) : 0.0);
            vec3 lit = vec3(0.95, 0.90, 1.0) * 1.5 * max(dot(n, key), 0.0) * open + vec3(0.13, 0.14, 0.26) * ao;
            vec3 warm = vec3(1.0, 0.36, 0.06) * 4.2 * (hit.y == 3.0 ? 0.0 : 1.0) * (0.2 + 0.8 * max(dot(n, way), 0.0)) * ao / (0.35 + far * far);
            vec3 cool = vec3(0.10, 0.50, 1.0) * (hit.y == 4.0 ? 0.0 : 0.8 + 2.2 * beat) * ao / (0.6 + dot(q - vec3(0.0, 1.0, 0.0), q - vec3(0.0, 1.0, 0.0)));
            col = paint * (lit + warm + cool) * (1.0 - 0.55 * metal) + glow;
            vec3 back = reflect(d, n);
            vec3 around = mix(vec3(0.10, 0.09, 0.20), vec3(1.1, 1.0, 1.05), smoothstep(0.35, 0.95, back.y * 0.8 + 0.35 * back.z)) + vec3(2.2, 0.7, 0.1) * pow(max(dot(back, way), 0.0), 8.0) / (0.5 + far);
            col += mix(vec3(0.05), paint, metal) * around * mix(0.10, 1.0, metal) * ao;
            col += mix(vec3(0.3), paint, metal) * shine(n, -d, key, rough) * open * 1.2;
        }
        // The trail hangs in the air at the height of the planet.
        vec3 at = o + d * ((fire.y - o.y) / d.y) - MID;
        float r = length(at.xz), behind = mod(u_beat.y - atan(-at.z, at.x) + 12.566371, 6.2831853);
        float wide = 0.44 * exp(-behind * 0.9), flick = vnoise(vec2(behind * 5.0 + u_beat.x * 5.0, r * 9.0));
        float trail = exp(-pow((r - 3.2 + 0.12 * (flick - 0.5)) / max(wide, 0.02), 2.0)) * exp(-behind * 1.9) * step(0.02, behind);
        col += mix(vec3(1.6, 0.18, 0.02), vec3(3.0, 1.1, 0.14), trail) * trail * (0.6 + 0.8 * flick);
        float halo = length((at - (fire - MID)).xz);
        col += vec3(1.0, 0.28, 0.04) * 0.10 / (0.12 + halo * halo);
        // The mark the planet has to reach, with a ring that closes in on it.
        vec2 goal = 3.2 * vec2(cos(u_beat.z), -sin(u_beat.z));
        float g = length(ground.xz - MID.xz - goal), close = 0.42 + 0.75 * (1.0 - u_beat.w);
        col += vec3(0.9, 0.95, 1.0) * (0.9 * smoothstep(0.05, 0.01, abs(g - 0.42)) + 0.8 * u_beat.w * smoothstep(0.05, 0.01, abs(g - close)));
        col += vec3(1.0, 0.75, 0.4) * beat * 1.6 * smoothstep(0.12, 0.0, abs(g - 0.4 - 1.6 * (1.0 - beat)));
        color = vec4(film(vivid(col, 1.12)) + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { u_beat: float4, u_hit: float4 }
var effect = gfx::Pipeline { 0 };

// One straight beat is a half turn. A smaller sweep takes proportionally
// less time when angular speed is constant.
export "orbital-beat" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(ORRERY); }
    let sweep = number_control("sweep", 120)*PI/180;
    let bpm = number_control("bpm", 84);
    // A sweep of PI radians takes 60/bpm seconds.
    let span = 60*sweep/(PI*bpm);
    let phase = (t%span)/span;
    let a = PI + sweep*phase;
    let end = PI + sweep;
    fill_screen_smooth(effect, Numbers {
        float4 { t as f32, a as f32, end as f32, phase as f32 },
        float4 { exp(0 - phase*span*5) as f32, 0.0, 0.0, 0.0 },
    });
    round_rect(4, 5, 34, 17, 2.5, "rgba(10,8,28,0.72)");
    label_number(span*1000, 0, 25, 8, WHITE, 8, 2);
    label("ms", 27, 11.2, "#ffc56e", 4.6);
    round_rect(8, 18, 26, 1.4, 0.7, "#3a3158");
    round_rect(8, 18, max(1.4, phase*26), 1.4, 0.7, "#ff9a50");
}
