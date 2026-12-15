# Studio renders for a weapon file: blue backdrop like the pistol card / light gray like the rifle sheet.
def studio(bg="b9c0c6", strength=0.8):
    sc = bpy.context.scene; setup_render()
    w = bpy.data.worlds.get("World") or bpy.data.worlds.new("World"); sc.world = w; w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (*srgb(bg), 1); w.node_tree.nodes["Background"].inputs[1].default_value = strength
    L = coll("Studio")
    def light(name, loc, energy, size, target=(0, -0.1, 0)):
        ld = bpy.data.lights.get(name) or bpy.data.lights.new(name, 'AREA'); ld.energy = energy; ld.size = size
        o = O.get(name) or bpy.data.objects.new(name, ld)
        if not o.users_collection: L.objects.link(o)
        o.location = loc; o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    light("Key", (1.2, -1.0, 1.4), 45, 1.0); light("Fill", (-1.2, -0.6, 0.5), 15, 1.5); light("Rim", (0.2, 1.4, 1.0), 30, 1.0)
    return L
