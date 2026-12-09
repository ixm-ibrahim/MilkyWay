# V2 Perf Notes

All numbers measured in the harness (`harness/index.html`) unless stated otherwise.
Contract per the development plan P12: full v2 pipeline at HIGH ≤ ~1.5× the v1
baseline below; FAST ≤ 0.6× of HIGH. Portable unit is ms at 1920×1080 (≈ ms/2.07 Mpx).

## Measurement method

Repeat-pass amplification: K full-pipeline draws per batch (K auto-calibrated to
~150 ms batches), forced GPU sync via 1×1 `readPixels`, ms = batchTime / K, min of
5 batches. Per-buffer attribution via buffer-toggle deltas (all-on minus
buffer-disabled). Immune to vsync; `EXT_disjoint_timer_query` not relied on.
Note: toggle deltas can sum to slightly more than the all-on total (driver
scheduling overlap + min-of-batches noise); treat deltas as attribution guides,
the all-on number as the contract.

## v1 baseline — recorded 2026-07-09 (P0 gate)

GPU: ANGLE (Intel, Intel(R) Arc(TM) Pro 140T GPU (32GB), Direct3D11) — Chromium.
v1 files from `v1/` with DEBUG_MODE=DEBUG_OFF, DEBUG_ADD_CAMERA_PAN=0; iTime=10,
iMouse=(0,0,0,0); 1920×1080.

| Config | ms/frame | delta vs all-on |
|---|---|---|
| all on | **9.213** | — |
| Buffer A off (sky/airglow) | 8.124 | 1.090 |
| Buffer B off (stars) | 4.030 | 5.184 |
| Buffer C off (Milky Way) | 6.090 | 3.123 |
| Buffer D off (post/bloom) | 8.400 | 0.813 |

Reading: **Buffer B (stars) is over half of v1's cost** (3×3 cell loop + 4-patch ×
8-sample unresolved starlight) — the P9 coupling design constraint (cheap field
variant, evaluated once per pixel) matters exactly here. Buffer C's M7-era analytic
masks cost ~3.1 ms with almost no fbm; v2's field model (landmarks + spine + dust
fbm) must stay mindful of that envelope.

**v2 budget (from the contract): full pipeline at HIGH ≤ ~13.8 ms @1920×1080 on this
GPU.**

## P2 record — foundation (stub pipeline) — 2026-07-09

All-on **2.920 ms** @1920×1080 (sky + frozen display transform + stub B/C + debug
router). Per-pass deltas ~0.6–0.75 ms each ≈ the fixed RGBA32F bandwidth floor of
the 5-pass architecture; D's 1.74 ms includes the transform math. SHOW_DEBUG=1 vs
0: 2.920 vs 2.889 ms — debug compiles out to zero as required.

## P4 record — skeleton — 2026-07-09

All-on **4.533 ms** @1920×1080 measured, but under throttling/contention (K=24) —
superseded by P5's clean record below. The P4/P5 "stalls at C-off" were NOT only
GPU contention: hidden tabs fall under Chrome's intensive throttling (setTimeout
clamped to ~1/min), which froze the measure loop's between-batch awaits. Fixed by
making measure() fully synchronous.

## P5 record — skeleton + 13 landmarks — 2026-07-09 (clean, sync measure)

| Config | ms/frame | delta |
|---|---|---|
| all on | **3.311** | — |
| A off (sky) | 2.481 | 0.830 |
| B off (stub stars) | 2.988 | 0.324 |
| C off (galaxy: skeleton + landmarks) | 2.171 | **1.141** |
| D off (display transform) | 1.203 | 2.109 |

Budget headroom: 3.3 / 13.8 ms. The whole galaxy field so far costs ~1.1 ms.

## P6 record — Great Rift — 2026-07-10 (clean, sync measure)

All-on **3.277 ms** @1920×1080; Buffer C (skeleton + 13 landmarks + 17-segment
spine + Dark River + 3 dark ellipses + clarity knob) = 1.38 ms. Rift added ~0.24 ms.
Budget headroom: 3.3 / 13.8 ms.

## P7 record — dust texture + reddening — 2026-07-10 (clean, sync measure)

All-on **4.435 ms** @1920×1080; Buffer C now 2.15 ms (dust fbm3: 4+3 octaves of 3D
value noise + 3-sample domain warp added ~0.77 ms). Budget headroom: 4.4 / 13.8 ms.
FAST tier (P12) will drop one octave per scale + the warp.

**Display transform amendment (P5):** dither moved post-gamma. The ported v1
pre-gamma dither lifted true black to ~10/255 through the gamma curve — found when
M31's landmark measurement read center == baseline == 11 on a black background.
All brightness calibrations re-run after the change (P4 longitude ratios actually
improved to ±16% without curve edits — the old floor had been inflating dim
readings).

Two lessons recorded:
- **Don't hoist shared setup above debug branches**: an unused `initCamera` outside
  the `#if DEBUG_MODE` branches cost +3.2 ms — the driver did not dead-code-
  eliminate it. Setup lives inside each branch now (rule noted in Image.glsl).
- **Contended-GPU measurements are recognizable by their K values**: a run with
  K=5–20 (vs the normal ~50+) and negative deltas means something else owned the
  GPU — discard and re-run when idle. The measure method's calibration line
  doubles as a contention detector.

## P4 record — v3 skeleton — 2026-07-12

Perspective view (dbg=0, comparable to the P2 records): all-on **2.710 ms**
@1920×1080; per-pass deltas A 0.74, B(stub) 0.57, C 0.86, D 1.64. Buffer C's
skeleton field (thick halo + thin ridge × 12-pt curve + bulge) costs ~0.3 ms
over the P2 stub's 0.56 ms delta. Panorama/map view: all-on 2.289 ms.
Note: this run's all-on landed below the P2-day 3.02 ms record — run-to-run
driver variance; trust the C delta for attribution. Budget headroom:
2.7 / 13.8 ms (HIGH contract).

**P4 ACCEPTED record — 2026-07-13 (baked user values).** Perspective view
(dbg=0): all-on **2.652 ms** @1920×1080; deltas A 0.79, B(stub) 0.48,
C 0.78, D 1.57. Accepted values widen the layer window to |b| 52° and add
the nucleus component + per-layer gain multiply — C delta unchanged within
run noise vs the seed-fit build (0.86). Cusp math removed at bake (−3
uniforms). Budget headroom: 2.7 / 13.8 ms.

## P5 record — v3 landmarks (build, seed defaults) — 2026-07-13

Perspective view (dbg=0, the comparable config): all-on **2.674 ms**
@1920×1080; deltas A 0.78, B(stub) 0.47, C 0.85, D 1.53. The twelve
landmark ellipses (per-row bounding early-outs + exp falloff) add
~0.02 ms all-on / ~0.07 ms C-delta vs the P4 accepted record (2.652,
C 0.78) — within run noise, as designed. Map view: all-on ~2.0 ms.
Budget headroom: 2.7 / 13.8 ms (HIGH contract).

**Off-band sub-structure addendum (same day):** 12 → 16 rows (LMC
bar/knot/disk, SMC body/end, M31 spindle/core). All-on 2.891, C delta
0.87 — the 4 extra rows are within run noise. Headroom unchanged.

## P6 record — v3 Great Rift + broad dust (build, derived seeds) — 2026-07-13

Perspective view (dbg=0), CONTENDED session (Browser-pane tab; min of 6
sync runs — see the K-value contention lesson): all-on **3.36 ms**
@1920×1080 with P6 on vs **2.64 ms** same-session with `?off=6` →
**P6 marginal ≈ +0.7 ms** (C delta 1.50 vs 0.82). The dust field per
pixel = 12-pt veil spline + wing sech + (inside the lane bounding box)
17 spine + 2 river segments + 3 ellipses; `p == 2` feather fast-path
skips pow, and Buffer C skips the whole tau eval where the skeleton is
zero. Map view (cleaner run): all-on 2.155, C delta 0.96. Budget
headroom: 3.4 / 13.8 ms (HIGH contract). v2's rift-only record was
+0.24 ms — v3 adds the veil/wing math on top; P12 tiers it if needed.

## P2 record — v3 foundation — 2026-07-11

All-on **3.024 ms** @1920×1080 (sky + frozen display transform + stub B/C +
debug router; SHOW_DEBUG=1, DEBUG_MODE=DEBUG_OFF, iTime=10, iMouse=0). With
SHOW_DEBUG=0: 3.059 ms — equal within run noise (~1%): debug compiles out to
zero as required. Per-pass deltas: A 0.70, B(stub) 0.51, C(stub) 0.56,
D 1.99 ms. v2's P2 stub record was 2.92 ms — same envelope. Budget headroom:
3.0 / 13.8 ms (HIGH contract).
