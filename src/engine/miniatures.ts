// Instanced models for the lesson stage. X and Y follow the board. Z is height.
// The shared surface is copied synchronously so previews don't each need a GL context.
type V = [number, number, number];
const { sin, cos, hypot, PI } = Math;
const cross = (a: V, b: V): V => [
  a[1] * b[2] - a[2] * b[1],
  a[2] * b[0] - a[0] * b[2],
  a[0] * b[1] - a[1] * b[0],
];
const mul = (a: V, k: number): V => [a[0] * k, a[1] * k, a[2] * k];
const sub = (a: V, b: V): V => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
const unit = (a: V) => mul(a, 1 / (hypot(...a) || 1));
type Basis = [V, V, V, V];
const axis = ([i, j, k]: Basis, [x, y, z]: V): V => [
  i[0] * x + j[0] * y + k[0] * z,
  i[1] * x + j[1] * y + k[1] * z,
  i[2] * x + j[2] * y + k[2] * z,
];
function place(
  parent: Basis,
  x: number,
  y: number,
  z: number,
  yaw: number,
  tilt: number,
  roll: number,
  s: number,
): Basis {
  const a = cos(yaw),
    b = sin(yaw),
    c = cos(tilt),
    d = sin(tilt),
    u = cos(roll),
    v = sin(roll);
  const p = axis(parent, [x, y, z]);
  const rotate = (r: V) => axis(parent, mul(r, s));
  return [
    rotate([a * u - b * d * v, b * u + a * d * v, -c * v]),
    rotate([-b * c, a * c, d]),
    rotate([a * v + b * d * u, b * v - a * d * u, c * u]),
    [p[0] + parent[3][0], p[1] + parent[3][1], p[2] + parent[3][2]],
  ];
}
const identity: Basis = [
  [1, 0, 0],
  [0, 1, 0],
  [0, 0, 1],
  [0, 0, 0],
];
const palette = new Map<string, V>();
function rgb(hex: string) {
  let v = palette.get(hex);
  if (!v) {
    const n = parseInt(hex.slice(1, 7), 16);
    v = [(n >> 16) / 255, ((n >> 8) & 255) / 255, (n & 255) / 255];
    palette.set(hex, v);
  }
  return v;
}

// All shapes fit a unit box. Split normals along sharp edges and interpolate
// across rounded edges, so a highlight travels smoothly around a corner.
function mesh(kind: number) {
  const out: number[] = [];
  function face(a: V, b: V, c: V, na?: V, nb?: V, nc?: V) {
    const n = na ?? unit(cross(sub(b, a), sub(c, a)));
    out.push(...a, ...n, ...b, ...(nb ?? n), ...c, ...(nc ?? n));
  }
  if (kind === 0 || kind === 1) {
    const bevel = kind === 1 ? 0.2 : 0.055;
    const grid = [-0.5, -0.5 + bevel, 0.5 - bevel, 0.5];
    for (let i = 0; i < 3; i++)
      for (const side of [-1, 1]) {
        const at = (x: number, y: number): [V, V] => {
          const p: V = [0, 0, 0];
          p[i] = side * 0.5;
          p[(i + 1) % 3] = grid[x];
          p[(i + 2) % 3] = grid[y];
          const q = p.map((v) => Math.max(bevel - 0.5, Math.min(0.5 - bevel, v))) as V;
          const n = unit(sub(p, q));
          return [sub(q, mul(n, -bevel)), n];
        };
        for (let j = 0; j < 3; j++)
          for (let k = 0; k < 3; k++) {
            const [a, u] = at(j, k),
              [b, v] = at(j + 1, k),
              [c, w] = at(j + 1, k + 1),
              [d, r] = at(j, k + 1);
            face(a, b, c, u, v, w);
            face(a, c, d, u, w, r);
          }
      }
  } else if (kind === 10) {
    // A plain cube, for scenes made of hundreds of blocks.
    for (let i = 0; i < 3; i++)
      for (const side of [-0.5, 0.5]) {
        const at = (x: number, y: number): V => {
          const p: V = [0, 0, 0];
          p[i] = side;
          p[(i + 1) % 3] = x * side * 2;
          p[(i + 2) % 3] = y;
          return p;
        };
        const [a, b, c, d] = [at(-0.5, -0.5), at(0.5, -0.5), at(0.5, 0.5), at(-0.5, 0.5)];
        face(a, b, c);
        face(a, c, d);
      }
  } else if (kind === 2 || kind === 3 || kind === 9) {
    const smooth = kind === 2;
    const steps = smooth ? 20 : kind === 3 ? 8 : 4,
      bands = smooth ? 12 : kind === 3 ? 5 : 2;
    function at(i: number, j: number): V {
      const a = ((i + (smooth || j % 2 === 0 ? 0 : 0.45)) * 2 * PI) / steps,
        b = PI * (j / bands - 0.5);
      return [0.5 * cos(a) * cos(b), 0.5 * sin(a) * cos(b), 0.5 * sin(b)];
    }
    for (let i = 0; i < steps; i++)
      for (let j = 0; j < bands; j++) {
        const a = at(i, j),
          b = at(i + 1, j),
          c = at(i + 1, j + 1),
          d = at(i, j + 1);
        if (j > 0) face(a, b, c, smooth ? a : undefined, b, c);
        if (j < bands - 1) face(a, c, d, smooth ? a : undefined, c, d);
      }
  } else {
    const sides = kind === 4 ? 20 : kind === 5 ? 9 : kind === 6 ? 6 : kind === 7 ? 3 : 4;
    const cone = kind === 5 || kind === 8;
    function ring(i: number, z: number): V {
      const a = (i * 2 * PI) / sides + (kind === 6 ? PI / 6 : kind === 8 ? PI / 4 : 0);
      const r = cone && z > 0 ? 0 : kind === 8 ? 0.707107 : 0.5;
      return [r * cos(a), r * sin(a), z];
    }
    for (let i = 0; i < sides; i++) {
      const a = ring(i, -0.5),
        b = ring(i + 1, -0.5),
        c = ring(i + 1, 0.5),
        d = ring(i, 0.5);
      face([0, 0, -0.5], b, a);
      const u: V | undefined = kind === 4 ? [a[0], a[1], 0] : undefined,
        v: V | undefined = kind === 4 ? [b[0], b[1], 0] : undefined;
      face(a, b, c, u, v, v);
      if (!cone) {
        face([0, 0, 0.5], d, c);
        face(a, c, d, u, v, u);
      }
    }
  }
  // Faces share corners. Name each one once, so the graphics card works it out once.
  const seen = new Map<string, number>();
  const corners: number[] = [];
  const order: number[] = [];
  for (let i = 0; i < out.length; i += 6) {
    const corner = out.slice(i, i + 6).map((v) => Math.fround(v) + 0);
    const key = corner.join();
    let at = seen.get(key);
    if (at === undefined) {
      seen.set(key, (at = seen.size));
      corners.push(...corner);
    }
    order.push(at);
  }
  return { corners: new Float32Array(corners), order: new Uint16Array(order) };
}

const header = `#version 300 es
precision highp float;
precision highp sampler2DShadow;
`;
const vertex =
  header +
  `
layout(location=0) in vec3 point;
layout(location=1) in vec3 normal;
layout(location=2) in vec3 i;
layout(location=3) in vec3 j;
layout(location=4) in vec3 k;
layout(location=5) in vec3 centre;
layout(location=6) in vec4 paint;
uniform mat3 camera;
uniform vec3 target;
uniform vec2 lens;
uniform bool shadow;
uniform highp int layer;
out vec3 world, n, lightSpace;
flat out vec4 pigment;
void main(){
 world=centre+mat3(i,j,k)*point;
 n=normalize(mat3(i/dot(i,i),j/dot(j,j),k/dot(k,k))*normal);
 // Shapes that show through walls are drawn after everything else.
 bool through=paint.a>=32.;
 pigment=vec4(paint.rgb,through?paint.a-32.:paint.a);
 if(!shadow && through!=(layer>0)){gl_Position=vec4(2.,2.,2.,1.);return;}
 vec3 L=normalize(vec3(-.72,-.50,1.));
 vec3 U=normalize(cross(L,vec3(0,0,1)));
 vec3 p=world-target;
 lightSpace=vec3(dot(U,p),dot(cross(L,U),p),-dot(L,p))/vec3(128.,128.,300.);
 if(shadow) {gl_Position=(pigment.a==2. || pigment.a==8. || pigment.a>=16.)?vec4(2.,2.,2.,1.):vec4(lightSpace,1.);return;}
 vec3 view=p*camera;
 float w=1.-view.z/lens.y;
 gl_Position=vec4(view.xy*vec2(.0125,-.02)*lens.x,-view.z/420.,w);
}
`;
const surface =
  header +
  `
in vec3 world,n,lightSpace;
flat in vec4 pigment;
out vec4 frag;
uniform vec3 eye,haze;
uniform float time;
uniform sampler2DShadow shadows;
uniform vec4 drops[14];
uniform int count;
uniform highp int layer;
uniform vec3 ghost;
uniform vec4 lamps[4];
uniform int lampCount;
#ifdef TORCHES
// Torches light the ground in a cone, and walls stop them. Night dims the sun and the sky.
uniform vec4 torches[4],cones[4],walls[24];
uniform vec3 tints[4];
uniform float tops[24],night;
uniform int torchCount,wallCount;
vec3 torchlight(vec3 N){
 vec3 sum=vec3(0.);
 vec3 at=world+N*.35;
 for(int i=0;i<torchCount;i++){
  vec3 from=torches[i].xyz,d=at-from;
  float far=length(d.xy);
  float power=1.-smoothstep(cones[i].z<-2.5?.1:.88,1.,far/torches[i].w);
  power*=smoothstep(cones[i].z-.012,cones[i].z+.012,dot(d.xy,cones[i].xy)/max(far,.01));
  if(power<=0.)continue;
  vec3 slope=1./(d+vec3(.00013,.00017,.00011));
  for(int j=0;j<wallCount;j++){
   vec3 a=(vec3(walls[j].xy,-9.)-from)*slope,b=(vec3(walls[j].zw,tops[j])-from)*slope;
   vec3 low=min(a,b),high=max(a,b);
   float enter=max(low.x,max(low.y,low.z)),leave=min(high.x,min(high.y,high.z));
   if(leave>0. && enter<1.)power*=1.-smoothstep(0.,.022,min(leave,1.)-max(enter,0.));
  }
  float facing=dot(N,normalize(from-at));
  power*=(N.z>.8?.72:.18+.95*max(0.,facing))*(.42+cones[i].w*exp(-far*3.2/torches[i].w));
  // A light can't reach the top of something taller than itself.
  if(N.z>.8 && at.z>from.z+3.2)power*=.3;
  sum+=tints[i]*power;
 }
 return sum;
}
#endif
float hash(vec3 p){
 p=fract(p*.1031);p+=dot(p,p.yzx+33.33);return fract((p.x+p.y)*p.z);
}
float noise(vec3 p){
 vec3 i=floor(p),f=fract(p); f=f*f*(3.-2.*f);
 vec3 d=vec3(1,0,0);
 return mix(mix(mix(hash(i),hash(i+d),f.x),mix(hash(i+d.yxz),hash(i+d.xxy),f.x),f.y),
 mix(mix(hash(i+d.yyx),hash(i+d+d.yyx),f.x),mix(hash(i+d.yxz+d.yyx),hash(i+1.),f.x),f.y),f.z);
}
float shade(vec3 coord,float diffuse){
 vec3 uv=coord*.5+.5;
 if(any(greaterThan(abs(coord),vec3(.997))))return 1.;
 uv.z-=.00036+.0004*(1.-diffuse);
 vec2 p=vec2(.45,.94)/1536.;
 return .25*(texture(shadows,uv+vec3(p,0))+texture(shadows,uv-vec3(p,0))+
 texture(shadows,uv+vec3(p.y,-p.x,0))+texture(shadows,uv-vec3(p.y,-p.x,0)));
}
void main(){
 vec3 N=normalize(n), V=normalize(eye-world), L=normalize(vec3(-.72,-.50,1.));
 if(layer==1){
  // The part something else is hiding: one flat colour with a brighter rim.
  float edge=pow(1.-clamp(abs(dot(N,V)),0.,1.),1.6);
  frag=vec4(ghost*(.52+.8*edge)*(.86+.14*step(.5,fract(gl_FragCoord.y*.125))),.25+.5*edge);return;
 }
 vec3 base=pigment.rgb;
 int m=int(pigment.a);
#ifdef TORCHES
 vec3 torch=torchlight(N);
 // Unseen things only show where a torch reaches them.
 if(m>=16){
  m-=16;
  if(max(torch.r,max(torch.g,torch.b))<.03+.12*hash(floor(world*4.)))discard;
 }
#endif
 float shine=0.,rough=.25;
 float rim=pow(1.-clamp(dot(N,V),0.,1.),3.);
 if(m==2){frag=vec4(base,1.);return;}
 if(m==3){
 vec3 q=world*vec3(.22,.62,.25);
 float wave=noise(q+time*.65)+.45*noise(q*2.7-time);
 N=normalize(vec3(.12*sin(wave*5.),.17*cos(wave*4.),1.));
 base*=.74+.32*wave+.15*noise(q*.22);
 base+=vec3(.44,.67,.67)*smoothstep(1.05,1.27,wave);
 rough=.75;
 }else if(m==4){
 base*=.84+.23*noise(world*.47)+.10*hash(floor(world*2.5));
 }else if(m==5){
 // The paint is a union of world-space spheres clipped by the actual mesh.
 float r=0.;
 for(int i=0;i<count;i++)r=max(r,drops[i].w-distance(world,drops[i].xyz));
 float grain=noise(world*1.25);
 if(r<grain*2.8+hash(floor(world*3.))*.9){frag=vec4(1.,.98,.93,0.);return;}
 if(grain>.82)base=vec3(.74,.24,.14);
 }else if(m==6){
 float bands=noise(vec3(world.x*.08+time*.1,world.y*.22,world.z*.11));
 base*=.70+bands*.54+.12*sin(40.*bands);
 base+=vec3(.33,.31,.23)*smoothstep(.59,.79,bands);
 shine=.36*rim;
 }else if(m==7){
 float bubble=noise(world*.25+time*.42);
 base*=.23+.46*bubble+.24*sin(bubble*18.)+.83*rim;
 base+=rim*.48;
 rough=1.;shine=.7*rim;
 }else if(m==1){
 rough=1.;
 base*=.69+.19*N.z+.26*abs(N.y)+.38*smoothstep(.3,.4,reflect(-V,N).y);
 }
 float nd=max(0.,dot(N,L));
 float sun=shade(lightSpace,nd);
 vec3 sky=mix(vec3(.54,.46,.54),vec3(.75,.83,.94),N.z*.5+.5);
 vec3 light=sky*.70+vec3(1.,.91,.73)*(.64*nd*sun+.13*max(0.,N.x));
 float highlight=pow(max(0.,dot(N,normalize(L+V))),38.)*sun;
 vec3 col=base*light+rough*(highlight*.67+rim*vec3(.42,.52,.65));
 col+=vec3(.18,.24,.31)*rim*max(0.,N.z+.2);
 if(m==6 || m==7)col+=pigment.rgb*(.18+rim*.43);
 if(m==1)shine+=highlight*.7;
#ifdef TORCHES
 if(m==8)col=pigment.rgb*(.62+.25*N.z+1.4*rim);
 else col=col*night*mix(vec3(.80,.95,1.28),vec3(1.),night)+base*torch*1.5;
 shine*=night;
#endif
 for(int j=0;j<lampCount;j++){
  vec3 delta=lamps[j].xyz-world;
  float falloff=1.-smoothstep(0.,lamps[j].w,length(delta));
  col+=vec3(1.,.57,.14)*falloff*(.45+.70*max(0.,dot(N,normalize(delta))));
  if(m==3)col+=vec3(1.,.78,.42)*falloff*pow(max(0.,dot(N,normalize(delta)+V)*.51),12.);
 }
 float fog=smoothstep(.57,.93,gl_FragCoord.z);
 frag=vec4(mix(col,haze,fog*.78),shine);
}
`;
const fullscreen =
  header +
  `
out vec2 uv;
void main(){
 uv=vec2((gl_VertexID<<1)&2,gl_VertexID&2);
 gl_Position=vec4(uv*2.-1.,0.,1.);
}`;
// Glow is a wide blur, so half the width and height is plenty.
const halo =
  header +
  `
in vec2 uv;
uniform sampler2D scene;
out vec4 pixel;
void main(){
 vec2 scale=1./vec2(textureSize(scene,0));
 vec3 glow=vec3(0.);
 vec2 dir=vec2(1.,0.);
 for(int i=0;i<12;i++){
   float t=float(i)/12.;
   vec4 tap=textureLod(scene,uv+dir*scale*(4.+t*t*42.),2.+t*2.);
   glow+=tap.rgb*tap.a;
   dir=mat2(-.7374,.6755,-.6755,-.7374)*dir;
 }
 pixel=vec4(glow/12.,1.);
}`;
const finish =
  header +
  `
in vec2 uv;
uniform sampler2D scene,depth,halo;
uniform vec3 top,bottom;
out vec4 pixel;
void main(){
 vec2 scale=1./vec2(textureSize(scene,0));
 float d=texture(depth,uv).r;
 vec4 c=textureLod(scene,uv,.19);
 vec3 colour=d==1.?mix(bottom,top,uv.y):c.rgb;
 vec3 glow=texture(halo,uv).rgb*12.;
 float occlusion=0.;
 vec2 dir=vec2(1.,0.);
 if(d<1.)for(int i=0;i<12;i++){
   vec2 stepUV=dir*scale;
   float t=float(i)/12.;
   float delta=(d-texture(depth,uv+stepUV*(2.+t*13.)).r)*840.;
   occlusion+=smoothstep(.24,1.9,delta)*(1.-smoothstep(2.,9.,delta));
   dir=mat2(-.7374,.6755,-.6755,-.7374)*dir;
 }
 if(d<1. && min(c.r,min(c.g,c.b))<.91)colour*=1.-occlusion*.044;
 colour+=glow*.081;
 vec2 p=uv-.5;
 colour*=1.04-.37*dot(p,p);
 float grain=fract(52.982*fract(dot(gl_FragCoord.xy,vec2(.06711,.005837))));
 pixel=vec4(colour+(grain-.5)*.016,1.);
}`;

function createRenderer() {
  const canvas = document.createElement("canvas");
  let w = (canvas.width = 960),
    h = (canvas.height = 600);
  const size = 1536;
  const gl = canvas.getContext("webgl2", { alpha: false, antialias: false, depth: false })!;
  if (!gl) throw Error("3D lessons require WebGL 2");
  function program(vs: string, fs: string) {
    const p = gl.createProgram()!;
    for (const [type, src] of [
      [gl.VERTEX_SHADER, vs],
      [gl.FRAGMENT_SHADER, fs],
    ] as const) {
      const shader = gl.createShader(type)!;
      gl.shaderSource(shader, src);
      gl.compileShader(shader);
      if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) throw Error(gl.getShaderInfoLog(shader)!);
      gl.attachShader(p, shader);
      gl.deleteShader(shader);
    }
    gl.linkProgram(p);
    if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw Error(gl.getProgramInfoLog(p)!);
    const locations = new Map<string, WebGLUniformLocation | null>();
    return {
      p,
      at(key: string) {
        if (!locations.has(key)) locations.set(key, gl.getUniformLocation(p, key));
        return locations.get(key)!;
      },
    };
  }
  const plain = program(vertex, surface),
    shade = program(vertex, header + "void main(){}"),
    bloom = program(fullscreen, halo),
    post = program(fullscreen, finish);
  function texture(width: number, height: number, depth: boolean, shadow = false, levels = depth ? 1 : 6) {
    const tex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.texStorage2D(gl.TEXTURE_2D, levels, depth ? gl.DEPTH_COMPONENT24 : gl.RGBA8, width, height);
    const filter = depth && !shadow ? gl.NEAREST : gl.LINEAR;
    const set = (p: number, value: number) => gl.texParameteri(gl.TEXTURE_2D, p, value);
    set(gl.TEXTURE_MIN_FILTER, levels > 1 ? gl.LINEAR_MIPMAP_LINEAR : filter);
    set(gl.TEXTURE_MAG_FILTER, filter);
    set(gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    set(gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    if (shadow) set(gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE);
    return tex;
  }
  const shadowMap = texture(size, size, true, true);
  // Only scenes with torches pay for them.
  let torchlit: typeof plain | undefined;
  let colour = texture(w, h, false),
    depth = texture(w, h, true),
    soft = texture(w / 2, h / 2, false, false, 1);
  function framebuffer(d: WebGLTexture | null, c?: WebGLTexture | null) {
    const f = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, f);
    if (d) gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, d, 0);
    if (c) gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, c, 0);
    else {
      gl.drawBuffers([gl.NONE]);
      gl.readBuffer(gl.NONE);
    }
    if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE)
      throw Error("Incomplete miniature framebuffer");
    return f;
  }
  const lights = framebuffer(shadowMap);
  let scene = framebuffer(depth, colour),
    glow = framebuffer(null, soft);
  const batches = Array.from({ length: 11 }, (_, kind) => {
    const vao = gl.createVertexArray();
    gl.bindVertexArray(vao);
    const geo = mesh(kind);
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER, geo.corners, gl.STATIC_DRAW);
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, geo.order, gl.STATIC_DRAW);
    const buffer = gl.createBuffer();
    for (let i = 0; i < 7; i++) {
      if (i === 2) gl.bindBuffer(gl.ARRAY_BUFFER, buffer);
      gl.enableVertexAttribArray(i);
      gl.vertexAttribPointer(i, i === 6 ? 4 : 3, gl.FLOAT, false, i < 2 ? 24 : 64, 12 * (i < 2 ? i : i - 2));
      if (i >= 2) gl.vertexAttribDivisor(i, 1);
    }
    return { vao, buffer, vertices: geo.order.length, data: new Float32Array(1024), used: 0 };
  });
  let frame = identity;
  const stack: Basis[] = [];
  let camera = identity,
    target: V = [80, 50, 0],
    zoom = 1,
    distance = 400,
    top: V = [0, 0, 0],
    bottom = top,
    time = 0;
  const drops = new Float32Array(56);
  let count = 0,
    lampCount = 0;
  const lamps = new Float32Array(16);
  const torches = new Float32Array(16),
    cones = new Float32Array(16),
    tints = new Float32Array(12),
    walls = new Float32Array(96),
    tops = new Float32Array(24);
  let torchCount = 0,
    wallCount = 0,
    night = 1,
    unseen = 0,
    through = 0,
    ghost: V = [0, 0, 0];
  function add(kind: number, b: Basis, x: number, y: number, z: number, c: string, material: number) {
    if (x <= 0 || y <= 0 || z <= 0) return;
    const batch = batches[kind],
      q = batch.used;
    if (q === batch.data.length) {
      const tmp = new Float32Array(q * 2);
      tmp.set(batch.data);
      batch.data = tmp;
    }
    const v = batch.data;
    for (let a = 0; a < 3; a++) {
      v[q + a] = b[0][a] * x;
      v[q + 3 + a] = b[1][a] * y;
      v[q + 6 + a] = b[2][a] * z;
      v[q + 9 + a] = b[3][a];
    }
    v.set(rgb(c), q + 12);
    v[q + 15] = material + unseen + through;
    batch.used += 16;
  }
  function draw(upload: boolean) {
    for (const b of batches) {
      if (!b.used) continue;
      gl.bindVertexArray(b.vao);
      if (upload) {
        gl.bindBuffer(gl.ARRAY_BUFFER, b.buffer);
        gl.bufferData(gl.ARRAY_BUFFER, b.data, gl.STREAM_DRAW, 0, b.used);
      }
      gl.drawElementsInstanced(gl.TRIANGLES, b.vertices, gl.UNSIGNED_SHORT, 0, b.used / 16);
    }
  }
  return {
    gl,
    /** Draw fewer pixels, for a device that can't keep up. */
    resize(detail: number) {
      if (w === Math.round(960 * detail)) return;
      w = canvas.width = Math.round(960 * detail);
      h = canvas.height = Math.round(600 * detail);
      for (const buffer of [scene, glow]) gl.deleteFramebuffer(buffer);
      for (const tex of [colour, depth, soft]) gl.deleteTexture(tex);
      gl.activeTexture(gl.TEXTURE0);
      colour = texture(w, h, false);
      depth = texture(w, h, true);
      soft = texture(w / 2, h / 2, false, false, 1);
      scene = framebuffer(depth, colour);
      glow = framebuffer(null, soft);
    },
    begin(
      t: number,
      a: number,
      e: number,
      k: number,
      sky: string,
      floor: string,
      x: number,
      y: number,
      z: number,
      lens: number,
    ) {
      for (const b of batches) b.used = 0;
      time = t;
      top = rgb(sky);
      bottom = rgb(floor);
      zoom = k;
      distance = lens;
      target = [x, y, z];
      count = 0;
      lampCount = torchCount = wallCount = unseen = through = 0;
      ghost = [0, 0, 0];
      night = 1;
      camera = [
        [cos(a), -sin(a), 0],
        [sin(a) * sin(e), cos(a) * sin(e), -cos(e)],
        [sin(a) * cos(e), cos(a) * cos(e), sin(e)],
        target,
      ];
      frame = identity;
      stack.length = 0;
    },
    project(which: number, x: number, y: number, z: number) {
      const p = sub([x, y, z], target);
      const dot = (v: V) => p[0] * v[0] + p[1] * v[1] + p[2] * v[2];
      return (which ? 50 : 80) + (zoom * dot(camera[which])) / (1 - dot(camera[2]) / distance);
    },
    // Intersect a screen ray with a horizontal plane, or with a wall at constant Y.
    pick(which: number, x: number, y: number, plane: number, wall: number) {
      const p = axis(camera, [(x - 80) / zoom, (y - 50) / zoom, 0]);
      const d = sub(camera[2], mul(p, 1 / distance)),
        i = wall ? 1 : 2;
      return target[which] + p[which] + (d[which] * (plane - target[i] - p[i])) / d[i];
    },
    light(x: number, y: number, z: number, r: number) {
      if (lampCount < 4) lamps.set([x, y, z, r], lampCount++ * 4);
    },
    torch(
      x: number,
      y: number,
      z: number,
      angle: number,
      half: number,
      reach: number,
      c: string,
      core: number,
    ) {
      if (torchCount === 4) return;
      torches.set([x, y, z, reach], torchCount * 4);
      cones.set([cos(angle), sin(angle), half > 6 ? -3 : half >= PI ? -2 : cos(half), core], torchCount * 4);
      tints.set(rgb(c), torchCount++ * 3);
    },
    wall(x: number, y: number, w: number, h: number, height: number) {
      if (wallCount === 24) return;
      tops[wallCount] = height;
      walls.set([x, y, x + w, y + h], wallCount++ * 4);
    },
    night(level: number) {
      night = level;
    },
    unseen(on: number) {
      unseen = on ? 16 : 0;
    },
    through(on: number, c: string) {
      through = on ? 32 : 0;
      if (on) ghost = rgb(c);
    },
    drop(x: number, y: number, z: number, r: number) {
      if (count < 14) drops.set([x, y, z, r], count++ * 4);
    },
    push(x: number, y: number, z: number, a: number, b: number, c: number, s: number) {
      stack.push(frame);
      frame = place(frame, x, y, z, a, b, c, s);
    },
    pop() {
      frame = stack.pop()!;
    },
    shape(
      kind: number,
      x: number,
      y: number,
      z: number,
      w: number,
      h: number,
      d: number,
      c: string,
      m: number,
      a: number,
      b: number,
      r: number,
    ) {
      add(kind, place(frame, x, y, z, a, b, r, 1), w, h, d, c, m);
    },
    rod(x: number, y: number, z: number, u: number, v: number, w: number, r: number, c: string, m: number) {
      const d: V = [u - x, v - y, w - z],
        k = unit(d);
      const i = unit(cross(Math.abs(k[2]) > 0.95 ? [0, 1, 0] : [0, 0, 1], k)),
        j = cross(k, i);
      const p = axis(frame, [(x + u) / 2, (y + v) / 2, (z + w) / 2]);
      add(
        4,
        [axis(frame, i), axis(frame, j), axis(frame, k), sub(p, mul(frame[3], -1))],
        2 * r,
        2 * r,
        hypot(...d),
        c,
        m,
      );
    },
    present(ctx: CanvasRenderingContext2D) {
      if (stack.length) throw Error("Unbalanced model transforms");
      gl.enable(gl.DEPTH_TEST);
      gl.bindFramebuffer(gl.FRAMEBUFFER, lights);
      gl.viewport(0, 0, size, size);
      gl.clear(gl.DEPTH_BUFFER_BIT);
      gl.useProgram(shade.p);
      gl.uniform1i(shade.at("shadow"), 1);
      gl.uniform3fv(shade.at("target"), target);
      draw(true);
      gl.bindFramebuffer(gl.FRAMEBUFFER, scene);
      gl.viewport(0, 0, w, h);
      gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
      const dark = night < 1 || torchCount > 0;
      if (dark)
        torchlit ??= program(vertex, surface.replace("in vec3 world", "#define TORCHES\nin vec3 world"));
      const solid = dark ? torchlit! : plain;
      gl.useProgram(solid.p);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, shadowMap);
      gl.uniformMatrix3fv(solid.at("camera"), false, [...camera[0], ...camera[1], ...camera[2]]);
      gl.uniform3fv(solid.at("target"), target);
      gl.uniform2f(solid.at("lens"), zoom, distance);
      gl.uniform3fv(solid.at("eye"), sub(target, mul(camera[2], -distance)));
      gl.uniform3fv(solid.at("haze"), top);
      gl.uniform1f(solid.at("time"), time);
      gl.uniform4fv(solid.at("lamps[0]"), lamps);
      gl.uniform1i(solid.at("lampCount"), lampCount);
      gl.uniform4fv(solid.at("drops[0]"), drops);
      gl.uniform1i(solid.at("count"), count);
      if (dark) {
        gl.uniform4fv(solid.at("torches[0]"), torches);
        gl.uniform4fv(solid.at("cones[0]"), cones);
        gl.uniform3fv(solid.at("tints[0]"), tints);
        gl.uniform4fv(solid.at("walls[0]"), walls);
        gl.uniform1fv(solid.at("tops[0]"), tops);
        gl.uniform1i(solid.at("torchCount"), torchCount);
        gl.uniform1i(solid.at("wallCount"), wallCount);
        gl.uniform1f(solid.at("night"), night);
      }
      gl.uniform1i(solid.at("layer"), 0);
      draw(false);
      if (ghost[0] + ghost[1] + ghost[2] > 0) {
        // Where the scene is nearer, the test that normally throws a pixel away keeps it instead.
        gl.uniform3fv(solid.at("ghost"), ghost);
        gl.uniform1i(solid.at("layer"), 1);
        gl.depthFunc(gl.GREATER);
        gl.depthMask(false);
        draw(false);
        gl.depthFunc(gl.LESS);
        gl.depthMask(true);
        gl.uniform1i(solid.at("layer"), 2);
        draw(false);
      }
      gl.disable(gl.DEPTH_TEST);
      gl.bindVertexArray(null);
      gl.bindTexture(gl.TEXTURE_2D, colour);
      gl.generateMipmap(gl.TEXTURE_2D);
      gl.bindFramebuffer(gl.FRAMEBUFFER, glow);
      gl.viewport(0, 0, w / 2, h / 2);
      gl.useProgram(bloom.p);
      gl.drawArrays(gl.TRIANGLES, 0, 3);
      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
      gl.viewport(0, 0, w, h);
      gl.useProgram(post.p);
      gl.uniform3fv(post.at("top"), top);
      gl.uniform3fv(post.at("bottom"), bottom);
      gl.activeTexture(gl.TEXTURE1);
      gl.bindTexture(gl.TEXTURE_2D, depth);
      gl.uniform1i(post.at("depth"), 1);
      gl.activeTexture(gl.TEXTURE2);
      gl.bindTexture(gl.TEXTURE_2D, soft);
      gl.uniform1i(post.at("halo"), 2);
      gl.drawArrays(gl.TRIANGLES, 0, 3);
      ctx.drawImage(canvas, 0, 0, 160, 100);
    },
  };
}

let shared: ReturnType<typeof createRenderer> | undefined;
let detail = 1;
/** Lessons share one renderer, so each sets its size just before drawing. */
export function sizeMiniatures(value: number) {
  detail = value;
}
export function miniatureImports(str: (value: bigint) => string, target: () => CanvasRenderingContext2D) {
  return {
    scene3(
      t: number,
      a: number,
      e: number,
      k: number,
      top: bigint,
      bottom: bigint,
      x: number,
      y: number,
      z: number,
      d: number,
    ) {
      if (!shared || shared.gl.isContextLost()) shared = createRenderer();
      shared.resize(detail);
      shared.begin(t, a, e, k, str(top), str(bottom), x, y, z, d);
    },
    shape3: (
      kind: number,
      x: number,
      y: number,
      z: number,
      w: number,
      h: number,
      d: number,
      c: bigint,
      m: number,
      a: number,
      b: number,
      r: number,
    ) => shared!.shape(kind, x, y, z, w, h, d, str(c), m, a, b, r),
    rod3: (
      x: number,
      y: number,
      z: number,
      u: number,
      v: number,
      w: number,
      r: number,
      c: bigint,
      m: number,
    ) => shared!.rod(x, y, z, u, v, w, r, str(c), m),
    push3: (...args: Parameters<ReturnType<typeof createRenderer>["push"]>) => shared!.push(...args),
    pop3: () => shared!.pop(),
    screen3: (axis: number, x: number, y: number, z: number) => shared!.project(axis, x, y, z),
    pick3: (axis: number, x: number, y: number, p: number, wall: number) => shared!.pick(axis, x, y, p, wall),
    light3: (x: number, y: number, z: number, r: number) => shared!.light(x, y, z, r),
    torch3: (
      x: number,
      y: number,
      z: number,
      angle: number,
      half: number,
      reach: number,
      c: bigint,
      core: number,
    ) => shared!.torch(x, y, z, angle, half, reach, str(c), core),
    wall3: (x: number, y: number, w: number, h: number, height: number) => shared!.wall(x, y, w, h, height),
    night3: (level: number) => shared!.night(level),
    unseen3: (on: number) => shared!.unseen(on),
    through3: (on: number, c: bigint) => shared!.through(on, str(c)),
    drop3: (x: number, y: number, z: number, r: number) => shared!.drop(x, y, z, r),
    finish3: () => shared!.present(target()),
  };
}
