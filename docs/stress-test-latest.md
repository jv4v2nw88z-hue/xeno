# Stress test result

- **Verdict:** PASS (target: 60 fps average at 1080p with 200,000 live points, quad phases)
- **Date:** 2026-12-14T15:36:36
- **Godot:** 4.8-stable (official)
- **GPU:** NVIDIA GeForce RTX 3070 Ti (NVIDIA)
- **Renderer:** forward_plus
- **Viewport:** 1920 x 1080, vsync off
- **Window:** warm-up 2 s, measured 6 s per phase

| Phase | Live points | Avg fps | 1% low fps | Worst frame ms | GPU ms | Render CPU ms | Script ms | Rays/frame |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| static_quad | 200,000 | 245 | 242 | 4.5 | 0.61 | 0.11 | 0.00 | 0 |
| static_points | 200,000 | 245 | 241 | 4.3 | 0.42 | 0.12 | 0.00 | 0 |
| writes_quad | 200,000 | 245 | 242 | 4.6 | 0.54 | 0.13 | 0.82 | 0 |
| pulses_quad | 200,000 | 245 | 241 | 4.4 | 0.52 | 0.15 | 0.26 | 90 |
