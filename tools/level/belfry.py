import math

SIZE = 5.0
WALL = 0.5
DOOR = (1.3, 2.5)
DOOR_FRAME = 4.2
SHAFT_TOP = 10.4
STAGE_TOP = 13.6
ROOF = 0.4
FLIGHT_WIDTH = 1.0
FLIGHTS = 7
SLAB = 0.3
RAMP = 0.3
RAIL_HEIGHT = 1.0
RAIL = 0.08
PIER = 0.7
PARAPET = 0.2
BELL = (0.0, 11.55, 0.0, 1.3, 1.15)
HOLE_EAST = 0.4
CORNERS = [(1, -1), (1, 1), (-1, 1), (-1, -1)]


def _box(x0, y0, z0, x1, y1, z1):
    return [round((x0 + x1) / 2, 3), round((y0 + y1) / 2, 3), round((z0 + z1) / 2, 3), round(x1 - x0, 3), round(y1 - y0, 3), round(z1 - z0, 3), 0.0, 0.0]


def _sloped(bottom, top, width, thickness, lift=0.0, side=0.0):
    dx, dz = bottom[0] - top[0], bottom[2] - top[2]
    run = math.hypot(dx, dz)
    dx, dz = dx / run, dz / run
    drop = top[1] - bottom[1]
    pitch = math.atan2(drop, run)
    nx, ny = math.sin(pitch), math.cos(pitch)
    off = lift - thickness / 2
    px, pz = -dz * side, dx * side
    cx = (top[0] + bottom[0]) / 2 + dx * nx * off + px
    cz = (top[2] + bottom[2]) / 2 + dz * nx * off + pz
    cy = (top[1] + bottom[1]) / 2 + ny * off
    yaw = math.atan2(-dx, -dz)
    return [round(cx, 3), round(cy, 3), round(cz, 3), width, thickness, round(math.hypot(run, drop) + 0.2, 3), round(yaw, 4), round(-pitch, 4)]


def _upright(bottom, top, width, height, rise_off, side):
    dx, dz = bottom[0] - top[0], bottom[2] - top[2]
    run = math.hypot(dx, dz)
    dx, dz = dx / run, dz / run
    drop = top[1] - bottom[1]
    pitch = math.atan2(drop, run)
    cx = (top[0] + bottom[0]) / 2 - dz * side
    cz = (top[2] + bottom[2]) / 2 + dx * side
    cy = (top[1] + bottom[1]) / 2 + rise_off
    return [round(cx, 3), round(cy, 3), round(cz, 3), width, round(height * math.cos(pitch), 3), round(math.hypot(run, drop) - 2 * math.sin(pitch) * RAIL_HEIGHT * 0.6, 3), round(math.atan2(-dx, -dz), 4), round(-pitch, 4)]


def belfry():
    half = SIZE / 2
    inner = half - WALL
    rise = SHAFT_TOP / FLIGHTS
    edge = inner - FLIGHT_WIDTH
    mid = inner - FLIGHT_WIDTH / 2
    jamb = (SIZE - DOOR[0]) / 2
    walls = [
        _box(-half, 0, inner, half, SHAFT_TOP, half),
        _box(inner, 0, -inner, half, SHAFT_TOP, inner),
        _box(-half, 0, -inner, -inner, SHAFT_TOP, inner),
        _box(-half, 0, -half, -half + jamb, SHAFT_TOP, -inner),
        _box(half - jamb, 0, -half, half, SHAFT_TOP, -inner),
        _box(-DOOR[0] / 2, DOOR[1], -half, DOOR[0] / 2, SHAFT_TOP, -inner),
    ]
    leaf = _box(-inner + 0.05, 0, -inner, -DOOR[0] / 2, DOOR[1], -inner + 0.1)
    ramps, landings, rails, steps, caps, posts = [], [], [], [], [], []
    for k in range(FLIGHTS):
        (ax, az), (bx, bz) = CORNERS[k % 4], CORNERS[(k + 1) % 4]
        y0, y1 = k * rise, (k + 1) * rise
        if ax == bx:
            a = (ax * mid, y0, az * edge)
            b = (bx * mid, y1, bz * edge)
        else:
            a = (ax * edge, y0, az * mid)
            b = (bx * edge, y1, bz * mid)
        ramps.append(_sloped(a, b, FLIGHT_WIDTH, RAMP))
        dx, dz = b[0] - a[0], b[2] - a[2]
        length = math.hypot(dx, dz)
        side = 1.0 if (-dz * -a[0] + dx * -a[2]) > 0 else -1.0
        rails.append(_upright(a, b, RAIL, RAIL_HEIGHT, RAIL_HEIGHT / 2, -side * (FLIGHT_WIDTH / 2 - RAIL / 2)))
        caps.append(_upright(a, b, RAIL + 0.02, 0.08, RAIL_HEIGHT - 0.04, -side * (FLIGHT_WIDTH / 2 - RAIL / 2)))
        px, pz = -dz / length * -side * (FLIGHT_WIDTH / 2 - RAIL / 2), dx / length * -side * (FLIGHT_WIDTH / 2 - RAIL / 2)
        for i in range(5):
            t = i / 4
            px0, pz0 = a[0] + dx * t - px, a[2] + dz * t - pz
            y = y0 + (y1 - y0) * t
            posts.append(_box(px0 - 0.03, y, pz0 - 0.03, px0 + 0.03, y + RAIL_HEIGHT, pz0 + 0.03))
        count = 8
        for i in range(count):
            t = (i + 0.5) / count
            top = y0 + (y1 - y0) * (i + 1) / count
            cx, cz = a[0] + dx * t, a[2] + dz * t
            depth = length / count
            yaw = math.atan2(-dx / length, -dz / length)
            steps.append([round(cx, 3), round(top - 0.2, 3), round(cz, 3), FLIGHT_WIDTH, 0.4, round(depth + 0.02, 3), round(yaw, 4), 0.0])
        cx, cz = CORNERS[(k + 1) % 4]
        landings.append(_box(cx * edge if cx > 0 else -inner, y1 - SLAB, cz * edge if cz > 0 else -inner, inner if cx > 0 else -edge, y1, inner if cz > 0 else -edge))
    slab = [
        _box(-edge, SHAFT_TOP - SLAB, -inner, inner, SHAFT_TOP, edge),
        _box(HOLE_EAST, SHAFT_TOP - SLAB, edge, inner, SHAFT_TOP, inner),
    ]
    rails += [
        _box(-edge - RAIL, SHAFT_TOP, -edge, -edge, SHAFT_TOP + RAIL_HEIGHT, edge),
        _box(-edge, SHAFT_TOP, edge, HOLE_EAST, SHAFT_TOP + RAIL_HEIGHT, edge + RAIL),
        _box(HOLE_EAST - RAIL, SHAFT_TOP, edge, HOLE_EAST, SHAFT_TOP + RAIL_HEIGHT, inner),
    ]
    for box in rails[FLIGHTS:]:
        cap = list(box)
        cap[1] = round(box[1] + box[4] / 2 - 0.04, 3)
        cap[4] = 0.08
        caps.append(cap)
        length = max(box[3], box[5])
        n = max(1, round(length / 0.6))
        for i in range(n + 1):
            t = i / n - 0.5
            x = box[0] + (t * (box[3] - 0.06) if box[3] > box[5] else 0.0)
            z = box[2] + (t * (box[5] - 0.06) if box[5] >= box[3] else 0.0)
            posts.append(_box(x - 0.03, box[1] - box[4] / 2, z - 0.03, x + 0.03, box[1] + box[4] / 2, z + 0.03))
    clips = [
        _box(-edge, 0, -edge, edge, SHAFT_TOP - SLAB, edge),
        _box(0, 0, edge, inner, rise - SLAB, inner),
    ]
    stage = []
    p = half - PIER
    for sx in (-1, 1):
        for sz in (-1, 1):
            stage.append(_box(min(sx * half, sx * p), SHAFT_TOP, min(sz * half, sz * p), max(sx * half, sx * p), STAGE_TOP, max(sz * half, sz * p)))
    for s in (-1, 1):
        stage.append(_box(-p, SHAFT_TOP, min(s * half, s * (half - PARAPET)), p, SHAFT_TOP + RAIL_HEIGHT, max(s * half, s * (half - PARAPET))))
        stage.append(_box(min(s * half, s * (half - PARAPET)), SHAFT_TOP, -p, max(s * half, s * (half - PARAPET)), SHAFT_TOP + RAIL_HEIGHT, p))
    stage.append(_box(-half, STAGE_TOP, -half, half, STAGE_TOP + ROOF, half))
    bx, by, bz, bw, bh = BELL
    stage.append(_box(bx - bw / 2, by, bz - bw / 2, bx + bw / 2, by + bh, bz + bw / 2))
    return {
        "size": SIZE,
        "walls": walls,
        "leaf": leaf,
        "ramps": ramps,
        "landings": landings,
        "rails": rails,
        "landing_rails": rails[FLIGHTS:],
        "clips": clips,
        "steps": steps,
        "rail_caps": caps,
        "rail_posts": posts,
        "slab": slab,
        "stage": stage,
        "indoor": _box(-inner, 0, -inner, inner, SHAFT_TOP, inner),
        "gate": [0.0, -half + WALL / 2, DOOR[0] + 0.1],
        "door": [DOOR[0], DOOR[1], DOOR_FRAME],
        "inner": inner,
        "shaft_top": SHAFT_TOP,
        "stage_top": STAGE_TOP,
        "pier": PIER,
    }
