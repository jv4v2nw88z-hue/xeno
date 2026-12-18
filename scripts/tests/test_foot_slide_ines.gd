extends "res://scripts/tests/test_foot_slide.gd"
## Ines Varga's Mixamo motion (the clips carried onto her rig, docs/mixamo-motion.md) keeps her feet
## planted: same checks as test_foot_slide at her walk and her sprint (data/characters.json), with the
## nail gun in her hand. Her run clips are WARDEN-7's with a shortened leg swing (data/mixamo_retarget.json)
## so her slower sprint is a jog, not slow motion.

const INES_WALK_SLIDE_MAX_MPS: float = 0.45
const INES_SPRINT_SLIDE_MAX_MPS: float = 0.95
## Her sideways and backward sprint clips run a little off the forward ones' pace (the back ones are the
## back-pedal walk), so the average of the eight strays further from her sprint than WARDEN-7's.
const INES_RATE_TOLERANCE: float = 0.15


func _configure() -> void:
	ID = "ines_varga"
	WEAPON = "nail_gun"
	WALK_SLIDE_MAX_MPS = INES_WALK_SLIDE_MAX_MPS
	SPRINT_SLIDE_MAX_MPS = INES_SPRINT_SLIDE_MAX_MPS
	USE_MEDIAN = true
	RATE_TOLERANCE = INES_RATE_TOLERANCE
