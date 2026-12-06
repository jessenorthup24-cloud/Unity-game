import sys, struct, numpy as np, trimesh, fast_simplification
src, out, target = sys.argv[1], sys.argv[2], int(sys.argv[3])
m = trimesh.load(src, force='mesh', process=False)
print('in', len(m.vertices), len(m.faces))
# base colour per original vertex from the texture
cols = m.visual.to_color().vertex_colors[:, :3].astype(np.float32) / 255.0
w = trimesh.Trimesh(m.vertices, m.faces, process=True)
w.merge_vertices(digits_vertex=4)
print('welded', len(w.vertices), len(w.faces))
v, f = fast_simplification.simplify(w.vertices.astype(np.float32), w.faces.astype(np.int32), target_count=target, agg=7)
print('out', len(v), len(f))
# colour each kept vertex from the nearest originals (average of the closest few)
orig = m.vertices.astype(np.float32)
vc = np.zeros((len(v), 3), np.float32)
for i in range(0, len(v), 256):
    chunk = v[i:i+256]
    d = ((chunk[:, None, :] - orig[None, ::7, :]) ** 2).sum(-1)
    idx = np.argsort(d, axis=1)[:, :6] * 7
    vc[i:i+256] = cols[idx].mean(1)
# flat shaded: unshare vertices, one colour per face (low-poly look, like the rest of the island)
tri = v[f]
fc = vc[f].mean(1)
n = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
# radius to 0.62 m (the disc lies in x-y, face along z)
s = 0.62 / np.abs(v[:, :2]).max()
P = (tri * s).reshape(-1, 3)
N = np.repeat(n, 3, axis=0)
C = np.repeat(fc, 3, axis=0)
with open(out, 'wb') as fh:
    fh.write(struct.pack('<I', len(P)))
    fh.write(P.astype('<f4').tobytes()); fh.write(N.astype('<f4').tobytes()); fh.write(C.astype('<f4').tobytes())
print('wrote', out, len(P) // 3, 'triangles; colour range', C.min(0), C.max(0))
