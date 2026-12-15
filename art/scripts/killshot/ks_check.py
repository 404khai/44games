# Collision report: overlapping parts on different bones (evaluated, posed meshes).
# A ball/axle joint part (o["joint_of"] = B, centred on B's head) may touch parts on B, B's parent,
# or bones sharing B's head: rotating about its own centre never changes that contact.
def body_parts():
    return [o for o in C["Killshot"].all_objects if o.type == 'MESH' and "bone" in o]
def _allowed(a, b):
    if a["bone"] == b["bone"]: return True
    bones = O["Killshot_Rig"].data.bones
    for j, x in ((a, b), (b, a)):
        if "joint_of" in j:
            B = bones[j["joint_of"]]
            ok = {B.name, B.parent.name if B.parent else ""}
            ok |= {bb.name for bb in bones if (bb.head_local - B.head_local).length < 1e-3}
            if x["bone"] in ok: return True
    return False
def cross_bone_overlaps(parts=None):
    parts = parts or body_parts()
    return overlaps(parts, skip=_allowed)
def _eval_world(o, dg):
    ev = o.evaluated_get(dg); me = ev.to_mesh(); mw = o.matrix_world
    vs = [mw @ v.co for v in me.vertices]; ps = [tuple(p.vertices) for p in me.polygons]; ev.to_mesh_clear()
    return vs, ps
def depth(a, b):
    """Max penetration (m) of a's vertices into b and vice versa (sampled on vertices and edge midpoints)."""
    dg = bpy.context.evaluated_depsgraph_get(); best = 0.0
    for x, y in ((a, b), (b, a)):
        vx, px = _eval_world(x, dg); vy, py = _eval_world(y, dg)
        ty = BVHTree.FromPolygons(vy, py)
        pts = list(vx)
        for p in px:
            for i in range(len(p)): pts.append((vx[p[i]] + vx[p[(i+1) % len(p)]])/2)
        for v in pts:
            loc, n, i, d = ty.find_nearest(v)
            if loc is not None and (v - loc).dot(n) < 0: best = max(best, d)
    return best
def report(parts=None):
    res = cross_bone_overlaps(parts)
    return [(a, b, round(depth(O[a], O[b])*1000, 1)) for a, b in res]
