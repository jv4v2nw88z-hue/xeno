# assets/_incoming/

Drop folder for raw Meshy AI downloads (docs/meshy-workflow.md). Everything here except this file and
`.gdignore` is git-ignored, and `.gdignore` makes Godot skip the folder, so raw downloads are never
imported or committed. `tools/meshy/meshy_api.py` downloads into `assets/_incoming/<task_id>/`.

Prepare a drop with `tools/blender/meshy_prepare.py`, check it with `tools/godot/meshy_check.gd`,
then copy the finished, renamed `.glb` into its `assets/models/<kind>/` folder.
