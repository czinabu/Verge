#!/usr/bin/env python3
"""Losslessly upgrade Verge human body and clip GLBs in place.

1. Canonicalizes the `Root` bone's rest transform to Y-up IDENTITY across all
   4 human body GLBs and all 16 custom clip GLBs, absorbing its rest rotation
   into `Hips` rest, `Root` inverseBindMatrices, and `Root`/`Hips` animation
   tracks without dropping any existing animation channel or touching unrelated
   mesh vertex attributes (such as `COLOR_0` / `TEXCOORD_0..3`).
2. Adds the helper bones that keep a limb's shape (`limb_weights.py`) to the 4
   body GLBs, after the bones they have, and moves the skin's weights onto
   them. Safe to run again: the weights come out the same.
3. Self-verifies canonical `Root`, intact `"skins"`, exact animation channel
   count preservation, and that every helper bone moves some skin.

Meshes saved apart from the bodies (the suits, the modelled clothes) take the
same step with `reweight.tscn` (its header has the commands).

Run from repo root:
  python tools/human_rig/upgrade_rig.py
"""

from __future__ import annotations

import json
import math
import pathlib
import struct
import sys

import limb_weights

BODIES = [
    "assets/characters/humans/body_m.glb",
    "assets/characters/humans/body_f.glb",
    "assets/characters/humans/body_rm.glb",
    "assets/characters/humans/body_rf.glb",
]

CLIPS = [
    "assets/characters/humans/clips/verge_gait_m.glb",
    "assets/characters/humans/clips/verge_gait_f.glb",
    "assets/characters/humans/clips/verge_gait_rm.glb",
    "assets/characters/humans/clips/verge_gait_rf.glb",
    "assets/characters/humans/clips/verge_crouch_m.glb",
    "assets/characters/humans/clips/verge_crouch_f.glb",
    "assets/characters/humans/clips/verge_crouch_rm.glb",
    "assets/characters/humans/clips/verge_crouch_rf.glb",
    "assets/characters/humans/clips/verge_roll_m.glb",
    "assets/characters/humans/clips/verge_roll_f.glb",
    "assets/characters/humans/clips/verge_roll_rm.glb",
    "assets/characters/humans/clips/verge_roll_rf.glb",
    "assets/characters/humans/clips/verge_jump_m.glb",
    "assets/characters/humans/clips/verge_jump_f.glb",
    "assets/characters/humans/clips/verge_jump_rm.glb",
    "assets/characters/humans/clips/verge_jump_rf.glb",
    "assets/characters/humans/clips/verge_sword_m.glb",
    "assets/characters/humans/clips/verge_sword_f.glb",
    "assets/characters/humans/clips/verge_sword_rm.glb",
    "assets/characters/humans/clips/verge_sword_rf.glb",
    "assets/characters/humans/clips/verge_fists_m.glb",
    "assets/characters/humans/clips/verge_fists_f.glb",
    "assets/characters/humans/clips/verge_fists_rm.glb",
    "assets/characters/humans/clips/verge_fists_rf.glb",
    "assets/characters/humans/clips/verge_stance_m.glb",
    "assets/characters/humans/clips/verge_stance_f.glb",
    "assets/characters/humans/clips/verge_stance_rm.glb",
    "assets/characters/humans/clips/verge_stance_rf.glb",
    "assets/characters/humans/clips/verge_grips_m.glb",
    "assets/characters/humans/clips/verge_grips_f.glb",
    "assets/characters/humans/clips/verge_grips_rm.glb",
    "assets/characters/humans/clips/verge_grips_rf.glb",
]

COMP_COUNT = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
COMP_FMT = {5121: "B", 5123: "H", 5126: "f"}
COMP_SIZE = {5121: 1, 5123: 2, 5126: 4}
ARRAY_BUFFER = 34962

IDENTITY_MAT4 = (
    1.0, 0.0, 0.0, 0.0,
    0.0, 1.0, 0.0, 0.0,
    0.0, 0.0, 1.0, 0.0,
    0.0, 0.0, 0.0, 1.0,
)


def q_norm(q: list[float] | tuple[float, ...]) -> list[float]:
    n = math.sqrt(q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3])
    if n < 1e-12:
        return [0.0, 0.0, 0.0, 1.0]
    return [q[0] / n, q[1] / n, q[2] / n, q[3] / n]


def q_inv(q: list[float] | tuple[float, ...]) -> list[float]:
    n2 = q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3]
    if n2 < 1e-12:
        return [0.0, 0.0, 0.0, 1.0]
    return [-q[0] / n2, -q[1] / n2, -q[2] / n2, q[3] / n2]


def q_mul(a: list[float] | tuple[float, ...], b: list[float] | tuple[float, ...]) -> list[float]:
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return [
        aw * bx + ax * bw + ay * bz - az * by,
        aw * by - ax * bz + ay * bw + az * bx,
        aw * bz + ax * by - ay * bx + az * bw,
        aw * bw - ax * bx - ay * by - az * bz,
    ]


def q_rot_vec(q: list[float] | tuple[float, ...], v: list[float] | tuple[float, ...]) -> list[float]:
    qv = [v[0], v[1], v[2], 0.0]
    res = q_mul(q_mul(q, qv), q_inv(q))
    return [res[0], res[1], res[2]]


def mat4_inv(m: tuple[float, ...] | list[float]) -> list[float]:
    """Invert a 4x4 column-major glTF matrix."""
    # Stored column-major; treat indices [row + col*4].
    a = [[m[r + c * 4] for c in range(4)] for r in range(4)]
    aug = [a[r] + [1.0 if r == c else 0.0 for c in range(4)] for r in range(4)]
    for col in range(4):
        piv = max(range(col, 4), key=lambda r: abs(aug[r][col]))
        aug[col], aug[piv] = aug[piv], aug[col]
        div = aug[col][col]
        if abs(div) < 1e-12:
            raise ValueError("Singular inverseBindMatrix")
        inv_d = 1.0 / div
        aug[col] = [x * inv_d for x in aug[col]]
        for r in range(4):
            if r != col and abs(aug[r][col]) > 0.0:
                factor = aug[r][col]
                aug[r] = [aug[r][k] - factor * aug[col][k] for k in range(8)]
    return [aug[r][4 + c] for c in range(4) for r in range(4)]


def load_glb(path: pathlib.Path) -> tuple[dict, bytearray]:
    data = path.read_bytes()
    magic, version, length = struct.unpack_from("<III", data, 0)
    if magic != 0x46546C67 or version != 2:
        raise ValueError(f"Invalid GLB header in {path}")
    json_len, json_type = struct.unpack_from("<II", data, 12)
    if json_type != 0x4E4F534A:
        raise ValueError(f"Expected JSON chunk first in {path}")
    gltf = json.loads(data[20 : 20 + json_len].decode("utf-8"))
    bin_off = 20 + json_len
    bin_buf = bytearray()
    if bin_off + 8 <= len(data):
        bin_len, bin_type = struct.unpack_from("<II", data, bin_off)
        if bin_type != 0x004E4942:
            raise ValueError(f"Expected BIN chunk in {path}")
        bin_buf = bytearray(data[bin_off + 8 : bin_off + 8 + bin_len])
    return gltf, bin_buf


def save_glb(path: pathlib.Path, gltf: dict, bin_buf: bytearray) -> None:
    while len(bin_buf) % 4 != 0:
        bin_buf.append(0)
    if gltf.get("buffers"):
        gltf["buffers"][0]["byteLength"] = len(bin_buf)
    json_bytes = bytearray(json.dumps(gltf, separators=(",", ":"), ensure_ascii=False).encode("utf-8"))
    while len(json_bytes) % 4 != 0:
        json_bytes.extend(b" ")
    total_len = 12 + 8 + len(json_bytes) + 8 + len(bin_buf)
    header = struct.pack("<IIII", 0x46546C67, 2, total_len, len(json_bytes)) + b"JSON"
    bin_header = struct.pack("<II", len(bin_buf), 0x004E4942)
    path.write_bytes(header + bytes(json_bytes) + bin_header + bytes(bin_buf))


def read_accessor(gltf: dict, bin_buf: bytearray, acc_idx: int) -> list[tuple]:
    acc = gltf["accessors"][acc_idx]
    bv = gltf["bufferViews"][acc["bufferView"]]
    comp_type = acc["componentType"]
    fmt = COMP_FMT[comp_type]
    csize = COMP_SIZE[comp_type]
    k = COMP_COUNT[acc["type"]]
    stride = bv.get("byteStride", k * csize)
    base = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    unpacker = struct.Struct("<" + fmt * k)
    return [unpacker.unpack_from(bin_buf, base + i * stride) for i in range(acc["count"])]


def append_accessor(
    gltf: dict,
    bin_buf: bytearray,
    rows: list[tuple] | list[list[float]] | list[list[int]],
    comp_type: int,
    acc_type: str,
    target: int | None = None,
    with_minmax: bool = False,
) -> int:
    while len(bin_buf) % 4 != 0:
        bin_buf.append(0)
    fmt = COMP_FMT[comp_type]
    csize = COMP_SIZE[comp_type]
    k = COMP_COUNT[acc_type]
    packer = struct.Struct("<" + fmt * k)
    offset = len(bin_buf)
    for row in rows:
        bin_buf.extend(packer.pack(*row))
    byte_len = len(bin_buf) - offset
    bv = {"buffer": 0, "byteOffset": offset, "byteLength": byte_len}
    if target is not None:
        bv["target"] = target
        bv["byteStride"] = k * csize
    bv_idx = len(gltf["bufferViews"])
    gltf["bufferViews"].append(bv)
    acc: dict = {
        "bufferView": bv_idx,
        "componentType": comp_type,
        "count": len(rows),
        "type": acc_type,
    }
    if with_minmax and rows:
        mins = [min(float(r[c]) for r in rows) for c in range(k)]
        maxs = [max(float(r[c]) for r in rows) for c in range(k)]
        if comp_type in (5121, 5123):
            mins = [int(v) for v in mins]
            maxs = [int(v) for v in maxs]
        acc["min"] = mins
        acc["max"] = maxs
    acc_idx = len(gltf["accessors"])
    gltf["accessors"].append(acc)
    return acc_idx


def _find_node(gltf: dict, name: str) -> int:
    for idx, nd in enumerate(gltf.get("nodes", [])):
        if nd.get("name") == name:
            return idx
    return -1


def canonicalize_root(gltf: dict, bin_buf: bytearray) -> bool:
    root_idx = _find_node(gltf, "Root")
    hips_idx = _find_node(gltf, "Hips")
    if root_idx < 0 or hips_idx < 0:
        return False
    root_nd = gltf["nodes"][root_idx]
    hips_nd = gltf["nodes"][hips_idx]
    r_root = root_nd.get("rotation", [0.0, 0.0, 0.0, 1.0])
    if abs(r_root[3]) > 0.99999 and abs(r_root[0]) < 1e-5 and abs(r_root[1]) < 1e-5 and abs(r_root[2]) < 1e-5:
        # Already Y-up. A fresh Blender export of a clip set from an upgraded
        # body writes the identity out as a rotation of rounding noise: drop
        # it, so the file reads the same as one this script canonicalized.
        root_nd.pop("rotation", None)
        return False

    r_root = q_norm(r_root)
    r_inv = q_inv(r_root)

    # Clear rotation (and near-zero translation) on Root node -> canonical Y-up IDENTITY.
    root_nd.pop("rotation", None)
    if "translation" in root_nd and all(abs(x) < 1e-6 for x in root_nd["translation"]):
        root_nd.pop("translation")

    # Absorb r_root into Hips node rest transform.
    hips_t = hips_nd.get("translation", [0.0, 0.0, 0.0])
    hips_r = hips_nd.get("rotation", [0.0, 0.0, 0.0, 1.0])
    hips_nd["translation"] = q_rot_vec(r_root, hips_t)
    hips_nd["rotation"] = q_norm(q_mul(r_root, hips_r))

    # Update Root entry to IDENTITY in every skin's inverseBindMatrices (new accessor per unique IBM).
    ibm_cache: dict[int, int] = {}
    for skin in gltf.get("skins", []):
        joints = skin.get("joints", [])
        if root_idx not in joints or "inverseBindMatrices" not in skin:
            continue
        old_ibm_acc = skin["inverseBindMatrices"]
        if old_ibm_acc not in ibm_cache:
            mats = read_accessor(gltf, bin_buf, old_ibm_acc)
            k = joints.index(root_idx)
            mats[k] = IDENTITY_MAT4
            ibm_cache[old_ibm_acc] = append_accessor(gltf, bin_buf, mats, 5126, "MAT4", with_minmax=True)
        skin["inverseBindMatrices"] = ibm_cache[old_ibm_acc]

    # Transform Root/Hips keyframes in all animations, never mutating a shared sampler/accessor.
    for anim in gltf.get("animations", []):
        samplers = anim.get("samplers", [])
        sampler_uses: dict[int, int] = {}
        for ch in anim.get("channels", []):
            sidx = ch["sampler"]
            sampler_uses[sidx] = sampler_uses.get(sidx, 0) + 1
        for ch in anim.get("channels", []):
            tgt = ch.get("target", {})
            node_idx = tgt.get("node")
            path = tgt.get("path")
            if node_idx not in (root_idx, hips_idx) or path not in ("rotation", "translation"):
                continue
            if node_idx == root_idx and path == "translation":
                continue
            sidx = ch["sampler"]
            old_samp = samplers[sidx]
            old_out_acc = old_samp["output"]
            keys = read_accessor(gltf, bin_buf, old_out_acc)
            if node_idx == root_idx and path == "rotation":
                new_keys = [q_norm(q_mul(k, r_inv)) for k in keys]
                new_acc = append_accessor(gltf, bin_buf, new_keys, 5126, "VEC4", with_minmax=True)
            elif node_idx == hips_idx and path == "translation":
                new_keys = [q_rot_vec(r_root, k) for k in keys]
                new_acc = append_accessor(gltf, bin_buf, new_keys, 5126, "VEC3", with_minmax=True)
            elif node_idx == hips_idx and path == "rotation":
                new_keys = [q_norm(q_mul(r_root, k)) for k in keys]
                new_acc = append_accessor(gltf, bin_buf, new_keys, 5126, "VEC4", with_minmax=True)
            else:
                continue
            if sampler_uses[sidx] > 1:
                new_samp = dict(old_samp)
                new_samp["output"] = new_acc
                new_sidx = len(samplers)
                samplers.append(new_samp)
                ch["sampler"] = new_sidx
                sampler_uses[sidx] -= 1
            else:
                old_samp["output"] = new_acc
    return True


def add_helper_bones(gltf: dict, bin_buf: bytearray) -> int:
    """Adds the helper bones (`limb_weights.HELPERS`) a body lacks, at the end
    of every skin, so the bones it has keep their places."""
    nodes = gltf["nodes"]
    added: list[tuple[int, int]] = []
    for name, (parent, sits_on) in limb_weights.HELPERS.items():
        if _find_node(gltf, name) >= 0:
            continue
        parent_node = _find_node(gltf, parent)
        on_node = _find_node(gltf, sits_on)
        if parent_node < 0 or on_node < 0:
            raise ValueError(f"Missing limb bone {parent} or {sits_on}")
        node: dict = {"name": name}
        if sits_on != parent:
            for key in ("translation", "rotation"):
                if key in nodes[on_node]:
                    node[key] = list(nodes[on_node][key])
        nodes.append(node)
        nodes[parent_node].setdefault("children", []).append(len(nodes) - 1)
        added.append((len(nodes) - 1, on_node))
    if not added:
        return 0
    extended: dict[tuple, int] = {}
    for skin in gltf.get("skins", []):
        joints = skin["joints"]
        on = [joints.index(on_node) for _n, on_node in added]
        joints.extend(n for n, _on in added)
        key = (skin["inverseBindMatrices"], tuple(on))
        if key not in extended:
            mats = read_accessor(gltf, bin_buf, key[0])
            mats.extend([mats[j] for j in on])
            extended[key] = append_accessor(gltf, bin_buf, mats, 5126, "MAT4", with_minmax=True)
        skin["inverseBindMatrices"] = extended[key]
    return len(added)


def spread_rows(points: list, j_rows: list, w_rows: list, names: list[str], places: dict) -> tuple[list, list]:
    """Each point's four bones and weights, moved onto the helper bones."""
    index = {name: i for i, name in enumerate(names)}
    new_j, new_w = [], []
    for point, js, ws in zip(points, j_rows, w_rows):
        held: dict[str, float] = {}
        for j, w in zip(js, ws):
            if w > 0.0:
                held[names[j]] = held.get(names[j], 0.0) + w
        moved = sorted(limb_weights.spread(point, held, places).items(), key=lambda e: -e[1])
        moved += [("", 0.0)] * (4 - len(moved))
        new_j.append([index.get(n, 0) for n, _w in moved])
        new_w.append([w for _n, w in moved])
    return new_j, new_w


def bone_places(names: list[str], binds: list) -> dict[str, tuple[float, float, float]]:
    """Where each bone is at rest, from its inverse bind matrix."""
    out = {}
    for name, bind in zip(names, binds):
        m = mat4_inv(bind)
        out[name] = (m[12], m[13], m[14])
    return out


def spread_weights(gltf: dict, bin_buf: bytearray) -> int:
    """Moves every skinned mesh's weights onto the helper bones, written over
    the old ones where they fit."""
    count = 0
    done: set[int] = set()
    for nd in gltf["nodes"]:
        if "mesh" not in nd or "skin" not in nd or nd["mesh"] in done:
            continue
        done.add(nd["mesh"])
        skin = gltf["skins"][nd["skin"]]
        names = [gltf["nodes"][j]["name"] for j in skin["joints"]]
        places = bone_places(names, read_accessor(gltf, bin_buf, skin["inverseBindMatrices"]))
        for prim in gltf["meshes"][nd["mesh"]]["primitives"]:
            attrs = prim.get("attributes", {})
            if "JOINTS_0" not in attrs or "WEIGHTS_0" not in attrs:
                continue
            j_acc = gltf["accessors"][attrs["JOINTS_0"]]
            points = read_accessor(gltf, bin_buf, attrs["POSITION"])
            j_rows, w_rows = spread_rows(points, read_accessor(gltf, bin_buf, attrs["JOINTS_0"]),
                                         read_accessor(gltf, bin_buf, attrs["WEIGHTS_0"]), names, places)
            write_accessor(gltf, bin_buf, attrs["JOINTS_0"], j_rows)
            if gltf["accessors"][attrs["WEIGHTS_0"]]["componentType"] != 5126:
                raise ValueError("Expected float weights")
            write_accessor(gltf, bin_buf, attrs["WEIGHTS_0"], w_rows)
            assert j_acc["componentType"] in (5121, 5123)
            count += len(points)
    return count


def write_accessor(gltf: dict, bin_buf: bytearray, acc_idx: int, rows: list) -> None:
    """Writes `rows` over what the accessor holds."""
    acc = gltf["accessors"][acc_idx]
    bv = gltf["bufferViews"][acc["bufferView"]]
    k = COMP_COUNT[acc["type"]]
    packer = struct.Struct("<" + COMP_FMT[acc["componentType"]] * k)
    stride = bv.get("byteStride", packer.size)
    base = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    for i, row in enumerate(rows):
        packer.pack_into(bin_buf, base + i * stride, *row)
    if "min" in acc:
        acc["min"] = [min(r[c] for r in rows) for c in range(k)]
        acc["max"] = [max(r[c] for r in rows) for c in range(k)]


def spread_dumped(folder: pathlib.Path) -> None:
    """The weight step for meshes saved apart from the bodies (the suits and
    the modelled clothes), read and written by `reweight.tscn`."""
    for path in sorted(folder.glob("*.json")):
        if path.name.endswith(".out.json"):
            continue
        mesh = json.loads(path.read_text())
        places = bone_places(mesh["names"], mesh["binds"])
        j_rows, w_rows = spread_rows(mesh["points"], mesh["bones"], mesh["weights"], mesh["names"], places)
        path.with_suffix(".out.json").write_text(json.dumps({"bones": j_rows, "weights": w_rows}))
        print(f"mesh  {path.stem}: {len(j_rows)} points")


def snapshot_anim_channels(gltf: dict) -> dict[str, int]:
    return {a["name"]: len(a.get("channels", [])) for a in gltf.get("animations", [])}


def verify_glb(path: pathlib.Path, expected_channels: dict[str, int], expect_helpers: bool) -> None:
    gltf, bin_buf = load_glb(path)
    root_idx = _find_node(gltf, "Root")
    assert root_idx >= 0, f"{path}: missing Root"
    assert "rotation" not in gltf["nodes"][root_idx], f"{path}: Root still has rotation"
    assert len(gltf.get("skins", [])) >= 1, f"{path}: missing skins"
    actual_channels = snapshot_anim_channels(gltf)
    assert actual_channels == expected_channels, (
        f"{path}: animation channel count changed: {actual_channels} vs {expected_channels}"
    )
    if expect_helpers:
        helper_indices = {name: _find_node(gltf, name) for name in limb_weights.HELPERS}
        assert all(i >= 0 for i in helper_indices.values()), f"{path}: missing helper bones"
        for skin in gltf["skins"]:
            assert all(i in skin["joints"] for i in helper_indices.values()), f"{path}: a skin lacks a helper bone"
        hits = {name: 0 for name in helper_indices}
        for nd in gltf["nodes"]:
            if "mesh" not in nd or "skin" not in nd:
                continue
            joints = gltf["skins"][nd["skin"]]["joints"]
            j_lookup = {joints.index(nidx): name for name, nidx in helper_indices.items()}
            for prim in gltf["meshes"][nd["mesh"]]["primitives"]:
                attrs = prim.get("attributes", {})
                if "JOINTS_0" not in attrs or "WEIGHTS_0" not in attrs:
                    continue
                j_rows = read_accessor(gltf, bin_buf, attrs["JOINTS_0"])
                w_rows = read_accessor(gltf, bin_buf, attrs["WEIGHTS_0"])
                for jr, wr in zip(j_rows, w_rows):
                    for j, w in zip(jr, wr):
                        if w > 0.001 and j in j_lookup:
                            hits[j_lookup[j]] += 1
        assert all(v > 0 for v in hits.values()), f"{path}: helper bone moves no skin: {hits}"


def main() -> int:
    if len(sys.argv) == 3 and sys.argv[1] == "--meshes":
        spread_dumped(pathlib.Path(sys.argv[2]))
        return 0
    for rel in BODIES:
        path = pathlib.Path(rel)
        gltf, bin_buf = load_glb(path)
        expected = snapshot_anim_channels(gltf)
        did_root = canonicalize_root(gltf, bin_buf)
        added = add_helper_bones(gltf, bin_buf)
        points = spread_weights(gltf, bin_buf)
        save_glb(path, gltf, bin_buf)
        verify_glb(path, expected, expect_helpers=True)
        print(f"body  {rel}: root={did_root} anims={len(expected)} helpers_added={added} points={points}")

    for rel in CLIPS:
        path = pathlib.Path(rel)
        gltf, bin_buf = load_glb(path)
        expected = snapshot_anim_channels(gltf)
        did_root = canonicalize_root(gltf, bin_buf)
        save_glb(path, gltf, bin_buf)
        verify_glb(path, expected, expect_helpers=False)
        print(f"clips {rel}: root={did_root} anims={len(expected)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
