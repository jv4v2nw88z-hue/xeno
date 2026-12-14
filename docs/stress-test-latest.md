# Stress test result

- **Verdict:** PASS (target: 60 fps average at 1080p with 200,000 live points, quad phases)
- **Date:** 2026-12-14T15:23:47
- **Godot:** 4.8-stable (official)
- **GPU:** NVIDIA GeForce RTX 3070 Ti (NVIDIA)
- **Renderer:** forward_plus
- **Viewport:** 1920 x 1080, vsync off
- **Window:** warm-up 2 s, measured 6 s per phase

| Phase | Live points | Avg fps | 1% low fps | Worst frame ms | GPU ms | Render CPU ms | Script ms | Rays/frame |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| static_quad | 200,000 | 245 | 235 | 4.8 | 0.61 | 0.15 | 0.00 | 0 |
| static_points | 200,000 | 245 | 239 | 4.4 | 0.42 | 0.14 | 0.00 | 0 |
| writes_quad | 200,000 | 245 | 234 | 4.5 | 0.54 | 0.19 | 0.87 | 0 |
| pulses_quad | 200,000 | 245 | 232 | 5.5 | 0.52 | 0.19 | 0.31 | 151 |
