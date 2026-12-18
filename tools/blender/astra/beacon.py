"""blender -b -P beacon.py  |  writes beacon.glb beside this script"""
import bpy
from math import cos, sin, tau
from mathutils import Vector as V
from pathlib import Path

bpy.ops.wm.read_factory_settings(use_empty=True)
M, R, H, G, S = range(5)
materials = []
for name, rgb, rough, metallic in [
    ('metal','324259',.78,.6), ('rust','6B4A3A',.85,0),
    ('hazard','D9A01A',.65,0), ('glow','FF8C33',.4,0),
    ('snow','D6DEEB',.9,0)]:
    mat = bpy.data.materials.new(name)
    if bpy.app.version < (5,0,0):
        mat.use_nodes = True
    p = mat.node_tree.nodes.get('Principled BSDF').inputs
    color = [((v/255+.055)/1.055)**2.4 for v in bytes.fromhex(rgb)] + [1]
    p['Base Color'].default_value = color
    p['Roughness'].default_value = rough
    p['Metallic'].default_value = metallic
    if name == 'glow':
        p['Emission Color'].default_value = color
        p['Emission Strength'].default_value = 4
    materials.append(mat)

verts, faces, slots, objects = [], [], [], []

def loft(rows, mat=M, caps=True):
    n = len(rows[0])
    start = len(verts)
    for k, row in enumerate(rows):
        verts.extend(row)
        if k:
            a = start + (k-1)*n
            for i in range(n):
                b, c = a+i, a+(i+1)%n
                faces.append((b,c,c+n,b+n))
                slots.append(mat)
    if caps:
        faces.extend([tuple(reversed(range(start,start+n))),
                      tuple(range(len(verts)-n,len(verts)))])
        slots.extend([mat,mat])

def bar(a,b,w,d,mat=M,caps=True):
    a,b = V(a),V(b)
    axis = (b-a).normalized()
    u = axis.cross(V((0,0,1)))
    u = u.normalized() if u.length else V((1,0,0))
    v = axis.cross(u)
    loft([[p+u*(i*w/2)+v*(j*d/2) for i,j in corners]
          for p in (a,b)],mat,caps)

corners = [(-1,-1),(1,-1),(1,1),(-1,1)]

def box(z,w,d,h,mat=M,x=0,y=0):
    bar((x,y,z-h/2),(x,y,z+h/2),w,d,mat)

def rounds(profile,mat=M,n=16,x=0,y=0,caps=True):
    loft([[(x+w*cos(i*tau/n),y+d*sin(i*tau/n),z)
           for i in range(n)] for z,w,d in profile],mat,caps)

def foot(fine):
    box(.055,1.6,1.6,.11)
    box(.265,.65,.65,.33)
    box(.49,.72,.72,.14,H)
    box(.575,.76,.76,.05)
    if fine:
        box(.124,1.46,1.46,.032,S)
        box(.406,.75,.75,.047,R)
        box(.19,.79,.79,.11)
        box(.17,.56,.21,.08,M,0,-.51)
        for y in (-.58,-.52,-.46):
            box(.215,.52,.022,.017,R,0,y)
    for i,j in corners:
        bar((i*.31,j*.31,.53),(i*.65,j*.65,.09),.113,.087)
        if fine:
            x,y = i*.71,j*.71
            box(.14,.178,.178,.064,R,x,y)
            rounds([(0,.022,.022),(.16,.045,.045),(.35,.045,.045),
                    (.36,.072,.072),(.39,.072,.072)],M,8,x,y)
            rounds([(.384,.065,.065),(.405,.053,.053)],R,6,x,y)
            rounds([(.24,.038,.038),(.276,.038,.038)],R,6,i*.35,j*.35)

def tower(fine):
    for i,j in corners:
        box(2.77,.078,.078,4.46,M,i*.22,j*.22)
    levels = [.57,1.39,2.21,3.03,3.85,4.14,4.72]
    for i,j in corners:
        def point(t,z,r=.22):
            return (i*r,j*t,z) if i==j else (i*t,j*r,z)
        for a,b in zip(levels,levels[1:]):
            if a == 3.85:
                continue
            for s in (-1,1):
                r = .22+s*.015
                bar(point(.22*s,a,r),point(-.22*s,b,r),.028,.049,M,False)
        for z in levels[1:4]:
            bar(point(-.22,z),point(.22,z),.052,.06,M,False)
            if fine:
                x,y,_ = point(.22,z)
                box(z,.094,.094,.17,R,x,y)
                for h in (-.049,.049):
                    bar(point(.22,z+h,.261),point(.22,z+h,.284),.032,.032)
    box(4,.54,.54,.25,G)
    for z in (3.845,4.155):
        box(z,.595,.595,.06)
        if fine:
            box(z,.599,.599,.016,R)

def panel(fine):
    box(1.3,.41,.236,.48,M,0,-.36)
    box(1.39,.252,.037,.056,G,0,-.502)
    if fine:
        box(1.3,.375,.023,.439,R,0,-.48)
        box(1.3,.35,.019,.416,M,0,-.495)
        box(1.39,.289,.015,.096,R,0,-.508)
        box(1.55,.444,.288,.032,M,0,-.375)
        for z in (1.17,1.42):
            box(z,.046,.055,.075,R,-.192,-.47)
        for z in (1.16,1.2,1.24,1.28):
            box(z,.155,.028,.015,M,-.05,-.51)
        box(1.214,.052,.04,.119,R,.108,-.516)
        box(1.235,.028,.026,.04,G,.108,-.54)
        for s in (-1,1):
            path = [(s*x,y,z) for x,y,z in [
                (.085,-.407,1.08),(.085,-.407,.94),(.119,-.44,.74),
                (.143,-.433,.52),(.135,-.36,.32),(.115,-.30,.31)]]
            for a,b in zip(path,path[1:]):
                bar(a,b,.034,.034)
            for x,y,z in path[1:3]:
                box(z,.049,.049,.054,R,x,y)

def lamp(fine):
    n = 20 if fine else 12
    def disk(z,x,y,h,m=M):
        rounds([(z-h/2,x,y),(z+h/2,x,y)],m,n)
    box(4.69,.57,.55,.08)
    disk(4.755,.56,.327,.07,G)
    disk(4.736,.33,.294,.092)
    disk(5.19,.48,.244,.8,R)
    count = 7 if fine else 4
    for k in range(count):
        z = 4.79+k*.8/count
        rounds([(z,.507,.267),(z+.8/count-.023,.507,.267)],G,n)
    disk(4.805,.566,.307,.048)
    disk(5.578,.56,.31,.059)
    rounds([(5.595,.628,.36),(5.64,.628,.36),(5.715,.431,.257)],M,n)
    if fine:
        rounds([(5.644,.601,.343),(5.732,.44,.263),
                (5.75,.388,.221)],S,n)
        for z in (4.78,5.62):
            rounds([(z-.014,.737,.427),(z+.014,.737,.427),
                    (z+.014,.715,.405),(z-.014,.715,.405),
                    (z-.014,.737,.427)],R,n,caps=False)
    if fine:
        for z in (4.84,5.53):
            disk(z,.551,.302,.018,R)
    for k in range(n//2):
        a = (2*k+1)*tau/n
        def at(x,y,z):
            return (x*cos(a),y*sin(a),z)
        bar(at(.726,.415,4.76),at(.726,.415,5.64),.036,.036)
        for z in (4.78,5.62):
            bar(at(.31,.186,z-.055 if z<5 else z),at(.754,.439,z),.041,.049,M,False)
        if fine:
            bar(at(.51,.276,4.8),at(.51,.276,5.58),.022,.027,M,False)

def finish(name,budget,collision=False):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts,[],faces)
    mesh.update()
    if not collision:
        for m in materials:
            mesh.materials.append(m)
    uv = mesh.uv_layers.new(name='UVMap')
    for f,m in zip(mesh.polygons,slots):
        if not collision:
            f.material_index = m
        # Planar tiling coordinates in metres, upright on vertical faces.
        normal = f.normal
        u = V((0,0,1)).cross(normal)
        u = u.normalized() if u.length > .001 else V((1,0,0))
        v = normal.cross(u)
        for i in f.loop_indices:
            p = mesh.vertices[mesh.loops[i].vertex_index].co
            uv.data[i].uv = (p.dot(u),p.dot(v))
    obj = bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(obj)
    objects.append(obj)
    mesh.calc_loop_triangles()
    assert len(mesh.loop_triangles) <= budget, (name,len(mesh.loop_triangles))
    verts.clear()
    faces.clear()
    slots.clear()

for lod,budget in enumerate((4000,1500)):
    for build in (foot,tower,panel,lamp):
        build(lod==0)
    finish('Beacon_LOD'+str(lod),budget)

box(.3,1.6,1.6,.6)
box(2.8,.5,.5,4.4)
rounds([(4.65,.55,.27),(5.75,.55,.27)],G,12)
finish('Beacon_LOD2',300)
for name,size in [('mast',(2.5,.5,.5,5)),('foot',(.3,1.6,1.6,.6)),
                  ('head',(5.2,1.1,.5,1.1))]:
    box(*size)
    finish('Beacon_COL_'+name,12,True)

out = Path(__file__).resolve().with_name('beacon.glb')
bpy.ops.export_scene.gltf(filepath=str(out),export_format='GLB',
    export_yup=True,export_apply=True,export_materials='EXPORT',
    export_texcoords=True,export_normals=True,export_animations=False,
    export_cameras=False,export_lights=False)
for obj in objects:
    print(obj.name,len(obj.data.loop_triangles),'triangles')
axes = list(zip(*(p.co for obj in objects for p in obj.data.vertices)))
print('Bounds XYZ (m)',[(round(min(a),4),round(max(a),4)) for a in axes])


