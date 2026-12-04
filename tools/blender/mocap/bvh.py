import numpy as np, math, re

def _rot(axis, deg):
    a = math.radians(deg); c, s = math.cos(a), math.sin(a)
    if axis == 'X': return np.array([[1,0,0],[0,c,-s],[0,s,c]])
    if axis == 'Y': return np.array([[c,0,s],[0,1,0],[-s,0,c]])
    return np.array([[c,-s,0],[s,c,0],[0,0,1]])

def load(path):
    lines = open(path).read().split('\n')
    joints = []  # name, parent, offset, channels
    stack = []; i = 0
    while not lines[i].strip().startswith('MOTION'):
        t = lines[i].split()
        if t and t[0] in ('ROOT', 'JOINT'):
            joints.append([t[1], stack[-1] if stack else -1, None, []]); cur = len(joints) - 1
        elif t and t[0] == 'End':
            joints.append([joints[stack[-1]][0] + '_end', stack[-1], None, []]); cur = len(joints) - 1
        elif t and t[0] == '{':
            stack.append(cur)
        elif t and t[0] == '}':
            stack.pop()
        elif t and t[0] == 'OFFSET':
            joints[cur][2] = np.array([float(x) for x in t[1:4]])
        elif t and t[0] == 'CHANNELS':
            joints[cur][3] = t[2:]
        i += 1
    n = int(lines[i + 1].split()[1]); dt = float(lines[i + 2].split()[2])
    data = np.array([[float(x) for x in l.split()] for l in lines[i + 3:i + 3 + n] if l.strip()])
    return joints, data, dt

def fk(joints, data):
    """World positions [frame, joint, 3] and rotations [frame, joint, 3, 3]."""
    F = data.shape[0]; J = len(joints)
    pos = np.zeros((F, J, 3)); rot = np.zeros((F, J, 3, 3))
    for f in range(F):
        c = 0
        for j, (name, parent, off, ch) in enumerate(joints):
            R = np.eye(3); p = off.copy()
            for k in ch:
                v = data[f, c]; c += 1
                if k.endswith('position'):
                    p['XYZ'.index(k[0])] = v if parent < 0 else p['XYZ'.index(k[0])]
                else:
                    R = R @ _rot(k[0], v)
            if parent < 0:
                pos[f, j] = p; rot[f, j] = R
            else:
                rot[f, j] = rot[f, parent] @ R
                pos[f, j] = pos[f, parent] + rot[f, parent] @ off
    return pos, rot

def index(joints):
    return {j[0]: i for i, j in enumerate(joints)}
