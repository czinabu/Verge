# Turns a Poly Haven glTF download (1k) into the mesh-only GLB and two
# textures `assets/props/rocks` keeps; then run rock_lods.gd to thin it.
# python3 tools/rocks/ph_to_glb.py <download dir> <asset id> assets/props/rocks
# Poly Haven glTF -> one normalised mesh-only GLB (positions, normals, uvs, indices).
# Normalised: centred in x/z, base at y=0, longest horizontal side 1 m.
import json, struct, sys, os, shutil
import numpy as np
src_dir, name, out_dir = sys.argv[1], sys.argv[2], sys.argv[3]
g = json.load(open(os.path.join(src_dir, name + "_1k.gltf")))
binbuf = open(os.path.join(src_dir, g["buffers"][0]["uri"]), "rb").read()
CT = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
def acc(i):
    a = g["accessors"][i]; bv = g["bufferViews"][a["bufferView"]]
    off = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    dt = np.dtype(CT[a["componentType"]]); n = NC[a["type"]]
    stride = bv.get("byteStride", 0)
    if stride and stride != dt.itemsize * n:
        rows = [np.frombuffer(binbuf, dt, n, off + k * stride) for k in range(a["count"])]
        return np.array(rows)
    return np.frombuffer(binbuf, dt, a["count"] * n, off).reshape(-1, n) if n > 1 else np.frombuffer(binbuf, dt, a["count"], off)
prim = g["meshes"][0]["primitives"][0]
pos = acc(prim["attributes"]["POSITION"]).astype(np.float32).copy()
nrm = acc(prim["attributes"]["NORMAL"]).astype(np.float32).copy()
uv = acc(prim["attributes"]["TEXCOORD_0"]).astype(np.float32).copy()
idx = acc(prim["indices"]).astype(np.uint32).copy()
# The node may carry a transform; Poly Haven's are identity, check.
node = g["nodes"][0]
assert not any(k in node for k in ("matrix", "rotation", "scale")) or node.get("scale", [1,1,1]) == [1,1,1], node
lo, hi = pos.min(0), pos.max(0)
span = max(hi[0] - lo[0], hi[2] - lo[2])
pos[:, 0] -= (lo[0] + hi[0]) / 2; pos[:, 2] -= (lo[2] + hi[2]) / 2; pos[:, 1] -= lo[1]
pos /= span
chunks = []; views = []; accs = []
def add(arr, target, ctype, typ, mm=False):
    data = arr.tobytes(); off = sum(len(c) for c in chunks)
    pad = (-len(data)) % 4
    chunks.append(data + b"\0" * pad)
    views.append({"buffer": 0, "byteOffset": off, "byteLength": len(data), "target": target})
    a = {"bufferView": len(views) - 1, "componentType": ctype, "count": len(arr) if arr.ndim > 1 else arr.size, "type": typ}
    if mm: a["min"] = arr.min(0).tolist(); a["max"] = arr.max(0).tolist()
    accs.append(a); return len(accs) - 1
ip = add(pos, 34962, 5126, "VEC3", True); inn = add(nrm, 34962, 5126, "VEC3"); iu = add(uv, 34962, 5126, "VEC2")
ii = add(idx, 34963, 5125, "SCALAR")
blob = b"".join(chunks)
doc = {"asset": {"version": "2.0", "generator": "ph_to_glb"}, "scene": 0, "scenes": [{"nodes": [0]}],
    "nodes": [{"mesh": 0, "name": name}],
    "meshes": [{"name": name, "primitives": [{"attributes": {"POSITION": ip, "NORMAL": inn, "TEXCOORD_0": iu}, "indices": ii}]}],
    "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
js = json.dumps(doc, separators=(",", ":")).encode(); js += b" " * ((-len(js)) % 4)
out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(blob)) + struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(blob), 0x004E4942) + blob
open(os.path.join(out_dir, name + ".glb"), "wb").write(out)
for kind, tag in (("diff", "Color"), ("nor_gl", "NormalGL")):
    shutil.copy(os.path.join(src_dir, "textures", f"{name}_{kind}_1k.jpg"), os.path.join(out_dir, f"{name}_{tag}.jpg"))
print(name, len(idx) // 3, "tris, span", round(float(span), 3), "height", round(float((hi[1]-lo[1]) / span), 2))
