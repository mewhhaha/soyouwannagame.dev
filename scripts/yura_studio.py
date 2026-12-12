"""Editable Blender lighting and shot cameras for scripts/yura.py.

The preview uses regular Cycles nodes and modifiers. Keep these out of the
triangle export. The player supplies its own lights, outlines and post effects.
"""

from itertools import pairwise
from math import cos, sin, tau

import bpy
from mathutils import Quaternion, Vector


def node(tree, name, x, y, label=""):
    n = tree.nodes.new("ShaderNode" + name)
    n.location = (x, y)
    n.label = label
    return n


def multiply(tree, left, right, x, y):
    mix = node(tree, "MixRGB", x, y)
    mix.blend_type = "MULTIPLY"
    mix.inputs[0].default_value = 1
    tree.links.new(left, mix.inputs[1])
    tree.links.new(right, mix.inputs[2])
    return mix.outputs[0]


def key_light():
    # A single group steers all paints. The light is expressed in
    # Blender coordinates, so negative Y points towards the lens.
    group = bpy.data.node_groups.new("Yura • move the light", "ShaderNodeTree")
    group.interface.new_socket(name="Light", in_out="OUTPUT", socket_type="NodeSocketFloat")
    group.interface.new_socket(name="Direction", in_out="OUTPUT", socket_type="NodeSocketVector")
    group.interface.new_socket(name="Normal", in_out="INPUT", socket_type="NodeSocketVector")
    dot = node(group, "VectorMath", -10, 80, "Facing the key")
    dot.operation = "DOT_PRODUCT"
    geom = group.nodes.new("NodeGroupInput")
    geom.location = (-290, 290)
    group.links.new(geom.outputs["Normal"], dot.inputs[0])
    direction = node(group, "VectorMath", -290, -110, "Key direction")
    direction.operation = "NORMALIZE"
    group.links.new(direction.outputs[0], dot.inputs[1])
    out = group.nodes.new("NodeGroupOutput")
    out.location = (215, 80)
    group.links.new(dot.outputs["Value"], out.inputs[0])
    group.links.new(direction.outputs[0], out.inputs[1])
    for i in range(73):
        direction.inputs[0].default_value = (0.64 + 0.45 * sin(i * tau / 72), -cues(i)[0], 0.64)
        direction.inputs[0].keyframe_insert("default_value", frame=1 + i * 3)
    return group


def look_at(tree):
    # The iris travels inside the liner. Its local X follows the head
    # across both eyes even though their painted UVs are mirror images.
    link = tree.links.new
    eye = node(tree, "Attribute", -2550, 675, "Coordinates along the eye")
    eye.attribute_name = "Iris"
    travel = node(tree, "VectorMath", -2320, 660, "Follow the crane")
    travel.operation = "SUBTRACT"
    link(eye.outputs["Vector"], travel.inputs[0])
    for i in range(73):
        _, horizontal, vertical = cues(i)
        travel.inputs[1].default_value = (horizontal, vertical, 0)
        travel.inputs[1].keyframe_insert("default_value", frame=1 + i * 3)

    def disc(label, y, stretch, centre, radius):
        shape = node(tree, "VectorMath", -2110, y, label)
        shape.operation = "MULTIPLY"
        link(travel.outputs[0], shape.inputs[0])
        shape.inputs[1].default_value = stretch
        distance = node(tree, "VectorMath", -1910, y)
        distance.operation = "DISTANCE"
        link(shape.outputs[0], distance.inputs[0])
        distance.inputs[1].default_value = centre
        inside = node(tree, "Math", -1700, y)
        inside.operation = "LESS_THAN"
        inside.inputs[1].default_value = radius
        link(distance.outputs["Value"], inside.inputs[0])
        return inside.outputs[0]

    pupil = disc("Pupil", 200, (1, 0.41, 0), (0, 0, 0), 2.45)
    rim = disc("Iris", 450, (1, 0.94, 0), (0, 0, 0), 18)
    border = disc("Liner", 695, (1, 0.94, 0), (0, 0, 0), 21)
    catch = disc("Reflection", 940, (0.32, 1, 0), (-3.3, -2.35, 0), 1.77)
    y = node(tree, "VectorMath", -2110, -60, "Amber")
    y.operation = "DOT_PRODUCT"
    link(travel.outputs[0], y.inputs[0])
    y.inputs[1].default_value = (0, 0.064, 0)
    grad = node(tree, "Math", -1900, -60)
    grad.operation = "ADD"
    link(y.outputs["Value"], grad.inputs[0])
    grad.inputs[1].default_value = 0.69
    lamp = node(tree, "ValToRGB", -1700, -60)
    link(grad.outputs[0], lamp.inputs[0])
    lamp.color_ramp.elements[0].color = (0.13, 0.018, 0.009, 1)
    lamp.color_ramp.elements[1].color = (1.45, 1.12, 0.28, 1)
    lamp.color_ramp.elements.new(0.56).color = (0.97, 0.32, 0.014, 1)
    ink = (0.019, 0.003, 0.009, 1)
    white = (0.91, 0.77, 0.71, 1)
    colour = lamp.outputs[0]
    for i, (mask, tint, inside) in enumerate(
        [(pupil, ink, 1), (rim, ink, 0), (border, white, 0), (catch, (2.1, 1.8, 1.45, 1), 1)]
    ):
        mix = node(tree, "MixRGB", -1430 + i * 197, 200 + i * 220)
        link(mask, mix.inputs[0])
        mix.inputs[inside + 1].default_value = tint
        link(colour, mix.inputs[2 - inside])
        colour = mix.outputs[0]
    return colour


def blink(i):
    # The upper lid settles slightly into the smirk before the cut.
    i %= 72
    return max(1 - abs(i - 23), 0.13 * ease((i - 15) / 5) * ease((23 - i) / 2))


def draw_nose(face, axis, scale):
    # Cycles counterpart to the player's small light-dependent nose
    # accents. The studio light is always on the right of the camera.
    from mathutils.bvhtree import BVHTree

    mesh = face.data
    surface = BVHTree.FromPolygons(
        [axis.transposed() @ v.co / scale for v in mesh.vertices], [list(p.vertices) for p in mesh.polygons]
    )
    accents = [
        (
            "Plane",
            (0.32, 0.08, 0.063, 1),
            [(0.35, 0, 0.4), (0.45, -1, 2.1), (0.85, -2, 3.3), (1, -3, 2.8), (1.6, -4.3, 1.8)],
        ),
        (
            "Glint",
            (1, 0.845, 0.682, 1),
            [(-2.2, 5, -2.14), (-3.3, 3.6, -1.2), (-2.7, 2.5, -0.4), (-1.7, 0.8, -1.65)],
        ),
        (
            "Nostril",
            (0.022, 0.005, 0.009, 1),
            [
                (-2.6, -2.62, -2.58),
                (-2.5, -2.33, -2),
                (-2.32, -2, -1.1),
                (-1.96, -1.81, -1.12),
                (-1.61, -1.64, -1.55),
            ],
        ),
    ]
    for name, color, rows in accents:
        pts, faces = [], []
        for left, y, right in rows:
            for i in range(7):
                x = left + (right - left) * i / 6
                hit, _, _, _ = surface.ray_cast(Vector((x, 7 + y, 90)), Vector((0, 0, -1)))
                pts.append(axis @ (hit + Vector((0, 0, 0.325))) * scale)
                k = len(pts) - 1
                if k >= 7 and i:
                    faces.append((k - 8, k - 1, k, k - 7))
        patch = bpy.data.meshes.new("Nose • " + name)
        patch.from_pydata(pts, [], faces)
        obj = bpy.data.objects.new(patch.name, patch)
        face.users_collection[0].objects.link(obj)
        obj.parent = face.parent
        mat = bpy.data.materials.new(name)
        if mat.node_tree is None:
            mat.use_nodes = True
        mat.diffuse_color = color
        tree = mat.node_tree
        tree.nodes.clear()
        light = node(tree, "Emission", 0, 0)
        light.inputs[0].default_value = color
        tree.links.new(light.outputs[0], node(tree, "OutputMaterial", 200, 0).inputs[0])
        patch.materials.append(mat)


def drive_portrait(head, camera, keys):
    # Express the camera position in head space. A local transform
    # constraint keeps these standard Blender drivers usable offline.
    sight = bpy.data.objects.new("Camera in head space", None)
    head.users_collection[0].objects.link(sight)
    sight.parent = head
    sight.empty_display_size = 0.01
    sight.constraints.new("COPY_LOCATION").target = camera
    for key in keys:
        driver = key.driver_add("value").driver
        for axis in "xyz":
            variable = driver.variables.new()
            variable.name = axis
            variable.type = "TRANSFORMS"
            src = variable.targets[0]
            src.id = sight
            src.transform_type = "LOC_" + axis.upper()
            src.transform_space = "LOCAL_SPACE"
        # Blender looks along -Y with Z up. Fade out at the profile.
        dist = "max(0.001,sqrt(x*x+y*y+z*z))"
        driver.expression = f"smoothstep(.16,.72,-z/{dist})*smoothstep(.26,.65,-y/{dist})"


def eyelid_pigment(tree, paint):
    # The blink key carries the liner. Fade its painted lash roots into
    # a single narrow stroke as the two rims come together.
    edge = node(tree, "Attribute", -1650, 710, "Upper and lower rims")
    edge.attribute_name = "Lid edge"
    colour = node(tree, "ValToRGB", -1430, 735, "Closed lid")
    dark, light = colour.color_ramp.elements
    dark.position = 0.044
    dark.color = (0.012, 0.003, 0.006, 1)
    light.position = 0.78
    light.color = (0.93, 0.54, 0.38, 1)
    colour.color_ramp.elements.new(0.135).color = (0.68, 0.31, 0.26, 1)
    tree.links.new(edge.outputs["Fac"], colour.inputs["Fac"])
    mix = node(tree, "MixRGB", -625, 790, "Ink on the closed lid")
    tree.links.new(paint, mix.inputs[1])
    tree.links.new(colour.outputs[0], mix.inputs[2])
    for frame, value in [(67, 0), (70, 1), (73, 0)]:
        mix.inputs[0].default_value = value
        mix.inputs[0].keyframe_insert("default_value", frame=frame)
    return mix.outputs[0]


def lip_pigment(tree, paint):
    # Fade to the skin on the outside of the moving lip. This prevents
    # the small painted shadow from stretching all the way to the chin.
    arc = node(tree, "Attribute", -1540, 685, "Across the lips")
    arc.attribute_name = "Lip arc"
    mask = node(tree, "ValToRGB", -1320, 720, "Vermilion")
    mask.color_ramp.elements[1].position = 0.065
    mask.color_ramp.elements.new(0.826).color = (1, 1, 1, 1)
    mask.color_ramp.elements.new(0.90).color = (0, 0, 0, 1)
    tree.links.new(arc.outputs["Fac"], mask.inputs["Fac"])
    mix = node(tree, "MixRGB", -625, 790, "Lips into cheek")
    mix.inputs[1].default_value = (0.91, 0.523, 0.386, 1)
    tree.links.new(mask.outputs[0], mix.inputs[0])
    tree.links.new(paint, mix.inputs[2])
    return mix.outputs[0]


def model_features(tree, key, colour, i):
    # Use the sculpt for local relief on top of the drawn cheek shadow.
    # Keep both directions editable in the file, including on shape keys.
    link = tree.links.new
    mask = node(tree, "Attribute", -325, -890, "Where to read the sculpt")
    mask.attribute_name = "Relief"
    normals = node(tree, "Attribute", -1240, -690, "Sculpted surface")
    normals.attribute_name = "Form normal"
    world = node(tree, "VectorTransform", -1020, -660, "Head to world")
    world.vector_type = "NORMAL"
    world.convert_from = "OBJECT"
    world.convert_to = "WORLD"
    link(normals.outputs["Vector"], world.inputs[0])
    light = node(tree, "Group", -790, -660)
    light.node_tree = key
    link(world.outputs[0], light.inputs["Normal"])
    falloff = node(tree, "ValToRGB", -550, -660, "Turn the small planes")
    link(light.outputs[0], falloff.inputs[0])
    dark, lit = falloff.color_ramp.elements
    dark.color = (0.56, 0.29, 0.32, 1)
    dark.position = 0.085
    lit.color = (1.095, 1.18, 1.23, 1)
    lit.position = 0.97
    falloff.color_ramp.elements.new(0.48).color = (0.95, 0.88, 0.84, 1)
    view = node(tree, "NewGeometry", -1090, -960, "Eye ray")
    half = node(tree, "VectorMath", -815, -980, "Highlight direction")
    half.operation = "ADD"
    link(view.outputs["Incoming"], half.inputs[0])
    link(light.outputs[1], half.inputs[1])
    unit = node(tree, "VectorMath", -620, -981)
    unit.operation = "NORMALIZE"
    link(half.outputs[0], unit.inputs[0])
    gloss = node(tree, "VectorMath", -380, -1180, "Facing the highlight")
    gloss.operation = "DOT_PRODUCT"
    link(world.outputs[0], gloss.inputs[0])
    link(unit.outputs[0], gloss.inputs[1])
    gleam = node(tree, "ValToRGB", -147, -1090, "Glints")
    link(gloss.outputs["Value"], gleam.inputs[0])
    start, peak = gleam.color_ramp.elements
    start.position = 0.956 if i == 28 else 0.91
    peak.position = 0.985
    strength = {0: 0.21, 23: 0.035, 24: 0.25, 28: 0.81}[i]
    peak.color = (strength, strength * 0.87, strength * 0.76, 1)
    tint = multiply(tree, colour, falloff.outputs[0], 350, -520)
    gloss_layer = node(tree, "MixRGB", 560, -360, "Glaze")
    gloss_layer.blend_type = "ADD"
    gloss_layer.inputs[0].default_value = 1
    link(tint, gloss_layer.inputs[1])
    link(gleam.outputs[0], gloss_layer.inputs[2])
    blend = node(tree, "MixRGB", 775, 205, "Preserve the painted terminator")
    link(mask.outputs["Fac"], blend.inputs[0])
    link(colour, blend.inputs[1])
    link(gloss_layer.outputs[0], blend.inputs[2])
    return blend.outputs[0]


def material(m, i, key):
    tree = m.node_tree
    save = next((n.image for n in tree.nodes if n.type == "TEX_IMAGE"), None)
    tree.nodes.clear()
    link = tree.links.new
    if save:
        image = node(tree, "TexImage", -870, 425, "Model sheet")
        image.image = save
        paint = image.outputs["Color"]
    else:
        flat = node(tree, "RGB", -760, 410)
        flat.outputs[0].default_value = m.diffuse_color
        paint = flat.outputs[0]
    if i == 23:
        paint = eyelid_pigment(tree, paint)
    elif i == 24:
        paint = lip_pigment(tree, paint)
    elif i == 28:
        paint = look_at(tree)
    light = node(tree, "Group", -840, 0)
    light.node_tree = key
    if i == 24 or 50 <= i <= 53:
        # A shape key can fold a lip triangle away from its original
        # normal. Keep the same smooth cheek direction across the fold.
        guide = node(tree, "Attribute", -1330, 230, "Mouth")
        guide.attribute_name = "Paint direction"
        convert = node(tree, "VectorTransform", -1100, 230)
        convert.vector_type = "NORMAL"
        convert.convert_from = "OBJECT"
        convert.convert_to = "WORLD"
        link(guide.outputs["Vector"], convert.inputs[0])
        link(convert.outputs[0], light.inputs["Normal"])
    else:
        geom = node(tree, "NewGeometry", -1090, 20)
        link(geom.outputs["Normal"], light.inputs["Normal"])
    ramp = node(tree, "ValToRGB", -600, 0, "Two paint values")
    ramp.color_ramp.interpolation = "CONSTANT"
    dark, lit = ramp.color_ramp.elements
    dark.color = (0.19, 0.11, 0.31, 1)
    lit.position = 0.66 if i == 10 else 0.34
    if i >= 54:
        # Painted rooftop and contact shadows sit outside the character light.
        dark.color = lit.color = (1, 1, 1, 1)
    elif i == 0 or 23 <= i <= 29:
        dark.color = (0.233, 0.136, 0.255, 1)
    elif i >= 50:
        dark.color = (0.39, 0.25, 0.32, 1)
    elif i == 1:
        dark.color = (0.65, 0.31, 0.31, 1)
    elif 39 <= i <= 43:
        dark.color = (0.50, 0.39, 0.54, 1)
        lit.color = (1.04, 1.01, 1.01, 1)
    elif i in (7, 8, 9, 20, 32, 33, 34, 35):
        dark.color = (0.30, 0.16, 0.44, 1)
    elif i in (13, 14, 21):
        dark.color = (0.57, 0.29, 0.12, 1)
        lit.color = (1.42, 1.94, 2.1, 1)
    elif i in (6, 15, 38):
        dark.color = (1, 1, 1, 1)
    if i == 6:
        lit.color = dark.color = (0.4, 0.51, 0.55, 1)
    if i == 14:
        lit.color = (1.42, 1.40, 2.1, 1)
    link(light.outputs[0], ramp.inputs["Fac"])
    shaded = multiply(tree, paint, ramp.outputs[0], -235, 300)
    ambient = node(tree, "VertexColor", -245, 40, "Warm contact shadows")
    ambient.layer_name = "Occlusion"
    colour = multiply(tree, shaded, ambient.outputs["Color"], -8, 295)
    if i == 0:
        # A thin ink stroke separates the chin from the reflected light
        # under the jaw. Keep it attached to the same contour as the player.
        contour = node(tree, "Attribute", -605, -310)
        contour.attribute_name = "Jaw contour"
        distance = node(tree, "MapRange", -395, -310, "Distance to the chin")
        distance.inputs[1].default_value = -5
        distance.inputs[2].default_value = 5
        link(contour.outputs["Fac"], distance.inputs[0])
        jaw = node(tree, "ValToRGB", -155, -310, "Reflected light and jaw line")
        deep, skin = jaw.color_ramp.elements
        deep.color = (0.104, 0.032, 0.061, 1)
        skin.color = (1, 1, 1, 1)
        jaw.color_ramp.elements.new(0.415).color = (0.30, 0.055, 0.066, 1)
        jaw.color_ramp.elements.new(0.484).color = (0.016, 0.002, 0.01, 1)
        jaw.color_ramp.elements.new(0.527).color = (0.90, 0.65, 0.61, 1)
        link(distance.outputs[0], jaw.inputs[0])
        colour = multiply(tree, colour, jaw.outputs[0], 200, 295)
    x = 200
    if i in (0, 23, 24, 28):
        colour = model_features(tree, key, colour, i)
        x = 990
    emit = node(tree, "Emission", x, 300)
    link(colour, emit.inputs[0])
    if i in (38, 15):
        emit.inputs[1].default_value = 3.9 if i == 38 else 2.4
    output = node(tree, "OutputMaterial", x + 210, 300)
    link(emit.outputs[0], output.inputs[0])


def ink_material():
    m = bpy.data.materials.new("Outline • inward facing ink")
    if m.node_tree is None:
        m.use_nodes = True
    m.diffuse_color = (0.004, 0.002, 0.011, 1)
    m.use_backface_culling = True
    tree = m.node_tree
    tree.nodes.clear()
    geom = node(tree, "NewGeometry", -650, 340)
    black = node(tree, "Emission", -390, 180)
    black.inputs[0].default_value = m.diffuse_color
    clear = node(tree, "BsdfTransparent", -390, 0)
    mix = node(tree, "MixShader", -95, 180)
    tree.links.new(geom.outputs["Backfacing"], mix.inputs[0])
    tree.links.new(black.outputs[0], mix.inputs[1])
    tree.links.new(clear.outputs[0], mix.inputs[2])
    output = node(tree, "OutputMaterial", 180, 180)
    tree.links.new(mix.outputs[0], output.inputs[0])
    return m


def backdrop(world, sky):
    if world.node_tree is None:
        world.use_nodes = True
    tree = world.node_tree
    tree.nodes.clear()
    coords = node(tree, "TexCoord", -870, 0)
    frame = node(tree, "VectorMath", -660, 0, "City framing")
    frame.operation = "MULTIPLY_ADD"
    frame.inputs[1].default_value = (0.82, 0.913, 0)
    tree.links.new(coords.outputs["Window"], frame.inputs[0])
    tex = node(tree, "TexImage", -425, 0)
    tex.image = bpy.data.images.load(str(sky))
    tex.image.pack()
    tree.links.new(frame.outputs[0], tex.inputs[0])
    radius = node(tree, "VectorMath", -431, -370, "Sun")
    radius.operation = "DISTANCE"
    radius.inputs[1].default_value = (0.785, 0.52, 0)
    tree.links.new(frame.outputs[0], radius.inputs[0])
    dusk = node(tree, "ValToRGB", -144, -235, "Sunset")
    dusk.color_ramp.elements[0].color = (0.76, 0.17, 0.052, 1)
    dusk.color_ramp.elements[1].position = 0.25
    dusk.color_ramp.elements[1].color = (0.021, 0.009, 0.027, 1)
    dusk.color_ramp.interpolation = "EASE"
    tree.links.new(radius.outputs["Value"], dusk.inputs[0])
    grade = node(tree, "MixRGB", 164, 0)
    grade.blend_type = "ADD"
    grade.inputs[0].default_value = 0.78
    tree.links.new(tex.outputs[0], grade.inputs[1])
    tree.links.new(dusk.outputs[0], grade.inputs[2])
    bg = node(tree, "Background", 392, 0)
    tree.links.new(grade.outputs[0], bg.inputs[0])
    bg.inputs[1].default_value = 0.57
    out = node(tree, "OutputWorld", 605, 0)
    tree.links.new(bg.outputs[0], out.inputs[0])
    return frame.inputs[2]


def ease(t):
    t = min(1, max(0, t))
    return 2 * t * t if t < 0.5 else 1 - 2 * (1 - t) ** 2


def cues(i):
    # A passing patch of light clears her face during the turn, then
    # falls away as she leans towards us. Her eyes move before her chin.
    i %= 72
    turn = ease((i - 2) / 8.5)
    lean = ease((i - 11) / 6) * ease((25 - i) / 3)
    sweep = ease((i - 26) / 7) * ease((51 - i) / 9)
    approach = ease((i - 62) / 9)
    light = -0.75 + 1.50 * turn - 0.615 * lean - 0.49 * sweep - 1.50 * approach
    look = ease((i - 2) / 2) - ease((i - 22) / 3)
    bank = ease((i - 28) / 7) * ease((47 - i) / 9)
    glance = 7.1 - 12.4 * look + 3.1 * lean - 15.4 * bank
    returning = ease((i - 43) / 4) * ease((52 - i) / 3)
    drop = 1.44 + 1.59 * turn - 7.82 * sweep - 6.2 * returning - 1.59 * approach
    return light, glance, drop


def framing(i):
    # Vertical field at the focus plane, focus X/Y/Z, orbit, lift, roll
    # and lens distance. The three shots cut on the blink and the catch.
    i %= 72
    if i < 24:
        push = ease((i + 0.3) / 11)
        snap = ease((i - 11) / 6)
        catch = ease((i - 17) / 6)
        span = 0.895 - 0.453 * push - 0.211 * snap + 0.068 * catch
        focus = (
            0.089 - 0.029 * push - 0.045 * snap,
            0.589 + 0.042 * push + 0.041 * snap,
            -0.09 + 0.056 * snap,
        )
        # Rise with the chin on "such" before banking into the close-up.
        # Let the shoulder line sell the low angle as she looks down.
        arc = -0.31 + 0.31 * push + 0.252 * snap + 0.028 * catch
        tilt = 0.056 + 0.067 * push - 0.152 * snap + 0.108 * catch
        roll = -0.094 + 0.094 * push + 0.151 * snap - 0.082 * catch
        dist = 3.65 + 1.65 * push - 3.15 * snap
    elif i < 52:
        # Start level with her outstretched fingers. Bank with the crane
        # as it sweeps across the lens, then settle back on the catch.
        # Pose, vertical span, focus, orbit, pitch, roll, lens distance.
        track = [
            (24, 0.72, 0.26, 0.577, 0, 0.62, 0.032, -0.132, 1.71),
            (27, 0.72, 0.233, 0.652, 0.02, 0.56, 0.052, -0.065, 1.88),
            (30, 0.837, 0.131, 0.772, 0.03, 0.35, 0.035, 0.055, 2.25),
            (35, 0.97, -0.125, 0.813, 0.07, -0.19, 0.058, 0.197, 2.29),
            (39, 0.912, -0.064, 0.818, 0.138, -0.27, 0.087, 0.04, 2.16),
            (42, 0.843, 0.049, 0.836, 0.092, -0.198, 0.052, -0.145, 2.11),
            (45, 0.936, 0.12, 0.824, 0.042, 0.024, 0.045, -0.119, 2.4),
            (47, 0.96, 0.157, 0.693, 0.036, 0.158, 0.012, -0.081, 2.67),
            (51, 0.972, 0.210, 0.501, 0, 0.276, 0.013, 0.036, 3.54),
        ]
        for a, b in pairwise(track):
            if a[0] <= i <= b[0]:
                t = (i - a[0]) / (b[0] - a[0])
                span, x, y, z, arc, tilt, roll, dist = [x + (y - x) * t for x, y in zip(a[1:], b[1:])]
                focus = (x, y, z)
                break
    else:
        settle = ease((i - 52) / 21)
        span = 2.97 - 0.16 * settle
        focus = (0.04 - 0.083 * settle, -0.345 + 0.03 * settle, 0)
        arc = 0.412 - 0.682 * settle
        tilt = 0.126 - 0.082 * settle
        roll = -0.068 + 0.068 * settle
        dist = 5.3
    return span, Vector(focus), arc, tilt, roll, dist


def shot(cam, i, city, axis, scale, floor_offset):
    span, focus, arc, tilt, roll, dist = framing(i)
    offset = dist * Vector((sin(arc) * cos(tilt), sin(tilt), cos(arc) * cos(tilt)))
    cam.location = axis @ (focus + offset + Vector((0, 1 + floor_offset / 400, 0))) * (400 * scale)
    orientation = (-(axis @ offset)).to_track_quat("-Z", "Y")
    cam.rotation_euler = (orientation @ Quaternion((0, 0, 1), roll)).to_euler()
    cam.data.lens = cam.data.sensor_width * dist / (span * 1.6)
    city.default_value = (0.10 - 0.21 * sin(arc), 0.0585 - 0.023 * cos(i * tau / 72), 0)
    for block, prop in [
        (cam, "location"),
        (cam, "rotation_euler"),
        (cam.data, "lens"),
        (city, "default_value"),
    ]:
        block.keyframe_insert(data_path=prop, frame=1 + i * 3)


def bloom(scene):
    tree = bpy.data.node_groups.new("Sunbird • gold bloom", "CompositorNodeTree")
    tree.interface.new_socket(name="Image", in_out="OUTPUT", socket_type="NodeSocketColor")
    scene.compositor_effects.new("Sunbird").node_group = tree
    src = tree.nodes.new("CompositorNodeRLayers")
    src.location = (-430, 0)
    halo = tree.nodes.new("CompositorNodeGlare")
    halo.location = (-90, 0)
    halo.inputs["Type"].default_value = "Fog Glow"
    halo.inputs["Threshold"].default_value = 1.2
    halo.inputs["Size"].default_value = 0.36
    halo.inputs["Strength"].default_value = 0.66
    halo.inputs["Tint"].default_value = (1, 0.5, 0.21, 1)
    out = tree.nodes.new("NodeGroupOutput")
    out.location = (240, 0)
    tree.links.new(src.outputs["Image"], halo.inputs["Image"])
    tree.links.new(halo.outputs["Image"], out.inputs[0])


def hold_on_threes():
    # Key insertion uses Bezier even in a fresh file with a different
    # editing preference. Hold all the channels, including the cut and blink.
    for action in bpy.data.actions:
        for layer in action.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    for curve in bag.fcurves:
                        for point in curve.keyframe_points:
                            point.interpolation = "CONSTANT"
                        curve.update()


def setup(scene, cam, materials, parts, custom, sky, axis, scale, floor_offset):
    scene.world.name = "The waterfront"
    scene.render.film_transparent = False
    scene.cycles.samples = 12
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 1
    scene.cycles.transparent_max_bounces = 24
    scene.world.cycles.sampling_method = "NONE"
    city = backdrop(scene.world, sky)
    key = key_light()
    for i, m in materials.items():
        if m.users:
            material(m, i, key)
    ink = ink_material()
    for ob, j in parts:
        normals, widths, colours, relief = custom[ob]
        mesh = ob.data
        # Save the smooth geometric normal before replacing it with
        # the wider planes used to paint the face.
        if relief is not None:
            mask = mesh.attributes.new("Relief", "FLOAT", "CORNER")
            mask.data.foreach_set("value", relief)
            form = mesh.attributes.new("Form normal", "FLOAT_VECTOR", "POINT")
            for datum, vertex in zip(form.data, mesh.vertices):
                datum.vector = vertex.normal
        mesh.normals_split_custom_set(normals)
        ao = mesh.color_attributes.new(name="Occlusion", type="BYTE_COLOR", domain="POINT")
        for datum, colour in zip(ao.data, colours):
            datum.color = colour
        if materials[24].name in mesh.materials:
            direction = mesh.attributes.new("Paint direction", "FLOAT_VECTOR", "CORNER")
            for datum, normal in zip(direction.data, normals):
                datum.vector = normal
        if materials[28].name in mesh.materials:
            iris = mesh.attributes.new("Iris", "FLOAT_VECTOR", "POINT")
            for loop in mesh.loops:
                x, y = mesh.uv_layers.active.data[loop.index].uv
                k = loop.vertex_index
                dx, dy = 1536 * x - 591.5, (1 - y) * 1024 - 231.7
                iris.data[k].vector = (dx if mesh.vertices[k].co.x < 0 else -dx, dy - 0.152 * dx, 0)
        if materials[0].name in mesh.materials:
            draw_nose(ob, axis, scale)
        # The recessed mouth is already inked at both edges. A second,
        # inverted shell can leak through the teeth when she speaks.
        if not max(widths) or materials[27].name in mesh.materials or materials[24].name in mesh.materials:
            continue
        vg = ob.vertex_groups.new(name="Line weight")
        for k, w in enumerate(widths):
            vg.add([k], w, "REPLACE")
        mesh.materials.append(ink)
        shell = ob.modifiers.new("Ink silhouette", "SOLIDIFY")
        shell.offset = 1
        shell.thickness = 0.00124
        shell.use_rim = False
        shell.use_flip_normals = True
        shell.material_offset = len(mesh.materials) - 1
        shell.vertex_group = vg.name
    cam.name = "Sundown dispatch"
    cam.data.type = "PERSP"
    cam.data.sensor_fit = "HORIZONTAL"
    cam.data.clip_end = 30
    for i in range(73):
        shot(cam, i, city, axis, scale, floor_offset)
    for label, frame in [
        ("Portrait", 1),
        ("Chin lift", 34),
        ("Smirk", 61),
        ("Blink", 70),
        ("Release", 73),
        ("Bank", 115),
        ("Catch", 157),
    ]:
        scene.timeline_markers.new(label, frame=frame)
    bloom(scene)
    hold_on_threes()
    scene.frame_set(34)
    for area in bpy.context.screen.areas:
        if area.type == "VIEW_3D":
            viewport = area.spaces.active
            viewport.overlay.show_overlays = False
            viewport.shading.type = "MATERIAL"
            viewport.shading.use_scene_world = True
            viewport.region_3d.view_perspective = "CAMERA"
            viewport.region_3d.view_camera_zoom = 8
