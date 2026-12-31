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
    note: "Combine distance from the hit with noise in the mesh’s rest pose. Discard values below a rising threshold and make the narrow band above it emissive.",
    godot: [SPATIAL_SHADERS],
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
  "flat-to-finished": {
    note: "Work down the list: a shadow-casting directional light, coloured ambient light with ambient occlusion, material textures, fog, a slow particle system, then tone mapping and a grade.",
    godot: [
      ["3D lights and shadows", gt("3d/lights_and_shadows")],
      ["Environment and post-processing", gt("3d/environment_and_post_processing")],
    ],
    unity: [
      ["Light", us("Light")],
      ["Volume overrides (URP)", urp("Volumes")],
    ],
  },
  "warm-cool-light": {
    note: "Tint the directional light warm and take ambient light from the sky or a blue colour. Baked lightmaps, probes or real-time global illumination add the bounce.",
    godot: [
      ["Environment.ambient_light_source", gc("environment", "property-ambient-light-source")],
      [
        "Introduction to global illumination",
        gt("3d/global_illumination/introduction_to_global_illumination"),
      ],
    ],
    unity: [["RenderSettings.ambientMode", us("RenderSettings-ambientMode")]],
  },
  "light-cookies": {
    note: "Give the light a black and white texture. In Godot that is the projector on spot and omni lights. In Unity it is the cookie on any light.",
    godot: [["Light3D.light_projector", gc("light3d", "property-light-projector")]],
    unity: [["Light.cookie", us("Light-cookie")]],
  },
  "ground-mist": {
    note: "Godot's Environment has height fog, and volumetric fog with fog volumes for shapes and noise. In Unity, HDRP has a fog override with a base height. In URP, write it as a full-screen pass that reads depth.",
    godot: [
      ["Environment.fog_height", gc("environment", "property-fog-height")],
      ["Volumetric fog and fog volumes", gt("3d/volumetric_fog")],
    ],
    unity: [
      [
        "Create a global fog effect (HDRP)",
        "https://docs.unity3d.com/Packages/com.unity.render-pipelines.high-definition@17.0/manual/create-a-global-fog-effect.html",
      ],
      CUSTOM_PASS,
    ],
  },
  "dust-motes": {
    note: "Emit from a large box with long lifetimes and almost no speed, and fade in and out over each life. Use a lit particle material so that dust outside the beam goes dark.",
    godot: [["GPUParticles3D", gc("gpuparticles3d")]],
    unity: [["ParticleSystem", us("ParticleSystem")]],
  },
  "tactile-materials": {
    note: "Give every material a normal map and a roughness (or smoothness) map with visible variation, and add wear through a mask baked from curvature and ambient occlusion.",
    godot: [
      ["Standard Material 3D", gt("3d/standard_material_3d")],
      ["BaseMaterial3D.roughness_texture", gc("basematerial3d", "property-roughness-texture")],
    ],
    unity: [SHADER_GRAPH, SG("Fresnel-Effect-Node", "Fresnel Effect node")],
  },
  "physical-yarn": {
    note: "Keep the points in your own script and correct them in a fixed step, because chains of joints stretch and shake. Put them in a buffer and let a vertex shader wind the strands around the curve, with one instance for each piece. The hairs are a second set of instances with a see-through material.",
    godot: [["MultiMesh", gc("multimesh")], SPATIAL_SHADERS],
    unity: [["Graphics.RenderMeshInstanced", us("Graphics.RenderMeshInstanced")], SHADER_GRAPH],
  },
  honey: {
    note: "Keep the depth map in your own script and send it to the graphics card as a texture each frame, then let a vertex shader lift a flat grid by it. For the bend and the amber colour, read the screen behind the honey and darken blue and green with depth.",
    godot: [["ImageTexture", gc("imagetexture")], SCREEN_SHADERS],
    unity: [["Texture2D.SetPixelData", us("Texture2D.SetPixelData")], SHADER_GRAPH],
  },
  glass: {
    note: "Neither engine cuts meshes for you. Build the pieces in a script, or cut them ahead of time in Blender with Cell Fracture. Give each piece a rigid body, and remove the small ones after a while.",
    godot: [["RigidBody3D", gc("rigidbody3d")], ["ArrayMesh", gc("arraymesh")], SCREEN_SHADERS],
    unity: [
      ["Rigidbody.AddExplosionForce", us("Rigidbody.AddExplosionForce")],
      ["Mesh", us("Mesh")],
      SHADER_GRAPH,
    ],
  },
  paper: {
    note: "The built-in cloth is made to forget, so it can't keep a crease. Run your own points in a fixed step and write them into a mesh. If the player only sees the result, bake the crumpling in Blender and play it back as blend shapes.",
    godot: [
      ["ArrayMesh", gc("arraymesh")],
      ["SurfaceTool", gc("surfacetool")],
    ],
    unity: [
      ["Mesh.SetVertices", us("Mesh.SetVertices")],
      ["Mesh.RecalculateNormals", us("Mesh.RecalculateNormals")],
    ],
  },
  clay: {
    note: "Move the vertices in a script, then work out the normals again, or the dents stay invisible. Only touch the vertices near the finger. Update the collision shape once the finger lifts, because that is the slow part.",
    godot: [
      ["MeshDataTool", gc("meshdatatool")],
      ["ArrayMesh", gc("arraymesh")],
    ],
    unity: [
      ["Mesh.SetVertices", us("Mesh.SetVertices")],
      ["Mesh.RecalculateNormals", us("Mesh.RecalculateNormals")],
    ],
  },
  fur: {
    note: "Draw the same mesh as many instances and pass the layer number to the shader, which moves the vertices outward and throws away what is not hair. Use fewer layers when the animal is far away. Unity HDRP also has a hair shader for real strands.",
    godot: [["MultiMesh", gc("multimesh")], SPATIAL_SHADERS],
    unity: [["Graphics.RenderMeshInstanced", us("Graphics.RenderMeshInstanced")], SHADER_GRAPH],
  },
  "sheet-metal": {
    note: "Read the hit point and force from the collision, and push the nearby vertices in along the hit. A reflection probe placed close to the car makes the dents show.",
    godot: [
      ["ReflectionProbe", gc("reflectionprobe")],
      ["MeshDataTool", gc("meshdatatool")],
    ],
    unity: [
      ["ReflectionProbe", us("ReflectionProbe")],
      ["Collision.impulse", us("Collision-impulse")],
      ["Mesh.SetVertices", us("Mesh.SetVertices")],
    ],
  },
  "candle-wax": {
    note: "Keep the wax in a small grid in your own script and send it as a texture. A vertex shader pushes the candle outward by it. For a background candle, model the drips and only animate the glow and the flame.",
    godot: [
      ["ImageTexture", gc("imagetexture")],
      ["BaseMaterial3D.subsurf_scatter_enabled", gc("basematerial3d", "property-subsurf-scatter-enabled")],
      SPATIAL_SHADERS,
    ],
    unity: [["Texture2D.SetPixelData", us("Texture2D.SetPixelData")], SHADER_GRAPH],
  },
  "soap-bubbles": {
    note: "Use a see-through material without lighting and add the reflection yourself. Unity HDRP has thin-film colours built in as Iridescence. Elsewhere, turn the thickness and the viewing angle into a colour in the shader.",
    godot: [SPATIAL_SHADERS, ["ReflectionProbe", gc("reflectionprobe")]],
    unity: [SHADER_GRAPH, ["ReflectionProbe", us("ReflectionProbe")]],
  },
  "subsurface-scattering": {
    note: "Turn on subsurface scattering with transmittance in Godot, or a backlight colour for thin things like leaves. In Unity, HDRP has it built in. In URP, add a light term in Shader Graph that uses a baked thickness texture.",
    godot: [
      ["BaseMaterial3D.subsurf_scatter_enabled", gc("basematerial3d", "property-subsurf-scatter-enabled")],
      ["BaseMaterial3D.backlight_enabled", gc("basematerial3d", "property-backlight-enabled")],
    ],
    unity: [
      [
        "Subsurface scattering (HDRP)",
        "https://docs.unity3d.com/Packages/com.unity.render-pipelines.high-definition@17.0/manual/skin-and-diffusive-surfaces-subsurface-scattering.html",
      ],
      SHADER_GRAPH,
    ],
  },
  "gothic-interior": {
    note: "Set ambient light close to black. Add one cold shadow-casting light behind the windows, small warm point lights with a short range at each flame, and fog that the cold light can scatter in. Give shadows to the light that moves and leave them off the candles to save time.",
    godot: [
      ["3D lights and shadows", gt("3d/lights_and_shadows")],
      ["Volumetric fog and fog volumes", gt("3d/volumetric_fog")],
    ],
    unity: [
      ["Light", us("Light")],
      ["Volume overrides (URP)", urp("Volumes")],
    ],
  },
  "eyes-at-night": {
    note: "Auto exposure gives you the slow change in brightness, with one speed for getting brighter and one for getting darker in Unity’s HDRP. The grain, the loss of colour and the afterimages go in your own full-screen shader, driven by a script that remembers how adapted the eye is.",
    godot: [
      ["CameraAttributes.auto_exposure_speed", gc("cameraattributes", "property-auto-exposure-speed")],
      POST_PROCESS,
    ],
    unity: [
      [
        "Exposure (HDRP)",
        "https://docs.unity3d.com/Packages/com.unity.render-pipelines.high-definition@17.1/manual/reference-override-exposure.html",
      ],
      CUSTOM_PASS,
    ],
  },
  "coloured-light": {
    note: "Keep each mood as a small set of colours (key light, accent light, ambient) and blend the lights and the ambient colour between sets over a second or two.",
    godot: [
      ["Light3D", gc("light3d")],
      ["Environment.ambient_light_color", gc("environment", "property-ambient-light-color")],
    ],
    unity: [
      ["Light", us("Light")],
      ["Color Adjustments (URP)", urp("post-processing-color-adjustments")],
    ],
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
  "lit-pixel-art": {
    note: "Draw each sprite with a normal map beside it, then light it with 2D point lights. The engine does the per-texel N dot L; the normal map is just a second texture the same size.",
    godot: [LIGHTS_2D, ["CanvasTexture", gc("canvastexture")]],
    unity: [
      ["2D lights (URP)", urp("Lights-2D-intro")],
      ["Secondary Textures", um("SpriteEditor-SecondaryTextures")],
    ],
  },
  caustics: {
    note: "Scroll two noise or cell-edge textures at different scales and directions, combine them, and project the result down from the sun onto the scene. A decal projector or a light cookie does the projection.",
    godot: [["Light3D (projector)", gc("light3d")], SPATIAL_SHADERS],
    unity: [["Decal Projector (URP)", urp("renderer-feature-decal")], SHADER_GRAPH],
  },
  "tf2-shading": {
    note: "In the light function, remap N dot L to 0-1 (half-Lambert), look it up in a gradient texture for the diffuse colour, and add a Fresnel-style term from N dot V for the rim.",
    godot: [SPATIAL_SHADERS, ["Gradient", gc("gradient")]],
    unity: [
      SG("Fresnel-Effect-Node", "Fresnel Effect node"),
      SG("Sample-Texture-2D-Node", "Sample Texture 2D node"),
      SHADER_GRAPH,
    ],
  },
  "black-hole-lens": {
    note: "Render the scene to a texture, then draw a full-screen pass that reads it at a position pulled toward the hole by an amount that falls with distance, and black inside the hole's radius.",
    godot: [SCREEN_SHADERS, POST_PROCESS],
    unity: [CUSTOM_PASS, SG("Scene-Color-Node", "Scene Color node")],
  },
  "toon-smoke": {
    note: "Use a few large particles, each a flat sprite with a hard two-tone shade and an outline baked into the texture. Drive size with a curve that grows fast then shrinks to zero, rotate each particle over its life, and shift its colour with age.",
    godot: [
      ["GPUParticles2D", gc("gpuparticles2d")],
      ["CurveTexture", gc("curvetexture")],
    ],
    unity: [
      ["ParticleSystem", us("ParticleSystem")],
      ["Size over Lifetime", um("PartSysSizeOverLifeModule")],
    ],
  },
  "match-cascade": {
    note: "Not an engine feature. Keep the board as a plain array of numbers. Write one function that marks runs, one that clears, one that drops gems and one that refills, and call them in a loop until the run finder returns nothing. Animate afterwards from the offsets the logic leaves behind.",
    godot: [
      ["Tween", gc("tween")],
      ["Array", gc("array")],
    ],
    unity: [
      ["Coroutines", um("Coroutines")],
      ["Vector3.Lerp", us("Vector3.Lerp")],
    ],
  },
  "rules-as-objects": {
    note: "Not an engine feature. Keep every word as an object with a grid position. After each move, build a grid of word ids and walk its rows and columns looking for three in a row. Store the result in a small table that the movement and win code read.",
    godot: [
      ["TileMapLayer", gc("tilemaplayer")],
      ["Dictionary", gc("dictionary")],
    ],
    unity: [
      ["Tilemap", us("Tilemaps.Tilemap")],
      ["Physics2D.OverlapPoint", us("Physics2D.OverlapPoint")],
    ],
  },
  "chain-reaction": {
    note: "Not an engine feature. Store the board as a plain array, find groups with a flood fill, and run find, pop and fall in a loop until the finder returns nothing. Count the passes for the chain number and animate afterwards.",
    godot: [
      ["Array", gc("array")],
      ["Tween", gc("tween")],
    ],
    unity: [
      ["Coroutines", um("Coroutines")],
      ["Mathf.Lerp", us("Mathf.Lerp")],
    ],
  },
  "gravity-flip": {
    note: "Keep the sign of gravity in one variable and multiply your gravity by it. Only accept the flip when the character is on the floor, or on the ceiling when gravity is reversed. Flip the sprite too, and in Godot also flip the body's up direction.",
    godot: [
      ["CharacterBody2D", gc("characterbody2d")],
      ["CharacterBody2D.up_direction", gc("characterbody2d", "property-up-direction")],
    ],
    unity: [
      ["Rigidbody2D.gravityScale", us("Rigidbody2D-gravityScale")],
      ["Collision2D.GetContact", us("Collision2D.GetContact")],
    ],
  },
  "sliding-tiles": {
    note: "Keep two layers. The game logic updates a plain grid and records, for each tile, its old and new cell. The view creates one sprite per tile and tweens it between those cells. Never let the logic wait for the tween.",
    godot: [
      ["Tween", gc("tween")],
      ["Tween.tween_property", gc("tween", "method-tween-property")],
    ],
    unity: [
      ["Vector2.Lerp", us("Vector2.Lerp")],
      ["Mathf.SmoothStep", us("Mathf.SmoothStep")],
    ],
  },
  "dynamic-split-screen": {
    note: "Make one Camera per player and give each its own region of the screen. Every frame, if the players are far apart, set each camera's region to the half of the screen on its player's side of the line between them. If not, give one camera the whole screen and put it halfway between them. Draw the divider on top.",
    godot: [
      ["SubViewport", gc("subviewport")],
      ["SubViewportContainer", gc("subviewportcontainer")],
      ["Camera2D", gc("camera2d")],
    ],
    unity: [
      ["Camera.rect", us("Camera-rect")],
      ["Camera", us("Camera")],
      ["Cinemachine target group", cm("CinemachineTargetGroup")],
    ],
  },
  "tank-controls": {
    note: "Keep a heading angle for the character. Left and right add to it, up moves along it, and the camera is never read. For the cuts, put a fixed camera in each zone and switch the active one when the character enters the zone's trigger area.",
    godot: [
      ["Area2D", gc("area2d")],
      ["Camera2D", gc("camera2d")],
      ["CharacterBody2D", gc("characterbody2d")],
    ],
    unity: [
      ["Transform.Rotate", us("Transform.Rotate")],
      ["Transform.forward", us("Transform-forward")],
      ["Cinemachine Brain", cm("CinemachineBrain")],
    ],
  },
  "multi-target-camera": {
    note: "Each frame, take the smallest rectangle that holds all the players, set the camera to its centre, and set the zoom to the screen size minus margins divided by the rectangle size, clamped to a range. Ease both toward their targets instead of snapping.",
    godot: [
      ["Camera2D", gc("camera2d")],
      ["Rect2.expand", gc("rect2", "method-expand")],
      ["lerp()", gc("@globalscope", "method-lerp")],
    ],
    unity: [
      ["Cinemachine Target Group", cm("CinemachineTargetGroup")],
      ["Cinemachine Group Framing", cm("CinemachineGroupFraming")],
      ["Bounds.Encapsulate", us("Bounds.Encapsulate")],
    ],
  },
  "room-scroll": {
    note: "Keep the camera locked to a room-sized rectangle. When the player leaves it, pause the game, tween the camera to the neighbouring room's rectangle, move the player a few steps inside and resume. A free-following camera with limits set to the world edge is the alternative.",
    godot: [
      ["Camera2D", gc("camera2d")],
      ["Tween", gc("tween")],
      ["Area2D", gc("area2d")],
    ],
    unity: [
      ["Time.timeScale", us("Time-timeScale")],
      ["Vector3.Lerp", us("Vector3.Lerp")],
      ["Cinemachine Confiner 2D", cm("CinemachineConfiner2D")],
    ],
  },
  "camera-collision": {
    note: "Put the camera on an arm behind the player. Each frame, sweep a small sphere from the player to the arm's full length, and place the camera at the hit point if there is one. Move it back out at a limited speed. Godot has a node for this. Unity does it with Cinemachine's deoccluder or with a SphereCast of your own.",
    godot: [
      ["SpringArm3D", gc("springarm3d")],
      ["Camera3D", gc("camera3d")],
      ["PhysicsDirectSpaceState3D", gc("physicsdirectspacestate3d")],
    ],
    unity: [
      ["Cinemachine Deoccluder", cm("CinemachineDeoccluder")],
      ["Physics.SphereCast", us("Physics.SphereCast")],
      ["Cinemachine Third Person Follow", cm("CinemachineThirdPersonFollow")],
    ],
  },
  "air-strafing": {
    note: "Neither engine does this for you. Write the air move yourself: dot your velocity with the direction the player wants to go, add speed along that direction only up to a small limit, and move with the result. Keep your own velocity vector and hand it to the character body each step.",
    godot: [
      ["CharacterBody3D", gc("characterbody3d")],
      ["Vector3.dot", gc("vector3", "method-dot")],
    ],
    unity: [
      ["Vector3.Dot", us("Vector3.Dot")],
      ["CharacterController.Move", us("CharacterController.Move")],
    ],
  },
  "rocket-jump": {
    note: "Neither engine has splash knockback built in. On impact, find the bodies within the radius, push each along the line from the blast to its middle, and scale the push and the damage by one minus the distance over the radius. Treat the shooter like any other body.",
    godot: [
      [
        "PhysicsDirectSpaceState3D.intersect_shape",
        gc("physicsdirectspacestate3d", "method-intersect-shape"),
      ],
      ["RigidBody3D.apply_central_impulse", gc("rigidbody3d", "method-apply-central-impulse")],
      ["CharacterBody3D", gc("characterbody3d")],
    ],
    unity: [
      ["Physics.OverlapSphere", us("Physics.OverlapSphere")],
      ["Rigidbody.AddExplosionForce", us("Rigidbody.AddExplosionForce")],
    ],
  },
  "recoil-pattern": {
    note: "Store the pattern as a list of offsets, or as a curve you sample by bullet number. Keep a bullet counter that goes back to zero after a short quiet time. Add the offset, plus a little random noise, to the aim direction of each shot before you raycast.",
    godot: [
      ["Curve", gc("curve")],
      ["RandomNumberGenerator", gc("randomnumbergenerator")],
      ["Vector2", gc("vector2")],
    ],
    unity: [
      ["AnimationCurve", us("AnimationCurve")],
      ["Random.insideUnitCircle", us("Random-insideUnitCircle")],
      ["Physics.Raycast", us("Physics.Raycast")],
    ],
  },
  "regenerating-shield": {
    note: "Not an engine feature. Keep shield and health as two numbers and the time of the last hit. Route damage to the shield first. Each frame, if the time since the last hit is past the delay, raise the shield by rate times delta, up to its maximum.",
    godot: [["Timer", gc("timer")]],
    unity: [["Time.deltaTime", us("Time-deltaTime")]],
  },
  "bullet-time": {
    note: "Scale the time step of the world and leave the player's aim on the real one. Both engines have a global time scale, which slows everything including your own input code. Read the unscaled delta for the aim, and the scaled one for everything else.",
    godot: [
      ["Engine.time_scale", gc("engine", "property-time-scale")],
      ["Node._process", gc("node", "private-method-process")],
    ],
    unity: [
      ["Time.timeScale", us("Time-timeScale")],
      ["Time.unscaledDeltaTime", us("Time-unscaledDeltaTime")],
    ],
  },
  "impossible-geometry": {
    note: "Use an orthographic camera and a graph for walking: nodes on each walkway, plus links between nodes whose screen positions match. Enable a link only while the camera is at the angle where they line up.",
    godot: [
      ["Camera3D (orthographic projection)", gc("camera3d")],
      ["AStar3D", gc("astar3d")],
    ],
    unity: [
      ["Camera.orthographic", us("Camera-orthographic")],
      ["Camera.WorldToScreenPoint", us("Camera.WorldToScreenPoint")],
    ],
  },
  "world-rotate": {
    note: "Build the level as real 3D blocks and view it with an orthographic camera on one axis. For walking, test the blocks by screen column and height and ignore depth. Rotate the camera a quarter turn about the level's centre with a tween, and keep the walker's 3D position through the turn.",
    godot: [
      ["Camera3D (orthographic projection)", gc("camera3d")],
      ["Tween", gc("tween")],
    ],
    unity: [
      ["Camera.orthographic", us("Camera-orthographic")],
      ["Transform.RotateAround", us("Transform.RotateAround")],
    ],
  },
  "forced-perspective": {
    note: "On pickup, store the object's depth along the camera's forward axis. On release, raycast from the camera through the object's centre, place it at the hit point pushed back off the surface, and multiply its scale by the new depth divided by the stored depth.",
    godot: [
      ["PhysicsDirectSpaceState3D.intersect_ray", gc("physicsdirectspacestate3d", "method-intersect-ray")],
      ["Camera3D.project_ray_normal", gc("camera3d", "method-project-ray-normal")],
    ],
    unity: [
      ["Physics.Raycast", us("Physics.Raycast")],
      ["Camera.ScreenPointToRay", us("Camera.ScreenPointToRay")],
    ],
  },
  "looping-hallway": {
    note: "Build one hallway scene. On a trigger inside the end door, while the view is black or hidden, move the player (and camera) by the offset from the end door to the start door, keeping their velocity and facing. Keep a loop counter and use it to set the details.",
    godot: [
      ["Area3D", gc("area3d")],
      ["Node3D.global_position", gc("node3d", "property-global-position")],
    ],
    unity: [
      ["OnTriggerEnter", us("MonoBehaviour.OnTriggerEnter")],
      ["Transform.position", us("Transform-position")],
    ],
  },
  "isometric-sort": {
    note: "Give every sprite a sort key from its feet (for an isometric ground, x plus y) and let the engine draw by that key. Split long or large objects into several pieces so each piece has its own key.",
    godot: [
      ["CanvasItem.y_sort_enabled", gc("canvasitem", "property-y-sort-enabled")],
      ["CanvasItem.z_index", gc("canvasitem", "property-z-index")],
    ],
    unity: [
      ["Camera.transparencySortMode", us("Camera-transparencySortMode")],
      ["Renderer.sortingOrder", us("Renderer-sortingOrder")],
    ],
  },
  "alien-leash": {
    note: "Not an engine feature. A director script reads the player position, picks a circle that gets smaller or larger, and gives it to the creature as its search area. The creature picks points inside it and uses navigation and its own sight and hearing checks.",
    godot: [
      ["NavigationAgent2D", gc("navigationagent2d")],
      ["RayCast2D", gc("raycast2d")],
    ],
    unity: [
      ["NavMeshAgent.SetDestination", us("AI.NavMeshAgent.SetDestination")],
      ["NavMesh.SamplePosition", us("AI.NavMesh.SamplePosition")],
    ],
  },
  "enemy-telegraph": {
    note: "Not an engine feature. Give each attack a small state machine with wind-up, active and recovery times. Play a distinct animation or flash during the wind-up, and only turn the hitbox on during the active part.",
    godot: [
      ["AnimationPlayer", gc("animationplayer")],
      ["Area2D", gc("area2d")],
    ],
    unity: [
      ["Animator", us("Animator")],
      ["Collider2D.enabled", us("Behaviour-enabled")],
    ],
  },
  "path-smoothing": {
    note: "Both engines already smooth the paths of their navigation agents, so you only need this when you search a grid yourself. Take the list of waypoints, and from each one keep the furthest later waypoint you can reach with a clear, unit-wide ray.",
    godot: [
      ["AStarGrid2D", gc("astargrid2d")],
      ["NavigationServer2D.map_get_path", gc("navigationserver2d", "method-map-get-path")],
    ],
    unity: [
      ["NavMesh.CalculatePath", us("AI.NavMesh.CalculatePath")],
      ["Physics2D.CircleCast", us("Physics2D.CircleCast")],
    ],
  },
  "spatial-hash": {
    note: "Both physics engines already do this inside their broad phase. Use your own grid when you have thousands of simple units that do not need rigid bodies: keep a dictionary from cell to list of units, clear it, refill it, and read the nine cells around a unit.",
    godot: [
      ["Dictionary", gc("dictionary")],
      [
        "PhysicsDirectSpaceState2D.intersect_shape",
        gc("physicsdirectspacestate2d", "method-intersect-shape"),
      ],
    ],
    unity: [
      ["Physics2D.OverlapCircle", us("Physics2D.OverlapCircle")],
      ["Physics2D.OverlapCircleAll", us("Physics2D.OverlapCircleAll")],
    ],
  },
  "lead-the-target": {
    note: "Neither engine has this built in. Read the target's velocity from its body, solve the quadratic for the intercept time with the bullet speed, and point the turret at position plus velocity times that time.",
    godot: [
      ["CharacterBody2D.velocity", gc("characterbody2d", "property-velocity")],
      ["Vector2.angle_to_point", gc("vector2", "method-angle-to-point")],
    ],
    unity: [
      ["Rigidbody2D.linearVelocity", us("Rigidbody2D-linearVelocity")],
      ["Vector2.Angle", us("Vector2.Angle")],
    ],
  },
  "atb-gauge": {
    note: "Give each fighter a gauge from 0 to 1. Every frame add speed times delta time. At 1, queue the fighter and set the gauge to 0 after the action. For wait mode, skip the gauge update while a menu is open.",
    godot: [
      ["ProgressBar", gc("progressbar")],
      ["Node._process", gc("node", "private-method-process")],
      ["Timer", gc("timer")],
    ],
    unity: [
      ["Time.deltaTime", us("Time-deltaTime")],
      ["Mathf.Clamp01", us("Mathf.Clamp01")],
      ["Coroutines", um("Coroutines")],
    ],
  },
  "timed-hits": {
    note: "Play the attack from a timeline with a known impact time. When the button goes down, store the time since the move started. At the impact, compare the stored time with the window just before it and apply the bonus or the block.",
    godot: [
      ["AnimationPlayer", gc("animationplayer")],
      ["Input.is_action_just_pressed", gc("input", "method-is-action-just-pressed")],
      ["Time.get_ticks_msec", gc("time", "method-get-ticks-msec")],
    ],
    unity: [
      ["Input.GetButtonDown", us("Input.GetButtonDown")],
      ["AnimationEvent", us("AnimationEvent")],
      ["Time.time", us("Time-time")],
    ],
  },
  "typewriter-text": {
    note: "Parse the tags once and store a reveal time for every letter. Then show the letters whose time has passed. The engines can already reveal text by a count or a ratio, but their built-in tags do not cover pauses and shake, so parse the pauses and the tags yourself.",
    godot: [
      ["RichTextLabel", gc("richtextlabel")],
      ["RichTextLabel.visible_characters", gc("richtextlabel", "property-visible-characters")],
      ["AudioStreamPlayer", gc("audiostreamplayer")],
    ],
    unity: [
      [
        "TMP_Text.maxVisibleCharacters",
        "https://docs.unity3d.com/Packages/com.unity.textmeshpro@3.0/api/TMPro.TMP_Text.html",
      ],
      ["AudioSource.PlayOneShot", us("AudioSource.PlayOneShot")],
      ["WaitForSeconds", us("WaitForSeconds")],
    ],
  },
  "grid-inventory": {
    note: "Store each item as a list of cell offsets and the case as an array of cells. To place an item, turn the offsets, add the anchor, and test every cell for bounds and for being empty. Run the same test while dragging to tint the shape.",
    godot: [
      ["GridContainer", gc("gridcontainer")],
      ["Vector2i", gc("vector2i")],
      ["Control._can_drop_data", gc("control", "private-method-can-drop-data")],
    ],
    unity: [
      ["Vector2Int", us("Vector2Int")],
      [
        "IDragHandler",
        "https://docs.unity3d.com/Packages/com.unity.ugui@2.0/api/UnityEngine.EventSystems.IDragHandler.html",
      ],
      [
        "GridLayoutGroup",
        "https://docs.unity3d.com/Packages/com.unity.ugui@2.0/manual/script-GridLayoutGroup.html",
      ],
    ],
  },
  "npc-schedules": {
    note: "Keep one world clock. For each character store a sorted list of hour and place pairs. Each frame find the last entry at or before the clock, then set the position from the previous place, the next place and the walking time. Do not integrate position over time: compute it from the clock.",
    godot: [
      ["Path2D", gc("path2d")],
      ["PathFollow2D", gc("pathfollow2d")],
      ["NavigationServer2D", gc("navigationserver2d")],
    ],
    unity: [
      ["Vector3.Lerp", us("Vector3.Lerp")],
      ["NavMeshAgent", us("AI.NavMeshAgent")],
      ["Time.deltaTime", us("Time-deltaTime")],
    ],
  },
  "light-gem": {
    note: "Not an engine feature. Add up the light at the player's position yourself, ray-testing each lamp against the walls, multiply by a stance factor, and let the AI's perception read that value.",
    godot: [
      ["PointLight2D", gc("pointlight2d")],
      ["PhysicsDirectSpaceState2D.intersect_ray", gc("physicsdirectspacestate2d", "method-intersect-ray")],
    ],
    unity: [["Physics2D.Linecast", us("Physics2D.Linecast")], URP_SHADOWS],
  },
  "last-known-position": {
    note: "Not an engine feature. Keep one Vector2 per guard: overwrite it with the player's position while the guard has line of sight, leave it alone when it does not, and send the guard's navigation agent to it. Draw the marker from the same variable.",
    godot: [
      ["NavigationAgent2D", gc("navigationagent2d")],
      ["PhysicsDirectSpaceState2D.intersect_ray", gc("physicsdirectspacestate2d", "method-intersect-ray")],
    ],
    unity: [
      ["NavMeshAgent.SetDestination", us("AI.NavMeshAgent.SetDestination")],
      ["Physics2D.Linecast", us("Physics2D.Linecast")],
    ],
  },
  "sound-propagation": {
    note: "Not an engine feature. Keep your own grid or nav graph, flood outward from each footstep with a cost per step, and tell any guard whose cell was reached. Do not use the audio system for this: sounds you hear and sounds the AI hears are separate things.",
    godot: [
      ["AStarGrid2D", gc("astargrid2d")],
      ["NavigationServer2D.map_get_path", gc("navigationserver2d", "method-map-get-path")],
    ],
    unity: [
      ["NavMesh.CalculatePath", us("AI.NavMesh.CalculatePath")],
      ["NavMeshAgent.remainingDistance", us("AI.NavMeshAgent-remainingDistance")],
    ],
  },
  "alert-states": {
    note: "Not an engine feature. Keep an enum and a countdown for the guards (or one shared for the whole base), switch on it in the AI's update, and move on when the countdown ends or a sight event arrives.",
    godot: [
      ["Timer", gc("timer")],
      ["Area2D", gc("area2d")],
    ],
    unity: [
      ["Coroutines", um("Coroutines")],
      ["Animator state machines", um("StateMachineBasics")],
    ],
  },
  "goap-planning": {
    note: "Neither engine ships a planner. Write the actions as data (preconditions, effects, cost), search over sets of facts with A* or a plain Dijkstra, and run the first step of the result. Redo the search when the world changes or a step fails.",
    godot: [
      ["AStar2D", gc("astar2d")],
      ["Resource", gc("resource")],
    ],
    unity: [
      ["ScriptableObject", us("ScriptableObject")],
      [
        "PriorityQueue<TElement,TPriority>",
        "https://learn.microsoft.com/en-us/dotnet/api/system.collections.generic.priorityqueue-2",
      ],
    ],
  },
  "active-reload": {
    note: "Run the reload as a timer and show its progress on a bar. A press while the progress sits inside a zone finishes the reload early. A press outside it starts a longer jam timer that ignores input.",
    godot: [
      ["Timer", gc("timer")],
      ["ProgressBar", gc("progressbar")],
    ],
    unity: [
      ["Mathf.InverseLerp", us("Mathf.InverseLerp")],
      ["Time.deltaTime", us("Time-deltaTime")],
    ],
  },
  "glory-kill": {
    note: "Give each enemy a stagger state that starts below a health threshold. In that state stop its attacks, tint it and start a timer. A button press near it starts a short invulnerable dash, then kills it and spawns pickups that move to the player.",
    godot: [
      ["Area2D", gc("area2d")],
      ["Tween", gc("tween")],
    ],
    unity: [
      ["Physics2D.OverlapCircle", us("Physics2D.OverlapCircle")],
      ["Vector2.MoveTowards", us("Vector2.MoveTowards")],
    ],
  },
  "combo-balance": {
    note: "Keep three numbers: pot, multiplier and total. Tricks add to the first two, a clean landing banks pot times multiplier into the total, and a bail zeroes the pot. A link state between jumps runs a balance value that you push back toward zero while it is pushed away by something that grows with time.",
    godot: [
      ["Timer", gc("timer")],
      ["Label", gc("label")],
    ],
    unity: [
      ["Mathf.PerlinNoise", us("Mathf.PerlinNoise")],
      ["Mathf.Clamp", us("Mathf.Clamp")],
    ],
  },
  "damage-numbers": {
    note: "Spawn a short-lived label at the hit point with a velocity, move it with gravity, scale it in on the first frames and fade its alpha out. Pool the labels and merge rapid hits so a fast gun does not allocate a number per bullet.",
    godot: [
      ["Label", gc("label")],
      ["Tween", gc("tween")],
    ],
    unity: [
      ["TextMeshPro", "https://docs.unity3d.com/Packages/com.unity.textmeshpro@3.0/manual/index.html"],
      ["ObjectPool", "https://docs.unity3d.com/ScriptReference/Pool.ObjectPool_1.html"],
    ],
  },
  "loot-drop": {
    note: "Give each item a ground position and a separate height. Integrate the height with gravity and flip its speed with a damping factor on each landing. Draw a shadow on the floor, and add a stretched additive sprite as the beam for the rare tiers.",
    godot: [
      ["RigidBody2D", gc("rigidbody2d")],
      ["GPUParticles2D", gc("gpuparticles2d")],
    ],
    unity: [
      ["Rigidbody2D", us("Rigidbody2D")],
      ["LineRenderer", us("LineRenderer")],
    ],
  },
  "energy-shield": {
    note: "Use a transparent material. Fresnel and scene depth are both built in as nodes, and hit positions go in as shader parameters that your script sets.",
    godot: [
      ["Spatial shaders", gt("shaders/shader_reference/spatial_shader")],
      ["Screen-reading shaders", gt("shaders/screen-reading_shaders")],
      ["BaseMaterial3D", gc("basematerial3d")],
    ],
    unity: [
      [
        "Fresnel Effect node",
        "https://docs.unity3d.com/Packages/com.unity.shadergraph@17.0/manual/Fresnel-Effect-Node.html",
      ],
      [
        "Scene Depth node",
        "https://docs.unity3d.com/Packages/com.unity.shadergraph@17.0/manual/Scene-Depth-Node.html",
      ],
      ["Material.SetVector", us("Material.SetVector")],
    ],
  },
  "hurt-vignette": {
    note: "Run it as a full-screen post effect and set the damage as a parameter each frame. Most engines have a vignette and a saturation control you can drive from health.",
    godot: [
      ["Screen-reading shaders", gt("shaders/screen-reading_shaders")],
      ["Environment adjustments", gc("environment", "property-adjustment-saturation")],
      POST_PROCESS,
    ],
    unity: [
      ["Vignette (URP)", urp("post-processing-vignette")],
      ["Color Adjustments (URP)", urp("post-processing-color-adjustments")],
      ["Volume", um("urp/Volumes")],
    ],
  },
  "night-vision": {
    note: "Run it as a full-screen post effect: read the finished picture, brighten, convert to one green and add noise from time. Bloom is usually already in the engine’s post stack.",
    godot: [
      ["Screen-reading shaders", gt("shaders/screen-reading_shaders")],
      POST_PROCESS,
      ["Environment glow", gc("environment", "property-glow-enabled")],
    ],
    unity: [
      ["Bloom (URP)", urp("post-processing-bloom")],
      ["Film Grain (URP)", urp("post-processing-film-grain")],
      ["Vignette (URP)", urp("post-processing-vignette")],
    ],
  },
  "screen-glitch": {
    note: "Run it as a full-screen post effect that reads the finished picture. Drive the intensity from a timer or from a game event.",
    godot: [
      ["Screen-reading shaders", gt("shaders/screen-reading_shaders")],
      POST_PROCESS,
      ["Using viewports", gt("rendering/viewports")],
    ],
    unity: [
      ["Full Screen Pass Renderer Feature (URP)", urp("renderer-features/renderer-feature-full-screen-pass")],
      ["Custom post-processing (URP)", urp("post-processing/post-processing-custom-effect-low-code")],
      SHADER_GRAPH,
    ],
  },
  hologram: {
    note: "Put the panel on a quad with an additive material. Scan lines and flicker are a few lines in that material, driven by time.",
    godot: [
      ["Spatial shaders", gt("shaders/shader_reference/spatial_shader")],
      ["BaseMaterial3D", gc("basematerial3d")],
      ["SubViewport", gc("subviewport")],
    ],
    unity: [["Blend command", um("SL-Blend")], SHADER_GRAPH, ["Canvas", um("class-Canvas")]],
  },
  "health-bar-ghost": {
    note: "Two bars stacked, the pale one behind. On damage set the real value at once and start a timer; when it ends, move the ghost value toward the real one at a fixed speed.",
    godot: [
      ["TextureProgressBar", gc("textureprogressbar")],
      ["move_toward", gc("@globalscope", "method-move-toward")],
    ],
    unity: [
      ["Mathf.MoveTowards", us("Mathf.MoveTowards")],
      ["Slider", "https://docs.unity3d.com/Packages/com.unity.ugui@2.0/manual/script-Slider.html"],
    ],
  },
  "rolling-hp": {
    note: "Keep the real value and a displayed value. A hit adds to an owed pool; every frame move a fixed amount from the pool to the displayed value, and only check for death on the displayed one.",
    godot: [
      ["move_toward", gc("@globalscope", "method-move-toward")],
      ["Label", gc("label")],
    ],
    unity: [
      ["Mathf.MoveTowards", us("Mathf.MoveTowards")],
      ["Time.deltaTime", us("Time-deltaTime")],
    ],
  },
  "sticky-cursor": {
    note: "Each frame move a UI cursor by the stick times a speed. Multiply that speed by a factor below one while the cursor is inside a control's rect.",
    godot: [
      ["Input.get_vector", gc("input", "method-get-vector")],
      ["Control.get_global_rect", gc("control", "method-get-global-rect")],
    ],
    unity: [
      [
        "RectTransformUtility.RectangleContainsScreenPoint",
        us("RectTransformUtility.RectangleContainsScreenPoint"),
      ],
      [
        "Mouse.WarpCursorPosition",
        "https://docs.unity3d.com/Packages/com.unity.inputsystem@1.11/api/UnityEngine.InputSystem.Mouse.html",
      ],
    ],
  },
  "radial-menu": {
    note: "Read the stick as a vector. If its length is under the dead zone, change nothing; otherwise take atan2 of it, add half a slice, and divide by the slice size. Set the time scale below one while the wheel is open.",
    godot: [
      ["Vector2.angle", gc("vector2", "method-angle")],
      ["Engine.time_scale", gc("engine", "property-time-scale")],
    ],
    unity: [
      ["Mathf.Atan2", us("Mathf.Atan2")],
      ["Time.timeScale", us("Time-timeScale")],
    ],
  },
  "offscreen-arrows": {
    note: "Take target minus camera in screen space. Scale that vector so it just touches the screen rect shrunk by a margin, then rotate the arrow sprite by the vector's angle.",
    godot: [
      ["Camera2D.get_screen_center_position", gc("camera2d", "method-get-screen-center-position")],
      ["Vector2.angle", gc("vector2", "method-angle")],
    ],
    unity: [
      ["Camera.WorldToScreenPoint", us("Camera.WorldToScreenPoint")],
      ["Mathf.Atan2", us("Mathf.Atan2")],
    ],
  },
  "floor-shear": {
    note: "Bake a floor texture where every row has its own tile width, then offset each row's u coordinate by the camera position times that row's scale. In a shader that is one line: the row's scale comes from the screen y.",
    godot: [
      ["CanvasItem shaders", gt("shaders/shader_reference/canvas_item_shader")],
      ["Parallax2D", gc("parallax2d")],
    ],
    unity: [
      SG("Tiling-And-Offset-Node", "Tiling And Offset node"),
      ["Material.SetTextureOffset", us("Material.SetTextureOffset")],
    ],
  },
  "smear-frames": {
    note: "Make the smear its own sprite or mesh: a crescent that covers the arc between the last pose and this one. Show it for one or two frames only, on the fast frames of the animation, and fade its tail.",
    godot: [
      ["AnimatedSprite2D", gc("animatedsprite2d")],
      ["AnimationPlayer", gc("animationplayer")],
    ],
    unity: [
      ["Animation window", um("AnimationEditorGuide")],
      ["SpriteRenderer.sprite", us("SpriteRenderer-sprite")],
    ],
  },
  "ascii-render": {
    note: "Do it as a full-screen post-process. Per pixel, find the cell, average a few samples of the screen under it, pick a glyph from the brightness, and read that glyph from a small font atlas at the pixel's place inside the cell. Tint with the cell average.",
    godot: [SCREEN_SHADERS, POST_PROCESS, ["TextureRect", gc("texturerect")]],
    unity: [
      ["Full Screen Pass Renderer Feature (URP)", urp("renderer-features/renderer-feature-full-screen-pass")],
      ["Shader Graph", "https://docs.unity3d.com/Packages/com.unity.shadergraph@17.0/manual/index.html"],
    ],
  },
  "impact-frame": {
    note: "Run the beats from one timer: swap in a full-screen black and white pass (or a negative) for one or two frames, spawn the line burst, hold the game clock for a short time, then tween the camera zoom in and back. Keep the clock for the game separate from the clock for the effect.",
    godot: [
      SCREEN_SHADERS,
      ["Engine.time_scale", gc("engine", "property-time-scale")],
      ["Camera2D", gc("camera2d")],
    ],
    unity: [
      ["Time.timeScale", us("Time-timeScale")],
      ["Full Screen Pass Renderer Feature (URP)", urp("renderer-features/renderer-feature-full-screen-pass")],
      ["Cinemachine Impulse", cm("CinemachineImpulse")],
    ],
  },
  "sword-trail": {
    note: "Keep a ring of the last N (base, tip) pairs and rebuild a triangle strip from it each frame, with a vertex colour whose alpha falls toward the oldest pair. For a smooth ribbon, run a Catmull-Rom spline through the stored points before building the strip. Godot's Curve2D and Unity's TrailRenderer give a simpler version.",
    godot: [
      ["Line2D", gc("line2d")],
      ["Curve2D", gc("curve2d")],
      ["ImmediateMesh", gc("immediatemesh")],
    ],
    unity: [
      ["TrailRenderer", us("TrailRenderer")],
      ["Mesh.SetVertices", us("Mesh.SetVertices")],
      ["AnimationCurve", us("AnimationCurve")],
    ],
  },
  "drift-boost": {
    note: "No engine has a drift boost. Keep a drift state and a charge number, compare the charge with a few thresholds to pick the spark colour, and on release start a boost timer that raises the target speed.",
    godot: [
      ["GPUParticles2D", gc("gpuparticles2d")],
      ["Timer", gc("timer")],
    ],
    unity: [
      ["ParticleSystem", us("ParticleSystem")],
      ["Mathf.MoveTowards", us("Mathf.MoveTowards")],
    ],
  },
  "arcade-drift": {
    note: "Keep the facing and the travel direction as two separate angles. Turn the facing with the steering, and move the travel toward it by a small amount while drifting or a large amount when gripping.",
    godot: [
      ["CharacterBody2D", gc("characterbody2d")],
      ["lerp_angle", gc("@globalscope", "method-lerp-angle")],
    ],
    unity: [
      ["Mathf.LerpAngle", us("Mathf.LerpAngle")],
      ["Rigidbody2D.linearVelocity", us("Rigidbody2D-linearVelocity")],
    ],
  },
  "tire-grip": {
    note: "Project the velocity onto the car's forward and right directions, shrink the sideways part by the grip each step, then rebuild the velocity from the two parts. Engines have a tyre friction curve for the same job.",
    godot: [
      ["Vector2.project", gc("vector2", "method-project")],
      ["VehicleWheel3D", gc("vehiclewheel3d")],
    ],
    unity: [
      ["Vector3.Project", us("Vector3.Project")],
      ["WheelFrictionCurve", us("WheelFrictionCurve")],
    ],
  },
  "hover-suspension": {
    note: "Cast a ray down from each corner of the craft. Where it is closer to the track than the rest height, apply an upward force at that point: a spring term for the squash plus a damper term for the closing speed.",
    godot: [
      ["RayCast3D", gc("raycast3d")],
      ["RigidBody3D.apply_force", gc("rigidbody3d", "method-apply-force")],
    ],
    unity: [
      ["Physics.Raycast", us("Physics.Raycast")],
      ["Rigidbody.AddForceAtPosition", us("Rigidbody.AddForceAtPosition")],
    ],
  },
  "sense-of-speed": {
    note: "Raise the camera's field of view and pull it back as the speed rises, add a speed-lines overlay and a small camera shake, and use a radial blur on the edges while boosting. None of it changes the car's real speed.",
    godot: [
      ["Camera3D.fov", gc("camera3d", "property-fov")],
      ["ShaderMaterial", gc("shadermaterial")],
    ],
    unity: [
      ["Camera.fieldOfView", us("Camera-fieldOfView")],
      ["Motion Blur (URP)", urp("post-processing-motion-blur")],
    ],
  },
  "wet-streets": {
    note: "Draw the street a second time from a camera mirrored under the ground and read that picture in the ground shader, or use a planar reflection. Blend in the mirror with the Fresnel term, drive puddles from a noise mask, and animate raindrop rings in the normal map.",
    godot: [["ReflectionProbe", gc("reflectionprobe")], SPATIAL_SHADERS],
    unity: [["Reflection Probe", um("class-ReflectionProbe")], SHADER_GRAPH],
  },
  "flow-maps": {
    note: "Paint or bake a small flow texture with the direction in red and green. In the water shader read it, then sample the ripple normal map twice at uv minus flow times a phase, with the two phases half a cycle apart, and blend them by a triangle wave of the phase.",
    godot: [SPATIAL_SHADERS, ["NoiseTexture2D", gc("noisetexture2d")]],
    unity: [SG("Sample-Texture-2D-Node", "Sample Texture 2D node"), SHADER_GRAPH],
  },
  "lightning-bolt": {
    note: "Build the point list in code with midpoint displacement, then draw it as a line with an additive, glowing material. Redraw it on a short flicker timer with a new random seed for each strike.",
    godot: [
      ["Line2D", gc("line2d")],
      ["RandomNumberGenerator", gc("randomnumbergenerator")],
    ],
    unity: [
      ["LineRenderer", us("LineRenderer")],
      ["Random.InitState", us("Random.InitState")],
    ],
  },
  metaballs: {
    note: "Draw each particle as a soft round sprite with additive blending into a render texture. Then show that texture through a shader that keeps only pixels above a threshold, with a smooth edge. That gives the same merging as summing a field per pixel.",
    godot: [["SubViewport", gc("subviewport")], CANVAS_SHADERS],
    unity: [["RenderTexture", us("RenderTexture")], SHADER_GRAPH],
  },
  "sky-scattering": {
    note: "Write it as a sky shader. The view direction is given per pixel, so the loop along it is a few lines. Many games bake the result into a small lookup texture indexed by sun height and view angle, and read that instead.",
    godot: [
      [
        "Sky shaders",
        "https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/sky_shader.html",
      ],
      ["ProceduralSkyMaterial", gc("proceduralskymaterial")],
    ],
    unity: [
      ["Skybox material", "https://docs.unity3d.com/Manual/skyboxes-using.html"],
      ["RenderSettings.skybox", us("RenderSettings-skybox")],
    ],
  },
  "note-highway": {
    note: "Keep the chart as note times. Draw each note at (note time minus the audio position plus the calibration offset), and judge each press by the same difference.",
    godot: [
      ["AudioStreamPlayer.get_playback_position", gc("audiostreamplayer", "method-get-playback-position")],
      ["AudioServer.get_output_latency", gc("audioserver", "method-get-output-latency")],
      ["Sync the gameplay with audio and music", gt("audio/sync_with_audio")],
    ],
    unity: [
      ["AudioSettings.dspTime", us("AudioSettings-dspTime")],
      ["AudioSource.time", us("AudioSource-time")],
    ],
  },
  "final-hit-drama": {
    note: "Each physics step, simulate a copy of the ball a short way ahead. If it reaches the last target, ease the time scale down, zoom the camera to the peg, hold on the touch, then celebrate.",
    godot: [
      ["Engine.time_scale", gc("engine", "property-time-scale")],
      ["Camera2D.zoom", gc("camera2d", "property-zoom")],
      ["Tween", gc("tween")],
    ],
    unity: [
      ["Time.timeScale", us("Time-timeScale")],
      ["Physics2D.Simulate", us("Physics2D.Simulate")],
      ["Time.fixedDeltaTime", us("Time-fixedDeltaTime")],
    ],
  },
  lockstep: {
    note: "Send only player commands, stamped to run a couple of turns ahead. Every machine runs the same fixed-step simulation with a shared random seed and compares checksums.",
    godot: [
      ["High-level multiplayer", gt("networking/high_level_multiplayer")],
      ["RandomNumberGenerator", gc("randomnumbergenerator")],
      ["Fixed-step _physics_process", gc("node", "private-method-physics-process")],
    ],
    unity: [
      ["Random.InitState", us("Random.InitState")],
      ["Time.fixedDeltaTime", us("Time-fixedDeltaTime")],
    ],
  },
  "beat-window": {
    note: "Stamp every press with the audio playback time, not the frame count. Compare it with the nearest beat time and accept the press when the difference is inside the window.",
    godot: [
      ["AudioStreamPlayer.get_playback_position", gc("audiostreamplayer", "method-get-playback-position")],
      ["AudioServer.get_time_since_last_mix", gc("audioserver", "method-get-time-since-last-mix")],
      ["AudioServer.get_output_latency", gc("audioserver", "method-get-output-latency")],
    ],
    unity: [
      ["AudioSettings.dspTime", us("AudioSettings-dspTime")],
      ["AudioSource.time", us("AudioSource-time")],
    ],
  },
  "offline-progress": {
    note: "Save the current UTC time when the game closes. On load, subtract it from now, clamp the result at zero, cap it, and multiply by the income rate.",
    godot: [
      ["Time.get_unix_time_from_system", gc("time", "method-get-unix-time-from-system")],
      ["FileAccess", gc("fileaccess")],
    ],
    unity: [
      ["DateTime.UtcNow", "https://learn.microsoft.com/en-us/dotnet/api/system.datetime.utcnow"],
      ["PlayerPrefs", us("PlayerPrefs")],
    ],
  },
  "trajectory-preview": {
    note: "Keep your own plain step function for the shot: position and velocity in, new position and velocity out. Call it for the real flight and loop it on a copy for the dots. Do not read the physics engine for this: calling the engine ahead would move the real bodies.",
    godot: [
      ["Line2D", gc("line2d")],
      ["PhysicsDirectSpaceState2D", gc("physicsdirectspacestate2d")],
      ["Vector2", gc("vector2")],
    ],
    unity: [
      ["LineRenderer", us("LineRenderer")],
      ["Physics2D.gravity", us("Physics2D-gravity")],
      ["PhysicsScene2D.Simulate", us("PhysicsScene2D.Simulate")],
    ],
  },
  "slide-hop": {
    note: "Keep a state for the slide next to running and air. On entering it, add a small speed and start a cooldown timer. In the slide, use a much smaller deceleration than on foot. When the player jumps, copy the horizontal speed into the air state and do not clamp it to the running limit.",
    godot: [
      ["CharacterBody2D", gc("characterbody2d")],
      ["CharacterBody3D", gc("characterbody3d")],
      ["Timer", gc("timer")],
    ],
    unity: [
      ["Rigidbody2D.linearVelocity", us("Rigidbody2D-linearVelocity")],
      ["CharacterController.Move", us("CharacterController.Move")],
      ["Mathf.MoveTowards", us("Mathf.MoveTowards")],
    ],
  },
  "climb-stamina": {
    note: "Make climbing a state, not a type of surface. While the state runs, subtract stamina every physics step and gate the climb input on the value. Return to the ground state to refill. A big one-off cost, such as a leap, is a single subtraction.",
    godot: [
      ["CharacterBody2D", gc("characterbody2d")],
      ["Timer", gc("timer")],
      ["TextureProgressBar", gc("textureprogressbar")],
    ],
    unity: [
      ["Rigidbody2D.linearVelocity", us("Rigidbody2D-linearVelocity")],
      ["Image (fill amount)", um("script-Image")],
      ["Mathf.Clamp", us("Mathf.Clamp")],
    ],
  },
  "rail-grind": {
    note: "Keep the rail as a curve and the skater's position on it as a single distance. In the air, ask the curve for its closest point each step, and snap when it is near enough. On the rail, add speed times the time to the distance and read the position and direction back from the curve.",
    godot: [
      ["Path2D", gc("path2d")],
      ["Curve2D.get_closest_offset", gc("curve2d", "method-get-closest-offset")],
      ["PathFollow2D", gc("pathfollow2d")],
    ],
    unity: [
      [
        "SplineContainer",
        "https://docs.unity3d.com/Packages/com.unity.splines@2.8/api/UnityEngine.Splines.SplineContainer.html",
      ],
      [
        "SplineUtility.GetNearestPoint",
        "https://docs.unity3d.com/Packages/com.unity.splines@2.8/api/UnityEngine.Splines.SplineUtility.html",
      ],
      ["Vector2.Dot", us("Vector2.Dot")],
    ],
  },
  "hill-diving": {
    note: "Read one button and multiply gravity by a factor while it is held. Build the hills from a height function, and when the player is below it, set the velocity to its part along the slope. Do not add a jump: leaving the ground at a crest follows from the shape of the curve.",
    godot: [
      ["Curve2D", gc("curve2d")],
      ["Input.is_action_pressed", gc("input", "method-is-action-pressed")],
      ["CharacterBody2D", gc("characterbody2d")],
    ],
    unity: [
      [
        "SpriteShapeController",
        "https://docs.unity3d.com/Packages/com.unity.2d.spriteshape@10.0/api/UnityEngine.U2D.SpriteShapeController.html",
      ],
      ["Rigidbody2D.gravityScale", us("Rigidbody2D-gravityScale")],
      ["Vector2.Dot", us("Vector2.Dot")],
    ],
  },
  "offscreen-mercy": {
    note: "Not an engine feature. Each frame, ask the engine whether the enemy is inside the camera view. Multiply the enemy's attack charge by a small number when it is not, and by one when it is.",
    godot: [
      ["VisibleOnScreenNotifier2D", gc("visibleonscreennotifier2d")],
      ["Camera2D", gc("camera2d")],
    ],
    unity: [
      ["Renderer.isVisible", us("Renderer-isVisible")],
      ["GeometryUtility.TestPlanesAABB", us("GeometryUtility.TestPlanesAABB")],
    ],
  },
  "hidden-difficulty": {
    note: "Not an engine feature. Keep a float rank in a manager script, nudge and clamp it after each encounter, and have every enemy read it when it spawns or decides to attack, for example to scale its speed, its attack delay and its damage.",
    godot: [
      ["Autoload singletons", gt("scripting/singletons_autoload")],
      ["clampf", gc("@globalscope", "method-clampf")],
    ],
    unity: [
      ["ScriptableObject", us("ScriptableObject")],
      ["Mathf.Clamp", us("Mathf.Clamp")],
    ],
  },
  "first-shot-misses": {
    note: "Not an engine feature. Give each enemy a seen-by-player flag. On its first shot, if the flag is false and the target is outside the player's view cone, add a sideways offset of a metre or two to the aim point. Set the flag when the enemy enters the view cone or has fired once.",
    godot: [
      ["Vector2.angle_to", gc("vector2", "method-angle-to")],
      ["VisibleOnScreenNotifier2D", gc("visibleonscreennotifier2d")],
    ],
    unity: [
      ["Vector3.Angle", us("Vector3.Angle")],
      ["Renderer.isVisible", us("Renderer-isVisible")],
    ],
  },
  "pickup-magnet": {
    note: "Put an Area2D or trigger sphere of the magnet radius on the player. When a pickup enters it, set a hooked flag on the pickup. In its update, move it toward the player at a speed that grows with the time since it was hooked, and collect it when it is a few pixels away.",
    godot: [
      ["Area2D", gc("area2d")],
      ["Node2D.global_position", gc("node2d", "property-global-position")],
    ],
    unity: [
      ["OnTriggerEnter2D", us("MonoBehaviour.OnTriggerEnter2D")],
      ["Vector2.MoveTowards", us("Vector2.MoveTowards")],
    ],
  },
  "smart-loot": {
    note: "Not an engine feature. When the crate breaks, read the player's current health and ammo, turn each into a need between 0 and 1 against its target, and pick the drop with a weighted random roll over those needs. Instantiate the chosen pickup at the crate.",
    godot: [
      ["RandomNumberGenerator.rand_weighted", gc("randomnumbergenerator", "method-rand-weighted")],
      ["PackedScene.instantiate", gc("packedscene", "method-instantiate")],
    ],
    unity: [
      ["Random.value", us("Random-value")],
      ["Object.Instantiate", us("Object.Instantiate")],
    ],
  },
  "seeded-galaxy": {
    note: "No engine feature. Mix the seed and the object's index into one number, start a small random generator from it, and read values in a fixed order. Do not use a shared global generator, because anything else that draws a number would shift every object after it.",
    godot: [
      ["RandomNumberGenerator", gc("randomnumbergenerator")],
      ["RandomNumberGenerator.seed", gc("randomnumbergenerator", "property-seed")],
    ],
    unity: [
      ["Random.InitState", us("Random.InitState")],
      ["Random.Range", us("Random.Range")],
    ],
  },
  "bsp-dungeon": {
    note: "No engine feature. Keep the pieces as a small tree of rectangles (Rect2i or RectInt), split them in a loop, place one room in each leaf, then write the rooms and corridors into your tile layer.",
    godot: [
      ["Rect2i", gc("rect2i")],
      ["TileMapLayer", gc("tilemaplayer")],
      ["RandomNumberGenerator", gc("randomnumbergenerator")],
    ],
    unity: [
      ["RectInt", us("RectInt")],
      ["Tilemap", us("Tilemaps.Tilemap")],
      ["Random.InitState", us("Random.InitState")],
    ],
  },
  "poisson-disk": {
    note: "No engine feature. Keep a grid with one cell per r divided by the square root of two, plant a first point, and grow from active points by trying spots between r and 2r away. The grid keeps each check to a handful of cells.",
    godot: [
      ["RandomNumberGenerator", gc("randomnumbergenerator")],
      ["PackedVector2Array", gc("packedvector2array")],
      ["Vector2.distance_to", gc("vector2", "method-distance-to")],
    ],
    unity: [
      ["Random.insideUnitCircle", us("Random-insideUnitCircle")],
      ["Vector2.Distance", us("Vector2.Distance")],
      ["Random.InitState", us("Random.InitState")],
    ],
  },
  "floor-layout": {
    note: "No engine feature. Keep a plain grid of room flags, grow it with a queue, and count each room's neighbours to find the dead ends. Spawn the scene for each room from that grid when the player walks through a door.",
    godot: [
      ["Vector2i", gc("vector2i")],
      ["RandomNumberGenerator", gc("randomnumbergenerator")],
      ["AStarGrid2D", gc("astargrid2d")],
    ],
    unity: [
      ["Vector2Int", us("Vector2Int")],
      ["Random.InitState", us("Random.InitState")],
    ],
  },
  "marching-squares": {
    note: "No engine feature. Keep the density numbers in your own array, look up one of 16 shapes for each square from its four corners, and build a mesh or polygon from the result. Rebuild only the squares the digging touched.",
    godot: [
      ["ArrayMesh", gc("arraymesh")],
      ["Polygon2D", gc("polygon2d")],
      ["lerp", gc("@globalscope", "method-lerp")],
    ],
    unity: [
      ["Mesh", us("Mesh")],
      ["Mathf.InverseLerp", us("Mathf.InverseLerp")],
      ["PolygonCollider2D.SetPath", us("PolygonCollider2D.SetPath")],
    ],
  },
  "river-life": {
    note: "Keep one position and velocity per fish on the river’s horizontal plane. Add a short outward acceleration after a splash, then turn the mesh towards its new velocity. Bend the tail in the vertex shader.",
    godot: [["Vector2.distance_to", gc("vector2", "method-distance-to")], SPATIAL_SHADERS],
    unity: [["Vector2.Distance", us("Vector2.Distance")], SHADER_GRAPH],
  },
  "dynamic-river-flow": {
    note: "Sample the velocity at each leaf, take half a step and sample again. Use that second velocity for the whole step. Pass the same rock centre and radius to the water shader.",
    godot: [["Vector2.dot", gc("vector2", "method-dot")], SPATIAL_SHADERS],
    unity: [["Vector2.Dot", us("Vector2.Dot")], SHADER_GRAPH],
  },
  "water-flow": {
    note: "Keep arrays for ground height and water depth. Accumulate transfers in a third array, limiting their sum to the water available in each cell. Upload the new heights and depths to displace the two grids for the valley and its water.",
    godot: [
      ["Image.set_pixel", gc("image", "method-set-pixel")],
      ["ImageTexture.update", gc("imagetexture", "method-update")],
      ["Shader", gc("shader")],
    ],
    unity: [
      ["Texture2D.SetPixelData", us("Texture2D.SetPixelData")],
      ["Texture2D.Apply", us("Texture2D.Apply")],
      ["ComputeShader", us("ComputeShader")],
    ],
  },
  "tile-water": {
    note: "Keep one float per tile. Each fixed step, loop over the tiles from the bottom row up: move min(amount, room below) down, and if the tile is resting on ground or a full tile, move a third of the difference to each side neighbour that holds less. Do it a few times per frame so it settles. Draw a short rectangle per tile, tall as the amount.",
    godot: [
      ["TileMapLayer", gc("tilemaplayer")],
      ["TileMapLayer.set_cell", gc("tilemaplayer", "method-set-cell")],
      ["TileMapLayer.get_cell_tile_data", gc("tilemaplayer", "method-get-cell-tile-data")],
    ],
    unity: [
      ["Tilemap", us("Tilemaps.Tilemap")],
      ["Tilemap.SetTile", us("Tilemaps.Tilemap.SetTile")],
      ["Tilemap.GetTile", us("Tilemaps.Tilemap.GetTile")],
    ],
  },
  "cloth-cape": {
    note: "Keep two arrays of positions, current and previous. Each fixed step, move every free point by its last move plus gravity and wind, then loop over the links a few times, pushing each pair back to its rest length and resetting the pinned points. Draw the grid as a triangle mesh and update its vertices every frame. Engines also ship a cloth component, which does the same thing for you.",
    godot: [
      ["MeshInstance3D", gc("meshinstance3d")],
      ["ArrayMesh", gc("arraymesh")],
      ["SoftBody3D", gc("softbody3d")],
    ],
    unity: [
      ["Cloth", us("Cloth")],
      ["Mesh.SetVertices", us("Mesh.SetVertices")],
      ["Mesh.RecalculateNormals", us("Mesh.RecalculateNormals")],
    ],
  },
  "truss-bridge": {
    note: "Joints are bodies and beams are springs. Each fixed step, for every beam, measure the two joints' distance against the beam's own length, push or pull the joints with a force that grows with the stretch, and remove the beam when the stretch passes its limit. Keep the stretch as a number per beam so you can colour it. Use many small steps, because stiff springs blow up with big ones.",
    godot: [
      ["DampedSpringJoint2D", gc("dampedspringjoint2d")],
      ["PinJoint2D", gc("pinjoint2d")],
      ["RigidBody2D", gc("rigidbody2d")],
    ],
    unity: [
      ["SpringJoint2D", us("SpringJoint2D")],
      ["HingeJoint2D", us("HingeJoint2D")],
      ["Joint2D.breakForce", us("Joint2D-breakForce")],
    ],
  },
  "structural-collapse": {
    note: "Keep the building as a grid of blocks. After each destruction, flood fill from the blocks that touch the ground and mark what you reach. Flood fill again from each unmarked block to find its piece, remove those blocks from the grid, and spawn one rigid body with a collider for the piece. When a piece comes to rest, write its blocks back into the grid.",
    godot: [
      ["RigidBody2D", gc("rigidbody2d")],
      ["TileMapLayer.get_used_cells", gc("tilemaplayer", "method-get-used-cells")],
      ["TileMapLayer.erase_cell", gc("tilemaplayer", "method-erase-cell")],
    ],
    unity: [
      ["Rigidbody2D", us("Rigidbody2D")],
      ["Tilemap.SetTile", us("Tilemaps.Tilemap.SetTile")],
      ["CompositeCollider2D", us("CompositeCollider2D")],
    ],
  },
  "hex-grid": {
    note: "Both engines can draw a hex tile map, but they store offset coordinates. Convert a cell to cube coordinates for distance, rings and lines, and back again to read the map.",
    godot: [
      ["TileSet", gc("tileset")],
      ["TileMapLayer", gc("tilemaplayer")],
    ],
    unity: [
      ["Grid", us("Grid")],
      ["GridLayout.CellLayout", us("GridLayout.CellLayout")],
    ],
  },
  "conveyor-belts": {
    note: "Both engines can push bodies along with a moving surface, which is fine for a handful of crates. For a factory, keep item numbers along each lane as in this lesson and draw sprites from them.",
    godot: [
      ["StaticBody2D", gc("staticbody2d")],
      ["PathFollow2D", gc("pathfollow2d")],
    ],
    unity: [
      ["SurfaceEffector2D", us("SurfaceEffector2D")],
      ["SurfaceEffector2D.speed", us("SurfaceEffector2D-speed")],
    ],
  },
  "sim-needs": {
    note: "Neither engine ships need-based AI. Make each need a float, give each object a small data resource listing its adverts, and loop over the objects in range to find the best score. Use pathfinding only for the winner.",
    godot: [
      ["Resource", gc("resource")],
      ["NavigationAgent2D", gc("navigationagent2d")],
    ],
    unity: [
      ["ScriptableObject", us("ScriptableObject")],
      ["NavMeshAgent", us("AI.NavMeshAgent")],
    ],
  },
  mazing: {
    note: "Neither engine has a tower-defence grid. Keep the map as a grid with solid cells, run a search before accepting each tower, and refuse it if the entrance cannot reach the exit.",
    godot: [
      ["AStarGrid2D", gc("astargrid2d")],
      ["AStarGrid2D.set_point_solid", gc("astargrid2d", "method-set-point-solid")],
    ],
    unity: [
      ["NavMesh.CalculatePath", us("AI.NavMesh.CalculatePath")],
      ["NavMeshObstacle", us("AI.NavMeshObstacle")],
    ],
  },
  "pheromone-trails": {
    note: "No engine ships this. Keep the scent as a grid of floats, let each ant read and write the cells around it, and multiply the whole grid by a little less than one each step. To draw it, write the grid into an image and show that as a texture.",
    godot: [
      ["Image", gc("image")],
      ["ImageTexture", gc("imagetexture")],
    ],
    unity: [
      ["Texture2D", us("Texture2D")],
      ["Texture2D.SetPixelData", us("Texture2D.SetPixelData")],
    ],
  },
  "voxel-smoke": {
    note: "Neither engine ships smoke that fills a room. Keep your own grid of cells, flood-fill it from the grenade, and upload it as a 3D texture each time it changes. Draw it with a ray-marching shader, or in Godot feed the texture to a FogVolume's fog shader and let the engine's volumetric fog do the marching.",
    godot: [
      ["FogVolume", gc("fogvolume")],
      ["ImageTexture3D", gc("imagetexture3d")],
    ],
    unity: [
      ["Texture3D", us("Texture3D")],
      ["Physics.OverlapBox", us("Physics.OverlapBox")],
    ],
  },
  "terrain-breath": {
    note: "Store four float arrays on the same grid—rock, sand, water and lava—and pack them into RGBA channels of a texture uploaded each frame. Each fixed step, relax sand slopes steeper than a talus threshold, pass water and lava to lower neighbours, and convert overlapping lava and water cells straight into permanent rock height plus steam. A terrain or full-screen heightfield shader draws the four layers.",
    godot: [
      ["Image.set_pixel", gc("image", "method-set-pixel")],
      ["ImageTexture.update", gc("imagetexture", "method-update")],
      ["RenderingDevice", gc("renderingdevice")],
    ],
    unity: [
      ["ComputeShader", us("ComputeShader")],
      ["TerrainData.SetHeights", us("TerrainData.SetHeights")],
      ["Texture2D.SetPixelData", us("Texture2D.SetPixelData")],
    ],
  },
  "god-hand": {
    note: "Raycast from the cursor onto the terrain to place the hand and its ground shadow. On grab, pull the rigidbody toward the hand with a damped spring force (k * (target - pos) - d * vel) so heavy props sag naturally. Keep a fixed-size ring buffer of the last 5–8 pointer world positions and timestamps; on release, set the body's launch velocity to a weighted average across the buffer instead of the final frame alone.",
    godot: [
      ["RigidBody3D", gc("rigidbody3d")],
      ["PhysicsDirectSpaceState3D.intersect_ray", gc("physicsdirectspacestate3d", "method-intersect-ray")],
      ["Generic6DOFJoint3D", gc("generic6dofjoint3d")],
    ],
    unity: [
      ["Rigidbody.AddForce", us("Rigidbody.AddForce")],
      ["SpringJoint", us("SpringJoint")],
      ["Physics.Raycast", us("Physics.Raycast")],
    ],
  },
  "creature-training": {
    note: "Store a weight float per action and a decaying eligibility trace (last_action, trace = exp(-decay * dt)). Pick actions via softmax over the weights so habits stay organic rather than robotic. When the player pets or slaps, add or subtract learning_rate * trace to the traced action's weight, and map the net moral weight to blendshapes, material tint, or animation sets.",
    godot: [
      ["NavigationAgent3D", gc("navigationagent3d")],
      ["AnimationTree", gc("animationtree")],
      ["Curve", gc("curve")],
    ],
    unity: [
      ["NavMeshAgent", us("AI.NavMeshAgent")],
      ["Animator.SetFloat", us("Animator.SetFloat")],
      ["SkinnedMeshRenderer.SetBlendShapeWeight", us("SkinnedMeshRenderer.SetBlendShapeWeight")],
    ],
  },
  "retro-isometric": {
    note: "Lock an orthographic camera at an asymmetric trimetric angle in Blender and render buildings twice—with roofs/front walls intact and hidden—alongside a linear depth pass. Quantise the final viewport to a crisp integer pixel grid with nearest-neighbour sampling and Bayer ordered dithering, and use the camera's inverse ground matrix to lay down a hex grid and map clicks to world coordinates.",
    godot: [
      ["Camera3D.PROJECTION_ORTHOGONAL", gc("camera3d", "enum-projectiontype")],
      ["SubViewport", gc("subviewport")],
      ["CanvasItem.texture_filter", gc("canvasitem", "property-texture-filter")],
    ],
    unity: [
      ["Camera.orthographic", us("Camera-orthographic")],
      ["FilterMode.Point", us("FilterMode.Point")],
      ["PixelPerfectCamera", us("U2D.PixelPerfectCamera")],
    ],
  },
  "painted-isometric": {
    note: "Lock an orthographic camera. Paint over a blockout or trace the visible planes of an existing painting. Pack height and the two horizontal components of the surface normal into a lossless data texture. Disable colour conversion and mipmaps on that texture. Reconstruct the scene position from each pixel’s height, then compare it with the moving character at the same screen coordinate.",
    godot: [
      ["CanvasTexture", gc("canvastexture")],
      ["PointLight2D", gc("pointlight2d")],
      ["ShaderMaterial", gc("shadermaterial")],
    ],
    unity: [
      ["Light2D", us("Rendering.Universal.Light2D")],
      ["SpriteRenderer", us("SpriteRenderer")],
      ["CommandBuffer", us("Rendering.CommandBuffer")],
    ],
  },
  "point-scan": {
    note: "Batch many copies of one small point mesh. Keep colour and position per sample so the scan can advance without rebuilding the cave.",
    godot: [["MultiMeshInstance3D", gc("multimeshinstance3d")]],
    unity: [["Graphics.RenderMeshInstanced", us("Graphics.RenderMeshInstanced")]],
  },
  "ink-reveal": {
    note: "Pass splash centres to a material in the same coordinate system as the surface positions. Compare squared distances with squared radii.",
    godot: [["ShaderMaterial", gc("shadermaterial")]],
    unity: [["Material.SetVectorArray", us("Material.SetVectorArray")]],
  },
  "proximity-score": {
    note: "Convert the preview position into map coordinates before testing distances. Cache contributions until the candidate or its neighbours move.",
    godot: [["Vector2", gc("vector2")]],
    unity: [["Vector2.Distance", us("Vector2.Distance")]],
  },
  "edge-matching": {
    note: "Store six terrain IDs in clockwise order. Keep the rotation as a separate integer so you can test a placement without editing the map.",
    godot: [["TileMapLayer", gc("tilemaplayer")]],
    unity: [["Tilemaps.Tilemap", us("Tilemaps.Tilemap")]],
  },
  "soil-recovery": {
    note: "Two one-bit layers are enough to track coverage. Update only the cells touched by the old and new sprinkler footprints.",
    godot: [["Image", gc("image")]],
    unity: [["Texture2D.SetPixels32", us("Texture2D.SetPixels32")]],
  },
  "route-crossing": {
    note: "Handle a shared port separately from a crossing. Decide explicitly whether two links can lie on the same line.",
    godot: [["Geometry2D", gc("geometry2d")]],
    unity: [["Vector2", us("Vector2")]],
  },
  "merge-order": {
    note: "Store arrival ticks separately from the curve that draws each approach. Break ties with a stable car ID.",
    godot: [["PathFollow2D", gc("pathfollow2d")]],
    unity: [["Mathf.MoveTowards", us("Mathf.MoveTowards")]],
  },
  "log-rolling": {
    note: "Test the leading cells of a piece on an integer grid. Once the final cell is known, animate the move in one pass.",
    godot: [["Vector2i", gc("vector2i")]],
    unity: [["Vector2Int", us("Vector2Int")]],
  },
  "body-support": {
    note: "Keep segments as an array of offsets from one origin. Test the translated set before changing that origin.",
    godot: [["Vector2i", gc("vector2i")]],
    unity: [["Vector2Int", us("Vector2Int")]],
  },
  "nested-rooms": {
    note: "Compose a child transform with its parent. Stop recursion when the child becomes smaller than a pixel.",
    godot: [["Transform2D", gc("transform2d")]],
    unity: [["Matrix4x4.TRS", us("Matrix4x4.TRS")]],
  },
  "air-combo": {
    note: "Send distinct events for a target and a landing. Consume each target once so consecutive overlap frames cannot score twice.",
    godot: [["Area2D", gc("area2d")]],
    unity: [["MonoBehaviour.OnTriggerEnter2D", us("MonoBehaviour.OnTriggerEnter2D")]],
  },
  "ceiling-run": {
    note: "Track speed along the surface tangent and change to falling when that speed runs out.",
    godot: [["CharacterBody2D", gc("characterbody2d")]],
    unity: [["Rigidbody2D.linearVelocity", us("Rigidbody2D-linearVelocity")]],
  },
  "thrust-vector": {
    note: "Apply acceleration along the current local forward axis during the physics update. Keep angular input independent of velocity.",
    godot: [["RigidBody2D", gc("rigidbody2d")]],
    unity: [["Rigidbody2D.AddForce", us("Rigidbody2D.AddForce")]],
  },
  "mass-propulsion": {
    note: "Use the old mass and velocity to compute the split before changing either body. Scale the drawing by the square root of the mass ratio.",
    godot: [["RigidBody2D", gc("rigidbody2d")]],
    unity: [["Rigidbody2D.mass", us("Rigidbody2D-mass")]],
  },
  "orbital-beat": {
    note: "Read the track clock once per frame. Use the same timestamp for the orbit and the input window.",
    godot: [["AudioStreamPlayer", gc("audiostreamplayer")]],
    unity: [["AudioSettings.dspTime", us("AudioSettings-dspTime")]],
  },
  "beat-platforms": {
    note: "Use one playback position for every platform. Convert the offset into beats before wrapping the phase.",
    godot: [["AudioStreamPlayer", gc("audiostreamplayer")]],
    unity: [["AudioSettings.dspTime", us("AudioSettings-dspTime")]],
  },
  "loop-memory": {
    note: "Separate the inventory from the scene objects you recreate. Start each pair of trips with fresh runtime data.",
    godot: [["Resource", gc("resource")]],
    unity: [["ScriptableObject", us("ScriptableObject")]],
  },
  "shared-input": {
    note: "Sample movement once per physics tick and resolve a separate displacement for each actor.",
    godot: [["CharacterBody2D", gc("characterbody2d")]],
    unity: [["Collider2D.Cast", us("Collider2D.Cast")]],
  },
  "instruction-tape": {
    note: "Represent each row as an array of instructions. Read all commands on a tick before applying any transfers.",
    godot: [["Timer", gc("timer")]],
    unity: [["Time.fixedDeltaTime", us("Time-fixedDeltaTime")]],
  },
  "light-exposure": {
    note: "Track the union of lit areas. Leaving one circle while still in another should keep the crew in light.",
    godot: [["Area2D", gc("area2d")]],
    unity: [["Physics2D.OverlapCircle", us("Physics2D.OverlapCircle")]],
  },
  "posture-health": {
    note: "Play the walk as the base and blend the hurt poses over it, with the health as the blend amount. In Godot use a blend space or an add node in an AnimationTree. In Unity use a blend tree or a second animator layer with a mask for the arm.",
    godot: [["AnimationTree", gc("animationtree")]],
    unity: [
      ["Animator.SetFloat", us("Animator.SetFloat")],
      ["Animator", us("Animator")],
    ],
  },
  "ammo-on-the-gun": {
    note: "Give the magazine one child object for each round and hide them from the front. For the digits, draw a small interface into a texture and put that on the gun. In Unity a world-space canvas works too.",
    godot: [
      ["SubViewport", gc("subviewport")],
      ["MultiMesh", gc("multimesh")],
    ],
    unity: [
      ["Canvas", um("class-Canvas")],
      ["RenderTexture", us("RenderTexture")],
    ],
  },
  "paper-map": {
    note: "Make the map and the hands children of the camera and raise them with a short animation. If the map has to change, draw it into a texture. Leave the time scale alone, because the world should keep moving.",
    godot: [
      ["Camera3D", gc("camera3d")],
      ["SubViewport", gc("subviewport")],
      ["Tween", gc("tween")],
    ],
    unity: [
      ["Transform.SetParent", us("Transform.SetParent")],
      ["Camera.targetTexture", us("Camera-targetTexture")],
    ],
  },
  "fading-campfire": {
    note: "Keep the fuel in one script. Each frame, use it to set the range and brightness of the light, the size of the particles and the distance the creatures keep.",
    godot: [
      ["Light3D", gc("light3d")],
      ["GPUParticles3D", gc("gpuparticles3d")],
    ],
    unity: [
      ["Light", us("Light")],
      ["ParticleSystem", us("ParticleSystem")],
    ],
  },
  "coin-trail": {
    note: "Write a small editor script that places the coins from the player's own speed, jump and gravity, and run it again when one of them changes. Don't place them by hand.",
    godot: [
      ["Curve2D", gc("curve2d")],
      ["PackedScene.instantiate", gc("packedscene", "method-instantiate")],
    ],
    unity: [
      ["Object.Instantiate", us("Object.Instantiate")],
      ["Physics2D.gravity", us("Physics2D-gravity")],
    ],
  },
  "climbable-colour": {
    note: "Give the useful objects a shader with a mark amount from 0 to 1, and work it out from the distance to the player. Sending the player's position to the shader lets the shader do it for every object at once.",
    godot: [["ShaderMaterial", gc("shadermaterial")], SPATIAL_SHADERS],
    unity: [["Material.SetVector", us("Material.SetVector")], SHADER_GRAPH],
  },
  "character-glance": {
    note: "Find the targets with a sphere check, then turn the head bone after the animation has run, with a limit on the angle. Turn the eyes separately and faster.",
    godot: [
      ["Area3D", gc("area3d")],
      ["AnimationTree", gc("animationtree")],
    ],
    unity: [
      ["Physics.OverlapSphere", us("Physics.OverlapSphere")],
      ["Quaternion.Slerp", us("Quaternion.Slerp")],
    ],
  },
  "trap-demonstration": {
    note: "Let the trap react to anything that enters its trigger, not only to the player. Then the one who goes first needs no special code. Move it along the path by the player's position plus a distance.",
    godot: [
      ["Area3D", gc("area3d")],
      ["AnimatableBody2D", gc("animatablebody2d")],
    ],
    unity: [
      ["OnTriggerEnter", us("MonoBehaviour.OnTriggerEnter")],
      ["Vector3.MoveTowards", us("Vector3.MoveTowards")],
    ],
  },
  "scorch-marks": {
    note: "Put decals on the floor and set their size from the same number as the hazard's trigger. For marks that appear during play, draw into a texture that the floor shader reads.",
    godot: [
      ["Decal", gc("decal")],
      ["Area3D", gc("area3d")],
    ],
    unity: [
      ["Texture2D.SetPixels", us("Texture2D.SetPixels")],
      ["OnTriggerEnter", us("MonoBehaviour.OnTriggerEnter")],
    ],
  },
  "safe-first-try": {
    note: "Not an engine feature. Make the crumbling stone one scene or prefab, so that it looks and behaves the same in every room. It waits after the first touch, turns off its collision, falls and comes back.",
    godot: [
      ["Timer", gc("timer")],
      ["CollisionShape2D.disabled", gc("collisionshape2d", "property-disabled")],
    ],
    unity: [
      ["WaitForSeconds", us("WaitForSeconds")],
      ["Behaviour.enabled", us("Behaviour-enabled")],
    ],
  },
  "tilt-the-floor": {
    note: "Leave the level still. Turn the gravity vector by the lean, and rotate the camera around the ball by the same angle. A ball on a floor that really rotates tends to jitter or sink in.",
    godot: [
      ["PhysicsServer3D.area_set_param", gc("physicsserver3d", "method-area-set-param")],
      ["RigidBody3D", gc("rigidbody3d")],
    ],
    unity: [
      ["Physics.gravity", us("Physics-gravity")],
      ["Transform.RotateAround", us("Transform.RotateAround")],
    ],
  },
  "axe-recall": {
    note: "Turn the physics off for the way back and move the axe in code along a curve with three points. Read the hand's position from a bone on every frame, and parent the axe to it at the end.",
    godot: [
      ["Vector3.bezier_interpolate", gc("vector3", "method-bezier-interpolate")],
      ["BoneAttachment3D", gc("boneattachment3d")],
    ],
    unity: [
      ["Quaternion.Slerp", us("Quaternion.Slerp")],
      ["Transform.SetParent", us("Transform.SetParent")],
    ],
  },
  "unseen-statues": {
    note: "Both engines can tell you when an object is on screen, but not whether a wall hides it. For the new place, test a box of the statue's size against the camera before you move it.",
    godot: [
      ["VisibleOnScreenNotifier3D", gc("visibleonscreennotifier3d")],
      ["Camera3D.get_frustum", gc("camera3d", "method-get-frustum")],
    ],
    unity: [
      ["GeometryUtility.TestPlanesAABB", us("GeometryUtility.TestPlanesAABB")],
      ["Renderer.isVisible", us("Renderer-isVisible")],
    ],
  },
  "open-the-airlock": {
    note: "Not an engine feature. Keep the rooms and doors as plain data, update them a few times a second and let the scene only show the result.",
    godot: [
      ["Timer", gc("timer")],
      ["Resource", gc("resource")],
    ],
    unity: [
      ["ScriptableObject", us("ScriptableObject")],
      ["MonoBehaviour.FixedUpdate", us("MonoBehaviour.FixedUpdate")],
    ],
  },
  "mirror-shield": {
    note: "Both engines have a function that reflects a direction. Cast in a loop with a limit, start each ray slightly off the surface and draw the points as a line. Note that Godot's bounce does this, while its reflect does something else.",
    godot: [
      ["Vector3.bounce", gc("vector3", "method-bounce")],
      ["RayCast3D", gc("raycast3d")],
    ],
    unity: [
      ["Vector3.Reflect", us("Vector3.Reflect")],
      ["Physics.Raycast", us("Physics.Raycast")],
      ["LineRenderer", us("LineRenderer")],
    ],
  },
  "coaster-speed": {
    note: "Put the track in a curve and move along it by distance. Keep the speed in your own script and leave the physics engine out of it.",
    godot: [
      ["PathFollow3D", gc("pathfollow3d")],
      ["Curve3D.sample_baked_with_rotation", gc("curve3d", "method-sample-baked-with-rotation")],
    ],
    unity: [["Splines package", "https://docs.unity3d.com/Packages/com.unity.splines@2.6/manual/index.html"]],
  },
  "catch-bar": {
    note: "Not an engine feature. Two numbers for the bar, two for the fish and one for the meter. Update them in the fixed step, so that the fight is the same at every frame rate.",
    godot: [
      ["Input.is_action_pressed", gc("input", "method-is-action-pressed")],
      ["TextureProgressBar", gc("textureprogressbar")],
    ],
    unity: [
      ["Input.GetButton", us("Input.GetButton")],
      ["Mathf.Clamp01", us("Mathf.Clamp01")],
    ],
  },
  "points-of-sail": {
    note: "Draw the speed for each angle as a curve in the editor, so that you can tune it by hand. Read it with the angle between the bow and the wind.",
    godot: [
      ["Curve.sample", gc("curve", "method-sample")],
      ["Vector3.signed_angle_to", gc("vector3", "method-signed-angle-to")],
    ],
    unity: [
      ["AnimationCurve.Evaluate", us("AnimationCurve.Evaluate")],
      ["Vector3.SignedAngle", us("Vector3.SignedAngle")],
    ],
  },
  "party-trail": {
    note: "Keep the trail in an array on the leader. The followers read from it and need no collision of their own.",
    godot: [
      ["PackedVector2Array", gc("packedvector2array")],
      ["AnimatedSprite2D", gc("animatedsprite2d")],
    ],
    unity: [
      ["Vector2.Distance", us("Vector2.Distance")],
      ["Physics2D.IgnoreCollision", us("Physics2D.IgnoreCollision")],
    ],
  },
  "drawn-runes": {
    note: "Read the pointer's movement as events and not once per frame, or a fast stroke loses its corners.",
    godot: [
      ["InputEventMouseMotion", gc("inputeventmousemotion")],
      ["Line2D", gc("line2d")],
    ],
    unity: [
      ["LineRenderer", us("LineRenderer")],
      ["Input.mousePosition", us("Input-mousePosition")],
    ],
  },
  "traffic-jams": {
    note: "Sort the cars on each lane once, so that every car knows its neighbour by index and needs no search.",
    godot: [
      ["PathFollow2D", gc("pathfollow2d")],
      ["Curve2D", gc("curve2d")],
    ],
    unity: [
      ["Mathf.MoveTowards", us("Mathf.MoveTowards")],
      ["Time.deltaTime", us("Time-deltaTime")],
    ],
  },
  "wall-kicks": {
    note: "Store the kicks as data, one row for each turn, and test them with the same function that tests a normal move.",
    godot: [
      ["Vector2i", gc("vector2i")],
      ["TileMapLayer.get_cell_source_id", gc("tilemaplayer", "method-get-cell-source-id")],
    ],
    unity: [
      ["Vector2Int", us("Vector2Int")],
      ["Tilemap.GetTile", us("Tilemaps.Tilemap.GetTile")],
    ],
  },
  "carry-together": {
    note: "Parent the helpers to slots on the thing while they carry, and hand them back to their own movement when it arrives.",
    godot: [
      ["PathFollow2D", gc("pathfollow2d")],
      ["Node.reparent", gc("node", "method-reparent")],
    ],
    unity: [
      ["Transform.SetParent", us("Transform.SetParent")],
      ["NavMeshAgent", us("AI.NavMeshAgent")],
    ],
  },
  "take-cover": {
    note: "Bake the four sides into the grid when the map loads, and update only the neighbours when a crate is destroyed.",
    godot: [
      ["AStarGrid2D", gc("astargrid2d")],
      ["Vector2i", gc("vector2i")],
    ],
    unity: [
      ["Vector2.Dot", us("Vector2.Dot")],
      ["Physics.Raycast", us("Physics.Raycast")],
    ],
  },
  "bomb-cross": {
    note: "Keep the bombs in the same grid as the walls, so the blast needs no collision checks at all.",
    godot: [
      ["TileMapLayer.get_used_cells", gc("tilemaplayer", "method-get-used-cells")],
      ["Timer", gc("timer")],
    ],
    unity: [
      ["Tilemap.GetTile", us("Tilemaps.Tilemap.GetTile")],
      ["Coroutines", um("Coroutines")],
    ],
  },
  "quarter-circle": {
    note: "Record directions in the fixed step and not per drawn frame, so the same motion works at every frame rate.",
    godot: [
      ["Input.get_vector", gc("input", "method-get-vector")],
      ["Input.is_action_just_pressed", gc("input", "method-is-action-just-pressed")],
    ],
    unity: [
      ["Input.GetButtonDown", us("Input.GetButtonDown")],
      ["MonoBehaviour.FixedUpdate", us("MonoBehaviour.FixedUpdate")],
    ],
  },
  "who-to-shoot": {
    note: "Ask the physics engine who is in reach, then score only those. Don't loop over the whole wave for every tower.",
    godot: [
      ["Area2D", gc("area2d")],
      ["PathFollow2D", gc("pathfollow2d")],
    ],
    unity: [
      ["Physics2D.OverlapCircleAll", us("Physics2D.OverlapCircleAll")],
      ["Vector2.Distance", us("Vector2.Distance")],
    ],
  },
  "cut-the-rope": {
    note: "Built-in joints work for one rope. For many, a small solver of your own is steadier and cheaper.",
    godot: [
      ["PinJoint2D", gc("pinjoint2d")],
      ["Line2D", gc("line2d")],
    ],
    unity: [
      ["DistanceJoint2D", us("DistanceJoint2D")],
      ["LineRenderer.SetPositions", us("LineRenderer.SetPositions")],
    ],
  },
  "first-click-safe": {
    note: "Seed the board after the click, and save the seed together with the click if you want to replay a game.",
    godot: [
      ["TileMapLayer", gc("tilemaplayer")],
      ["Array.shuffle", gc("array", "method-shuffle")],
    ],
    unity: [
      ["Random.Range", us("Random.Range")],
      ["Tilemap.SetTile", us("Tilemaps.Tilemap.SetTile")],
    ],
  },
  "look-down-the-lane": {
    note: "Keep one array of enemies for each lane. When someone changes lanes, move them between the arrays in one place.",
    godot: [
      ["RayCast2D", gc("raycast2d")],
      ["Timer", gc("timer")],
    ],
    unity: [
      ["Physics2D.Raycast", us("Physics2D.Raycast")],
      ["Coroutines", um("Coroutines")],
    ],
  },
  "lemming-jobs": {
    note: "Keep the ground as a bitmap and test a few pixels for each walker. Physics bodies are too much for this.",
    godot: [
      ["BitMap", gc("bitmap")],
      ["Image.set_pixel", gc("image", "method-set-pixel")],
    ],
    unity: [
      ["Texture2D.SetPixels32", us("Texture2D.SetPixels32")],
      ["Texture2D.GetPixel", us("Texture2D.GetPixel")],
    ],
  },
  "push-the-attack": {
    note: "Work out the target tile from the enemy's place every time you need it. A stored tile will be wrong after the first push.",
    godot: [
      ["Vector2i", gc("vector2i")],
      ["TileMapLayer.set_cell", gc("tilemaplayer", "method-set-cell")],
    ],
    unity: [
      ["Vector2Int", us("Vector2Int")],
      ["Tilemap.SetColor", us("Tilemaps.Tilemap.SetColor")],
    ],
  },
  "branching-map": {
    note: "Save the seed and not the map. The same walkers will draw it again.",
    godot: [
      ["RandomNumberGenerator.seed", gc("randomnumbergenerator", "property-seed")],
      ["AStar2D", gc("astar2d")],
    ],
    unity: [
      ["Random.InitState", us("Random.InitState")],
      ["ScriptableObject", us("ScriptableObject")],
    ],
  },
  "shuffled-potions": {
    note: "Keep the effect on the item and look up its colour through the table. Never store the colour on the item.",
    godot: [
      ["Array.shuffle", gc("array", "method-shuffle")],
      ["Dictionary", gc("dictionary")],
    ],
    unity: [
      ["Random.InitState", us("Random.InitState")],
      ["ScriptableObject", us("ScriptableObject")],
    ],
  },
  "culture-borders": {
    note: "Store the numbers in one array per player and update them once per turn. Redraw only the tiles whose owner changed.",
    godot: [
      ["TileMapLayer.set_cell", gc("tilemaplayer", "method-set-cell")],
      ["Image.set_pixel", gc("image", "method-set-pixel")],
    ],
    unity: [
      ["Tilemap.SetColor", us("Tilemaps.Tilemap.SetColor")],
      ["Texture2D.SetPixels32", us("Texture2D.SetPixels32")],
    ],
  },
  brownout: {
    note: "Group machines into nets when a pole is placed or removed. After that, each net is two sums per step.",
    godot: [
      ["Array", gc("array")],
      ["Node._process", gc("node", "private-method-process")],
    ],
    unity: [
      ["Mathf.Clamp01", us("Mathf.Clamp01")],
      ["MonoBehaviour.FixedUpdate", us("MonoBehaviour.FixedUpdate")],
    ],
  },
  "next-stop": {
    note: "Recompute the table when the network changes and not each frame. A few dozen stations take well under a millisecond.",
    godot: [
      ["Dictionary", gc("dictionary")],
      ["AStar2D", gc("astar2d")],
    ],
    unity: [
      ["NavMesh.CalculatePath", us("AI.NavMesh.CalculatePath")],
      ["ScriptableObject", us("ScriptableObject")],
    ],
  },
  "block-signals": {
    note: "Update the lists when the front of a train enters a block and when its tail leaves it. No distance checks are needed.",
    godot: [
      ["PathFollow2D", gc("pathfollow2d")],
      ["Area2D", gc("area2d")],
    ],
    unity: [
      ["MonoBehaviour.OnTriggerEnter2D", us("MonoBehaviour.OnTriggerEnter2D")],
      ["MonoBehaviour.OnTriggerExit2D", us("MonoBehaviour.OnTriggerExit2D")],
    ],
  },
  "items-by-place": {
    note: "Store the table as a resource that designers can edit, and log what was given at which place while you test.",
    godot: [
      ["RandomNumberGenerator.rand_weighted", gc("randomnumbergenerator", "method-rand-weighted")],
      ["Resource", gc("resource")],
    ],
    unity: [
      ["ScriptableObject", us("ScriptableObject")],
      ["Random.Range", us("Random.Range")],
    ],
  },
  "after-touch": {
    note: "Apply the push in the physics step, straight across the ball's direction, so that it bends and does not speed up.",
    godot: [
      ["RigidBody3D.apply_central_force", gc("rigidbody3d", "method-apply-central-force")],
      ["Input.get_vector", gc("input", "method-get-vector")],
    ],
    unity: [
      ["Rigidbody.AddForce", us("Rigidbody.AddForce")],
      ["AnimationCurve.Evaluate", us("AnimationCurve.Evaluate")],
    ],
  },
  "swing-meter": {
    note: "Compare the time of the press with the time the mark reaches the line, not the mark's drawn position.",
    godot: [
      ["ProgressBar", gc("progressbar")],
      ["Time.get_ticks_msec", gc("time", "method-get-ticks-msec")],
    ],
    unity: [
      ["Time.time", us("Time-time")],
      ["Input.GetButtonDown", us("Input.GetButtonDown")],
    ],
  },
  "flipper-tip": {
    note: "Rotate the flipper as a kinematic body in the physics step. If you turn it by hand, the ball gets no speed from it.",
    godot: [
      ["AnimatableBody2D", gc("animatablebody2d")],
      ["RigidBody2D.continuous_cd", gc("rigidbody2d", "property-continuous-cd")],
    ],
    unity: [
      ["HingeJoint2D", us("HingeJoint2D")],
      ["Rigidbody2D.collisionDetectionMode", us("Rigidbody2D-collisionDetectionMode")],
    ],
  },
  "cut-the-field": {
    note: "Run the fill once when the line closes. With a grid of 160 by 90 cells it takes about a millisecond.",
    godot: [
      ["Image.set_pixel", gc("image", "method-set-pixel")],
      ["Geometry2D", gc("geometry2d")],
    ],
    unity: [
      ["Texture2D.SetPixels32", us("Texture2D.SetPixels32")],
      ["Vector2Int", us("Vector2Int")],
    ],
  },
  "rings-as-health": {
    note: "Take the scattered rings from a pool, and turn off collision between them. They only need the floor and the hero.",
    godot: [
      ["RigidBody2D", gc("rigidbody2d")],
      ["PackedScene.instantiate", gc("packedscene", "method-instantiate")],
    ],
    unity: [
      ["Rigidbody2D.AddForce", us("Rigidbody2D.AddForce")],
      ["Physics2D.IgnoreLayerCollision", us("Physics2D.IgnoreLayerCollision")],
    ],
  },
  "formation-slots": {
    note: "Don't parent the ship to the formation while it dives. Attach it again when it reaches the slot.",
    godot: [
      ["PathFollow2D", gc("pathfollow2d")],
      ["Curve2D", gc("curve2d")],
    ],
    unity: [
      ["Vector2.MoveTowards", us("Vector2.MoveTowards")],
      ["Transform.TransformPoint", us("Transform.TransformPoint")],
    ],
  },
  "kill-the-nest": {
    note: "Count a nest's living ghosts by letting each one report to the nest when it dies.",
    godot: [
      ["Timer", gc("timer")],
      ["PackedScene.instantiate", gc("packedscene", "method-instantiate")],
    ],
    unity: [
      ["Object.Instantiate", us("Object.Instantiate")],
      ["Coroutines", um("Coroutines")],
    ],
  },
  "roll-twice": {
    note: "Roll first, then play an animation that ends on that number. A physics die is lovely, but it shouldn't decide the result.",
    godot: [
      ["RandomNumberGenerator.randi_range", gc("randomnumbergenerator", "method-randi-range")],
      ["RigidBody3D", gc("rigidbody3d")],
    ],
    unity: [
      ["Random.Range", us("Random.Range")],
      ["Quaternion.Slerp", us("Quaternion.Slerp")],
    ],
  },
  "move-range": {
    note: "Built-in path finders answer one route at a time. For a whole range, run your own search once per selection.",
    godot: [
      ["AStarGrid2D", gc("astargrid2d")],
      ["TileMapLayer.set_cell", gc("tilemaplayer", "method-set-cell")],
    ],
    unity: [
      ["Tilemap.SetColor", us("Tilemaps.Tilemap.SetColor")],
      ["Vector2Int", us("Vector2Int")],
    ],
  },
  "ball-shakes": {
    note: "Decide the result first and pass the number of shakes to the animation. The animation must never decide anything.",
    godot: [
      ["RandomNumberGenerator", gc("randomnumbergenerator")],
      ["Tween.tween_property", gc("tween", "method-tween-property")],
    ],
    unity: [
      ["Random.value", us("Random-value")],
      ["Animator.SetTrigger", us("Animator.SetTrigger")],
    ],
  },
  "threat-table": {
    note: "Keep the list on the enemy and send it events. Remove a hero from it when they die or leave.",
    godot: [
      ["Dictionary", gc("dictionary")],
      ["Array.sort_custom", gc("array", "method-sort-custom")],
    ],
    unity: [
      ["ScriptableObject", us("ScriptableObject")],
      ["Animator.SetTrigger", us("Animator.SetTrigger")],
    ],
  },
  "shrinking-circle": {
    note: "Compute the circle from the match time on every machine. Then only the seed has to be sent over the network.",
    godot: [
      ["RandomNumberGenerator", gc("randomnumbergenerator")],
      ["CircleShape2D", gc("circleshape2d")],
    ],
    unity: [
      ["Random.insideUnitCircle", us("Random-insideUnitCircle")],
      ["Vector2.Lerp", us("Vector2.Lerp")],
    ],
  },
  "swim-up": {
    note: "Test the free space with a shape query before you switch anything off, and lock the player's input until the move ends.",
    godot: [
      ["RayCast3D", gc("raycast3d")],
      [
        "PhysicsDirectSpaceState3D.intersect_shape",
        gc("physicsdirectspacestate3d", "method-intersect-shape"),
      ],
    ],
    unity: [
      ["Physics.SphereCast", us("Physics.SphereCast")],
      ["Physics.OverlapBox", us("Physics.OverlapBox")],
    ],
  },
  "stored-hits": {
    note: "Freeze the body instead of setting its speed to zero each frame, and apply the stored push once when it wakes.",
    godot: [
      ["RigidBody3D.apply_central_impulse", gc("rigidbody3d", "method-apply-central-impulse")],
      ["Engine.time_scale", gc("engine", "property-time-scale")],
    ],
    unity: [
      ["Rigidbody.AddForce", us("Rigidbody.AddForce")],
      ["Rigidbody", us("Rigidbody")],
    ],
  },
  "fading-signal": {
    note: "Update only the tiles that changed and their neighbours. Going over the whole map each time is too slow for a big world.",
    godot: [
      ["TileMapLayer.get_cell_tile_data", gc("tilemaplayer", "method-get-cell-tile-data")],
      ["Vector2i", gc("vector2i")],
    ],
    unity: [
      ["Tilemap.SetTile", us("Tilemaps.Tilemap.SetTile")],
      ["Vector2Int", us("Vector2Int")],
    ],
  },
  "hold-the-giant": {
    note: "Attach to the nearest bone, and keep the offset in that bone's space. Update the hero after the animation has run.",
    godot: [
      ["BoneAttachment3D", gc("boneattachment3d")],
      ["Transform3D", gc("transform3d")],
    ],
    unity: [
      ["Transform.TransformPoint", us("Transform.TransformPoint")],
      ["Transform.SetParent", us("Transform.SetParent")],
    ],
  },
  "right-clothes": {
    note: "Put the list on the area and not on the guard. Then a new room needs no new code.",
    godot: [
      ["Area2D", gc("area2d")],
      ["RayCast2D", gc("raycast2d")],
    ],
    unity: [
      ["MonoBehaviour.OnTriggerEnter2D", us("MonoBehaviour.OnTriggerEnter2D")],
      ["ScriptableObject", us("ScriptableObject")],
    ],
  },
  "confirm-in-threes": {
    note: "Check the whole list in one place, a moment after the last change. Never send a hint that a single entry was right.",
    godot: [
      ["Timer", gc("timer")],
      ["Dictionary", gc("dictionary")],
    ],
    unity: [
      ["Coroutines", um("Coroutines")],
      ["ScriptableObject", us("ScriptableObject")],
    ],
  },
  "marble-chain": {
    note: "Bake the curve into points at equal distances. Then a place on it is one lookup.",
    godot: [
      ["Curve2D", gc("curve2d")],
      ["PathFollow2D", gc("pathfollow2d")],
    ],
    unity: [
      ["LineRenderer", us("LineRenderer")],
      ["AnimationCurve.Evaluate", us("AnimationCurve.Evaluate")],
    ],
  },
  "cut-them-loose": {
    note: "Do both searches on the grid and not on physics bodies. Give a bubble a body only when it starts to fall.",
    godot: [
      ["Vector2i", gc("vector2i")],
      ["RigidBody2D", gc("rigidbody2d")],
    ],
    unity: [
      ["GridLayout.CellLayout", us("GridLayout.CellLayout")],
      ["Rigidbody2D.gravityScale", us("Rigidbody2D-gravityScale")],
    ],
  },
  "wanted-circle": {
    note: "Check sight a few times a second and not every frame. Take turns, one car per frame.",
    godot: [
      ["NavigationAgent2D", gc("navigationagent2d")],
      ["PhysicsDirectSpaceState2D.intersect_ray", gc("physicsdirectspacestate2d", "method-intersect-ray")],
    ],
    unity: [
      ["NavMeshAgent.SetDestination", us("AI.NavMeshAgent.SetDestination")],
      ["Physics.Raycast", us("Physics.Raycast")],
    ],
  },
  "slice-fruit": {
    note: "Handle every pointer event and not only the last of the frame, and clear the last dot when the finger lifts.",
    godot: [
      ["InputEventMouseMotion", gc("inputeventmousemotion")],
      ["Geometry2D", gc("geometry2d")],
    ],
    unity: [
      ["Input.mousePosition", us("Input-mousePosition")],
      ["Physics2D.Linecast", us("Physics2D.Linecast")],
    ],
  },
  "dock-with-spin": {
    note: "Set the angular damping of the ship to zero. Most engines have some by default.",
    godot: [
      ["RigidBody3D.angular_damp", gc("rigidbody3d", "property-angular-damp")],
      ["Basis", gc("basis")],
    ],
    unity: [
      ["Rigidbody.angularDamping", us("Rigidbody-angularDamping")],
      ["Mathf.LerpAngle", us("Mathf.LerpAngle")],
    ],
  },
  "rally-health": {
    note: "Draw two bars on top of each other. The lower one shows the claim and follows with a delay.",
    godot: [
      ["TextureProgressBar", gc("textureprogressbar")],
      ["Timer", gc("timer")],
    ],
    unity: [
      ["Mathf.MoveTowards", us("Mathf.MoveTowards")],
      ["UI Image", um("script-Image")],
    ],
  },
  "payload-cart": {
    note: "Let the server count the players and move the cart. The players' machines only show it.",
    godot: [
      ["PathFollow3D", gc("pathfollow3d")],
      ["Area3D", gc("area3d")],
    ],
    unity: [
      ["Physics.OverlapSphere", us("Physics.OverlapSphere")],
      ["MonoBehaviour.OnTriggerEnter", us("MonoBehaviour.OnTriggerEnter")],
    ],
  },
  "moving-hole": {
    note: "Put the ground near the hole on its own collision layer, and switch a body off that layer when it is over the hole.",
    godot: [
      ["CollisionPolygon2D", gc("collisionpolygon2d")],
      ["RigidBody3D", gc("rigidbody3d")],
    ],
    unity: [
      ["Physics2D.IgnoreCollision", us("Physics2D.IgnoreCollision")],
      ["Stencil", um("SL-Stencil")],
    ],
  },
  "put-it-back": {
    note: "Save the home when the level loads, from where you placed the object. Then designers only have to put it down.",
    godot: [
      ["NavigationAgent2D", gc("navigationagent2d")],
      ["Area2D", gc("area2d")],
    ],
    unity: [
      ["NavMeshAgent", us("AI.NavMeshAgent")],
      ["Transform.position", us("Transform-position")],
    ],
  },
  "pull-the-other-way": {
    note: "Take the dot product of the two directions after you have made both one long. A gamepad stick is often a bit shorter.",
    godot: [
      ["Vector2.dot", gc("vector2", "method-dot")],
      ["Line2D", gc("line2d")],
    ],
    unity: [
      ["Vector2.Dot", us("Vector2.Dot")],
      ["LineRenderer", us("LineRenderer")],
    ],
  },
  slipstream: {
    note: "Cast a ray forward from the nose, and turn the distance to the car ahead into a drag factor.",
    godot: [
      ["RayCast3D", gc("raycast3d")],
      ["RigidBody3D.apply_central_force", gc("rigidbody3d", "method-apply-central-force")],
    ],
    unity: [
      ["Physics.Raycast", us("Physics.Raycast")],
      ["Rigidbody.linearDamping", us("Rigidbody-linearDamping")],
    ],
  },
  "braking-line": {
    note: "Bake the speeds along the track once, and again when the car changes. At run time it is only a comparison.",
    godot: [
      ["Curve3D.sample_baked_with_rotation", gc("curve3d", "method-sample-baked-with-rotation")],
      ["Path2D", gc("path2d")],
    ],
    unity: [
      ["AnimationCurve.Evaluate", us("AnimationCurve.Evaluate")],
      ["LineRenderer", us("LineRenderer")],
    ],
  },
  "rocket-ball": {
    note: "Add the push in the collision callback, once per touch. If it runs on every step of a long touch, the ball will shoot away.",
    godot: [
      ["RigidBody3D.apply_central_impulse", gc("rigidbody3d", "method-apply-central-impulse")],
      ["PhysicsDirectBodyState2D", gc("physicsdirectbodystate2d")],
    ],
    unity: [
      ["Rigidbody.AddForce", us("Rigidbody.AddForce")],
      ["Collision.relativeVelocity", us("Collision-relativeVelocity")],
    ],
  },
};
