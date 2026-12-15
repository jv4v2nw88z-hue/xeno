"""Builds Xeno's character, weapon and scanner models in Blender and exports one GLB per model.

Run headless (Blender 5.3, or the `bpy` 5.3.1 package from PyPI):
    blender --background --python tools/blender/build_character_models.py -- --out /tmp/xeno_models
    python3 tools/blender/build_character_models.py --out /tmp/xeno_models        (with bpy installed)
Add --render to also write a PNG preview of each model next to its GLB (for checking by eye).
Then tools/build_models.sh turns the GLBs into text scenes under assets/models/ (no Git LFS).

Every model is built from code, so it is ours (no third-party licence). Low-poly, flat shaded.

Conventions (docs/11-asset-pipeline.md): 1 unit = 1 m, Z up, the model faces +Y (Godot -Z), origin
between the feet (characters) or at the right-hand grip (weapons, devices).

Characters are rigid-part puppets, posed and animated in Godot (scripts/models/character_rig.gd):
  Hips > Torso > Head, ArmUpperL/R > ArmLowerL/R (the hand is part of the forearm) > Grip marker,
  Hips > LegUpperL/R > LegLowerL/R. Every limb hangs along -Z from its joint (Godot -Y).
Weapons: the body, a separate Mag (and Pump for the shotgun), markers Muzzle, GripR, GripL, Flash
  (muzzle flash, hidden by the game until a shot). Devices: the body, Spinner (turns on a pulse), Grip.
Materials named emit_* are drawn unshaded by the game (lenses, screens, flashes).
"""

import argparse
import math
import os
import sys

import bpy  # first: with the bpy package, bmesh and mathutils only exist once bpy is loaded
import bmesh
from mathutils import Matrix, Vector

# ---------------------------------------------------------------- materials

PALETTE = {
	# name: (sRGB hex, metallic, roughness)
	"steel_dark": ("2b2f33", 0.7, 0.55),
	"steel": ("6b7178", 0.8, 0.4),
	"gunmetal": ("3a3d40", 0.6, 0.45),
	"polymer": ("1e2023", 0.0, 0.7),
	"hazard_yellow": ("d9a21b", 0.3, 0.5),
	"hazard_orange": ("e0611a", 0.1, 0.6),
	"hivis": ("f0701e", 0.0, 0.7),
	"hivis_strip": ("d8d8c8", 0.4, 0.3),
	"white_plastic": ("d6d3c8", 0.0, 0.5),
	"navy": ("1f2a3d", 0.0, 0.85),
	"navy_dark": ("141b27", 0.0, 0.9),
	"olive": ("3f4630", 0.0, 0.85),
	"leather": ("3a2a1e", 0.0, 0.8),
	"skin_a": ("8a5a3c", 0.0, 0.6),
	"skin_b": ("c49a7c", 0.0, 0.6),
	"skin_pale": ("cfc4bc", 0.0, 0.6),
	"hair_dark": ("1b1612", 0.0, 0.9),
	"gown": ("9aa6a6", 0.0, 0.9),
	"gown_dark": ("6d7878", 0.0, 0.9),
	"rust": ("6e3b22", 0.2, 0.8),
	"copper": ("b06a3a", 0.9, 0.35),
	"brass": ("b08d3a", 0.9, 0.35),
	"wood": ("5b3d24", 0.0, 0.75),
	"rubber": ("151515", 0.0, 0.9),
	"blood_dry": ("3a0f0c", 0.0, 0.7),
	"emit_cyan": ("38f2d0", 0.0, 0.5),
	"emit_orange": ("ff7a1a", 0.0, 0.5),
	"emit_green": ("4dff7a", 0.0, 0.5),
	"emit_red": ("ff3326", 0.0, 0.5),
	"emit_amber": ("ffb21f", 0.0, 0.5),
	"emit_blue": ("8fd6ff", 0.0, 0.5),
	"emit_flash": ("fff1b8", 0.0, 0.5),
	# WARDEN-7's M16-style rifle (Brian, Dec 15, 2026: "cel shaded, grey M16 style colouring"): three
	# flat greys, no metal (the world has no reflections, so metal reads black) and no texture, so the
	# game's cel shading (ToonStyle) gives the bands and the ink outline.
	"m16_grey": ("7a8086", 0.0, 0.55),
	"m16_grey_dark": ("4a4f55", 0.0, 0.7),
	"m16_black": ("26292d", 0.0, 0.6),
}


def srgb_to_linear(c: float) -> float:
	return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_rgb(h: str) -> tuple:
	return tuple(srgb_to_linear(int(h[i:i + 2], 16) / 255.0) for i in (0, 2, 4))


_materials: dict = {}


def mat(name: str) -> bpy.types.Material:
	if name in _materials:
		return _materials[name]
	h, metal, rough = PALETTE[name]
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	bsdf = m.node_tree.nodes.get("Principled BSDF")
	rgb = hex_rgb(h)
	bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
	bsdf.inputs["Metallic"].default_value = metal
	bsdf.inputs["Roughness"].default_value = rough
	if name.startswith("emit_"):
		bsdf.inputs["Emission Color"].default_value = (*rgb, 1.0)
		bsdf.inputs["Emission Strength"].default_value = 2.0
	m.diffuse_color = (*rgb, 1.0)
	_materials[name] = m
	return m


# ---------------------------------------------------------------- mesh building


class Part:
	"""One object's mesh, built from primitives in the object's own space."""

	def __init__(self) -> None:
		self.bm = bmesh.new()
		self.mats: list = []

	def _mat_index(self, name: str) -> int:
		if name not in self.mats:
			self.mats.append(name)
		return self.mats.index(name)

	def _tag(self, geom: list, material: str) -> None:
		idx = self._mat_index(material)
		for f in geom:
			if isinstance(f, bmesh.types.BMFace):
				f.material_index = idx

	def box(self, size, center, material, bevel: float = 0.0, rot=(0.0, 0.0, 0.0), taper: float = 1.0):
		"""A box of size (x, y, z) at center; rot in degrees (XYZ); taper scales the top face in x/y."""
		m = Matrix.Translation(Vector(center)) @ _euler(rot) @ Matrix.Diagonal((*size, 1.0))
		res = bmesh.ops.create_cube(self.bm, size=1.0, matrix=m)
		verts = res["verts"]
		if taper != 1.0:
			top = max(v.co.z for v in verts)
			c = Vector(center)
			for v in verts:
				if abs(v.co.z - top) < 1e-5:
					v.co.x = c.x + (v.co.x - c.x) * taper
					v.co.y = c.y + (v.co.y - c.y) * taper
		faces = list({f for v in verts for f in v.link_faces})
		self._tag(faces, material)
		if bevel > 0.0:
			edges = list({e for v in verts for e in v.link_edges})
			out = bmesh.ops.bevel(self.bm, geom=edges + verts, offset=bevel, segments=1, affect="EDGES", profile=0.5)
			self._tag(out.get("faces", []), material)
		return self

	def cyl(self, radius, depth, center, material, axis: str = "z", segments: int = 8, radius2=None, rot=None):
		"""A cylinder (or a cone if radius2 is given) along axis, centred on center."""
		r2 = radius if radius2 is None else radius2
		base = {"z": Matrix.Identity(4), "y": Matrix.Rotation(math.radians(-90), 4, "X"), "x": Matrix.Rotation(math.radians(90), 4, "Y")}[axis]
		extra = _euler(rot) if rot else Matrix.Identity(4)
		m = Matrix.Translation(Vector(center)) @ extra @ base
		res = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=segments, radius1=radius, radius2=r2, depth=depth, matrix=m)
		faces = list({f for v in res["verts"] for f in v.link_faces})
		self._tag(faces, material)
		return self

	def sphere(self, radius, center, material, segments: int = 8, rings: int = 5, scale=(1.0, 1.0, 1.0)):
		m = Matrix.Translation(Vector(center)) @ Matrix.Diagonal((*scale, 1.0))
		res = bmesh.ops.create_uvsphere(self.bm, u_segments=segments, v_segments=rings, radius=radius, matrix=m)
		faces = list({f for v in res["verts"] for f in v.link_faces})
		self._tag(faces, material)
		return self

	def finish(self, name: str, parent=None, location=(0.0, 0.0, 0.0), collection=None):
		mesh = bpy.data.meshes.new(name)
		bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces[:])
		self.bm.to_mesh(mesh)
		self.bm.free()
		for m in self.mats:
			mesh.materials.append(mat(m))
		for poly in mesh.polygons:
			poly.use_smooth = False
		obj = bpy.data.objects.new(name, mesh)
		(collection or bpy.context.scene.collection).objects.link(obj)
		obj.parent = parent
		obj.location = location
		return obj


def _euler(rot) -> Matrix:
	if rot is None:
		return Matrix.Identity(4)
	rx, ry, rz = (math.radians(a) for a in rot)
	return (Matrix.Rotation(rz, 4, "Z") @ Matrix.Rotation(ry, 4, "Y") @ Matrix.Rotation(rx, 4, "X"))


def marker(name: str, parent, location) -> bpy.types.Object:
	obj = bpy.data.objects.new(name, None)
	bpy.context.scene.collection.objects.link(obj)
	obj.empty_display_size = 0.05
	obj.parent = parent
	obj.location = location
	return obj


def reset_scene() -> None:
	bpy.ops.wm.read_factory_settings(use_empty=True)
	_materials.clear()
	scene = bpy.context.scene
	scene.unit_settings.system = "METRIC"
	scene.unit_settings.scale_length = 1.0


# ---------------------------------------------------------------- humanoid rig


class Body:
	"""Joint layout for a humanoid. All numbers in metres; s scales the whole body."""

	def __init__(self, s=1.0, hip_h=0.95, torso_h=0.5, shoulder_w=0.2, upper_arm=0.3, lower_arm=0.33,
			upper_leg=0.45, lower_leg=0.47, hip_w=0.1, neck=0.52):
		self.s = s
		self.hip_h = hip_h * s
		self.torso_h = torso_h * s
		self.shoulder_w = shoulder_w * s
		self.upper_arm = upper_arm * s
		self.lower_arm = lower_arm * s
		self.upper_leg = upper_leg * s
		self.lower_leg = lower_leg * s
		self.hip_w = hip_w * s
		self.neck = neck * s


def build_skeleton(body: Body, parts: dict) -> dict:
	"""Makes the part objects from Part builders in `parts` (name -> Part); returns name -> object."""
	o = {}
	o["Hips"] = parts["Hips"].finish("Hips", None, (0, 0, body.hip_h))
	o["Torso"] = parts["Torso"].finish("Torso", o["Hips"], (0, 0, 0.05 * body.s))
	o["Head"] = parts["Head"].finish("Head", o["Torso"], (0, 0, body.neck))
	for side, sx in (("L", -1.0), ("R", 1.0)):
		up = parts["ArmUpper" + side].finish("ArmUpper" + side, o["Torso"], (sx * body.shoulder_w, 0, body.torso_h * 0.9))
		lo = parts["ArmLower" + side].finish("ArmLower" + side, up, (0, 0, -body.upper_arm))
		marker("Grip" + side, lo, (0, 0, -body.lower_arm))
		o["ArmUpper" + side] = up
		o["ArmLower" + side] = lo
		lu = parts["LegUpper" + side].finish("LegUpper" + side, o["Hips"], (sx * body.hip_w, 0, -0.03 * body.s))
		ll = parts["LegLower" + side].finish("LegLower" + side, lu, (0, 0, -body.upper_leg))
		o["LegUpper" + side] = lu
		o["LegLower" + side] = ll
	return o


def tapered(part: Part, length, top, bot, material, bevel=0.01, offset=(0.0, 0.0)):
	"""A segment from z=0 to z=-length (a negative length builds upwards) whose cross-section goes
	from top (x, y) at z=0 to bot (x, y) at the far end."""
	bm = part.bm
	ox, oy = offset
	m = Matrix.Translation(Vector((ox, oy, -length / 2))) @ Matrix.Diagonal((1.0, 1.0, length, 1.0))
	res = bmesh.ops.create_cube(bm, size=1.0, matrix=m)
	for v in res["verts"]:
		w = top if abs(v.co.z) < abs(length) / 2 else bot
		v.co.x = ox + (0.5 if v.co.x > ox else -0.5) * w[0]
		v.co.y = oy + (0.5 if v.co.y > oy else -0.5) * w[1]
	faces = list({f for v in res["verts"] for f in v.link_faces})
	part._tag(faces, material)
	if bevel > 0.0:
		edges = list({e for v in res["verts"] for e in v.link_edges})
		out = bmesh.ops.bevel(bm, geom=edges + res["verts"], offset=bevel, segments=1, affect="EDGES", profile=0.5)
		part._tag(out.get("faces", []), material)
	return part


def human_parts(body: Body, look: dict) -> dict:
	"""Plain humanoid parts in the look's materials; characters add their own details after."""
	s = body.s
	p = {k: Part() for k in ("Hips", "Torso", "Head", "ArmUpperL", "ArmUpperR", "ArmLowerL", "ArmLowerR",
		"LegUpperL", "LegUpperR", "LegLowerL", "LegLowerR")}
	# Hips: a belt block.
	p["Hips"].box((0.34 * s, 0.2 * s, 0.16 * s), (0, 0, 0), look["pants"], bevel=0.02 * s)
	p["Hips"].box((0.36 * s, 0.22 * s, 0.05 * s), (0, 0, 0.06 * s), look.get("belt", "leather"), bevel=0.01 * s)
	# Torso: chest wider at the top.
	tapered(p["Torso"], -body.torso_h, (0.32 * s, 0.2 * s), (0.4 * s, 0.24 * s), look["shirt"], bevel=0.025 * s)
	# (negative length builds upwards: from z=0 to z=torso_h)
	p["Torso"].box((0.14 * s, 0.12 * s, 0.08 * s), (0, 0, body.torso_h + 0.03 * s), look["skin"], bevel=0.01 * s)
	# Head
	p["Head"].box((0.2 * s, 0.22 * s, 0.24 * s), (0, 0.01 * s, 0.13 * s), look["skin"], bevel=0.04 * s)
	p["Head"].box((0.12 * s, 0.03 * s, 0.03 * s), (0, 0.115 * s, 0.15 * s), "polymer", bevel=0.005 * s)  # brow/eyes line
	# Arms
	for side in ("L", "R"):
		tapered(p["ArmUpper" + side], body.upper_arm, (0.12 * s, 0.12 * s), (0.1 * s, 0.1 * s), look["sleeve"], bevel=0.015 * s)
		tapered(p["ArmLower" + side], body.lower_arm - 0.08 * s, (0.095 * s, 0.095 * s), (0.075 * s, 0.075 * s), look.get("forearm", look["sleeve"]), bevel=0.012 * s)
		# hand: a fist block around the grip point
		p["ArmLower" + side].box((0.08 * s, 0.1 * s, 0.1 * s), (0, 0.01 * s, -body.lower_arm + 0.02 * s), look.get("hands", look["skin"]), bevel=0.015 * s)
		tapered(p["LegUpper" + side], body.upper_leg, (0.16 * s, 0.17 * s), (0.12 * s, 0.13 * s), look["pants"], bevel=0.02 * s)
		tapered(p["LegLower" + side], body.lower_leg - 0.08 * s, (0.12 * s, 0.13 * s), (0.1 * s, 0.11 * s), look["pants"], bevel=0.015 * s)
		# boot
		p["LegLower" + side].box((0.12 * s, 0.24 * s, 0.1 * s), (0, 0.04 * s, -body.lower_leg + 0.05 * s), look["boots"], bevel=0.02 * s)
	return p


# ---------------------------------------------------------------- characters


def build_warden_7() -> None:
	"""WARDEN-7: the robot starter. Heavy industrial frame, yellow hazard plates, orange running lights, a lidar puck on the head."""
	b = Body(s=1.12, torso_h=0.5, shoulder_w=0.25)
	s = b.s
	look = {"pants": "steel_dark", "shirt": "hazard_yellow", "skin": "steel", "sleeve": "steel_dark", "forearm": "hazard_yellow",
		"hands": "gunmetal", "boots": "gunmetal", "belt": "steel"}
	p = {k: Part() for k in ("Hips", "Torso", "Head", "ArmUpperL", "ArmUpperR", "ArmLowerL", "ArmLowerR",
		"LegUpperL", "LegUpperR", "LegLowerL", "LegLowerR")}
	# Hips: a pelvis block and hip actuators.
	p["Hips"].box((0.38 * s, 0.22 * s, 0.16 * s), (0, 0, 0), "steel_dark", bevel=0.02)
	p["Hips"].cyl(0.06 * s, 0.44 * s, (0, 0, -0.03 * s), "steel", axis="x", segments=8)
	# Torso: a boxy chassis with a hazard chest plate, a vent grille and a back power pack.
	tapered(p["Torso"], -b.torso_h, (0.3 * s, 0.22 * s), (0.46 * s, 0.3 * s), "steel_dark", bevel=0.03)
	p["Torso"].box((0.4 * s, 0.06 * s, 0.3 * s), (0, 0.15 * s, b.torso_h * 0.62), "hazard_yellow", bevel=0.02, taper=0.92)
	for i in range(3):
		p["Torso"].box((0.22 * s, 0.02 * s, 0.025 * s), (0, 0.185 * s, b.torso_h * (0.48 + 0.07 * i)), "polymer")
	p["Torso"].box((0.34 * s, 0.18 * s, 0.36 * s), (0, -0.2 * s, b.torso_h * 0.55), "gunmetal", bevel=0.03)
	p["Torso"].cyl(0.05 * s, 0.3 * s, (0.1 * s, -0.3 * s, b.torso_h * 0.55), "hazard_orange", axis="z", segments=8)
	p["Torso"].cyl(0.05 * s, 0.3 * s, (-0.1 * s, -0.3 * s, b.torso_h * 0.55), "hazard_orange", axis="z", segments=8)
	p["Torso"].box((0.06 * s, 0.02 * s, 0.06 * s), (0.13 * s, 0.185 * s, b.torso_h * 0.8), "emit_orange")
	# shoulder pauldrons
	for sx in (-1, 1):
		p["Torso"].box((0.16 * s, 0.24 * s, 0.1 * s), (sx * 0.28 * s, 0, b.torso_h * 0.95), "hazard_yellow", bevel=0.03, taper=0.8)
	p["Torso"].cyl(0.06 * s, 0.1 * s, (0, 0, b.torso_h + 0.04 * s), "steel", axis="z", segments=8)  # neck
	# Head: a visor block with a single cyan lens strip; the lidar puck is a separate child (Spinner).
	p["Head"].box((0.24 * s, 0.24 * s, 0.18 * s), (0, 0.01 * s, 0.1 * s), "steel", bevel=0.03)
	p["Head"].box((0.2 * s, 0.03 * s, 0.05 * s), (0, 0.13 * s, 0.11 * s), "polymer", bevel=0.005)
	p["Head"].box((0.16 * s, 0.02 * s, 0.022 * s), (0, 0.145 * s, 0.11 * s), "emit_orange")
	p["Head"].box((0.04 * s, 0.1 * s, 0.1 * s), (0.13 * s, 0, 0.1 * s), "hazard_yellow", bevel=0.01)
	p["Head"].box((0.04 * s, 0.1 * s, 0.1 * s), (-0.13 * s, 0, 0.1 * s), "hazard_yellow", bevel=0.01)
	p["Head"].cyl(0.05 * s, 0.03 * s, (0, 0, 0.205 * s), "steel_dark", axis="z", segments=10)
	for side in ("L", "R"):
		tapered(p["ArmUpper" + side], b.upper_arm, (0.13 * s, 0.13 * s), (0.11 * s, 0.11 * s), "steel_dark", bevel=0.015)
		p["ArmUpper" + side].cyl(0.06 * s, 0.14 * s, (0, 0, -b.upper_arm), "steel", axis="x", segments=8)  # elbow
		tapered(p["ArmLower" + side], b.lower_arm - 0.09 * s, (0.13 * s, 0.13 * s), (0.11 * s, 0.11 * s), "hazard_yellow", bevel=0.02)
		p["ArmLower" + side].box((0.1 * s, 0.11 * s, 0.11 * s), (0, 0.01 * s, -b.lower_arm + 0.02 * s), "gunmetal", bevel=0.02)
		tapered(p["LegUpper" + side], b.upper_leg, (0.17 * s, 0.18 * s), (0.14 * s, 0.15 * s), "steel_dark", bevel=0.02)
		p["LegUpper" + side].cyl(0.075 * s, 0.17 * s, (0, 0, -b.upper_leg), "steel", axis="x", segments=8)  # knee
		tapered(p["LegLower" + side], b.lower_leg - 0.1 * s, (0.15 * s, 0.17 * s), (0.13 * s, 0.14 * s), "hazard_yellow", bevel=0.02)
		p["LegLower" + side].box((0.16 * s, 0.28 * s, 0.1 * s), (0, 0.05 * s, -b.lower_leg + 0.05 * s), "gunmetal", bevel=0.025)
	o = build_skeleton(b, p)
	# Built-in lidar: a puck on top of the head that turns.
	puck = Part()
	puck.cyl(0.075 * s, 0.05 * s, (0, 0, 0.025 * s), "gunmetal", axis="z", segments=12)
	puck.box((0.05 * s, 0.03 * s, 0.025 * s), (0, 0.065 * s, 0.03 * s), "emit_orange")
	puck.finish("Spinner", o["Head"], (0, 0, 0.22 * s))


def build_ines_varga() -> None:
	"""Ines Varga: survey engineer. Hard hat, hi-vis vest, a survey backpack with a mast."""
	b = Body(s=0.95)
	s = b.s
	look = {"pants": "olive", "shirt": "navy", "skin": "skin_b", "sleeve": "navy", "boots": "leather", "hands": "polymer"}
	p = human_parts(b, look)
	# Hi-vis vest with reflective strips.
	tapered(p["Torso"], -b.torso_h * 0.92, (0.34 * s, 0.22 * s), (0.42 * s, 0.26 * s), "hivis", bevel=0.02)
	for z in (0.22, 0.34):
		p["Torso"].box((0.43 * s, 0.27 * s, 0.03 * s), (0, 0, b.torso_h * (z + 0.3)), "hivis_strip")
	# Backpack and a short survey mast with a prism.
	p["Torso"].box((0.3 * s, 0.14 * s, 0.34 * s), (0, -0.19 * s, b.torso_h * 0.6), "gunmetal", bevel=0.025)
	p["Torso"].box((0.26 * s, 0.03 * s, 0.1 * s), (0, -0.27 * s, b.torso_h * 0.5), "hazard_orange", bevel=0.01)
	p["Torso"].cyl(0.012 * s, 0.5 * s, (0.1 * s, -0.22 * s, b.torso_h + 0.12 * s), "steel", axis="z", segments=6)
	p["Torso"].box((0.04 * s, 0.04 * s, 0.04 * s), (0.1 * s, -0.22 * s, b.torso_h + 0.38 * s), "emit_amber", rot=(45, 0, 45))
	# Hard hat with a brim and a headlamp.
	p["Head"].box((0.24 * s, 0.26 * s, 0.1 * s), (0, 0.01 * s, 0.27 * s), "white_plastic", bevel=0.04, taper=0.85)
	p["Head"].box((0.28 * s, 0.32 * s, 0.02 * s), (0, 0.02 * s, 0.225 * s), "white_plastic", bevel=0.008)
	p["Head"].box((0.05 * s, 0.03 * s, 0.035 * s), (0, 0.16 * s, 0.25 * s), "emit_amber")
	p["Head"].box((0.18 * s, 0.06 * s, 0.1 * s), (0, -0.09 * s, 0.12 * s), "hair_dark", bevel=0.02)  # tied hair
	# Knee pads and tool belt pouches.
	for side, sx in (("L", -1), ("R", 1)):
		p["LegLower" + side].box((0.12 * s, 0.05 * s, 0.1 * s), (0, 0.07 * s, -0.04 * s), "polymer", bevel=0.015)
		p["Hips"].box((0.08 * s, 0.08 * s, 0.1 * s), (sx * 0.17 * s, 0.04 * s, -0.02 * s), "leather", bevel=0.01)
	build_skeleton(b, p)


def build_okafor(posed_body: bool = False) -> None:
	"""Sgt. Okafor: security officer. Navy uniform, armour vest, cap, a motion tracker on the left wrist.
	posed_body: his body as Ines finds it (lying on its back, one knee up, head turned), for the dog-tags spot."""
	b = Body(s=1.03, shoulder_w=0.21)
	s = b.s
	look = {"pants": "navy_dark", "shirt": "navy", "skin": "skin_a", "sleeve": "navy", "boots": "polymer", "hands": "polymer", "belt": "polymer"}
	p = human_parts(b, look)
	# Armour vest with plate, pouches and a SECURITY patch strip.
	tapered(p["Torso"], -b.torso_h * 0.9, (0.36 * s, 0.24 * s), (0.44 * s, 0.29 * s), "polymer", bevel=0.025)
	p["Torso"].box((0.3 * s, 0.05 * s, 0.24 * s), (0, 0.15 * s, b.torso_h * 0.6), "navy_dark", bevel=0.02)
	for x in (-0.1, 0.0, 0.1):
		p["Torso"].box((0.08 * s, 0.05 * s, 0.09 * s), (x * s, 0.18 * s, b.torso_h * 0.35), "polymer", bevel=0.01)
	p["Torso"].box((0.28 * s, 0.02 * s, 0.04 * s), (0, -0.155 * s, b.torso_h * 0.72), "hivis_strip")
	p["Torso"].box((0.05 * s, 0.02 * s, 0.07 * s), (-0.12 * s, 0.18 * s, b.torso_h * 0.78), "emit_red")  # radio light
	# Cap with a peak.
	p["Head"].box((0.22 * s, 0.24 * s, 0.07 * s), (0, 0.0, 0.27 * s), "navy_dark", bevel=0.03, taper=0.9)
	p["Head"].box((0.18 * s, 0.1 * s, 0.015 * s), (0, 0.15 * s, 0.24 * s), "navy_dark", bevel=0.005)
	# Motion tracker on the left forearm: a box with a green screen.
	p["ArmLowerL"].box((0.1 * s, 0.13 * s, 0.05 * s), (-0.05 * s, 0.0, -0.13 * s), "gunmetal", bevel=0.01, rot=(0, 90, 0))
	p["ArmLowerL"].box((0.005 * s, 0.09 * s, 0.07 * s), (-0.078 * s, 0.0, -0.13 * s), "emit_green")
	# Holster and knee pads.
	p["Hips"].box((0.06 * s, 0.1 * s, 0.16 * s), (0.2 * s, 0.0, -0.07 * s), "polymer", bevel=0.01)
	for side in ("L", "R"):
		p["LegLower" + side].box((0.12 * s, 0.05 * s, 0.1 * s), (0, 0.07 * s, -0.04 * s), "polymer", bevel=0.015)
	o = build_skeleton(b, p)
	# Dog tags on his chest (still there: Ines finds a second set beside him).
	tags = Part()
	tags.box((0.03 * s, 0.005 * s, 0.05 * s), (0.0, 0.0, -0.025 * s), "steel", bevel=0.004)
	tags.box((0.03 * s, 0.005 * s, 0.05 * s), (0.012 * s, 0.004 * s, -0.035 * s), "steel", bevel=0.004)
	tags.finish("DogTags", o["Torso"], (0, 0.19 * s, b.torso_h * 0.92))
	if posed_body:
		_pose_body(o, b)


def _pose_body(o: dict, b: Body) -> None:
	"""Lays the Okafor rig out as a body on the floor: on its back, head turned, an arm thrown out."""
	s = b.s
	hips = o["Hips"]
	hips.location = (0, 0, 0.13 * s)
	hips.rotation_euler = (math.radians(-90), 0, math.radians(8))  # on his back, feet towards -Y
	o["Torso"].rotation_euler = (math.radians(6), math.radians(-5), 0)
	o["Head"].rotation_euler = (math.radians(15), 0, math.radians(55))
	o["ArmUpperL"].rotation_euler = (math.radians(-10), math.radians(-80), 0)
	o["ArmLowerL"].rotation_euler = (math.radians(-25), 0, 0)
	o["ArmUpperR"].rotation_euler = (math.radians(20), math.radians(15), 0)
	o["ArmLowerR"].rotation_euler = (math.radians(-80), 0, 0)
	o["LegUpperL"].rotation_euler = (math.radians(55), 0, math.radians(-8))
	o["LegLowerL"].rotation_euler = (math.radians(-95), 0, 0)
	o["LegUpperR"].rotation_euler = (math.radians(2), 0, math.radians(6))
	o["LegLowerR"].rotation_euler = (math.radians(-6), 0, 0)
	# Drop the part markers' meaning: the Grip markers stay, harmless.


def build_subject_9() -> None:
	"""Subject 9: test subject. Thin, shaved head, a stained test gown, restraint cuffs, bare feet, a throat implant."""
	b = Body(s=0.92, shoulder_w=0.18, hip_w=0.09)
	s = b.s
	look = {"pants": "gown_dark", "shirt": "gown", "skin": "skin_pale", "sleeve": "skin_pale", "boots": "skin_pale", "belt": "gown_dark"}
	p = {k: Part() for k in ("Hips", "Torso", "Head", "ArmUpperL", "ArmUpperR", "ArmLowerL", "ArmLowerR",
		"LegUpperL", "LegUpperR", "LegLowerL", "LegLowerR")}
	# Gown: a long tapered smock from the shoulders to the knees.
	p["Hips"].box((0.3 * s, 0.18 * s, 0.16 * s), (0, 0, 0), "gown_dark", bevel=0.02)
	tapered(p["Hips"], 0.34 * s, (0.36 * s, 0.22 * s), (0.42 * s, 0.26 * s), "gown", bevel=0.015, offset=(0, 0))
	tapered(p["Torso"], -b.torso_h, (0.3 * s, 0.19 * s), (0.34 * s, 0.2 * s), "gown", bevel=0.02)
	p["Torso"].box((0.12 * s, 0.02 * s, 0.12 * s), (0.06 * s, 0.105 * s, b.torso_h * 0.6), "blood_dry")
	p["Torso"].box((0.08 * s, 0.02 * s, 0.1 * s), (-0.09 * s, 0.105 * s, b.torso_h * 0.75), "emit_amber")  # ID tag
	p["Torso"].box((0.11 * s, 0.1 * s, 0.09 * s), (0, 0, b.torso_h + 0.035 * s), "skin_pale", bevel=0.01)
	# Throat implant (her echolocation organ).
	p["Torso"].box((0.07 * s, 0.03 * s, 0.04 * s), (0, 0.055 * s, b.torso_h + 0.045 * s), "emit_blue", bevel=0.005)
	# Head: shaved, gaunt; electrode pads at the temples.
	p["Head"].box((0.19 * s, 0.21 * s, 0.24 * s), (0, 0.01 * s, 0.13 * s), "skin_pale", bevel=0.05)
	p["Head"].box((0.12 * s, 0.03 * s, 0.03 * s), (0, 0.11 * s, 0.15 * s), "polymer", bevel=0.005)
	for sx in (-1, 1):
		p["Head"].box((0.02 * s, 0.05 * s, 0.05 * s), (sx * 0.1 * s, 0.03 * s, 0.17 * s), "emit_blue")
	p["Head"].box((0.02 * s, 0.14 * s, 0.01 * s), (0, -0.02 * s, 0.255 * s), "blood_dry")  # surgical scar
	for side in ("L", "R"):
		tapered(p["ArmUpper" + side], b.upper_arm, (0.09 * s, 0.09 * s), (0.075 * s, 0.075 * s), "skin_pale", bevel=0.012)
		p["ArmUpper" + side].box((0.11 * s, 0.11 * s, 0.1 * s), (0, 0, -0.04 * s), "gown", bevel=0.01)  # sleeve
		tapered(p["ArmLower" + side], b.lower_arm - 0.08 * s, (0.075 * s, 0.075 * s), (0.065 * s, 0.065 * s), "skin_pale", bevel=0.01)
		p["ArmLower" + side].box((0.09 * s, 0.09 * s, 0.05 * s), (0, 0, -b.lower_arm + 0.11 * s), "steel", bevel=0.008)  # cuff
		p["ArmLower" + side].box((0.07 * s, 0.09 * s, 0.09 * s), (0, 0.01 * s, -b.lower_arm + 0.02 * s), "skin_pale", bevel=0.015)
		tapered(p["LegUpper" + side], b.upper_leg, (0.12 * s, 0.13 * s), (0.09 * s, 0.1 * s), "skin_pale", bevel=0.015)
		tapered(p["LegLower" + side], b.lower_leg - 0.07 * s, (0.09 * s, 0.1 * s), (0.07 * s, 0.08 * s), "skin_pale", bevel=0.012)
		p["LegLower" + side].box((0.08 * s, 0.07 * s, 0.04 * s), (0, 0, -b.lower_leg + 0.12 * s), "steel", bevel=0.006)  # ankle cuff
		p["LegLower" + side].box((0.09 * s, 0.22 * s, 0.06 * s), (0, 0.05 * s, -b.lower_leg + 0.03 * s), "skin_pale", bevel=0.02)  # bare foot
	build_skeleton(b, p)


# ---------------------------------------------------------------- weapons and devices


def _flash(root, muzzle_y, z, size=1.0) -> None:
	f = Part()
	for ang in (0, 60, 120):
		f.box((0.16 * size, 0.005, 0.03 * size), (0, 0.08 * size, 0), "emit_flash", rot=(0, ang, 0))
		f.box((0.005, 0.2 * size, 0.035 * size), (0, 0.1 * size, 0), "emit_flash", rot=(0, ang, 0))
	f.finish("Flash", root, (0, muzzle_y, z))


def build_assault_rifle() -> None:
	"""WARDEN-7's assault rifle: an M16A2-style rifle, about 1.0 m, in three flat greys.

	Real proportions: fixed A2 stock, carry handle on the upper receiver, round ribbed handguard,
	A-frame front sight, thin barrel with a flash hider, curved 30-round magazine. The right hand's
	grip (GripR) is the origin; the barrel runs along +Y (Godot -Z) at Z = BORE.
	"""
	bore = 0.035
	root = Part()
	# Lower receiver, magazine well, trigger guard, pistol grip (raked back like an M16's).
	root.box((0.04, 0.2, 0.045), (0, 0.035, -0.003), "m16_grey", bevel=0.004)
	root.box((0.044, 0.06, 0.05), (0, 0.085, -0.04), "m16_grey", bevel=0.004)
	root.box((0.008, 0.075, 0.006), (0, 0.03, -0.05), "m16_black")
	root.box((0.006, 0.006, 0.03), (0, 0.065, -0.037), "m16_black")
	root.box((0.032, 0.042, 0.105), (0, -0.012, -0.06), "m16_grey_dark", bevel=0.006, rot=(-22, 0, 0))
	# Upper receiver, forward assist, ejection port cover, charging handle.
	root.box((0.038, 0.25, 0.042), (0, 0.025, bore + 0.004), "m16_grey", bevel=0.004)
	root.cyl(0.008, 0.03, (0.024, 0.04, bore + 0.01), "m16_black", axis="y", segments=6)
	root.box((0.003, 0.07, 0.02), (0.02, 0.06, bore - 0.002), "m16_black")
	root.box((0.02, 0.03, 0.01), (0, -0.105, bore + 0.026), "m16_black")
	# Carry handle with the rear sight (two posts and a rail).
	root.box((0.022, 0.16, 0.014), (0, 0.025, bore + 0.067), "m16_grey", bevel=0.003)
	root.box((0.02, 0.022, 0.04), (0, -0.045, bore + 0.042), "m16_grey")
	root.box((0.02, 0.022, 0.04), (0, 0.095, bore + 0.042), "m16_grey")
	root.box((0.024, 0.03, 0.02), (0, -0.04, bore + 0.083), "m16_black", bevel=0.003)
	# Fixed A2 stock: buffer, a stock that deepens towards the butt, and the butt plate.
	root.box((0.036, 0.04, 0.04), (0, -0.12, bore - 0.004), "m16_grey_dark")
	root.box((0.04, 0.25, 0.05), (0, -0.25, 0.022), "m16_grey_dark", bevel=0.006)
	root.box((0.038, 0.2, 0.05), (0, -0.275, -0.012), "m16_grey_dark", bevel=0.006, rot=(14, 0, 0))
	root.box((0.044, 0.02, 0.125), (0, -0.375, -0.002), "m16_black", bevel=0.004)
	# Delta ring and the round ribbed handguard (two halves, a seam between them).
	root.cyl(0.032, 0.016, (0, 0.158, bore), "m16_black", axis="y", segments=10)
	root.cyl(0.028, 0.29, (0, 0.31, bore), "m16_grey_dark", axis="y", segments=10)
	for i in range(5):
		root.cyl(0.0295, 0.008, (0, 0.2 + 0.055 * i, bore), "m16_black", axis="y", segments=10)
	root.cyl(0.025, 0.012, (0, 0.46, bore), "m16_black", axis="y", segments=10)
	# Barrel, front sight (base, A-frame post, bayonet lug), flash hider.
	root.cyl(0.009, 0.23, (0, 0.575, bore), "m16_black", axis="y", segments=8)
	root.cyl(0.014, 0.03, (0, 0.53, bore), "m16_black", axis="y", segments=8)
	root.box((0.01, 0.022, 0.06), (0, 0.53, bore + 0.035), "m16_black", taper=0.5)
	root.box((0.012, 0.02, 0.018), (0, 0.53, bore - 0.02), "m16_black")
	root.cyl(0.012, 0.045, (0, 0.71, bore), "m16_black", axis="y", segments=6)
	body = root.finish("Body")
	mag = Part()  # curved 30-round magazine, hanging from the well and curving forward
	mag.box((0.026, 0.06, 0.09), (0, 0.0, -0.045), "m16_black", bevel=0.004, rot=(8, 0, 0))
	mag.box((0.026, 0.06, 0.085), (0, 0.022, -0.125), "m16_black", bevel=0.004, rot=(22, 0, 0))
	mag.box((0.03, 0.068, 0.012), (0, 0.04, -0.168), "m16_grey_dark", rot=(22, 0, 0))
	mag.finish("Mag", body, (0, 0.088, -0.06))
	marker("Muzzle", body, (0, 0.735, bore))
	marker("GripR", body, (0, -0.012, -0.055))
	marker("GripL", body, (0, 0.3, bore - 0.03))
	marker("Butt", body, (0, -0.385, 0.0))  # middle of the butt plate: it sits in his shoulder
	_flash(body, 0.735, bore, 1.0)


def build_nail_gun() -> None:
	"""Ines's nail gun: a chunky orange framing nailer with a slanted nail strip and a short nose."""
	root = Part()
	root.box((0.06, 0.26, 0.1), (0, 0.06, 0.04), "hazard_orange", bevel=0.015)  # motor housing
	root.cyl(0.04, 0.1, (0, -0.07, 0.06), "polymer", axis="y", segments=10)  # air cap
	root.box((0.04, 0.12, 0.06), (0, 0.24, 0.0), "steel", bevel=0.008)  # nose
	root.cyl(0.012, 0.06, (0, 0.32, -0.0), "steel_dark", axis="y")  # tip
	root.box((0.04, 0.05, 0.12), (0, -0.0, -0.06), "polymer", bevel=0.012, rot=(-12, 0, 0))  # handle
	root.box((0.065, 0.14, 0.015), (0, 0.06, 0.095), "polymer")  # top strip
	body = root.finish("Body")
	mag = Part()
	mag.box((0.03, 0.2, 0.04), (0, -0.1, 0), "steel", bevel=0.005, rot=(-28, 0, 0))
	mag.box((0.032, 0.2, 0.01), (0, -0.1, 0.02), "brass", rot=(-28, 0, 0))
	mag.finish("Mag", body, (0, 0.24, -0.04))
	marker("Muzzle", body, (0, 0.35, 0.0))
	marker("GripR", body, (0, 0.0, -0.05))
	_flash(body, 0.35, 0.0, 0.5)


def build_pump_shotgun() -> None:
	"""Okafor's pump shotgun: long barrel over a magazine tube, a ribbed pump, wooden stock."""
	root = Part()
	root.box((0.05, 0.22, 0.07), (0, 0.08, 0.03), "gunmetal", bevel=0.008)  # receiver
	root.cyl(0.017, 0.56, (0, 0.47, 0.05), "steel_dark", axis="y", segments=8)  # barrel
	root.cyl(0.014, 0.42, (0, 0.4, 0.015), "steel_dark", axis="y", segments=8)  # mag tube
	root.box((0.04, 0.05, 0.11), (0, -0.04, -0.05), "wood", bevel=0.01, rot=(-20, 0, 0))  # grip
	root.box((0.045, 0.28, 0.08), (0, -0.2, -0.0), "wood", bevel=0.014)  # stock
	root.box((0.05, 0.03, 0.12), (0, -0.34, -0.01), "rubber", bevel=0.01)
	root.box((0.01, 0.02, 0.012), (0, 0.74, 0.07), "emit_amber")  # front bead
	body = root.finish("Body")
	pump = Part()
	pump.box((0.05, 0.14, 0.05), (0, 0, 0), "polymer", bevel=0.01)
	for i in range(4):
		pump.box((0.054, 0.012, 0.054), (0, -0.05 + 0.033 * i, 0), "rubber")
	pump.finish("Pump", body, (0, 0.38, 0.015))
	mag = Part()  # a shell he thumbs in on reloads
	mag.cyl(0.012, 0.06, (0, 0, 0), "hazard_orange", axis="y", segments=6)
	mag.cyl(0.0125, 0.012, (0, -0.03, 0), "brass", axis="y", segments=6)
	mag.finish("Mag", body, (0, 0.13, -0.02))
	marker("Muzzle", body, (0, 0.76, 0.05))
	marker("GripR", body, (0, -0.04, -0.05))
	marker("GripL", body, (0, 0.38, 0.0))
	_flash(body, 0.76, 0.05, 1.3)


def build_bolt_pistol() -> None:
	"""Subject 9's improvised bolt pistol: a pipe barrel on a bent frame, coils and tape, a glowing cell."""
	root = Part()
	root.box((0.035, 0.18, 0.05), (0, 0.06, 0.03), "rust", bevel=0.006)  # frame
	root.cyl(0.018, 0.22, (0, 0.18, 0.05), "steel", axis="y", segments=7)  # pipe barrel
	for i in range(4):
		root.cyl(0.024, 0.012, (0, 0.11 + 0.035 * i, 0.05), "copper", axis="y", segments=8)  # coils
	root.box((0.04, 0.03, 0.04), (0, 0.17, 0.05), "rubber")  # tape
	root.box((0.035, 0.05, 0.1), (0, -0.0, -0.04), "wood", bevel=0.008, rot=(-15, 0, 0))  # grip
	root.box((0.01, 0.04, 0.03), (0.025, 0.05, 0.03), "copper")  # wire
	body = root.finish("Body")
	mag = Part()  # power cell
	mag.box((0.03, 0.05, 0.05), (0, 0, 0), "steel_dark", bevel=0.005)
	mag.box((0.032, 0.035, 0.02), (0, 0, 0.0), "emit_blue")
	mag.finish("Mag", body, (0, 0.04, -0.015))
	marker("Muzzle", body, (0, 0.3, 0.05))
	marker("GripR", body, (0, 0.0, -0.04))
	_flash(body, 0.3, 0.05, 0.6)


def build_lidar_handheld() -> None:
	"""Ines's handheld lidar scanner: a grip, a battery body, a turning sensor head and a little screen."""
	root = Part()
	root.box((0.035, 0.05, 0.1), (0, 0, -0.01), "polymer", bevel=0.01)  # grip (held in the fist)
	root.box((0.07, 0.14, 0.06), (0, 0.04, 0.07), "white_plastic", bevel=0.012)  # body
	root.box((0.05, 0.005, 0.03), (0, -0.031, 0.08), "emit_green")  # rear screen
	root.box((0.072, 0.04, 0.01), (0, 0.04, 0.1), "hazard_orange")
	body = root.finish("Body")
	spin = Part()
	spin.cyl(0.03, 0.04, (0, 0, 0), "gunmetal", axis="z", segments=10)
	spin.box((0.02, 0.02, 0.022), (0, 0.025, 0), "emit_cyan")
	spin.finish("Spinner", body, (0, 0.09, 0.115))
	marker("Muzzle", body, (0, 0.12, 0.115))
	marker("GripR", body, (0, 0.0, -0.01))


# ---------------------------------------------------------------- export and preview

MODELS = {
	"char_warden_7": build_warden_7,
	"char_ines_varga": build_ines_varga,
	"char_okafor": build_okafor,
	"char_okafor_body": lambda: build_okafor(posed_body=True),
	"char_subject_9": build_subject_9,
	"wpn_assault_rifle": build_assault_rifle,
	"wpn_nail_gun": build_nail_gun,
	"wpn_pump_shotgun": build_pump_shotgun,
	"wpn_bolt_pistol": build_bolt_pistol,
	"dev_lidar_handheld": build_lidar_handheld,
}
TRI_BUDGET = {"char_": 10000, "wpn_": 2000, "dev_": 2000}


def triangles() -> int:
	total = 0
	for obj in bpy.context.scene.objects:
		if obj.type == "MESH":
			for poly in obj.data.polygons:
				total += len(poly.vertices) - 2
	return total


def export(path: str) -> None:
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_apply=True,
		export_cameras=False, export_lights=False, export_animations=False, use_selection=False)


def render_preview(path: str, name: str) -> None:
	"""A quick Cycles (CPU) render from a three-quarter view above, like the game camera but closer."""
	scene = bpy.context.scene
	scene.render.engine = "CYCLES"
	scene.cycles.device = "CPU"
	scene.cycles.samples = 24
	scene.render.resolution_x = 480
	scene.render.resolution_y = 480
	world = bpy.data.worlds.new("w")
	world.use_nodes = True
	world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.05, 0.06, 0.07, 1.0)
	scene.world = world
	sun_data = bpy.data.lights.new("sun", "SUN")
	sun_data.energy = 4.0
	sun = bpy.data.objects.new("sun", sun_data)
	sun.rotation_euler = (math.radians(40), math.radians(10), math.radians(30))
	scene.collection.objects.link(sun)
	big = name.startswith("char_")
	cam_data = bpy.data.cameras.new("cam")
	cam_data.type = "ORTHO"
	cam_data.ortho_scale = 2.5 if big else 1.0
	cam = bpy.data.objects.new("cam", cam_data)
	scene.collection.objects.link(cam)
	target = Vector((0, 0.0, 0.95 if big else 0.1 if name.startswith("wpn") else 0.05))
	if name == "char_okafor_body":
		target = Vector((0, -0.6, 0.2))
	cam.location = target + Vector((2.4, 3.2, 2.0))
	cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
	scene.camera = cam
	scene.render.filepath = path
	bpy.ops.render.render(write_still=True)


def main() -> int:
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
	parser = argparse.ArgumentParser()
	parser.add_argument("--out", required=True)
	parser.add_argument("--render", action="store_true")
	parser.add_argument("--only", default="")
	args = parser.parse_args(argv)
	os.makedirs(args.out, exist_ok=True)
	failed = 0
	for name, build in MODELS.items():
		if args.only and name not in args.only.split(","):
			continue
		reset_scene()
		build()
		tris = triangles()
		budget = next(v for k, v in TRI_BUDGET.items() if name.startswith(k))
		status = "ok" if tris <= budget else "OVER BUDGET"
		print("%-22s %5d triangles (budget %d) %s" % (name, tris, budget, status))
		if tris > budget:
			failed += 1
			continue
		export(os.path.join(args.out, name + ".glb"))
		if args.render:
			render_preview(os.path.join(args.out, name + ".png"), name)
	return failed


if __name__ == "__main__":
	sys.exit(main())
