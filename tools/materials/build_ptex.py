"""Build the Ares Material Maker graphs (.ptex) from the GLSL sources in src/.

Each graph is: one custom shader node (albedo, metallic, roughness, AO, height in mm)
-> Material Maker's library normal_map2 node (height -> normal) -> the Material node.

Normal strength: normal_map2 (Sobel) produces slope = amount / 16 * dh/duv. With height in mm
and the tile covering tile_m metres, the physically correct amount is 16 / (tile_m * 1000).
The per-material exaggeration scales that.

Usage: python -I build_ptex.py            (writes the *.ptex graphs next to this script)
"""
import json
import pathlib

HERE = pathlib.Path(__file__).resolve().parent
SRC = HERE / "src"
TILE_M = 0.5  # default tile size in metres, for the normal strength

MATERIALS = {
    # name: (normal exaggeration over physical, metres the tile covers)
    "armor_plate": (2.0, TILE_M),
    "fabric_weave": (1.5, TILE_M),
    "webbing": (1.5, TILE_M),
    "rubber": (2.0, TILE_M),
    "gunmetal": (2.0, 0.25),
    "polymer": (1.5, 0.15),
    "carpaint": (3.0, 1.0),
    "rustpaint": (1.5, 0.6),
    # World surfaces (assets/textures/<Name>, exported by export_surfaces.ps1)
    "concrete_cast": (1.5, 4.5),
    "steel_worn": (2.0, 2.5),
    "glacial_ice": (1.5, 3.0),
    "frost_rock": (2.0, 6.0),
    "river_ice": (1.5, 4.0),
    "thin_ice": (1.5, 4.0),
    "wood_planks": (2.0, 2.0),
    "leather": (2.0, 1.0),
}


def shader_node(name: str, glsl: str) -> dict:
    def out(kind, expr):
        return {"type": kind, kind: expr}

    return {
        "name": "ares_surface",
        "node_position": {"x": -400, "y": 0},
        "parameters": {},
        "type": "shader",
        "shader_model": {
            "name": f"Ares {name}",
            "code": "",
            "global": glsl,
            "instance": "",
            "inputs": [],
            "parameters": [],
            "outputs": [
                out("rgb", "ares_out_albedo($uv)"),
                out("f", "ares_out_metallic($uv)"),
                out("f", "ares_out_roughness($uv)"),
                out("f", "ares_out_ao($uv)"),
                out("f", "ares_out_height($uv)"),
            ],
        },
    }


def material_node() -> dict:
    return {
        "name": "Material",
        "node_position": {"x": 200, "y": 0},
        "type": "material",
        "parameters": {
            "albedo_color": {"a": 1, "b": 1, "g": 1, "r": 1, "type": "Color"},
            "ao_light_affect": 1,
            "depth_scale": 1,
            "emission_energy": 1,
            "metallic": 1,
            "normal_scale": 1,
            "resolution": 1,
            "roughness": 1,
            "size": 10,
            "subsurf_scatter_strength": 0,
        },
    }


def build(name: str, exaggeration: float, tile_m: float = TILE_M) -> dict:
    glsl = (SRC / "common.glsl").read_text() + "\n" + (SRC / f"{name}.glsl").read_text()
    amount = 16.0 / (tile_m * 1000.0) * exaggeration
    normal = {
        "name": "normal_map",
        "node_position": {"x": -100, "y": 200},
        "type": "normal_map2",
        "parameters": {"buffer": 1, "param2": 0, "size": 10, "strength": amount},
    }
    # Material inputs: 0 albedo, 1 metallic, 2 roughness, 3 emission, 4 normal, 5 ao, 6 depth, 7 opacity, 8 sss
    conns = [
        ("ares_surface", 0, "Material", 0),
        ("ares_surface", 1, "Material", 1),
        ("ares_surface", 2, "Material", 2),
        ("ares_surface", 3, "Material", 5),
        ("ares_surface", 4, "normal_map", 0),
        ("normal_map", 0, "Material", 4),
    ]
    return {
        "name": name,
        "label": "Graph",
        "type": "graph",
        "node_position": {"x": 0, "y": 0},
        "parameters": {},
        "nodes": [shader_node(name, glsl), normal, material_node()],
        "connections": [
            {"from": a, "from_port": ap, "to": b, "to_port": bp} for a, ap, b, bp in conns
        ],
    }


if __name__ == "__main__":
    for mat, (ex, tile_m) in MATERIALS.items():
        out = HERE / f"{mat}.ptex"
        out.write_text(json.dumps(build(mat, ex, tile_m), indent="\t"))
        print("wrote", out)
