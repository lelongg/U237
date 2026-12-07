import math

import numpy as np

JOINTS = {
    "shoulder": (0.42, 0.30, 1.62),
    "elbow": (0.66, 0.30, 1.00),
    "wrist": (0.64, 0.62, 0.20),
    "hip": (0.22, -0.46, 1.04),
    "knee": (0.36, -0.06, 0.64),
    "ankle": (0.32, -0.50, 0.20),
    "heel": (0.32, -0.40, 0.06),
}
BOUNDS = ((-1.0, 1.0), (-0.95, 1.30), (-0.06, 2.0))
HEAD_ORIGIN = np.array((0.0, 0.70, 1.55))
HEAD_FWD = np.array((0.0, 0.93, -0.36))
HEAD_FWD = HEAD_FWD / np.linalg.norm(HEAD_FWD)
HEAD_UP = np.cross(np.array((1.0, 0.0, 0.0)), HEAD_FWD)
JAW_OPEN = math.radians(40)


def v(*a):
    return np.array(a, dtype=np.float64)


def mirror(p, side):
    return v(p[0] * side, p[1], p[2])


HS = 1.3


def head(x, a, b):
    return HEAD_ORIGIN + HS * (x * v(1, 0, 0) + a * HEAD_FWD + b * HEAD_UP)


def hr(*r):
    return tuple(HS * x for x in r)


def jaw(x, a, b):
    hinge_a, hinge_b = 0.05, -0.045
    da, db = a - hinge_a, b - hinge_b
    c, s = math.cos(-JAW_OPEN), math.sin(-JAW_OPEN)
    return head(x, hinge_a + da * c - db * s, hinge_b + da * s + db * c)


def frame(axis, hint=(0.0, 0.0, 1.0)):
    z = np.asarray(axis, dtype=np.float64)
    z = z / np.linalg.norm(z)
    h = np.asarray(hint, dtype=np.float64)
    if abs(np.dot(h, z)) > 0.95:
        h = v(1, 0, 0) if abs(z[0]) < 0.9 else v(0, 1, 0)
    x = np.cross(h, z)
    x /= np.linalg.norm(x)
    y = np.cross(z, x)
    return np.stack([x, y, z])


def basis(fwd, up=(0.0, 0.0, 1.0)):
    f = np.asarray(fwd, dtype=np.float64)
    f = f / np.linalg.norm(f)
    lat = np.cross(f, np.asarray(up, dtype=np.float64))
    lat /= np.linalg.norm(lat)
    return np.stack([lat, f, np.cross(lat, f)])


class Ellipsoid:
    def __init__(self, center, radii, axes=None):
        self.c = np.asarray(center, dtype=np.float64)
        self.r = np.asarray(radii, dtype=np.float64)
        self.m = np.eye(3) if axes is None else np.asarray(axes)
        ext = np.abs(self.m.T) @ self.r
        self.lo, self.hi = self.c - ext, self.c + ext

    def __call__(self, p):
        q = (p - self.c) @ self.m.T
        k0 = np.linalg.norm(q / self.r, axis=-1)
        k1 = np.linalg.norm(q / (self.r * self.r), axis=-1)
        return k0 * (k0 - 1.0) / np.maximum(k1, 1e-9)


class Cone:
    def __init__(self, a, b, r0, r1):
        self.a, self.b = np.asarray(a, dtype=np.float64), np.asarray(b, dtype=np.float64)
        self.r0, self.r1 = r0, r1
        r = max(r0, r1)
        self.lo = np.minimum(self.a, self.b) - r
        self.hi = np.maximum(self.a, self.b) + r

    def __call__(self, p):
        ba = self.b - self.a
        l2 = ba @ ba
        rr = self.r0 - self.r1
        a2 = l2 - rr * rr
        il2 = 1.0 / l2
        pa = p - self.a
        y = pa @ ba
        z = y - l2
        xv = pa * l2 - y[..., None] * ba
        x2 = np.einsum("...i,...i->...", xv, xv)
        y2 = y * y * l2
        z2 = z * z * l2
        k = np.sign(rr) * rr * rr * x2
        out = (np.sqrt(x2 * a2 * il2) + y * rr) * il2 - self.r0
        c1 = np.sign(z) * a2 * z2 > k
        out = np.where(c1, np.sqrt(x2 + z2) * il2 - self.r1, out)
        c2 = np.sign(y) * a2 * y2 < k
        out = np.where(c2 & ~c1, np.sqrt(x2 + y2) * il2 - self.r0, out)
        return out


def belly(p0, p1, r, flat=1.0, hint=(0.0, 0.0, 1.0), grow=1.0):
    p0, p1 = np.asarray(p0, dtype=np.float64), np.asarray(p1, dtype=np.float64)
    axis = p1 - p0
    half = np.linalg.norm(axis) / 2 * grow
    m = frame(axis, hint)
    return Ellipsoid((p0 + p1) / 2, (r, r * flat, half), m)


class Sculpt:
    def __init__(self, voxel):
        self.voxel = voxel
        self.axes = [np.arange(lo, hi + voxel, voxel) for lo, hi in BOUNDS]
        self.shape = tuple(len(a) for a in self.axes)
        self.d = np.full(self.shape, 1.0, dtype=np.float32)
        self.ops = []

    def add(self, prim, k=0.03, op="union", tag=None):
        self.ops.append((prim, k, op, tag))

    def _slices(self, lo, hi, pad):
        sl = []
        for i, a in enumerate(self.axes):
            i0 = int(np.searchsorted(a, lo[i] - pad))
            i1 = int(np.searchsorted(a, hi[i] + pad))
            sl.append(slice(max(0, i0), min(len(a), i1)))
        return tuple(sl)

    def evaluate(self):
        for prim, k, op, _ in self.ops:
            pad = k + 2 * self.voxel
            sl = self._slices(prim.lo, prim.hi, pad)
            if any(s.stop <= s.start for s in sl):
                continue
            gx, gy, gz = np.meshgrid(self.axes[0][sl[0]], self.axes[1][sl[1]], self.axes[2][sl[2]], indexing="ij")
            p = np.stack([gx, gy, gz], axis=-1)
            b = prim(p).astype(np.float32)
            a = self.d[sl]
            if op == "union":
                if k <= 0:
                    self.d[sl] = np.minimum(a, b)
                else:
                    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
                    self.d[sl] = b + (a - b) * h - k * h * (1.0 - h)
            else:
                h = np.clip(0.5 - 0.5 * (b + a) / k, 0.0, 1.0)
                self.d[sl] = a + (-b - a) * h + k * h * (1.0 - h)
        return self.d

    def mesh(self):
        from skimage import measure

        verts, faces, _, _ = measure.marching_cubes(self.d, 0.0, spacing=(self.voxel,) * 3, allow_degenerate=False)
        verts += np.array([a[0] for a in self.axes])
        return verts, faces


def torso(s):
    s.add(Ellipsoid((0, 0.05, 1.50), (0.30, 0.36, 0.30), basis((0, 1, -0.35), (0, 0.35, 1))), 0.06)
    s.add(Ellipsoid((0, 0.20, 1.72), (0.34, 0.26, 0.17), basis((0, 1, 0.3), (0, -0.3, 1))), 0.07)
    s.add(Ellipsoid((0, -0.24, 1.30), (0.20, 0.25, 0.19), basis((0, 1, -0.6), (0, 0.6, 1))), 0.07)
    s.add(Ellipsoid((0, -0.42, 1.13), (0.17, 0.17, 0.19), basis((0, 1, 0.4), (0, -0.4, 1))), 0.05)
    s.add(Ellipsoid((0, -0.10, 1.32), (0.16, 0.18, 0.12)), 0.06)
    for i in range(16):
        t = i / 15
        y = 0.30 - 0.82 * t
        z = 1.80 - 0.12 * t - 0.42 * t * t + 0.06 * math.sin(t * math.pi)
        r = 0.022 + 0.012 * math.sin(t * math.pi)
        s.add(Ellipsoid((0, y, z - 0.005), (r * 0.8, r * 1.3, r)), 0.03)
    for side in (-1, 1):
        sh = mirror(JOINTS["shoulder"], side)
        s.add(belly(mirror((0.06, 0.32, 1.84), side), sh + v(0, -0.02, 0.10), 0.10, 0.7, (0, 0, 1)), 0.06)
        s.add(belly(mirror((0.06, -0.04, 1.78), side), mirror((0.28, 0.18, 1.76), side), 0.08, 0.5, (0, 0, 1)), 0.09)
        s.add(belly(mirror((0.12, 0.10, 1.70), side), mirror((0.26, -0.18, 1.72), side), 0.11, 0.45, (side * 0.4, 0, 1)), 0.04)
        s.add(belly(mirror((0.05, 0.34, 1.40), side), sh + v(-side * 0.06, 0.04, -0.12), 0.11, 0.55, (side, 0.6, -0.3)), 0.05)
        s.add(belly(sh + v(-side * 0.05, -0.08, -0.08), mirror((0.14, -0.30, 1.30), side), 0.10, 0.5, (side, 0, 0.2)), 0.06)
        for i in range(6):
            a0 = 0.15 + i * 0.075
            ry = 0.30 - i * 0.07
            pts = []
            for j in range(7):
                u = j / 6
                ang = math.radians(-20 + 110 * u)
                x = side * (0.22 + 0.08 * math.cos(ang) - 0.02 * i)
                z = 1.50 - 0.22 * math.sin(ang) * (1 - i * 0.06) + a0 * 0.1
                y = ry - 0.05 * u
                pts.append(v(x, y, z))
            for p0, p1 in zip(pts, pts[1:]):
                s.add(Cone(p0 * v(0.97, 1, 1), p1 * v(0.97, 1, 1), 0.014, 0.014), 0.025)
        s.add(Ellipsoid(mirror((0.16, -0.36, 1.26), side), (0.06, 0.09, 0.05), basis((side * 0.3, 1, 0.5))), 0.04)
        s.add(Ellipsoid(mirror((0.08, -0.58, 1.10), side), (0.075, 0.06, 0.10), basis((0, 1, 0.2))), 0.07)
        s.add(belly(mirror((0.10, -0.08, 1.28), side), mirror((0.06, 0.18, 1.32), side), 0.07, 0.5, (side, 0, -1)), 0.05)


def neck(s):
    s.add(Cone((0, 0.28, 1.74), (0, 0.62, 1.58), 0.15, 0.10), 0.07)
    for side in (-1, 1):
        s.add(Cone(mirror((0.08, 0.66, 1.52), side), mirror((0.06, 0.32, 1.52), side), 0.03, 0.04), 0.04)
        s.add(Cone(mirror((0.05, 0.62, 1.66), side), mirror((0.18, 0.28, 1.80), side), 0.05, 0.08), 0.05)


def skull(s):
    hb = basis(HEAD_FWD, HEAD_UP)
    jb = basis(jaw(0, 1, 0) - jaw(0, 0, 0), jaw(0, 0, 1) - jaw(0, 0, 0))
    s.add(Ellipsoid(head(0, 0.0, 0.05), hr(0.12, 0.13, 0.105), hb), 0.05)
    s.add(Ellipsoid(head(0, -0.08, 0.0), hr(0.10, 0.10, 0.10), hb), 0.06)
    s.add(Cone(head(-0.075, 0.115, 0.07), head(0.075, 0.115, 0.07), HS * 0.028, HS * 0.028), 0.035)
    s.add(Ellipsoid(head(0, 0.06, 0.115), hr(0.05, 0.07, 0.025), hb), 0.04)
    s.add(Ellipsoid(head(0, 0.165, -0.005), hr(0.07, 0.09, 0.055), hb), 0.04)
    s.add(Ellipsoid(head(0, 0.165, 0.045), hr(0.035, 0.07, 0.025), hb), 0.03)
    s.add(Ellipsoid(head(0, 0.235, 0.012), hr(0.036, 0.028, 0.03), hb), 0.025)
    for side in (-1, 1):
        s.add(Ellipsoid(head(side * 0.098, 0.085, -0.005), hr(0.04, 0.07, 0.032), hb), 0.03)
        s.add(Ellipsoid(head(side * 0.052, 0.175, -0.045), hr(0.026, 0.055, 0.026), hb), 0.03)
        s.add(Ellipsoid(head(side * 0.11, 0.0, -0.04), hr(0.04, 0.06, 0.07), hb), 0.04)
        ear = basis(head(side * 0.30, -0.25, 0.12) - head(side * 0.10, -0.02, 0.08), HEAD_UP)
        s.add(Ellipsoid(head(side * 0.15, -0.06, 0.10), hr(0.045, 0.08, 0.012), ear), 0.02)
    s.add(Ellipsoid(jaw(0, 0.11, -0.065), hr(0.072, 0.105, 0.03), jb), 0.035)
    s.add(Ellipsoid(jaw(0, 0.18, -0.062), hr(0.04, 0.028, 0.024), jb), 0.03)
    for side in (-1, 1):
        s.add(Cone(head(side * 0.095, 0.02, -0.04), jaw(side * 0.07, 0.11, -0.06), HS * 0.04, HS * 0.028), 0.03)
        s.add(Ellipsoid(jaw(side * 0.06, 0.05, -0.07), hr(0.03, 0.07, 0.03), jb), 0.03)


def skull_cuts(s):
    hb = basis(HEAD_FWD, HEAD_UP)
    upper = head(0, 0.15, -0.065)
    lower = jaw(0, 0.14, -0.035)
    mouth = 0.5 * (upper + lower)
    s.add(Ellipsoid(mouth, hr(0.058, 0.13, 0.045), basis(HEAD_FWD + 0.4 * (lower - upper), HEAD_UP)), 0.02, "sub", "mouth")
    s.add(Ellipsoid(head(0, 0.25, -0.07) * 0.5 + jaw(0, 0.24, -0.04) * 0.5, hr(0.045, 0.07, 0.07)), 0.02, "sub")
    for side in (-1, 1):
        s.add(Ellipsoid(head(side * 0.062, 0.135, 0.035), hr(0.033, 0.03, 0.026), hb), 0.012, "sub")
        s.add(Ellipsoid(head(side * 0.016, 0.258, 0.01), hr(0.009, 0.018, 0.007), hb), 0.006, "sub")


def arm(s, side):
    j = {k: mirror(p, side) for k, p in JOINTS.items()}
    sh, el, wr = j["shoulder"], j["elbow"], j["wrist"]
    s.add(Ellipsoid(sh + v(side * 0.02, 0.0, 0.03), (0.15, 0.17, 0.14)), 0.06)
    s.add(belly(sh + v(0, 0.08, 0.0), sh + (el - sh) * 0.45 + v(0, 0.07, 0), 0.13, 0.8, (0, 1, 0)), 0.04)
    s.add(Cone(sh, el, 0.145, 0.10), 0.05)
    s.add(belly(sh + (el - sh) * 0.2 + v(0, 0.08, 0), el + v(0, 0.05, 0.06), 0.105, 0.9, (0, 1, 0)), 0.03)
    s.add(belly(sh + (el - sh) * 0.15 + v(0, -0.07, 0), el + v(0, -0.06, 0.08), 0.11, 0.9, (0, 1, 0)), 0.03)
    s.add(Ellipsoid(el + v(0, -0.05, -0.01), (0.05, 0.05, 0.05)), 0.03)
    s.add(Cone(el, wr, 0.10, 0.06), 0.04)
    s.add(belly(el + v(side * 0.03, 0.05, 0.02), el + (wr - el) * 0.55 + v(side * 0.02, 0.02, 0), 0.09, 0.8, (side, 0, 0)), 0.03)
    s.add(belly(el + v(-side * 0.03, 0.0, -0.02), el + (wr - el) * 0.6 + v(-side * 0.01, -0.01, 0), 0.08, 0.8, (side, 0, 0)), 0.03)
    for dx in (-0.018, 0.018):
        s.add(Cone(el + (wr - el) * 0.55 + v(dx, 0.035, 0), wr + v(dx, 0.04, 0.02), 0.011, 0.009), 0.012)
    s.add(Ellipsoid(wr + v(0, 0.0, 0.0), (0.06, 0.05, 0.05)), 0.03)
    palm = wr + v(0, 0.09, -0.07)
    s.add(Cone(wr, palm, 0.055, 0.06), 0.03)
    s.add(Ellipsoid(palm, (0.075, 0.09, 0.04), basis((0, 1, -0.6), (0, 0.6, 1))), 0.035)
    for i, dx in enumerate((-0.06, -0.02, 0.02, 0.06)):
        base = palm + v(side * dx, 0.07, -0.03)
        length = (0.11, 0.13, 0.13, 0.11)[i]
        k1 = base + v(side * dx * 0.6, length * 0.55, -0.06)
        k2 = k1 + v(side * dx * 0.4, length * 0.75, -0.015)
        k3 = k2 + v(side * dx * 0.2, length * 0.45, -0.02)
        s.add(Cone(base, k1, 0.027, 0.023), 0.02)
        s.add(Ellipsoid(k1, (0.028, 0.027, 0.025)), 0.012)
        s.add(Cone(k1, k2, 0.023, 0.019), 0.015)
        s.add(Ellipsoid(k2, (0.023, 0.022, 0.021)), 0.01)
        s.add(Cone(k2, k3, 0.019, 0.014), 0.012)
        s.tips.append((k2, k3, "hand"))
    th0 = palm + v(-side * 0.07, -0.02, -0.0)
    th1 = th0 + v(-side * 0.05, 0.08, -0.05)
    th2 = th1 + v(-side * 0.01, 0.07, -0.02)
    s.add(Cone(th0, th1, 0.022, 0.019), 0.02)
    s.add(Cone(th1, th2, 0.019, 0.014), 0.012)
    s.tips.append((th1, th2, "thumb"))


def leg(s, side):
    j = {k: mirror(p, side) for k, p in JOINTS.items()}
    hip, kn, an, he = j["hip"], j["knee"], j["ankle"], j["heel"]
    s.add(Cone(hip + v(-side * 0.04, 0.02, 0.02), kn, 0.12, 0.105), 0.08)
    s.add(belly(hip + v(-side * 0.02, -0.12, 0.08), hip + v(side * 0.05, 0.02, -0.16), 0.11, 0.8, (side, 0, 0)), 0.06)
    s.add(belly(hip + v(side * 0.02, 0.10, 0.0), kn + v(0, 0.02, 0.04), 0.11, 0.85, (0, 1, 0)), 0.04)
    s.add(belly(hip + v(-side * 0.02, -0.06, -0.04), kn + v(0, -0.07, 0.02), 0.10, 0.85, (0, 1, 0)), 0.04)
    s.add(belly(hip + v(side * 0.08, 0.0, -0.02), kn + v(side * 0.05, -0.01, 0.03), 0.06, 0.6, (side, 0, 0)), 0.03)
    s.add(Ellipsoid(kn + v(0, 0.06, 0.0), (0.045, 0.04, 0.05)), 0.025)
    s.add(Cone(kn, an, 0.085, 0.05), 0.04)
    s.add(belly(kn + v(0, -0.05, -0.02), kn + (an - kn) * 0.6 + v(0, -0.03, 0), 0.085, 0.85, (side, 0, 0)), 0.035)
    s.add(Cone(kn + (an - kn) * 0.55 + v(0, -0.025, 0), an + v(0, -0.02, 0.0), 0.022, 0.018), 0.02)
    s.add(Ellipsoid(an, (0.045, 0.05, 0.045)), 0.025)
    s.add(Cone(an, he, 0.045, 0.045), 0.03)
    sole = he + v(0, 0.10, -0.01)
    s.add(Ellipsoid(sole, (0.06, 0.11, 0.04), basis((0, 1, -0.2))), 0.03)
    for dx in (-0.045, -0.015, 0.015, 0.045):
        base = sole + v(side * dx, 0.08, 0.0)
        k1 = base + v(side * dx * 0.5, 0.07, -0.015)
        k2 = k1 + v(side * dx * 0.3, 0.06, -0.012)
        s.add(Cone(base, k1, 0.02, 0.017), 0.015)
        s.add(Ellipsoid(k1, (0.018, 0.018, 0.017)), 0.01)
        s.add(Cone(k1, k2, 0.017, 0.012), 0.01)
        s.tips.append((k1, k2, "foot"))


def build(voxel=0.006):
    s = Sculpt(voxel)
    s.tips = []
    torso(s)
    neck(s)
    skull(s)
    for side in (-1, 1):
        arm(s, side)
        leg(s, side)
    skull_cuts(s)
    s.evaluate()
    return s
