"""Small command-line client for Meshy's REST API v2 (https://docs.meshy.ai/en/api/v2), standard library only.

The API key is read from the MESHY_API_KEY environment variable and nothing else; it is never
printed or written anywhere. Set it yourself as a Windows user environment variable (see
docs/meshy-workflow.md). --dry-run prints the request instead of sending it and needs no key.
Every command that creates a task spends Meshy credits; balance, library, get and list do not.

Usage (from the project root):
    python -B tools/meshy/meshy_api.py balance
    python -B tools/meshy/meshy_api.py library --search rifle
    python -B tools/meshy/meshy_api.py text-to-3d "rusted pump valve, industrial" --kind gear
    python -B tools/meshy/meshy_api.py image-to-3d concept.png --kind char --pose t-pose
    python -B tools/meshy/meshy_api.py remesh --task <id> --polycount 2000
    python -B tools/meshy/meshy_api.py rig --task <id> --height-m 1.7   (or --model file.glb; --no-fingers)
    python -B tools/meshy/meshy_api.py animate <rig_task_id> 1 4 12   (library action_ids, up to 10)
    python -B tools/meshy/meshy_api.py get <task_id>
    python -B tools/meshy/meshy_api.py list --type rig
    python -B tools/meshy/meshy_api.py wait <task_id> [--out DIR]     (polls, then downloads)
    python -B tools/meshy/meshy_api.py download <task_id> [--out DIR] [--formats glb]
Downloads go to assets/_incoming/<task_id>/ by default (git-ignored, and Godot skips it).
Defaults (base URL, poll interval, rig height and skeleton, polycounts) are in data/meshy.json "api".
"""
import argparse
import base64
import json
import mimetypes
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CONFIG = ROOT / "data" / "meshy.json"
KEY_ENV = "MESHY_API_KEY"
USER_AGENT = "xeno-meshy-tools/1"
MAX_ANIMATIONS = 10
MAX_DATA_URI_MB = 100
BYTES_PER_MB = 1024 * 1024
RATE_LIMITED = 429
MAX_RATE_RETRIES = 5
FINAL_STATUSES = ("SUCCEEDED", "FAILED", "CANCELED")
GLB_MIME = "model/gltf-binary"
KINDS = ("char", "gear")
POSES = ("a-pose", "t-pose")
DOWNLOAD_CHUNK = 1 << 20


class ApiError(Exception):
    pass


def load_config(path=CONFIG):
    return json.loads(path.read_text(encoding="utf-8"))["api"]


def data_uri(path, max_mb):
    """A local file as a data URI (the API takes these for images and GLBs)."""
    path = Path(path)
    size_mb = path.stat().st_size / BYTES_PER_MB
    if size_mb > max_mb:
        raise ApiError("%s is %.1f MB, over the %d MB the API takes as a data URI" % (path, size_mb, max_mb))
    mime = GLB_MIME if path.suffix.lower() == ".glb" else (mimetypes.guess_type(path.name)[0] or "application/octet-stream")
    return "data:%s;base64,%s" % (mime, base64.b64encode(path.read_bytes()).decode("ascii"))


def source(value, max_mb):
    """A URL stays a URL; a local path becomes a data URI."""
    if value.startswith(("http://", "https://", "data:")):
        return value
    return data_uri(value, max_mb)


class Client:
    def __init__(self, cfg, dry_run=False, out=sys.stdout):
        self.cfg = cfg
        self.base = cfg["base_url"].rstrip("/")
        self.dry_run = dry_run
        self.out = out
        self.key = os.environ.get(KEY_ENV, "")
        if not dry_run and not self.key:
            raise ApiError("%s is not set. Set it as a user environment variable (docs/meshy-workflow.md), "
                           "open a new terminal, and try again." % KEY_ENV)

    def url(self, path, query=None):
        url = self.base + path
        if query:
            url += "?" + urllib.parse.urlencode({k: v for k, v in query.items() if v is not None})
        return url

    def request(self, method, path, body=None, query=None):
        url = self.url(path, query)
        if self.dry_run:
            shown = {k: (v[:60] + "...") if isinstance(v, str) and v.startswith("data:") else v
                     for k, v in (body or {}).items()}
            print("DRY RUN %s %s" % (method, url), file=self.out)
            if body is not None:
                print(json.dumps(shown, indent=2), file=self.out)
            return {"dry_run": True, "method": method, "url": url, "body": body}
        data = json.dumps(body).encode("utf-8") if body is not None else None
        for attempt in range(MAX_RATE_RETRIES + 1):
            req = urllib.request.Request(url, data=data, method=method)
            req.add_header("Authorization", "Bearer " + self.key)
            req.add_header("User-Agent", USER_AGENT)
            if data is not None:
                req.add_header("Content-Type", "application/json")
            try:
                with urllib.request.urlopen(req, timeout=self.cfg["request_timeout_s"]) as resp:
                    raw = resp.read()
                    return json.loads(raw) if raw else {}
            except urllib.error.HTTPError as err:
                detail = err.read().decode("utf-8", "replace")
                if err.code == RATE_LIMITED and attempt < MAX_RATE_RETRIES:
                    wait = float(err.headers.get("Retry-After") or self.cfg["poll_s"])
                    print("rate limited (%s), waiting %.0f s" % (detail[:120], wait), file=sys.stderr)
                    time.sleep(wait)
                    continue
                raise ApiError("%s %s -> HTTP %d: %s" % (method, path, err.code, detail))
            except urllib.error.URLError as err:
                raise ApiError("%s %s -> %s" % (method, path, err.reason))
        raise ApiError("%s %s: still rate limited" % (method, path))

    # Read-only (no credits)
    def balance(self):
        return self.request("GET", "/balance")

    def library(self, search=None, category=None):
        return self.request("GET", "/animations/library", query={"search": search, "category": category})

    def get(self, task_id):
        return self.request("GET", "/tasks/%s" % urllib.parse.quote(task_id))

    def list(self, task_type=None, page_size=None):
        return self.request("GET", "/tasks", query={"type": task_type, "page_size": page_size})

    # Task creation (spends credits)
    def text_to_3d(self, prompt, kind, pose=None, polycount=None, texture=True):
        body = {"prompt": prompt, "should_remesh": True,
                "target_polycount": polycount or self._polycount(kind),
                "should_texture": texture, "target_formats": ["glb"]}
        if texture:
            body["texture_model"] = self.cfg["texture_model"]
        if pose:
            body["pose_mode"] = pose
        return self.request("POST", "/text-to-3d", body)

    def image_to_3d(self, image, kind, pose=None, polycount=None, texture=True):
        body = {"image_url": source(image, self.cfg["max_image_mb"]), "should_remesh": True,
                "target_polycount": polycount or self._polycount(kind),
                "should_texture": texture, "target_formats": ["glb"]}
        if texture:
            body["texture_model"] = self.cfg["texture_model"]
        if pose:
            body["pose_mode"] = pose
        return self.request("POST", "/image-to-3d", body)

    def remesh(self, polycount, task_id=None, model=None):
        body = {"target_polycount": polycount, "target_formats": ["glb"]}
        body.update(self._input(task_id, model))
        return self.request("POST", "/remesh", body)

    def rig(self, task_id=None, model=None, height_m=None, skeleton=None, fingers=None):
        body = {"animation_type": "biped",
                "skeleton_template": skeleton or self.cfg["rig_skeleton"],
                "height_meters": height_m if height_m is not None else self.cfg["rig_height_m"],
                "include_fingers": bool(self.cfg.get("rig_fingers", False) if fingers is None else fingers)}
        body.update(self._input(task_id, model))
        return self.request("POST", "/rigging", body)

    def animate(self, rig_task_id, action_ids, fps=None):
        if not 1 <= len(action_ids) <= MAX_ANIMATIONS:
            raise ApiError("give 1 to %d action ids (python -B tools/meshy/meshy_api.py library)" % MAX_ANIMATIONS)
        if len(set(action_ids)) != len(action_ids):
            raise ApiError("action ids repeat; each clip only once")
        body = {"rig_task_id": rig_task_id}
        if len(action_ids) == 1:
            body["action_id"] = action_ids[0]
        else:
            body["action_ids"] = list(action_ids)
        if fps:
            body["post_process"] = {"operation_type": "change_fps", "fps": fps}
        return self.request("POST", "/animations", body)

    def _polycount(self, kind):
        return self.cfg["target_polycount_char"] if kind == "char" else self.cfg["target_polycount_gear"]

    @staticmethod
    def _input(task_id, model):
        if bool(task_id) == bool(model):
            raise ApiError("give exactly one of --task and --model")
        return {"input_task_id": task_id} if task_id else {"model_url": source(model, MAX_DATA_URI_MB)}

    # Waiting and downloading
    def wait(self, task_id):
        deadline = time.monotonic() + self.cfg["wait_timeout_s"]
        while True:
            task = self.get(task_id)
            if self.dry_run:
                return task
            status = task.get("status")
            print("%s %s %s%%" % (task_id, status, task.get("progress")), file=sys.stderr)
            if status in FINAL_STATUSES:
                return task
            if time.monotonic() > deadline:
                raise ApiError("%s still %s after %d s" % (task_id, status, self.cfg["wait_timeout_s"]))
            time.sleep(self.cfg["poll_s"])


def output_urls(task, formats=("glb",)):
    """{file name: url} for every model file in a task's output (model_urls, rigged character,
    basic animations, animation clips), keeping only the given formats."""
    out = task.get("output") or {}
    found = {}

    def add(label, url):
        if not isinstance(url, str) or not url.startswith("http"):
            return
        ext = Path(urllib.parse.urlparse(url).path).suffix.lstrip(".").lower()
        if ext in formats:
            found["%s.%s" % (label, ext)] = url

    for fmt, url in (out.get("model_urls") or {}).items():
        add("model", url)
    for key, value in out.items():
        if key.endswith("_url") and key != "thumbnail_url":
            add(key[:-len("_url")], value)
    for key, value in (out.get("basic_animations") or {}).items():
        if key.endswith("_url"):
            add(key[:-len("_url")], value)
    return found


def download(task, out_dir, formats=("glb",)):
    out_dir = Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    saved = []
    for name, url in output_urls(task, formats).items():
        target = out_dir / name
        req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
        with urllib.request.urlopen(req) as resp, open(target, "wb") as f:
            while True:
                chunk = resp.read(DOWNLOAD_CHUNK)
                if not chunk:
                    break
                f.write(chunk)
        saved.append(target)
    (out_dir / "task.json").write_text(json.dumps(task, indent=2), encoding="utf-8")
    return saved


def default_out(cfg, task_id):
    return ROOT / cfg["drop_folder"] / task_id


def build_parser():
    p = argparse.ArgumentParser(prog="meshy_api.py", description="Meshy REST API v2 client for Xeno (key from %s)." % KEY_ENV)
    p.add_argument("--dry-run", action="store_true", help="print the request instead of sending it (no key needed)")
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("balance", help="credits left (free)")
    s = sub.add_parser("library", help="animation library with action ids (free)")
    s.add_argument("--search")
    s.add_argument("--category")
    for name, arg in (("text-to-3d", "prompt"), ("image-to-3d", "image")):
        s = sub.add_parser(name, help="new model (spends credits)")
        s.add_argument(arg, help="prompt text" if arg == "prompt" else "image path or URL (jpg, png, webp)")
        s.add_argument("--kind", choices=KINDS, default="gear", help="sets the polycount from data/meshy.json")
        s.add_argument("--pose", choices=POSES, help="a-pose or t-pose for characters you will rig")
        s.add_argument("--polycount", type=int)
        s.add_argument("--no-texture", action="store_true")
    s = sub.add_parser("remesh", help="lower the polycount (spends credits)")
    s.add_argument("--task")
    s.add_argument("--model", help=".glb path or URL")
    s.add_argument("--polycount", type=int, required=True)
    s = sub.add_parser("rig", help="rig a humanoid on the mixamo skeleton (spends credits)")
    s.add_argument("--task")
    s.add_argument("--model", help=".glb path or URL (textures embedded, facing +Z, T- or A-pose)")
    s.add_argument("--height-m", type=float)
    s.add_argument("--skeleton")
    s.add_argument("--fingers", dest="fingers", action="store_true", default=None,
                   help="add finger bones (include_fingers; default from data/meshy.json api.rig_fingers)")
    s.add_argument("--no-fingers", dest="fingers", action="store_false", help="no finger bones (like WARDEN-7)")
    s = sub.add_parser("animate", help="library clips on a rig task, one GLB (spends credits)")
    s.add_argument("rig_task_id")
    s.add_argument("action_ids", type=int, nargs="+")
    s.add_argument("--fps", type=int, choices=(24, 25, 30, 60))
    s = sub.add_parser("get", help="one task (free)")
    s.add_argument("task_id")
    s = sub.add_parser("list", help="your tasks, newest first (free)")
    s.add_argument("--type", help="text-to-3d, image-to-3d, remesh, rig, animate, ...")
    s.add_argument("--page-size", type=int)
    for name in ("wait", "download"):
        s = sub.add_parser(name, help="poll until done, then download" if name == "wait" else "download a finished task")
        s.add_argument("task_id")
        s.add_argument("--out", help="folder (default assets/_incoming/<task_id>/)")
        s.add_argument("--formats", default="glb", help="comma-separated, e.g. glb,fbx")
    return p


def run(argv=None, out=sys.stdout):
    opts = build_parser().parse_args(argv)
    cfg = load_config()
    client = Client(cfg, dry_run=opts.dry_run, out=out)
    cmd = opts.cmd
    if cmd == "balance":
        result = client.balance()
    elif cmd == "library":
        result = client.library(opts.search, opts.category)
    elif cmd == "text-to-3d":
        result = client.text_to_3d(opts.prompt, opts.kind, opts.pose, opts.polycount, not opts.no_texture)
    elif cmd == "image-to-3d":
        result = client.image_to_3d(opts.image, opts.kind, opts.pose, opts.polycount, not opts.no_texture)
    elif cmd == "remesh":
        result = client.remesh(opts.polycount, opts.task, opts.model)
    elif cmd == "rig":
        result = client.rig(opts.task, opts.model, opts.height_m, opts.skeleton, opts.fingers)
    elif cmd == "animate":
        result = client.animate(opts.rig_task_id, opts.action_ids, opts.fps)
    elif cmd == "get":
        result = client.get(opts.task_id)
    elif cmd == "list":
        result = client.list(opts.type, opts.page_size)
    else:
        task = client.wait(opts.task_id) if cmd == "wait" else client.get(opts.task_id)
        if opts.dry_run:
            return 0
        if task.get("status") != "SUCCEEDED":
            print(json.dumps(task.get("task_error"), indent=2), file=out)
            return 1
        folder = Path(opts.out) if opts.out else default_out(cfg, opts.task_id)
        for path in download(task, folder, tuple(opts.formats.split(","))):
            print(path, file=out)
        return 0
    if not opts.dry_run:
        print(json.dumps(result, indent=2), file=out)
    return 0


def main(argv=None):
    try:
        return run(argv)
    except ApiError as err:
        print("error: %s" % err, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
