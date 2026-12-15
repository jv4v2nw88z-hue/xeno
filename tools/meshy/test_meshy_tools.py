"""Offline checks for tools/meshy/ (no network, no API key): python -B -m unittest tools/meshy/test_meshy_tools.py
from the project root. Works on copies of the WARDEN-7 Meshy model's .import files in a temp folder."""
import io
import os
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import apply_import_settings as ais  # noqa: E402
import meshy_api  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
CHAR_DIR = ROOT / "assets" / "models" / "characters"
BASE = "char_warden_7_meshy"


class ImportSettingsTest(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        for f in CHAR_DIR.glob(BASE + "*.import"):
            shutil.copy(f, self.tmp / f.name)
        (self.tmp / (BASE + ".glb")).write_bytes(b"")
        self.cfg = ais.load_config()

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def test_category(self):
        cats = self.cfg["categories"]
        self.assertEqual(ais.category_of("char_warden_7_meshy.glb", cats), "char")
        self.assertEqual(ais.category_of("wpn_rifle.glb", cats), "wpn")
        self.assertIsNone(ais.category_of("Meshy_AI_Warden_7.glb", cats))
        self.assertIsNone(ais.category_of("_doc_x.glb", cats))

    def test_apply_then_clean(self):
        glb = self.tmp / (BASE + ".glb")
        before = {t.name: ais.read_param(t.read_text(encoding="utf-8"), ais.SIZE_LIMIT_KEY)
                  for t in self.tmp.glob(BASE + "_Image_*.png.import")}
        changes = ais.apply(glb, self.cfg)
        scene = (self.tmp / (BASE + ".glb.import")).read_text(encoding="utf-8")
        self.assertIn('import_script/path="res://scripts/models/meshy_import.gd"', scene)
        self.assertIn("nodes/root_scale=1.0", scene)
        self.assertIn("gltf/embedded_image_handling=1", scene)
        self.assertEqual(scene.count("import_script/path="), 1)
        px = self.cfg["categories"]["char"]["texture_px"]
        for tex in self.tmp.glob(BASE + "_Image_*.png.import"):
            # A limit already lower than the category's (WARDEN-7's 1024) is kept, never raised.
            old = int(before[tex.name] or 0)
            want = min(px, old) if old else px
            self.assertIn("process/size_limit=%d" % want, tex.read_text(encoding="utf-8"))
        self.assertTrue(any(k.endswith(BASE + ".glb.import") for k in changes))
        self.assertEqual(ais.apply(glb, self.cfg), {}, "a second run changes nothing")

    def test_never_raises_a_lower_limit(self):
        tex = next(self.tmp.glob(BASE + "_Image_*.png.import"))
        text = tex.read_text(encoding="utf-8").replace("process/size_limit=1024", "process/size_limit=512")
        tex.write_text(text, encoding="utf-8")
        ais.apply(self.tmp / (BASE + ".glb"), self.cfg)
        self.assertIn("process/size_limit=512", tex.read_text(encoding="utf-8"))

    def test_check_mode_writes_nothing(self):
        before = (self.tmp / (BASE + ".glb.import")).read_text(encoding="utf-8")
        result = ais.apply(self.tmp / (BASE + ".glb"), self.cfg, write=False)
        self.assertTrue(result)
        self.assertEqual(before, (self.tmp / (BASE + ".glb.import")).read_text(encoding="utf-8"))

    def test_unnamed_file_is_refused(self):
        with self.assertRaises(ValueError):
            ais.apply(self.tmp / "Meshy_AI_thing.glb", self.cfg)


class ApiDryRunTest(unittest.TestCase):
    def setUp(self):
        self.saved = os.environ.pop(meshy_api.KEY_ENV, None)
        self.cfg = meshy_api.load_config()

    def tearDown(self):
        if self.saved is not None:
            os.environ[meshy_api.KEY_ENV] = self.saved

    def run_cli(self, *args):
        out = io.StringIO()
        code = meshy_api.run(["--dry-run", *args], out=out)
        return code, out.getvalue()

    def test_no_key_no_request(self):
        with self.assertRaises(meshy_api.ApiError):
            meshy_api.Client(self.cfg)

    def test_endpoints(self):
        base = self.cfg["base_url"]
        cases = {
            ("balance",): "GET %s/balance" % base,
            ("library", "--search", "rifle"): "GET %s/animations/library?search=rifle" % base,
            ("text-to-3d", "a valve", "--kind", "gear"): "POST %s/text-to-3d" % base,
            ("remesh", "--task", "t1", "--polycount", "2000"): "POST %s/remesh" % base,
            ("rig", "--task", "t1"): "POST %s/rigging" % base,
            ("animate", "r1", "1", "2"): "POST %s/animations" % base,
            ("get", "t1"): "GET %s/tasks/t1" % base,
            ("list", "--type", "rig"): "GET %s/tasks?type=rig" % base,
        }
        for args, line in cases.items():
            code, text = self.run_cli(*args)
            self.assertEqual(code, 0, args)
            self.assertIn("DRY RUN " + line, text, args)

    def test_bodies(self):
        c = meshy_api.Client(self.cfg, dry_run=True, out=io.StringIO())
        rig = c.rig(task_id="t1")["body"]
        self.assertEqual(rig["skeleton_template"], "mixamo")
        self.assertEqual(rig["height_meters"], self.cfg["rig_height_m"])
        self.assertEqual(rig["include_fingers"], self.cfg["rig_fingers"])
        self.assertFalse(c.rig(task_id="t1", fingers=False)["body"]["include_fingers"])
        self.assertTrue(c.rig(task_id="t1", fingers=True)["body"]["include_fingers"])
        self.assertEqual(c.animate("r1", [3])["body"], {"rig_task_id": "r1", "action_id": 3})
        self.assertEqual(c.animate("r1", [3, 4])["body"]["action_ids"], [3, 4])
        t = c.text_to_3d("x", "char", pose="t-pose")["body"]
        self.assertEqual(t["target_polycount"], self.cfg["target_polycount_char"])
        self.assertEqual(t["texture_model"], self.cfg["texture_model"])
        with self.assertRaises(meshy_api.ApiError):
            c.animate("r1", list(range(meshy_api.MAX_ANIMATIONS + 1)))
        with self.assertRaises(meshy_api.ApiError):
            c.rig(task_id="t1", model="x.glb")

    def test_output_urls(self):
        task = {"output": {
            "model_urls": {"glb": "https://x/a/model.glb?sig=1", "fbx": "https://x/a/model.fbx"},
            "rigged_character_glb_url": "https://x/r.glb",
            "thumbnail_url": "https://x/t.png",
            "basic_animations": {"walking_glb_url": "https://x/w.glb", "walking_fbx_url": "https://x/w.fbx"},
        }}
        names = sorted(meshy_api.output_urls(task))
        self.assertEqual(names, ["model.glb", "rigged_character_glb.glb", "walking_glb.glb"])


if __name__ == "__main__":
    unittest.main()
