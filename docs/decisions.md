# Decision log

Newest last. Each entry: date, decision, why, alternatives considered.

## 2026-12-14: Engine is Godot 4.6+

- **Why:** scenes, resources and scripts are short text files Claude can write and edit without an
  editor open; runs headless from a terminal; free, MIT licence. See [09-tech.md](09-tech.md).
- **Alternatives:** Unity 6 (better lidar tooling and headroom, but YAML scenes full of IDs and an
  editor-bound workflow), Unreal 5, Three.js. The week-one stress test can still reverse this.

## 2026-12-14: Project name is Xeno

- **Why:** the working title from the design doc. The final title is an open question.
- **Alternatives:** none yet.

## 2026-12-14: GDScript first

- **Why:** fastest iteration, no .NET build, the standard Godot build is enough. Per-point work stays
  out of GDScript by design (MultiMesh ring buffer + shader).
- **Alternatives:** C# for the pulse/point hot path if profiling shows GDScript is the bottleneck;
  GDExtension or a compute shader after that.
