"""Verge Concourse gate. Run blender -b -P gate.py. Dimensions in metres."""
import bpy, math, os
from mathutils import Vector

bpy.ops.wm.read_factory_settings(use_empty=True)
out = os.path.dirname(os.path.abspath(__file__))
materials = []
for name, rgb, rough, metallic in [
    ("metal", "858C9E", .45, .8), ("concrete_dark", "2B364F", .9, 0),
    ("trim", "9EA8C7", .5, 0), ("glow", "FFFFFF", .5, 0),
    ("screen", "101218", .2, 0)]:
    m = bpy.data.materials.new(name)
    if bpy.app.version < (5, 0, 0):
        m.use_nodes = True
    m.use_backface_culling = True
    inputs = m.node_tree.nodes.get("Principled BSDF").inputs
    def linear(c):
        return c/12.92 if c <= .04045 else ((c+.055)/1.055)**2.4
    color = tuple(linear(c/255) for c in bytes.fromhex(rgb)) + (1,)
    inputs["Base Color"].default_value = color
    inputs["Roughness"].default_value = rough
    inputs["Metallic"].default_value = metallic
    if name == "glow":
        inputs["Emission Color"].default_value = color
        inputs["Emission Strength"].default_value = 3
    materials.append(m)
M, D, T, G, S = range(5)
verts, faces, slots = [], [], []

# Extrude an XZ outline. Depth increases toward the viewer (-Y).
def slab(poly, back, front, mat, side=1):
    p = [(side*x,z) for x,z in poly]
    n = len(p)
    if sum(x*p[(i+1)%n][1]-z*p[(i+1)%n][0] for i,(x,z) in enumerate(p)) < 0:
        p.reverse()
    k = len(verts)
    for d in (front, back):
        verts.extend((x,-d,z) for x,z in p)
    faces.extend([list(range(k,k+n)), list(reversed(range(k+n,k+2*n)))])
    for i in range(n):
        a, b = k+i, k+(i+1)%n
        faces.append((a,a+n,b+n,b))
    slots.extend([mat]*(n+2))

def box(x,r,z,h,b,f,m,s=1,c=0):
    p = [(x,z),(r,z),(r,h),(x,h)]
    if c:
        p = [(x+c,z),(r-c,z),(r,z+c),(r,h-c),
             (r-c,h),(x+c,h),(x,h-c),(x,z+c)]
    slab(p,b,f,m,s)

def arch(x,h,c,w,b,f,m,base=0):
    def path(a,t,q):
        return [(-a,base),(-a,t-q),(-a+q,t),(a-q,t),(a,t-q),(a,base)]
    slab(path(x+w,h+w,c+.586*w)+path(x,h,c)[::-1],b,f,m)

def finish(name, bevel=False, collision=False):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts,[],faces)
    mesh.update()
    obj = bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(obj)
    if not collision:
        for m in materials:
            mesh.materials.append(m)
        for face,i in zip(mesh.polygons,slots):
            face.material_index = i
    verts.clear()
    faces.clear()
    slots.clear()
    if bevel:
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new("Edge breaks","BEVEL")
        mod.width = .022
        mod.segments = 1
        mod.harden_normals = False
        bpy.ops.object.modifier_apply(modifier=mod.name)
    # Local planar UVs at one repeat per metre, including bevels.
    uv = mesh.uv_layers.new(name="UVMap")
    for face in mesh.polygons:
        normal = face.normal
        u = Vector((0,0,1) if abs(normal.z)<.95 else (0,1,0)).cross(normal).normalized()
        v = normal.cross(u)
        for i in face.loop_indices:
            co = mesh.vertices[mesh.loops[i].vertex_index].co
            if face.material_index == S:
                uv.data[i].uv = ((co.x-math.copysign(5.2,co.x))/.8+.5,(co.z-.9)/1.2)
            else:
                uv.data[i].uv = (co.dot(u),co.dot(v))
    return len(mesh.loop_triangles)

for lod,limit in enumerate((12000,5000,1500)):
    near = lod == 0
    # Header, recessed lintel and projecting outer hood.
    box(-4.2,4.2,12,13.2,-1.2,.91,D)
    slab([(-6.7,13.2),(6.7,13.2),(6.7,13.66),(6.26,14.1),
          (-6.26,14.1),(-6.7,13.66)],-1.2,2.01,M)
    arch(4.2,12,.08,.27,.91,1.05,M)
    arch(4.26,12.06,.11,.12,1.04,1.065,G)
    box(-4.2,4.2,11.96,12.02,.82,.96,G)
    arch(5.8,13.2,.34,.73,2.0,2.19,M,.55)
    arch(5.93,13.33,.42,.13,2.185,2.21,G,.57)
    if lod < 2:
        arch(4.46,12.26,.24,.15,.88,1.14,D,.53)
        arch(4.53,12.33,.28,.09,1.13,1.18,T,.53)
        arch(5.86,13.26,.38,.27,2.18,2.195,D,.56)
        arch(6.35,13.75,.66,.055,2.18,2.205,T,.65)
        slab([(-4.54,13.17),(-3.83,12.48),(3.83,12.48),(4.54,13.17)],.87,1.18,M)
        slab([(-3.94,13.16),(-3.67,12.9),(3.67,12.9),(3.94,13.16)],1.17,1.21,T)
        if near:
            slab([(-3.78,12.79),(-3.74,12.75),(3.74,12.75),(3.78,12.79)],1.17,1.19,D)
    else:
        box(-5.8,5.8,12.32,13.2,.88,1.2,M)
    for s in (-1,1):
        box(4.2,5.8,0,13.2,-1.2,.91,D,s)
        box(5.8,6.7,0,13.2,-1.2,2.0,D,s)
        box(5.8,6.7,0,1,2.0,2.26,D,s,.07)
        box(4.2,5.8,0,.56,.91,1.46,D,s)
        if lod == 2:
            box(4.55,5.8,.55,13.2,.9,1.2,M,s)
            continue
        # Machined foot and display pocket, centre x=5.2.
        box(4.2,5.8,.04,.23,1.44,1.54,M,s,.055)
        box(4.24,5.79,.27,.44,1.41,1.51,T,s,.04)
        box(4.31,5.78,.47,.62,1.11,1.47,M,s,.05)
        box(5.82,6.68,.05,.24,2.24,2.3,M,s,.04)
        box(6.15,6.62,.32,.91,2.24,2.28,M,s,.08)
        box(4.62,5.78,.61,2.48,.9,1.099,D,s)
        # One front-facing display quad with a dedicated 0..1 UV rectangle.
        k = len(verts)
        verts.extend((5.2*s+dx,-1.1,z) for dx,z in
                     [(-.4,.9),(.4,.9),(.4,2.1),(-.4,2.1)])
        faces.append((k,k+1,k+2,k+3))
        slots.append(S)
        for x,r in [(4.62,4.8),(5.6,5.78)]:
            box(x,r,.62,2.46,1.07,1.2,M,s)
        for z,h in [(.62,.9),(2.1,2.46)]:
            box(4.8,5.6,z,h,1.07,1.2,M,s)
        if near:
            for x,r in [(4.74,4.8),(5.6,5.66)]:
                box(x,r,.84,2.16,1.19,1.212,T,s)
            for z,h in [(.84,.9),(2.1,2.16)]:
                box(4.8,5.6,z,h,1.19,1.212,T,s)
            for x,z in [(4.72,.74),(5.68,.74),(4.72,2.33),(5.68,2.33),
                        (6.26,.46),(6.51,.46),(6.26,.77),(6.51,.77)]:
                d = 1.2 if x<6 else 2.28
                for rad,dep,mat in [(.054,.006,D),(.036,.018,T)]:
                    slab([(x+rad*math.cos(i*math.pi/3),z+rad*math.sin(i*math.pi/3))
                          for i in range(6)],d-.01,d+dep,mat,s)
            for i in range(4):
                box(4.98,5.42,2.19+i*.06,2.219+i*.06,1.19,1.206,D,s)
        # Staggered mitres reveal the dark structural spine.
        levels = [(2.5,4.15,0,.36),(4.19,9.36,.36,-.86),(9.4,12.1,-.86,0)]
        for z,h,a,b in levels:
            slab([(4.62,z),(5.78,z+a),(5.78,h+b),(4.62,h)],.9,1.2,M,s)
        slab([(4.62,12.15),(5.78,12.15),(5.78,13.18),
              (4.62,13.18),(3.93,12.47),(4.3,12.47)],.9,1.2,M,s)
        if near:
            slab([(4.66,4.32),(4.83,4.46),(4.83,9.05),(4.66,9.21)],1.19,1.22,T,s)
            for z,h in [(1.02,3.6),(3.64,10.6),(10.64,13.17)]:
                box(6.54,6.69,z,h,1.99,2.09,M,s,.045)
    # Flush deck insert, separate luminous inlay.
    box(-4.7,4.7,-.05,-.012,0,3.2,D)
    box(-4.65,4.65,-.019,0,3.015,3.145,G)
    for x,r in [(-4.7,-2.82),(-2.8,2.8),(2.82,4.7)]:
        box(x,r,-.019,0,0,2.985,M)
    count = finish("Gate_LOD"+str(lod),near)
    assert count <= limit, count

for s,label in [(-1,"l"),(1,"r")]:
    for part,x,r,h,f in [("pillar",4.2,5.8,13.2,1.2),("flange",5.8,6.7,13.2,2.19),
                         ("plinth",5.8,6.7,1,2.3),("foot",4.2,5.8,.62,1.54)]:
        box(x,r,0,h,-1.2,f,D,s)
        finish("Gate_COL_"+part+"_"+label,collision=True)
for part,x,z,h,f in [("lintel",4.2,11.96,13.6,1.2),("crown",6.7,13.2,14.1,2.19)]:
    box(-x,x,z,h,-1.2,f,D)
    finish("Gate_COL_"+part,collision=True)

bpy.ops.export_scene.gltf(filepath=os.path.join(out,"gate.glb"),export_format="GLB",
    export_yup=True,export_apply=True,export_materials="EXPORT",export_animations=False,
    export_cameras=False,export_lights=False)
points = []
for obj in bpy.context.scene.objects:
    print(obj.name,len(obj.data.loop_triangles),"triangles")
    points.extend(obj.bound_box)
for fn in (min,max):
    print(fn.__name__,"XYZ (m)",tuple(round(fn(axis),4) for axis in zip(*points)))

