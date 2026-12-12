namespace pixelated_3d_lesson;
import stage;
import sunspire;
import math;
import std;
import vec;
import gfx;

// The character is rasterised twice. The landscape stays at the same
// resolution on both sides to isolate what happens to the moving sprite.
let COMPARE = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D city;
    layout(set=2,binding=1) uniform sampler2D model;
    layout(set=2,binding=2) uniform sampler2D sprite;
    layout(set=3,binding=0) uniform Shot {vec4 grid;vec4 motion;vec4 feet[2];};

    float hash(vec2 p){
        vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);
        return fract((q.x+q.y)*q.z);
    }
    vec3 bridge(vec2 p,float t){
        float drift=.05+.042*t;
        vec3 c=texture(city,vec2(drift+.56*p.x,.069+p.y*1.073)).rgb;
        if(p.y<.787){
            // Seeds of light rising on the updraft.
            vec2 mote=p*vec2(5.,6.)+vec2(t*.7,t*.45);
            vec2 d=fract(mote)-.18-hash(floor(mote))*.65;
            c+=vec3(0.95,0.50,0.23)*exp(-dot(d,d)*730.)*.69;
            return c;
        }
        // Slabs on the aqueduct. Project the paving lines towards the horizon.
        float y=p.y-.787;
        vec2 stone=vec2((p.x-.5)*3.1/(1.+y*4.5)+motion.x,y*18.);
        stone.x+=floor(stone.y)*.45;
        vec2 joint=min(fract(stone),1.-fract(stone));
        float grit=hash(floor(mod(stone,32.)*vec2(54.,28.)));
        float value=hash(mod(floor(stone),32.))+.12*grit;
        float crack=1.-smoothstep(0.0,0.017,min(joint.x,joint.y*.45));
        c=mix(vec3(0.215,0.204,0.374),vec3(0.49,0.417,0.533),value*.67);
        c+=vec3(0.24,0.12,0.08)*exp(-y*14.);
        c+=vec3(0.29,0.18,0.13)*(1.-smoothstep(0.01,0.06,fract(stone.y)));
        c*=1.-crack*.62;
        if(y<.006)c=vec3(0.99,0.733,0.49);
        if(y>.118 && y<.13)c=vec3(.11,.087,.19);
        if(y>.13){
            c=vec3(0.087,0.071,0.175)+vec3(0.085,0.075,0.132)*value;
            if(y<.14)c+=vec3(0.30,0.205,0.18);
            if(y<.135)c+=vec3(0.37,0.22,0.11);
        }
        vec2 shadow=(p-vec2(0.5+.086*motion.y,0.863))*vec2(3.2,29.);
        c*=1.-.72*exp(-dot(shadow,shadow))*(0.88+.12*motion.z);
        for(int i=0;i<2;i++){
            vec2 off=(p-feet[i].xy)*vec2(11.,85.);
            c*=1.-.53*exp(-dot(off,off)-12.*max(0.,feet[i].z));
        }
        return c;
    }
    void main(){
        vec2 p=vec2(fract(uv.x*2.),uv.y);
        vec3 bg=bridge(p,grid.w);
        vec4 fox;
        float outer=0.;
        if(uv.x<.5){
            fox=texture(model,p);
            vec2 d=vec2(1.35)/vec2(textureSize(model,0));
            outer=max(texture(model,p+vec2(d.x,0.)).a,texture(model,p-vec2(d.x,0.)).a);
            outer=max(outer,max(texture(model,p+vec2(0.,d.y)).a,texture(model,p-vec2(0.,d.y)).a));
        }else{
            // The meaningful part of the small texture ends at grid.xy.
            // Clamp at texel centres so the linear filter cannot bleed over.
            vec2 q=clamp(p*grid.xy,vec2(.5),grid.xy-.5);
            vec2 size=vec2(textureSize(sprite,0));
            fox=texture(sprite,q/size);
            for(int i=0;i<4;i++){
                vec2 off=i<2?vec2(2*i-1,0):vec2(0,2*i-5);
                outer=max(outer,texture(sprite,(q+off)/size).a);
            }
        }
        vec3 border=mix(bg,vec3(0.088,0.037,0.164),outer*(uv.x<.5?0.7:0.90));
        // Transparent texels contain black, so filtered RGB is premultiplied.
        color=vec4(fox.rgb+border*(1.-fox.a),1.);
    }
    """);

var large = sunspire::empty;
var small = sunspire::empty;
var city = gfx::Texture { 0 };
var display = gfx::Pipeline { 0 };
var ready = false;

export "pixelated-3d" fn draw(time:f64,dt:f64,px:f64,py:f64,hover:bool) {
    if !gpu_ready(1440,900) || !sunspire::load() { return; }
    if city.id==0 {
        city=gfx::texture2d(1536,1024);
        large=sunspire::target(960,1200);
        small=sunspire::target(128,160);
        display=screen_shader(COMPARE);
    }
    if !ready { ready=gpu_upload_art(city.id,"bg/sunspire.webp"); }
    if !ready { return; }
    let t=time%12.8;
    let phase=t*2*PI/12.8;
    let angle=if hover { (px-80)*PI/80 } else { 1.03+0.37*sin(phase) };
    let rows=clamp(round(number_control("rows",80)),24,160) as i64;
    let cols=(rows*4+2)/5;

    sunspire::pose(t,angle);
    sunspire::draw_pose(large,960,1200,false);
    sunspire::draw_pose(small,cols,rows,toggle("toon"));

    let smooth=toggle("smooth");
    let grid=float4 { cols as f32,rows as f32,0,sin(phase) as f32 };
    // The bridge travels thirty-two slabs in one camera loop.
    let road=if hover { t*3.1*sin(angle) } else { t*2.5+0.69*(1-cos(phase)) };
    let move=float4 { road as f32,sin(angle) as f32,cos(t*7.5*PI-1.42) as f32,0 };
    gfx::begin_screen(float4 {0,0,0,1});
    gfx::bind(display);
    gfx::bind_texture(gfx::FRAGMENT,0,city,sunspire::linear);
    gfx::bind_texture(gfx::FRAGMENT,1,large.color,sunspire::linear);
    gfx::bind_texture(gfx::FRAGMENT,2,small.color,if smooth {sunspire::linear} else {sunspire::nearest});
    gfx::uniforms(gfx::FRAGMENT,0,[grid,move,sunspire::boot(true),sunspire::boot(false)]);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
    rect(79.78,0,0.44,100,"#19132c");
    label("3D MODEL",40,94.35,"#fff4d7",3.1,1);
    label_number(cols as f64,0,115,94.35,"#ffcf6a",3.1,2);
    label("×",117.1,94.35,"#ffcf6a",3.1,1);
    label_number(rows as f64,0,119.2,94.35,"#ffcf6a",3.1);
    label("PX",if rows<100 { 125.2 } else { 127 },94.35,"#ffcf6a",3.1);
}
