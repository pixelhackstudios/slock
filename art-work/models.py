"""
Slock's 3D models, built from scratch in Blender: the maze kit the sections are assembled from, the pickups, and
the logo.

    flatpak run org.blender.Blender -b --python art-work/models.py -- [options]
    python3 art-work/models.py [options]          (with Blender's Python module: pip install bpy)

Options:
    --only PART[,PART...]           build just those parts: kit, textures, pickups, intro, logo, hat, or one texture set or
                                    pickup by name
                                    (default: everything)
    --quick                         low sample counts, for a fast look
    --preview DIR                   also render a preview of each model into DIR

It writes:
    models/maze_kit.glb             the maze pieces, which section.gd assembles tile by tile:
                                        wall_cap    a wall block's top, rounded over its edges
                                        wall_side   one side face, between the rounded corners
                                        wall_edge   one rounded vertical corner
                                        wall_stop   closes the band's channel at a face against another block
                                        wall_plug   fills the dimple where four wall blocks meet
                                        floor       one floor tile
    textures/maze/<set>_*.png       their textures, baked from detailed models of each surface: _albedo (colour),
                                    _normal (OpenGL, +Y up) and _orm (ambient occlusion, roughness, metallic), plus
                                    _emission for the pen and the walls' pipes. Sets: floor, ramp, pen, wall, cap,
                                    cliff
    models/<pickup>.glb             the powerups and pickups, with their materials: clear_dots, steel, slug_pack,
                                    extra_slug, close_traps, clock, key, slug, gate, chevron, and the floor vent
    models/logo.glb                 the SLOCK wordmark's letters, for the intro screen: letter_S, letter_L... each
                                    standing on its own origin
    models/controller.glb           the controller on the intro screen, its moving parts separate, each about its pivot
    models/santa_hat.glb            what Slock wears at Christmas, standing on its origin (see christmas.gd)
    textures/logo.png               the SLOCK wordmark, 2560x640 on a transparent background

Units: one block (tile) is 1.0. Blender is Z-up; the glTF files come out Y-up, which is what Godot uses. Shapes are
written here in Godot's axes through gd(x, y, z): x right, y up, z towards the camera (the near side of a tile).
"""
import math
import os
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
MODELS = os.path.join(ROOT, "models")
TEXTURES = os.path.join(ROOT, "textures", "maze")

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
ONLY = ARGS[ARGS.index("--only") + 1].split(",") if "--only" in ARGS else None
QUICK = "--quick" in ARGS
PREVIEW = ARGS[ARGS.index("--preview") + 1] if "--preview" in ARGS else None

TEX_SIZE = 1024
RIM = 0.06                       # wall blocks: radius of the rounding on their top and vertical edges ...
BAND = 0.1925                    # ... half the height of the band round their middles ...
INSET = 0.04                     # ... and how far it's set into them
LEDGE_V = 0.01                   # where the band's ledges take their texture from (v): the strip of plain panel at the
                                 # top of the wall texture, above the face (which starts at v = RIM)


# ------------------------------------------------------------------------------------------------- helpers

def gd(x, y, z):
    """A point in Godot's axes (y up, z towards the camera) as a Blender vector (z up)."""
    return Vector((x, -z, y))


def srgb(r, g, b):
    """An sRGB colour (0..1, as picked on screen) in Blender's linear space."""
    def lin(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (lin(r), lin(g), lin(b), 1.0)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.view_settings.look = "None"
    sc.view_settings.exposure = 0.0
    sc.view_settings.gamma = 1.0
    world = bpy.data.worlds.new("World")
    sc.world = world
    return sc


def link(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


def mesh_object(name, verts, faces, uvs=None, normals=None, material=None, smooth=False):
    """A mesh from vertex positions (Blender axes) and faces (vertex index tuples). `uvs` and `normals`, if given,
    are per face corner, in the same order as the faces' indices."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], [tuple(f) for f in faces])
    if uvs is not None:
        layer = me.uv_layers.new(name="UVMap")
        for i, uv in enumerate(uvs):
            layer.data[i].uv = uv
    for p in me.polygons:
        p.use_smooth = smooth or normals is not None
    if normals is not None:
        me.normals_split_custom_set([tuple(n) for n in normals])
    if material is not None:
        me.materials.append(material)
    me.validate()
    return link(bpy.data.objects.new(name, me))


def apply_modifiers(ob):
    bpy.context.view_layer.objects.active = ob
    for m in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def bevel(ob, width, segments=2, angle=30.0):
    """Round off the object's edges sharper than `angle` degrees (a bevel modifier, applied later)."""
    m = ob.modifiers.new("bevel", "BEVEL")
    m.width = width
    m.segments = segments
    m.limit_method = "ANGLE"
    m.angle_limit = math.radians(angle)
    m.profile = 0.5
    return m


def prism(name, outline, z0, z1, material=None, edge=0.0, segments=2):
    """A vertical prism over a 2D outline (counter-clockwise points in the Blender XY plane), from z0 to z1, its
    edges rounded by `edge`."""
    n = len(outline)
    verts = [(x, y, z0) for x, y in outline] + [(x, y, z1) for x, y in outline]
    faces = [tuple(range(n - 1, -1, -1)), tuple(range(n, 2 * n))]
    faces += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    ob = mesh_object(name, verts, faces, material=material)
    if edge > 0:
        bevel(ob, edge, segments)
        apply_modifiers(ob)
    return ob


def ring_prism(name, outer, inner, z0, z1, material=None, edge=0.0, segments=2):
    """A flat ring (an outline with a hole, both counter-clockwise with the same number of points) from z0 to z1."""
    n = len(outer)
    v = [(x, y, z0) for x, y in outer] + [(x, y, z1) for x, y in outer]
    v += [(x, y, z0) for x, y in inner] + [(x, y, z1) for x, y in inner]
    o0, o1, i0, i1 = 0, n, 2 * n, 3 * n
    faces = []
    for a in range(n):
        b = (a + 1) % n
        faces.append((o1 + a, o1 + b, i1 + b, i1 + a))      # top
        faces.append((o0 + b, o0 + a, i0 + a, i0 + b))      # bottom
        faces.append((o0 + a, o0 + b, o1 + b, o1 + a))      # outer wall
        faces.append((i0 + b, i0 + a, i1 + a, i1 + b))      # inner wall
    ob = mesh_object(name, v, faces, material=material)
    if edge > 0:
        bevel(ob, edge, segments)
        apply_modifiers(ob)
    return ob


def chamfered_square(half_w, half_h, chamfer, cx=0.0, cy=0.0):
    """An octagon: a rectangle with its corners cut at 45 degrees, counter-clockwise."""
    c = chamfer
    pts = [(half_w, -half_h + c), (half_w, half_h - c), (half_w - c, half_h), (-half_w + c, half_h),
           (-half_w, half_h - c), (-half_w, -half_h + c), (-half_w + c, -half_h), (half_w - c, -half_h)]
    return [(cx + x, cy + y) for x, y in pts]


def octagon(radius, cx=0.0, cy=0.0):
    """A regular octagon, flat sides facing the axes, `radius` from the centre to a flat side."""
    r = radius / math.cos(math.pi / 8)
    return [(cx + r * math.cos(math.pi / 8 + k * math.pi / 4), cy + r * math.sin(math.pi / 8 + k * math.pi / 4))
            for k in range(8)]


def rounded_box(name, size, radius, segments=3, material=None, location=(0, 0, 0)):
    """A box (Blender axes) with all its edges rounded."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = link(bpy.data.objects.new(name, me))
    if radius > 0:
        bevel(ob, radius, segments, angle=60.0)
        apply_modifiers(ob)
    for p in ob.data.polygons:
        p.use_smooth = True
    if material is not None:
        ob.data.materials.append(material)
    ob.location = location
    return ob


def cylinder(name, radius, depth, vertices=24, material=None, location=(0, 0, 0), rotation=(0, 0, 0), edge=0.0,
             segments=2):
    """A cylinder along Z (Blender axes), its ends' edges rounded by `edge`."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=vertices, radius1=radius, radius2=radius, depth=depth)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = link(bpy.data.objects.new(name, me))
    if edge > 0:
        bevel(ob, edge, segments, angle=60.0)
        apply_modifiers(ob)
    for p in ob.data.polygons:
        p.use_smooth = len(p.vertices) == 4   # smooth round sides, flat caps
    if material is not None:
        ob.data.materials.append(material)
    ob.location = location
    ob.rotation_euler = rotation
    return ob


def array_copies(objects, offsets):
    """Copies of `objects` moved by each offset (Blender axes): the neighbours of a tiling texture."""
    out = []
    for off in offsets:
        for ob in objects:
            c = ob.copy()
            c.data = ob.data
            c.location = ob.location + Vector(off)
            link(c)
            out.append(c)
    return out


# ------------------------------------------------------------------------------------------------- materials

def material(name, color, rough=0.5, metal=0.0, emit=None, strength=0.0, alpha=1.0, coat=0.0, vary=0.0, grime=1.0):
    """A Principled BSDF material. For the texture bakes: `vary` gives each object its own slight shade of `color`,
    and `grime` is how much of the stains and wear it takes (see bake_set). The values are also kept on the
    material for the bake passes (see bake_pass)."""
    m = bpy.data.materials.new(name)
    if m.node_tree is None or "Principled BSDF" not in m.node_tree.nodes:
        m.use_nodes = True  # Blender 4 (5 always uses nodes)
    m.use_backface_culling = True
    nodes = m.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit is not None and strength > 0:
        bsdf.inputs["Emission Color"].default_value = emit
        bsdf.inputs["Emission Strength"].default_value = strength
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        m.surface_render_method = "BLENDED"
    if coat > 0:
        bsdf.inputs["Coat Weight"].default_value = coat
        bsdf.inputs["Coat Roughness"].default_value = 0.05
    m["color"] = color
    m["rough"] = rough
    m["metal"] = metal
    m["emit"] = [c * strength for c in emit[:3]] if emit is not None else [0.0, 0.0, 0.0]
    m["vary"] = vary
    m["grime"] = grime
    return m


# ------------------------------------------------------------------------------------------------- texture bakes
#
# Each texture set is a detailed model of one block face laid flat in the Blender XY plane over [-0.5, 0.5]^2
# (detail standing up along +Z), surrounded by copies of itself when the texture tiles, so shadows and occlusion
# carry across its edges. An orthographic camera looks straight down at the middle copy, and each map is a render
# of one quantity as plain emission: colour, roughness, metallic, glow, the surface normal (which, for a face
# looking straight up the camera, is its tangent-space normal: +X right, +Y up the image) and ambient occlusion.

def bake_camera(sc):
    cam = bpy.data.cameras.new("bake")
    cam.type = "ORTHO"
    cam.ortho_scale = 1.0
    cam.clip_start = 0.01
    cam.clip_end = 20.0
    ob = link(bpy.data.objects.new("bake", cam))
    ob.location = (0, 0, 5)
    sc.camera = ob
    sc.render.resolution_x = sc.render.resolution_y = TEX_SIZE if not QUICK else TEX_SIZE // 2
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = False
    sc.cycles.filter_width = 1.0
    sc.cycles.max_bounces = 0
    sc.cycles.use_adaptive_sampling = False
    sc.world.color = (0, 0, 0)
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGB"
    sc.render.image_settings.color_depth = "16"


def _emission_tree(m, source):
    """Replace a material's nodes with: source -> emission -> output. `source(nodes, links)` returns a colour socket
    to plug in, or a constant colour."""
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = 1.0
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    sock = source(nt.nodes, nt.links)
    if isinstance(sock, tuple):
        em.inputs["Color"].default_value = sock
    else:
        nt.links.new(sock, em.inputs["Color"])


def bake_pass(sc, which, ao_distance=0.1):
    """Set every material up to render `which`: albedo, rough, metal, grime, emit, normal or ao."""
    for m in bpy.data.materials:
        if which == "albedo":
            def src(nodes, links, m=m):
                c = tuple(m["color"])
                if m["vary"] <= 0:
                    return c
                info = nodes.new("ShaderNodeObjectInfo")
                rng = nodes.new("ShaderNodeMapRange")
                rng.inputs["To Min"].default_value = 1.0 - m["vary"]
                rng.inputs["To Max"].default_value = 1.0 + m["vary"]
                links.new(info.outputs["Random"], rng.inputs["Value"])
                mul = nodes.new("ShaderNodeMix")
                mul.data_type = "RGBA"
                mul.blend_type = "MULTIPLY"
                mul.inputs["Factor"].default_value = 1.0
                mul.inputs["A"].default_value = c
                links.new(rng.outputs["Result"], mul.inputs["B"])
                return mul.outputs["Result"]
        elif which in ("rough", "metal", "grime"):
            def src(nodes, links, m=m):
                v = float(m[which])
                return (v, v, v, 1.0)
        elif which == "emit":
            def src(nodes, links, m=m):
                c = tuple(m["emit"]) + (1.0,)
                if "emit_edge" not in m:
                    return c
                # Glowing glass: brightest where it faces the camera, shading to emit_edge towards its sides.
                geo = nodes.new("ShaderNodeNewGeometry")
                split = nodes.new("ShaderNodeSeparateXYZ")
                facing = nodes.new("ShaderNodeMath")
                facing.operation = "POWER"
                facing.inputs[1].default_value = 4.0
                mix = nodes.new("ShaderNodeMix")
                mix.data_type = "RGBA"
                mix.inputs["A"].default_value = tuple(m["emit_edge"]) + (1.0,)
                mix.inputs["B"].default_value = c
                links.new(geo.outputs["Normal"], split.inputs["Vector"])
                links.new(split.outputs["Z"], facing.inputs[0])
                links.new(facing.outputs["Value"], mix.inputs["Factor"])
                return mix.outputs["Result"]
        elif which == "normal":
            def src(nodes, links):
                geo = nodes.new("ShaderNodeNewGeometry")
                ma = nodes.new("ShaderNodeVectorMath")
                ma.operation = "MULTIPLY_ADD"
                ma.inputs[1].default_value = (0.5, 0.5, 0.5)
                ma.inputs[2].default_value = (0.5, 0.5, 0.5)
                links.new(geo.outputs["Normal"], ma.inputs[0])
                return ma.outputs["Vector"]
        else:  # ao
            def src(nodes, links):
                ao = nodes.new("ShaderNodeAmbientOcclusion")
                ao.samples = 16
                ao.inputs["Distance"].default_value = ao_distance
                return ao.outputs["AO"]
        _emission_tree(m, src)
    colour = which in ("albedo", "emit")
    sc.view_settings.view_transform = "Standard" if colour else "Raw"
    if which == "ao":
        sc.cycles.samples = 16 if QUICK else 48
    else:
        sc.cycles.samples = 4 if QUICK else 16
    sc.cycles.use_denoising = False


def tile_noise(size, cells, seed, sharp=2.0):
    """Cloudy noise in 0..1 that tiles (it's built from whole waves across the texture): features about
    1/`cells` of the texture across."""
    import numpy as np
    rng = np.random.default_rng(seed)
    f = np.fft.fft2(rng.standard_normal((size, size)))
    k = np.hypot(*np.meshgrid(np.fft.fftfreq(size) * size, np.fft.fftfreq(size) * size))
    f *= 1.0 / (1.0 + (k / cells) ** (2.0 * sharp))
    n = np.real(np.fft.ifft2(f))
    n = (n - n.mean()) / (n.std() + 1e-9)
    return 0.5 + 0.5 * np.tanh(n * 0.6)


def bake_set(name, build, tiles_x=True, tiles_y=True, ao_distance=0.1, emission=False, dirt=0.25, stains=0.035,
             mottle=0.02, seed=1):
    """Model a surface with `build()`, then render its texture set into textures/maze/<name>_*.png.
    The colour gets a little of the wear real panels have, scaled by each material's `grime`: `dirt` darkens it in
    creases (by the occlusion), `stains` adds soft blotches and `mottle` fine variation; roughness varies with them."""
    import numpy as np
    sc = reset()
    objects = build()
    offsets = [(dx, dy, 0) for dx in (-1, 0, 1) for dy in (-1, 0, 1)
               if (dx, dy) != (0, 0) and (tiles_x or dx == 0) and (tiles_y or dy == 0)]
    array_copies(objects, offsets)
    bake_camera(sc)
    os.makedirs(TEXTURES, exist_ok=True)
    tmp = os.path.join(TEXTURES, "_pass.png")
    maps = {}
    for which in ["albedo", "rough", "metal", "grime", "normal", "ao"] + (["emit"] if emission else []):
        bake_pass(sc, which, ao_distance)
        sc.render.filepath = tmp
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(tmp)
        img.colorspace_settings.name = "Non-Color"  # the values as stored, no conversion
        w, h = img.size
        px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1, :, :3]  # top row first
        bpy.data.images.remove(img)
        maps[which] = px
    os.remove(tmp)

    def save(arr, path):
        from_float = np.clip(arr * 255.0 + 0.5, 0, 255).astype(np.uint8)
        img = bpy.data.images.new("out", from_float.shape[1], from_float.shape[0], alpha=False)
        img.colorspace_settings.name = "Non-Color"
        rgba = np.concatenate([from_float[::-1].astype(np.float32) / 255.0,
                               np.ones(from_float.shape[:2] + (1,), np.float32)], axis=2)
        img.pixels.foreach_set(rgba.ravel())
        img.filepath_raw = path
        img.file_format = "PNG"
        img.save()
        bpy.data.images.remove(img)

    size = maps["ao"].shape[0]
    ao = maps["ao"][..., :1]
    grime = maps["grime"][..., :1]
    blotch = np.clip((tile_noise(size, 3.0, seed) - 0.5) * 3.0, 0.0, 1.0)[..., None]   # soft patches
    fine = tile_noise(size, 40.0, seed + 1, sharp=1.0)[..., None] - 0.5
    # Grime settles in the creases (where the occlusion is), and in patches; the stains are a warm grey.
    shade = (1.0 - dirt + dirt * ao) ** 0.8
    stain = grime * (stains * blotch + mottle * 2.0 * fine)
    albedo = maps["albedo"] * shade * (1.0 - stain * np.array([0.9, 1.0, 1.15]))
    rough = maps["rough"][..., :1] + grime * (0.08 * blotch + 0.04 * fine)
    n = maps["normal"] * 2.0 - 1.0
    n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-6)
    save(albedo, os.path.join(TEXTURES, f"{name}_albedo.png"))
    save(n * 0.5 + 0.5, os.path.join(TEXTURES, f"{name}_normal.png"))
    save(np.concatenate([ao, np.clip(rough, 0.0, 1.0), maps["metal"][..., :1]], axis=2),
         os.path.join(TEXTURES, f"{name}_orm.png"))
    if emission:
        save(maps["emit"], os.path.join(TEXTURES, f"{name}_emission.png"))
    print(f"texture set {name}: done")


# ---- the surfaces

def floor_surface():
    """A floor block: four square tiles with cut corners, grey grout, orange octagonal studs where they meet."""
    tile = material("tile", srgb(0.89, 0.88, 0.85), rough=0.5, vary=0.025)
    grout = material("grout", srgb(0.46, 0.46, 0.47), rough=0.85, grime=0.5)
    stud = material("stud", srgb(0.98, 0.56, 0.12), rough=0.3, grime=0.3)
    stud_rim = material("stud_rim", srgb(0.42, 0.24, 0.08), rough=0.5, grime=0.3)
    obs = [prism("bed", [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)], -0.05, 0.0, grout)]
    for cx in (-0.25, 0.25):
        for cy in (-0.25, 0.25):
            obs.append(prism("tile", chamfered_square(0.241, 0.241, 0.045, cx, cy), 0.0, 0.016, tile,
                             edge=0.005, segments=3))
    for cx in (-0.5, 0.0, 0.5):
        for cy in (-0.5, 0.0, 0.5):
            obs.append(prism("stud_rim", octagon(0.046, cx, cy), 0.0, 0.013, stud_rim, edge=0.004))
            obs.append(prism("stud", octagon(0.036, cx, cy), 0.0, 0.019, stud, edge=0.005, segments=3))
    return obs


def open_ends(ob):
    """Remove a strip's end faces where it meets its copies in a tiling texture (at x = +-0.5), so a bevel leaves no
    groove there."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    ends = [f for f in bm.faces if abs(f.normal.x) > 0.99 and abs(abs(f.calc_center_median().x) - 0.5) < 1e-4]
    bmesh.ops.delete(bm, geom=ends, context="FACES")
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def strip(name, y0, y1, z0, z1, mat, edge=0.0):
    """A strip right across a tiling texture, from y0 to y1, its long edges rounded by `edge` (not its ends, where it
    meets its copies)."""
    ob = open_ends(prism(name, [(-0.5, y0), (0.5, y0), (0.5, y1), (-0.5, y1)], z0, z1, mat))
    if edge > 0:
        bevel(ob, edge)
        apply_modifiers(ob)
    return ob


def wall_surface():
    """One side of a wall block, standing up the image (its foot at the bottom, the floor in front of it): a pale
    panel with a band of tread plate across its middle, like the booster ramps' but finer and a lighter steel, set
    INSET into the block (the maze kit's sides and edges are shaped to match), and along the band a glass pipe sunk in
    a channel, glowing like the boosters' chevrons. The face runs from the floor up to the wall's rounded top edge (RIM
    below the top of the image); its left and right edges wrap round the block's rounded corners, and the band carries
    on round them. The band's ledges take their look from the plain panel above the face."""
    panel = material("panel", srgb(0.8, 0.8, 0.79), rough=0.55)
    groove = material("groove", srgb(0.12, 0.12, 0.13), rough=0.8, grime=0.5)
    plate = material("plate", srgb(0.53, 0.54, 0.58), rough=0.4, metal=0.3, grime=0.6)
    glass = material("glass", srgb(1.0, 0.55, 0.1), rough=0.12, emit=srgb(1.0, 1.0, 0.25), strength=1.0, grime=0.0)
    glass["emit_edge"] = srgb(1.0, 0.51, 0.17)[:3]   # its glow deepens from yellow to orange towards its sides
    floor = material("floor", srgb(0.85, 0.85, 0.83), rough=0.5)
    foot = -0.5                                  # the floor line (image bottom)
    plate_h = BAND - 0.005                       # the plate's half height, inside a dark seam
    pipe, channel = 0.032, 0.045                 # the pipe's radius, and its channel's half width
    obs = [strip("panel", -0.6, -BAND, -0.1, 0.0, panel, edge=0.003),   # below and above the band, standing proud
           strip("panel", BAND, 0.6, -0.1, 0.0, panel, edge=0.003),
           strip("groove", -BAND - 0.01, BAND + 0.01, -0.1, -INSET - 0.03, groove),
           strip("plate", -plate_h, -channel, -INSET - 0.006, -INSET, plate, edge=0.0015),
           strip("plate", channel, plate_h, -INSET - 0.006, -INSET, plate, edge=0.0015),
           cylinder("pipe", pipe, 1.0, 32, glass, location=(0, 0, -INSET - pipe), rotation=(0, math.radians(90), 0))]
    n = 16                                       # lugs across, in a herringbone, two rows either side of the pipe
    middle = (channel + plate_h) * 0.5
    rows = (-middle - 0.03125, -middle + 0.03125, middle - 0.03125, middle + 0.03125)
    lug = [(0.02, 0), (0, 0.0055), (-0.02, 0), (0, -0.0055)]   # a long thin diamond, half the ramp's
    for i in range(n):
        for j, cy in enumerate(rows):
            cx = -0.5 + (i + 0.5) / n
            a = math.radians(45 if (i + j) % 2 == 0 else -45)
            pts = [(cx + x * math.cos(a) - y * math.sin(a), cy + x * math.sin(a) + y * math.cos(a)) for x, y in lug]
            obs.append(prism("lug", pts, -INSET, -INSET + 0.0035, plate, edge=0.0015))
    # The floor the wall stands on: seen edge-on by the camera, it only shades the foot of the wall.
    obs.append(mesh_object("floor", [(-0.5, foot, 0), (0.5, foot, 0), (0.5, foot, 0.6), (-0.5, foot, 0.6)],
                           [(0, 1, 2, 3)], material=floor))
    return obs


def cap_surface():
    """The top of a wall block: a raised panel with cut corners inside a channel, bridged at the middle of each
    side, in a flat frame. The outer RIM of it lies on the block's rounded top edge (its shape comes from the model,
    so the frame stays flat here)."""
    frame = material("frame", srgb(0.88, 0.87, 0.85), rough=0.5)
    panel = material("panel", srgb(0.9, 0.89, 0.87), rough=0.45, vary=0.0)
    channel = material("channel", srgb(0.6, 0.6, 0.62), rough=0.7, grime=0.6)
    screw = material("screw", srgb(0.62, 0.64, 0.68), rough=0.3, metal=0.9, grime=0.3)
    inner = 0.5 - RIM - 0.055                    # the frame's inner edge
    obs = [prism("channel", [(-0.6, -0.6), (0.6, -0.6), (0.6, 0.6), (-0.6, 0.6)], -0.05, -0.012, channel)]
    obs.append(ring_prism("frame", chamfered_square(0.6, 0.6, 0.1), chamfered_square(inner, inner, 0.085),
                          -0.012, 0.0, frame, edge=0.004))
    obs.append(prism("panel", chamfered_square(inner - 0.016, inner - 0.016, 0.077), -0.012, 0.002, panel,
                     edge=0.004, segments=3))
    for k in range(4):   # bridges across the channel
        a = k * math.pi / 2
        c, s_ = math.cos(a), math.sin(a)
        r = inner - 0.008
        ob = rounded_box("bridge", (0.024, 0.05, 0.012), 0.004, 2, frame, location=(c * r, s_ * r, -0.006))
        ob.rotation_euler = (0, 0, a)
        obs.append(ob)
    for sx in (-1, 1):   # screws in the frame's cut corners
        for sy in (-1, 1):
            d = inner + 0.008
            obs.append(cylinder("screw", 0.011, 0.006, 16, screw, location=(sx * (d - 0.035), sy * (d - 0.035), 0.0),
                                edge=0.003))
    return obs


def cliff_surface():
    """The sheer sides of a section, below its floor: big plain panels with ribs and corner bolts, a shade darker
    than the walls so the maze stands out from its foundations."""
    seam = material("seam", srgb(0.3, 0.3, 0.32), rough=0.8, grime=0.5)
    panel = material("panel", srgb(0.6, 0.61, 0.63), rough=0.6, vary=0.03)
    rib = material("rib", srgb(0.56, 0.57, 0.6), rough=0.55)
    bolt = material("bolt", srgb(0.3, 0.56, 0.78), rough=0.35, grime=0.3)
    obs = [prism("seam", [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)], -0.05, 0.0, seam)]
    obs.append(prism("panel", chamfered_square(0.488, 0.488, 0.03), 0.0, 0.02, panel, edge=0.005, segments=3))
    for y in (-0.16, 0.16):
        obs.append(prism("rib", chamfered_square(0.33, 0.022, 0.018, 0.0, y), 0.02, 0.03, rib, edge=0.004))
    for sx in (-1, 1):
        for sy in (-1, 1):
            obs.append(prism("bolt", octagon(0.018, sx * 0.4, sy * 0.4), 0.02, 0.03, bolt, edge=0.004))
    return obs


def ramp_surface():
    """The booster ramps: dark steel tread plate, its raised lugs in a herringbone."""
    plate = material("plate", srgb(0.36, 0.37, 0.4), rough=0.42, metal=0.85, vary=0.02)
    seam = material("seam", srgb(0.12, 0.12, 0.13), rough=0.8, metal=0.5, grime=0.5)
    obs = [prism("seam", [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)], -0.05, -0.01, seam)]
    obs.append(prism("plate", chamfered_square(0.493, 0.493, 0.02), -0.01, 0.0, plate, edge=0.004))
    n = 8
    step = 1.0 / n
    lug = [(0.04, 0), (0, 0.011), (-0.04, 0), (0, -0.011)]   # a long thin diamond
    for i in range(n):
        for j in range(n):
            cx, cy = -0.5 + (i + 0.5) * step, -0.5 + (j + 0.5) * step
            a = math.radians(45 if (i + j) % 2 == 0 else -45)
            pts = [(cx + x * math.cos(a) - y * math.sin(a), cy + x * math.sin(a) + y * math.cos(a)) for x, y in lug]
            obs.append(prism("lug", pts, 0.0, 0.007, plate, edge=0.003))
    return obs


def pen_surface():
    """The swurm pen's floor: a steel grate over a green glow."""
    glow = material("glow", srgb(0.12, 0.45, 0.14), rough=0.6, emit=srgb(0.3, 1.0, 0.35), strength=1.0, grime=0.0)
    bar = material("bar", srgb(0.26, 0.27, 0.29), rough=0.45, metal=0.8, grime=0.6)
    frame = material("frame", srgb(0.34, 0.35, 0.37), rough=0.45, metal=0.8, grime=0.6)
    obs = [prism("glow", [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)], -0.08, -0.06, glow)]
    obs.append(ring_prism("frame", chamfered_square(0.5, 0.5, 0.0001), chamfered_square(0.44, 0.44, 0.0001),
                          -0.06, 0.0, frame, edge=0.004))
    holes = 5
    pitch = 0.88 / holes
    for k in range(1, holes):
        p = -0.44 + k * pitch
        obs.append(prism("bar", [(p - 0.012, -0.45), (p + 0.012, -0.45), (p + 0.012, 0.45), (p - 0.012, 0.45)],
                         -0.06, -0.008, bar, edge=0.004))
        obs.append(prism("bar", [(-0.45, p - 0.012), (0.45, p - 0.012), (0.45, p + 0.012), (-0.45, p + 0.012)],
                         -0.06, -0.012, bar, edge=0.004))
    return obs


TEXTURE_SETS = {   # name -> (model, bake options)
    "floor": (floor_surface, dict(ao_distance=0.08, stains=0.03)),
    "wall": (wall_surface, dict(tiles_y=False, ao_distance=0.12, emission=True, seed=2, stains=0.025)),
    "cap": (cap_surface, dict(tiles_x=False, tiles_y=False, ao_distance=0.08, seed=3, stains=0.02, mottle=0.015)),
    "cliff": (cliff_surface, dict(ao_distance=0.1, seed=4, stains=0.05)),
    "ramp": (ramp_surface, dict(ao_distance=0.05, seed=5, dirt=0.4, stains=0.05)),
    "pen": (pen_surface, dict(ao_distance=0.1, emission=True, seed=6)),
}


# ------------------------------------------------------------------------------------------------- the maze kit
#
# The pieces section.gd builds every maze block from, written out exactly (in Godot's axes) so their rounded edges
# have true normals and every piece meets its neighbours edge for edge. They're lean (a cap is 42 triangles: the
# deepest sections have a couple of thousand wall blocks), and the smooth normals do the rounding. A wall block is one
# wall_cap, a wall_side for each face that isn't against another wall block as tall (and for each face that is, a
# wall_stop), a wall_edge on each corner unless the three blocks round that corner are all walls (then a wall_plug
# closes the little dimple their rounded corners leave). The block is 1 x 1 x 1 standing on the floor (y = 0): the cap
# is its top RIM, rounded over, the sides and edges go from the floor up to it, with a band round their middle set
# INSET into the block. Where a face is against another block, the band's channel coming round the corners either
# side of it would be open: the wall_stop closes its ends. Pieces for one face or corner are made for the near face
# (+z) and the near-right corner (+x +z); the game turns them for the others. UVs: the cap, plug and floor are mapped
# from above (u along x, v along z), the sides from the front (u along x, v down), and the edges carry the side's u on
# round the corner, past 1 (the wall texture tiles across). The band's ledges and stops are mapped onto the plain
# panel at the top of the wall texture (v LEDGE_V on), which the faces don't use.

def _oriented(verts, faces, normals):
    """Faces wound so they face the way their vertex normals point (counter-clockwise seen from outside)."""
    out = []
    for f in faces:
        a, b, c = (Vector(verts[i]) for i in f[:3])
        n = sum((Vector(normals[i]) for i in f), Vector())
        out.append(tuple(f) if (b - a).cross(c - a).dot(n) >= 0 else tuple(reversed(f)))
    return out


def kit_piece(name, verts, faces, normals, uvs):
    """A kit piece from vertices in Godot's axes, with a normal and (Godot) UV per vertex."""
    faces = _oriented(verts, faces, normals)
    bverts = [gd(*v) for v in verts]
    loop_normals = [gd(*normals[i]) for f in faces for i in f]
    loop_uvs = [(uvs[i][0], 1.0 - uvs[i][1]) for f in faces for i in f]   # Blender's v runs up the image
    return mesh_object(name, bverts, faces, uvs=loop_uvs, normals=loop_normals)


def kit_cap(rings=2, arc=2):
    h = 0.5 - RIM
    corners = [(h, h, 0.0), (-h, h, 90.0), (-h, -h, 180.0), (h, -h, 270.0)]   # (x, z, start angle): round from +x
    verts, normals = [], []
    ring_ids = []
    for k in range(rings):
        phi = math.pi / 2 * k / rings
        r, y = RIM * math.cos(phi), 1.0 - RIM + RIM * math.sin(phi)
        ids = []
        for cx, cz, a0 in corners:
            for j in range(arc + 1):
                a = math.radians(a0 + 90.0 * j / arc)
                verts.append((cx + r * math.cos(a), y, cz + r * math.sin(a)))
                normals.append((math.cos(phi) * math.cos(a), math.sin(phi), math.cos(phi) * math.sin(a)))
                ids.append(len(verts) - 1)
        ring_ids.append(ids)
    top = []
    for cx, cz, a0 in corners:
        verts.append((cx, 1.0, cz))
        normals.append((0.0, 1.0, 0.0))
        top.append(len(verts) - 1)
    faces = []
    for k in range(rings - 1):
        a, b = ring_ids[k], ring_ids[k + 1]
        for p in range(len(a)):
            q = (p + 1) % len(a)
            faces.append((a[p], a[q], b[q], b[p]))
    last = ring_ids[-1]
    for i in range(4):
        base = i * (arc + 1)
        for j in range(arc):                       # round corner: a fan to the top corner
            faces.append((last[base + j], last[base + j + 1], top[i]))
        nxt = ((i + 1) % 4) * (arc + 1)            # straight side
        faces.append((last[base + arc], last[nxt], top[(i + 1) % 4], top[i]))
    faces.append(tuple(top))
    uvs = [(x + 0.5, z + 0.5) for x, y, z in verts]
    return kit_piece("wall_cap", verts, faces, normals, uvs)


def kit_side():
    h = 0.5 - RIM
    lo, hi, z0, z1 = 0.5 - BAND, 0.5 + BAND, 0.5, 0.5 - INSET
    top = 1.0 - RIM
    quads = [   # the panel below the band, the ledge under it, the band, the ledge over it, the panel above
        ([(-h, 0.0, z0), (h, 0.0, z0), (h, lo, z0), (-h, lo, z0)], (0.0, 0.0, 1.0)),
        ([(-h, lo, z0), (h, lo, z0), (h, lo, z1), (-h, lo, z1)], (0.0, 1.0, 0.0)),
        ([(-h, lo, z1), (h, lo, z1), (h, hi, z1), (-h, hi, z1)], (0.0, 0.0, 1.0)),
        ([(-h, hi, z1), (h, hi, z1), (h, hi, z0), (-h, hi, z0)], (0.0, -1.0, 0.0)),
        ([(-h, hi, z0), (h, hi, z0), (h, top, z0), (-h, top, z0)], (0.0, 0.0, 1.0)),
    ]
    verts, normals, uvs, faces = [], [], [], []
    for corners, normal in quads:
        faces.append(tuple(range(len(verts), len(verts) + 4)))
        for x, y, z in corners:
            verts.append((x, y, z))
            normals.append(normal)
            uvs.append((x + 0.5, 1.0 - y if normal[1] == 0 else LEDGE_V + 0.5 - z))
    return kit_piece("wall_side", verts, faces, normals, uvs)


def kit_edge(arc=2):
    h = 0.5 - RIM
    lo, hi, inner = 0.5 - BAND, 0.5 + BAND, RIM - INSET
    verts, normals, uvs, faces = [], [], [], []

    def row(y, r, up=0.0):
        """A row of points round the corner at height y, radius r: facing out, or (`up` +-1) up or down a ledge."""
        ids = []
        for j in range(arc + 1):
            a = math.radians(90.0 * j / arc)                     # 0: facing +x ... 90: facing +z
            u = 1.0 - RIM + 2.0 * RIM * (1.0 - j / arc)          # carries on from the near face's u, round to the right
            verts.append((h + r * math.cos(a), y, h + r * math.sin(a)))
            normals.append((0.0, up, 0.0) if up else (math.cos(a), 0.0, math.sin(a)))
            uvs.append((u, LEDGE_V + RIM - r if up else 1.0 - y))
            ids.append(len(verts) - 1)
        return ids

    def bridge(a, b):
        faces.extend((a[j], a[j + 1], b[j + 1], b[j]) for j in range(arc))

    bridge(row(0.0, RIM), row(lo, RIM))                          # the panel below the band
    bridge(row(lo, RIM, 1.0), row(lo, inner, 1.0))               # the ledge under it
    bridge(row(lo, inner), row(hi, inner))                       # the band
    bridge(row(hi, inner, -1.0), row(hi, RIM, -1.0))             # the ledge over it
    bridge(row(hi, RIM), row(1.0 - RIM, RIM))                    # the panel above
    return kit_piece("wall_edge", verts, faces, normals, uvs)


def kit_stop():
    h = 0.5 - RIM
    lo, hi, z0, z1 = 0.5 - BAND, 0.5 + BAND, 0.5, 0.5 - INSET
    verts, normals, uvs, faces = [], [], [], []
    for sx in (1.0, -1.0):   # the near face's right end, and its left
        faces.append((len(verts), len(verts) + 1, len(verts) + 3, len(verts) + 2))
        for z in (z1, z0):
            for y in (lo, hi):
                verts.append((sx * h, y, z))
                normals.append((sx, 0.0, 0.0))
                uvs.append((0.5 + sx * (0.5 - z), LEDGE_V + INSET * (y - lo) / (hi - lo)))
    return kit_piece("wall_stop", verts, faces, normals, uvs)


def kit_plug():
    h = 0.5 - RIM
    y = 1.0 - RIM
    verts = [(h, y, h), (0.5, y, h), (0.5, y, 0.5), (h, y, 0.5)]
    normals = [(0.0, 1.0, 0.0)] * 4
    uvs = [(x + 0.5, z + 0.5) for x, _, z in verts]
    return kit_piece("wall_plug", verts, [(0, 1, 2, 3)], normals, uvs)


def kit_floor():
    verts = [(-0.5, 0.0, -0.5), (0.5, 0.0, -0.5), (0.5, 0.0, 0.5), (-0.5, 0.0, 0.5)]
    normals = [(0.0, 1.0, 0.0)] * 4
    uvs = [(x + 0.5, z + 0.5) for x, _, z in verts]
    return kit_piece("floor", verts, [(0, 1, 2, 3)], normals, uvs)


def export_glb(path, objects, materials=True, tangents=True):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_normals=True, export_tangents=tangents,
                              export_materials="EXPORT" if materials else "NONE",
                              export_animations=False, export_extras=False)
    print("wrote", os.path.relpath(path, ROOT))


def build_kit():
    reset()
    pieces = [kit_cap(), kit_side(), kit_edge(), kit_stop(), kit_plug(), kit_floor()]
    export_glb(os.path.join(MODELS, "maze_kit.glb"), pieces, materials=False)


# ------------------------------------------------------------------------------------------------- the pickups
#
# Each is one model (one node; the slug and the gate have two), centred on the point it floats and spins about,
# sized in blocks. They read at a glance from the game's camera, high above: each has its own shape and colour, glossy
# glowing parts against white ceramic and chrome, like the maze. The game gives them their black outlines.

def smooth_by_angle(ob, angle=35.0):
    """Smooth shading, with sharp edges where faces meet at more than `angle` degrees."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for e in bm.edges:
        if e.is_manifold and len(e.link_faces) == 2:
            e.smooth = e.calc_face_angle(0.0) < math.radians(angle)
    for f in bm.faces:
        f.smooth = True
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def lathe(name, profile, segments=48, material=None, location=(0, 0, 0), angle=35.0):
    """A surface of revolution about Z from (radius, z) points, bottom to top. A radius of 0 closes that end."""
    verts, faces, rings = [], [], []
    for r, z in profile:
        if r <= 1e-6:
            verts.append((0.0, 0.0, z))
            rings.append([len(verts) - 1])
            continue
        ring = []
        for k in range(segments):
            a = 2.0 * math.pi * k / segments
            verts.append((r * math.cos(a), r * math.sin(a), z))
            ring.append(len(verts) - 1)
        rings.append(ring)
    for lo, hi in zip(rings, rings[1:]):
        for k in range(segments):
            k1 = (k + 1) % segments
            if len(lo) == 1:
                faces.append((lo[0], hi[k1], hi[k]))
            elif len(hi) == 1:
                faces.append((lo[k], lo[k1], hi[0]))
            else:
                faces.append((lo[k], lo[k1], hi[k1], hi[k]))
    ob = mesh_object(name, verts, faces, material=material)
    ob.location = location
    return smooth_by_angle(ob, angle)


def uv_sphere(name, radius, material=None, location=(0, 0, 0), segments=32, rings=16):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=radius)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = link(bpy.data.objects.new(name, me))
    for p in ob.data.polygons:
        p.use_smooth = True
    if material is not None:
        ob.data.materials.append(material)
    ob.location = location
    return ob


def torus(name, major, minor, material=None, location=(0, 0, 0), rotation=(0, 0, 0), segments=48, sides=16):
    verts, faces = [], []
    for i in range(segments):
        a = 2.0 * math.pi * i / segments
        for j in range(sides):
            b = 2.0 * math.pi * j / sides
            r = major + minor * math.cos(b)
            verts.append((r * math.cos(a), r * math.sin(a), minor * math.sin(b)))
    for i in range(segments):
        for j in range(sides):
            i1, j1 = (i + 1) % segments, (j + 1) % sides
            faces.append((i * sides + j, i1 * sides + j, i1 * sides + j1, i * sides + j1))
    ob = mesh_object(name, verts, faces, material=material, smooth=True)
    ob.location = location
    ob.rotation_euler = rotation
    return ob


def join(name, objects):
    """Join objects into one mesh object (transforms applied), named `name`."""
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    ob.data.name = name
    return ob


def place(objects, offset=(0, 0, 0), scale=1.0, rotation=(0, 0, 0)):
    """Move, scale and turn objects together about the origin (Blender axes)."""
    m = Matrix.Translation(offset) @ Matrix.Rotation(rotation[2], 4, "Z") @ Matrix.Rotation(rotation[1], 4, "Y") \
        @ Matrix.Rotation(rotation[0], 4, "X") @ Matrix.Scale(scale, 4)
    for ob in objects:
        ob.matrix_world = m @ ob.matrix_world
    return objects


def copy_objects(objects):
    out = []
    for ob in objects:
        c = ob.copy()
        c.data = ob.data.copy()
        link(c)
        out.append(c)
    return out


def pickup_looks():
    """The pickups' shared materials."""
    return {
        "ceramic": material("ceramic", srgb(0.92, 0.91, 0.89), rough=0.28, coat=0.4),
        # Metals that read in the game's plain light: part diffuse, or they'd only mirror the dark around them.
        "chrome": material("chrome", srgb(0.93, 0.94, 0.96), rough=0.14, metal=0.85),
        "steel": material("steel", srgb(0.88, 0.89, 0.92), rough=0.26, metal=0.7),
        "gunmetal": material("gunmetal", srgb(0.2, 0.21, 0.24), rough=0.35, metal=0.9),
        "brass": material("brass", srgb(0.94, 0.72, 0.36), rough=0.22, metal=1.0),
        "orange": material("glow_orange", srgb(1.0, 0.52, 0.08), rough=0.22, emit=srgb(1.0, 0.45, 0.05),
                           strength=2.5, coat=0.6),
        "blue_jelly": material("blue_jelly", srgb(0.3, 0.6, 1.0), rough=0.04, emit=srgb(0.15, 0.4, 1.0),
                               strength=0.6, alpha=0.62, coat=1.0),
        "blue_core": material("blue_core", srgb(0.55, 0.82, 1.0), rough=0.3, emit=srgb(0.35, 0.7, 1.0), strength=3.0),
        "green": material("glow_green", srgb(0.3, 1.0, 0.38), rough=0.15, emit=srgb(0.25, 1.0, 0.32), strength=1.6,
                          alpha=0.85, coat=1.0),
        "mint": material("mint", srgb(0.85, 1.0, 0.88), rough=0.25, emit=srgb(0.6, 1.0, 0.65), strength=1.2),
        "glass": material("glass_cyan", srgb(0.6, 0.95, 1.0), rough=0.03, alpha=0.38, coat=1.0),
        "cyan": material("glow_cyan", srgb(0.35, 0.95, 1.0), rough=0.4, emit=srgb(0.3, 0.9, 1.0), strength=3.0),
        "ink": material("ink", srgb(0.06, 0.13, 0.16), rough=0.4),
        "magenta": material("magenta", srgb(1.0, 0.28, 0.82), rough=0.18, emit=srgb(1.0, 0.18, 0.75), strength=0.7,
                            coat=0.8),
        "teal": material("glow_teal", srgb(0.3, 1.0, 0.92), rough=0.3, emit=srgb(0.2, 1.0, 0.9), strength=2.5),
        "barrier": material("barrier", srgb(0.1, 0.8, 0.8), rough=0.1, emit=srgb(0.05, 0.7, 0.7), strength=1.0,
                            alpha=0.5),
    }


def slug_round(L, scale=1.0):
    """A slug: the glowing orange block the gun fires, seated in a square brass casing. Height 0.2, its middle at
    the origin; returns [head, casing pieces...]."""
    head = rounded_box("head", (0.1, 0.1, 0.11), 0.03, 4, L["orange"], location=(0, 0, 0.045))
    body = rounded_box("casing", (0.112, 0.112, 0.076), 0.016, 3, L["brass"], location=(0, 0, -0.03))
    groove = rounded_box("groove", (0.1, 0.1, 0.02), 0.006, 2, L["gunmetal"], location=(0, 0, -0.075))
    rim = rounded_box("rim", (0.126, 0.126, 0.022), 0.008, 3, L["brass"], location=(0, 0, -0.089))
    collar = rounded_box("collar", (0.118, 0.118, 0.014), 0.005, 2, L["gunmetal"], location=(0, 0, 0.006))
    parts = [head, body, groove, rim, collar]
    place(parts, scale=scale)
    return parts


def build_slug(L):
    parts = slug_round(L)
    head = join("head", [parts[0]])
    casing = join("casing", parts[1:])
    return [head, casing]


def build_slug_pack(L):
    rounds = []
    for x in (-0.15, 0.0, 0.15):
        rounds += place(slug_round(L), offset=(x, 0, 0.02))
    clip = rounded_box("clip", (0.47, 0.15, 0.024), 0.01, 3, L["steel"], location=(0, 0, -0.088))
    band = rounded_box("band", (0.46, 0.136, 0.03), 0.008, 2, L["gunmetal"], location=(0, 0, -0.03))
    parts = place(rounds + [clip, band], scale=1.1)
    return [join("slug_pack", parts)]


def build_extra_slug(L):
    parts = slug_round(L, scale=1.9)
    halo = torus("halo", 0.15, 0.012, L["chrome"], location=(0, 0, -0.06))
    return [join("extra_slug", parts + [halo])]


def build_steel(L):
    """Slock of Steel: Slock's own rounded block, in polished steel, armoured with riveted plates."""
    size, plate = 0.36, 0.22
    parts = [rounded_box("block", (size,) * 3, 0.06, 5, L["steel"])]
    for axis in range(3):
        for sign in (-1, 1):
            n = Vector([0, 0, 0])
            n[axis] = sign
            dims = [plate, plate, plate]
            dims[axis] = 0.03
            centre = n * (size * 0.5 - 0.008)
            parts.append(rounded_box("plate", dims, 0.012, 3, L["chrome"], location=centre))
            # rivets at the plate's corners
            u, v = [i for i in range(3) if i != axis]
            for su in (-1, 1):
                for sv in (-1, 1):
                    p = Vector(centre) + n * 0.017
                    p[u] += su * (plate * 0.5 - 0.03)
                    p[v] += sv * (plate * 0.5 - 0.03)
                    parts.append(uv_sphere("rivet", 0.013, L["gunmetal"], location=p, segments=12, rings=6))
    return [join("steel", parts)]


def build_clear_dots(L):
    """Clear the dots: three blue jelly pellets on chrome spokes round a ceramic hub, like a spinner."""
    parts = [rounded_box("hub", (0.13, 0.13, 0.06), 0.025, 4, L["ceramic"])]
    parts.append(torus("hub_ring", 0.066, 0.011, L["chrome"], segments=32, sides=12))
    for k in range(3):
        a = math.radians(90 + 120 * k)
        d = Vector((math.cos(a), math.sin(a), 0))
        parts.append(cylinder("spoke", 0.013, 0.13, 12, L["chrome"], location=d * 0.12,
                              rotation=(0, math.radians(90), a)))
        at = d * 0.21
        parts.append(uv_sphere("pellet", 0.088, L["blue_jelly"], location=at))
        parts.append(uv_sphere("core", 0.05, L["blue_core"], location=at, segments=20, rings=10))
        parts.append(torus("collar", 0.09, 0.011, L["chrome"], location=at, segments=32, sides=12))
    return [join("clear_dots", parts)]


def build_close_traps(L):
    """Close the traps: a floor patch, a ceramic plate with a glowing green inset and a plus, bolted at its corners."""
    outer = chamfered_square(0.23, 0.23, 0.07)
    inner = chamfered_square(0.165, 0.165, 0.045)
    parts = [ring_prism("frame", outer, inner, -0.025, 0.025, L["ceramic"], edge=0.008, segments=3)]
    parts.append(prism("inset", chamfered_square(0.168, 0.168, 0.047), -0.02, 0.012, L["green"], edge=0.004))
    for w, h in ((0.2, 0.055), (0.055, 0.2)):
        parts.append(rounded_box("plus", (w, h, 0.03), 0.012, 3, L["mint"], location=(0, 0, 0.016)))
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(cylinder("bolt", 0.016, 0.014, 6, L["chrome"], location=(sx * 0.17, sy * 0.17, 0.028),
                                  edge=0.004))
    parts.append(prism("base", outer, -0.035, -0.024, L["gunmetal"], edge=0.006))
    return [join("close_traps", parts)]


def build_clock(L):
    """The clock: an hourglass of cyan glass in a ceramic and chrome frame, running with glowing sand."""
    h = 0.25                                     # half the glass's height
    glass = [(0.0, -h), (0.055, -h), (0.085, -h + 0.03), (0.104, -0.13), (0.09, -0.07), (0.045, -0.025),
             (0.017, 0.0), (0.045, 0.025), (0.09, 0.07), (0.104, 0.13), (0.085, h - 0.03), (0.055, h), (0.0, h)]
    parts = [lathe("glass", glass, 48, L["glass"], angle=80.0)]
    parts.append(lathe("sand_low", [(0.0, -h + 0.008), (0.083, -h + 0.03), (0.09, -0.16), (0.05, -0.135),
                                   (0.0, -0.118)], 40, L["cyan"], angle=80.0))
    parts.append(lathe("sand_high", [(0.0, 0.028), (0.03, 0.04), (0.075, 0.08), (0.0, 0.09)], 40, L["cyan"],
                       angle=80.0))
    parts.append(cylinder("stream", 0.005, 0.15, 8, L["cyan"], location=(0, 0, -0.045)))
    for z in (-h - 0.016, h + 0.016):
        parts.append(cylinder("cap", 0.15, 0.034, 48, L["ceramic"], location=(0, 0, z), edge=0.01, segments=3))
        parts.append(torus("cap_ring", 0.148, 0.011, L["cyan"], location=(0, 0, z), segments=48, sides=12))
    # On top, what the game's camera sees most of: a glowing clock face.
    top = h + 0.033
    parts.append(cylinder("dial", 0.118, 0.008, 48, L["cyan"], location=(0, 0, top), edge=0.002))
    for k in range(4):
        a = math.radians(90 * k)
        tick = rounded_box("tick", (0.03, 0.012, 0.006), 0.003, 1, L["ink"],
                           location=(0.09 * math.cos(a), 0.09 * math.sin(a), top + 0.004))
        tick.rotation_euler = (0, 0, a)
        parts.append(tick)
    for length, width, angle in ((0.085, 0.012, 90.0), (0.058, 0.017, 20.0)):
        a = math.radians(angle)
        hand = rounded_box("hand", (length, width, 0.006), 0.003, 1, L["ink"],
                           location=(0.5 * length * math.cos(a), 0.5 * length * math.sin(a), top + 0.006))
        hand.rotation_euler = (0, 0, a)
        parts.append(hand)
    parts.append(cylinder("pin", 0.014, 0.01, 16, L["chrome"], location=(0, 0, top + 0.008), edge=0.003))
    for k in range(3):
        a = math.radians(90 + 120 * k)
        parts.append(cylinder("pillar", 0.012, 2 * h, 12, L["chrome"],
                              location=(0.127 * math.cos(a), 0.127 * math.sin(a), 0)))
    return [join("clock", parts)]


def build_key(L):
    """The key: chunky and magenta, lying flat, its bow a rounded square ring round a chrome eye."""
    t = 0.032                                    # half its thickness
    parts = [ring_prism("bow", chamfered_square(0.105, 0.105, 0.035, -0.17, 0),
                        chamfered_square(0.052, 0.052, 0.016, -0.17, 0), -t, t, L["magenta"], edge=0.014, segments=3)]
    parts.append(ring_prism("eye", chamfered_square(0.055, 0.055, 0.018, -0.17, 0),
                            chamfered_square(0.04, 0.04, 0.012, -0.17, 0), -t * 0.8, t * 0.8, L["chrome"],
                            edge=0.004))
    parts.append(rounded_box("collar", (0.045, 0.1, 2 * t + 0.01), 0.012, 3, L["chrome"], location=(-0.05, 0, 0)))
    parts.append(rounded_box("shaft", (0.27, 0.055, 2 * t - 0.006), 0.018, 3, L["magenta"], location=(0.085, 0, 0)))
    parts.append(rounded_box("tooth", (0.045, 0.085, 2 * t - 0.006), 0.012, 3, L["magenta"],
                             location=(0.195, -0.05, 0)))
    parts.append(rounded_box("tooth", (0.04, 0.06, 2 * t - 0.006), 0.012, 3, L["magenta"], location=(0.12, -0.04, 0)))
    parts.append(rounded_box("tip", (0.03, 0.065, 2 * t), 0.012, 3, L["chrome"], location=(0.225, 0, 0)))
    return [join("key", place(parts, scale=1.15))]


def build_gate(L):
    """The gate, for the exit tile (centred on it, standing on the floor): a ceramic frame whose posts stand in the
    walls either side and rise above them, joined by a lintel, with teal light strips; and the barrier that fills the
    opening until the gate opens."""
    frame = []
    for sx in (-1, 1):
        post = gd(sx * 0.5625, 0.66, 0)
        frame.append(rounded_box("post", (0.155, 1.12, 1.32), 0.02, 3, L["ceramic"], location=post))
        frame.append(rounded_box("post_cap", (0.18, 0.2, 0.05), 0.014, 3, L["chrome"],
                                 location=gd(sx * 0.5625, 1.345, 0)))
        for sz in (-1, 1):   # light strips down the front and back of each post
            frame.append(rounded_box("strip", (0.03, 0.02, 1.05), 0.008, 2, L["teal"],
                                     location=gd(sx * 0.5625, 0.6, sz * 0.56)))
        frame.append(rounded_box("strip", (0.012, 0.04, 1.02), 0.005, 2, L["teal"],
                                 location=gd(sx * 0.483, 0.56, 0)))
    frame.append(rounded_box("lintel", (1.3, 0.34, 0.15), 0.025, 3, L["ceramic"], location=gd(0, 1.25, 0)))
    for sz in (-1, 1):
        frame.append(rounded_box("lintel_strip", (0.9, 0.02, 0.035), 0.008, 2, L["teal"],
                                 location=gd(0, 1.25, sz * 0.17)))
    barrier = rounded_box("barrier", (0.96, 0.9, 1.15), 0.02, 2, L["barrier"], location=gd(0, 0.575, 0))
    return [join("frame", frame), join("barrier", [barrier])]


def build_chevron(L):
    """A booster chevron, flat on the ramp, pointing uphill (-z in the game): a glowing orange insert in a dark
    housing."""
    def vee(tip, back, half_w, arm):
        return [(-half_w, back), (0.0, tip), (half_w, back), (half_w, back - arm), (0.0, tip - arm),
                (-half_w, back - arm)][::-1]
    glow = material("glow_chevron", srgb(1.0, 0.55, 0.1), rough=0.3, emit=srgb(1.0, 0.5, 0.06), strength=3.5)
    parts = [prism("housing", vee(0.22, -0.05, 0.34, 0.18), 0.0, 0.012, L["gunmetal"], edge=0.004)]
    parts.append(prism("light", vee(0.185, -0.06, 0.285, 0.11), 0.0, 0.022, glow, edge=0.005))
    return [join("chevron", parts)]


def build_vent(L):
    """A floor vent, for a trapdoor (vent.gd), flush with the floor of the tile it's centred on: two louvred halves, each
    about its hinge, over an air shaft with a fan in it, lit from behind. The louvres lean so the game's camera sees down
    between them, and the fan's as deep as it can see."""
    duct = material("duct", srgb(0.4, 0.43, 0.48), rough=0.42, metal=0.55)
    dark = material("duct_dark", srgb(0.15, 0.16, 0.19), rough=0.5, metal=0.6)
    glow = material("vent_glow", srgb(1.0, 0.55, 0.15), rough=0.4, emit=srgb(1.0, 0.5, 0.1), strength=3.0)
    half, deep, fan_at = 0.4, 2.3, -0.45         # the shaft's half width, its depth, and where the fan is

    def square(w):
        return chamfered_square(w, w, 0.03)
    body = [ring_prism("rim", chamfered_square(0.5, 0.5, 0.0001), square(half + 0.034), -0.1, 0.01, L["gunmetal"], edge=0.008, segments=1),
            ring_prism("sill", square(half + 0.016), square(half), -0.1, 0.006, L["steel"], edge=0.004, segments=1),
            ring_prism("duct", square(half + 0.05), square(half), -deep, -0.1, duct)]
    for sx in (-1, 1):
        for sy in (-1, 1):
            body.append(cylinder("bolt", 0.022, 0.014, 6, L["chrome"], location=(sx * 0.462, sy * 0.462, 0.01)))
    for z in (-1.2, -1.75, -deep + 0.03):                    # flanges, outside, where it hangs below the floor
        body.append(ring_prism("flange", square(half + 0.085), square(half + 0.04), z - 0.03, z + 0.03, dark))
    body.append(ring_prism("rib", square(half + 0.01), square(half - 0.035), fan_at - 0.09, fan_at + 0.09, dark, edge=0.01, segments=1))
    for a in (45, 135):                                      # what the fan hangs from
        bar = rounded_box("strut", (half * 2.5, 0.035, 0.03), 0.0, 1, dark, location=(0, 0, fan_at - 0.12))
        bar.rotation_euler = (0, 0, math.radians(a))
        body.append(bar)
    lights = [ring_prism("seam", square(half + 0.031), square(half + 0.017), -0.02, 0.013, glow),
              ring_prism("ring", square(half + 0.005), square(half - 0.014), -0.21, -0.17, glow),
              prism("back", square(half), fan_at - 0.32, fan_at - 0.3, glow),
              prism("bottom", square(half), -deep, -deep + 0.02, glow)]
    fan = [cylinder("hub", 0.09, 0.12, 16, L["steel"], edge=0.015, segments=1),
           cylinder("cap", 0.045, 0.16, 12, L["chrome"], edge=0.012, segments=1)]
    for k in range(5):
        blade = rounded_box("blade", (0.27, 0.2, 0.014), 0.005, 1, L["gunmetal"], location=(0, 0, 0))
        blade.matrix_world = Matrix.Rotation(2 * math.pi * k / 5, 4, "Z") @ Matrix.Translation((0.21, 0, 0)) \
            @ Matrix.Rotation(math.radians(30), 4, "X")
        fan.append(blade)
    out = [join("body", body), join("glow", lights), join("fan", fan)]
    out[2].location = (0, 0, fan_at)
    slats = 6
    for name, side in (("leaf_l", 1), ("leaf_r", -1)):       # reaching this way from its hinge
        mid = half * 0.5
        leaf = [ring_prism("border", chamfered_square(mid - 0.004, half - 0.005, 0.02, cx=side * mid),
                           chamfered_square(mid - 0.036, half - 0.04, 0.012, cx=side * mid), -0.045, 0.006, L["steel"], edge=0.005, segments=1)]
        for k in range(slats):
            slat = rounded_box("slat", (half - 0.07, 0.085, 0.014), 0.004, 1, L["steel"],
                               location=(side * mid, (half - 0.04) * (2 * (k + 0.5) / slats - 1), -0.026))
            slat.rotation_euler = (math.radians(-38), 0, 0)
            leaf.append(slat)
        leaf = join(name, leaf)
        leaf.location = (-side * half, 0, 0)
        out.append(leaf)
    return out


PICKUPS = {
    "slug": build_slug,
    "slug_pack": build_slug_pack,
    "extra_slug": build_extra_slug,
    "steel": build_steel,
    "clear_dots": build_clear_dots,
    "close_traps": build_close_traps,
    "clock": build_clock,
    "key": build_key,
    "gate": build_gate,
    "chevron": build_chevron,
    "vent": build_vent,
}


def build_pickup(name):
    reset()
    objects = PICKUPS[name](pickup_looks())
    export_glb(os.path.join(MODELS, f"{name}.glb"), objects)
    if PREVIEW:
        preview(name, objects)


def preview(name, objects):
    """A studio render of a model, from about the game camera's angle, into the --preview folder."""
    sc = bpy.context.scene
    os.makedirs(PREVIEW, exist_ok=True)
    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    for ob in objects:
        for c in ob.bound_box:
            p = ob.matrix_world @ Vector(c)
            lo = Vector(map(min, lo, p))
            hi = Vector(map(max, hi, p))
    centre, radius = (lo + hi) * 0.5, (hi - lo).length * 0.5
    cam = bpy.data.cameras.new("cam")
    cam.lens = 85
    ob = link(bpy.data.objects.new("cam", cam))
    direction = Vector((0.55, -1.0, 1.05)).normalized()
    ob.location = centre + direction * radius * 4.3
    ob.rotation_euler = (-direction).to_track_quat("-Z", "Y").to_euler()
    sc.camera = ob
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.5
    sun.angle = math.radians(4)
    s = link(bpy.data.objects.new("sun", sun))
    s.rotation_euler = (math.radians(50), math.radians(10), math.radians(35))
    # The game's light: a sun from the same side, and a plain grey sky, lighter overhead, for the reflections.
    world = sc.world
    if world.node_tree is None:
        world.use_nodes = True  # Blender 4
    nt = world.node_tree
    nt.nodes.clear()
    coords = nt.nodes.new("ShaderNodeTexCoord")
    split = nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.25
    ramp.color_ramp.elements[0].color = (0.1, 0.1, 0.1, 1)
    ramp.color_ramp.elements[1].position = 0.85
    ramp.color_ramp.elements[1].color = (0.6, 0.6, 0.6, 1)
    to01 = nt.nodes.new("ShaderNodeMapRange")
    to01.inputs["From Min"].default_value = -1.0
    bg = nt.nodes.new("ShaderNodeBackground")
    out = nt.nodes.new("ShaderNodeOutputWorld")
    nt.links.new(coords.outputs["Generated"], split.inputs["Vector"])
    nt.links.new(split.outputs["Z"], to01.inputs["Value"])
    nt.links.new(to01.outputs["Result"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])
    sc.render.film_transparent = True
    sc.render.resolution_x = sc.render.resolution_y = 640
    sc.cycles.samples = 32 if QUICK else 128
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 8
    sc.cycles.transparent_max_bounces = 16
    sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.image_settings.color_depth = "8"
    sc.render.filepath = os.path.join(PREVIEW, f"{name}.png")
    bpy.ops.render.render(write_still=True)
    print("preview", sc.render.filepath)


# ------------------------------------------------------------------------------------------------- logo
#
# The SLOCK wordmark from the mood board: heavy, squared concrete letters, the O a ring holding Slock, a red jelly
# cube. The letters are drawn here as outlines (one unit tall, x right, y up) rather than set in a font, so nothing
# needs a font licence; each is a filled, extruded and bevelled curve standing up to face the camera.

LOGO_STEM = 0.40                 # the letters' vertical strokes ...
LOGO_BAR = 0.30                  # ... and their horizontal ones
LOGO_GAP = 0.08                  # the space between letters
LOGO_DEPTH = 0.20                # half a letter's thickness
LOGO_EDGE = 0.028                # the rounding on the letters' edges


def fillet(points, radii, segments=6):
    """A closed 2D outline with each corner rounded by its radius (0 leaves it sharp)."""
    out = []
    n = len(points)
    for i in range(n):
        p, a, b, r = Vector(points[i]), Vector(points[i - 1]), Vector(points[(i + 1) % n]), radii[i]
        if r <= 0:
            out.append(p)
            continue
        d1, d2 = (a - p).normalized(), (b - p).normalized()
        half = d1.angle(d2) / 2
        centre = p + (d1 + d2).normalized() * (r / math.sin(half))
        t1, t2 = p + d1 * (r / math.tan(half)), p + d2 * (r / math.tan(half))
        a1 = math.atan2(t1.y - centre.y, t1.x - centre.x)
        a2 = math.atan2(t2.y - centre.y, t2.x - centre.x)
        sweep = (a2 - a1 + math.pi) % (2 * math.pi) - math.pi
        for k in range(segments + 1):
            angle = a1 + sweep * k / segments
            out.append(centre + Vector((math.cos(angle), math.sin(angle))) * r)
    return out


def logo_letters():
    """Each letter's outlines (a hole winds the other way) and its width, in order."""
    s, b = LOGO_STEM, LOGO_BAR

    w = 1.0                                       # S: three bars, the slits between them narrow
    top, mid = 0.27, 0.22
    m0, m1 = (1 - mid) / 2, (1 + mid) / 2
    S = fillet([(0, 0), (w, 0), (w, m1), (s, m1), (s, 1 - top), (w, 1 - top), (w, 1), (0, 1), (0, m0),
                (w - s, m0), (w - s, top), (0, top)],
               [0.03, 0.24, 0.24, 0.04, 0.03, 0.03, 0.03, 0.24, 0.24, 0.04, 0.03, 0.03])
    letters = [([S], w)]

    w = 0.82
    letters.append(([fillet([(0, 0), (w, 0), (w, b), (s, b), (s, 1), (0, 1)],
                            [0.05, 0.03, 0.03, 0, 0.03, 0.05])], w))

    w, ring = 1.0, 0.27                           # O: a ring as heavy as the other letters, for Slock to sit in
    letters.append(([fillet([(0, 0), (w, 0), (w, 1), (0, 1)], [0.22] * 4),
                     fillet([(ring, ring), (ring, 1 - ring), (w - ring, 1 - ring), (w - ring, ring)], [0.07] * 4)],
                    w))

    w = 0.96
    letters.append(([fillet([(0, 0), (w, 0), (w, b), (s, b), (s, 1 - b), (w, 1 - b), (w, 1), (0, 1)],
                            [0.28, 0.03, 0.03, 0.07, 0.07, 0.03, 0.03, 0.28])], w))

    w, arm = 1.0, 0.42                            # K: the arm and leg meet the stem's middle
    joint = (s + 0.18, 0.5)
    letters.append(([fillet([(0, 0), (s, 0), (s, 0.30), (w - arm, 0), (w, 0), joint, (w, 1), (w - arm, 1),
                             (s, 0.70), (s, 1), (0, 1)],
                            [0.05, 0.03, 0.03, 0.03, 0.03, 0.04, 0.03, 0.03, 0.03, 0.03, 0.05])], w))
    return letters


def logo_concrete():
    """Off-white concrete: dark speckles, a faint blotchy tint, darker in the creases, a little bumpy."""
    m = bpy.data.materials.new("logo_concrete")
    m.use_nodes = True  # Blender 4 (5 always uses nodes)
    nt = m.node_tree
    nt.nodes.clear()
    new, link_ = nt.nodes.new, nt.links.new
    coords = new("ShaderNodeTexCoord")
    speckle = new("ShaderNodeTexNoise")
    speckle.inputs["Scale"].default_value = 90
    speckle.inputs["Detail"].default_value = 6
    dots = new("ShaderNodeValToRGB")
    dots.color_ramp.elements[0].position = 0.58
    dots.color_ramp.elements[0].color = srgb(0.93, 0.92, 0.89)
    dots.color_ramp.elements[1].position = 0.66
    dots.color_ramp.elements[1].color = (0.18, 0.175, 0.17, 1)
    blotch = new("ShaderNodeTexNoise")
    blotch.inputs["Scale"].default_value = 6
    blotch.inputs["Detail"].default_value = 4
    tint = new("ShaderNodeMix")
    tint.data_type, tint.blend_type = "RGBA", "MULTIPLY"
    tint.inputs[0].default_value = 0.12
    ao = new("ShaderNodeAmbientOcclusion")
    ao.inputs["Distance"].default_value = 0.08
    exposed = new("ShaderNodeMath")
    exposed.operation = "SUBTRACT"
    exposed.inputs[0].default_value = 1.0
    grime = new("ShaderNodeMix")
    grime.data_type, grime.blend_type = "RGBA", "MULTIPLY"
    grime.inputs[7].default_value = srgb(0.45, 0.43, 0.40)
    bump = new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.25
    bump.inputs["Distance"].default_value = 0.004
    bsdf = new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.78
    out = new("ShaderNodeOutputMaterial")
    link_(coords.outputs["Object"], speckle.inputs["Vector"])
    link_(coords.outputs["Object"], blotch.inputs["Vector"])
    link_(speckle.outputs["Fac"], dots.inputs["Fac"])
    link_(dots.outputs["Color"], tint.inputs[6])
    link_(blotch.outputs["Color"], tint.inputs[7])
    link_(ao.outputs["AO"], exposed.inputs[1])
    link_(exposed.outputs[0], grime.inputs[0])
    link_(tint.outputs[2], grime.inputs[6])
    link_(grime.outputs[2], bsdf.inputs["Base Color"])
    link_(speckle.outputs["Fac"], bump.inputs["Height"])
    link_(bump.outputs["Normal"], bsdf.inputs["Normal"])
    link_(bsdf.outputs[0], out.inputs[0])
    return m


def logo_jelly():
    """Slock's red jelly: glossy under a clear coat, lit through, glowing a touch."""
    m = bpy.data.materials.new("logo_jelly")
    m.use_nodes = True  # Blender 4 (5 always uses nodes)
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = srgb(1.0, 0.13, 0.12)
    b.inputs["Roughness"].default_value = 0.12
    b.inputs["Subsurface Weight"].default_value = 1.0
    b.inputs["Subsurface Radius"].default_value = (0.9, 0.08, 0.06)
    b.inputs["Subsurface Scale"].default_value = 0.25
    b.inputs["Coat Weight"].default_value = 1.0
    b.inputs["Coat Roughness"].default_value = 0.03
    b.inputs["Emission Color"].default_value = srgb(1.0, 0.1, 0.08)
    b.inputs["Emission Strength"].default_value = 0.15
    return m


def solid_outline(name, outlines, depth, edge, x=0.0, rings=3):
    """A curve that fills 2D outlines (a hole winds the other way) `depth` thick each way, its edges rounded by `edge`."""
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions, cu.fill_mode = "2D", "BOTH"
    cu.extrude = depth
    cu.bevel_depth, cu.offset, cu.bevel_resolution = edge, -edge, rings
    for outline in outlines:
        sp = cu.splines.new("POLY")
        sp.points.add(len(outline) - 1)
        for k, v in enumerate(outline):
            sp.points[k].co = (v[0] + x, v[1], 0, 1)
        sp.use_cyclic_u = True
    return cu


def to_mesh(name, curve, material=None):
    """A mesh object from a curve or text."""
    tmp = link(bpy.data.objects.new(name, curve))
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(tmp.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(tmp)
    me.materials.clear()
    if material is not None:
        me.materials.append(material)
    return link(bpy.data.objects.new(name, me))


def stand(ob, at=(0, 0, 0)):
    """Something made lying down (x right, y up, z towards you) stood up to face the camera, its origin at `at`."""
    turn = Matrix.Rotation(math.radians(90), 4, "X")
    bpy.context.view_layer.update()
    ob.data.transform(turn @ ob.matrix_world)
    ob.matrix_world = Matrix.Translation(turn @ Vector(at))
    return ob


def build_logo_model():
    """The wordmark's letters as models (the game gives them their concrete)."""
    reset()
    letters, x = [], 0.0
    for (outlines, width), letter in zip(logo_letters(), "SLOCK"):
        ob = to_mesh(f"letter_{letter}", solid_outline(letter, outlines, LOGO_DEPTH, LOGO_EDGE, -width / 2))
        letters.append(smooth_by_angle(stand(ob, (x + width / 2, 0, 0)), 35))
        x += width + LOGO_GAP
    export_glb(os.path.join(MODELS, "logo.glb"), letters, materials=False, tangents=False)


# ------------------------------------------------------------------------------------------------- the controller
#
# Slock's own controller, for the intro screen: no maker's design or marks. It's made like the maze: white ceramic with
# a lit seam round it, like the pipe in the walls, and dark working parts. The place in the middle is Slock's: the game
# puts it there. Two units wide, facing the camera; made lying down (x right, y up, z out of its face), then stood up.

PAD_FACE = 0.17                  # how far its face is in front of its middle
PAD_SEAM = 0.125                 # ... and how far the lit seam is
PAD_LEFT = (-0.61, 0.13)         # the left stick ...
PAD_RIGHT = (0.29, -0.15)        # ... the right one ...
PAD_CROSS = (-0.29, -0.15)       # ... the cross ...
PAD_BUTTONS = (0.61, 0.13)       # ... and the middle of the four buttons
PAD_SLOCK = (0.0, 0.17)


def pad_shell(ceramic, seam):
    """The body: a slab with two grips melted into it, cut round the edge of its face for the lit seam."""
    half = [(0, .43), (.34, .43), (.46, .50), (.80, .47), (.98, .28), (1.08, -.40), (1.02, -.80), (.80, -.86),
            (.62, -.56), (.44, -.42), (0, -.42)]
    round_ = [0, .06, .06, .16, .16, .3, .12, .12, .2, .14, 0]
    points = half[:-1] + [half[-1]] + [(-x, y) for x, y in reversed(half[1:-1])]
    radii = round_[:-1] + [0] + list(reversed(round_[1:-1]))
    slab = to_mesh("slab", solid_outline("slab", [fillet(points, radii, 8)], PAD_FACE - 0.13, 0.13, rings=6))
    parts = [slab]
    for side in (-1, 1):
        grip = uv_sphere("grip", 1.0, segments=32, rings=20)
        grip.scale = (0.21, 0.50, 0.22)
        grip.rotation_euler = (math.radians(-14), 0, math.radians(9 * side))
        grip.location = (0.87 * side, -0.40, -0.10)
        parts.append(grip)
    shell = join("shell", parts)
    melt = shell.modifiers.new("melt", "REMESH")
    melt.mode, melt.voxel_size = "VOXEL", 0.016
    smooth = shell.modifiers.new("smooth", "SMOOTH")
    smooth.factor, smooth.iterations = 0.5, 14
    thin = shell.modifiers.new("thin", "DECIMATE")
    thin.ratio = 0.22
    apply_modifiers(shell)
    core = copy_objects([shell])[0]
    core.data.materials.clear()
    core.data.materials.append(seam)
    core.data.update()
    normals = [v.normal.copy() for v in core.data.vertices]
    for v, n in zip(core.data.vertices, normals):
        v.co -= n * 0.007
    halves = []
    for side in (-1, 1):                          # the front and the back, a little apart
        part = copy_objects([shell])[0]
        bm = bmesh.new()
        bm.from_mesh(part.data)
        cut = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, PAD_SEAM + 0.017 * side),
                                     plane_no=(0, 0, side), clear_inner=True)
        rim = [e for e in cut["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
        inward = bmesh.ops.extrude_edge_only(bm, edges=rim)["geom"]
        for v in [v for v in inward if isinstance(v, bmesh.types.BMVert)]:
            v.co -= Vector((v.normal.x, v.normal.y, 0)).normalized() * 0.03
        bm.to_mesh(part.data)
        bm.free()
        part.data.materials.clear()
        part.data.materials.append(ceramic)
        halves.append(smooth_by_angle(part, 50))
    bpy.data.objects.remove(shell)
    for p in core.data.polygons:
        p.use_smooth = True
    return halves + [core]


def pad_stick(name, dark, rubber):
    """A thumbstick about the point it leans on: a stem and a dished cap with a knurled rim."""
    stem = cylinder("stem", 0.062, 0.12, 24, dark, location=(0, 0, 0.05))
    cap = lathe("cap", [(0.0, 0.094), (0.10, 0.098), (0.132, 0.112), (0.136, 0.136), (0.128, 0.150), (0.108, 0.152),
                        (0.07, 0.138), (0.0, 0.135)], 48, rubber)
    grips = [rounded_box("knurl", (0.012, 0.012, 0.026), 0.004, 2, dark,
                         location=(0.136 * math.cos(a), 0.136 * math.sin(a), 0.131))
             for a in (k * math.tau / 28 for k in range(28))]
    return join(name, [stem, cap] + grips)


def build_controller():
    reset()
    ceramic = material("pad_ceramic", srgb(0.90, 0.89, 0.87), rough=0.30, coat=0.5)
    dark = material("pad_dark", srgb(0.13, 0.135, 0.155), rough=0.42, metal=0.25)
    rubber = material("pad_rubber", srgb(0.20, 0.205, 0.23), rough=0.62)
    seam = material("pad_seam", srgb(1.0, 0.62, 0.25), rough=0.3, emit=srgb(1.0, 0.5, 0.12), strength=1.8)
    white = material("pad_letters", srgb(1, 1, 1), rough=0.4, emit=srgb(1, 1, 1), strength=0.7)
    out = []
    f = PAD_FACE

    # What doesn't move: the shell, and the dark dishes the sticks, the cross and Slock sit in.
    still = pad_shell(ceramic, seam)
    core = still.pop()
    dish = [(0.206, f - .02), (0.200, f + .016), (0.186, f + .024), (0.172, f + .018), (0.160, f + .004), (0.0, f + .003)]
    for at in (PAD_LEFT, PAD_RIGHT):
        still.append(lathe("dish", dish, 56, dark, location=(*at, 0)))
    still.append(lathe("dish", [(0.192, f - .01), (0.186, f + .012), (0.174, f + .016), (0.162, f + .003), (0.0, f + .002)],
                       56, dark, location=(*PAD_CROSS, 0)))
    square = [fillet([(-.13, -.13), (.13, -.13), (.13, .13), (-.13, .13)], [.06] * 4, 8),
              fillet([(-.085, -.085), (-.085, .085), (.085, .085), (.085, -.085)], [.026] * 4, 8)]
    still.append(to_mesh("home", solid_outline("home", square, 0.03, 0.012), dark))
    still[-1].location = (*PAD_SLOCK, f)
    for side in (-1, 1):
        pill = fillet([(-.045, -.017), (.045, -.017), (.045, .017), (-.045, .017)], [.0165] * 4, 6)
        still.append(to_mesh("pill", solid_outline("pill", [pill], 0.012, 0.006), dark))
        still[-1].location = (0.235 * side, 0.17, f + .004)
    out.append(stand(join("shell", still)))
    out.append(stand(join("seam", [core])))

    # What does, each about its own pivot.
    out.append(stand(pad_stick("stick_l", dark, rubber), (*PAD_LEFT, f - .045)))
    out.append(stand(pad_stick("stick_r", dark, rubber), (*PAD_RIGHT, f - .045)))
    a, b = 0.044, 0.118
    cross = [(-a, -b), (a, -b), (a, -a), (b, -a), (b, a), (a, a), (a, b), (-a, b), (-a, a), (-b, a), (-b, -a), (-a, -a)]
    out.append(stand(to_mesh("dpad", solid_outline("dpad", [fillet(cross, [.014, .014, .006] * 4, 4)], 0.03, 0.012), rubber),
                     (*PAD_CROSS, f + .012)))
    face = bpy.data.fonts.load(os.path.join(ROOT, "fonts", "slock.ttf"))
    for letter, dx, dy, rgb in [("A", 0, -1, (0.22, 0.85, 0.25)), ("B", 1, 0, (1.0, 0.18, 0.18)),
                                ("X", -1, 0, (0.16, 0.45, 1.0)), ("Y", 0, 1, (1.0, 0.68, 0.08))]:
        look = material(f"pad_{letter}", srgb(*rgb), rough=0.12, emit=srgb(*rgb), strength=0.35, coat=1.0)
        dome = lathe("dome", [(0.064, -.02), (0.064, 0.0), (0.062, 0.018), (0.052, 0.031), (0.03, 0.038), (0.0, 0.040)],
                     40, look)
        text = bpy.data.curves.new("letter", "FONT")
        text.body, text.font, text.size = letter, face, 0.088
        text.extrude, text.align_x, text.align_y = 0.004, "CENTER", "CENTER"
        mark = to_mesh("mark", text, white)
        xs, ys = [v.co.x for v in mark.data.vertices], [v.co.y for v in mark.data.vertices]
        mark.location = (-(min(xs) + max(xs)) / 2, -(min(ys) + max(ys)) / 2, 0.038)
        ring = lathe("ring", [(0.082, -.02), (0.082, 0.004), (0.077, 0.011), (0.068, 0.008), (0.066, -.02)], 40, dark)
        still_ring = stand(ring, (PAD_BUTTONS[0] + dx * .135, PAD_BUTTONS[1] + dy * .135, f))
        still_ring.name = f"ring_{letter.lower()}"
        out.append(still_ring)
        out.append(stand(join(f"button_{letter.lower()}", [dome, mark]),
                         (PAD_BUTTONS[0] + dx * .135, PAD_BUTTONS[1] + dy * .135, f)))
    for side, tag in ((-1, "l"), (1, "r")):
        bumper = rounded_box("bumper", (0.44, 0.085, 0.15), 0.036, 5, dark)
        bumper.rotation_euler = (0, 0, math.radians(-5 * side))
        out.append(stand(join(f"bumper_{tag}", [bumper]), (0.63 * side, 0.495, 0.02)))
        trigger = rounded_box("trigger", (0.29, 0.26, 0.17), 0.075, 6, rubber, location=(0, 0.10, -0.03))
        out.append(stand(join(f"trigger_{tag}", [trigger]), (0.63 * side, 0.41, -0.08)))
    for ob in out:
        ob.data.name = ob.name
    print("controller", sum(sum(len(p.vertices) - 2 for p in ob.data.polygons) for ob in out), "triangles")
    export_glb(os.path.join(MODELS, "controller.glb"), out, tangents=False)   # no normal maps on it
    if PREVIEW:
        preview("controller", out)


def build_logo():
    """Render the wordmark, on a transparent background, to textures/logo.png."""
    sc = reset()
    concrete, jelly = logo_concrete(), logo_jelly()
    x, o_centre = 0.0, None
    for i, (outlines, width) in enumerate(logo_letters()):
        cu = solid_outline(f"letter{i}", outlines, LOGO_DEPTH, LOGO_EDGE, x)
        cu.materials.append(concrete)
        letter = link(bpy.data.objects.new(f"letter{i}", cu))
        letter.rotation_euler = (math.radians(90), 0, 0)       # stand it up, facing -Y
        if i == 2:
            o_centre = x + width / 2
        x += width + LOGO_GAP
    total = x - LOGO_GAP

    # Slock in the O's counter, standing a little proud of the letters.
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=0.40)
    me = bpy.data.meshes.new("slock")
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    me.materials.append(jelly)
    cube = link(bpy.data.objects.new("slock", me))
    cube.location = (o_centre, -LOGO_DEPTH - 0.10, 0.5)
    rounding = cube.modifiers.new("bevel", "BEVEL")
    rounding.width, rounding.segments = 0.064, 6
    cube.modifiers.new("normals", "WEIGHTED_NORMAL")

    target = Vector((total / 2, 0, 0.47))

    def aim(ob, at):
        ob.rotation_euler = (target - Vector(at)).to_track_quat("-Z", "Y").to_euler()
        ob.location = at

    cam = link(bpy.data.objects.new("cam", bpy.data.cameras.new("cam")))
    cam.data.lens = 85
    aim(cam, (total / 2, -15.5, 2.5))
    sc.camera = cam
    for name, at, power, size, colour in [("key", (-1.5, -6, 6), 900, 4, (1.0, 0.96, 0.9)),   # warm, high left
                                          ("fill", (8, -7, 1.5), 250, 5, (0.85, 0.92, 1.0)),  # cool, low right
                                          ("rim", (3, 5, 5), 600, 6, (1, 1, 1))]:             # behind, for the edges
        light = bpy.data.lights.new(name, "AREA")
        light.energy, light.size, light.color = power, size, colour
        aim(link(bpy.data.objects.new(name, light)), at)
    sc.world.use_nodes = True  # Blender 4
    sc.world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.02, 0.02, 0.022, 1)

    sc.render.resolution_x, sc.render.resolution_y = 2560, 640
    sc.render.film_transparent = True
    sc.cycles.samples = 32 if QUICK else 256
    sc.cycles.use_denoising = True
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Medium High Contrast"
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.image_settings.color_depth = "8"
    sc.render.filepath = os.path.join(ROOT, "textures", "logo.png")
    bpy.ops.render.render(write_still=True)
    print("logo", sc.render.filepath)


# ------------------------------------------------------------------------------------------------- the Santa hat

HAT_BRIM = 0.30                  # the fur band's radius (Slock is 1 across)
HAT_TALL = 0.95                  # the cloth, from its band to its bobble


def fluff(ob, amount, size, seed):
    """Push a mesh's vertices in and out along their normals in lumps about `size` across, for fur."""
    from mathutils import noise
    me = ob.data
    lumps = [noise.noise(v.co / size + Vector((seed, 0, 0))) + 0.5 * noise.noise(v.co / size * 2.3 + Vector((0, seed, 0)))
             for v in me.vertices]
    pushes = [v.normal * amount * n for v, n in zip(me.vertices, lumps)]
    for v, push in zip(me.vertices, pushes):
        v.co += push


def build_hat():
    """A felt cone standing straight up, a fur band and a bobble, all in the hat's own space: santa_hat.gdshader folds it
    over, whichever way the wind blows."""
    reset()
    felt = material("felt", srgb(0.78, 0.04, 0.08), rough=0.9)
    fur = material("fur", srgb(0.95, 0.96, 1.0), rough=1.0)
    verts, faces, rings, around = [], [], 32, 36
    for i in range(rings + 1):
        t = i / rings
        radius = (HAT_BRIM - 0.01) * (1 - t) ** 0.82 + 0.03
        radius *= 1 + 0.05 * math.sin(t * 19.0) * math.sin(math.pi * t)  # creases, where it folds over
        for k in range(around):
            angle = 2 * math.pi * k / around
            verts.append(Vector((radius * math.cos(angle), radius * math.sin(angle), 0.04 + t * HAT_TALL)))
    for i in range(rings):
        for k in range(around):
            k1 = (k + 1) % around
            faces.append((i * around + k, i * around + k1, (i + 1) * around + k1, (i + 1) * around + k))
    cloth = mesh_object("hat_felt", verts, faces, material=felt, smooth=True)
    band = torus("hat_band", HAT_BRIM, 0.075, material=fur, location=(0, 0, 0.055), segments=72, sides=18)
    bobble = uv_sphere("hat_bobble", 0.1, material=fur, location=(0, 0, 0.04 + HAT_TALL + 0.03), segments=36, rings=20)
    fluff(band, 0.035, 0.05, 3.0)
    fluff(bobble, 0.03, 0.045, 7.0)
    bpy.context.view_layer.update()
    for ob in (band, bobble):
        ob.data.transform(ob.matrix_world)
        ob.matrix_world.identity()
    objects = [cloth, band, bobble]
    export_glb(os.path.join(MODELS, "santa_hat.glb"), objects, tangents=False)
    if PREVIEW:
        preview("santa_hat", objects)


def main():
    def wanted(*parts):
        return ONLY is None or any(p in ONLY for p in parts)
    if wanted("kit"):
        build_kit()
    for name, (build, options) in TEXTURE_SETS.items():
        if wanted("textures", name):
            bake_set(name, build, **options)
    for name in PICKUPS:
        if wanted("pickups", name):
            build_pickup(name)
    if wanted("intro"):
        build_logo_model()
        build_controller()
    if wanted("logo"):
        build_logo()
    if wanted("hat"):
        build_hat()


main()
if not bpy.app.binary_path:
    # Run as Blender's Python module rather than in Blender: skip the interpreter's shutdown, which crashes after a
    # glTF export in some versions (4.2). Everything is written by now.
    sys.stdout.flush()
    os._exit(0)
