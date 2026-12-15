"""Applies Xeno's import settings to a Meshy GLB that Godot has imported once (docs/meshy-workflow.md).

Usage (from the project root, after `godot --headless --path . --import` made the .import files):
    python -B tools/meshy/apply_import_settings.py assets/models/characters/char_foo.glb [more.glb ...]
        [--category char] [--check]

For each .glb it edits <file>.glb.import:
    nodes/root_scale=1.0, nodes/apply_root_scale=true   1 unit = 1 m, no import scale
    meshes/generate_lods                                per category (data/meshy.json)
    animation/import=true, animation/fps                fps from data/meshy.json blender.fps
    gltf/embedded_image_handling=1                      textures extracted next to the .glb as PNGs
    import_script/path                                  res://scripts/models/meshy_import.gd
and on every extracted texture <base>_*.png.import next to it:
    process/size_limit                                  the category's texture_px (never raised if
                                                        it is already lower), mipmaps on, VRAM
                                                        compressed
Then run `godot --headless --path . --import` again so Godot reimports with them.
--check writes nothing and exits 1 if any file would change (for agents and CI).
Standard library only.
"""
import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CONFIG = ROOT / "data" / "meshy.json"
IMPORT_SCRIPT = "res://scripts/models/meshy_import.gd"
EXTRACT_TEXTURES = "1"
VRAM_COMPRESSED = "2"
PARAMS_HEADER = "[params]"
SIZE_LIMIT_KEY = "process/size_limit"
NO_LIMIT = 0


def load_config(path=CONFIG):
    return json.loads(path.read_text(encoding="utf-8"))


def category_of(glb, categories):
    """The category key from the file-name prefix (char_foo.glb -> char), or None."""
    base = Path(glb).stem
    prefix = base.split("_", 1)[0]
    if prefix.startswith("_") or prefix not in categories or base != base.lower() or "_" not in base:
        return None
    return prefix


def _bool(value):
    return "true" if value else "false"


def scene_params(category, cfg):
    return {
        "nodes/root_scale": "1.0",
        "nodes/apply_root_scale": "true",
        "meshes/generate_lods": _bool(category.get("generate_lods", True)),
        "animation/import": "true",
        "animation/fps": str(int(cfg["blender"]["fps"])),
        "gltf/embedded_image_handling": EXTRACT_TEXTURES,
        "import_script/path": '"%s"' % IMPORT_SCRIPT,
    }


def texture_params(category, current_limit):
    limit = int(category["texture_px"])
    if current_limit not in (None, NO_LIMIT) and current_limit < limit:
        limit = current_limit
    return {
        SIZE_LIMIT_KEY: str(limit),
        "mipmaps/generate": "true",
        "compress/mode": VRAM_COMPRESSED,
    }


def read_param(text, key):
    m = re.search(r"^%s=(.*)$" % re.escape(key), text, re.MULTILINE)
    return m.group(1) if m else None


def set_params(text, params):
    """Returns (new text, list of 'key: old -> new') with params set inside [params]."""
    changes = []
    if PARAMS_HEADER not in text:
        text = text.rstrip("\n") + "\n\n" + PARAMS_HEADER + "\n"
    for key, value in params.items():
        old = read_param(text, key)
        if old == value:
            continue
        line = "%s=%s" % (key, value)
        if old is None:
            head, tail = text.split(PARAMS_HEADER, 1)
            text = head + PARAMS_HEADER + "\n" + line + tail
        else:
            text = re.sub(r"^%s=.*$" % re.escape(key), lambda _m: line, text, count=1, flags=re.MULTILINE)
        changes.append("%s: %s -> %s" % (key, old, value))
    return text, changes


def apply(glb, cfg, category_key=None, write=True):
    """Applies the settings to one .glb and its extracted textures. Returns {file: [changes]}."""
    glb = Path(glb)
    categories = {k: v for k, v in cfg["categories"].items() if not k.startswith("_")}
    key = category_key or category_of(glb, categories)
    if key not in categories:
        raise ValueError("%s: no category; rename it %s_<name>.glb in snake_case or pass --category"
                         % (glb.name, "_/".join(categories)))
    category = categories[key]
    imp = glb.with_name(glb.name + ".import")
    if not imp.exists():
        raise FileNotFoundError("%s is missing: run `godot --headless --path . --import` first" % imp)
    result = {}
    text, changes = set_params(imp.read_text(encoding="utf-8"), scene_params(category, cfg))
    if changes:
        result[str(imp)] = changes
        if write:
            imp.write_text(text, encoding="utf-8", newline="\n")
    for tex_imp in sorted(glb.parent.glob(glob_escape(glb.stem) + "_*.png.import")):
        tex_text = tex_imp.read_text(encoding="utf-8")
        current = read_param(tex_text, SIZE_LIMIT_KEY)
        params = texture_params(category, int(current) if current is not None else None)
        tex_text, changes = set_params(tex_text, params)
        if changes:
            result[str(tex_imp)] = changes
            if write:
                tex_imp.write_text(tex_text, encoding="utf-8", newline="\n")
    return result


def glob_escape(name):
    return re.sub(r"([\[\]*?])", r"[\1]", name)


def main(argv=None):
    p = argparse.ArgumentParser(prog="apply_import_settings.py", description=__doc__.split("\n")[0])
    p.add_argument("glb", nargs="+", help="Meshy .glb files inside the project")
    p.add_argument("--category", help="force a category from data/meshy.json (char, wpn, enemy, prop, dev)")
    p.add_argument("--check", action="store_true", help="write nothing; exit 1 if anything would change")
    opts = p.parse_args(argv)
    cfg = load_config()
    changed = 0
    for glb in opts.glb:
        try:
            result = apply(glb, cfg, opts.category, write=not opts.check)
        except (ValueError, FileNotFoundError) as err:
            print("error: %s" % err, file=sys.stderr)
            return 2
        for file, changes in result.items():
            changed += 1
            print(("would change " if opts.check else "changed ") + file)
            for c in changes:
                print("    " + c)
        if not result:
            print("ok %s" % glb)
    if opts.check and changed:
        return 1
    if changed and not opts.check:
        print("Now reimport: godot --headless --path . --import")
    return 0


if __name__ == "__main__":
    sys.exit(main())
