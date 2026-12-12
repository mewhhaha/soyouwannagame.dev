namespace anime_3d_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A skinned 3D fighter in a painted mountain stage. The vertex atlas stores
// bind positions, joint weights, raw and art-directed normals, and ink normals.
let MESH_W = 512;
let MESH_H = 427;
let NUM_VERTS = 30996;
let SLASH_VERTS = 384; // 64 quads * 6 verts
let SS_W = 1920;
let SS_H = 1200;

// Painted distance, then a perspective floor with brass inlays and contact shadows.
let BG_FS = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D belfry;
    layout(set=3,binding=0) uniform BgParams {
        vec4 u_bg;
    };
    float noise(vec2 p) {
        vec3 a=fract(p.xyx*.1031);
        a+=dot(a,a.yzx+33.33);
        return fract((a.x+a.y)*a.z);
    }
    void main() {
        vec2 p=uv;
        float t=u_bg.x, flare=u_bg.y;
        vec2 q=vec2(.02+.96*p.x,p.y*1.14);
        vec3 c=texture(belfry,q).rgb;
        c=mix(c*vec3(.69,.66,.82),vec3(.92,.56,.52),.14+.24*smoothstep(.22,.82,p.y));
        c+=vec3(.99,.48,.16)*.32*exp(-length((p-vec2(.18,.37))*vec2(6.,5.)));
        // Foreshortened flagstones. The edge of the terrace stays behind the boots.
        if(p.y>.77) {
            float z=.30/(p.y-.61);
            vec2 floorUV=vec2((p.x-.5)*8.*z,z*3.);
            vec2 tile=fract(floorUV);
            float joint=min(min(tile.x,1.-tile.x),min(tile.y,1.-tile.y));
            float light=noise(floor(floorUV));
            vec2 pos=vec2(floorUV.x,floorUV.y-3.1);
            float r=length(pos);
            float brass=1.-smoothstep(.012,.026,min(abs(r-1.6),abs(r-1.73)));
            float marks=step(.8,cos(atan(pos.y,pos.x)*36.))*step(abs(r-1.67),.05);
            c=mix(vec3(.085,.055,.16),vec3(.31,.21,.33),.47*light+.44*tile.y+.09*noise(floor(floorUV*90.)));
            c+=vec3(.50,.26,.18)*exp(-abs(p.x-.18)*8.)*(.25+.75*light);
            c=mix(c,vec3(.94,.53,.27),max(brass,marks)*.8);
            c*=.53+.47*smoothstep(.006,.021,joint);
            c+=vec3(.3,.17,.13)*(1.-smoothstep(.003,.013,abs(tile.y-.023)));
            if(p.y<.786)c=vec3(.10,.055,.18);
            if(p.y<.775)c=vec3(1.,.72,.44);
            vec2 shadow=(p-vec2(.5,.91))*vec2(4.,38.);
            c*=1.-.84*exp(-dot(shadow,shadow));
        }
        // Wind-blown sparks from the setting sun.
        for(int i=0;i<2;++i){
            vec2 cell=p*vec2(13.,8.)+vec2(-.34,.21)*t*float(i+1);
            float k=noise(floor(cell));
            float ember=length((fract(cell)-.17-.66*k)*vec2(.7,1.3));
            c+=vec3(.97,.62,.22)*(1.-smoothstep(.006,.028,ember))*step(.63,k);
        }
        c*=1.-.34*dot(p-.5,p-.5);
        c*=1.-flare*.42;
        color=vec4(c,1);
    }
    """);

let CHAR_VS = embed_shader("vert", """
    #version 450
    layout(set = 0, binding = 0) uniform sampler2D u_mesh;
    layout(set = 1, binding = 0) uniform VertUniforms {
        mat4 u_vp;
        vec4 u_eye;      // cam_pos xyz, outline_width (0 for char pass, >0 for hull pass)
        mat4 u_bones[16];
    };

    layout(location = 0) out vec3 v_world_pos;
    layout(location = 1) out vec3 v_raw_n;
    layout(location = 2) out vec3 v_clean_n;
    layout(location = 3) out vec2 v_uv;
    layout(location = 5) out vec3 v_bind;
    layout(location = 4) out float v_mat;

    vec3 decode_n(vec3 c) {
        return normalize(c * 2.0 - 1.0);
    }

    void main() {
        int vid = gl_VertexIndex;
        int tx = vid & 511;
        int ty = vid >> 9;
        int band=textureSize(u_mesh,0).y/7;

        vec3 p_hi   = texelFetch(u_mesh, ivec2(tx, ty+0*band), 0).rgb;
        vec3 p_lo   = texelFetch(u_mesh, ivec2(tx, ty+1*band), 0).rgb;
        vec3 raw_c  = texelFetch(u_mesh, ivec2(tx, ty+2*band), 0).rgb;
        vec3 cln_c  = texelFetch(u_mesh, ivec2(tx, ty+3*band), 0).rgb;
        vec3 hul_c  = texelFetch(u_mesh, ivec2(tx, ty+4*band), 0).rgb;
        vec3 sk_c   = texelFetch(u_mesh, ivec2(tx, ty+5*band), 0).rgb;
        vec3 mt_c   = texelFetch(u_mesh, ivec2(tx, ty+6*band), 0).rgb;

        // Decode 16-bit bind-pose position in [-3.0, +3.0].
        vec3 pos_q = floor(p_hi * 255.0 + 0.5) * 256.0 + floor(p_lo * 255.0 + 0.5);
        vec3 pos_b = (pos_q / 65535.0) * 6.0 - 3.0;

        vec3 rn_b = decode_n(raw_c);
        vec3 cn_b = decode_n(cln_c);
        vec3 hn_b = decode_n(hul_c);

        int b0 = int(floor(sk_c.r * 255.0 + 0.5));
        int b1 = int(floor(sk_c.g * 255.0 + 0.5));
        float w0 = sk_c.b;
        float w1 = 1.0 - w0;

        // Emphasise the head and shoulders, fan the locks and coat panels
        // onto the secondary joints and bend the knees into the weight shift.
        if (b0==2) {
            pos_b=vec3(0.,.9,0.)+(pos_b-vec3(0.,.9,0.))*1.15;
        }
        if (b0==0 && pos_b.y<0. && mt_c.r<.01) {
            b0=pos_b.x<0.?6:7;
            b1=0;
            w0=smoothstep(.0,.45,-pos_b.y);
            w1=1.-w0;
            pos_b.x*=1.+w0*.32;
            pos_b.y*=1.24;
        }
        if (b0==12 || b0==13) {
            float knee=1.-abs(pos_b.y+.54)*1.8;
            pos_b.z+=max(0.,knee)*.22;
            pos_b.x+=sign(pos_b.x)*smoothstep(.0,1.05,-pos_b.y)*.19;
        }
        mat4 m0 = u_bones[b0];
        mat4 m1 = u_bones[b1];

        // Smooth 2-bone linear blend skinning.
        vec4 wp = (m0 * vec4(pos_b, 1.0)) * w0 + (m1 * vec4(pos_b, 1.0)) * w1;
        if (b0==12 || b0==13) {
            // Pin the boots as the hips move over the planted leg.
            float planted=smoothstep(.15,1.05,-pos_b.y);
            wp.xz=mix(wp.xz,pos_b.xz,planted);
            wp.y=mix(wp.y,pos_b.y-.096,planted);
        }
        mat3 r0 = mat3(m0);
        mat3 r1 = mat3(m1);
        vec3 wn_raw   = normalize((r0 * rn_b) * w0 + (r1 * rn_b) * w1);
        vec3 wn_clean = normalize((r0 * cn_b) * w0 + (r1 * cn_b) * w1);
        vec3 wn_hull  = normalize((r0 * hn_b) * w0 + (r1 * hn_b) * w1);

        float mat_id = floor(mt_c.r * 255.0 + 0.5);
        float out_w = u_eye.w;

        if (out_w > 0.0) {
            // Genuine Guilty Gear variable-weight inverted-hull extrusion!
            // Slightly finer lines on face/hair/small details, bold crisp lines on silhouette/sword/coat.
            float scale = 1.0;
            if (mat_id < 0.5) scale = 0.68;          // MAT_SKIN: delicate anime jawline!
            else if (mat_id < 1.5) scale = 0.85;     // MAT_HAIR: razor-sharp hair spikes!
            else if (mat_id > 7.5 && mat_id < 8.5) scale = 0.72;  // MAT_GOLD trim
            else if (mat_id > 10.5 && mat_id < 11.5) scale = 0.35; // MAT_CORE inlaid
            else if (mat_id > 12.5) scale = 0.68;    // MAT_TRIM lapels
            // Tiny push along welded smooth hull normal + slight Z bias away from camera so interior faces never z-fight.
            vec3 view_dir = normalize(u_eye.xyz - wp.xyz);
            wp.xyz += wn_hull * (out_w * scale) - view_dir * 0.004;
        }

        v_bind=pos_b;
        v_world_pos = wp.xyz;
        v_raw_n = wn_raw;
        v_clean_n = wn_clean;
        v_uv = mt_c.gb;
        v_mat = mat_id;
        gl_Position = u_vp * wp;
    }
    """);

// ---- PASS 1B: Inverted-Hull Ink Fragment Shader (Crisp Deep-Plum Anime Ink!) ----
let HULL_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec3 v_world_pos;
    layout(location = 1) in vec3 v_raw_n;
    layout(location = 2) in vec3 v_clean_n;
    layout(location = 3) in vec2 v_uv;
    layout(location = 5) in vec3 v_bind;
    layout(location = 4) in float v_mat;
    layout(location = 0) out vec4 color;

    void main() {
        // Guilty Gear uses rich deep plum-indigo ink (warmer on skin, deeper on steel/coat) instead of dead flat black!
        int mat = int(v_mat + 0.5);
        vec3 ink = vec3(0.065, 0.032, 0.115);
        if (mat == 0) ink = vec3(0.24, 0.08, 0.12);       // warm burgundy-brown anime jawline ink!
        else if (mat == 1) ink = vec3(0.18, 0.04, 0.09);  // rich crimson-ink hair linework!
        color = vec4(ink, 1.0);
    }
    """);

// ---- PASS 1C: Guilty Gear Strive Cel-Shading & Anime Face Fragment Shader ----
let CHAR_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec3 v_world_pos;
    layout(location = 1) in vec3 v_raw_n;
    layout(location = 2) in vec3 v_clean_n;
    layout(location = 3) in vec2 v_uv;
    layout(location = 5) in vec3 v_bind;
    layout(location = 4) in float v_mat;
    layout(location = 0) out vec4 color;

    layout(set = 3, binding = 0) uniform FragUniforms {
        vec4 u_flags; // two_tone, clean_normals, outline_on, slash_flash
        vec4 u_light; // light_dir xyz, 0
        vec4 u_cam;   // cam_pos xyz, 0
    };

    const vec3 INK_COL = vec3(0.07, 0.035, 0.12);

    // Rich hue-shifted Guilty Gear Strive lit & shadow color pairs!
    void anime_palette(int mat, out vec3 lit_c, out vec3 dark_c) {
        if (mat == 0)       { lit_c = vec3(1.00, 0.87, 0.77); dark_c = vec3(0.84, 0.55, 0.58); } // SKIN
        else if (mat == 1)  { lit_c = vec3(1.00, 0.45, 0.18); dark_c = vec3(0.64, 0.13, 0.28); } // HAIR (fiery amber-orange -> crimson-violet shade)
        else if (mat == 2)  { lit_c = vec3(0.09, 0.48, 0.60); dark_c = vec3(0.045, 0.08, 0.22); } // COAT (royal cobalt -> deep indigo)
        else if (mat == 3)  { lit_c = vec3(0.22, 0.21, 0.32); dark_c = vec3(0.09, 0.08, 0.18); } // SHIRT (charcoal-violet)
        else if (mat == 4)  { lit_c = vec3(0.95, 0.97, 1.00); dark_c = vec3(0.42, 0.52, 0.84); } // STEEL (gleaming silver -> cool steel blue)
        else if (mat == 5)  { lit_c = vec3(0.30, 0.32, 0.46); dark_c = vec3(0.13, 0.12, 0.26); } // GAUNTLET (gunmetal steel)
        else if (mat == 6)  { lit_c = vec3(0.19, 0.14, 0.26); dark_c = vec3(0.10, 0.09, 0.22); } // PANTS
        else if (mat == 7)  { lit_c = vec3(0.82, 0.52, 0.56); dark_c = vec3(0.68, 0.38, 0.46); } // NECK (always under chin cast shadow)
        else if (mat == 8)  { lit_c = vec3(1.00, 0.82, 0.30); dark_c = vec3(0.68, 0.36, 0.18); } // GOLD
        else if (mat == 9)  { lit_c = vec3(1.0, 0.10, 0.19); dark_c = vec3(0.48, 0.07, 0.28); } // SCARF (vivid hero crimson)
        else if (mat == 10) { lit_c = vec3(0.36, 0.20, 0.18); dark_c = vec3(0.18, 0.08, 0.14); } // LEATHER
        else if (mat == 11) { lit_c = vec3(1.00, 0.58, 0.16); dark_c = vec3(0.92, 0.22, 0.14); } // BLADE ENERGY CORE
        else                { lit_c = vec3(0.98, 0.96, 0.90); dark_c = vec3(0.64, 0.58, 0.78); } // TRIM / SLEEVES (cream white -> lavender shadow)
    }

    // Crisp anti-aliased Guilty Gear anime eyes, furrowed brows, nose shadow & confident smirk!
    void paint_anime_face(vec2 fuv, float lit_t, bool two_tone, bool clean_n, inout vec3 col) {
        if (fuv.x <= 0.02 || fuv.y <= 0.02) return;
        // Map face UV into centered symmetric coordinates: x in [-1, 1], y in [-1, 1]
        vec2 fp = (fuv - vec2(0.50, 0.52)) * 2.0;
        float px = max(fwidth(fp.x), 0.008);

        // ---- FIERCE ANIME EYES (centered around |x| = 0.34, y = -0.02) ----
        float sx = abs(fp.x);
        vec2 ep = vec2(sx - 0.34, fp.y + 0.02);

        // Upper eyelid arch (sharp angled anime determination: slopes slightly inward toward nose!)
        float arch_top = 0.105 - ep.x * ep.x * 1.45 + ep.x * 0.14;
        float arch_bot = -0.068 + ep.x * ep.x * 0.95 + ep.x * 0.08;

        // Almond sclera mask
        float in_x = smoothstep(0.205, 0.185, abs(ep.x));
        float in_y = smoothstep(arch_top + px, arch_top - px, ep.y)
                   * smoothstep(arch_bot - px, arch_bot + px, ep.y);
        float eye_mask = in_x * in_y;

        if (eye_mask > 0.01) {
            // Subtle upper-lid shadow across top of sclera for authentic anime depth!
            vec3 sclera = mix(vec3(0.99, 0.99, 1.00), vec3(0.76, 0.75, 0.88), smoothstep(arch_top - 0.06, arch_top - 0.01, ep.y));
            vec3 eye_c = sclera;

            // Expressive golden-amber Guilty Gear iris!
            vec2 ip = (ep - vec2(-0.018, 0.005)) / vec2(0.095, 0.095);
            float ir = length(ip);
            float iris_m = smoothstep(1.0 + px * 5.0, 1.0 - px * 5.0, ir);
            if (iris_m > 0.01) {
                vec3 iris_bot = vec3(1.00, 0.72, 0.16);
                vec3 iris_top = vec3(0.56, 0.14, 0.18);
                vec3 iris_c = mix(iris_bot, iris_top, smoothstep(-0.65, 0.65, ip.y));
                // Crisp dark limbal ring around iris edge
                iris_c = mix(iris_c, INK_COL, smoothstep(0.76, 0.94, ir));
                // Dark pupil
                float pup = smoothstep(0.46, 0.36, ir);
                iris_c = mix(iris_c, INK_COL, pup);
                // Bright crisp anime eye catchlights (main top-left glint + secondary bottom-right spark!)
                float g1 = smoothstep(0.32, 0.20, length(ip - vec2(-0.34, 0.36)));
                float g2 = smoothstep(0.18, 0.10, length(ip - vec2(0.34, -0.32)));
                iris_c = mix(iris_c, vec3(1.0), clamp(g1 + g2 * 0.85, 0.0, 1.0));
                eye_c = mix(eye_c, iris_c, iris_m);
            }
            col = mix(col, eye_c, eye_mask);
        }

        // Bold tapered upper anime eyelash + sharp outer wing!
        float lash_d = abs(ep.y - (arch_top + 0.006));
        float lash_w = 0.026 + 0.014 * smoothstep(-0.05, 0.18, ep.x);
        float lash_x = smoothstep(0.24, 0.19, abs(ep.x - 0.015));
        float lash = smoothstep(lash_w + px, lash_w - px, lash_d) * lash_x;
        col = mix(col, INK_COL, lash);

        // Delicate lower lash accent on outer half
        float llash_d = abs(ep.y - (arch_bot - 0.004));
        float llash = smoothstep(0.010 + px, 0.006, llash_d) * smoothstep(0.18, 0.12, abs(ep.x - 0.04));
        col = mix(col, INK_COL, llash * 0.72);

        // Fierce angled anime eyebrows (sloping firmly down toward the nose bridge!)
        float brow_y = 0.215 + ep.x * 0.28 - ep.x * ep.x * 0.45;
        float brow_d = abs(ep.y - brow_y);
        float brow_w = 0.020 * (1.0 - 0.35 * smoothstep(0.05, 0.22, ep.x));
        float brow_x = smoothstep(0.23, 0.18, abs(ep.x));
        float brow = smoothstep(brow_w + px, brow_w - px, brow_d) * brow_x;
        col = mix(col, vec3(0.46, 0.12, 0.14), brow);

        // Classic tiny anime nose-shadow tick (when clean anime shading is active!)
        if (clean_n && two_tone) {
            float nd = length((fp - vec2(0.025, -0.22)) * vec2(2.6, 1.0));
            float nose_tick = smoothstep(0.055 + px, 0.032, nd);
            col = mix(col, vec3(0.76, 0.46, 0.50), nose_tick * 0.80);
        }

        // Confident fighting-game anime smirk!
        float mouth_y = -0.49 + fp.x * 0.13 + fp.x * fp.x * 0.45;
        float mouth_d = abs(fp.y - mouth_y);
        float mouth_x = smoothstep(0.19, 0.12, abs(fp.x - 0.02));
        float mouth = smoothstep(0.015 + px, 0.007, mouth_d) * mouth_x;
        col = mix(col, vec3(0.40, 0.13, 0.19), mouth);
    }

    void main() {
        bool two_tone = u_flags.x > 0.5;
        bool clean_n  = u_flags.y > 0.5;
        float slash_flash = u_flags.w;
        int mat = int(v_mat + 0.5);

        vec3 n_raw = normalize(v_raw_n);
        vec3 n_cln = normalize(v_clean_n);
        vec3 n = clean_n ? n_cln : n_raw;
        vec3 l = normalize(u_light.xyz);
        vec3 v = normalize(u_cam.xyz - v_world_pos);

        float ndotl = dot(n, l);
        float lit_t;
        if (two_tone) {
            // Razor-sharp anti-aliased anime 2-tone cel terminator!
            float fw = clamp(fwidth(ndotl) * 1.15, 0.010, 0.055);
            float thresh = (mat == 0) ? 0.08 : 0.14;
            lit_t = smoothstep(thresh - fw, thresh + fw, ndotl);
        } else {
            // Plain smooth CG Lambert ramp.
            lit_t = clamp((ndotl + 0.28) / 1.22, 0.0, 1.0);
        }

        vec3 lit_c, dark_c;
        anime_palette(mat, lit_c, dark_c);
        vec3 col = mix(dark_c, lit_c, lit_t);

        if (!two_tone) {
            // Plain CG shading dims dark areas toward muddy dark grey-black instead of hue-shifted anime shadows!
            vec3 cg_base = lit_c * (0.24 + 0.76 * lit_t);
            col = mix(col, cg_base, 0.85);
        }

        // ---- ICONIC ANIME HAIR ANGEL-RING SPECULAR HALO ----
        if (mat == 1) {
            vec3 hvec = normalize(l + v);
            float ndoth = dot(n, hvec);
            float halo;
            if (clean_n) {
                // Clean unified Guilty Gear curved angel-ring highlight across the hair crown!
                float band = smoothstep(0.68, 0.74, n.y) * smoothstep(0.92, 0.86, n.y);
                float facing = smoothstep(0.25, 0.55, ndoth);
                halo = band * facing;
            } else {
                // Raw unedited normals scatter messy plastic 3D blinn highlights across individual spikes!
                halo = pow(max(ndoth, 0.0), 18.0) * 1.15;
            }
            if (two_tone) halo = smoothstep(0.32, 0.42, halo);
            col = mix(col, vec3(1.0, 0.92, 0.66), clamp(halo, 0.0, 1.0) * (0.35 + 0.65 * lit_t) * 0.88);
        }

        // ---- GLEAMING ANIME METALLIC SPECULAR ON GREATSWORD, GOLD & GAUNTLETS ----
        if (mat == 4 || mat == 8 || mat == 5) {
            vec3 hvec = normalize(l + v);
            float sp = dot(n, hvec);
            float glint = two_tone ? smoothstep(0.84, 0.88, sp) : pow(max(sp, 0.0), 26.0);
            vec3 spec_col = (mat == 8) ? vec3(1.0, 0.97, 0.82) : vec3(1.0, 0.99, 1.0);
            col = mix(col, spec_col, clamp(glint, 0.0, 1.0) * (mat == 5 ? 0.55 : 0.90));
        }

        // ---- GLOWING FIERY ENERGY CORE INLAID ON THE GREATSWORD ----
        if (mat == 11) {
            float pulse = 0.75 + 0.25 * slash_flash;
            col = mix(vec3(1.0, 0.42, 0.12), vec3(1.0, 0.94, 0.62), pulse * (0.55 + 0.45 * lit_t));
        }

        // ---- DRAMATIC GUILTY GEAR RIM BACKLIGHT (pops fighter off the twilight stage!) ----
        float ndotv = clamp(dot(n_raw, v), 0.0, 1.0);
        if (two_tone && mat != 0) {
            float rim_raw = pow(max(1.0 - ndotv, 0.0), 2.5) * smoothstep(-0.35, 0.45, dot(n_raw, l) + 0.35);
            float rim = smoothstep(0.32, 0.42, rim_raw);
            col += mix(vec3(0.36, 0.22, 0.50), vec3(0.62, 0.32, 0.26), slash_flash) * rim * 0.85;
        }

        // ---- PAINT CRISP ANIME FACE FEATURES ONTO HEAD FRONT ----
        float h=v_bind.y;
        float x=abs(v_bind.x);
        vec3 gold=mix(vec3(.63,.27,.12),vec3(1.,.81,.32),lit_t);
        if(mat==2) {
            float trim=abs(h+.58+.34*(x-.27));
            if(trim<.055 || abs(h-.29+.52*x)<.014) col=INK_COL;
            if(trim<.021 || abs(h-.28+.52*x)<.007) col=gold;
            if(h>.56 && x>.33)col=mix(col,gold,.46);
        }
        if(mat==2 && h<.0) {
            col=mix(vec3(.045,.04,.16),vec3(.11,.29,.45),lit_t);
            if(fract(h*4.3+x*2.)<.08)col*=.64;
        }
        if(mat==9) {
            float wind=sin(v_bind.x*8.+h*38.);
            if(wind>.62)col*=vec3(1.05,.48,.65);
            if(v_bind.x< -1.11 && fract(v_bind.x*10.+h*4.)<.23)col=gold;
        }
        if(mat==6 && h<-.46) {
            col=mix(vec3(.062,.04,.13),vec3(.25,.12,.17),lit_t);
            if(h<-.98 || abs(h+.52)<.02)col=INK_COL;
            if(abs(h+.64)<.026 || abs(h+.9)<.016)col=gold;
        }
        if(mat==4){
            float line=abs(x-.076);
            if(line<.018)col=vec3(.065,.05,.17);
            if(line<.007)col=gold;
            if(x>.124)col=vec3(1.,.95,.79);
        }
        if(mat==5 && h>0. && h<.3 && fract(h*14.)<.24)col*=.55;
        if(mat==1)col*=mix(vec3(.83,.23,.47),vec3(1.,1.,.97),smoothstep(.86,1.28,h));
        if(two_tone && mat!=0)col+=vec3(.95,.42,.13)*smoothstep(.42,.75,-n_raw.x)*smoothstep(.2,.8,1.-ndotv);
        if (mat == 0) {
            paint_anime_face(v_uv, lit_t, two_tone, clean_n, col);
        }

        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

// ---- PASS 1D: Dynamic 3D Cel-Shaded Anime Slash Smear Arc (sweeps along the EXACT blade path!) ----
let SLASH_VS = embed_shader("vert", """
    #version 450
    layout(set = 1, binding = 0) uniform SlashUniforms {
        mat4 u_vp;
        vec4 u_arc;   // a_start, a_end, alpha, two_tone
        vec4 u_pivot; // pivot xyz (world space center of swing), radius_in
        vec4 u_plane; // plane_z_tilt, radius_out, slash_yaw, 0
    };

    layout(location = 0) out vec2 v_suv; // x: 0 (tail) -> 1 (leading blade edge), y: 0 (inner) -> 1 (outer tip)

    void main() {
        int q = gl_VertexIndex / 6;
        int c = gl_VertexIndex % 6;
        // 2 triangles per quad: (0,0),(1,0),(1,1), (0,0),(1,1),(0,1)
        int du = (c == 1 || c == 2 || c == 4) ? 1 : 0;
        int dv = (c == 2 || c == 4 || c == 5) ? 1 : 0;

        float u = float(q + du) / 64.0;
        float v = float(dv);

        float ang = mix(u_arc.x, u_arc.y, u);
        // Taper ribbon width gracefully toward tail so it forms a razor-sharp anime crescent!
        float taper = pow(clamp(u, 0.0, 1.0), 0.52);
        float r_in  = mix(u_plane.y - 0.10, u_pivot.w, taper);
        float r_out = u_plane.y + 0.14 * sin(u * 3.14159);
        float rad = mix(r_in, r_out, v);

        // Local swing plane matches the sword's diagonal overhead-to-low-left cleave!
        vec3 loc = vec3(sin(ang) * rad, cos(ang) * rad, 0.0);
        // Tilt the slash plane slightly forward toward camera like the blade path.
        float cy = cos(u_plane.z);
        float sy = sin(u_plane.z);
        vec3 tilted = vec3(loc.x * cy - loc.z * sy, loc.y, loc.x * sy + loc.z * cy + 0.18 * sin(u * 3.14159));
        vec3 wp = u_pivot.xyz + tilted;

        v_suv = vec2(u, v);
        gl_Position = u_vp * vec4(wp, 1.0);
    }
    """);

let SLASH_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 v_suv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform SlashFrag {
        vec4 u_sf; // alpha, two_tone, outline_on, 0
    };

    void main() {
        float alpha_g = u_sf.x;
        bool two_tone = u_sf.y > 0.5;
        bool outline  = u_sf.z > 0.5;
        if (alpha_g <= 0.01) discard;

        float u = v_suv.x; // 0 tail .. 1 leading blade edge
        float v = v_suv.y; // 0 inner .. 1 outer tip

        // Dynamic anime speed-streak carving inside the slash crescent!
        float streak = sin(v * 20.0 + u * 5.0) * 0.09 + sin(v * 38.0 - u * 3.0) * 0.04;
        float tail_fade = smoothstep(0.0, 0.34, u + streak * 0.85);
        float edge_v = smoothstep(0.0, 0.06, v) * smoothstep(1.0, 0.95, v);
        float shape = tail_fade * edge_v;
        float intensity = clamp(u * 0.84 + v * 0.46 + streak, 0.0, 1.0);

        vec3 col;
        float a;
        if (two_tone) {
            // Iconic Guilty Gear 3-band cel-shaded fiery anime slash smear with crisp thin ink rim!
            if (intensity > 0.78) {
                col = vec3(1.00, 0.98, 0.86); // blazing white-gold core
            } else if (intensity > 0.48) {
                col = vec3(1.00, 0.54, 0.16); // fiery orange-gold midband
            } else {
                col = vec3(0.90, 0.14, 0.28); // vivid Guilty Gear crimson trail
            }
            // Crisp razor-thin anime ink edge along outer & inner crescent rim (never thicker than hero lineart!)
            if (outline && u > 0.14 && (v > 0.945 || (v < 0.055 && u > 0.28))) {
                col = vec3(0.07, 0.03, 0.13);
            }
            a = smoothstep(0.18, 0.26, shape) * alpha_g * 0.94;
        } else {
            // Smooth translucent CG energy swoosh when Hard Two-Tone is OFF.
            col = mix(vec3(0.85, 0.18, 0.28), vec3(1.0, 0.92, 0.70), intensity);
            a = shape * pow(u, 0.80) * alpha_g * 0.72;
        }
        if (a < 0.02) discard;
        color = vec4(col, a);
    }
    """);

// ---- PASS 2: 2x SSAA Downsample Blit (1920x1200 -> 960x600 silky-smooth anime anti-aliasing!) ----
let BLIT_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D u_ssaa;

    void main() {
        // At exactly 2x, each sample lies at the centre of four source
        // texels. Linear filtering averages those four samples in hardware.
        color = texture(u_ssaa, uv);
    }
    """);

struct BgParams {
    u_bg: float4,
}

struct VertUniforms {
    u_vp: gfx::mat4,
    u_eye: float4,
    u_bones: gfx::mat4[16],
}

struct FragUniforms {
    u_flags: float4,
    u_light: float4,
    u_cam: float4,
}

struct SlashUniforms {
    u_vp: gfx::mat4,
    u_arc: float4,
    u_pivot: float4,
    u_plane: float4,
}

struct SlashFrag {
    u_sf: float4,
}

// The host keeps the last WebGL frame. Reuse it for held cels unless the
// viewer moves the light or switches a rendering option.
var last_pose = -1.0;
var last_x = -1.0;
var last_y = -1.0;
var last_flags = -1;
var built = false;
var stage_loaded = false;
var distance_tex = gfx::Texture { 0 };
var mesh_loaded = false;
var mesh_tex = gfx::Texture { 0 };
var ssaa_color = gfx::Texture { 0 };
var ssaa_depth = gfx::Texture { 0 };
var samp_nearest = gfx::Sampler { 0 };
var samp_linear = gfx::Sampler { 0 };
var bg_pipe = gfx::Pipeline { 0 };
var hull_pipe = gfx::Pipeline { 0 };
var char_pipe = gfx::Pipeline { 0 };
var slash_pipe = gfx::Pipeline { 0 };
var blit_pipe = gfx::Pipeline { 0 };

// ---- 3D Vector & Matrix Helpers for Analytical 2-Bone IK & Skeletal Posing ----
struct V3 { x: f64, y: f64, z: f64 }

fn v_add(a: V3, b: V3) -> V3 { return V3 { a.x + b.x, a.y + b.y, a.z + b.z }; }
fn v_sub(a: V3, b: V3) -> V3 { return V3 { a.x - b.x, a.y - b.y, a.z - b.z }; }
fn v_mul(a: V3, s: f64) -> V3 { return V3 { a.x * s, a.y * s, a.z * s }; }
fn v_dot(a: V3, b: V3) -> f64 { return a.x * b.x + a.y * b.y + a.z * b.z; }
fn v_cross(a: V3, b: V3) -> V3 {
    return V3 { a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x };
}
fn v_len(a: V3) -> f64 { return sqrt(max(1e-12, v_dot(a, a))); }
fn v_norm(a: V3) -> V3 {
    let l = v_len(a);
    return V3 { a.x / l, a.y / l, a.z / l };
}

fn m_tr(x: f64, y: f64, z: f64) -> gfx::mat4 {
    return gfx::translate(float3 { x as f32, y as f32, z as f32 });
}
fn m_rx(a: f64) -> gfx::mat4 { return gfx::rotate(float3 { 1.0, 0.0, 0.0 }, a as f32); }
fn m_ry(a: f64) -> gfx::mat4 { return gfx::rotate(float3 { 0.0, 1.0, 0.0 }, a as f32); }
fn m_rz(a: f64) -> gfx::mat4 { return gfx::rotate(float3 { 0.0, 0.0, 1.0 }, a as f32); }

fn m_pt(m: gfx::mat4, p: V3) -> V3 {
    let r = gfx::mul(m, float4 { p.x as f32, p.y as f32, p.z as f32, 1.0 });
    return V3 { r.x as f64, r.y as f64, r.z as f64 };
}

fn m_dir(m: gfx::mat4, d: V3) -> V3 {
    let r = gfx::mul(m, float4 { d.x as f32, d.y as f32, d.z as f32, 0.0 });
    return v_norm(V3 { r.x as f64, r.y as f64, r.z as f64 });
}

// Build a clean right-handed rotation matrix from orthonormal basis axes (bx, by, bz)
// placed at world translation `pos`.
fn m_basis(bx: V3, by: V3, bz: V3, pos: V3) -> gfx::mat4 {
    return gfx::mat4 {
        float4 { bx.x as f32, bx.y as f32, bx.z as f32, 0.0 },
        float4 { by.x as f32, by.y as f32, by.z as f32, 0.0 },
        float4 { bz.x as f32, bz.y as f32, bz.z as f32, 0.0 },
        float4 { pos.x as f32, pos.y as f32, pos.z as f32, 1.0 },
    };
}

// Build a limb bone matrix mapping bind segment (along -Y from `bind_p`) onto world segment `a -> b`!
fn make_limb_skin(a: V3, b: V3, pole_hint: V3, bind_p: V3) -> gfx::mat4 {
    let neg_y = v_norm(v_sub(b, a));
    let by = v_mul(neg_y, -1.0);
    // Project pole_hint perpendicular to limb axis for stable twist-free elbow orientation.
    let perp = v_sub(pole_hint, v_mul(by, v_dot(pole_hint, by)));
    let bx = if v_dot(perp, perp) > 1e-6 { v_norm(perp) } else { V3 { 1.0, 0.0, 0.0 } };
    let bz = v_norm(v_cross(bx, by));
    let bx2 = v_norm(v_cross(by, bz));
    let rot_tr = m_basis(bx2, by, bz, a);
    return gfx::mul(rot_tr, m_tr(-bind_p.x, -bind_p.y, -bind_p.z));
}

// Analytical Law-of-Cosines 2-bone IK solver: returns posed elbow position E!
fn solve_ik_elbow(shoulder: V3, target: V3, l1: f64, l2: f64, pole_dir: V3) -> V3 {
    let diff = v_sub(target, shoulder);
    let raw_d = v_len(diff);
    let d = clamp(raw_d, abs(l1 - l2) + 0.04, (l1 + l2) * 0.985);
    let fwd = v_norm(diff);
    let cos_a = clamp((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -0.99, 0.99);
    let sin_a = sqrt(max(0.0, 1.0 - cos_a * cos_a));
    // Orthogonal pole vector
    let p_perp = v_sub(pole_dir, v_mul(fwd, v_dot(pole_dir, fwd)));
    let bend_dir = if v_dot(p_perp, p_perp) > 1e-6 { v_norm(p_perp) } else { V3 { 0.0, -1.0, 0.0 } };
    return v_add(shoulder, v_add(v_mul(fwd, l1 * cos_a), v_mul(bend_dir, l1 * sin_a)));
}

fn ease_s(t: f64) -> f64 {
    let u = clamp(t, 0.0, 1.0);
    return u * u * (3.0 - 2.0 * u);
}

fn ease_out(t: f64) -> f64 {
    let u = clamp(t, 0.0, 1.0);
    return 1.0 - (1.0 - u) * (1.0 - u) * (1.0 - u);
}

fn ease_in(t: f64) -> f64 {
    let u = clamp(t, 0.0, 1.0);
    return u * u;
}

// ---- FULL-BODY GUILTY GEAR OVERHEAD-TO-DIAGONAL SWORD SWING CHOREOGRAPHY (2.0s cycle) ----
// Returns sword swing angle `th` (radians from straight UP = 0, positive = right/back windup, negative = left/low cleave!):
//   0.00..0.64: Coiled windup hoisting greatsword high over right shoulder (th: +0.55 -> +1.18)
//   0.64..0.88: BLAZING DIAGONAL CLEAVE sweeping huge 185-deg arc across viewport (th: +1.18 -> -2.02)
//   0.88..1.38: Heroic impact follow-through hold! (th: -2.02 -> -2.14, subtle weight settle)
//   1.38..2.00: Snappy recovery back into heroic fighting guard! (th: -2.14 -> +0.55)
fn swing_angle(ph: f64) -> f64 {
    if ph < 0.64 { return 0.55 + 0.63 * ease_s(ph / 0.64); }
    if ph < 0.88 { return 1.18 - 3.20 * ease_out((ph - 0.64) / 0.24); }
    if ph < 1.38 { return -2.02 - 0.12 * ease_s((ph - 0.88) / 0.50); }
    return -2.14 + 2.69 * ease_s((ph - 1.38) / 0.62);
}

fn ensure_resources() {
    if built { return; }
    built = true;

    distance_tex = gfx::texture2d(960,600);
    mesh_tex = gfx::texture2d(MESH_W, MESH_H);
    ssaa_color = gfx::texture2d(SS_W, SS_H, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
    ssaa_depth = gfx::depth_target(SS_W, SS_H);
    samp_nearest = gfx::sampler(gfx::NEAREST, gfx::CLAMP);
    samp_linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);

    bg_pipe = gfx::pipeline(SCREEN_VS, BG_FS, gfx::PipelineDesc {
        depth_test: false,
        depth_write: false,
        ..
    });
    hull_pipe = gfx::pipeline(CHAR_VS, HULL_FS, gfx::PipelineDesc {
        cull: gfx::CULL_FRONT,
        depth_test: true,
        depth_write: true,
        depth_compare: gfx::COMPARE_LESS,
        ..
    });
    char_pipe = gfx::pipeline(CHAR_VS, CHAR_FS, gfx::PipelineDesc {
        cull: gfx::CULL_BACK,
        depth_test: true,
        depth_write: true,
        depth_compare: gfx::COMPARE_LESS,
        ..
    });
    slash_pipe = gfx::pipeline(SLASH_VS, SLASH_FS, gfx::PipelineDesc {
        cull: gfx::CULL_NONE,
        depth_test: true,
        depth_write: false,
        depth_compare: gfx::COMPARE_LESS,
        blend: gfx::BLEND_ALPHA,
        ..
    });
    blit_pipe = gfx::pipeline(SCREEN_VS, BLIT_FS, gfx::PipelineDesc {
        depth_test: false,
        depth_write: false,
        ..
    });

    if hull_pipe.id == 0 || char_pipe.id == 0 || slash_pipe.id == 0 || blit_pipe.id == 0 {
        gpu_complain();
    }
}

export "anime-3d" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    ensure_resources();
    if !mesh_loaded {
        mesh_loaded = gpu_upload_art(mesh_tex.id, "meshes/anime-fighter.png");
    }

    if !stage_loaded { stage_loaded = gpu_upload_art(distance_tex.id, "bg/belfry.webp"); }
    if !stage_loaded || !mesh_loaded { return; }
    let two_tone = toggle("tone");
    let tidy = toggle("normals");
    let outline = toggle("outline");
    let hold = toggle("hold");

    // Sample all the joints on the same nine-pose clock, or interpolate continuously.
    let pt = if hold { floor(time * 9.0) / 9.0 } else { time };
    let x = if hover { px } else { -1.0 };
    let y = if hover { py } else { -1.0 };
    let flags = (if two_tone { 1 } else { 0 }) + (if tidy { 2 } else { 0 }) + (if outline { 4 } else { 0 });
    if pt == last_pose && x == last_x && y == last_y && flags == last_flags {
        gpu_present();
        return;
    }
    last_pose = pt;
    last_x = x;
    last_y = y;
    last_flags = flags;
    let ph = pt - floor(pt / 2.0) * 2.0;

    let th = swing_angle(ph);
    // Strike progress [0..1] for full-body weight transfer (windup=-1 -> cleave=+1 -> guard=0)
    var strike = 0.0;
    if ph < 0.64 {
        strike = -ease_s(ph / 0.64);
    } else if ph < 0.88 {
        strike = -1.0 + 2.0 * ease_out((ph - 0.64) / 0.24);
    } else if ph < 1.38 {
        strike = 1.0 - 0.08 * ease_s((ph - 0.88) / 0.50);
    } else {
        strike = 0.92 * (1.0 - ease_s((ph - 1.38) / 0.62));
    }

    // Blazing anime slash smear intensity during the fast cutting frames!
    let slash_alpha = if ph >= 0.64 && ph <= 1.04 {
        sin(clamp((ph - 0.64) / 0.40, 0.0, 1.0) * PI)
    } else {
        0.0
    };

    // ---- HEROIC FULL-BODY SKELETAL POSING (15 bones!) ----
    let crouch = -0.05 - 0.07 * abs(strike) + 0.015 * sin(pt * 3.0);
    let lunge_x = -0.21 * strike;
    let lunge_z = 0.08 * max(0.0, strike);
    let root_yaw = 0.09 - 0.34 * strike + 0.06 * sin(pt * 0.9);
    let root_pitch = 0.04 + 0.07 * strike;

    let m_root = gfx::mul(
        gfx::mul(m_tr(lunge_x, crouch, lunge_z), m_ry(root_yaw)),
        m_rx(root_pitch),
    );

    // Torso twists strongly into the windup and whips powerfully through the diagonal strike!
    let torso_yaw = -0.46 * strike;
    let torso_pitch = -0.04 * min(0.0, strike) + 0.14 * max(0.0, strike);
    let torso_roll = 0.23 * strike;
    let m_torso = gfx::mul(
        m_root,
        gfx::mul(
            m_tr(0.0, 0.10, 0.0),
            gfx::mul(
                m_ry(torso_yaw),
                gfx::mul(
                    m_rx(torso_pitch),
                    gfx::mul(m_rz(torso_roll), m_tr(0.0, -0.10, 0.0)),
                ),
            ),
        ),
    );

    // Head stays fiercely locked toward opponent/camera while shoulders coil beneath!
    let head_yaw = -0.55 * torso_yaw - 0.15 * root_yaw;
    let head_pitch = -0.06 - 0.06 * max(0.0, strike);
    let m_head = gfx::mul(
        m_torso,
        gfx::mul(
            m_tr(0.0, 0.88, 0.0),
            gfx::mul(m_ry(head_yaw), gfx::mul(m_rx(head_pitch), m_tr(0.0, -0.88, 0.0))),
        ),
    );

    // Streaming spiky back hair locks whipping dynamically with wind & slash inertia!
    let hair_wave = 0.14 * sin(pt * 5.8) - 0.24 * strike;
    let hair_lift = 0.10 * cos(pt * 5.2) + 0.16 * slash_alpha;
    let m_hair = gfx::mul(
        m_head,
        gfx::mul(
            m_tr(0.0, 1.06, -0.10),
            gfx::mul(m_ry(hair_wave), gfx::mul(m_rx(hair_lift), m_tr(0.0, -1.06, 0.10))),
        ),
    );

    // Flowing crimson hero scarf (2-stage lagging wave motion so held poses pop immediately!)
    let sc1_z = 0.18 * sin(pt * 6.2) - 0.40 * slash_alpha;
    let sc1_y = 0.16 * cos(pt * 4.5) + 0.22 * strike;
    let m_scarf1 = gfx::mul(
        m_torso,
        gfx::mul(
            m_tr(-0.14, 0.78, -0.08),
            gfx::mul(m_ry(sc1_y), gfx::mul(m_rz(sc1_z), m_tr(0.14, -0.78, 0.08))),
        ),
    );
    let sc2_z = 0.26 * sin(pt * 6.2 - 1.2) + 0.18 * slash_alpha;
    let sc2_y = 0.20 * cos(pt * 4.5 - 1.0);
    let m_scarf2 = gfx::mul(
        m_scarf1,
        gfx::mul(
            m_tr(-0.62, 0.64, -0.24),
            gfx::mul(m_ry(sc2_y), gfx::mul(m_rz(sc2_z), m_tr(0.62, -0.64, 0.24))),
        ),
    );

    // Billowing split coat tails flaring dynamically behind hips (broad cloth face visible)!
    let ct_flare = 0.14 * sin(pt * 4.8) + 0.24 * slash_alpha + 0.10 * abs(strike);
    let m_coat_l = gfx::mul(
        m_root,
        gfx::mul(
            m_tr(-0.20, 0.05, -0.06),
            gfx::mul(
                m_ry(0.32),
                gfx::mul(m_rx(ct_flare), gfx::mul(m_rz(-0.07 - 0.06 * slash_alpha), m_tr(0.20, -0.05, 0.06))),
            ),
        ),
    );
    let m_coat_r = gfx::mul(
        m_root,
        gfx::mul(
            m_tr(0.20, 0.05, -0.06),
            gfx::mul(
                m_ry(-0.32),
                gfx::mul(m_rx(ct_flare * 0.9), gfx::mul(m_rz(0.07 + 0.06 * slash_alpha), m_tr(-0.20, -0.05, 0.06))),
            ),
        ),
    );

    // Athletic planted fighting-stance legs compensating for pelvis pitch!
    let m_leg_l = gfx::mul(
        m_root,
        gfx::mul(
            m_tr(-0.17, -0.02, 0.0),
            gfx::mul(m_rx(-root_pitch * 0.6 - 0.08), gfx::mul(m_rz(-0.08), m_tr(0.17, 0.02, 0.0))),
        ),
    );
    let m_leg_r = gfx::mul(
        m_root,
        gfx::mul(
            m_tr(0.17, -0.02, 0.0),
            gfx::mul(m_rx(-root_pitch * 0.6 + 0.06), gfx::mul(m_rz(0.08), m_tr(-0.17, 0.02, 0.0))),
        ),
    );

    // ---- MASSIVE GUILTY GEAR GREATSWORD TRAJECTORY & BASIS ----
    // Sweeps in a dramatic diagonal overhead-to-low-left plane cleanly in front of the fighter!
    let swing_piv = m_pt(m_root, V3 { 0.04, 0.56, 0.44 });
    let grip_rad = 0.36;
    let slash_yaw = 0.24; // slight dramatic 3D plane tilt toward camera
    let cy = cos(slash_yaw);
    let sy = sin(slash_yaw);

    // Blade direction & grip point in world space (blade extends along `bdir`, grip orbits `swing_piv`)
    let loc_dir = V3 { sin(th), cos(th), 0.0 };
    let bdir = v_norm(V3 {
        loc_dir.x * cy - loc_dir.z * sy,
        loc_dir.y,
        loc_dir.x * sy + loc_dir.z * cy + 0.16 * cos(th * 0.6),
    });
    let grip_pos = V3 {
        swing_piv.x + bdir.x * grip_rad + 0.05 * (1.0 - strike),
        swing_piv.y + bdir.y * grip_rad - 0.04,
        swing_piv.z + bdir.z * grip_rad + 0.12 * sin(max(0.0, 1.0 - abs(th * 0.5))),
    };

    // Orthonormal sword frame: +Y along blade `bdir`, +Z facing mostly toward camera so wide bevel gleams!
    let cam_hint = v_norm(V3 { 0.18, 0.10, 1.0 });
    let s_side = v_norm(v_cross(bdir, cam_hint));
    let s_flat = v_norm(v_cross(s_side, bdir));
    let m_sword = m_basis(s_side, bdir, s_flat, grip_pos);

    // ---- EXACT ANALYTICAL 2-BONE ARM IK (locks BOTH armored gauntlets onto the greatsword hilt!) ----
    let sh_r = m_pt(m_torso, V3 { 0.34, 0.72, 0.0 });
    let sh_l = m_pt(m_torso, V3 { -0.34, 0.72, 0.0 });
    let hand_r = v_add(grip_pos, v_mul(bdir, 0.05));
    let hand_l = v_add(grip_pos, v_mul(bdir, -0.22));

    let pole_r = m_dir(m_torso, V3 { 0.85, -0.50, -0.32 });
    let pole_l = m_dir(m_torso, V3 { -0.85, -0.50, -0.32 });

    let el_r = solve_ik_elbow(sh_r, hand_r, 0.38, 0.39, pole_r);
    let el_l = solve_ik_elbow(sh_l, hand_l, 0.38, 0.39, pole_l);

    let m_ua_r = make_limb_skin(sh_r, el_r, pole_r, V3 { 0.34, 0.72, 0.0 });
    let m_fa_r = make_limb_skin(el_r, hand_r, pole_r, V3 { 0.34, 0.34, 0.0 });
    let m_ua_l = make_limb_skin(sh_l, el_l, pole_l, V3 { -0.34, 0.72, 0.0 });
    let m_fa_l = make_limb_skin(el_l, hand_l, pole_l, V3 { -0.34, 0.34, 0.0 });

    // A shallow arc keeps both feet in frame.
    let cam_pos = float3 { (0.24*sin(pt*1.4)) as f32, 0.36, 5.09 };
    let cam_tgt = float3 { 0.0, 0.16, 0.0 };
    let view = gfx::look_at(cam_pos, cam_tgt, float3 { 0.0, 1.0, 0.0 });
    let proj = gfx::perspective((37.0 * PI / 180.0) as f32, (960.0 / 600.0) as f32, 0.25, 25.0);
    let vp = gfx::mul(proj, view);

    // Interactive pointer-driven key light direction!
    let lx0 = if hover { (px / 160.0 - 0.5) * 1.95 } else { -0.68 + 0.52 * sin(pt * 0.75) };
    let ly0 = if hover { (0.5 - py / 100.0) * 1.85 + 0.22 } else { 0.58 };
    let lz0 = 0.62;
    let llen = max(0.0001, hypot(hypot(lx0, ly0), lz0));
    let ldir = float4 { (lx0 / llen) as f32, (ly0 / llen) as f32, (lz0 / llen) as f32, 0.0 };

    var bones = [gfx::mat4_identity; 16];
    bones[0] = m_root;
    bones[1] = m_torso;
    bones[2] = m_head;
    bones[3] = m_hair;
    bones[4] = m_scarf1;
    bones[5] = m_scarf2;
    bones[6] = m_coat_l;
    bones[7] = m_coat_r;
    bones[8] = m_ua_r;
    bones[9] = m_fa_r;
    bones[10] = m_ua_l;
    bones[11] = m_fa_l;
    bones[12] = m_leg_l;
    bones[13] = m_leg_r;
    bones[14] = m_sword;

    // ---- PASS 1: Render 2x Supersampled Scene (1920x1200 Color + Depth) ----
    gfx::begin_pass(ssaa_color, ssaa_depth, float4 { 0.08, 0.05, 0.18, 1.0 });

    // The distant belfry and perspective floor share the same supersampled target.
    gfx::bind(bg_pipe);
    gfx::bind_texture(gfx::FRAGMENT,0,distance_tex,samp_linear);
    gfx::uniforms(gfx::FRAGMENT, 0, BgParams {
        float4 { pt as f32, slash_alpha as f32, root_yaw as f32, if two_tone { 1.0 } else { 0.0 } },
    });
    gfx::draw(3);

    if mesh_loaded {
        // 1B. TRUE INVERTED-HULL OUTLINE PASS (CULL_FRONT, inflated along welded smooth hull normals!)
        if outline {
            gfx::bind(hull_pipe);
            gfx::bind_texture(gfx::VERTEX, 0, mesh_tex, samp_nearest);
            gfx::uniforms(gfx::VERTEX, 0, VertUniforms {
                vp,
                float4 { cam_pos.x, cam_pos.y, cam_pos.z, 0.017 },
                bones,
            });
            gfx::draw(NUM_VERTS);
        }

        // 1C. HERO 3D ANIME FIGHTER SHADING PASS (CULL_BACK, two-tone cel + clean/raw normals + anime face!)
        gfx::bind(char_pipe);
        gfx::bind_texture(gfx::VERTEX, 0, mesh_tex, samp_nearest);
        gfx::uniforms(gfx::VERTEX, 0, VertUniforms {
            vp,
            float4 { cam_pos.x, cam_pos.y, cam_pos.z, 0.0 },
            bones,
        });
        gfx::uniforms(gfx::FRAGMENT, 0, FragUniforms {
            float4 {
                if two_tone { 1.0 } else { 0.0 },
                if tidy { 1.0 } else { 0.0 },
                if outline { 1.0 } else { 0.0 },
                slash_alpha as f32,
            },
            ldir,
            float4 { cam_pos.x, cam_pos.y, cam_pos.z, 0.0 },
        });
        gfx::draw(NUM_VERTS);

        // 1D. BLAZING 3D CEL-SHADED ANIME SLASH SMEAR ARC (during the fast cleave frames!)
        if slash_alpha > 0.02 {
            let tail_ph = max(0.64, ph - 0.18);
            let ang_tail = swing_angle(tail_ph);
            let ang_head = th;
            gfx::bind(slash_pipe);
            gfx::uniforms(gfx::VERTEX, 0, SlashUniforms {
                vp,
                float4 { ang_tail as f32, ang_head as f32, slash_alpha as f32, if two_tone { 1.0 } else { 0.0 } },
                float4 { swing_piv.x as f32, swing_piv.y as f32, (swing_piv.z + 0.08) as f32, 0.52 },
                float4 { 0.0, 1.96, slash_yaw as f32, 0.0 },
            });
            gfx::uniforms(gfx::FRAGMENT, 0, SlashFrag {
                float4 {
                    slash_alpha as f32,
                    if two_tone { 1.0 } else { 0.0 },
                    if outline { 1.0 } else { 0.0 },
                    0.0,
                },
            });
            gfx::draw(SLASH_VERTS);
        }
    }

    gfx::end_pass();

    // ---- PASS 2: 2x SSAA Downsample Blit to 960x600 Screen ----
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(blit_pipe);
    gfx::bind_texture(gfx::FRAGMENT, 0, ssaa_color, samp_linear);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
