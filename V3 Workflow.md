# Milky Way Shader v3 — Workflow

Started 2026-07-11. `v2/` holds the previous complete build (reference
material, never deleted); `v1/` the one before it. The v2 **plan documents
stay authoritative** for stage content and gates: `V2 Development Plan.md`
(milestones P0–P13), `V2 Features.md`, `V2 Landmark Atlas.md` (all rows
TRACED — reusable data), `V2 Perf Notes.md` (budget baseline).

## Why v3 (read this before working)

v2 died twice in the same place: Claude tuning aesthetics against numeric
gates while the *look* was wrong. The user's verdict: Claude does not tune
well. So v3 splits the roles for good:

- **Claude builds the environment; the user does ALL aesthetic tuning.**
  Claude's deliverables per phase: the model/code, its debug sliders, and its
  calibration graphs — organized so the user has full artistic control and
  can reach realism by eye against the reference images.
- Claude may run numeric calibration (measure, fit data tables, verify
  invariants) but never "improves the look" by turning knobs.

## Roles

- **Master chat**: the user + Claude coordinating phases, writing each phase
  chat's handoff prompt, and keeping this file's status table current.
- **Phase chat**: one chat per phase. It reads this file, the plan's
  milestone section, and `harness/phases/README.md`, then follows the phase
  protocol below.

## Phase sequence

Kept as assets (no chat needed): P0 harness (upgraded 2026-07-11 with the
per-phase slider/graph system), P1 reference pack (`harness/references/`),
P3 atlas data (traced values + anchors + ownership split in
`V2 Landmark Atlas.md` — re-verify a row only if its feature won't match).

Phase chats, in order (ids = plan P-numbers = `GALAXY_PHASE` values):

| id | phase | plan section | root files it owns |
|----|-------|--------------|--------------------|
| 2  | Foundation: camera, galactic frame, map mode, sky background, display transform | P2 | Common, Buffer A, Buffer D, Image |
| 4  | Galaxy skeleton (glow) | P4 | Common, Buffer C |
| 5  | Landmark star clouds | P5 | Common, Buffer C |
| 6  | Great Rift dust spine | P6 | Common, Buffer C |
| 7  | Dust texture + reddening | P7 | Common, Buffer C |
| 8  | Star-cloud mottling | P8 | Common, Buffer C |
| 9  | Stars + coupling | P9 | Common, Buffer B |
| 10 | Color + look model | P10 | Common, Buffer C/D |
| 11 | Bloom retune | P11 | Buffer D |
| 12 | Performance + quality tiers | P12 | all |
| 13 | Shadertoy port check + QA | P13 | all |

Rules that carry over unchanged from the plan: root stays paste-ready at all
times; geometry disputes adjudicated in map mode only; structure is data,
noise only textures it; never read a field of an `out` parameter; the display
transform is FROZEN once P2 accepts it and every later gate is judged through
it; record per-phase ms in `V2 Perf Notes.md`.

## The phase protocol

Every phase chat runs these five steps **in order**:

### 1 · Briefing (no code yet)

Present to the user, in plain language (no unexplained jargon):

1. **What this phase does** at a high level, and where it sits in the
   physical picture (what light/matter it represents, what comes before and
   after it in the stack).
2. **Expected output by the end** — broken down by *visual component*, each
   with its essential features **as seen from Earth** (shape, position,
   brightness relationships, what makes it recognizable in the reference
   panoramas). This is the checklist the user will judge against.
3. **Code + slider organization** — which constants go in Common (guarded),
   which files change, and the full slider list *in developmental order*
   (birth knobs first, no slider depending on a later one), each with its
   proposed default and from-scratch value (0 / 1 / open — justified).
4. **Calibration graphs** — which graphs the phase registers, and captures of
   what they show **right now** (current state, before any new code) against
   the relevant reference, so the starting point is on the table.

### 2 · Approval gate

STOP. The user edits/approves the briefing. No development before the go.

### 3 · Build

Implement the shader code (phase-gated with `#if GALAXY_PHASE >= id`,
constants guarded per the README), the `harness/phases/pNN-<slug>.js` file
(sliders + graphs exactly as approved), and verify: all passes compile, file
defaults render identically to pre-phase state when the phase is switched
off, sliders all live, graphs all drawing, perf measured and recorded.
Claude may numerically calibrate data tables here (against the atlas /
blurred panorama) — that is structure, not look.

### 4 · User tuning

The user tunes with the sliders/graphs, phase box top to bottom (from
scratch or from defaults — their choice). Claude on request: measurements,
graph readings, adding/reorganizing sliders or graphs, model-term fixes when
a target is provably outside the parameter space (the plan's stall rule).
Claude does not propose aesthetic values.

When the user is satisfied: they press **export values**; Claude bakes
`harness/tuned-values.txt` into `Common.glsl` defaults; user presses
**reset all**; confirm pixel-parity with the tuned look.

### 5 · Handoff back

Update the project memory (what the phase built, decisions, lessons), update
the status table below (this file), and give the user a 5-line completion
report to carry back to the master chat, including anything the next phase
must know.

## Handoff prompt template (master chat instantiates per phase)

> You are running phase P<N> of the Milky Way v3 shader project at
> `C:\Users\IbrahimMahmoud\Documents\Personal\MilkyWay`.
> Read first, in this order: `V3 Workflow.md` (the protocol — you are at
> step 1), section P<N> of `V2 Development Plan.md` (the phase content and
> gates), `harness/phases/README.md` (slider/graph schema), and the current
> root shader files. Reference material: `v2/` (the previous build — port
> deliberately, never wholesale), `harness/references/` (ground truth),
> `V2 Landmark Atlas.md` (traced data).
> Launch the harness ("milkyway-harness" launch config, port 8932) and
> follow the phase protocol: briefing → my approval → build → I tune → 
> handoff. Do not write code before I approve the briefing.
> <phase-specific notes from the master chat>

## Status

| phase | status | notes |
|-------|--------|-------|
| P2 foundation | ACCEPTED 2026-07-12 | accepted look = file defaults (user tuned, kept defaults — nothing baked); display transform FROZEN (ACES/gamma 2.2/post-gamma dither/saturation identity; LOOK_EXPOSURE stays a live slider by user decision, accepted calibration value 1.25); all gates green (graticule hold point, dither A/B, JS-mirror parity ≤0.001, SHOW_DEBUG free, 3.02 ms @1080p); post-acceptance UI changes at user request: galactic-ring debug removed (was P2 scaffolding, slot 2 retired), map mode now a "panorama" checkbox in the harness topbar |
| P4 skeleton | ACCEPTED 2026-07-13 | accepted look = user's IR-authored tune (snapshot shape-test-2-claude) BAKED as file defaults; parity exact (8-probe check, diff 0.0000); DESIGN DECISION (user): the skeleton is the pre-extinction IR truth (2MASS shape) — the visible envelope is NOT fitted here; P6 derives its broad extinction from the glow/photo gap (headroom verified: glow ≥ 0.70×(blur−floor) over 97.5% of the band; worst deficit −0.04 display at ℓ≈238, b 1.5 — patch at P6). Photo-anchor/ordering checks moved to P6's gate. Model evolved during tuning: stadium band-end knobs (pointed-lemon fix), nucleus split from bulge (cusp trio removed at bake — inert), per-layer gain P4_LAYER_GAIN (view aid, ship 1.0), layer window user-tunable (52°); 37 sliders + 5 mode-aware graphs (gate-target ×0.70(ref−floor) vs shape mode by loaded ref); rewind + layer-off verified black; 2.65 ms @1080p all-on (C 0.78). Harness grew: snapshots (browser + disk, cross-browser import), sidebar layouts, norec tab isolation, self-healing live record |
| P5 landmarks | ACCEPTED 2026-07-13 | accepted look = file defaults (calibrated seeds; user kept them — nothing baked, live record "no changes vs defaults"; user's call: the photo never shows the clouds independent of the rift, so P5 accepts placement/elongation/ordering and amplitudes settle at P6 per the P4 decision). Model: the 12 TRACED atlas rows as map-space rotated ellipses ADDED onto the pre-dust glow — geometry is const DATA in Common §8b, tunables are 12 per-cloud weights + global size scale (birth) + edge softness (exp(−2·r^p), lift-removed to exact zero at r = 3 so no rim prints at any softness) + P5_LAYER_GAIN; evaluated whole-sky, independent of the skeleton's lat window (LMC/SMC/M31 verified off-band, floor clean 0.0042); v2's invented Auriga@165 patch dropped (gate: no invented patches). Weight seeds = atlas (peak−bg) × 0.70 share pushed through the INVERSE frozen transform on each cloud's measured pre-dust pedestal. 15 sliders + 5 instruments (contrast staircase with bump-above-local-minima estimator — cancels the pre-dust excess; known biases: Sgr's bar rides the pre-extinction bulge until P6, Sco/Cen under-read as shoulders); rewind + layer-off parity EXACT (0.0000 on all probes); perf 2.674 ms all-on perspective (C 0.85 — clouds ~0.05 ms). P6 must: derive broad extinction from the glow/photo gap, apply it to the SKELETON ONLY (landmark weights are photo-measured post-extinction — v2 precedent, ratify there), expect a landmark weight re-trim once the pedestal drops. HOLD POINT: placement locked — dust carves between landmarks. ADDENDUM (2026-07-13, user-requested post-acceptance): off-band galaxies got their real internal structure — 16 rows total (= the plan's budget): LMC = disk + bar (PA +76, nearly N-S in galactic frame) + 30 Dor knot; SMC = body (PA +37) + bright SW end; M31 = spindle + core; geometry re-traced from the RAW panorama at 0.06°/px (47 Tucanae identified as a foreground globular biasing the old SMC atlas fit — EXCLUDED, belongs to P9 stars); since P6's dust never touches off-band, their brightness was calibrated HERE: weights iterated until each object's measured Δ matches ref ×0.70 at LOOK_EXPOSURE 1.25 (LMC .124/.127, SMC .048/.049, M31 .027/.027), baked as defaults; new galaxy major-axis cut instrument; parity re-verified exact; perf 2.891/C 0.87 (4 extra rows = noise); in-band untouched |
| P6 rift | BUILT 2026-07-13 — user tuning | briefing approved (user rulings: skeleton-only extinction ratified via the windows argument; core clarity ported tau-only; the 12 veil points are sliders). Model: derived plane veil (12-pt spline) + wing trim K(1−sech^p(b/h)) (the measured gap rises off-plane — IR halo wider than the visible band) + traced spine/river/notches by max(), lift-removed at 3w; Puppis deficit = additive post-extinction emission patch (Gum region). Parity EXACT (?off=6 ≡ phase-5 rewind, 9 probes 0.0000); along-band mean gap 0.019 at seeds (worst 0.111 @ℓ4 = the expected Sgr re-trim zone); perf +≈0.7 ms (contended session; recorded). 30 sliders + 6 instruments; tau heatmap debug via P6_SHOW_TAU. Harness fix: view toggles preserve ?norec=1. HOLD POINT pending: silhouette before P7 |
| P7 dust texture | not started | |
| P8 mottling | not started | |
| P9 stars | not started | |
| P10 color | not started | |
| P11 bloom | not started | |
| P12 perf | not started | |
| P13 port QA | not started | |
