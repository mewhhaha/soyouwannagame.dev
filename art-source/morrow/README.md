# Morrow Station

Open **Courier.blend** to inspect the courier, studio lights and six-second
reaction at 30 fps. The 15 animated empties in **00 • Pose controls** carry
the rigid suit parts. Frame 34 is the hit. The chest moves first, then the
helmet and hands follow. The knees bend while the soles stay planted.

The interactive shot lives in [dissolve.goose](../../src/demos/dissolve.goose).
The camera move, energy streak, burn, embers, landing pad and return scan
run in the browser. The distant landscape is an original AI-generated
[backdrop](../../public/art/bg/morrow.webp).

## Rebuild

From the repository root with Blender 5.3, run

```sh
blender -b --factory-startup --python-exit-code 1 -P scripts/morrow.py
```

This overwrites the Blend file and the WebGL mesh. Save manual edits to a
separate file first. The generator is the source for both outputs. Edit
`pose(t)` there to change the movement.

The binary starts with three little-endian 32-bit byte lengths for the
vertex, index and ember buffers, followed by those buffers and the pose
track. Each vertex packs a rest position, joint, material type, normal,
colour and baked occlusion into 16 bytes. The indices are 16-bit. The track
has 181 samples including the loop endpoint, each with 15 row-major 3×4
transforms. The player interpolates the two samples around the requested
time, so scrubbing needs no simulation history.

In the vertex shader, keep both `rest` and `world`. Sample `burnField(rest)`
to keep the noise attached to the suit. Use the animated world position
for lighting and projection. The burst and drifting embers are separate
from the cutout, so switching off Sparks leaves the same silhouette.
