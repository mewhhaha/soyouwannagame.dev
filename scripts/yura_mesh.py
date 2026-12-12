"""Pack the animated shot for WebGL. Run through scripts/yura.py in Blender."""

import struct
import zlib

import numpy as np
from yura_studio import blink, cues, framing

# Keep in sync with columnBetween in anime_3d.goose. A transform uses
# eight RGB texels, with the remaining columns reserved for lip shapes.
LIP_START = 240


class Geometry:
    def __init__(self):
        self.vertices = {}
        self.corners = []

    def add(self, data):
        # UV and material seams need distinct vertices. Flat shading doesn't
        # require a split, since derivatives give the actual deformed plane.
        index = self.vertices.setdefault(data, len(self.vertices))
        self.corners.append(index)
        return index

    def export(self, folder, rig, head, source):
        if len(self.vertices) >= 65535:
            raise ValueError("Vertex index exceeds the WebGL unsigned short limit")
        vertices = b"".join(self.vertices)
        indices = np.array(self.corners, dtype="<u2").reshape(-1, 3)
        visible = shot_lists(np.frombuffer(vertices, dtype=np.uint8).reshape(-1, 24), indices, rig)
        # Share the portrait triangles with the flight, landing and model views.
        # Each successive camera only appends newly visible surfaces. The
        # four views can draw prefixes of the same four index ranges.
        data = bytearray(vertices)
        paint = np.frombuffer(vertices, dtype=np.uint8).reshape(-1, 24)[indices[:, 0], 3]
        portrait = (paint < 2) | ((paint >= 23) & (paint <= 29)) | ((paint >= 50) & (paint <= 53))
        curls = np.isin(paint, [3, 5, 16, 20, 30, 32, 33, 34, 35])
        labels = ["FACE", "CURL", "CEL", "INK"]
        counts = np.zeros((len(visible), 4), int)
        spans = []
        for k, filter_mask in enumerate([portrait, curls, ~(portrait | curls), True]):
            start = len(data) - len(vertices)
            drawn = np.zeros(len(indices), bool)
            for view, (front, back) in enumerate(visible.values()):
                include = (back if k == 3 else front) & filter_mask
                data.extend(indices[include & ~drawn].tobytes())
                drawn |= include
                counts[view, k] = 3 * np.count_nonzero(drawn)
            spans.append((start, *counts[:, k]))
        for name, (face, curl, cel, ink) in zip(visible, counts // 3):
            print(name, face + curl + cel, "colour", ink, "ink")
        # Put the camera, facing vectors and acting cues after the index data. They are
        # read once by the player and never uploaded with the vertex data.
        tripods = bytearray()
        for i, pose in enumerate(rig[:-1]):
            span, focus, yaw, pitch, roll, dist = framing(i)
            right, up, forward, neck = transforms(pose.astype(np.float32))[head]
            centre = neck + (19 * up + 7 * forward) / 400
            tripods.extend(
                struct.pack(
                    "<23f", *focus, span, yaw, pitch, roll, dist, *centre, *right, *up, *forward, *cues(i)
                )
            )
        end_of_indices = len(data)
        data.extend(tripods)
        (folder / "yura.bin").write_bytes(data)
        write_atlas(folder / "yura.png", rig)
        print(len(vertices) // 24, "shared vertices,", len(indices), "triangles,", len(data), "bytes")
        text = source.read_text()
        start = text.index("// Blender export")
        end = text.index("// End export")
        lines = [
            "// Blender export. Byte offset and index counts for turn, flight, landing and free orbit.\n",
            f"let MESH_H = {len(rig)};\n",
            f"let VERTEX_BYTES = {len(vertices)};\n",
            f"let CAMERA_OFFSET = {end_of_indices};\n",
            f"let MODEL_BYTES = {len(data)};\n",
        ]
        for name, span in zip(labels, spans):
            lines.append("let " + name + "_RANGE = Range { " + ", ".join(str(a) for a in span) + " };\n")
        source.write_text(text[:start] + "".join(lines) + text[end:])


def sample(pose, index):
    return (pose[index] * 256 + pose[index + 4]) * (4 / 65535) - 2


def transforms(pose):
    return sample(pose, 8 * np.arange(LIP_START // 8)[:, None] + np.arange(4)[None, :])


def world_vertices(v, pose, blink_weight=0):
    # Decode the *packed* rest data and animation so the visibility check
    # sees the same rounding, hooks and lip shapes as the shader.
    matrices = transforms(pose)
    local = (v[:, :3] * 256 + v[:, 4:7]) * (4 / 65535) - 2
    mats = v[:, 3]
    local[mats >= 54] *= 3
    mouth = (mats == 24) | ((mats >= 50) & (mats <= 53))
    index = (v[mouth, 21] + v[mouth, 22] * 256).astype(int)
    moving = index != 65535
    slide = index[moving]
    local[np.flatnonzero(mouth)[moving]] = sample(pose, LIP_START + slide // 4 * 8 + slide % 4)
    joint = matrices[v[:, 7].astype(int)]
    flex = joint[:, :3]
    lids = np.isin(mats, (23, 28, 29))
    local[lids] += (v[lids][:, (21, 22, 15)] - 128) * (blink_weight / (400 * 16))
    bend = (v[:, 22] > 0) & ~mouth & ~lids
    target = matrices[v[bend, 21].astype(int), :3]
    flex[bend] += (target - flex[bend]) * v[bend, 22, None, None] / 255
    xyz = np.einsum("ni,nij->nj", local, flex) + joint[:, 3]
    volume = np.einsum("ni,nij->nj", v[:, 12:15] * (2 / 255) - 1, flex)
    volume /= np.maximum(np.linalg.norm(volume, axis=1, keepdims=True), 1e-8)
    return xyz, volume * (v[:, 20:21] / 255)


def facing(points, triangles):
    a, b, c = points[triangles].transpose((1, 0, 2))
    normal = np.cross(b - a, c - a)
    dot = -np.einsum("ij,ij->i", normal, a)
    margin = 0.12 * np.linalg.norm(normal, axis=1) * np.linalg.norm(a, axis=1)
    return dot, margin


def shot_lists(v, triangles, rig):
    # For the three shots the camera is fixed, even when the light moves.
    # Combine the visible sets over each entire shot. Include a gutter
    # and grazing faces so the in-betweens and inflated ink stay intact.
    v = v.astype(np.float32)
    result = {}
    outlined = np.any(v[triangles, 20] > 0, axis=1)
    for label, first, last in [("TURN", 0, 24), ("FLIGHT", 24, 52), ("LAND", 52, 72)]:
        front = np.zeros(len(triangles), bool)
        back = np.zeros_like(front)
        for i in range(first, last + 1):
            xyz, ink = world_vertices(v, rig[i % 72].astype(np.float32), blink(i))
            span, focus, yaw, pitch, roll, distance = framing(min(i, last - 1))
            sx, sy, sz = np.sin([pitch, yaw, roll])
            cx, cy, cz = np.cos([pitch, yaw, roll])
            view = np.array([sy * cx, sx, cy * cx])
            right = np.array([cy, 0, -sy])
            up = np.cross(view, right)
            axes = np.array([right * cz + up * sz, up * cz - right * sz, view], np.float32)
            p = (xyz - np.array(focus, np.float32)) @ axes.T
            p[:, 2] -= distance
            ndc = p[:, :2] * (-2 * distance / span) / p[:, 2, None]
            bounds = ndc[triangles]
            limits = [1.74, 1.14]
            visible = np.all((bounds.min(axis=1) < limits) & (-bounds.max(axis=1) < limits), axis=1)
            dot, margin = facing(p, triangles)
            front |= visible & (dot >= -margin)
            # The vertex shader expands the ink shell before culling. Thin
            # triangles at hair tips and jewellery can flip in that step.
            view_dir = -p / np.linalg.norm(p, axis=1, keepdims=True)
            shell = p + (ink @ axes.T - view_dir * 0.34) * (0.0032 * span)
            dot, margin = facing(shell, triangles)
            back |= visible & (dot <= margin) & outlined
        result[label] = (front, back)
    # A user rotating the camera can see any surface of the model.
    result["ORBIT"] = (np.ones_like(outlined), outlined)
    return result


def chunk(tag, b):
    return struct.pack(">I", len(b)) + tag + b + struct.pack(">I", zlib.crc32(tag + b))


def write_atlas(dest, rig):
    h, w, _ = rig.shape
    raw = b"".join(b"\0" + row.tobytes() for row in rig)
    data = chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    data += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    dest.write_bytes(b"\x89PNG\r\n\x1a\n" + data)
