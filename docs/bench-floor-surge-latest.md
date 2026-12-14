# Floor 1 surge bench

- **GPU:** NVIDIA GeForce RTX 3070 Ti
- **Viewport:** (1920.0, 1080.0), vsync off
- **Window:** warm-up 10 s, measured 120 s; surge forced at the start; pulse every 1.0 s; player healed
- **Surges started:** 3 (the first forced, the rest by the director)

| Window | Frames | Avg fps | 1% low fps | Worst frame ms | Physics ms | Draw calls avg | Draw calls max | Live points max | Enemies max |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| whole run | 29342 | 245 | 226 | 5.9 | 1.65 | 59 | 64 | 35274 | 14 |
| surge only | 13833 | 244 | 226 | 5.5 | 1.67 | 59 | 64 | 35274 | 14 |
