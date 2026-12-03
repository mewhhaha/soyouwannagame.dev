// Where each word lives in Godot and Unity. Every link was checked against the live docs.
export type DocLink = readonly [label: string, url: string];
export type EngineDocs = { godot?: DocLink[]; unity?: DocLink[]; note?: string };

const G = "https://docs.godotengine.org/en/stable/";
const gc = (cls: string, anchor = "") =>
  `${G}classes/class_${cls}.html${anchor && `#class-${cls.replace(/^@/, "")}-${anchor}`}`;
const gt = (path: string) => `${G}tutorials/${path}.html`;
const us = (api: string) => `https://docs.unity3d.com/ScriptReference/${api}.html`;
const um = (path: string) => `https://docs.unity3d.com/Manual/${path}.html`;
const urp = (page: string) =>
  `https://docs.unity3d.com/Packages/com.unity.render-pipelines.universal@17.0/manual/${page}.html`;
const cm = (page: string) =>
  `https://docs.unity3d.com/Packages/com.unity.cinemachine@3.1/manual/${page}.html`;

const AREA2D: DocLink = ["Using Area2D", gt("physics/using_area_2d")];
const TRIGGER_ENTER: DocLink = ["OnTriggerEnter2D", us("MonoBehaviour.OnTriggerEnter2D")];
const LIGHTS_2D: DocLink = ["2D lights and shadows", gt("2d/2d_lights_and_shadows")];
const URP_SHADOWS: DocLink = ["Shadows from 2D lights (URP)", urp("2DShadows")];
const CANVAS_SHADERS: DocLink = ["CanvasItem shaders", gt("shaders/shader_reference/canvas_item_shader")];
const SCREEN_SHADERS: DocLink = ["Screen-reading shaders", gt("shaders/screen-reading_shaders")];
const SPATIAL_SHADERS: DocLink = ["Spatial shaders", gt("shaders/shader_reference/spatial_shader")];
const POST_PROCESS: DocLink = ["Advanced post-processing", gt("shaders/advanced_postprocessing")];
const SHADER_GRAPH: DocLink = [
  "Shader Graph",
  "https://docs.unity3d.com/Packages/com.unity.shadergraph@17.0/manual/index.html",
];
const SG = (node: string, label: string): DocLink => [
  label,
  `https://docs.unity3d.com/Packages/com.unity.shadergraph@17.0/manual/${node}.html`,
];
const CUSTOM_PASS: DocLink = [
  "Custom renderer feature (URP)",
  urp("renderer-features/create-custom-renderer-feature"),
];

const PLATFORM_MOVEMENT: EngineDocs = {
  godot: [["CharacterBody2D", gc("characterbody2d")]],
  unity: [["Rigidbody2D.linearVelocity", us("Rigidbody2D-linearVelocity")]],
};
const GRAVITY: EngineDocs = {
  godot: [
    ["CharacterBody2D", gc("characterbody2d")],
    ["Using CharacterBody2D", gt("physics/using_character_body_2d")],
  ],
  unity: [
    ["Rigidbody2D.gravityScale", us("Rigidbody2D-gravityScale")],
    ["Physics2D.gravity", us("Physics2D-gravity")],
  ],
};

export const ENGINES: Record<string, EngineDocs> = {
  "z-fighting": {
    godot: [["Camera3D.near", gc("camera3d", "property-near")]],
    unity: [["Camera.nearClipPlane", us("Camera-nearClipPlane")]],
  },
  "shadow-acne": {
    godot: [["Light3D.shadow_bias", gc("light3d", "property-shadow-bias")]],
    unity: [["Light.shadowBias", us("Light-shadowBias")]],
  },
  "ambient-occlusion": {
    godot: [
      ["Environment.ssao_enabled", gc("environment", "property-ssao-enabled")],
      ["Environment and post-processing", gt("3d/environment_and_post_processing")],
    ],
    unity: [["Ambient Occlusion (URP)", urp("post-processing-ssao")]],
  },
  "screen-effects": {
    note: "Neither engine has one switch for this. Shake, aberration, vignette, grain and the rest are separate post-processing effects, or one small screen shader.",
    godot: [SCREEN_SHADERS, POST_PROCESS],
    unity: [["Post-processing (URP)", urp("integration-with-post-processing")]],
  },
  "shadow-resolution": {
    godot: [["Shadow mapping", gt("3d/lights_and_shadows")]],
    unity: [["QualitySettings.shadowResolution", us("QualitySettings-shadowResolution")]],
  },
  mipmapping: {
    godot: [["Importing images (mipmaps)", gt("assets_pipeline/importing_images")]],
    unity: [["Texture.mipmapCount", us("Texture-mipmapCount")]],
  },
  "tile-seams": {
    note: "Pad each tile in the atlas by repeating its edge pixels, and keep the camera on whole pixels.",
    godot: [
      ["TileSetAtlasSource.use_texture_padding", gc("tilesetatlassource", "property-use-texture-padding")],
    ],
    unity: [["Sprite Atlas", um("sprite/atlas/atlas-landing")]],
  },
  "pixel-wobble": {
    godot: [["Multiple resolutions", gt("rendering/multiple_resolutions")]],
    unity: [["Pixel Perfect Camera (URP)", urp("2d-pixelperfect-ref")]],
  },
  "dark-halos": {
    godot: [["CanvasItemMaterial.blend_mode", gc("canvasitemmaterial", "property-blend-mode")]],
    unity: [["TextureImporter.alphaIsTransparency", us("TextureImporter-alphaIsTransparency")]],
  },
  "gamma-blending": {
    godot: [["Color.srgb_to_linear", gc("color", "method-srgb-to-linear")]],
    unity: [["Linear or gamma colour space", um("differences-linear-gamma-color-space")]],
  },
  "tone-mapping": {
    note: "Pick a curve on the camera or environment: Godot's Tonemap mode (Linear, Reinhard, Filmic, ACES, AgX), Unity's Tonemapping override (Neutral, ACES).",
    godot: [
      ["Environment.tonemap_mode", gc("environment", "property-tonemap-mode")],
      ["Environment and post-processing", gt("3d/environment_and_post_processing")],
    ],
    unity: [["Tonemapping (URP)", urp("post-processing-tonemapping")]],
  },
  "hdr-rendering": {
    note: "3D scenes already render into a float buffer in Godot; 2D has a switch. In Unity it is the HDR checkbox on the URP asset.",
    godot: [
      ["Viewport.use_hdr_2d", gc("viewport", "property-use-hdr-2d")],
      ["Environment and post-processing", gt("3d/environment_and_post_processing")],
    ],
    unity: [
      ["URP asset: HDR setting", urp("universalrp-asset")],
      ["High dynamic range (HDR)", um("HDR")],
    ],
  },
  "diagonal-speed": {
    godot: [["Input.get_vector", gc("input", "method-get-vector")]],
    unity: [["Vector2.ClampMagnitude", us("Vector2.ClampMagnitude")]],
  },
  "float-precision": {
    note: "When the player strays far from zero, shift every object back by the player's position so the player sits at the origin again.",
    godot: [["Large world coordinates", gt("physics/large_world_coordinates")]],
  },
  "screen-tearing": {
    godot: [["DisplayServer.window_set_vsync_mode", gc("displayserver", "method-window-set-vsync-mode")]],
    unity: [["QualitySettings.vSyncCount", us("QualitySettings-vSyncCount")]],
  },
  "ghost-collisions": {
    godot: [["CollisionPolygon2D (segments)", gc("collisionpolygon2d", "property-build-mode")]],
    unity: [["CompositeCollider2D", us("CompositeCollider2D")]],
  },
  "stable-dither": {
    note: "Look up the threshold with the view direction (a cube or sphere map around the camera) instead of the screen coordinate.",
    godot: [POST_PROCESS],
    unity: [CUSTOM_PASS],
  },
  "time-rewind": {
    note: "Not an engine feature. Push a snapshot of every moving object into a ring buffer each physics step, and pop them while rewinding.",
    godot: [["Idle and physics processing", gt("scripting/idle_and_physics_processing")]],
    unity: [["Time.fixedDeltaTime", us("Time-fixedDeltaTime")]],
  },
  "time-moves-when-you-move": {
    note: "Scale the time step of everything except the player by the player's speed, clamped to a small minimum.",
    godot: [["Engine.time_scale", gc("engine", "property-time-scale")]],
    unity: [["Time.timeScale", us("Time-timeScale")]],
  },
  "hit-flash": {
    note: "A sprite shader with a flash amount: mix every opaque pixel toward white, then animate the amount from 1 to 0 over a few frames.",
    godot: [CANVAS_SHADERS],
    unity: [SHADER_GRAPH],
  },
  dissolve: {
    note: "Sample a noise texture, discard pixels below the threshold, and tint the band just above it.",
    godot: [CANVAS_SHADERS],
    unity: [SG("Simple-Noise-Node", "Simple Noise node"), SHADER_GRAPH],
  },
  "paper-flip": {
    note: "Scale the sprite's x by cos(angle), or rotate a flat quad about its Y axis, and scale the shadow with it.",
    godot: [["Sprite3D", gc("sprite3d")]],
    unity: [["Transform.Rotate", us("Transform.Rotate")]],
  },
  "ink-paint": {
    note: "Render splat sprites into a RenderTexture laid over the level, then sample it in the floor shader for colour and a normal; read the same texture for gameplay.",
    godot: [["SubViewport", gc("subviewport")], SPATIAL_SHADERS],
    unity: [["RenderTexture", us("RenderTexture")], SHADER_GRAPH],
  },
  shockwave: {
    godot: [SCREEN_SHADERS],
    unity: [CUSTOM_PASS],
  },
  "water-shading": {
    note: "Read the scene depth behind the water to get the distance light travelled, tint by it, offset the screen lookup by the surface normal, and add a Fresnel term and a sun specular.",
    godot: [SCREEN_SHADERS, SPATIAL_SHADERS],
    unity: [SG("Scene-Depth-Node", "Scene Depth node"), SG("Fresnel-Effect-Node", "Fresnel Effect node")],
  },
  "light-shafts": {
    note: "Render the bright parts of the frame, then blur them radially toward the light's screen position and add the result back.",
    godot: [SCREEN_SHADERS],
    unity: [CUSTOM_PASS],
  },
  "day-night-tint": {
    note: "Multiply the screen by a colour read from a gradient at the time of day, then add lamp lights after the tint.",
    godot: [["CanvasModulate", gc("canvasmodulate")], LIGHTS_2D],
    unity: [["Color Adjustments, colour filter (URP)", urp("post-processing-color-adjustments")]],
  },
  "colour-grading": {
    note: "Apply a LUT texture, or lift/gamma/gain, in one full-screen pass at the end of the frame. Godot has no built-in LUT node for 2D: sample a 3D or strip texture in a screen-reading shader.",
    godot: [SCREEN_SHADERS, POST_PROCESS],
    unity: [
      ["Color Lookup (URP)", urp("post-processing-color-lookup")],
      ["Lift Gamma Gain (URP)", urp("post-processing-lift-gamma-gain")],
    ],
  },
  "water-reflection": {
    note: "Flip the screen texture about the waterline and offset each row with a sine wave.",
    godot: [SCREEN_SHADERS],
    unity: [CUSTOM_PASS],
  },
  "shoreline-blend": {
    note: "Read the depth texture in the water shader, subtract the water surface's own depth, and use that one number for opacity, foam and the colour of the shallows. Godot 4 spatial shaders read it from hint_depth_texture; Unity needs Depth Texture enabled in the URP asset.",
    godot: [["Spatial shaders", gt("shaders/shader_reference/spatial_shader")], POST_PROCESS],
    unity: [SG("Scene-Depth-Node", "Scene Depth node"), SG("Screen-Position-Node", "Screen Position node")],
  },
  "grass-sway": {
    note: "Shear each blade's top vertices sideways by a wind wave plus a push away from the player; the roots stay put.",
    godot: [CANVAS_SHADERS],
    unity: [SHADER_GRAPH],
  },
  "wind-trails": {
    note: "Build a ribbon mesh: sample a curve at points behind a moving head, offset each by half the width along the normal, and taper the width to zero at both ends. Godot has Line2D (width_curve) for 2D, Unity has TrailRenderer and LineRenderer (widthCurve).",
    godot: [
      ["Line2D", gc("line2d")],
      ["Line2D.width_curve", gc("line2d", "property-width-curve")],
    ],
    unity: [
      ["TrailRenderer", us("TrailRenderer")],
      ["LineRenderer.widthCurve", us("LineRenderer-widthCurve")],
    ],
  },
  "sand-trails": {
    note: "Render the character's footprint into a height texture each frame (a second camera or a compute pass), let it relax toward flat, and light the ground from the texture's slope in the ground shader.",
    godot: [CANVAS_SHADERS, SPATIAL_SHADERS],
    unity: [SHADER_GRAPH],
  },
  "falling-sand": {
    note: "No engine feature: keep the grid in an array, step it on the CPU or in a compute shader, and upload it as a texture each frame.",
    godot: [
      ["Image.set_pixel", gc("image", "method-set-pixel")],
      ["Using compute shaders", gt("shaders/compute_shaders")],
    ],
    unity: [
      ["Texture2D.SetPixels32", us("Texture2D.SetPixels32")],
      ["Compute shaders", um("class-ComputeShader")],
    ],
  },
  "snow-depth": {
    note: "Render walkers and heat sources into a top-down depth texture each frame (a second camera or a compute pass), add snowfall over time, and read the texture in the ground shader to light the snow and, with tessellation or a dense mesh, to raise the vertices.",
    godot: [
      ["SubViewport", gc("subviewport")],
      ["Using Viewports", gt("rendering/viewports")],
    ],
    unity: [
      ["Render Texture", um("class-RenderTexture")],
      ["CustomRenderTexture", um("class-CustomRenderTexture")],
    ],
  },
  bloom: {
    godot: [
      ["Environment.glow_enabled", gc("environment", "property-glow-enabled")],
      ["Environment and post-processing", gt("3d/environment_and_post_processing")],
    ],
    unity: [["Bloom (URP)", urp("post-processing-bloom")]],
  },
  "sprite-stacking": {
    note: "No engine feature: draw each slice sprite rotated by the same angle, one pixel higher than the last.",
    godot: [["Node2D.rotation", gc("node2d", "property-rotation")]],
    unity: [["Transform.rotation", us("Transform-rotation")]],
  },
  "dither-fade": {
    godot: [SPATIAL_SHADERS],
    unity: [SG("Dither-Node", "Dither node"), SHADER_GRAPH],
  },
  "xray-silhouette": {
    note: "Draw the hero a second time with the depth test reversed, so only pixels hidden behind walls pass.",
    godot: [SPATIAL_SHADERS],
    unity: [
      ["Render Objects renderer feature (URP)", urp("renderer-features/renderer-feature-render-objects")],
    ],
  },
  "voxel-terrain": {
    note: "Keep the height map and colour map as images. Sample them from a shader or a script, once per screen column, from near to far.",
    godot: [
      ["Image.get_pixel", gc("image", "method-get-pixel")],
      ["ImageTexture", gc("imagetexture")],
    ],
    unity: [
      ["Texture2D.GetPixelBilinear", us("Texture2D.GetPixelBilinear")],
      ["Texture2D.SetPixels32", us("Texture2D.SetPixels32")],
    ],
  },
  "billboard-sprites": {
    note: "Put each unit on a quad that turns to face the camera, and pick the frame from the angle between its facing and the direction to the camera. Keep the quad depth-tested, and add a blob shadow decal on the ground.",
    godot: [
      ["Sprite3D", gc("sprite3d")],
      ["BaseMaterial3D billboard mode", gc("basematerial3d", "property-billboard-mode")],
    ],
    unity: [
      ["Billboard Renderer", um("class-BillboardRenderer")],
      ["Transform.LookAt", us("Transform.LookAt")],
    ],
  },
  "regiment-formation": {
    note: "Keep one regiment node that moves and turns. Give each soldier a slot offset in the regiment's local space, and every frame move him toward the slot transformed to world space at a capped speed. When a soldier dies, shift the men behind him forward in his file.",
    godot: [
      ["Transform2D", gc("transform2d")],
      ["Vector2.move_toward", gc("vector2", "method-move-toward")],
    ],
    unity: [
      ["Vector3.MoveTowards", us("Vector3.MoveTowards")],
      ["Transform.TransformPoint", us("Transform.TransformPoint")],
    ],
  },
  "flat-to-planet": {
    note: "Keep the world flat. In the vertex shader, bend each vertex down by its squared distance from the camera, or for a true globe turn the flat position into an angle and distance around a focus and place it on a sphere.",
    godot: [
      ["Spatial shaders (vertex function)", gt("shaders/shader_reference/spatial_shader")],
      ["Shading language", gt("shaders/shader_reference/shading_language")],
    ],
    unity: [
      [
        "Shader Graph Position node",
        "https://docs.unity3d.com/Packages/com.unity.shadergraph@17.0/manual/Position-Node.html",
      ],
      [
        "Master Stack (vertex position)",
        "https://docs.unity3d.com/Packages/com.unity.shadergraph@17.0/manual/Master-Stack.html",
      ],
    ],
  },
  "planet-terrain": {
    note: "Build the sphere as a mesh, move each vertex along its direction by a noise height, then recompute the normals.",
    godot: [
      ["ArrayMesh", gt("3d/procedural_geometry/arraymesh")],
      ["FastNoiseLite", gc("fastnoiselite")],
    ],
    unity: [
      ["Mesh.vertices", us("Mesh-vertices")],
      ["Mesh.RecalculateNormals", us("Mesh.RecalculateNormals")],
    ],
  },
  aurora: {
    note: "Build each curtain as a vertical ribbon mesh with an additive material, or march a few layers in a sky shader. Scroll two noise textures at different speeds for folds and rays.",
    godot: [SPATIAL_SHADERS],
    unity: [SHADER_GRAPH],
  },
  "aurora-3d": {
    note: "Write it as a sky shader. The view direction is already given per pixel, so the loop over sheet heights is a few lines. Render it to a small viewport or render texture if the loop gets expensive.",
    godot: [
      [
        "Sky shaders",
        "https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/sky_shader.html",
      ],
      ["NoiseTexture3D", gc("noisetexture3d")],
    ],
    unity: [
      ["Skybox material", "https://docs.unity3d.com/Manual/skyboxes-using.html"],
      ["RenderTexture", us("RenderTexture")],
    ],
  },
  "volumetric-clouds": {
    note: "Write the cloud as a density function in a sky shader or a fog shader, march it with a fixed step count, and march a few steps towards the sun at each sample. Use a low-resolution target if it is too slow.",
    godot: [
      ["Sky shaders", gt("shaders/shader_reference/sky_shader")],
      ["Volumetric fog and fog volumes", gt("3d/volumetric_fog")],
      ["FogVolume", gc("fogvolume")],
    ],
    unity: [
      [
        "Volumetric Clouds (HDRP)",
        "https://docs.unity3d.com/Packages/com.unity.render-pipelines.high-definition@17.0/manual/create-realistic-clouds-volumetric-clouds.html",
      ],
      [
        "Volumetric Clouds override (HDRP)",
        "https://docs.unity3d.com/Packages/com.unity.render-pipelines.high-definition@17.0/manual/volumetric-clouds-volume-override-reference.html",
      ],
    ],
  },
  "interior-mapping": {
    note: "In the window's fragment shader, intersect the view ray with an imaginary room box and colour by the face it hits.",
    godot: [SPATIAL_SHADERS],
    unity: [SHADER_GRAPH],
  },
  "toon-outline": {
    godot: [POST_PROCESS],
    unity: [CUSTOM_PASS],
  },
  "anime-3d": {
    note: "Threshold the diffuse term into two tones, bake edited normals into a mesh channel or vertex colours, draw an outline with a back-face hull pass, and step the animation time to about 8-12 poses per second.",
    godot: [SPATIAL_SHADERS],
    unity: [SHADER_GRAPH],
  },
  "dramatic-lighting": {
    note: "Set ambient light close to zero, add one shadow-casting spot or directional light as the key, a dim light behind the subject as the rim, and a fog volume whose scattering catches the key.",
    godot: [
      ["Environment", gc("environment")],
      ["FogVolume", gc("fogvolume")],
    ],
    unity: [
      ["Light", us("Light")],
      ["Volume overrides (URP)", urp("Volumes")],
    ],
  },
  "ink-wash": {
    note: "Render the scene, then run a full-screen pass: posterize the colour, find edges from depth and normals, offset the lookups with a noise texture, and multiply a paper texture on top.",
    godot: [POST_PROCESS, CANVAS_SHADERS],
    unity: [CUSTOM_PASS, SHADER_GRAPH],
  },
  "rubber-hose-film": {
    note: "Stack cheap full-screen passes: noise for grain, a scratch texture scrolled at random, a radial darkening, and a blur. For line boil, swap between a few outline textures a few times a second.",
    godot: [POST_PROCESS, CANVAS_SHADERS],
    unity: [CUSTOM_PASS, SHADER_GRAPH],
  },
  "palette-cycling": {
    note: "Store palette indices in the texture and look them up in a small palette texture whose offset you advance over time.",
    godot: [CANVAS_SHADERS],
  },
  "earthbound-backgrounds": {
    note: "In a fragment shader, offset UV.x by sin(UV.y × frequency + time) × amplitude.",
    godot: [CANVAS_SHADERS],
    unity: [SHADER_GRAPH],
  },
  "dash-trail": {
    note: "Every few frames during the dash, spawn a copy of the sprite at the current position, tint it one colour and fade its alpha to zero over a fixed time. Free it afterwards.",
    godot: [
      ["Sprite2D", gc("sprite2d")],
      ["Tween", gc("tween")],
    ],
    unity: [
      ["SpriteRenderer.color", us("SpriteRenderer-color")],
      ["TrailRenderer", us("TrailRenderer")],
    ],
  },
  portals: {
    note: "Neither engine has portals. Render the scene a second time from a camera moved by the exit-minus-entrance transform, clip it to the portal opening (stencil or a masked viewport), and teleport bodies by the same transform when they cross.",
    godot: [
      ["SubViewport", gc("subviewport")],
      ["Camera3D", gc("camera3d")],
      ["Camera2D", gc("camera2d")],
    ],
    unity: [
      ["Camera.targetTexture", us("Camera-targetTexture")],
      ["Camera.projectionMatrix", us("Camera-projectionMatrix")],
      ["Stencil", um("SL-Stencil")],
    ],
  },
  "coyote-time": {
    note: "No engine has a coyote-time switch. Remember when the character last touched the ground and accept a jump for a few frames after.",
    godot: [
      ["CharacterBody2D.is_on_floor", gc("characterbody2d", "method-is-on-floor")],
      ["Timer", gc("timer")],
    ],
    unity: [["Time.deltaTime", us("Time-deltaTime")]],
  },
  "jump-buffer": {
    note: "Store the time of the last jump press. On landing, jump if that press is recent enough, then clear it.",
    ...PLATFORM_MOVEMENT,
  },
  "corner-correction": {
    note: "Neither engine does this for you. After a ceiling hit, test whether the body would fit a few pixels to either side, and move it there if so.",
    godot: [["PhysicsBody2D.test_move", gc("physicsbody2d", "method-test-move")]],
    unity: [["Rigidbody2D.Cast", us("Rigidbody2D.Cast")]],
  },
  "fall-gravity": {
    note: "Keep your own gravity value and multiply it while falling or after jump is released.",
    ...GRAVITY,
  },
  "apex-hang": {
    note: "Scale gravity down while jump is held and the vertical speed is close to zero.",
    ...GRAVITY,
  },
  "air-control": PLATFORM_MOVEMENT,
  "wall-jump": PLATFORM_MOVEMENT,
  "landing-shadow": {
    note: "Cast a ray straight down from the character and project a dark decal where it hits.",
    godot: [
      ["RayCast3D", gc("raycast3d")],
      ["Decal", gc("decal")],
    ],
    unity: [
      ["Physics.Raycast", us("Physics.Raycast")],
      ["Decals (URP)", urp("renderer-feature-decal")],
    ],
  },
  "attack-tokens": {
    note: "Not an engine feature. A small combat manager hands out a fixed number of tokens, and enemies ask for one before they attack.",
  },
  "aim-assist": {
    note: "Compare the angle between the aim direction and each target; bend the shot toward the closest one inside the cone.",
    godot: [["Vector2.angle_to", gc("vector2", "method-angle-to")]],
    unity: [["Vector2.Angle", us("Vector2.Angle")]],
  },
  "independent-upper-body": {
    godot: [["Node2D.look_at", gc("node2d", "method-look-at")]],
    unity: [["Transform.rotation", us("Transform-rotation")]],
  },
  "vision-cone": {
    godot: [["Vector2.dot", gc("vector2", "method-dot")]],
    unity: [["Vector2.Angle", us("Vector2.Angle")]],
  },
  "shadow-casting": {
    godot: [["LightOccluder2D", gc("lightoccluder2d")], LIGHTS_2D],
    unity: [URP_SHADOWS],
  },
  "roof-cutaway": {
    godot: [
      ["Area2D", gc("area2d")],
      ["CanvasItem.visible", gc("canvasitem", "property-visible")],
    ],
    unity: [TRIGGER_ENTER],
  },
  "fog-of-war": {
    godot: [["TileMapLayer", gc("tilemaplayer")]],
    unity: [["Tilemap", us("Tilemaps.Tilemap")]],
  },
  "bullet-hell-hitbox": {
    note: "Give the player a collider far smaller than its sprite, centred on the cockpit.",
    godot: [["CircleShape2D", gc("circleshape2d")]],
    unity: [["CircleCollider2D", us("CircleCollider2D")]],
  },
  hitbox: {
    godot: [["Area2D", gc("area2d")], AREA2D],
    unity: [["BoxCollider2D", us("BoxCollider2D")], TRIGGER_ENTER],
  },
  tunneling: {
    godot: [
      ["RigidBody2D.continuous_cd", gc("rigidbody2d", "property-continuous-cd")],
      ["RayCast2D", gc("raycast2d")],
    ],
    unity: [
      ["Rigidbody2D.collisionDetectionMode", us("Rigidbody2D-collisionDetectionMode")],
      ["Physics2D.Raycast", us("Physics2D.Raycast")],
    ],
  },
  "hit-stop": {
    godot: [["Engine.time_scale", gc("engine", "property-time-scale")]],
    unity: [["Time.timeScale", us("Time-timeScale")]],
  },
  "delta-time": {
    godot: [
      ["Idle and physics processing", gt("scripting/idle_and_physics_processing")],
      ["Engine.physics_ticks_per_second", gc("engine", "property-physics-ticks-per-second")],
    ],
    unity: [
      ["Time.fixedDeltaTime", us("Time-fixedDeltaTime")],
      ["Handling variation in time", um("time-handling-variations")],
    ],
  },
  lerp: {
    note: "Use 1 − exp(−speed × delta) as the weight, not a constant.",
    godot: [["lerp()", gc("@globalscope", "method-lerp")]],
    unity: [
      ["Mathf.Lerp", us("Mathf.Lerp")],
      ["Mathf.Exp", us("Mathf.Exp")],
    ],
  },
  "pickup-feedback": {
    note: "Not one feature but a few small ones: on pickup, tween the coin's scale up and its alpha to zero, spawn a burst of particles and a floating label, tween a copy to the counter's position and tween the counter's scale, and raise the audio pitch for each pickup in quick succession.",
    godot: [
      ["Tween", gc("tween")],
      ["CPUParticles2D", gc("cpuparticles2d")],
      ["AudioStreamPlayer.pitch_scale", gc("audiostreamplayer", "property-pitch-scale")],
    ],
    unity: [
      ["ParticleSystem", us("ParticleSystem")],
      ["Mathf.Lerp", us("Mathf.Lerp")],
      ["AudioSource.pitch", us("AudioSource-pitch")],
    ],
  },
  "squash-and-stretch": {
    godot: [["Tween.tween_property", gc("tween", "method-tween-property")]],
    unity: [["AnimationCurve", us("AnimationCurve")]],
    note: "Animate the sprite's scale around a pivot at its feet.",
  },
  "idle-life": {
    godot: [
      ["Timer", gc("timer")],
      ["AnimationNodeStateMachine", gc("animationnodestatemachine")],
    ],
    unity: [
      ["Animation state machines", um("AnimationStateMachines")],
      ["Animator.SetTrigger", us("Animator.SetTrigger")],
    ],
    note: "Restart an idle timer on any input. When it runs out, trigger the fidget state, and leave that state the moment input arrives.",
  },
  "rubber-banding": {
    note: "Not an engine feature. Scale each rival's top speed by how far it is behind the leader.",
  },
  "dead-zone": {
    godot: [["Camera2D drag margins", gc("camera2d", "property-drag-horizontal-enabled")]],
    unity: [["Cinemachine Position Composer", cm("CinemachinePositionComposer")]],
  },
  "camera-look-ahead": {
    godot: [["Camera2D.offset", gc("camera2d", "property-offset")]],
    unity: [["Camera", us("Camera")]],
  },
  "lock-before-key": {
    note: "Not an engine feature. A level-design rule: place the locked door on the path before the item that opens it.",
    godot: [AREA2D],
    unity: [TRIGGER_ENTER],
  },
  "screen-shake": {
    godot: [["Camera2D.offset", gc("camera2d", "property-offset")]],
    unity: [["Cinemachine Impulse", cm("CinemachineImpulse")]],
  },
  "juice-layers": {
    note: "Juice is built from small pieces you already have: tweens for the movement and squash, a particle emitter for the burst, a camera offset for the shake and a time scale for the hit-stop.",
    godot: [
      ["Tween", gc("tween")],
      ["GPUParticles2D", gc("gpuparticles2d")],
      ["Camera2D.offset", gc("camera2d", "property-offset")],
    ],
    unity: [
      ["Cinemachine Impulse", cm("CinemachineImpulse")],
      ["ParticleSystem", us("ParticleSystem")],
      ["TrailRenderer", us("TrailRenderer")],
    ],
  },
  "gun-feel": {
    note: "None of it changes damage. Spawn the muzzle flash, impact puffs and shell casings as short-lived particles, and push the camera with a decaying offset on each shot.",
    godot: [
      ["GPUParticles2D", gc("gpuparticles2d")],
      ["Camera2D.offset", gc("camera2d", "property-offset")],
    ],
    unity: [
      ["ParticleSystem", us("ParticleSystem")],
      ["Cinemachine Impulse", cm("CinemachineImpulse")],
    ],
  },
  "physics-sword": {
    note: "Make the sword a rigid body and join it to the hand with a motorised joint, then drive the hand toward a target instead of setting its position. Read the blade's speed at the contact point when it collides, and scale damage by it. For the look, import small textures with filtering set to nearest.",
    godot: [
      ["RigidBody3D", gc("rigidbody3d")],
      ["Generic6DOFJoint3D", gc("generic6dofjoint3d")],
    ],
    unity: [
      ["Rigidbody", us("Rigidbody")],
      ["ConfigurableJoint", us("ConfigurableJoint")],
      ["Collision.relativeVelocity", us("Collision-relativeVelocity")],
    ],
  },
  "palette-swap": {
    note: "Neither engine has a palette-swap switch. It's done with a small shader that looks up each colour in a palette texture.",
    godot: [CANVAS_SHADERS],
  },
  "texture-filtering": {
    godot: [
      ["CanvasItem.texture_filter", gc("canvasitem", "property-texture-filter")],
      ["Multiple resolutions", gt("rendering/multiple_resolutions")],
    ],
    unity: [
      ["Texture.filterMode", us("Texture-filterMode")],
      ["Texture import settings", um("class-TextureImporter")],
    ],
  },
  autotile: {
    godot: [["Terrain sets (autotiling)", `${gt("2d/using_tilesets")}#creating-terrain-sets-autotiling`]],
    unity: [
      ["Rule Tile", "https://docs.unity3d.com/Packages/com.unity.2d.tilemap.extras@4.0/manual/RuleTile.html"],
    ],
  },
  biomes: {
    note: "Sample two noise maps at each position and use their values to index a small biome table.",
    godot: [["FastNoiseLite", gc("fastnoiselite")]],
    unity: [["Mathf.PerlinNoise", us("Mathf.PerlinNoise")]],
  },
  "ocean-waves": {
    note: "Displace a subdivided plane in the vertex shader with a sum of Gerstner waves. Run the same formula in a script to float boats on it.",
    godot: [SPATIAL_SHADERS, ["PlaneMesh", gc("planemesh")]],
    unity: [SHADER_GRAPH],
  },
  "waterline-crossing": {
    note: "Render the scene once, then run a full-screen pass that compares each pixel's height with the water height and blends fog, colour loss and wobble below the line. Draw the lens drops and the thin meniscus band in the same pass.",
    godot: [SCREEN_SHADERS, POST_PROCESS],
    unity: [SHADER_GRAPH, CUSTOM_PASS],
  },
  "submarine-handling": {
    note: "Give the body a velocity and add a force each step. Apply drag to the speed relative to the water: damp (velocity - water velocity). Turn gravity off for neutral buoyancy.",
    godot: [
      ["RigidBody2D", gc("rigidbody2d")],
      ["Area2D", gc("area2d")],
    ],
    unity: [
      ["Rigidbody2D.linearDamping", us("Rigidbody2D-linearDamping")],
      ["Rigidbody2D.gravityScale", us("Rigidbody2D-gravityScale")],
      ["AreaEffector2D", us("AreaEffector2D")],
    ],
  },
  "underwater-look": {
    note: "Fade each colour channel at its own rate with depth and with distance, and add a spot light on the sub. Add a particle system of drifting specks for the marine snow.",
    godot: [
      ["Environment", gc("environment")],
      ["PointLight2D", gc("pointlight2d")],
      ["GPUParticles2D", gc("gpuparticles2d")],
    ],
    unity: [
      ["RenderSettings.fogColor", us("RenderSettings-fogColor")],
      ["ParticleSystem", us("ParticleSystem")],
      SHADER_GRAPH,
    ],
  },
  "heat-haze": {
    note: "Read the screen texture at the pixel's position plus a small offset from scrolling noise, multiplied by a mask that is strongest at the hot surface and fades with height.",
    godot: [SCREEN_SHADERS],
    unity: [SG("Scene-Color-Node", "Scene Color node"), SG("Gradient-Noise-Node", "Gradient Noise node")],
  },
  "rain-on-lens": {
    note: "Render the scene to a texture, then draw a second full-screen pass that reads it. Inside each drop, read the texture at the mirrored position around the drop's centre. For fog, blur the texture and show the sharp one only where drops and trails have been.",
    godot: [SCREEN_SHADERS, POST_PROCESS],
    unity: [CUSTOM_PASS, SG("Scene-Color-Node", "Scene Color node")],
  },
  "tilt-shift": {
    note: "Blur each row of the finished picture by an amount that grows with its distance from a focus band, then push saturation and contrast. A depth-of-field effect with a very close focus does it for free.",
    godot: [["CameraAttributesPractical", gc("cameraattributespractical")], SCREEN_SHADERS],
    unity: [["Depth of Field (URP)", urp("post-processing-depth-of-field")]],
  },
  "battle-transition": {
    note: "Keep a grey-scale texture and a 0 to 1 threshold uniform. In a full-screen shader, output black where the texture value is below the threshold, and tween the threshold from script.",
    godot: [CANVAS_SHADERS, ["Tween", gc("tween")]],
    unity: [SG("Step-Node", "Step node"), SG("Sample-Texture-2D-Node", "Sample Texture 2D node")],
  },
  "spring-grid": {
    note: "No engine feature: keep an array of points with velocities, add spring forces each physics tick, and draw the lines with a line renderer or a mesh. Add a bloom pass for the glow.",
    godot: [
      ["Line2D", gc("line2d")],
      ["Environment.glow_enabled", gc("environment", "property-glow-enabled")],
    ],
    unity: [
      ["LineRenderer", us("LineRenderer")],
      ["Bloom (URP)", urp("post-processing-bloom")],
    ],
  },
  "snapshot-interpolation": {
    note: "Keep the last few snapshots of each remote player with their server timestamps. Every frame, pick a render time one snapshot interval behind the newest and blend the two snapshots around it.",
    godot: [
      ["MultiplayerSynchronizer", gc("multiplayersynchronizer")],
      ["Vector2.lerp", gc("vector2", "method-lerp")],
    ],
    unity: [
      [
        "Interpolation (Netcode for Entities)",
        "https://docs.unity3d.com/Packages/com.unity.netcode@1.3/manual/interpolation.html",
      ],
      ["Mathf.Lerp", us("Mathf.Lerp")],
    ],
  },
  "client-prediction": {
    note: "Number every input and send it to the server, and keep the ones it has not confirmed. When a server state arrives, set the character to it and re-run the unconfirmed inputs with the same movement code the server uses.",
    godot: [
      ["High-level multiplayer", gt("networking/high_level_multiplayer")],
      ["MultiplayerSynchronizer", gc("multiplayersynchronizer")],
    ],
    unity: [
      [
        "Prediction (Netcode for Entities)",
        "https://docs.unity3d.com/Packages/com.unity.netcode@1.3/manual/prediction.html",
      ],
    ],
  },
  "lag-compensation": {
    note: "Neither engine rewinds for you. Keep a short history of each player’s position with timestamps. When a shot arrives, move the hitboxes back to the shooter’s time, cast the ray, then put them back.",
    godot: [
      ["Ray-casting", gt("physics/ray-casting")],
      ["PhysicsDirectSpaceState3D", gc("physicsdirectspacestate3d")],
    ],
    unity: [
      ["Physics.Raycast", us("Physics.Raycast")],
      [
        "Lag compensation (Netcode for Entities)",
        "https://docs.unity3d.com/Packages/com.unity.netcode@1.3/manual/physics.html",
      ],
    ],
  },
  "rollback-netcode": {
    note: "Neither engine has rollback built in. Write the game as a function from the last state and the inputs to the next state, with fixed time steps and no randomness you do not control. Save a copy of the state every frame, and when a late input differs from the guess, load the saved state and call the function again for every frame since.",
    godot: [
      ["Physics ticks and _physics_process", gt("scripting/idle_and_physics_processing")],
      ["Resource.duplicate", gc("resource", "method-duplicate")],
    ],
    unity: [
      ["Time.fixedDeltaTime", us("Time-fixedDeltaTime")],
      ["Physics.Simulate", us("Physics.Simulate")],
    ],
  },
  "ghost-replay": {
    note: "Record the player’s input on every fixed step, in one byte if it fits. To play the ghost, reset the world, feed the stored inputs to a second car through the same movement code, and use fixed steps and a seeded random generator so the run repeats exactly. To store positions instead, save a transform per step and set the ghost to it.",
    godot: [
      ["Physics ticks and _physics_process", gt("scripting/idle_and_physics_processing")],
      ["RandomNumberGenerator", gc("randomnumbergenerator")],
    ],
    unity: [
      ["Time.fixedDeltaTime", us("Time-fixedDeltaTime")],
      ["Random.InitState", us("Random.InitState")],
    ],
  },
  "ghost-targeting": {
    note: "Neither engine needs this for pathfinding, but the rule is tiny to build: on each grid cell, rank the open exits by distance from the next cell to a target cell and take the nearest. Only the target changes per enemy.",
    godot: [
      ["AStarGrid2D", gc("astargrid2d")],
      ["Vector2i", gc("vector2i")],
    ],
    unity: [
      ["Vector2Int", us("Vector2Int")],
      ["Vector2Int.Distance", us("Vector2Int.Distance")],
    ],
  },
  "paddle-angle": {
    note: "Skip the physics bounce for the paddle. On contact, compute the offset from the paddle centre, scale it to an angle, and set the ball's velocity directly.",
    godot: [
      ["CharacterBody2D", gc("characterbody2d")],
      ["Vector2.rotated", gc("vector2", "method-rotated")],
    ],
    unity: [
      ["Collision2D.GetContact", us("Collision2D.GetContact")],
      ["Rigidbody2D.linearVelocity", us("Rigidbody2D-linearVelocity")],
    ],
  },
  "screen-wrap": {
    note: "Wrap the position with a modulo each frame. For the ship on the edge, draw it again at plus and minus one screen width, and measure distance between two objects as the shorter way around.",
    godot: [
      ["wrapf", gc("@globalscope", "method-wrapf")],
      ["Node2D.global_position", gc("node2d", "property-global-position")],
    ],
    unity: [
      ["Mathf.Repeat", us("Mathf.Repeat")],
      ["Transform.position", us("Transform-position")],
    ],
  },
  polarity: {
    note: "Give bullets and the ship a polarity value. In the collision callback compare them: equal means absorb the bullet and add to the meter, different means damage.",
    godot: [
      ["Area2D", gc("area2d")],
      ["Using Area2D", gt("physics/using_area_2d")],
    ],
    unity: [
      ["OnTriggerEnter2D", us("MonoBehaviour.OnTriggerEnter2D")],
      ["Layer-based collision", um("LayerBasedCollision")],
    ],
  },
  "fewer-is-faster": {
    note: "Nothing to switch on. If you want the effect, derive the step interval from the number of enemies alive, or keep an update cursor and move one enemy per tick.",
    godot: [
      ["Timer.wait_time", gc("timer", "property-wait-time")],
      ["Idle and physics processing", gt("scripting/idle_and_physics_processing")],
    ],
    unity: [
      ["MonoBehaviour.FixedUpdate", us("MonoBehaviour.FixedUpdate")],
      ["Time.fixedDeltaTime", us("Time-fixedDeltaTime")],
    ],
  },
  "invincibility-frames": {
    note: "Keep a timer. When damage lands, start it and ignore further damage until it runs out. For the blink, toggle the sprite's visibility every few frames while the timer runs.",
    godot: [
      ["Timer", gc("timer")],
      ["CanvasItem.visible", gc("canvasitem", "property-visible")],
      ["Area2D", gc("area2d")],
    ],
    unity: [
      ["Renderer.enabled", us("Renderer-enabled")],
      ["Physics2D.IgnoreLayerCollision", us("Physics2D.IgnoreLayerCollision")],
      ["Coroutines", um("Coroutines")],
    ],
  },
  "dodge-roll": {
    note: "Run the roll as a small state machine with three timed parts: start-up, invulnerable and recovery. Switch the hurtbox off for the middle part only, and block input during all three.",
    godot: [
      ["Timer", gc("timer")],
      ["CollisionShape2D.disabled", gc("collisionshape2d", "property-disabled")],
      ["AnimationPlayer", gc("animationplayer")],
    ],
    unity: [
      ["Coroutines", um("Coroutines")],
      ["Collider2D", us("Collider2D")],
      ["AnimationEvent", us("AnimationEvent")],
    ],
  },
  "parry-window": {
    note: "Open a short timer when the button goes down. When the enemy's hit lands, check whether the timer is still running. For the reward, pause the game for a few frames and flash the sprites.",
    godot: [
      ["Timer", gc("timer")],
      ["Engine.time_scale", gc("engine", "property-time-scale")],
      ["Area2D", gc("area2d")],
    ],
    unity: [["Time.timeScale", us("Time-timeScale")], ["Coroutines", um("Coroutines")], TRIGGER_ENTER],
  },
  "air-juggle": {
    note: "Keep a hit counter on the enemy. A hit while it is airborne sets its vertical speed to a small upward value, and gravity is the base value multiplied by one plus the counter times the scaling. Reset the counter when it lands.",
    godot: [
      ["CharacterBody2D", gc("characterbody2d")],
      ["CharacterBody2D.velocity", gc("characterbody2d", "property-velocity")],
      ["Area2D", gc("area2d")],
    ],
    unity: [
      ["Rigidbody2D.linearVelocity", us("Rigidbody2D-linearVelocity")],
      ["Rigidbody2D.gravityScale", us("Rigidbody2D-gravityScale")],
      TRIGGER_ENTER,
    ],
  },
  "percent-knockback": {
    note: "Keep a percentage on each fighter instead of health. On a hit, add the damage, then set the target's velocity to a direction times a speed that grows with the percentage. Check each frame whether the fighter is outside a rectangle that marks the blast zone.",
    godot: [
      ["CharacterBody2D", gc("characterbody2d")],
      ["VisibleOnScreenNotifier2D", gc("visibleonscreennotifier2d")],
      ["Area2D", gc("area2d")],
    ],
    unity: [
      ["Rigidbody2D.AddForce", us("Rigidbody2D.AddForce")],
      ["Rigidbody2D.linearVelocity", us("Rigidbody2D-linearVelocity")],
      ["OnTriggerExit2D", us("MonoBehaviour.OnTriggerExit2D")],
    ],
  },
  "trailing-hair": {
    note: "Keep an array of points. Each physics frame, move every point toward its leader and clamp the distance to one segment length. Draw circles at the points, or feed them to a line renderer.",
    godot: [
      ["Line2D", gc("line2d")],
      ["Node2D.global_position", gc("node2d", "property-global-position")],
    ],
    unity: [
      ["LineRenderer", us("LineRenderer")],
      ["Vector2.MoveTowards", us("Vector2.MoveTowards")],
    ],
  },
  "ninja-rope": {
    note: "Keep the rope as an array of pivots. Each physics frame, raycast from the last pivot to the player. If it hits, add the corner as a pivot. Drop the pivot when the angle opens. Constrain the player to the free length.",
    godot: [
      ["PhysicsRayQueryParameters2D", gc("physicsrayqueryparameters2d")],
      ["PinJoint2D", gc("pinjoint2d")],
      ["Line2D", gc("line2d")],
    ],
    unity: [
      ["Physics2D.Linecast", us("Physics2D.Linecast")],
      ["DistanceJoint2D", us("DistanceJoint2D")],
      ["LineRenderer", us("LineRenderer")],
    ],
  },
  "soft-body": {
    note: "Neither engine has a built-in pressure soft body. Make a ring of points with spring joints and add an area-keeping pressure force each physics frame, or use a soft-body library or plugin.",
    godot: [
      ["DampedSpringJoint2D", gc("dampedspringjoint2d")],
      ["RigidBody2D", gc("rigidbody2d")],
      ["Polygon2D", gc("polygon2d")],
    ],
    unity: [
      ["SpringJoint2D", us("SpringJoint2D")],
      ["Rigidbody2D.AddForce", us("Rigidbody2D.AddForce")],
      ["Mesh", us("Mesh")],
    ],
  },
  "procedural-legs": {
    note: "Per foot, keep a planted world position. When the body’s home spot for that foot is too far away, raycast down for a new spot and animate the foot there. Solve the leg with a two-bone IK node or a few lines of maths.",
    godot: [
      ["SkeletonModification2DTwoBoneIK", gc("skeletonmodification2dtwoboneik")],
      ["Skeleton2D", gc("skeleton2d")],
      ["RayCast2D", gc("raycast2d")],
    ],
    unity: [
      [
        "Animation Rigging: Two Bone IK Constraint",
        "https://docs.unity3d.com/Packages/com.unity.animation.rigging@1.3/manual/constraints/TwoBoneIKConstraint.html",
      ],
      ["Physics2D.Raycast", us("Physics2D.Raycast")],
    ],
  },
  "active-ragdoll": {
    note: "Build the body from rigid bodies joined by hinge joints. Each physics frame, drive every joint toward the target angle of the current pose with a motor, and scale the motor strength to go from limp to stiff.",
    godot: [
      ["PhysicalBone2D", gc("physicalbone2d")],
      ["PinJoint2D", gc("pinjoint2d")],
      ["RigidBody2D", gc("rigidbody2d")],
    ],
    unity: [
      ["HingeJoint2D", us("HingeJoint2D")],
      ["JointMotor2D", us("JointMotor2D")],
      ["Rigidbody2D.AddTorque", us("Rigidbody2D.AddTorque")],
    ],
  },
  "one-way-platforms": {
    note: "Both engines have a switch for it. If you roll your own, land only when the body is falling and its feet were above the top edge last frame, and skip the check while the player holds down.",
    godot: [
      ["CollisionShape2D.one_way_collision", gc("collisionshape2d", "property-one-way-collision")],
      ["CharacterBody2D", gc("characterbody2d")],
    ],
    unity: [["PlatformEffector2D", us("PlatformEffector2D")]],
  },
  "moving-platforms": {
    note: "Both engines can carry riders for you when the platform is moved as a kinematic body. If you roll your own, move the platform first, then add its movement to every body standing on it, and add its velocity to a jump.",
    godot: [
      ["AnimatableBody2D", gc("animatablebody2d")],
      ["CharacterBody2D.get_platform_velocity", gc("characterbody2d", "method-get-platform-velocity")],
    ],
    unity: [
      ["Rigidbody2D.MovePosition", us("Rigidbody2D.MovePosition")],
      ["Rigidbody2D.bodyType", us("Rigidbody2D-bodyType")],
    ],
  },
  "slope-momentum": {
    note: "Neither engine models ground speed along a slope. Keep a speed along the surface normal's tangent, add gravity times the slope's sine to it each step, and convert it to a velocity when leaving the ground.",
    godot: [
      ["CharacterBody2D.get_floor_normal", gc("characterbody2d", "method-get-floor-normal")],
      ["CharacterBody2D.floor_max_angle", gc("characterbody2d", "property-floor-max-angle")],
    ],
    unity: [
      ["Rigidbody2D.linearVelocity", us("Rigidbody2D-linearVelocity")],
      ["ContactPoint2D.normal", us("ContactPoint2D-normal")],
    ],
  },
  "pogo-bounce": {
    note: "Neither engine has a pogo. Add an attack area under the feet that is only active during a downward strike, and when it overlaps an enemy or hazard set the vertical velocity to a fixed upward value and refill the jump.",
    godot: [
      ["Area2D", gc("area2d")],
      ["CharacterBody2D.velocity", gc("characterbody2d", "property-velocity")],
    ],
    unity: [
      ["Physics2D.OverlapBox", us("Physics2D.OverlapBox")],
      ["Rigidbody2D.linearVelocity", us("Rigidbody2D-linearVelocity")],
    ],
  },
  "ledge-grab": {
    note: "Neither engine has a ledge grab. Cast two short rays or shape queries at the front of the head, one above the ledge height and one below, and grab when the upper one is clear and the lower one hits.",
    godot: [
      ["RayCast2D", gc("raycast2d")],
      ["PhysicsDirectSpaceState2D.intersect_ray", gc("physicsdirectspacestate2d", "method-intersect-ray")],
    ],
    unity: [
      ["Physics2D.Raycast", us("Physics2D.Raycast")],
      ["Physics2D.OverlapPoint", us("Physics2D.OverlapPoint")],
    ],
  },
  "raycast-walls": {
    note: "No engine feature: this is a software renderer. To draw it yourself, run the per-column loop on the CPU into a texture, or run it per pixel in a fragment shader. For gameplay queries on a grid, the engines' physics rays do the same walk.",
    godot: [["Ray-casting", gt("physics/ray-casting")], CANVAS_SHADERS],
    unity: [["Physics2D.Raycast", us("Physics2D.Raycast")], SHADER_GRAPH],
  },
  "doom-fire": {
    note: "No engine feature: keep the heat grid in an array, step it on the CPU or in a compute shader, and upload it as a one-channel texture. A shader then looks up each heat in a small palette texture or gradient.",
    godot: [
      ["Image.set_pixel", gc("image", "method-set-pixel")],
      ["GradientTexture1D", gc("gradienttexture1d")],
    ],
    unity: [
      ["Texture2D.SetPixels32", us("Texture2D.SetPixels32")],
      ["Texture.filterMode", us("Texture-filterMode")],
    ],
  },
  "pseudo-3d-road": {
    note: "No engine feature: it is a drawing trick. Fill the screen from the bottom up one row at a time (on the CPU into a texture, or per pixel in a fragment shader), scaling each row by one over its distance. In a real 3D engine you would just build a road mesh.",
    godot: [CANVAS_SHADERS],
    unity: [SHADER_GRAPH],
  },
  "pixelated-3d": {
    note: "Render the 3D model into a small SubViewport or RenderTexture with anti-aliasing off, use a toon (stepped) light in the material, and show the result with point (nearest) filtering so every pixel stays a hard square.",
    godot: [
      ["SubViewport", gc("subviewport")],
      ["Canvas item texture filter", gc("canvasitem", "property-texture-filter")],
    ],
    unity: [
      ["RenderTexture", us("RenderTexture")],
      ["Texture.filterMode", us("Texture-filterMode")],
    ],
  },
  "lock-on-targeting": {
    note: "Keep a target reference. While locked, face it every frame and turn the stick into two numbers: how far to move along the line to the target, and how far round it. Point the camera at the midpoint of the hero and the target and zoom to fit both.",
    godot: [
      ["Node2D.look_at", gc("node2d", "method-look-at")],
      ["Camera2D", gc("camera2d")],
    ],
    unity: [
      ["Transform.LookAt", us("Transform.LookAt")],
      ["Cinemachine Target Group", cm("CinemachineTargetGroup")],
    ],
  },
  "last-sliver-health": {
    note: "Not an engine feature. Keep health in your own units and scale the damage of each hit while health is under the sliver, for example below 15% of the maximum.",
  },
  "true-hit": {
    note: "Not an engine feature. Draw two random numbers and compare their average with the hit chance.",
    godot: [["RandomNumberGenerator.randi_range", gc("randomnumbergenerator", "method-randi-range")]],
    unity: [["Random.Range", us("Random.Range")]],
  },
  "pseudo-random-crits": {
    note: "Not an engine feature. Keep a counter of attacks since the last crit and roll against counter × step. Find the step with a short search so the long-run rate matches the chance you want.",
  },
  "seven-bag": {
    note: "Not an engine feature. Fill an array with the seven pieces, shuffle it, and pop from it. Refill and shuffle again when it is empty.",
    godot: [["Array.shuffle", gc("array", "method-shuffle")]],
    unity: [["Random.Range", us("Random.Range")]],
  },
  "ai-director": {
    note: "Not an engine feature. A manager script tracks an intensity value and runs a small state machine that decides when the spawners may spawn.",
    godot: [["Timer", gc("timer")]],
    unity: [["Coroutines", um("Coroutines")]],
  },
  "wave-function-collapse": {
    note: "No engine feature. Keep a bitmask of possible tiles per cell, pick the cell with the fewest bits set, and propagate with a stack. Write the result into a tile map when it is solved.",
    godot: [
      ["TileMapLayer", gc("tilemaplayer")],
      ["RandomNumberGenerator", gc("randomnumbergenerator")],
    ],
    unity: [
      ["Tilemap", us("Tilemaps.Tilemap")],
      ["Random.InitState", us("Random.InitState")],
    ],
  },
  "guaranteed-path": {
    note: "No engine feature. Choose the room path first, store each room's exits, and fill the rooms in from templates. A flood fill from the start over the open tiles proves the exit can be reached.",
    godot: [
      ["TileMapLayer", gc("tilemaplayer")],
      ["AStarGrid2D", gc("astargrid2d")],
    ],
    unity: [
      ["Tilemap", us("Tilemaps.Tilemap")],
      ["Random.InitState", us("Random.InitState")],
    ],
  },
  "flow-field": {
    note: "Both engines path one agent at a time. For a crowd, run a breadth first search from the goal over a grid and store each cell's direction. Agents read the cell they stand on.",
    godot: [
      ["AStarGrid2D", gc("astargrid2d")],
      ["NavigationAgent2D", gc("navigationagent2d")],
    ],
    unity: [
      ["NavMeshAgent", us("AI.NavMeshAgent")],
      ["NavMesh.CalculatePath", us("AI.NavMesh.CalculatePath")],
    ],
  },
  "block-light": {
    note: "No engine feature. Keep a light number per tile, spread it by breadth first search from the torches, and draw the tiles with it as vertex colour or a shader input. Smooth lighting averages the four tiles at each corner.",
    godot: [
      ["TileMapLayer", gc("tilemaplayer")],
      ["PointLight2D", gc("pointlight2d")],
    ],
    unity: [
      ["Tilemap.SetColor", us("Tilemaps.Tilemap.SetColor")],
      ["Light2D (URP)", urp("Lights-2D-intro")],
    ],
  },
  "fire-spread": {
    note: "No engine feature. Keep fuel and heat per cell, step the grid at a fixed rate, and draw the result into a texture or tile map. A particle system can add flames and smoke on top of the burning cells.",
    godot: [
      ["Image.set_pixel", gc("image", "method-set-pixel")],
      ["GPUParticles2D", gc("gpuparticles2d")],
    ],
    unity: [
      ["Texture2D.SetPixels32", us("Texture2D.SetPixels32")],
      ["ParticleSystem", us("ParticleSystem")],
    ],
  },
  "destructible-terrain": {
    note: "Keep the level as an image and a matching mask. To blast a hole, draw a transparent circle into the image and clear the same circle in the mask, then rebuild the collision shape from the mask. Reading the mask directly for shells and characters is cheaper than rebuilding polygons every time.",
    godot: [
      ["Image", gc("image")],
      ["BitMap", gc("bitmap")],
      ["CollisionPolygon2D", gc("collisionpolygon2d")],
    ],
    unity: [
      ["Texture2D.SetPixels", us("Texture2D.SetPixels")],
      ["Texture2D.GetPixel", us("Texture2D.GetPixel")],
      ["PolygonCollider2D", us("PolygonCollider2D")],
    ],
  },
  "katamari-rolling": {
    note: "On contact, compare the object's size with the ball's. If it is smaller, reparent it to the ball, keeping its world position, and add its volume to the ball's radius. Otherwise let the physics engine bounce them apart. Grow the ball's collision shape as you go.",
    godot: [
      ["RigidBody3D", gc("rigidbody3d")],
      ["Node3D.reparent", gc("node", "method-reparent")],
      ["SphereShape3D", gc("sphereshape3d")],
    ],
    unity: [
      ["Transform.SetParent", us("Transform.SetParent")],
      ["Rigidbody", us("Rigidbody")],
      ["SphereCollider", us("SphereCollider")],
    ],
  },
  "gravity-gun": {
    note: "Disable gravity on the held body and add a force each physics step toward a hold point, with damping: force = stiffness * (hold - position) - damping * velocity. To throw, add an impulse and release. Moving the body's transform to the hold point every frame skips the physics, which is why it goes through walls.",
    godot: [
      ["RigidBody3D", gc("rigidbody3d")],
      ["apply_central_force", gc("rigidbody3d", "method-apply-central-force")],
      ["apply_central_impulse", gc("rigidbody3d", "method-apply-central-impulse")],
    ],
    unity: [
      ["Rigidbody.AddForce", us("Rigidbody.AddForce")],
      ["Rigidbody.useGravity", us("Rigidbody-useGravity")],
      ["SpringJoint", us("SpringJoint")],
    ],
  },
  "planet-gravity": {
    note: "Turn off the engine's global gravity for the character, find the nearest planet each physics step, and add a force toward its centre. Set the character's up to the opposite direction and rotate it and the camera to match, slerping the camera so it glides.",
    godot: [
      ["CharacterBody3D", gc("characterbody3d")],
      ["Area3D gravity override", gc("area3d", "property-gravity-space-override")],
      ["Basis.slerp", gc("basis", "method-slerp")],
    ],
    unity: [
      ["Rigidbody.AddForce", us("Rigidbody.AddForce")],
      ["Quaternion.FromToRotation", us("Quaternion.FromToRotation")],
      ["Quaternion.Slerp", us("Quaternion.Slerp")],
    ],
  },
  "orbit-prediction": {
    note: "Copy the ship's position and velocity into plain variables, run your gravity function on them in a loop for a fixed number of steps, and store each position. Draw the stored positions as a line. Do not use the physics engine for this: call your own step function so the prediction is cheap and never touches the real bodies.",
    godot: [
      ["Line2D", gc("line2d")],
      ["PhysicsDirectBodyState2D", gc("physicsdirectbodystate2d")],
      ["RigidBody2D", gc("rigidbody2d")],
    ],
    unity: [
      ["LineRenderer", us("LineRenderer")],
      ["LineRenderer.SetPositions", us("LineRenderer.SetPositions")],
      ["Rigidbody2D.AddForce", us("Rigidbody2D.AddForce")],
    ],
  },
};
