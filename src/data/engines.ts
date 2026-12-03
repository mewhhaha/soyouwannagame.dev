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
};
