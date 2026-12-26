#!/usr/bin/env python3
"""
Small 3D test models for tests/run.sh, written into the given folder:

  cube.gltf        a textured cube (24 vertices, 12 triangles, 1 material)
                   with two animations, "Spin" (2 s) and "Hop" (1 s)
  pyramid.obj      a pyramid with pyramid.mtl and the texture pyramid.png
                   (6 triangles, 1 material)
  tetra.stl        a tetrahedron, binary STL (4 triangles)
  octa.ply         an octahedron with vertex colours, ASCII PLY (6 vertices,
                   8 triangles)
  two parts.glb    two meshes with two materials in one binary glTF
  broken.gltf      not a model: the viewer has to say so

Only the standard library; no file of the user is read.

SPDX-License-Identifier: GPL-2.0-or-later
"""
import base64
import json
import math
import os
import struct
import sys
import zlib


def png(w, h, pixel):
    """A PNG from pixel(x, y) -> (r, g, b)."""
    rows = b"".join(b"\0" + bytes(c for x in range(w) for c in pixel(x, y)) for y in range(h))

    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


def checker(a, b, n=8, size=64):
    return png(size, size, lambda x, y: a if (x * n // size + y * n // size) % 2 == 0 else b)


# ---- the cube: 6 faces with their own normals and texture coordinates ----
def cube_arrays(s=1.0):
    faces = [((1, 0, 0), (0, 0, -1)), ((-1, 0, 0), (0, 0, 1)), ((0, 1, 0), (1, 0, 0)),
             ((0, -1, 0), (1, 0, 0)), ((0, 0, 1), (1, 0, 0)), ((0, 0, -1), (-1, 0, 0))]
    pos, nor, uv, idx = [], [], [], []
    for n, u in faces:
        v = (n[1] * u[2] - n[2] * u[1], n[2] * u[0] - n[0] * u[2], n[0] * u[1] - n[1] * u[0])
        base = len(pos)
        for (a, b), t in zip(((-1, -1), (1, -1), (1, 1), (-1, 1)), ((0, 1), (1, 1), (1, 0), (0, 0))):
            pos.append(tuple(s * (n[i] + a * u[i] + b * v[i]) for i in range(3)))
            nor.append(n)
            uv.append(t)
        idx += [base, base + 1, base + 2, base, base + 2, base + 3]
    return pos, nor, uv, idx


def gltf_mesh(buf, views, accessors, pos, nor, uv, idx):
    """Appends one primitive's data, returns its attributes and indices."""
    def add(data, target, comp, count, kind, minmax=None):
        while len(buf) % 4:
            buf.append(0)
        views.append({"buffer": 0, "byteOffset": len(buf), "byteLength": len(data), **({"target": target} if target else {})})
        buf.extend(data)
        acc = {"bufferView": len(views) - 1, "componentType": comp, "count": count, "type": kind}
        if minmax:
            acc["min"], acc["max"] = minmax
        accessors.append(acc)
        return len(accessors) - 1
    flat = lambda rows: [c for r in rows for c in r]
    lo = [min(p[i] for p in pos) for i in range(3)]
    hi = [max(p[i] for p in pos) for i in range(3)]
    a_pos = add(struct.pack("<%df" % (3 * len(pos)), *flat(pos)), 34962, 5126, len(pos), "VEC3", (lo, hi))
    a_nor = add(struct.pack("<%df" % (3 * len(nor)), *flat(nor)), 34962, 5126, len(nor), "VEC3")
    a_uv = add(struct.pack("<%df" % (2 * len(uv)), *flat(uv)), 34962, 5126, len(uv), "VEC2")
    a_idx = add(struct.pack("<%dH" % len(idx), *idx), 34963, 5123, len(idx), "SCALAR")
    return {"attributes": {"POSITION": a_pos, "NORMAL": a_nor, "TEXCOORD_0": a_uv}, "indices": a_idx}, add


def write_cube(folder):
    buf, views, accessors = bytearray(), [], []
    prim, add = gltf_mesh(buf, views, accessors, *cube_arrays())
    prim["material"] = 0
    # Spin: a full turn about the up axis in 2 s; Hop: up and down in 1 s
    times = [0.0, 0.5, 1.0, 1.5, 2.0]
    quats = []
    for t in times:
        a = math.pi * t  # 2 s for 2 pi
        quats += [0.0, math.sin(a / 2), 0.0, math.cos(a / 2)]
    t_spin = add(struct.pack("<5f", *times), None, 5126, 5, "SCALAR", ([0.0], [2.0]))
    q_spin = add(struct.pack("<20f", *quats), None, 5126, 5, "VEC4")
    hop_t = [0.0, 0.5, 1.0]
    t_hop = add(struct.pack("<3f", *hop_t), None, 5126, 3, "SCALAR", ([0.0], [1.0]))
    p_hop = add(struct.pack("<9f", 0, 0, 0, 0, 1, 0, 0, 0, 0), None, 5126, 3, "VEC3")
    tex = checker((230, 120, 40), (250, 230, 200))
    doc = {
        "asset": {"version": "2.0", "generator": "rebreeze test"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": [{"name": "Cube", "mesh": 0}],
        "meshes": [{"name": "Cube", "primitives": [prim]}],
        "materials": [{"name": "Orange", "pbrMetallicRoughness": {
            "baseColorTexture": {"index": 0}, "metallicFactor": 0.0, "roughnessFactor": 0.6}}],
        "textures": [{"source": 0}],
        "images": [{"uri": "data:image/png;base64," + base64.b64encode(tex).decode()}],
        "animations": [
            {"name": "Spin", "samplers": [{"input": t_spin, "output": q_spin, "interpolation": "LINEAR"}],
             "channels": [{"sampler": 0, "target": {"node": 0, "path": "rotation"}}]},
            {"name": "Hop", "samplers": [{"input": t_hop, "output": p_hop, "interpolation": "LINEAR"}],
             "channels": [{"sampler": 0, "target": {"node": 0, "path": "translation"}}]},
        ],
        "buffers": [{"byteLength": len(buf), "uri": "data:application/octet-stream;base64," + base64.b64encode(bytes(buf)).decode()}],
        "bufferViews": views,
        "accessors": accessors,
    }
    with open(os.path.join(folder, "cube.gltf"), "w") as f:
        json.dump(doc, f)


def write_two_parts(folder):
    """Binary glTF: a cube and a flat slab beside it, two materials."""
    buf, views, accessors = bytearray(), [], []
    p1, _ = gltf_mesh(buf, views, accessors, *cube_arrays(0.5))
    pos, nor, uv, idx = cube_arrays(1.0)
    pos = [(x * 1.5 + 2.5, y * 0.2 - 0.3, z) for x, y, z in pos]
    p2, _ = gltf_mesh(buf, views, accessors, pos, nor, uv, idx)
    p1["material"], p2["material"] = 0, 1
    while len(buf) % 4:
        buf.append(0)
    doc = {
        "asset": {"version": "2.0"},
        "scene": 0,
        "scenes": [{"nodes": [0, 1]}],
        "nodes": [{"name": "Box", "mesh": 0}, {"name": "Slab", "mesh": 1}],
        "meshes": [{"name": "Box", "primitives": [p1]}, {"name": "Slab", "primitives": [p2]}],
        "materials": [{"name": "Blue", "pbrMetallicRoughness": {"baseColorFactor": [0.2, 0.4, 0.9, 1], "metallicFactor": 0.1}},
                      {"name": "Green", "pbrMetallicRoughness": {"baseColorFactor": [0.3, 0.75, 0.35, 1], "metallicFactor": 0.0}}],
        "buffers": [{"byteLength": len(buf)}],
        "bufferViews": views,
        "accessors": accessors,
    }
    js = json.dumps(doc).encode()
    js += b" " * (-len(js) % 4)
    body = struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(buf), b"BIN\0") + bytes(buf)
    with open(os.path.join(folder, "two parts.glb"), "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 12 + len(body)) + body)


def write_pyramid(folder):
    with open(os.path.join(folder, "pyramid.png"), "wb") as f:
        f.write(checker((60, 140, 220), (235, 240, 250)))
    with open(os.path.join(folder, "pyramid.mtl"), "w") as f:
        f.write("newmtl Stone\nKd 1 1 1\nKa 0 0 0\nKs 0.1 0.1 0.1\nNs 10\nmap_Kd pyramid.png\n")
    with open(os.path.join(folder, "pyramid.obj"), "w") as f:
        f.write("# test pyramid\nmtllib pyramid.mtl\no Pyramid\n"
                "v -1 0 -1\nv 1 0 -1\nv 1 0 1\nv -1 0 1\nv 0 1.6 0\n"
                "vt 0 0\nvt 1 0\nvt 1 1\nvt 0 1\nvt 0.5 0.5\n"
                "usemtl Stone\n"
                # counter-clockwise seen from outside: the base faces down
                "f 1/1 2/2 3/3\nf 1/1 3/3 4/4\n"
                "f 1/1 5/5 2/2\nf 2/2 5/5 3/3\nf 3/3 5/5 4/4\nf 4/4 5/5 1/1\n")


def write_tetra(folder):
    p = [(0, 1.4, 0), (-1, 0, -0.6), (1, 0, -0.6), (0, 0, 1.1)]
    tris = [(0, 2, 1), (0, 3, 2), (0, 1, 3), (1, 2, 3)]
    out = bytearray(b"binary STL test tetrahedron".ljust(80, b" "))
    out += struct.pack("<I", len(tris))
    for a, b, c in tris:
        u = [p[b][i] - p[a][i] for i in range(3)]
        v = [p[c][i] - p[a][i] for i in range(3)]
        n = (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])
        out += struct.pack("<12fH", *n, *p[a], *p[b], *p[c], 0)
    with open(os.path.join(folder, "tetra.stl"), "wb") as f:
        f.write(out)


def write_octa(folder):
    v = [(1, 0, 0, 230, 60, 60), (-1, 0, 0, 60, 230, 60), (0, 1, 0, 60, 60, 230),
         (0, -1, 0, 230, 230, 60), (0, 0, 1, 230, 60, 230), (0, 0, -1, 60, 230, 230)]
    f = [(0, 2, 4), (4, 2, 1), (1, 2, 5), (5, 2, 0), (4, 3, 0), (1, 3, 4), (5, 3, 1), (0, 3, 5)]
    text = ("ply\nformat ascii 1.0\ncomment test octahedron\nelement vertex 6\n"
            "property float x\nproperty float y\nproperty float z\n"
            "property uchar red\nproperty uchar green\nproperty uchar blue\n"
            "element face 8\nproperty list uchar int vertex_indices\nend_header\n")
    text += "".join("%g %g %g %d %d %d\n" % r for r in v)
    text += "".join("3 %d %d %d\n" % t for t in f)
    with open(os.path.join(folder, "octa.ply"), "w") as fh:
        fh.write(text)


def main():
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    write_cube(folder)
    write_two_parts(folder)
    write_pyramid(folder)
    write_tetra(folder)
    write_octa(folder)
    with open(os.path.join(folder, "broken.gltf"), "w") as f:
        f.write("{ this is not a model")


if __name__ == "__main__":
    main()
