namespace route_crossing_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

// Four worlds and the lanes between them. Every number is in stage units.
let SYSTEM = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_port[4];   // x, y, radius, kind: 0 desert, 1 sea, 2 gas giant, 3 the one you place
        vec4 u_state;     // time, blocked, x and y of the crossing
    };
    """, sculpt::TOOLS, """
    const vec3 SUN = vec3(-0.62, -0.42, 0.66);

    vec3 space(vec2 p) {
        vec2 q = p * 0.021;
        float warp = fbm(q * 1.4 + 3.0), cloud = fbm(q * 1.6 + 1.7 * warp), other = fbm(q * 1.1 + vec2(9.0, 4.0) - warp);
        vec3 col = vec3(0.006, 0.008, 0.026);
        col += vec3(0.30, 0.05, 0.22) * pow(smoothstep(0.38, 0.80, cloud), 1.5);
        col += vec3(0.02, 0.17, 0.27) * pow(smoothstep(0.40, 0.78, other), 1.4);
        col += vec3(0.85, 0.30, 0.10) * pow(smoothstep(0.52, 0.86, cloud * 0.6 + other * 0.5), 2.0);
        col *= 1.0 - 0.65 * smoothstep(0.42, 0.66, fbm(q * 4.0 + 20.0 + 2.0 * warp));
        for (int i = 0; i < 3; i++) {
            float size = 5.0 + 6.0 * float(i);
            vec2 g = p / size, id = floor(g);
            float h = hash21(id + 7.0 * float(i));
            float r = length((fract(g) - 0.2 - 0.6 * vec2(hash21(id + 1.0), hash21(id + 2.0))) * size);
            vec3 tint = mix(vec3(1.0, 0.65, 0.4), vec3(0.6, 0.8, 1.0), hash21(id + 5.0));
            col += tint * step(0.55, h) * 0.05 * (0.6 + 0.4 * sin(u_state.x * 1.5 + h * 90.0)) * float(i + 1) / (0.03 + r * r * 3.0) * smoothstep(size * 0.2, 0.0, r);
        }
        return col;
    }
    // Rocks in a belt across the sky: a grid of cells with one lump in each.
    void belt(inout vec3 col, vec2 p, float size, float speed, float seed) {
        vec2 q = turn(0.47) * (p - vec2(80.0, 54.0));
        float along = q.x + u_state.x * speed, wide = abs(q.y + 6.0 * sin(q.x * 0.03));
        vec2 g = vec2(along, q.y) / size, id = floor(g);
        float h = hash21(id + seed), keep = smoothstep(17.0, 3.0, wide);
        if (h > 0.62 * keep) return;
        vec2 c = (fract(g) - 0.5 - 0.22 * (vec2(hash21(id + 3.0), hash21(id + 4.0)) - 0.5)) / (0.13 + 0.22 * hash21(id + 8.0));
        float spin = u_state.x * (hash21(id + 6.0) - 0.5) * 1.5 + h * 30.0;
        vec2 l = turn(spin) * c;
        float a = atan(l.y, l.x), r = length(c) * (1.0 + 0.22 * sin(a * 3.0 + h * 40.0) + 0.12 * sin(a * 5.0 + h * 70.0));
        if (r > 1.0) return;
        vec3 n = normalize(vec3(c, sqrt(1.0 - r * r) + 0.05));
        n = normalize(n + 0.55 * (vec3(vnoise(l * 2.7 + h * 50.0), vnoise(l * 2.7 + h * 50.0 + 9.0), 0.5) - 0.5));
        float lit = max(dot(n, SUN), 0.0);
        col = mix(vec3(0.30, 0.21, 0.19), vec3(0.42, 0.36, 0.38), h * 1.6) * (lit * 1.9 + 0.05) + vec3(0.10, 0.03, 0.10) * pow(1.0 - n.z, 2.0);
    }
    // A beam from a to b with pulses that run along it.
    vec3 lane(vec2 p, vec2 a, vec2 b, vec3 tint, float broken) {
        vec2 ab = b - a;
        float len = length(ab), s = dot(p - a, ab) / len, off = dot(p - a, vec2(-ab.y, ab.x)) / len;
        float ends = smoothstep(-0.2, 1.5, s) * smoothstep(-0.2, 1.5, len - s), w = abs(off);
        float core = exp(-w * w * 5.0), glow = 0.22 / (1.0 + w * w * 0.9);
        float pulse = pow(0.5 + 0.5 * cos((s * 0.62 - u_state.x * 5.0) - w * 1.1), 6.0);
        float gap = mix(1.0, step(0.42, fract(s * 0.24 + u_state.x * 0.2)), broken);
        float flick = mix(1.0, 0.75 + 0.25 * sin(u_state.x * 23.0), broken);
        // Two thin rails on either side show that this is a road.
        float rails = exp(-pow((w - 1.25) * 6.0, 2.0)) * 0.35;
        return tint * ends * flick * (core * gap * 1.7 + glow * (0.5 + 0.8 * pulse) + rails * gap) + ends * gap * flick * core * core * pulse * 1.4 * (1.0 - broken);
    }
    // One world. Rings pass behind the ball and in front of it.
    void world(inout vec3 col, vec2 p, vec4 port, float blocked) {
        vec2 c = (p - port.xy) / port.z;
        float r = length(c), t = u_state.x * 0.10;
        int kind = int(port.w + 0.5);
        if (r > 2.7) return;
        vec3 air = kind == 0 ? vec3(1.0, 0.45, 0.15) : kind == 1 ? vec3(0.15, 0.75, 1.0) : kind == 2 ? vec3(0.65, 0.35, 1.0) : mix(vec3(0.25, 1.0, 0.65), vec3(1.0, 0.12, 0.10), blocked);
        // Rings, seen at a slant.
        vec2 tip = turn(kind == 0 ? 0.42 : -0.38) * c;
        vec2 flat_ring = vec2(tip.x, tip.y / 0.30);
        float rr = length(flat_ring);
        vec4 ring = vec4(0.0);
        if ((kind == 0 || kind == 2) && rr > 1.28 && rr < 2.25) {
            float bands = 0.35 + 0.65 * vnoise(vec2(rr * 24.0, 3.0));
            bands *= smoothstep(1.28, 1.36, rr) * smoothstep(2.25, 2.12, rr) * (1.0 - 0.85 * smoothstep(0.05, 0.02, abs(rr - 1.86)));
            // The planet throws its shadow over the far side of the rings.
            float dark = smoothstep(0.85, 1.05, length(c - dot(c, normalize(SUN.xy)) * normalize(SUN.xy))) ;
            float away = step(0.0, -dot(c, SUN.xy));
            vec3 tint = kind == 0 ? mix(vec3(0.95, 0.66, 0.36), vec3(0.55, 0.32, 0.20), vnoise(vec2(rr * 13.0, 8.0))) : mix(vec3(0.60, 0.50, 0.95), vec3(0.35, 0.75, 0.90), vnoise(vec2(rr * 9.0, 1.0)));
            ring = vec4(tint * mix(1.0, 0.08 + 0.92 * dark, away) * 0.95, bands * 0.9);
        }
        bool front = tip.y > 0.0;
        if (!front) col = mix(col, ring.rgb, ring.a);
        // A shell of air that glows on the sunny side.
        if (r > 1.0) {
            float day = 0.35 + 0.65 * smoothstep(-0.6, 0.8, dot(c / r, normalize(SUN.xy)));
            col += air * day * (0.75 * exp(-(r - 1.0) * 16.0) + 0.16 * exp(-(r - 1.0) * 3.6));
        } else {
            vec3 n = vec3(c, sqrt(max(1.0 - r * r, 0.0)));
            vec3 g = n;
            g.xy = turn(kind == 2 ? -0.38 : 0.42) * g.xy;
            vec2 at = vec2(atan(g.x, g.z) + t * (kind == 2 ? 2.0 : 1.0), asin(clamp(g.y, -1.0, 1.0)));
            vec3 paint;
            float gloss = 0.0, bump = 0.0, cloud = 0.0;
            if (kind == 0) {
                float dune = fbm(at * vec2(1.6, 4.5) + 1.3 * fbm(at * 2.6)), pit = fbm(at * 5.0 + 7.0);
                paint = mix(vec3(0.40, 0.12, 0.05), vec3(0.95, 0.58, 0.24), smoothstep(0.30, 0.66, dune)) * (0.75 + 0.5 * pit);
                paint = mix(paint, vec3(0.95, 0.88, 0.78), smoothstep(1.15, 1.32, abs(at.y) + 0.2 * pit));
                bump = pit;
            } else if (kind == 1) {
                float land = fbm(at * 2.1 + 0.8 * fbm(at * 4.0)), shore = smoothstep(0.50, 0.53, land);
                paint = mix(vec3(0.01, 0.10, 0.26) + vec3(0.0, 0.22, 0.24) * smoothstep(0.40, 0.51, land), mix(vec3(0.62, 0.50, 0.26), vec3(0.07, 0.26, 0.07), smoothstep(0.52, 0.58, land)), shore);
                paint = mix(paint, vec3(0.9), smoothstep(1.05, 1.2, abs(at.y) + 0.2 * land));
                gloss = 1.0 - shore;
                cloud = smoothstep(0.50, 0.66, fbm(at * vec2(2.2, 4.0) + vec2(t * 0.8, 0.0) + 1.5 * fbm(at * 2.5 + 3.0)));
            } else if (kind == 2) {
                float swirl = fbm(vec2(at.x * 1.3, at.y * 7.0)), y = at.y + 0.10 * (swirl - 0.5) + 0.035 * sin(at.x * 5.0 + swirl * 6.0);
                paint = mix(vec3(0.22, 0.10, 0.46), vec3(0.75, 0.52, 0.95), vnoise(vec2(y * 6.5, 2.0)));
                paint = mix(paint, vec3(0.98, 0.62, 0.66), smoothstep(0.55, 0.85, vnoise(vec2(y * 11.0, 9.0))) * 0.8);
                vec2 storm = vec2(mod(at.x + 3.1415927, 6.2831853) - 3.1415927 - 0.3, (at.y - 0.42) * 2.0);
                paint = mix(paint, vec3(1.0, 0.45, 0.35), smoothstep(0.42, 0.25, length(storm)) * (0.6 + 0.4 * sin(length(storm) * 40.0)));
            } else {
                float ice = fbm(at * 2.6 + 1.5 * fbm(at * 2.0)), crack = pow(1.0 - abs(2.0 * fbm(at * 3.0 + 4.0) - 1.0), 10.0);
                paint = mix(mix(vec3(0.03, 0.24, 0.22), vec3(0.45, 0.88, 0.70), ice * 1.3), mix(vec3(0.22, 0.03, 0.04), vec3(0.75, 0.28, 0.20), ice * 1.3), blocked);
                paint += air * crack * 0.7;
                gloss = 0.4;
            }
            float day = dot(n, SUN) + 0.25 * (bump - 0.5);
            float lit = smoothstep(-0.08, 0.95, day);
            paint = mix(paint, vec3(0.95), cloud * 0.9);
            vec3 out_col = paint * (lit * (kind == 2 ? 0.95 : kind == 0 ? 1.25 : 1.7) + 0.02);
            out_col += vec3(1.0, 0.9, 0.7) * gloss * (1.0 - cloud) * pow(max(dot(n, normalize(SUN + vec3(0.0, 0.0, 1.0))), 0.0), 60.0) * 0.9;
            // City lights where it is night.
            if (kind == 1) out_col += vec3(1.0, 0.6, 0.2) * step(0.72, vnoise(at * 26.0)) * (1.0 - gloss) * smoothstep(0.10, -0.15, day);
            float rim = pow(1.0 - n.z, 2.6);
            out_col += air * rim * (0.10 + 1.1 * lit);
            col = mix(col, out_col, smoothstep(1.0, 1.0 - 0.22 / port.z, r));
        }
        if (front) col = mix(col, ring.rgb, ring.a);
        // A docking ring that turns round every port.
        float a = atan(c.y, c.x), dash = step(0.35, fract((a + u_state.x * 0.25) * 12.0 / 6.2831853)), rad = kind == 0 || kind == 2 ? 2.42 : 1.55;
        col += air * dash * 0.55 * smoothstep(0.35, 0.10, abs(r - rad) * port.z);
    }
    void main() {
        vec2 p = uv * vec2(160.0, 100.0);
        float t = u_state.x, blocked = u_state.y;
        vec3 col = space(p + vec2(t * 0.25, 0.0));
        belt(col, p, 5.0, 0.7, 1.0);
        belt(col, p + 3.0, 9.0, 1.3, 40.0);
        col += lane(p, u_port[1].xy, u_port[2].xy, vec3(0.05, 0.65, 0.95), 0.0);
        col += lane(p, u_port[0].xy, u_port[3].xy, mix(vec3(0.10, 0.95, 0.42), vec3(1.0, 0.07, 0.05), blocked), blocked);
        if (blocked > 0.5) {
            float r = length(p - u_state.zw), beat = fract(t * 1.1);
            col += vec3(1.0, 0.15, 0.08) * (0.5 / (0.4 + r * r * 0.25) + 1.1 * (1.0 - beat) * smoothstep(0.5, 0.1, abs(r - 2.0 - beat * 9.0)));
        }
        for (int i = 0; i < 4; i++) world(col, p, u_port[i], blocked);
        col = pow(clamp(col * (2.51 * col + 0.03) / (col * (2.43 * col + 0.59) + 0.14), 0.0, 1.0), vec3(1.0 / 2.2));
        color = vec4(col + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { u_port: float4[4], u_state: float4 }
var effect = gfx::Pipeline { 0 };

// Signed area tells which side of a directed line a point lies on.
struct Point { x: f64, y: f64 }

fn side(a: Point, b: Point, p: Point) -> f64 {
    return (b.x - a.x)*(p.y - a.y) - (b.y - a.y)*(p.x - a.x);
}

fn crosses(a: Point, b: Point, c: Point, d: Point) -> bool {
    return side(a, b, c)*side(a, b, d) < 0 && side(c, d, a)*side(c, d, b) < 0;
}

// Ships fly from one port to the other and shrink as they land.
fn traffic(a: Point, b: Point, t: f64, which: f64) {
    let heading = atan2(b.y - a.y, b.x - a.x);
    for j in 2 {
        let u = (t*0.13 + j/2.0)%1;
        let size = 13*min(1, min(u, 1 - u)*5);
        if size < 1 { continue; }
        let x = mix_value(a.x, b.x, u);
        let y = mix_value(a.y, b.y, u);
        additive(true);
        for k in 7 {
            let r = size*(0.20 - k*0.02);
            opacity(0.5 - k*0.06);
            radial_glow(x - cos(heading)*size*(0.42 + k*0.13), y - sin(heading)*size*(0.42 + k*0.13), r*1.6, if which == 0 { "rgba(255,190,90,1)" } else { "rgba(90,220,255,1)" }, "rgba(0,0,0,0)");
        }
        opacity(1);
        additive(false);
        draw_frame("sprites/fleet.webp", which, 0, 4, 1, x - size/2, y - size/2, size, size, false, heading + PI/2);
    }
}

export "route-crossing" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(SYSTEM); }
    let a = Point {18, 66};
    let b = Point {if hover { px } else { 136.0 }, if hover { py } else { number_control("latitude", 31) }};
    let c = Point {58, 20}; let d = Point {99, 71};
    let crossing = crosses(a, b, c, d);
    let blocked = toggle("block") && crossing;
    // How far along the turquoise route the other one meets it.
    let near_side = side(a, b, c);
    let u = near_side/(near_side - side(a, b, d) + 0.0001);
    fill_screen_smooth(effect, Numbers {
        [
            float4 { a.x as f32, a.y as f32, 9.0, 0.0 },
            float4 { c.x as f32, c.y as f32, 9.5, 1.0 },
            float4 { d.x as f32, d.y as f32, 10.5, 2.0 },
            float4 { b.x as f32, b.y as f32, 8.5, 3.0 },
        ],
        float4 { t as f32, if blocked { 1.0 } else { 0.0 }, (c.x + (d.x - c.x)*u) as f32, (c.y + (d.y - c.y)*u) as f32 },
    });
    traffic(c, d, t, 1);
    if !blocked { traffic(a, b, t + 1.5, 0); }
    if crossing {
        let x = c.x + (d.x - c.x)*u;
        let y = c.y + (d.y - c.y)*u;
        if blocked {
            line_w(x - 2.2, y - 2.2, x + 2.2, y + 2.2, WHITE, 1.1);
            line_w(x + 2.2, y - 2.2, x - 2.2, y + 2.2, WHITE, 1.1);
        }
    }
    round_rect(53, 88, 54, 9, 4.5, "rgba(8,8,26,0.78)");
    ell(59, 92.5, 1.5, 1.5, if blocked { RED } else { MINT });
    label(if blocked { "ROUTES CROSS" } else { "LINK OPEN" }, 63, 90, if blocked { PINK } else { MINT }, 5);
}
