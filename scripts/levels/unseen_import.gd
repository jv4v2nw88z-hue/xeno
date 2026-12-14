@tool
extends EditorScenePostImport
## Import script for level art made in Blender (tools/blender/xeno_export.py). Set it on a .glb in
## the Import dock (Import Script) and reimport: every mesh goes on render layer 2 ("unseen") only
## and every collider Godot built from a -col / -colonly / -convcolonly name goes on physics layer 1,
## so imported art keeps the rule in docs/decisions.md ("Unscanned geometry is never drawn").


func _post_import(scene: Node) -> Object:
	LevelRules.apply_layer_rules(scene)
	return scene
