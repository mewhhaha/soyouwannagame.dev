namespace snow_depth_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let LOOP = 60.0;        // the settlement starts over every minute
let STEP = 1.0 / 30.0;  // the snow rules run 30 times a second, whatever the frame rate
let PRE = 300;          // the world runs 10 seconds before the lesson starts, so the first frame has trails
let GX = 80.0;          // the generator
let GY = 50.0;
let PEOPLE = 16;
let NODES = 11;
let SNOWH = 3.65;        // a snow depth of 1 is this many cells tall
let TILT = 1.0;         // the camera looks from the south: one cell of height lifts a point this far up the screen
let WALL = 10.0;        // house walls are this tall, and the roof ridge rises RIDGE above them
let RIDGE = 2.0;


// The picture is drawn by a fragment shader, a small program the graphics card runs for every
// pixel. The people, heat and snowfall stay on the CPU and keep editing the depth map. Each
// frame the map is uploaded as a texture. The shader reads it as a landscape: it looks along
// each pixel's line of sight until it hits the snow, then lights that spot from a low sun.
let SNOW = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 scn;        // time, generator heat, depth and shadows on, snow on the roof of building 4
        vec4 roofs4;     // snow on the roofs of buildings 0 to 3
        vec4 crowd[16];  // each person: feet x, feet y, height of the snow round them, walking phase (0 = standing)
        vec4 crowd2[16]; // each person: heading cos, heading sin, how hard they push through snow (0 to 1), coat and tool
    };
    // The depth map. The CPU keeps it and uploads it every frame. The graphics card blends the
    // four nearest cells for us, so the snow surface is smooth instead of square.
    layout(set = 2, binding = 0) uniform sampler2D depth_map;
    // Relief for the shadow pass and two paintings for the settlement.
    layout(set = 2, binding = 1) uniform sampler2D built_map;
    layout(set = 2, binding = 2) uniform sampler2D basin;
    layout(set = 2, binding = 3) uniform sampler2D works;

    // Everything works in map cells, (0, 0) top left to (160, 100) bottom right. Height is in cells too.
    const vec2 GEN = vec2(80.0, 50.0);  // the generator
    const float SNOWH = 3.65;    // a snow depth of 1 is this many cells tall
    const float TILT = 1.0;     // the camera looks from the south: one cell of height lifts a point this far up the screen
    const float TOP = 4.5;      // maximum snow height, with a small margin
    const float PS = 0.72;      // scale of the workers
    const vec2 TOSUN = vec2(-0.8, -0.6);
    const vec3 SUN = vec3(-0.716, -0.537, 0.447);
    // The five buildings: x, north edge, width and depth of the footprint on the ground.
    const vec4 HOUSE[5] = vec4[5](
        vec4(31, 25, 20, 9), vec4(109, 25, 20, 9), vec4(31, 63, 20, 9),
        vec4(109, 63, 20, 9), vec4(72, 11, 16, 9));
    const vec2 CAMP[4] = vec2[4](vec2(21, 49), vec2(139, 49), vec2(64, 80), vec2(96, 80));
    const vec3 COAT[4] = vec3[4](vec3(0.09, 0.14, 0.19), vec3(0.28, 0.17, 0.1), vec3(0.17, 0.22, 0.25), vec3(0.23, 0.16, 0.15));

    // A random number for a grid cell.
    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }

    // Smooth noise: a random number at each grid corner, blended between the corners.
    float vnoise(vec2 p) {
        vec2 i = floor(p), f = smoothstep(0.0, 1.0, fract(p));
        return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
    }

    // Light that falls off with the square of distance.
    float light_at(vec2 p, vec2 centre, float radius) {
        float t = max(0.0, 1.0 - dot(p - centre, p - centre) / (radius * radius));
        return t * t;
    }

    // ---- The height maps ----

    // The depth map between the cells. Red and green hold the depth as two bytes, coarse and fine:
    // blending each byte on its own still gives the blended depth. Blue is 1 where there is snow.
    vec4 map_at(vec2 p) {
        return textureLod(depth_map, p / vec2(160.0, 100.0), 0.0);
    }
    float depth_of(vec4 m) {
        return (m.r + m.g / 255.0) * 1.2;
    }
    // How tall the snow stands at ground point p.
    float snow_h(vec2 p) {
        return depth_of(map_at(p)) * SNOWH;
    }
    // How tall the buildings, generator and piles stand there (0 on open ground), used for shadows.
    float built_h(vec2 p) {
        return textureLod(built_map, p / vec2(160.0, 100.0), 0.0).r * 24.0;
    }
    // The height of everything at p: whichever is taller, the snow or the thing standing in it.
    float world_h(vec2 p) {
        return max(snow_h(p), built_h(p));
    }

    // The surface the light sees: the snow, plus faint wind ripples where there is snow.
    float surf_h(vec2 p) {
        float d = depth_of(map_at(p));
        float ripple = 0.5 + 0.25 * sin(p.x * 0.11 + 2.0 * sin(p.y * 0.07)) + 0.25 * sin(p.y * 0.19 + p.x * 0.05 + 1.0);
        // Fine wind ripples, a shading detail only: little ridges across the wind, 3 cells apart.
        float fine = 0.035 * sin(p.x * 1.7 + 4.0 * vnoise(p * 0.25));
        return d * SNOWH + ((ripple - 0.5) * 0.25 + fine) * min(d * 4.0, 1.0);
    }

    // Which way the surface faces: compare the height a little to each side of the point.
    vec3 normal_at(vec2 g) {
        float e = 1.1;
        float dx = surf_h(g + vec2(e, 0.0)) - surf_h(g - vec2(e, 0.0));
        float dy = surf_h(g + vec2(0.0, e)) - surf_h(g - vec2(0.0, e));
        return normalize(vec3(-dx, -dy, 2.0 * e));
    }

    // ---- The relief march ----

    // A pixel at screen spot s looks at the ground at s.y plus the height times TILT: the higher a
    // point is, the further up the screen it appears. So walk down the line of sight from the top,
    // 24 steps. At each height ask where the ground would be, and stop at the first step that is
    // below the surface. Four halvings then pin the hit down. Near banks hide what is behind them,
    // trench walls show their faces, and trenches remain visible. Returns ground x, ground y, height.
    vec3 march(vec2 s) {
        float hr_prev = TOP;
        for (int i = 1; i <= 24; i++) {
            float hr = TOP * (1.0 - float(i) / 24.0);
            if (hr - snow_h(vec2(s.x, s.y + hr * TILT)) <= 0.0) {
                float hi = hr_prev, lo = hr;
                for (int k = 0; k < 4; k++) {
                    float mid = 0.5 * (hi + lo);
                    if (mid - snow_h(vec2(s.x, s.y + mid * TILT)) > 0.0) hi = mid; else lo = mid;
                }
                float hh = 0.5 * (hi + lo);
                return vec3(s.x, s.y + hh * TILT, hh);
            }
            hr_prev = hr;
        }
        return vec3(s.x, s.y, 0.0);
    }

    // ---- Shadows ----

    // The shadow march: walk from a point toward the sun in 32 steps that grow longer. The sun's ray
    // climbs half a cell per cell, so if the snow or a building is higher than the ray at some
    // step, the sun is blocked. The edge is soft, and gets softer the further the blocker is.
    float sun_shadow(vec2 p, float h) {
        float lit = 1.0;
        float jitter = hash(gl_FragCoord.xy) - 0.5;  // a little noise per pixel turns banding into grain
        for (int i = 0; i < 32; i++) {
            float t = 0.3 + float(i) * 0.35 + float(i * i) * 0.022 + jitter * (0.35 + 0.044 * float(i));
            float above = h + 0.5 * t - world_h(p + TOSUN * t);
            lit = min(lit, clamp(0.5 + 0.5 * above / (0.5 + 0.19 * t), 0.0, 1.0));
            if (lit < 0.02) break;
        }
        return lit;
    }

    // Each person throws a thin shadow away from the sun, over the snow.
    float people_shadow(vec2 g) {
        float s = 0.0;
        for (int i = 0; i < 16; i++) {
            vec2 d = g - crowd[i].xy;
            float along = dot(d, -TOSUN);
            float across = abs(dot(d, vec2(TOSUN.y, -TOSUN.x)));
            s = max(s, smoothstep(-0.5, 0.3, along) * (1.0 - smoothstep(3.0, 8.0, along)) * (1.0 - smoothstep(0.3, 0.9, across)));
        }
        return s;
    }

    float fire() {
        return smoothstep(0.0, 20.0, scn.y);
    }

    // Lamplight from the generator and from the windows of every building.
    float lamps(vec2 p, float time) {
        float flick = 0.88 + 0.12 * sin(time * 9.0) * sin(time * 5.3 + 1.0) + 0.04 * sin(time * 23.0);
        float windows = 0.0;
        for (int i = 0; i < 5; i++) windows = max(windows, light_at(p, HOUSE[i].xy + vec2(HOUSE[i].z * 0.5, HOUSE[i].w + 3.0), 17.0));
        return light_at(p, GEN, 23.0 + 0.7 * scn.y) * flick * (0.18 + fire()) + windows * 0.51;
    }

    // ---- People ----

    float box(vec2 p, vec2 b, float r) {
        vec2 d = abs(p) - b + r;
        return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0) - r;
    }
    // Distance to a thick line from a to b.
    float seg(vec2 p, vec2 a, vec2 b, float r) {
        vec2 pa = p - a, ba = b - a;
        return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - r;
    }
    float cover_of(float sd) { return 1.0 - smoothstep(-0.12, 0.12, sd); }  // a soft edge about one pixel wide
    // Paint a shape over what is there: colour and coverage.
    vec4 paint(vec4 base, vec3 c, float cover) {
        return vec4(mix(base.rgb, c, cover), max(base.a, cover));
    }

    // One person seen from the south, as a flat cut-out standing upright: q is the sideways offset
    // and the height above their feet, in cells. Returns colour and coverage. Phase 0 is standing.
    // dir is the way they are heading, push is how hard they are working through deep snow (0 to 1):
    // pushing, they lean into it and heave themselves up and down with each stride.
    vec4 person(vec2 q, int style, float phase, vec2 dir, float push) {
        float swing = phase > 0.5 ? sin(phase) : 0.0;
        q.x -= push * 0.14 * dir.x * max(q.y - 2.0, 0.0);
        q.y -= (0.12 + 0.35 * push) * abs(swing);
        vec3 coat = COAT[style];
        float sgn = dir.x >= 0.0 ? 1.0 : -1.0;
        vec4 c = vec4(0.0);
        // A pack on the back for some, a shovel or a pick in the hand for others.
        if (style == 1 || style == 3) {
            vec2 at = vec2(-sgn * (0.75 + 0.3 * abs(dir.x)), 3.9);
            c = paint(c, vec3(0.36, 0.26, 0.15), cover_of(box(q - at, vec2(0.6, 1.0), 0.3)));
        }
        // Legs, then the coat with a belt, then arms ending in mittens.
        c = paint(c, vec3(0.1, 0.1, 0.14), max(cover_of(box(q - vec2(-0.45 + 0.3 * swing, 1.3), vec2(0.42, 1.3), 0.2)), cover_of(box(q - vec2(0.45 - 0.3 * swing, 1.3), vec2(0.42, 1.3), 0.2))));
        float body = cover_of(box(q - vec2(0.0, 3.7), vec2(1.05, 1.45), 0.55));
        c = paint(c, coat * (1.0 - 0.4 * (1.0 - smoothstep(0.1, 0.2, abs(q.y - 3.0)))), body);
        vec2 hand_l = vec2(-1.3, 2.7 + 0.5 * swing), hand_r = vec2(1.3, 2.7 - 0.5 * swing);
        c = paint(c, coat * 0.75, max(cover_of(seg(q, vec2(-1.1, 4.5), hand_l, 0.3)), cover_of(seg(q, vec2(1.1, 4.5), hand_r, 0.3))));
        c = paint(c, vec3(0.12, 0.1, 0.1), max(cover_of(length(q - hand_l) - 0.36), cover_of(length(q - hand_r) - 0.36)));
        // A scarf, a hood with a pale fur rim, and the face looking out of it.
        c = paint(c, vec3(0.34, 0.18, 0.1) * (0.8 + 0.1 * float(style)), cover_of(box(q - vec2(0.0, 4.95), vec2(0.8, 0.28), 0.22)));
        float hood = cover_of(length(q - vec2(0.0, 5.75)) - 0.92);
        c = paint(c, vec3(0.54, 0.47, 0.38), hood);
        c = paint(c, coat * 0.85, cover_of(length(q - vec2(0.0, 5.7)) - 0.74));
        c = paint(c, vec3(0.17, 0.12, 0.10), cover_of(length(q - vec2(0.0, 5.55)) - 0.5));
        c = paint(c, vec3(0.2, 0.14, 0.12), cover_of(box(q - vec2(0.0, 5.7), vec2(0.4, 0.08), 0.05)));  // the eyes, a dark line
        if (style == 0) {
            // Shovel: a wooden handle with a blade on top, held in the right hand.
            c = paint(c, vec3(0.45, 0.33, 0.2), cover_of(seg(q, hand_r + vec2(0.0, 0.0), vec2(1.9 + 0.3 * swing, 6.9), 0.12)));
            c = paint(c, vec3(0.6, 0.63, 0.7), cover_of(box(q - vec2(1.95 + 0.3 * swing, 7.2), vec2(0.5, 0.4), 0.1)));
        } else if (style == 2) {
            // Pick: a handle with a metal head across the top.
            c = paint(c, vec3(0.45, 0.33, 0.2), cover_of(seg(q, hand_r, vec2(1.8 + 0.3 * swing, 6.6), 0.12)));
            c = paint(c, vec3(0.55, 0.58, 0.66), cover_of(seg(q, vec2(1.0 + 0.3 * swing, 6.8), vec2(2.7 + 0.3 * swing, 6.5), 0.16)));
        }
        return c;
    }

    // Snow kicked up in front of someone breaking a fresh trail: puffs and flying grains thrown up
    // from the snow line. wl is the height of that line above their feet. Returns coverage, and
    // in shade how high in the cloud we are (0 low, 1 high) so the lower part can fall into shadow.
    float plume(vec2 q, vec2 dir, float push, float phase, float wl, out float shade) {
        float a = 0.0;
        shade = 0.0;
        for (int k = 0; k < 6; k++) {
            float fk = float(k);
            float rise = 0.25 + 0.55 * fract(phase * 0.16 + fk * 0.37);   // each puff climbs and is replaced
            float x = dir.x * (1.2 + 0.4 * fk) + (fk - 2.5) * 0.45 * (1.0 - abs(dir.x));
            float y = wl + 0.4 + rise * 2.6;
            float c = cover_of(length(q - vec2(x, y)) - (1.25 - 0.7 * rise - 0.07 * fk));
            if (c > a) { a = c; shade = rise; }
        }
        return a * smoothstep(0.35, 0.7, push);
    }

    // The snow is a real height field. Beneath it lies a ring of riveted plates
    // and service ducts, visible only where heat or traffic has cleared the snow.
    vec3 pavement(vec2 p, float heat) {
        vec2 d = p - GEN;
        float r = length(d);
        float angle = atan(d.y, d.x);
        float seams = abs(fract(r * 0.39) - 0.5);
        float spoke = abs(sin(12.0 * angle)) * r / 12.0;
        float rust = vnoise(p * 1.8) * 0.42 + hash(floor(p * 5.0)) * 0.25;
        vec3 iron = vec3(0.13, 0.16, 0.19) * (0.62 + rust);
        iron *= 0.55 + 0.45 * smoothstep(0.0, 0.09, min(seams, spoke));
        float rail = min(abs(r - 11.6), abs(r - 15.6));
        iron += vec3(0.28, 0.24, 0.21) * (1.0 - smoothstep(0.1, 0.4, rail));
        float slits = smoothstep(0.1, 0.85, sin(64.0 * angle)) * (1.0 - smoothstep(0.2, 0.4, abs(r - 13.7)));
        return iron + heat * vec3(1.0, 0.44, 0.09) * (slits + 0.29 * rust);
    }

    // Surfaces facing away from the sky turn cold blue. A second height
    // comparison picks out the darker channel at the bottom of a footpath.
    vec3 ground(vec3 hit, bool relief) {
        vec2 g = hit.xy;
        float h = hit.z;
        float warm = lamps(g, scn.x);
        vec4 layer = map_at(g);
        float snow = smoothstep(0.018, 0.19, depth_of(layer)) * layer.b;
        vec3 ice = vec3(0.72, 0.81, 0.91);
        if (relief) {
            vec3 n = normal_at(g);
            float light = max(dot(n, SUN), 0.0) * sun_shadow(g + n.xy * 0.3, h + 0.18);
            float rim = 0.25 * (snow_h(g + vec2(1.7, 0)) + snow_h(g - vec2(1.7, 0))
                              + snow_h(g + vec2(0, 1.7)) + snow_h(g - vec2(0, 1.7)));
            float trench = clamp((rim - h) * 0.46, 0.0, 0.8);
            ice = vec3(0.32, 0.43, 0.54) * (0.6 + 0.4 * n.z) * (1.0 - trench);
            ice += vec3(0.63, 0.65, 0.67) * sqrt(light) * (1.0 - 0.72 * trench);
            ice *= 0.88 + 0.13 * vnoise(g * 0.44) + 0.10 * vnoise(g * 2.1) + 0.05 * hash(gl_FragCoord.xy);
        }
        vec3 col = mix(pavement(g, warm), ice, snow);
        col += vec3(0.66, 0.23, 0.017) * warm * (0.5 + 0.5 * snow);
        return col * (1.0 - 0.46 * people_shadow(g));
    }

    // The four cutouts share one atlas. Each is anchored at the door, in
    // the same coordinates used for pathfinding. A worker can pass behind it.
    vec4 building(vec2 p, vec2 door, vec2 size, int kind, float roof) {
        vec2 q = (p - door) / size + vec2(0.5, 1.0);
        if (min(q.x, q.y) < 0.0 || max(q.x, q.y) > 1.0) return vec4(0.0);
        vec4 bounds = vec4(79, 0, 548, 617);
        if (kind == 1) bounds = vec4(642, 122, 1237, 581);
        if (kind == 2) bounds = vec4(20, 625, 606, 1227);
        if (kind == 3) bounds = vec4(637, 701, 1241, 1181);
        vec4 art = textureLod(works, mix(bounds.xy, bounds.zw, q) / 1254.0, 0.0);
        if (kind == 0) {
            float hot = max(0.0, art.r - art.b);
            art.rgb -= vec3(0.84, 0.36, 0.02) * hot * (1.0 - smoothstep(0.0, 12.0, scn.y));
        } else {
            float frost = smoothstep(0.48, 0.8, art.b) * (1.0 - smoothstep(0.54, 0.78, q.y));
            art.rgb *= 1.0 - (1.0 - clamp(roof, 0.0, 1.0)) * 0.75 * frost;
        }
        return art;
    }

    // Steam is advected up the flue and carried to the right by the wind.
    float smoke(vec2 p, vec2 stack, float scale) {
        vec2 q = (p - stack) / scale;
        float rise = -q.y;
        if (rise < 0.0 || rise > 32.0) return 0.0;
        q.x -= rise * (0.79 + 0.1 * sin(scn.x * 0.5));
        float width = 2.1 + rise * 0.37;
        if (abs(q.x) > width * 2.0) return 0.0;
        vec2 advect = vec2(q.x, q.y + scn.x * 7.0) * 0.19;
        float f = vnoise(advect) * 0.57 + vnoise(advect * 2.8) * 0.29 + vnoise(advect * 6.8) * 0.14;
        return smoothstep(0.05, 0.76, f - abs(q.x) / width * 0.41) *
               smoothstep(0.0, 2.5, rise) * (1.0 - smoothstep(7.0, 32.0, rise));
    }

    void main() {
        vec2 p = uv * vec2(160.0, 100.0);
        bool relief = scn.z > 0.5;
        vec3 city = texture(basin, uv).rgb;
        float edge = length((p - vec2(80, 48)) / vec2(69, 36));
        float yard = 1.0 - smoothstep(0.81, 1.015, edge);
        vec3 hit = vec3(p, 0);
        vec3 col = city;
        if (yard > 0.0) {
            if (relief) hit = march(p);
            vec3 surface = ground(hit, relief);
            // Keep the wind-scoured texture of the glacier under the lighting.
            surface *= 0.76 + 0.31 * city;
            col = mix(city, surface, yard);
        }

        // Draw the buildings in ground order. The silhouette stores the
        // nearest occupied row so the snow and crowd can occlude each other.
        float front = p.y;
        for (int i = 0; i < 10; i++) {
            vec2 door, size;
            int kind;
            float roof = 1.0;
            if (i < 5) {
                vec4 h = HOUSE[i];
                door = h.xy + vec2(0.5 * h.z, h.w);
                kind = i == 1 || i == 2 ? 2 : 1;
                size = vec2(h.z * 1.09, h.z * (kind == 2 ? 0.96 : 0.76));
                roof = i == 4 ? scn.w : roofs4[i];
            } else if (i == 5) {
                door = GEN + vec2(0.0, 8.6);
                size = vec2(24, 33);
                kind = 0;
            } else {
                door = CAMP[i - 6] + vec2(0.0, 4.0);
                size = vec2(17, 12);
                kind = 3;
            }
            vec2 contact = (p - door + vec2(0.0, 2.0)) / (size * vec2(0.40, 0.17));
            if (abs(p.x - door.x) > size.x) continue;
            col *= 1.0 - 0.78 * exp(-dot(contact, contact));
            col += vec3(0.39, 0.13, 0.015) * light_at(p, door + vec2(0, 0.5), 4.5);
            if (door.y < front) continue;
            vec4 b = building(p, door, size, kind, roof);
            if (b.a > 0.5) front = door.y;
            col = mix(col, b.rgb, b.a);
            col += vec3(0.49, 0.18, 0.025) * light_at(p, door - vec2(0, 2), 6.0);
        }

        for (int i = 0; i < 16; i++) {
            vec4 f = crowd[i];
            float dx = p.x - f.x;
            float height = f.y - p.y;
            if (abs(dx) > 2.3 || f.y <= max(front, hit.y) || height > 8.0) continue;
            float feet = relief ? 0.25 * snow_h(f.xy) : 0.0;
            float wade = relief ? max(0.56 * f.z, feet) : 0.0;
            if (height < wade) continue;
            vec4 move = crowd2[i];
            vec2 q = vec2(dx, height - feet) / PS;
            vec4 worker = person(q, int(move.w + 0.5), f.w, move.xy, move.z);
            float shade;
            float puff = plume(q, move.xy, move.z, f.w, (wade - feet) / PS, shade);
            if (worker.a > 0.5) front = f.y;
            col = mix(col, worker.rgb * vec3(0.84, 0.92, 1.0), worker.a);
            col = mix(col, mix(vec3(0.5, 0.62, 0.77), vec3(0.93, 0.97, 1.0), shade), 0.74 * puff);
            // Small moving lanterns keep the workers legible in a dark trench.
            if (i % 3 == 0) {
                float lamp = length(q - vec2(-1.3, 2.8));
                col += vec3(1.0, 0.59, 0.15) * (exp(-lamp * 1.5) + 0.7 * exp(-lamp * 4.0));
            }
        }

        // A ring of gas lamps marks the road around the furnace.
        for (int j = 0; j < 8; j++) {
            float a = (float(j) + 0.5) * 0.785398;
            vec2 base = GEN + 15.6 * vec2(cos(a), sin(a));
            vec2 d = p - base;
            if (abs(d.x) > 6.0 || abs(d.y) > 10.0 || (front > p.y && base.y < front)) continue;
            float iron = cover_of(box(d + vec2(0, 1.95), vec2(0.19, 2.15), 0.1));
            col = mix(col, vec3(0.10, 0.11, 0.14), iron);
            float lamp = length(d + vec2(0, 4.0));
            col += vec3(1.0, 0.54, 0.15) * (1.35 * exp(-lamp * lamp * 3.2) + 0.65 * exp(-lamp * 0.56));
        }

        float steam = fire() * smoke(p, vec2(80, 29), 1.34)
                    + smoke(p, vec2(122, 15), 0.83) + smoke(p, vec2(44, 53), 0.83);
        col = mix(col, vec3(0.12, 0.17, 0.22), clamp(steam * 0.92, 0.0, 0.88));
        float flick = 0.91 + 0.09 * sin(scn.x * 6.7) * sin(scn.x * 3.4);
        col += vec3(0.66, 0.24, 0.023) * flick * (1.3 * fire()) * (light_at(p, vec2(80, 29.5), 10.0)
             + light_at(p, vec2(80, 41), 14.0) * 0.68);
        // Spindrift sweeps over the outer ring in the same wind as the falling flakes.
        vec2 drift = p * vec2(0.047, 0.12) - scn.x * vec2(0.24, 0.07);
        float gust = vnoise(drift) * 0.66 + vnoise(drift * 2.34) * 0.34;
        float mist = smoothstep(0.3, 0.93, gust) * smoothstep(0.55, 1.48, edge);
        col = mix(col, vec3(0.65, 0.78, 0.86), 0.45 * mist);
        col *= 1.0 - 0.39 * smoothstep(0.94, 1.63, edge);
        col = max(vec3(0.0), (col - 0.14) * 1.09 + 0.13);
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { scn: float4, roofs4: float4, crowd: float4[16], crowd2: float4[16] }

var effect = gfx::Pipeline { 0 };
var depth_map = gfx::Texture { 0 };
var built_map = gfx::Texture { 0 };
var linear_sampler = gfx::Sampler { 0 };
var basin = gfx::Texture { 0 };
var works = gfx::Texture { 0 };
var basin_ready = false;
var works_ready = false;

// The map: one number per ground cell. 0 is bare ground, 1 is a full layer of snow.
var snow: f32[16000] = [0.0; 16000];
var heat: f32[16000] = [0.0; 16000];   // how much depth the generator melts from each cell per step
var solid: u8[16000] = [0; 16000];     // 1 where a building, the generator or a pile stands
var lay: f32[16000] = [0.0; 16000];    // how deep the snow settles where nobody has walked: the drifts
var cap: f32[16000] = [0.0; 16000];    // the same, thinned toward the generator: snow settles up to this depth
var near: u8[16000] = [0; 16000];      // 1 within a cell or so of one: people keep out
var pixels: u8[64000] = [0; 64000];    // the map packed as RGBA, ready to upload as a texture
var built_px: u8[1024000] = [0; 1024000];  // the buildings' height map, 4 texels per cell each way

var roof_snow: f64[5] = [0.0; 5];
var roof_melt: f64[5] = [0.0; 5];      // how much of its snow the generator melts from each roof per step
var heat_radius = -1.0;
var seed = 1;
var tick = 0;
var ready = false;
var built = false;
var aim_x = 0.0;
var aim_y = 0.0;
var aim_hx = 0.0;
var aim_hy = 1.0;
var aiming = false;

// People. Each one walks to a goal, picks its own way there step by step, and waits a while on arrival.
var wx: f64[16] = [0.0; 16];
var wy: f64[16] = [0.0; 16];
var wface: f64[16] = [0.0; 16];     // the direction they are heading, in radians
var wwant: f64[16] = [0.0; 16];     // the direction they have chosen; they turn toward it
var wgoal: f64[16] = [0.0; 16];     // node number they are walking to
var wwait: f64[16] = [0.0; 16];     // seconds left to stand still
var wbase: f64[16] = [14.0; 16];    // speed on bare ground
var warr: f64[16] = [3.0; 16];      // how close counts as arrived
var wade: f64[16] = [0.0; 16];      // how deep the snow is that they are pushing through, smoothed
var wphase: f64[16] = [0.0; 16];    // stride cycle, for the swing of the arms and legs
var wmove: f64[16] = [0.0; 16];     // 1 while walking
var wstuck: f64[16] = [0.0; 16];    // ticks spent blocked by a building

fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

fn hash2(x: f64, y: f64) -> f64 {
    let s = sin(x * 127.1 + y * 311.7) * 43758.5453;
    return s - floor(s);
}

// Where a trip can start or end: building doors, the generator's two doors, and a spot beside each pile.
fn node_x(n: i64) -> f64 {
    let xs = [41.0, 119.0, 41.0, 119.0, 80.0, 71.0, 89.0, 31.0, 129.0, 64.0, 96.0];
    return xs[n];
}
fn node_y(n: i64) -> f64 {
    let ys = [36.0, 36.0, 74.0, 74.0, 22.0, 61.0, 61.0, 49.0, 49.0, 73.0, 73.0];
    return ys[n];
}

// Collision footprints and stockpiles below the tents.
fn house_x(b: i64) -> f64 { let v = [31.0, 109.0, 31.0, 109.0, 72.0]; return v[b]; }
fn house_y(b: i64) -> f64 { let v = [25.0, 25.0, 63.0, 63.0, 11.0]; return v[b]; }
fn house_w(b: i64) -> f64 { return if b == 4 { 16.0 } else { 20.0 }; }
fn pile_x(n: i64) -> f64 { let v = [21.0, 139.0, 64.0, 96.0]; return v[n]; }
fn pile_y(n: i64) -> f64 { return if n < 2 { 49.0 } else { 80.0 }; }

fn kind_at(x: f64, y: f64) -> i64 {
    var k = 0;
    for b in 5 {
        let qx = x - house_x(b);
        let qy = y - house_y(b);
        if qx >= 0 && qx <= house_w(b) && qy >= 0 && qy <= 9 { k = 1 + b; }
    }
    if hypot(x - GX, y - GY) < 8 { k = 6; }
    for n in 4 {
        let dx = (x - pile_x(n)) / 6.5;
        let dy = (y - pile_y(n)) / 4.0;
        if dx * dx + dy * dy < 1 { k = 7 + n; }
    }
    return k;
}

// Snow only keeps out of the core of a pile. Its sloping edge is buried, so the heap pokes out of the snow.
fn standing_at(x: f64, y: f64) -> bool {
    let k = kind_at(x, y);
    if k < 7 { return k > 0; }
    let dx = (x - pile_x(k - 7)) / 6.5;
    let dy = (y - pile_y(k - 7)) / 4.0;
    return dx * dx + dy * dy < 0.6;
}

fn built_height(k: i64, x: f64, y: f64) -> f64 {
    if k == 0 { return 0.0; }
    if k <= 5 {
        let q = (y - house_y(k - 1)) / 9.0 * 2.0 - 1.0;
        return WALL + RIDGE * (1 - abs(q));
    }
    if k == 6 {
        // The narrow chimney rises from the two concentric tiers of the furnace.
        let r = hypot(x - GX, y - GY);
        return if r < 3.2 { 23.0 } else if r < 6.2 { 8.5 } else { 4.0 };
    }
    let dx = (x - pile_x(k - 7)) / 6.5;
    let dy = (y - pile_y(k - 7)) / 4.0;
    return 8.5 * sqrt(max(1 - dx * dx - dy * dy, 0.0));
}

// ---- Drifts ----

// The wind blows from the west, toward +x. Where it meets something standing, snow piles up on the
// windward side, a hollow is scoured right behind it, and a low tail trails off downwind.
// dx, dy are measured from the thing's centre, hw and hd are its half sizes.
fn drift_obstacle(dx: f64, dy: f64, hw: f64, hd: f64) -> f64 {
    let ax = abs(dx) - hw;
    let ay = abs(dy) - hd;
    let dist = hypot(max(ax, 0.0), max(ay, 0.0));
    let along = 1 - clamp(ay / 9.0, 0.0, 1.0);
    if dx < 0 { return 0.3 * exp(-(dist * dist) / 20.0) * along; }
    let side = max(ay, 0.0);
    return -0.42 * exp(-(dist * dist) / 16.0) * along + 0.1 * exp(-((ax - 11) * (ax - 11)) / 30.0) * exp(-(side * side) / 16.0);
}

// How deep the snow wants to lie at a spot when nobody has walked there: a gentle landscape of
// long ridges across the wind, plus the drifts and hollows round buildings and piles.
fn drift(x: f64, y: f64) -> f64 {
    var d = 0.92;
    let ph = x * 0.2 + 2.4 * sin(y * 0.045 + 1.0) + 1.1 * sin(y * 0.12 + x * 0.015);
    let env = 0.5 + 0.5 * sin(y * 0.04 + x * 0.018 + 2.0);
    d += 0.06 * (0.35 + env) * (sin(ph) + 0.4 * sin(2 * ph + 0.9));
    for b in 5 { d += drift_obstacle(x - (house_x(b) + house_w(b) * 0.5), y - (house_y(b) + 4.5), house_w(b) * 0.5, 4.5); }
    for n in 4 { d += drift_obstacle(x - pile_x(n), y - pile_y(n), 5.0, 3.2); }
    return clamp(d, 0.35, 1.19);
}

// Made once: the buildings' height map for the shader (a texel is a quarter of a cell), and
// the list of cells nobody can walk or snow into.
fn build_statics() {
    for ty in 400 {
        for tx in 640 {
            let x = (tx + 0.5) / 4;
            let y = (ty + 0.5) / 4;
            let k = kind_at(x, y);
            let i = (ty * 640 + tx) * 4;
            built_px[i] = clamp(built_height(k, x, y) / 24.0 * 255.0 + 0.5, 0.0, 255.0) as u8;
            built_px[i + 1] = 0;
            built_px[i + 2] = 0;
            built_px[i + 3] = 255;
        }
    }
    for y in 100 {
        for x in 160 {
            var inside = 0;
            var close = 0;
            for oy in 3 {
                for ox in 3 {
                    if standing_at(x + 0.5 + (ox - 1) * 0.4, y + 0.5 + (oy - 1) * 0.4) { inside = 1; }
                    if kind_at(x + 0.5 + (ox - 1) * 1.3, y + 0.5 + (oy - 1) * 1.3) > 0 { close = 1; }
                }
            }
            solid[y * 160 + x] = inside as u8;
            near[y * 160 + x] = close as u8;
            var depth_here = 0.0;
            if inside == 0 { depth_here = drift(x + 0.5, y + 0.5); }
            lay[y * 160 + x] = depth_here as f32;
        }
    }
    gfx::update_texture(built_map, built_px[..]);
}

// Heat: the generator melts snow within `radius`, and less and less beyond it.
fn build_heat(radius: f64) {
    let reach = 0.6 * radius + 3.0;
    for y in 100 {
        for x in 160 {
            let d = hypot(x - GX, y - GY);
            let t = clamp(1 - (d - radius) / reach, 0.0, 1.0);
            var h = 0.05 * t * t;
            // A small heater at every door keeps the doorstep clear.
            for n in 5 {
                let dd = hypot(x + 0.5 - node_x(n), y + 0.5 - node_y(n) + 1.0);
                h = max(h, 0.002 * clamp(1 - dd / 5.0, 0.0, 1.0));
            }
            heat[y * 160 + x] = h as f32;
            // Snow settles thinner and thinner toward the generator: slush, then a wet bare patch.
            cap[y * 160 + x] = (lay[y * 160 + x] * (1 - smoothstep(0.03, 0.62, t))) as f32;
        }
    }
    for b in 5 {
        let d = hypot(house_x(b) + house_w(b) * 0.5 - GX, house_y(b) + 4.0 - GY);
        let t = clamp(1 - (d - radius) / reach, 0.0, 1.0);
        roof_melt[b] = 0.05 * t * t * 30.0;
    }
    heat_radius = radius;
}

// ---- People: choosing a goal, and the way there ----

fn angle_diff(a: f64, b: f64) -> f64 {
    var d = (a - b) % TAU;
    if d > PI { d = d - TAU; }
    if d < -PI { d = d + TAU; }
    return d;
}

// Where to go next: mostly a pile to work at, or the generator to warm up, sometimes home or a visit.
fn next_goal(i: i64) -> i64 {
    let r = rnd();
    var g = 0;
    if r < 0.4 { g = 7 + floor(rnd() * 4) as i64; }
    else if r < 0.58 { g = 5 + floor(rnd() * 2) as i64; }
    else if r < 0.82 { g = i % 4; }
    else { g = floor(rnd() * 5) as i64; }
    if g == (wgoal[i] as i64) { g = (g + 3) % NODES; }
    return g;
}

fn snow_at(x: f64, y: f64) -> f64 {
    let cx = clamp(floor(x), 0.0, 159.0) as i64;
    let cy = clamp(floor(y), 0.0, 99.0) as i64;
    return snow[cy * 160 + cx] as f64;
}

fn blocked_at(x: f64, y: f64) -> bool {
    let cx = floor(x) as i64;
    let cy = floor(y) as i64;
    if hypot((x - GX) / 67.0, (y - 48.0) / 35.0) > 1.0 { return true; }
    return near[cy * 160 + cx] > 0;
}

// The path choice. Look a few cells ahead in nine directions around the bearing to the goal.
// Each direction costs the snow along it (deep snow is slow work, so a trench is cheap), plus a
// charge for turning away from the goal, plus a small charge for turning away from where they
// already face, plus a big charge for running into a building. Take the cheapest.
// `follow` says how much the snow matters: at 0 people walk straight, higher they seek trenches.
fn steer(i: i64, follow: f64) {
    let bearing = atan2(node_y(wgoal[i] as i64) - wy[i], node_x(wgoal[i] as i64) - wx[i]);
    let turns = [-1.9, -1.3, -0.8, -0.4, 0.0, 0.4, 0.8, 1.3, 1.9];
    let weights = [0.5, 0.3, 0.2];
    var best = 1000000.0;
    var best_angle = bearing;
    for k in 9 {
        let a = bearing + turns[k];
        var snowy = 0.0;
        var hits = 0.0;
        for s in 3 {
            let reach = 2.5 + 3.0 * s;
            let sx = wx[i] + cos(a) * reach;
            let sy = wy[i] + sin(a) * reach;
            snowy += weights[s] * snow_at(sx, sy);
            if blocked_at(sx, sy) { hits += weights[s]; }
        }
        let cost = follow * 2.4 * snowy + 0.9 * abs(turns[k]) + 0.3 * abs(angle_diff(a, wface[i])) + 5.0 * hits;
        if cost < best { best = cost; best_angle = a; }
    }
    // A little wander, so no two people draw the same line.
    wwant[i] = best_angle + 0.12 * sin(tick * 0.05 + i * 1.7);
}

// ---- Ploughing ----

// How much of the pushed snow lands at a spot beside the walker, or just ahead of them. a is how far
// to the side, f how far ahead, r the width of the furrow; both rise to a peak and fall to nothing.
fn side_weight(a: f64, f: f64, r: f64) -> f64 {
    let t = (a - r) / (0.9 * r);
    let l = 1 - (f * f) / (2.25 * r * r);
    if t <= 0 || t >= 1 || l <= 0 { return 0.0; }
    return sin(PI * t) * l;
}
fn ahead_weight(a: f64, f: f64, r: f64) -> f64 {
    let t = (f - 1.1 * r) / (1.2 * r);
    let l = 1 - (a * a) / (1.21 * r * r);
    if t <= 0 || t >= 1 || l <= 0 { return 0.0; }
    return sin(PI * t) * l;
}

// The plough rule. Under the feet (a furrow r wide, a little longer than wide) the snow is
// pressed down toward the ground, never quite to it. That snow is not deleted: 60 percent goes up
// into banks along both sides, 20 percent in a heap just ahead, and the rest is packed away.
// hx, hy is the direction of travel and press is how much of the depth to press out.
fn plough(cx: f64, cy: f64, hx: f64, hy: f64, r: f64, press: f64) {
    let reach = r * 2.6 + 1.0;
    let x0 = max(floor(cx - reach) as i64, 0);
    let x1 = min(ceil(cx + reach) as i64, 159);
    let y0 = max(floor(cy - reach) as i64, 0);
    let y1 = min(ceil(cy + reach) as i64, 99);
    var removed = 0.0;
    var side_total = 0.0;
    var ahead_total = 0.0;
    for y in y0..y1 + 1 {
        for x in x0..x1 + 1 {
            let i = y * 160 + x;
            if solid[i] == 0 {
                let ox = x + 0.5 - cx;
                let oy = y + 0.5 - cy;
                let f = ox * hx + oy * hy;
                let a = abs(oy * hx - ox * hy);
                let q = (a * a) / (r * r) + (f * f) / (1.44 * r * r);
                if q < 1 {
                    let d = snow[i] as f64;
                    let bottom = 0.05 + 0.2 * q;
                    if d > bottom {
                        let cut = (d - bottom) * press * (1 - q);
                        snow[i] = (d - cut) as f32;
                        removed += cut;
                    }
                }
                side_total += side_weight(a, f, r);
                ahead_total += ahead_weight(a, f, r);
            }
        }
    }
    if removed <= 0 { return; }
    for y in y0..y1 + 1 {
        for x in x0..x1 + 1 {
            let i = y * 160 + x;
            if solid[i] == 0 {
                let ox = x + 0.5 - cx;
                let oy = y + 0.5 - cy;
                let f = ox * hx + oy * hy;
                let a = abs(oy * hx - ox * hy);
                var add = 0.0;
                if side_total > 0 { add += removed * 0.6 * side_weight(a, f, r) / side_total; }
                if ahead_total > 0 { add += removed * 0.2 * ahead_weight(a, f, r) / ahead_total; }
                if add > 0 { snow[i] = min(1.35, snow[i] + add) as f32; }
            }
        }
    }
}

// Snow stands up on its own only so steeply. Where one cell is more than 0.2 higher than its
// neighbour, move a share of the excess down, so banks slump and stay soft.
fn settle(a: i64, b: i64) {
    if solid[a] > 0 || solid[b] > 0 { return; }
    let diff = (snow[a] - snow[b]) as f64;
    // A little of every difference evens out, which also smooths away the grid. Above the steep
    // limit a much bigger share goes.
    let m = diff * 0.008 + (if diff > 0.2 { (diff - 0.2) * 0.3 } else if diff < -0.2 { (diff + 0.2) * 0.3 } else { 0.0 });
    snow[a] = (snow[a] - m) as f32;
    snow[b] = (snow[b] + m) as f32;
}

fn slump() {
    for y in 100 {
        for x in 159 { settle(y * 160 + x, y * 160 + x + 1); }
    }
    for y in 99 {
        for x in 160 { settle(y * 160 + x, y * 160 + x + 160); }
    }
}

// One tick for one person.
fn walk(i: i64, follow: f64) {
    wmove[i] = 0;
    if wwait[i] > 0 {
        wwait[i] = wwait[i] - STEP;
        return;
    }
    let gx = node_x(wgoal[i] as i64);
    let gy = node_y(wgoal[i] as i64);
    if hypot(gx - wx[i], gy - wy[i]) < warr[i] {
        // Arrived. Stand for a while, then pick the next goal.
        let g = wgoal[i] as i64;
        wwait[i] = if g >= 7 { 2.5 + 2.5 * rnd() } else if g >= 5 { 2.5 + 3 * rnd() } else { 1 + 2 * rnd() };
        wgoal[i] = next_goal(i);
        return;
    }
    if (tick + i) % 3 == 0 { steer(i, follow); }
    wface[i] = wface[i] + clamp(angle_diff(wwant[i], wface[i]), -0.14, 0.14);
    let hx = cos(wface[i]);
    let hy = sin(wface[i]);
    // Wading: the deeper the snow under and just ahead of them, the slower they go.
    let deep = min(1.0, 0.5 * (snow_at(wx[i], wy[i]) + snow_at(wx[i] + hx * 2, wy[i] + hy * 2)));
    let speed = wbase[i] * (1 - 0.7 * deep);
    let nx = wx[i] + hx * speed * STEP;
    let ny = wy[i] + hy * speed * STEP;
    if blocked_at(nx, ny) {
        wstuck[i] = wstuck[i] + 1;
        wface[i] = wface[i] + 0.4;
        if wstuck[i] > 40 { wstuck[i] = 0; wgoal[i] = next_goal(i); }
        return;
    }
    wstuck[i] = 0;
    wx[i] = nx;
    wy[i] = ny;
    wmove[i] = 1;
    wphase[i] = (wphase[i] + speed * STEP * 3.9) % TAU;
    // How deep the snow they are pushing through is (before they plough it), for the picture.
    wade[i] = wade[i] + (snow_at(wx[i] + hx * 2.5, wy[i] + hy * 2.5) - wade[i]) * 0.2;
    plough(wx[i], wy[i], hx, hy, 1.44, 0.44 * speed * STEP);
}

// ---- Snapshots ----

// Jumping back in time would mean simulating again from the start. Instead the whole simulation
// state (the snow map, roof snow, every person, the random seed) is copied every 5 seconds as it
// runs. A jump back restores the latest copy at or before the target and catches up from there.
// The rules are deterministic, so the frame you reach is the same as the one you played through.
let SNAPS = 12;
let SNAP_EVERY = 150;      // ticks: 5 seconds
let SNAP_SIZE = 200;       // numbers per snapshot besides the snow map
var snap_snow: f32[192000] = [0.0; 192000];
var snap_data: f64[2400] = [0.0; 2400];
var snap_have: u8[12] = [0; 12];
var recording = false;
var last_amount = -1.0;
var last_radius = -1.0;
var last_follow = -1.0;

fn snap_clear() {
    for k in SNAPS { snap_have[k] = 0; }
}

fn save_snap(k: i64) {
    for i in 16000 { snap_snow[k * 16000 + i] = snow[i]; }
    let o = k * SNAP_SIZE;
    for b in 5 { snap_data[o + b] = roof_snow[b]; }
    snap_data[o + 5] = seed;
    for i in PEOPLE {
        let q = o + 6 + i * 12;
        snap_data[q] = wx[i];
        snap_data[q + 1] = wy[i];
        snap_data[q + 2] = wface[i];
        snap_data[q + 3] = wwant[i];
        snap_data[q + 4] = wgoal[i];
        snap_data[q + 5] = wwait[i];
        snap_data[q + 6] = wbase[i];
        snap_data[q + 7] = warr[i];
        snap_data[q + 8] = wade[i];
        snap_data[q + 9] = wphase[i];
        snap_data[q + 10] = wmove[i];
        snap_data[q + 11] = wstuck[i];
    }
    snap_have[k] = 1;
}

fn load_snap(k: i64) {
    for i in 16000 { snow[i] = snap_snow[k * 16000 + i]; }
    let o = k * SNAP_SIZE;
    for b in 5 { roof_snow[b] = snap_data[o + b]; }
    seed = snap_data[o + 5] as i64;
    for i in PEOPLE {
        let q = o + 6 + i * 12;
        wx[i] = snap_data[q];
        wy[i] = snap_data[q + 1];
        wface[i] = snap_data[q + 2];
        wwant[i] = snap_data[q + 3];
        wgoal[i] = snap_data[q + 4];
        wwait[i] = snap_data[q + 5];
        wbase[i] = snap_data[q + 6];
        warr[i] = snap_data[q + 7];
        wade[i] = snap_data[q + 8];
        wphase[i] = snap_data[q + 9];
        wmove[i] = snap_data[q + 10];
        wstuck[i] = snap_data[q + 11];
    }
    tick = k * SNAP_EVERY;
}

fn build_world(fall: f64, follow: f64) {
    seed = 11;
    tick = 0;
    built = true;
    for y in 100 {
        for x in 160 {
            let i = y * 160 + x;
            snow[i] = cap[i];
        }
    }
    for b in 5 { roof_snow[b] = 0.3 + 0.05 * b; }
    let starts = [0, 1, 2, 3, 4, 7, 8, 9, 10, 5, 6, 0, 1, 2, 3, 7];
    for i in PEOPLE {
        let n = starts[i];
        wx[i] = node_x(n) + (rnd() - 0.5) * 3;
        wy[i] = node_y(n) + 0.5 + rnd() * 2;
        wgoal[i] = n;
        wgoal[i] = next_goal(i);
        wface[i] = atan2(node_y(wgoal[i] as i64) - wy[i], node_x(wgoal[i] as i64) - wx[i]);
        wwant[i] = wface[i];
        wwait[i] = 0.45 * i + rnd();    // people leave one after another, not all at once
        wbase[i] = 15 + 5 * rnd();
        warr[i] = 2.6 + 1.6 * rnd();
        wade[i] = 1.0;
        wphase[i] = 0;
        wmove[i] = 0;
        wstuck[i] = 0;
    }
    let was_aiming = aiming;
    aiming = false;
    recording = false;
    for n in PRE { world_step(fall, follow); }
    aiming = was_aiming;
    tick = 0;
    snap_clear();
    recording = true;
    save_snap(0);
}

// One step of the whole world.
fn world_step(fall: f64, follow: f64) {
    for i in PEOPLE { walk(i, follow); }
    if aiming {
        plough(aim_x, aim_y, aim_hx, aim_hy, 2.2, 0.25);
        snap_clear();   // the visitor changed the snow, so earlier copies no longer match
    }
    // Snowfall adds a little everywhere, heat takes some away, and a ridge that is too high settles.
    for i in 16000 {
        if solid[i] > 0 {
            snow[i] = 0.0;
        } else {
            var v = snow[i] as f64;
            // New snow settles up to the drift surface; anything higher slowly settles down to it.
            let c = cap[i] as f64;
            if v < c { v = min(c, v + fall); } else if v > c { v = max(c, v - 0.0006); }
            v = v - heat[i];
            if v < 0 { v = 0.0; }
            snow[i] = v as f32;
        }
    }
    if tick % 2 == 0 { slump(); }
    // Roofs collect snow too, and the generator's heat thins it on roofs it can reach.
    for b in 5 {
        roof_snow[b] = clamp(roof_snow[b] + fall * 1.2 - roof_melt[b], 0.0, 1.3);
    }
    tick += 1;
    if recording && tick % SNAP_EVERY == 0 && tick / SNAP_EVERY < SNAPS && !aiming { save_snap(tick / SNAP_EVERY); }
}

// Pack the depth map into the texture's bytes: the coarse part of each depth in red and the
// fine part in green, which keeps shallow ripples smooth. Blue says where there is snow, with
// the edges softened over a few cells so the bare patch round the generator comes out round.
fn upload_map() {
    for y in 100 {
        for x in 160 {
            let i = y * 160 + x;
            let depth = clamp((snow[i] as f64) / 1.2, 0.0, 1.0) * 255.0;
            let coarse = floor(depth);
            var snowy = 0.0;
            for dy in 3 {
                for dx in 3 {
                    let n = min(max(y + dy - 1, 0), 99) * 160 + min(max(x + dx - 1, 0), 159);
                    let weight = (if dx == 1 { 2.0 } else { 1.0 }) * (if dy == 1 { 2.0 } else { 1.0 });
                    if snow[n] > 0.02 { snowy += weight; }
                }
            }
            pixels[i * 4] = coarse as u8;
            pixels[i * 4 + 1] = ((depth - coarse) * 255.0 + 0.5) as u8;
            pixels[i * 4 + 2] = (snowy * 255.0 / 16.0 + 0.5) as u8;
            pixels[i * 4 + 3] = 255;
        }
    }
    gfx::update_texture(depth_map, pixels[..]);
}

// The pointer is a spot on the screen, but the snow it touches is on the ground. Do the shader's
// march on the CPU: walk down the line of sight until it dips below the snow.
fn pick_ground(sx: f64, sy: f64) {
    aim_x = sx;
    aim_y = sy;
    for k in 60 {
        let hr = 12.0 - 0.2 * k;
        let gy = sy + hr * TILT;
        if hr <= snow_at(sx, gy) * SNOWH {
            aim_y = gy;
            break;
        }
    }
}

// Flakes: three layers drifting down and sideways on the wind. Nearer layers are bigger and faster.
fn draw_flakes(time: f64, wind: f64, amount: f64) {
    let count = clamp(195 * amount, 0.0, 380.0) as i64;
    for n in count {
        let layer = n % 3;
        let speed = 9 + 7 * layer;
        let size = 0.14 + 0.07 * layer;
        let hx = hash2(n * 1.3, 4.1);
        let hy = hash2(n * 2.9, 8.3);
        let sway = 2.5 * sin(time * (0.8 + hx) + n);
        let x = (hx * 160 + (wind * (0.6 + 0.35 * layer)) * time + sway + 1600.0) % 160.0;
        let y = (hy * 100 + speed * time) % 100.0;
        save();
        opacity(0.3 + 0.15 * layer);
        line_w(x, y, x + size * wind * 0.34, y + size * 2.6, "#eef4ff", size);
        restore();
    }
}


export "snow-depth" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    let amount = number_control("snowfall", 1.0);
    let radius = number_control("heat", 13.0);
    let follow = number_control("follow", 1.0);
    let sloped = toggle("slope");
    if !ready {
        effect = screen_shader(SNOW);
        depth_map = gfx::texture2d(160, 100);
        built_map = gfx::texture2d(640, 400);
        linear_sampler = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        basin = gfx::texture2d(1536, 1024);
        works = gfx::texture2d(1254, 1254);
        build_statics();
        ready = true;
        heat_radius = -1;
    }
    if !basin_ready { basin_ready = gpu_upload_art(basin.id, "bg/winter-basin.webp"); }
    if !works_ready { works_ready = gpu_upload_art(works.id, "sprites/ironworks.webp"); }
    if !basin_ready || !works_ready { return; }
    if abs(radius - heat_radius) > 0.01 { build_heat(radius); }

    // The pointer plough: find the ground under the pointer, and which way it is moving.
    if hover {
        let rise = if sloped { TILT } else { 0.0 };
        let lx = aim_x;
        let ly = aim_y;
        if rise > 0 { pick_ground(px, py); } else { aim_x = px; aim_y = py; }
        let dx = aim_x - lx;
        let dy = aim_y - ly;
        let len = hypot(dx, dy);
        if aiming && len > 0.3 && len < 30 {
            aim_hx = 0.7 * aim_hx + 0.3 * dx / len;
            aim_hy = 0.7 * aim_hy + 0.3 * dy / len;
            let n = max(hypot(aim_hx, aim_hy), 0.01);
            aim_hx = aim_hx / n;
            aim_hy = aim_hy / n;
        }
    }
    aiming = hover;

    // Follow the timeline: start over when it loops or jumps back, and catch up when it jumps ahead.
    let target = time % LOOP;
    let fall = 0.0008 * amount;
    // A control that changes the rules makes the old copies wrong.
    if amount != last_amount || radius != last_radius || follow != last_follow { snap_clear(); }
    last_amount = amount;
    last_radius = radius;
    last_follow = follow;
    if !built {
        build_world(fall, follow);
    } else if target < tick * STEP - 0.05 {
        // Jumped back: restore the latest snapshot at or before the target, if there is one.
        var found = -1;
        let first = min(floor(target / (SNAP_EVERY * STEP)) as i64, SNAPS - 1);
        for j in SNAPS {
            if first - j >= 0 && found < 0 && snap_have[first - j] > 0 { found = first - j; }
        }
        if found >= 0 { load_snap(found); } else { build_world(fall, follow); }
    }
    let behind = floor((target - tick * STEP) / STEP) as i64;
    let cap = if dt == 0 { 2000 } else { 90 };
    for n in min(behind, cap) { world_step(fall, follow); }

    upload_map();
    var crowd = [float4 { 0.0, 0.0, 0.0, 0.0 }; 16];
    var crowd2 = [float4 { 0.0, 0.0, 0.0, 0.0 }; 16];
    for i in PEOPLE {
        let phase = if wmove[i] > 0 { 1.0 + wphase[i] } else { 0.0 };
        crowd[i] = float4 { wx[i] as f32, wy[i] as f32, (wade[i] * SNOWH * 0.85) as f32, phase as f32 };
        // Heading, and how hard they are pushing: 0 on bare ground, 1 in fresh deep snow.
        let push = if wmove[i] > 0 { clamp(wade[i], 0.0, 1.0) } else { 0.0 };
        crowd2[i] = float4 { cos(wface[i]) as f32, sin(wface[i]) as f32, push as f32, (i % 4) as f32 };
    }
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, depth_map, linear_sampler);
    gfx::bind_texture(gfx::FRAGMENT, 1, built_map, linear_sampler);
    gfx::bind_texture(gfx::FRAGMENT, 2, basin, linear_sampler);
    gfx::bind_texture(gfx::FRAGMENT, 3, works, linear_sampler);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers {
        float4 { time as f32, radius as f32, if sloped { 1.0 } else { 0.0 }, roof_snow[4] as f32 },
        float4 { roof_snow[0] as f32, roof_snow[1] as f32, roof_snow[2] as f32, roof_snow[3] as f32 },
        crowd,
        crowd2,
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    let wind = 8.0;
    if hover {
        // A soft ring where the plough is.
        additive(true);
        glow(px, py, 5, 255, 170, 70);
        additive(false);
    }
    draw_flakes(time, wind, amount);
}
