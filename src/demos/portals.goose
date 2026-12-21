namespace portals_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;

// Two linked openings in a lab. The ball moves on the front plane.
let FLOOR = 84.0;       // top of the floor; orange portal B lies in it, facing up
let WALL = 12.0;        // right face of the left wall; blue portal A lies in it, facing right
let HW = 15.0;          // half the portal opening
let DEP = 15.0;         // how deep the oval window reaches into the wall behind a portal
let R = 4.5;            // energy sphere radius
let GRAVITY = 300.0;
let LOOP = 4.2;
let RIGHT = 148.0;

// Rotation that carries the way into A (-x) onto the way out of B (-y).
let TURN = atan2(-1.0, 0.0) - atan2(0.0, -1.0);
let C = cos(TURN);
let S = sin(TURN);

let PORTALS_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_portals;   // ay, bx, time, ball_alpha
        vec4 u_ball;      // ball_x, ball_y, ball_vx, ball_vy
        vec4 u_opts;      // window_on, straddle_on, 0, 0
    };

    const float FLOOR_Y = 84.0;
    const float WALL_X = 12.0;
    const float RIGHT_X = 152.5;
    const float CEIL_Y = 6.0;
    const float HW_P = 15.0;
    const float DEP_P = 15.0;
    const float BALL_R = 4.5;

    const vec3 BLUE_CORE = vec3(0.55, 0.92, 1.00);
    const vec3 BLUE_GLOW = vec3(0.10, 0.60, 1.00);
    const vec3 ORANGE_CORE = vec3(1.00, 0.90, 0.56);
    const vec3 ORANGE_GLOW = vec3(1.00, 0.48, 0.08);

    // Coordinate transform from inside Portal A (left wall) to in front of Portal B (floor).
    // C = 0, S = 1 for the 90-degree turn from (-1, 0) into (0, -1).
    vec2 a_to_b(vec2 p, float ay, float bx) {
        vec2 d = p - vec2(WALL_X, ay);
        return vec2(bx - d.y, FLOOR_Y + d.x);
    }

    vec2 b_to_a(vec2 p, float ay, float bx) {
        vec2 d = p - vec2(bx, FLOOR_Y);
        return vec2(WALL_X + d.y, ay - d.x);
    }

    bool in_window_a(vec2 p, float ay) {
        float e = (WALL_X - p.x) / DEP_P;
        float l = (p.y - ay) / HW_P;
        return e > 0.0 && (e * e + l * l) <= 1.0;
    }

    bool in_window_b(vec2 p, float bx) {
        float e = (p.y - FLOOR_Y) / DEP_P;
        float l = (p.x - bx) / HW_P;
        return e > 0.0 && (e * e + l * l) <= 1.0;
    }

    bool behind_a(vec2 p, float ay) { return p.x < WALL_X && abs(p.y - ay) < HW_P; }
    bool behind_b(vec2 p, float bx) { return p.y > FLOOR_Y && abs(p.x - bx) < HW_P; }
    bool front_a(vec2 p, float ay) { return p.x > WALL_X && p.x < WALL_X + 9.0 && abs(p.y - ay) < HW_P; }
    bool front_b(vec2 p, float bx) { return p.y < FLOOR_Y && p.y > FLOOR_Y - 9.0 && abs(p.x - bx) < HW_P; }

    float sd_round_box(vec2 p, vec2 b, float r) {
        vec2 q = abs(p) - b + r;
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    }

    // Intersect a perspective ray with the four sides and back of the lab.
    // Portal views call this same function with the rotated coordinate.
    vec3 shade_chamber(vec2 p, float ay, float bx, float t) {
        vec2 centre = vec2(0.5*(WALL_X+RIGHT_X),0.5*(CEIL_Y+FLOOR_Y));
        vec2 size = vec2(RIGHT_X, FLOOR_Y) - centre;
        vec2 ray = p-centre;
        vec2 ratio = abs(ray)/size;
        float m = max(ratio.x, ratio.y);
        float depth = min(1.46, 1.0/max(m,0.001));
        vec2 q = ray*depth;
        vec3 col = vec3(0.045,0.071,0.135);
        if (m > 1.0) {
            vec2 seam = abs(fract((p+4.)/13.)-0.5);
            col += vec3(0.076,0.09,0.12)*(1.-smoothstep(0.45,0.5,max(seam.x,seam.y)));
            if (m < 1.04) col += vec3(0.32,0.36,0.47);
        } else if (depth < 1.46) {
            bool side = ratio.x > ratio.y;
            float across = side ? q.y : q.x;
            float z = (depth-1.)*100.;
            vec2 tile = abs(fract(vec2(across/17., z/15.5))-0.5);
            float edge = max(tile.x,tile.y);
            float tone = 0.6-0.004*z-0.25*smoothstep(0.44,0.5,edge);
            if (side) tone *= 0.78;
            col = vec3(0.62,0.72,0.86)*tone;
            if (edge > 0.41 && edge < 0.44) col += 0.1;
            if (z < 4.) {
                col = vec3(0.10,0.13,0.20);
                if (abs(fract(across*0.16-z*0.16)-0.5) < 0.25) col = vec3(0.93,0.54,0.07);
            }
            if (tile.x < 0.29 && abs(z-23.) < 1.15) {
                col = vec3(0.42,0.93,1.0);
                if (!side && q.y < 0.) col = vec3(1.,0.88,0.70);
            }
            col += vec3(0.12,0.28,0.34)*exp(-abs(z-23.)*0.36);
        } else {
            // Pressure window onto the rotating reactor and its service gantry.
            float hatch = sd_round_box(q,vec2(65.,32.),9.);
            if (hatch > 0.) {
                col = vec3(0.16,0.24,0.33);
                if (hatch < 1.8) col += vec3(0.25,0.60,0.75);
            } else {
                float u = mod(q.x+9.,18.)-9.;
                float light = 0.65+0.25*sin(floor(q.x/18.)+t*2.);
                col += vec3(0.02,0.21,0.36)*light*exp(-abs(u)*0.3);
                if (abs(u)<0.6) col += vec3(0.12,0.58,0.75)*light;
                if (abs(q.y)>22.) col *= 0.35;
                if (abs(abs(q.y)-20.) < 1.2) col = vec3(0.24,0.33,0.42);
                if (abs(u)>7.8) col = vec3(0.065,0.095,0.15);
                float r = length(q);
                float a = atan(q.y,q.x);
                if (r<27.) col = vec3(0.075,0.11,0.19);
                if (r<25. && r>18.) col += vec3(0.2,0.27,0.35)*(0.7+0.3*sin(24.*a));
                if (abs(r-22.) < 0.85 && sin(a*8.+t*2.)>0.) col = vec3(1.,0.51,0.09);
                if (r<16.) col += vec3(0.06,0.53,0.67)*(0.7+0.3*cos(a*7.+t*3.+r*0.3))*exp(-r*0.04);
                if (r<7.) col = vec3(0.075,0.11,0.19);
                if (r<3.) col = vec3(0.27,0.89,1.);
                if (abs(abs(q.x)-37.) < 1.65) col = vec3(0.17,0.22,0.31);
            }
        }
        // Opposite rails are distinct so the rotation is evident in the windows.
        float a = length((p-vec2(WALL_X,ay))*vec2(0.8,0.6));
        float b = length((p-vec2(bx,FLOOR_Y))*vec2(0.6,0.8));
        col += 0.54*(BLUE_GLOW*exp(-a*0.08)+ORANGE_GLOW*exp(-b*0.08));
        if (abs(p.x-bx)<8. && p.y<CEIL_Y+5.) {
            col = vec3(0.08,0.14,0.21);
            if (abs(p.x-bx)<6. && p.y>CEIL_Y+3.6) col = ORANGE_GLOW;
        }
        return col;
    }

    // Glossy 3D shaded High-Energy Core Sphere.
    vec4 shade_ball(vec2 p, vec2 bpos, vec2 bvel, float alpha, float t) {
        if (alpha <= 0.005) return vec4(0.0);
        vec2 d = p - bpos;
        float r = length(d);
        float mask = (1.0 - smoothstep(BALL_R - 0.22, BALL_R + 0.22, r)) * alpha;
        if (mask <= 0.001) return vec4(0.0);

        vec2 n2 = d / max(BALL_R, 0.001);
        float nz = sqrt(max(0.0, 1.0 - dot(n2, n2)));
        vec3 n = vec3(n2.x, -n2.y, nz);
        vec3 ldir = normalize(vec3(-0.45, 0.62, 0.65));
        vec3 half_v = normalize(ldir + vec3(0.0, 0.0, 1.0));
        float ndl = max(0.0, dot(n, ldir));
        float spec = pow(max(0.0, dot(n, half_v)), 28.0);
        float fres = pow(max(1.0 - nz, 0.0), 2.5);

        // Subtle rotating white-steel outer band + warm glowing golden energy core.
        float spin = atan(n2.y, n2.x) + t * 2.4;
        float ring = (1.0 - smoothstep(0.14, 0.38, abs(sin(spin * 2.0)))) * smoothstep(0.35, 0.72, r / BALL_R);
        vec3 core = mix(vec3(0.96, 0.58, 0.08), vec3(1.0, 0.90, 0.42), ndl * 0.75 + 0.25);
        core = mix(core, vec3(0.95, 0.97, 1.0) * (0.5 + 0.55 * ndl), ring * 0.95);
        core += vec3(1.0, 0.98, 0.90) * spec * 0.85;
        core = mix(core, vec3(0.12, 0.14, 0.24), fres * 0.48);

        // Crisp dark casing outline right at the sphere rim.
        float rim = smoothstep(BALL_R - 0.65, BALL_R - 0.15, r);
        core = mix(core, vec3(0.10, 0.12, 0.22), rim * 0.78);
        return vec4(core, mask);
    }

    vec3 over_ball(vec3 bg, vec4 b) {
        return mix(bg, b.rgb, b.a);
    }

    // Crackling glowing plasma rim ring around an oval portal.
    vec3 portal_rim(vec2 p, vec2 c, vec2 nrm, vec3 core_c, vec3 glow_c, float t, float seed) {
        vec2 tang = vec2(-nrm.y, nrm.x);
        vec2 dp = p - c;
        float lat = dot(dp, tang);
        float dep = dot(dp, nrm);

        // Front lip ellipse (sticks 3.0 units into the room) & back aperture arc (15.0 units deep).
        float rad_d = (dep >= 0.0) ? 3.2 : DEP_P;
        vec2 q = vec2(lat / HW_P, dep / rad_d);
        float ell_r = length(q);
        float ang = atan(q.y, q.x);

        // Animated crackling energy distortion along the portal perimeter.
        float crackle = 0.017 * sin(ang * 10.0 + t * 8.5 + seed)
                      + 0.008 * sin(ang * 19.0 - t * 13.0 + seed * 2.3)
                      + 0.006 * cos(ang * 31.0 + t * 17.0);
        float dist = abs(ell_r - (1.0 + crackle));

        // Convert normalized ellipse distance approximately into stage-unit thickness.
        float scale_f = (dep >= 0.0) ? mix(3.2, HW_P, abs(q.x)) : HW_P;
        float d_px = dist * scale_f;

        float inner = exp(-d_px * d_px / 0.52);
        float mid = exp(-d_px * d_px / 3.4);
        float halo = exp(-d_px * 0.42) * 0.34;
        float pulse = 0.88 + 0.12 * sin(ang * 6.0 - t * 6.0 + seed);

        return core_c * inner * 1.1 + glow_c * (mid * 0.76 + halo) * pulse;
    }

    void main() {
        float ay = u_portals.x;
        float bx = u_portals.y;
        float t = u_portals.z;
        float alpha = u_portals.w;
        vec2 bpos = u_ball.xy;
        vec2 bvel = u_ball.zw;
        bool win_on = u_opts.x > 0.5;
        bool straddle_on = u_opts.y > 0.5;

        vec2 q = uv * vec2(160.0, 100.0);

        // 1. Recursive look-through-portal rendering (up to 4 bounces!).
        vec2 cur = q;
        vec3 tint = vec3(1.0);
        float tint_amt = 0.0;
        bool closed_void = false;
        int portal_kind = 0;   // 1 = blue A, 2 = orange B

        for (int depth = 0; depth < 4; depth++) {
            if (in_window_a(cur, ay)) {
                portal_kind = 1;
                if (!win_on) {
                    closed_void = true;
                    break;
                }
                cur = a_to_b(cur, ay, bx);
                tint = mix(tint, BLUE_GLOW, 0.20);
                tint_amt = min(0.55, tint_amt + 0.14);
            } else if (in_window_b(cur, bx)) {
                portal_kind = 2;
                if (!win_on) {
                    closed_void = true;
                    break;
                }
                cur = b_to_a(cur, ay, bx);
                tint = mix(tint, ORANGE_GLOW, 0.20);
                tint_amt = min(0.55, tint_amt + 0.14);
            } else {
                break;
            }
        }

        vec3 col;
        if (closed_void) {
            // Opaque swirling energy vortex when "See-through" is toggled off.
            vec2 c = (portal_kind == 1) ? vec2(WALL_X, ay) : vec2(bx, FLOOR_Y);
            vec2 dp = (q - c) / HW_P;
            float r = length(dp);
            float ang = atan(dp.y, dp.x);
            float swirl = 0.5 + 0.5 * sin(ang * 5.0 - r * 11.0 + t * 5.0);
            vec3 vc = (portal_kind == 1) ? BLUE_GLOW : ORANGE_GLOW;
            col = mix(vec3(0.04, 0.06, 0.12), vc * 0.55, swirl * (0.25 + 0.65 * r));
        } else {
            col = shade_chamber(cur, ay, bx, t);
            float contact = exp(-0.15*abs(FLOOR_Y-bpos.y-BALL_R));
            col *= 1.0-0.65*contact*exp(-length((cur-vec2(bpos.x,FLOOR_Y))*vec2(0.24,1.2)));
            col += vec3(0.34,0.15,0.01)*alpha*exp(-length(cur-bpos)*0.16);
            // If we looked through a portal, include the ball seen in the destination room too!
            if (portal_kind != 0) {
                col = over_ball(col, shade_ball(cur, bpos, bvel, alpha, t));
                col = mix(col, tint, tint_amt);
                // Slight vignette inside the recessed portal opening for crisp 3D depth.
                float edge_v = (portal_kind == 1)
                    ? length(vec2((WALL_X - q.x) / DEP_P, (q.y - ay) / HW_P))
                    : length(vec2((q.y - FLOOR_Y) / DEP_P, (q.x - bx) / HW_P));
                col *= 1.0 - 0.22 * smoothstep(0.55, 1.0, edge_v);
            }
        }

        // 2. The sphere in the main room, clipped cleanly behind portal planes.
        if (!behind_a(q, ay) && !behind_b(q, bx)) {
            col = over_ball(col, shade_ball(q, bpos, bvel, alpha, t));
        }

        // 3. Straddling copy: the protruding half of the sphere emerging from the linked portal!
        if (straddle_on) {
            if (front_a(q, ay)) {
                vec2 sq = a_to_b(q, ay, bx);
                if (behind_b(sq, bx)) {
                    col = over_ball(col, shade_ball(sq, bpos, bvel, alpha, t));
                }
            }
            if (front_b(q, bx)) {
                vec2 sq = b_to_a(q, ay, bx);
                if (behind_a(sq, ay)) {
                    col = over_ball(col, shade_ball(sq, bpos, bvel, alpha, t));
                }
            }
        }

        // 4. Crackling glowing electric-blue & blazing-orange oval portal energy rims.
        col += portal_rim(q, vec2(WALL_X, ay), vec2(1.0, 0.0), BLUE_CORE, BLUE_GLOW, t, 1.0);
        col += portal_rim(q, vec2(bx, FLOOR_Y), vec2(0.0, -1.0), ORANGE_CORE, ORANGE_GLOW, t, 4.7);

        // Gentle filmic highlight compression so glowing plasma rims stay vivid & crisp.
        col = col / (1.0 + 0.22 * max(col - 0.85, vec3(0.0)));
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_portals: float4,
    u_ball: float4,
    u_opts: float4,
}

var effect = gfx::Pipeline { 0 };
var built = false;

struct Ball { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0 }
struct World { ball: Ball = Ball {}, ay: f64 = 60, bx: f64 = 118 }
var w = World {};

fn spawn() { w.ball = Ball { w.bx, 3.0, 0.0, 0.0 }; }

fn a_to_b(x: f64, y: f64) -> f64, f64 {
    let dx = x - WALL;
    let dy = y - w.ay;
    return w.bx + dx * C - dy * S, FLOOR + dx * S + dy * C;
}

fn b_to_a(x: f64, y: f64) -> f64, f64 {
    let dx = x - w.bx;
    let dy = y - FLOOR;
    return WALL + dx * C + dy * S, w.ay - dx * S + dy * C;
}

fn step(keep: bool) {
    var b .= w.ball;
    b.vy += GRAVITY * STEP;
    b.x += b.vx * STEP;
    b.y += b.vy * STEP;

    // Into B (floor): teleport seamlessly out of A (left wall) with rotated momentum.
    if b.y > FLOOR && b.y < FLOOR + 8 && abs(b.x - w.bx) < HW && b.vy > 0 {
        let x, y = b_to_a(b.x, b.y);
        let vx = b.vx * C + b.vy * S;
        let vy = -b.vx * S + b.vy * C;
        let sp = hypot(vx, vy);
        let k = if keep { 1.0 } else { min(1.0, 55.0 / sp) };
        b.x = x;
        b.y = y;
        b.vx = vx * k;
        b.vy = vy * k;
    } else if b.x < WALL && b.x > WALL - 8 && abs(b.y - w.ay) < HW && b.vx < 0 {
        let x, y = a_to_b(b.x, b.y);
        let vx = b.vx * C - b.vy * S;
        let vy = b.vx * S + b.vy * C;
        let sp = hypot(vx, vy);
        let k = if keep { 1.0 } else { min(1.0, 55.0 / sp) };
        b.x = x;
        b.y = y;
        b.vx = vx * k;
        b.vy = vy * k;
    }

    // Chamber walls & floor (portals punch clean openings through them).
    if b.y > FLOOR - R && abs(b.x - w.bx) >= HW {
        b.y = FLOOR - R;
        if b.vy > 0 { b.vy = -b.vy * 0.55; }
        b.vx *= 0.8;
        if abs(b.vy) < 12 { b.vy = 0; }
    }
    if b.x < WALL + R && abs(b.y - w.ay) >= HW && b.x > WALL - 2 {
        b.x = WALL + R;
        if b.vx < 0 { b.vx = -b.vx * 0.6; }
    }
    if b.x > RIGHT {
        b.x = RIGHT;
        b.vx = -abs(b.vx) * 0.6;
    }
    if b.y < 6 + R && b.y > 3 && b.vy < 0 && abs(b.x - w.bx) >= 6 {
        b.y = 6 + R;
        b.vy = abs(b.vy) * 0.5;
    }
}

export "portals" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(PORTALS_FS);
        built = true;
    }

    let window_on = toggle("window");
    let straddle_on = toggle("straddle");
    let keep = toggle("keep");

    let steps, reset = advance(time, dt, LOOP);
    if reset { w.ball = Ball {}; spawn(); }

    let ty = if hover { clamp(py, 32.0, 66.0) } else { 60.0 };
    let tx = if hover { clamp(px, 50.0, 138.0) } else { 118.0 };
    for i in steps {
        tick(Input {});
        w.ay = approach(w.ay, ty, 120.0 * STEP);
        w.bx = approach(w.bx, tx, 120.0 * STEP);
        step(keep);
    }

    let t = sim_time();
    let alpha = min(1.0, t / 0.15) * clamp((LOOP - t) / 0.3, 0.0, 1.0);
    let b = w.ball;

    let pack = Numbers {
        float4 { w.ay as f32, w.bx as f32, time as f32, alpha as f32 },
        float4 { b.x as f32, b.y as f32, b.vx as f32, b.vy as f32 },
        float4 { if window_on { 1.0 } else { 0.0 }, if straddle_on { 1.0 } else { 0.0 }, 0.0, 0.0 },
    };

    fill_screen(effect, pack);

    // Crisp velocity vector arrow so incoming vs outgoing momentum is easy to compare.
    if alpha > 0.5 {
        let vx = b.vx * 0.08;
        let vy = b.vy * 0.08;
        let spd = hypot(vx, vy);
        if spd > 1.5 {
            let ex = b.x + vx;
            let ey = b.y + vy;
            line_w(b.x, b.y, ex, ey, "#101828", 1.5);
            line_w(b.x, b.y, ex, ey, WHITE, 0.8);
            let ux = vx / spd;
            let uy = vy / spd;
            let ax = ex - ux * 2.2;
            let ay2 = ey - uy * 2.2;
            line_w(ex, ey, ax - uy * 1.3, ay2 + ux * 1.3, WHITE, 0.8);
            line_w(ex, ey, ax + uy * 1.3, ay2 - ux * 1.3, WHITE, 0.8);
        }
    }
}
