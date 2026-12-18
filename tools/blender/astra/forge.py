"""The Forge. Run blender -b -P forge.py in the desired output directory."""
import bpy
from math import sin, cos, pi
from mathutils import Vector as V
from pathlib import Path

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
M, C, R, S, G, T, H = range(7)
mats = []
for name, rgb, rough, power in [
    ('metal', '80736B', .7, 0), ('concrete_dark', '4C4038', .95, 0),
    ('rust', '8C4A30', .85, 0), ('soot', '1A1514', 1, 0),
    ('glow', 'FF5914', .5, 4), ('trim', '40E6FF', .5, 2),
    ('hazard', 'D9A01A', .5, 0)]:
    def linear(v):
        x = v / 255
        return x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4
    rgba = (*map(linear, bytes.fromhex(rgb)), 1)
    mat = bpy.data.materials.new(name)
    if bpy.app.version < (5,0,0):
        mat.use_nodes = True
    mat.use_backface_culling = True
    p = mat.node_tree.nodes['Principled BSDF'].inputs
    p['Base Color'].default_value = rgba
    p['Roughness'].default_value = rough
    p['Metallic'].default_value = .6 if name == 'metal' else 0
    if power:
        p['Emission Color'].default_value = rgba
        p['Emission Strength'].default_value = power
    mats.append(mat)

# Local coordinates are across, out, up. Rotate each facade in quarter turns.
sides = ('xp', 'zn', 'xn', 'zp')  # exported Y-up names
signs = (-1, 1)
verts, faces, slots, colors, uv = [], [], [], [], []
colliders = {}
counts = {}
bounds = []

def world(pt):
    u, d, z = pt
    return ((d,-u,z), (u,d,z), (-d,u,z), (-u,-d,z))[side]

def face(m, *points, tint=1):
    pts = [V(world(q)) for q in points]
    a = (pts[1] - pts[0]).normalized()
    b = a.cross(pts[-1] - pts[0]).normalized().cross(a)
    faces.append(tuple(range(len(verts), len(verts) + len(pts))))
    slots.append(m)
    for q in pts:
        verts.append(q)
        uv.extend((q.dot(a), q.dot(b)))
        colors.extend((*(tint if isinstance(tint, tuple) else (tint,)*3), 1))

def finish(name, limit=12):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    if limit > 12:
        for mat in mats:
            mesh.materials.append(mat)
        mesh.polygons.foreach_set('material_index', slots)
        col = mesh.color_attributes.new('Color', 'FLOAT_COLOR', 'POINT')
        col.data.foreach_set('color', colors)
    mesh.uv_layers.new().data.foreach_set('uv', uv)
    for e in mesh.edges:
        e.use_edge_sharp = True
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    counts[name] = sum(len(f)-2 for f in faces)
    assert counts[name] <= limit, (name, counts[name], limit)
    bounds.extend(obj.bound_box[:])
    for buf in (verts, faces, slots, colors, uv):
        buf.clear()

def box(m, x, y, z, w, d, h, tint=1, col=None):
    if col and lod == 0:
        colliders[col] = side, (x,y,z,w,d,h)
    a,b = x-w/2, x+w/2
    c,e = y-d/2, y+d/2
    l,t = z-h/2, z+h/2
    ring = [(a,c),(b,c),(b,e),(a,e)]
    face(m, *((u,v,t) for u,v in ring), tint=tint)
    face(m, *((u,v,l) for u,v in reversed(ring)), tint=tint)
    for (u,v),(i,j) in zip(ring, ring[1:]+ring[:1]):
        face(m,(u,v,l),(i,j,l),(i,j,t),(u,v,t),tint=tint)

def plate(m,x,y,z,w,h,tint=1):
    a,b,l,t = x-w/2,x+w/2,z-h/2,z+h/2
    face(m,(a,y,l),(a,y,t),(b,y,t),(b,y,l),tint=tint)

def rod(m, start, end, radius, n=8, tint=1):
    a,b = V(start),V(end)
    axis = (b-a).normalized()
    u = axis.cross(V((0,1,0)) if abs(axis.y)<.9 else V((0,0,1))).normalized()
    v = axis.cross(u)
    ring = [radius*(u*cos(i*2*pi/n)+v*sin(i*2*pi/n)) for i in range(n)]
    for i,r in enumerate(ring):
        q = ring[i-1]
        face(m,a+q,a+r,b+r,b+q,tint=tint)
        if i >= 2:
            face(m,a+ring[0],a+r,a+q,tint=tint)
            face(m,b+ring[0],b+q,b+r,tint=tint)

def bolt(x,y,z):
    if not lod:
        rod(R,(x,y-.01,z),(x,y+.065,z),.081,6)

def truss(x,y,z,w,h,n):
    # Recessed black web, rolled chords and crossing flat straps.
    plate(S,x,y,z+h/2,w,h)
    for s in signs:
        box(M,x+s*w/2,y+.09,z+h/2,.19,.23,h)
    if lod == 2:
        n = max(3,n-1)
    for i in range(n):
        a,b = z+i*h/n,z+(i+1)*h/n
        for s in signs:
            l,r = x-s*w/2,x+s*w/2
            d = y+.08+s*.014
            face(M,(l-.11,d,a),(r-.11,d,b),(r+.11,d,b),(l+.11,d,a))
        plate(R if i%3==0 else M,x,y+.11,a+.08,w,.16)
        if not lod:
            box(M,x,y+.13,(a+b)/2,.37,.08,.36,.8)
            bolt(x,y+.17,(a+b)/2)

def furnace():
    # Solid returns around a genuine 800 mm deep, round-headed recess.
    edge = 7 if side%2==0 else 6.2
    for s in signs:
        box(C,s*(edge+1.4)/2,6.6,4.5,edge-1.4,.8,11)
        box(S,s*1.405,6.62,2.1,.01,.84,4.2)
        box(M,s*1.63,7.09,2.1,.46,.24,4.2)
        if lod < 2:
            box(R,s*1.47,7.215,2.1,.12,.06,4.2)
            for i in range(6):
                bolt(s*1.73,7.21,.34+i*.69)
            # Armoured cheeks and hinged straps.
            if side%2 or s<0:
                box(M,s*2.5,7.07,2.16,1.21,.16,4.26,.66)
                plate(S,s*2.5,7.16,2.25,.91,3.44)
                plate(M,s*2.5,7.17,2.25,.79,3.32,.77)
                if not lod:
                    for z in (.68,1.37,2.23,3.06,3.8):
                        bolt(s*2.78,7.17,z)
                    for i in range(6):
                        plate(S,s*2.47,7.18,1.71+i*.19,.44,.087)
                    # Service conduit and wall clamps.
                    rod(R,(s*3.54,7.18,.19),(s*3.54,7.18,7.46),.125)
                    for z in (.34,2.66,4.88,7.32):
                        box(M,s*3.54,7.14,z,.52,.38,.17)
                        bolt(s*3.54,7.33,z)
                    for z in (4.69,6.28):
                        box(M,s*3.04,7.045,z,1.76,.1,1.51,.69)
                        for j in signs:
                            bolt(s*3.04+j*.69,7.095,z-.59)
                for z in (1,3.45):
                    box(R,s*2.18,7.23,z,1.02,.14,.21)
                    bolt(s*2.55,7.3,z)
                    if not lod:
                        rod(M,(s*1.93,7.31,z-.27),(s*1.93,7.31,z+.27),.14)
        box(C,s*5.48,7.12,.4,2.98,.66,1.36)
        if lod == 2:
            continue
        # Raked hydraulic ram and forked bearing shoes.
        box(M,s*5.48,7.06,4.49,2.74,.17,6.73,.58)
        for k in signs:
            box(M,s*5.48+k*1.24,7.19,4.48,.19,.24,6.78)
        if not lod:
            box(M,s*5.48,7.21,.96,2.96,.56,.24)
            for j in range(5):
                bolt(s*5.48-1.16+j*.58,7.45,.46)
                z = 1.83+1.28*j
                plate(S,s*5.48,7.15,z,2.33,1.26)
                plate(M,s*5.48,7.16,z,2.26,1.19,.76)
                bolt(s*4.24,7.31,z)
        for z in (1.48,6.73):
            x = s*(6.09 if z<2 else 4.87)
            box(S,x,7.21,z,.98,.38,.85)
            if not lod:
                rod(M,(x-.49,7.32,z),(x+.49,7.32,z),.235)
                for k in signs:
                    box(R,x+k*.37,7.29,z,.14,.52,.64)
                    bolt(x+k*.37,7.53,z)
        def ram(t):
            return (s*(6.09-1.22*t),7.32,1.48+5.25*t)
        rod(M,ram(0),ram(1),.151)
        rod(R,ram(.48),ram(.97),.236)
        if not lod:
            for t in (.07,.48,.89):
                rod(M,ram(t),ram(t+.038),.266)
            for i in range(7):
                bolt(s*6.72,7.31,1.75+.88*i)
    box(C,0,6.6,7.8,2.8,.8,4.4)
    box(C,0,6.6,-.5,2.8,.8,1)
    plate(G,0,6.201,2.1,2.8,4.2)
    face(G,(-1.4,6.2,0),(1.4,6.2,0),(1.4,7,0),(-1.4,7,0))
    n = (16,10,4)[lod]
    for i in range(n):
        a,b = pi*i/n,pi*(i+1)/n
        def arc(r,t,d):
            return (r*cos(t),d,4.2+r*sin(t))
        p,q = arc(1.4,a,7),arc(1.4,b,7)
        face(G,(0,6.201,4.2),arc(1.4,b,6.201),arc(1.4,a,6.201))
        face(S,arc(1.4,b,6.2),q,p,arc(1.4,a,6.2))
        top = [(v[0],7,5.6) for v in (q,p) if v[2]<5.6]
        face(C,q,*top,p)
        for ri,ro,d,m in [(1.4,1.86,7.21,M),(1.4,1.53,7.245,R)]:
            face(m,arc(ri,b,d),arc(ro,b,d),arc(ro,a,d),arc(ri,a,d),tint=.76+.12*(i%3))
            back = 7 if m==M else 7.21
            face(m,arc(ri,b,back),arc(ri,b,d),arc(ri,a,d),arc(ri,a,back))
            face(m,arc(ro,a,back),arc(ro,a,d),arc(ro,b,d),arc(ro,b,back))
        if not lod:
            for j in range(3):
                y = 6.28+j*.28
                face(R,arc(1.398,b,y),arc(1.398,b,y+.093),
                     arc(1.398,a,y+.093),arc(1.398,a,y))
            face(S,arc(1.54,a+.009,7.216),arc(1.86,a+.009,7.216),
                 arc(1.86,a,7.216),arc(1.54,a,7.216))
        bolt(*arc(1.72,(a+b)/2,7.21))
    box(M,0,7.16,6.08,.68,.35,.91)
    if not lod:
        for s in signs:
            bolt(s*.21,7.335,6.17)
            for j in range(3):
                box(R,s*1.41,6.3265+j*.28,2.1,.024,.093,4.2)
            box(M,s*1.19,7.045,6.64,1.55,.11,1.52,.78)
            plate(S,s*1.19,7.107,6.69,1.32,1.07)
            for j in range(5):
                box(M,s*1.19,7.16,6.29+j*.201,1.27,.15,.092)
        box(M,0,7.06,7.52,4.22,.26,.18)
    for z,h,m in [(8.15,.7,H),(9.52,.3,T)]:
        plate(m,0,7.025,z,14,h)
    if lod<2:
        for z in (7.67,8.63,9.84):
            box(M,0,7.015,z,14.24,.22,.21)
        for i in range(17):
            x = i*.81-6.48
            if side%2 or abs(x-2.78)>.96:
                bolt(x,7.125,8.63)

def slope(level,x,w):
    base,z,reach,steps = (5,10,1.9,4) if level==1 else (3.5,24,1.42,3)
    for k in range(steps):
        depth = reach*(1-(k+.5)/steps)
        key = f'buttress{level}_{sides[side]}_{"L" if x<0 else "R"}_{k}'
        if not lod:
            colliders[key] = side,(x,base+depth/2,z+(k+.5)*6/steps,w,depth,6/steps)
    def panel(u,t,offset=0):
        return (x+u*w,base+reach*(1-t)+offset,z+6*t)
    for s in signs:
        pts = [panel(s*.5,0),panel(s*.5,1),(x+s*w/2,base,z)]
        face(C,*(pts if s>0 else pts[::-1]))
    n = (5,2,1)[lod]
    for i in range(n):
        a,b = i/n,(i+1)/n
        face(M,panel(-.5,a),panel(-.5,b),panel(.5,b),panel(.5,a),tint=.69+.16*(i%2))
        if lod < 2:
            face(S,panel(-.5,a,.01),panel(-.5,a+.014,.01),
                 panel(.5,a+.014,.01),panel(.5,a,.01))
    if lod<2:
        for s in signs:
            rod(M,panel(s*.406,.015),panel(s*.406,.985),.1,4)
        box(M,x,base+reach-.14,z+.25,w,.32,.5)
        box(R,x,base+.04,z+5.9,w,.35,.39)

def pour():
    x = 2.78
    # Continuous sheet, with a rolled lip and raised channel walls.
    path = [(5.15,23.38),(5.15,10.33),(5.33,10.15),
            (6.95,10.15),(7.10,10.10),(7.15,9.95),(7.15,0)]
    for (a,h),(b,k) in zip(path,path[1:]):
        face(G,(x-.75,b,k),(x-.75,a,h),(x+.75,a,h),(x+.75,b,k))
    for s in signs:
        u = x+s*.84
        box(R,u,5.13,16.75,.17,.35,13.5)
        box(M,u,6.06,10.16,.17,2.27,.32)
        box(R,u,7.12,5,.17,.36,10)
        if not lod:
            for i in range(6):
                bolt(u,7.3,.7+i*1.66)
    box(S,x,5.16,23.45,2,.45,.44)

def tower():
    # One corner per rotation. The adjacent facade supplies its second slit.
    key = ('xp_zp','xp_zn','xn_zn','xn_zp')[side]
    box(S,5.5,5.5,21.5,2.68,2.68,23)
    if not lod:
        colliders['tower_'+key] = side,(5.5,5.5,16,3,3,34)
    box(M,5.5,5.5,33.3,3.8,3.8,1,col='cap_'+key)
    for s in signs:
        x = s*5.5
        truss(x,6.86,10,2.69,15.5,5)
        box(M,x,6.88,29.14,2.91,.27,7.28,.69)
        plate(S,x,7.025,28.3,1.02,3.88)
        plate(G,x,7.04,28.3,.5,3)
        if lod==2:
            continue
        for k in signs:
            box(M,x+k*1.29,7.05,29.14,.29,.26,7.28)
            box(R,x+k*.39,7.08,28.3,.14,.21,3.51)
        for z in (10.35,25.5,31.97):
            box(M,x,7.01,z,3.12,.46,.42)
            for k in range(5):
                bolt(x-1.2+k*.6,7.24,z)
        if not lod:
            for i in range(5):
                box(M,x,7.08,30.5+.24*i,1.88,.19,.108)
    if lod<2:
        box(R,5.5,5.5,32.59,3.42,3.42,.36)
        for i in signs:
            for j in signs:
                box(M,5.5+i*1.31,5.5+j*1.31,21.3,.26,.26,22.6)
        # Inner tower faces above the keep's shoulders.
        for i in range(2):
            for j in range(4):
                z = 24.26+2.08*j
                for s in signs:
                    def inner(x,h):
                        return (x,4.12,h) if i else (4.12,x,h)
                    rod(M,inner(5.5-s*1.29,z),inner(5.5+s*1.29,z+2.08),.105,4)
        if not lod:
            for j in range(7):
                bolt(4.05+j*.48,7.4,33.28)
                rod(R,(7.39,4.05+j*.48,33.28),(7.47,4.05+j*.48,33.28),.081,6)

def bridge():
    # The catwalk is tucked against tier 1, within the 600 mm trim allowance.
    box(M,0,5.2,21.44,8.21,.78,.32)
    if lod==2:
        return
    box(S,0,5.52,21.36,8.1,.14,.16)
    for z in (22.02,22.51):
        box(R,0,5.54,z,8.14,.076,.079)
    for i in range(-4,5):
        box(M,i,5.54,22.03,.075,.08,1)
        if not lod:
            rod(M,(i,5,20.77),(i,5.48,21.34),.103,4)

def body():
    box(C,0,0,4.5,12.4,12.4,11)
    if not lod:
        colliders['tier0'] = side,(0,0,4.5,14,14,11)
    for i,(r,a,b) in enumerate([(5,10,24),(3.5,24,46),(2.25,46,64),(1,64,80)],1):
        if not lod:
            colliders[f'tier{i}'] = side,(0,0,(a+b)/2,r*2,r*2,b-a)
        e = r-.19
        box(S if i>=3 else C,0,0,(a+b)/2,2*e,2*e,b-a)
        box(M,0,0,b-.56,2*r+.25,2*r+.25,1.12,.8)
        box(T,0,0,b-.59,2*r+.3,2*r+.3,.3)
        if lod<2:
            box(R,0,0,b-1.22,2*r+.12,2*r+.12,.22)
    box(M,0,0,80.8,2.2,2.2,2.2,col='beacon')
    box(S,0,0,81.94,2.44,2.44,.25)
    # A red-tinted lens with a hot filament. No eighth material or light.
    red = (1,.006,.004)
    rod(H,(0,0,82),(0,0,83.44),.74,12,red)
    rod(G,(0,0,82.58),(0,0,82.81),.757,12)
    rod(M,(0,0,83.43),(0,0,83.64),.79,12)

def facade():
    furnace()
    tower()
    if side%2==0:
        pour()
    bridge()
    truss(0,4.94,10,1.56,11.18,5)
    truss(0,2.13,46,2.03,16.74,6)
    truss(0,.85,64,1.69,14.73,7)
    for s in signs:
        slope(1,s*1.42,1.04)
        slope(2,s*2.23,1.49)
        for r,a,b in [(3.5,24,44.86),(2.25,46,62.84)]:
            box(M,s*(r-.14),r-.14,(a+b)/2,.44,.44,b-a)
        if lod==2:
            box(R,s*2.23,3.53,37.19,.64,.67,14.94)
            continue
        if s<0 or side%2:
            box(M,s*2.85,4.91,15.59,1.59,.23,11.18,.71)
            for i in range(4):
                plate(S,s*2.85,5.035,11.5+2.62*i,1.61,.084)
        box(M,s*1.44,4.93,18.65,1.04,.26,5.24)
        # Split risers above the batter, flanged at each plate course.
        x = s*2.23
        rod(R,(x,3.53,29.75),(x,3.53,44.68),.366,8 if not lod else 6)
        for i in range(4):
            z = 30.32+4.54*i
            box(M,x,3.47,z,1.34,.51,.49)
            if not lod:
                rod(M,(x,3.53,z-.14),(x,3.53,z+.14),.438)
        box(M,s*1.28,3.41,34.41,.29,.38,20.81)
        box(M,s*1.54,2.12,54.45,.65,.37,16.9,.8)
        if not lod:
            rod(R,(s*1.57,2.34,47),(s*1.57,2.34,62.8),.141)
            for z in (48,52,56,60):
                box(M,s*1.57,2.35,z,.55,.42,.23)

    rod(M,(.93,.93,81.87),(.93,.93,84.14),.056,6 if not lod else 4)
    plate(S,0,3.36,34.44,2.28,20.88)
    for z in (25,34.48,44):
        box(M,0,3.46,z,2.64,.36,.48)
    if lod<2:
        for z in (25.64,35.12):
            for i in range(12 if not lod else 6):
                box(M,0,3.47,z+i*(.69 if not lod else 1.38),2.21,.36,.26,.57)
        for z in (46.41,54.6,62.46,64.32,71.4,78.6,81.15):
            r = 2.25 if z<64 else 1
            box(M,0,r+.18,z,2*r+.5,.21,.31)

for lod,limit in enumerate((40000,14000,4000)):
    side = 0
    body()
    for side in range(4):
        facade()
    finish(f'Forge_LOD{lod}',limit)

for key,(side,args) in colliders.items():
    box(0,*args)
    finish('Forge_COL_'+key)

out = Path.cwd() / 'forge.glb'
opts = dict(filepath=str(out),export_format='GLB',export_yup=True,
            export_apply=True,export_animations=False,export_cameras=False,
            export_lights=False,export_materials='EXPORT',export_texcoords=True)
if 'export_vertex_color' in bpy.ops.export_scene.gltf.get_rna_type().properties:
    opts['export_vertex_color'] = 'ACTIVE'
else:
    opts['export_colors'] = True
assert 'FINISHED' in bpy.ops.export_scene.gltf(**opts)
print(out)
for name,n in counts.items():
    print(name,n,'triangles')
print('Bounds (Blender XYZ, m):',[(round(min(v),3),round(max(v),3)) for v in zip(*bounds)])
