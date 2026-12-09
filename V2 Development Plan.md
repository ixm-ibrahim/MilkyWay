# Milky Way Shader v2 — Development Plan

> **2026-07-11 — v3 restart.** The v2 build is archived in `v2/`; development
> now runs one phase per chat with the user doing all aesthetic tuning — see
> `V3 Workflow.md` for the process. The milestone content, gates and data
> below remain authoritative.

Companion to `V2 Features.md` (F-numbers below refer to it). v1 archived in `v1/`.
This is rev 2: the draft was adversarially reviewed by five independent passes
(ordering, tuning-gate decidability, Shadertoy portability/perf, feature coverage,
astronomy fact-check) and their confirmed findings are folded in.

---

## 0. How this plan differs from v1's plan

v1's plan was good at *isolation* (debug modes, hold points) but had no answer for
*convergence*: at tuning time you compared the render against memory, and the galaxy
model's knobs couldn't reach realism anyway. v2 changes four things:

1. **The harness comes first** (P0–P1), including a **map mode**: the shader can render
   itself as a flat equirectangular map in galactic coordinates — the *same projection
   as the reference panoramas*. Structure authoring and tuning become direct
   image-vs-image comparison, not squinting at a perspective view.
2. **Every visual milestone has a reference gate** with a *pointable* pass condition —
   a short checklist of features that must survive a blink comparison. No gate is
   worded so two people could argue about it forever.
3. **Structure is authored as data** (landmark table, rift spine control points) in
   galactic (ℓ, b) coordinates. Tuning a landmark = editing a table row, not chasing an
   fbm seed.
4. **The display transform is frozen before any tuning starts.** Exposure + tonemap +
   gamma are ported in the foundation milestone (P2) and every gate from then on is
   judged through them. Nothing accepted early gets re-opened by post arriving late —
   that re-tuning cascade is precisely how v1 died.

**Working convention:** the repo root always holds the six Shadertoy-tab files
(`Common.glsl`, `Buffer A.glsl` … `Image.glsl`) in paste-ready state. The harness and
references live in `harness/` and are never part of the paste. Development edits the
root files directly, so "paste-ready" is continuously true, not a final port step.

**Milestones are numbered P0–P13** (no collision with v1's M-numbers). Each visual
milestone has: Goal → Tasks → Verification → Reference gate → Hold point → Failure
checklist. (P12/P13 deliberately have no reference gate; they gate on measurements and
the paste check.)

---

## 1. The tuning protocol (used at every visual milestone)

This is the fix for where v1 stalled. Rules:

1. **Everything is judged through the frozen display transform** (exposure + ACES +
   gamma, ported and parameter-frozen in P2). If the transform must change later, every
   previously accepted gate is explicitly re-run — so it shouldn't change.
2. **Map mode first.** Render the layer in galactic equirect projection
   (DEBUG_MAP_MODE) at the same aspect as the reference panorama. Compare
   side-by-side, blink (alternate), and overlay (alpha-blend). Fix *placement and
   shape* here. **All geometry disputes are adjudicated in map mode only.**
3. **Blurred reference for diffuse-only gates.** Until stars exist (P9), Buffer C is
   compared against a *Gaussian-blurred copy* of the panorama (~1–2° blur, prepared in
   P1): a smooth field vs a star-grain field biases brightness/width judgments.
   From P9 onward, compare against the raw panorama.
4. **Perspective second.** Camera view at 2–3 canonical framings (core low on horizon;
   Cygnus overhead; anticenter), compared against perspective photos *of known
   projection/FOV* (recorded in P1; harness FOV matched before judging). Perspective
   gates judge only brightness impression and composition — never geometry (rule 2).
5. **One knob at a time**, and knobs are ratios (F20): each layer's intensity is
   defined relative to the calibration anchor. The only global gain is post exposure.
6. **Capture every accepted iteration** to `harness/tuning-log/` (datestamped).
   Sub-pixel judgments (star PSF, dither, halos) use 1:1 region crops, never
   downscaled whole frames.
7. **Temporal stability check** before accepting any noise-bearing layer: capture two
   frames with a small camera rotation between them; structure must move rigidly with
   the sky (no crawling/shimmer).
8. **Exposure matching is defined, not eyeballed.** "At matched exposure" means: adjust
   the master exposure until the designated anchor crop (the Large Sgr cloud region)
   has the same mean luminance in the captured PNG as in the same crop of the
   reference — then judge the gate. F20 anchor ratios are **display-space** values,
   measured on captures after the frozen transform: they are read off tonemapped
   photographs, so they are checked post-tonemap, never baked into linear HDR (which
   would compress them twice).

**Stall rule.** A stall = ~3 tuning rounds on one gate without measurable approach to
the reference — where "measurable" is the compare tool's logged residual (P0): mean
|difference| over the gate's named crop, recorded per iteration in the tuning log;
approach = that number (or the named residual feature) shrinking. Response to a
stall: stop turning knobs and find the *missing model term*:
isolate each layer in map mode, blink each against the (blurred) reference, and name
the discrepancy that survives all knob settings —
wrong place → fix a data row; wrong shape → new primitive/control point;
wrong texture statistics → change the noise model; wrong brightness relationship →
add a control point to the profile curve. v1's lesson: a persistent stall means the
target isn't in the parameter space, and no knob will put it there.

---

## 2. Architecture target

```
Common.glsl   constants + control panel + math/hash/fbm + color + camera +
              celestial rotation + galactic frame + THE GALAXY FIELD MODEL
              (pure functions over (ℓ,b)) + map mode helpers (compiled out
              when SHOW_DEBUG is off)
Buffer A      sky background + airglow (world frame; v1 port)       -> HDR
Buffer B      stars: resolved + unresolved, density driven by the   -> HDR
              CHEAP field variant (F13)
Buffer C      diffuse galaxy light: skeleton + landmarks + rift +   -> HDR
              dust texture + mottling + color model (FULL field)
Buffer D      post: exposure + tonemap + gamma + dither (P2-frozen) -> LDR
              + bloom/glare (retuned in P11)
Image         composite passthrough + debug router + map mode
```

The field model has **two variants** with one authoring source:

```
GalaxyFieldFull  evalGalaxyField(vec2 lonLat);
  // Buffer C only. skeleton + landmarks + rift spine tau × fbm dust texture
  // + mottling + color weights.

GalaxyFieldCheap evalGalaxyFieldCheap(vec2 lonLat);
  // Buffer B (star coupling) + anything perf-critical.
  // skeleton + landmarks + ANALYTIC spine tau only — NO fbm, NO texture.
  // Evaluated ONCE per pixel direction and shared across the star loop
  // (a 3×3 star neighborhood spans ~0.5°; the field is constant across it).
```

fbm-textured dust never leaves Buffer C. This is a design constraint from day one,
not a P12 optimization.

Coding rule (from the v1 audit): **never read a field of an `out` parameter** —
GLSL ES 3.00 leaves `out` params undefined at function entry; v1 got away with it
only because the local driver aliases the argument. Use `inout` or return-by-value.

---

## P0 — Harness: Shadertoy emulator + capture + compare        (F19 infra)

Goal: a local WebGL2 page that runs the six root files exactly as Shadertoy would,
with frame capture and reference comparison built in.

Tasks:
- [ ] `harness/index.html` + `harness/serve.py` (POST-a-frame-to-disk server; pattern
      already proven in this project's tooling session).
- [ ] Shadertoy emulation: prepend Shadertoy's uniform preamble (`iTime`,
      `iResolution`, `iMouse`, `iFrame`, `iChannel0..3`); compile each root file as its
      own program with `Common.glsl` concatenated; A,B,C render to float textures → D
      samples them → Image samples A,B,C,D (v1 wiring). GLSL ES 3.00, highp float.
- [ ] Pin texture behavior to Shadertoy's: RGBA32F buffer targets, **linear filter,
      clamp wrap, no mips**; assert BOTH `EXT_color_buffer_float` AND
      `OES_texture_float_linear` at startup with loud failures (they are separate
      extensions; bloom's fractional-texel taps silently change without the latter).
- [ ] Capture paths: (a) whole-frame at fixed `iTime`/`iMouse`, downscaled — for
      composition gates; (b) **1:1 region crop** of a specified rect — for sub-pixel
      gates (PSF, dither, halos). Both POST PNG to disk.
- [ ] Compare mode: load a reference image; side-by-side, A/B blink, 50/50
      split-slider, **overlay (render alpha-blended over reference)** — the overlay is
      what the graticule check (P2) and atlas tracing (P3) need — and a **signed
      difference/residual heatmap** with a logged scalar (mean |residual| over a
      selectable crop), which is what makes the stall rule's "measurable approach"
      actually measurable. All layouts capturable as single composite images.
- [ ] Document the exact `iMouse` tuple for each canonical framing in the harness UI
      (Shadertoy convention: pixels, origin bottom-left, .xy = drag pos, .zw = click
      state) so framings are reproducible across sessions.
- [ ] Perf HUD: steady-state frame-time (ms). Per-buffer attribution via
      **buffer-toggle deltas** (measure with each ENABLE_BUFFER_X off; attribute the
      delta) — `EXT_disjoint_timer_query_webgl2` is a bonus if present, never the
      required path. Record which method produced every number.
- [ ] Live reload on file change (poll or manual reload is fine).

Verification (the gate is *self-hosting* + *orientation-proofing*):
- [ ] **Orientation test pattern first**: render a known asymmetric pattern (red
      corner bottom-left, marker top-right), capture, and confirm orientation in the
      viewed PNG and in every compare-composite layout. (`gl.readPixels` is bottom-up;
      an unflipped capture would have the atlas traced with b inverted — and the P2
      graticule check doesn't exist yet to catch it.)
- [ ] Drop in the v1 files **with two one-line edits** (`DEBUG_MODE DEBUG_OFF`,
      `DEBUG_ADD_CAMERA_PAN 0` — v1 ships pointing at a dust-density debug heatmap
      with an auto-panning camera): they compile and render the v1 composite
      (stars + sky + partial Milky Way). Validates preamble, channel wiring, dialect.
- [ ] **Record v1's frame time** (whole-frame + buffer-toggle deltas, 1920×1080) into
      `V2 Perf Notes.md` while it's loaded — it is the P12 budget baseline.
- [ ] Capture a frame; Claude views it; console shows per-shader compile status.

Hold point: no P1 work until the orientation pattern and v1-in-harness renders are
visually confirmed and the v1 baseline is recorded.

Failure checklist: black output → float-target extensions; compiles locally but not
on Shadertoy later → version preamble mismatch; washed out → missing linear pipeline;
bloom looks different on Shadertoy → sampler filter/wrap defaults not pinned.

---

## P1 — Reference pack + seed atlas                            (F19 data)

Goal: the ground truth to tune against, and the first-draft structure data.
(Final atlas tracing happens in P3, after map mode exists — tracing needs it.)

Tasks:
- [ ] Download into `harness/references/`:
      - **[required]** one full-sky panorama in galactic projection (ESO Milky Way
        panorama / Mellinger mosaic / Gaia sky map) — the map-mode ground truth;
      - **[required]** a gridded and/or labeled/annotated galactic panorama (or the
        published grid variant of the main one). The projection hold point (P2) and
        atlas tracing (P3) depend on it — it is not optional; common panoramas ship
        without a coordinate grid;
      - two dark-site wide-angle photos: core region + Cygnus region, astrophoto
        exposure — **record each one's approximate projection/focal length** (prefer
        rectilinear or known-projection; the harness FOV is matched to it before any
        perspective judgment);
      - one enhanced-naked-eye style image (for the P10 low-exposure check).
- [ ] Prepare the **blurred comparison copy** of the galactic panorama (~1–2° Gaussian
      blur) — the designated target for all diffuse-only gates (P4–P8, per protocol
      rule 3).
- [ ] Seed the **landmark atlas** (`V2 Landmark Atlas.md`) from the table below.
      Every row is marked UNTRACED until P3 confirms it against the panorama.
- [ ] Rough calibration anchors (F20), refined in P3: surface-brightness ratios
      **brightest-bulge-lobe (Large Sgr cloud)** : band-at-Cygnus : band-at-anticenter
      : sky-floor, estimated from the references at matched exposure.

Seed landmark table (approximate; astronomy-reviewed, but every value still gets
traced against the panorama in P3 before use):

| Feature                      | ℓ (deg)  | b (deg) | Extent (deg)    | Rel. brightness |
|------------------------------|----------|---------|-----------------|-----------------|
| Galactic bulge (glow)        | 0        | 0       | ~25 × 14, boxy  | see note ①      |
| Large Sagittarius star cloud | 5        | -3      | ~7 × 4          | **1.00 (anchor)** ① |
| Small Sgr cloud (M24)        | 14       | -1      | ~2.5 × 1.5      | 0.82 ②          |
| Scutum star cloud            | 26       | -2      | ~5 × 4          | 0.82 ②          |
| Aquila patches               | 40       | -1      | ~8 × 4          | 0.6             |
| Cygnus star cloud            | 71       | +3      | ~16 × 5, PA along band (Albireo→Sadr) | 0.7 |
| Cepheus/Cassiopeia band      | 100–130  | 0       | broad, dim      | 0.35            |
| Anticenter (Auriga)          | 180      | 0       | broad, dimmest  | 0.2             |
| Carina star cloud + nebula   | 287      | -1      | ~6 × 4          | 0.8             |
| Centaurus stretch (α/β Cen)  | 315      | 0       | ~8 × 4          | 0.7             |
| Norma star cloud             | 330      | -1      | ~6 × 4          | 0.75            |
| Scorpius/Ara patch (ζ Sco)   | 345      | 0       | ~8 × 4          | 0.8             |
| Coalsack (dark)              | 303      | -1      | ~7 × 5, biting into the band next to Crux | dust |
| LMC                          | 280.5    | -32.9   | ~11 × 9, own mini bar+blob shape | 0.5 ③ |
| SMC                          | 302.8    | -44.3   | ~5 × 3          | 0.3 ③           |
| M31 (optional)               | 121.2    | -21.6   | ~3 × 1, faint   | 0.15 ③          |

① **The visible peak is NOT (0,0).** The galactic center is dust-obscured in visible
light; the brightest region a camera/eye sees is the Large Sagittarius Star Cloud
below the plane. The bulge row is a broad glow *behind* the rift; the calibration
anchor and the brightest rendered patch is the Large Sgr cloud lobe. Getting this
wrong makes the core a symmetric blob at (0,0) — the single most un-photo-like thing
the core region can do.
② M24 vs Scutum are photographically comparable; table and gate wording must agree
(both ~0.82; the P5 gate names Large Sgr as the top of the staircase).
③ Off-band objects: the skeleton field can never produce them — they exist only as
explicit landmarks. They appear in every southern reference panorama; without them
map-mode blinks would "fail" on features the model doesn't have.

Great Rift spine seed (control points, Cygnus → across the core; per-segment width
and tau vary):
`(84,+1) (62,+2) (45,+3) (30,+3) (17,+4) (5,+6) (0,+3) (354,+1) (350,0)`
— note the spine **continues across ℓ=0 at low latitude** (that crossing is what
hides the geometric center, note ①). Ophiuchus extension:
`(17,+4) → (5,+8) → (353,+17)` (ρ Oph complex, where the Dark River curls toward
Antares). Secondary blob-lanes near the core include a Pipe Nebula analog at
~(0,+4.5), reading Pipe → ρ Oph.

Verification: files present; blurred copy renders correctly; every perspective
reference has a recorded projection note; atlas rows all marked UNTRACED.

Hold point: none beyond file presence — P1 closes only administratively; the real
data gate is P3.

---

## P2 — Foundation port                                        (F1–F4, F16, F17 core, F20 skeleton)

Goal: new `Common.glsl` with v1's proven plumbing plus map mode — **and the full
stack of "things every later gate looks through": sky background and the display
transform.**

Tasks:
- [ ] Port from v1: camera (mouse look, FOV), pixel angular scale, celestial rotation,
      hashes/valueNoise/fbm, blackbody, magnitudeToRadiance, debug scaffolding
      (trimmed enum), NaN guard.
- [ ] **`out`-parameter audit**: v1 pervasively reads fields of `out` struct params
      (`makeBulge`, `makeDisk`, `setMilkyWayUV`, `setMilkyWayMask`,
      `setMilkyWayDetailUV`, `setDustMask`, `setDustDensity`,
      `applyDebugCameraPan`) — undefined behavior in GLSL ES 3.00 that happens to work
      on the current driver. Convert everything ported to `inout` or return-by-value;
      adopt the coding rule for all new code.
- [ ] Galactic frame (F3): parameterized `GALAXY_NORTH` / `GALAXY_CENTER_DIR`
      (artistic default; real J2000 pluggable later). Direction → (ℓ, b) with seam-safe
      longitude handling. **Drop** v1's rectangle-mask/maskUV indirection.
- [ ] **Port Buffer A** (F16: v1 sky gradient + airglow, working code) — every
      perspective gate's black level is set by the sky floor; it must exist before
      P4's first brightness judgment. Intensity re-expressed via the F20 sky-floor
      ratio. (Zodiacal light: explicitly deferred post-v2, alongside day/night cycle.)
- [ ] **Port Buffer D's display chain** (F17 core: EXPOSURE + ACES + gamma + dither —
      v1's working code, bloom OFF for now). Wire the LOOK-block master exposure to it
      immediately, and **reserve a luminance-preserving saturation hook at tonemap
      input** (identity until P10 fills it). **Freeze these parameters** — protocol
      rule 1. (P11 retunes bloom only.)
- [ ] Control panel conventions: one `LOOK` block up top (master exposure, saturation),
      per-layer blocks with intensities as ratios vs the calibration anchor (F20).
      Comment every constant with its unit.
- [ ] Field-function signatures include the **|b| early-out** (smooth gate to zero
      above a latitude threshold) from day one — it's part of the accepted look, not a
      later perturbation. Landmark table stores **precomputed cosA/sinA** per entry
      (not degrees; don't rely on the compiler const-folding `sin()` of table
      entries). Default landmark superellipse power p=2 (no `pow`) unless a row
      visibly needs boxier.
- [ ] DEBUG_MAP_MODE: ignore camera; map fragCoord directly to (ℓ, b) equirect; render
      any layer's field in that projection; lon/lat graticule overlay toggle. Behind
      `#if SHOW_DEBUG` so it **compiles out to zero cost** in the shipped default
      (verified by the perf HUD: SHOW_DEBUG on/off frame times equal within noise).
- [ ] Buffers B/C stubbed to black; Image composites + routes debug.

Verification:
- [ ] Map-mode graticule lines up with the gridded reference panorama in the harness
      **overlay** compare view.
- [ ] Perspective: galactic-equator debug ring sits where the band should; celestial
      rotation carries it rigidly; FOV zoom keeps it stable.
- [ ] Sky background + display transform: dark gradient renders through
      exposure/tonemap; banding absent (dither working).
- [ ] SHOW_DEBUG off == SHOW_DEBUG on frame time (map mode is free when unused).

Hold point: map-mode projection verified against the reference grid BEFORE any atlas
tracing or galaxy authoring. If the projection is off, everything authored on it is
wasted.

Failure checklist: longitude seam artifacts → wrap handling; graticule misaligned →
axis convention (ℓ direction, b sign) — check against the orientation-proofed capture
path before blaming the frame math; sky gradient banding → dither must be inside the
frozen chain.

---

## P3 — Atlas tracing + calibration                            (F19 data, F20)

Goal: every structure row confirmed against the reference; brightness anchors and
ownership split locked. **This is the data gate everything downstream builds on.**

Tasks:
- [ ] Trace every atlas row in map mode (overlay + graticule vs the gridded panorama):
      adjust (ℓ, b), extents, angles until each row's ellipse outlines the actual
      feature. Mark rows TRACED. This includes the rift spine control points and the
      dark landmarks (Coalsack).
- [ ] Astronomy cross-check (the risk register's promised fact-check, now a task):
      any row disagreeing with the panorama is resolved in favor of the panorama
      (fidelity standard = consistency with our chosen reference).
- [ ] Finalize F20 anchors from the references at matched exposure:
      brightest-lobe : Cygnus : anticenter : sky-floor. Anchors are display-space
      ratios measured on capture/reference crops per protocol rule 8.
- [ ] **Decide the Buffer C vs unresolved-starlight ownership split NOW** (not at P9):
      e.g. "Buffer C owns ~70% of the reference band's blurred surface brightness;
      unresolved stars own the remaining granular ~30%." All P4–P8 gates judge
      Buffer C against **its declared share** of the blurred reference; the
      total-brightness gate runs at P9. This kills the double-count → re-tune cascade.

Verification: atlas doc has zero UNTRACED rows; anchors + split recorded at the top
of the atlas doc.

Hold point: no F5/F6/F7 authoring until every row is TRACED and the split is written
down.

Failure checklist: a feature can't be made to line up → projection issue (back to
P2's graticule check), not a data issue; two references disagree → the designated
main panorama wins, note the discrepancy.

---

## P4 — Galaxy skeleton                                        (F5)

Goal: the band's large-scale luminance correct in shape and falloff — no detail.

Tasks:
- [ ] Skeleton field = thin disk + thick disk + bulge glow over (ℓ, b):
      - vertical profile per component (thin ~1–2° half-thickness near center, thick
        ~5–8°), widening handled per-longitude;
      - **longitude luminance profile** as a small 1-D control-point curve — data, not
        noise. It must carry the southern brightening (Centaurus→Norma→Sco/Ara rise
        toward the core) so the fourth quadrant doesn't dim-then-jump;
      - bulge glow: elongated, slightly tilted (bar hint), boxy superellipse profile.
        Remember note ①: this is the broad glow *behind* the rift — its peak will be
        masked by P6's crossing lane, and that's correct.
- [ ] Buffer C renders skeleton luminance × neutral color, through the frozen display
      chain, calibrated to Buffer C's declared share (P3) of the anchors.

Verification: per-component debug views; component isolation toggles.

Reference gate (map mode, vs **blurred** panorama, judged through frozen transform):
- [ ] band vertical thickness at ℓ = 0/±45/±90/180 within ~1.5× of the blurred
      reference's,
- [ ] longitude falloff ordering correct (core region > Sgr/Sct > Cygnus ≈ Carina >
      Cas/Cep > anticenter) with no dim-then-jump in the fourth quadrant,
- [ ] no visible primitive edges (ellipse rims, stripe boundaries) in the blink.

Reference gate (perspective, matched FOV): core-on-horizon framing —
- [ ] band width at the horizon within ~1.5× of reference,
- [ ] the core region is clearly the widest/brightest stretch,
- [ ] sky floor's black level comparable to the reference's sky.

Hold point: skeleton accepted in BOTH projections before landmarks.

Failure checklist: "fog stripe" → thick:thin ratio; wrong width at some ℓ → add a
control point; can't match falloff → check you're comparing against the *blurred*
copy at Buffer C's *declared share*, not the raw total.

---

## P5 — Landmark star clouds                                   (F6 — identity layer)

Goal: the bright patches that make it *the* Milky Way.

Tasks:
- [ ] Landmark list as const array `{lonLat, radii, cosA, sinA, brightness, softness}`
      — soft rotated ellipses summed into the field's landmark term. Budget: ≤ 16
      entries (now includes LMC/SMC/M31), p=2 default, a few ALU each, no noise.
- [ ] Author in map mode against the TRACED atlas: place, size, weight each row.
- [ ] Landmarks are part of the same field function (stars will see them in P9).

Verification: landmark-only debug view; toggling one row moves exactly one patch.

Reference gate (map mode, blurred panorama):
- [ ] every atlas row present at its traced position — and no invented patches,
- [ ] brightness ordering: Large Sgr cloud is the single brightest patch; longitude
      sequence core-region → M24 → Scutum reads as a descending-then-comparable
      staircase,
- [ ] LMC/SMC present off-band (southern framing),
- [ ] a person who knows the sky names Sagittarius, Scutum, Cygnus unprompted.

Reference gate (perspective, matched FOV): core framing — the staircase above reads;
Cygnus cloud elongated along the band, not a round blob.

Hold point: landmark placement accepted before ANY dust work (dust carves *between*
landmarks; if landmarks move later, dust is re-traced).

Failure checklist: patches read as stickers → softness/feathering into skeleton; a
patch won't match → its atlas row is wrong (data, not knobs) — back to P3 for that
row.

---

## P6 — Great Rift dust spine                                  (F7)

Goal: the dark anatomy — the single feature that most breaks "glowing fog."

Tasks:
- [ ] Rift spine from the TRACED control points (including the **crossing at ℓ=0**,
      note ①): polyline distance field in map space, per-segment width + optical
      depth; Ophiuchus extension chain to ρ Oph (353,+17); secondary blob-lanes near
      the core (Pipe analog ~(0,+4.5)); Coalsack as dark ellipse biting into the band
      at (303,−1).
- [ ] Extinction: `light *= exp(-tau)`, applied to skeleton + landmarks; never to
      Buffer A sky/airglow. **Analytic tau (spine geometry only) goes into the cheap
      field variant; the fbm-textured tau (P7) stays Buffer-C-only.**
- [ ] tau also drives `starDensityMult` in the cheap variant (consumed in P9).

Verification: dust-tau heatmap debug; extinction-off toggle.

Reference gate (map mode, blurred panorama):
- [ ] band visibly splits from Cygnus through Aquila,
- [ ] the visible peak lands on the Large Sgr cloud lobe *below* the lane — NOT a
      symmetric blob centered at (0,0),
- [ ] Coalsack reads as a hole in the band next to Crux, not a smudge under it,
- [ ] silhouette (not texture) of every dark shape matches the blink.

Reference gate (perspective): summer-triangle framing — band splits into two rails
around Aquila as in photos.

Hold point: rift silhouette accepted before adding noise texture (P7). A noisy wrong
shape is much harder to diagnose than a clean wrong shape.

Failure checklist: gray stripe → tau too uniform (vary along spine); too crisp →
per-segment width/feather; band cut in half everywhere → b-values off — re-trace
those control points (data, not knobs).

---

## P7 — Dust texture + reddening                               (F8)

Goal: lanes become ragged, organic, warm-edged. (Texture verdicts are provisional
until stars exist — see gate scope.)

Tasks:
- [ ] Modulate Buffer C's tau with 2-scale anisotropic fbm (stretched along the band),
      seam-safe galactic coords, small domain warp. Octave budget ≤ 4 + ≤ 3 (FAST
      drops one each). **Buffer C only** — the cheap variant keeps analytic tau.
- [ ] Reddening: per-channel extinction `exp(-tau * vec3(kR,kG,kB))`, kB > kG > kR
      (dust extinguishes blue most) — lane edges go warm brown at astrophoto exposure
      for free. Applied to extinction only, never to emission.
- [ ] Faint plane-proximity dust freckling off-spine.

Verification: texture-only debug; temporal stability check (protocol rule 7).

Reference gate — scoped to what is decidable without stars:
- [ ] lane-edge feature size (in degrees, map mode) matches the reference's raggedness
      scale,
- [ ] modulation stays within its clamp range (no black holes, no erased rift),
- [ ] brown edge tint visible at astrophoto exposure, gone at naked-eye exposure
      (exposure knob exists since P2),
- [ ] stability check passes.
The "reads as torn like the photo" judgment is explicitly DEFERRED to P9's fusion
gate, where the grain that photos actually have (stars) exists.

Hold point: the four checks above pass in the Aquila crop before mottling starts.

Failure checklist: TV static → frequency down an octave; visible fbm grid → more
warp / rotate anisotropy; everything reddens → reddening leaked onto emission.

---

## P8 — Star-cloud mottling                                    (F9)

Goal: the bright band itself gets patchy (integrated starlight variance).
Amplitude is provisional until P9's ownership rebalance.

Tasks:
- [ ] Brightness-only multiplier ~[0.75 .. 1.25], 1–2 octave low-freq fbm in galactic
      coords, clamped, slightly stronger near the plane. Buffer C only.

Verification: mottle-only debug; stability check.

Reference gate — decidable-without-stars scope:
- [ ] mottle feature size (degrees, map mode) matches the blurred reference's patch
      scale,
- [ ] clamp range respected,
- [ ] stability check passes.
"Reads as star clouds, not noise" is judged at P9's fusion gate.

Hold point: stability + scale checks pass before the stars port begins.

Failure checklist: sparkle/shimmer → frequency too high; "dirty" look → range too
wide; visible tiling → domain too small.

---

## P9 — Stars ported + coupled to the galaxy                   (F12, F13, F15)

Goal: stars and band fuse into one object. **This milestone re-gates the P7/P8
texture verdicts with grain present.**

Tasks:
- [ ] Port Buffer B from v1 (grid starfield, PSF, blackbody, extinction, twinkle,
      unresolved starlight) behind a clean generation interface (future catalog
      hook). Fix the `out`-param pattern while porting.
- [ ] **Coupling (F13), perf-constrained by design:** evaluate
      `evalGalaxyFieldCheap` **once per pixel direction**; its `starDensityMult`
      multiplies star probability across the whole 3×3 cell loop and the 4 unresolved
      patches (the neighborhood spans ~0.5° — field constant across it). Band/bulge/
      landmarks raise density; analytic tau lowers it (density floor, not zero — a
      few foreground stars survive in front of the rift).
- [ ] Rebalance to the P3 ownership split: Buffer C keeps its declared share;
      unresolved starlight supplies the granular remainder. Kill v1's
      `STAR_UNRESOLVED_INTENSITY_SCALE 10.0` hack — intensity comes from the ratios.
- [ ] Twinkle applies to resolved stars only, never unresolved light.

Verification: stars-only / galaxy-only / combined captures; density debug heatmap;
per-buffer ms re-measured (coupling must not blow the budget — this is where the
review predicted it breaks if the cheap-variant rule is ignored).

Reference gate (perspective + raw panorama now, 1:1 crops for density):
- [ ] star density visibly tracks the band and thins in the rift (1:1 crop vs
      reference crop at matched framing),
- [ ] total band brightness now matches the raw reference (the P3 split's total-gate),
- [ ] combined image stops reading as "stars layer + glow layer",
- [ ] re-gate P7/P8: dust raggedness and mottling read as star-cloud texture with
      grain present.

Hold point: the fusion gate — do not start color/look until a core-region
side-by-side genuinely holds up per the four checks above.

Failure checklist: band outshines stars → C exceeding its declared share; rift full
of stars → density floor too high; shimmer over the band → twinkle leaked to
unresolved light; frame time jumped → full field or fbm leaked into Buffer B.

---

## P10 — Color + look model                                    (F10, F11)

Goal: astrophoto-grade color, honest when dialed down.

Tasks:
- [ ] Color weights from the field: warm yellow bulge/core glow, neutral-cool disk,
      brown dust edges (from P7), slightly blue young thin-disk regions (Cygnus).
      Color varies at LOWER frequency than luminance (anti-"painted" rule).
- [ ] LOOK saturation control: luminance-preserving, applied inside the frozen chain's
      designated slot (input to tonemap — the slot was reserved in P2; the transform's
      curve itself does not change).
- [ ] H-II accents (F11): 3–5 tiny warm-pink soft blobs from the atlas (Lagoon ~(6,-1),
      Carina, North America region near Deneb), intensity tied to the saturation
      control so they vanish toward naked-eye.

Verification: color-weights false-color debug; exposure sweep captures (3 stops).

Reference gate:
- [ ] astrophoto framing vs reference at matched exposure: hue direction correct in
      every region (core warm, disk neutral-cool, lanes brown; never neon),
- [ ] naked-eye exposure vs the enhanced-naked-eye reference: nearly colorless, band
      structure still reads, sky floor + airglow still subtle,
- [ ] H-II accents findable when looked for, invisible otherwise.

Hold point: exposure-sweep captures approved at BOTH astrophoto and naked-eye
settings before bloom retune.

Failure checklist: painted look → color frequency too high; pink blobs obvious →
halve them; naked-eye setting still colorful → saturation control not
luminance-preserving.

---

## P11 — Post: bloom retune                                    (F17 remainder, F18)

Goal: v1's bloom, retuned for the calibrated HDR ranges. (Exposure/tonemap/gamma/
dither have been frozen since P2 — they do not change here.)

Tasks:
- [ ] Re-enable v1's soft-threshold bloom; retune threshold/intensity so it catches
      bright stars + the brightest core lobe only.
- [ ] Consider analytic PSF glare tail in Buffer B for the brightest stars (keeps a
      future single-pass option open; skip if bloom alone passes).

Verification: bloom-only view; HDR heatmap (headroom exists); dither banding check
on the sky gradient (1:1 crops).

Reference gate: bright-star halos match reference photo scale (small!); no banding at
astrophoto exposure.

Hold point: bloom gate passed before perf work.

Failure checklist: halos on the whole band → threshold below the band's calibrated
HDR level; bloom differs between harness and Shadertoy → sampler defaults (P0) —
check filter/wrap pinning.

---

## P12 — Performance + quality tiers                           (F21)

Goal: honest "fast," measured. (No reference gate; gates on numbers.)

Tasks:
- [ ] Measure per-buffer cost via buffer-toggle deltas at **1920×1080 canvas**; record
      in `V2 Perf Notes.md` as **ms and ms/Mpx**, alongside the method used and the
      P0 v1 baseline.
- [ ] Budget: full pipeline ≤ ~1.5× the recorded v1 baseline at HIGH; FAST ≤ 0.6× of
      HIGH. (ms/Mpx is the portable number; fullscreen on a 4K/HiDPI display is ~4×
      the pixels of 1080p — absolute ms will not "hold", ms/Mpx should.)
- [ ] Tiers: FAST/MED/HIGH via octave counts, star neighbor radius, unresolved
      samples, bloom taps. One `#define QUALITY`.
- [ ] Optimization only against measurements (verify the P2 |b| early-out actually
      fires; skip dust fbm where spine tau ≈ 0; etc.). Any optimization that changes a
      pixel visibly re-runs the affected milestone's gate (captures in tuning-log make
      this a quick blink check).

Verification: tier captures identical in composition; measured deltas recorded;
SHOW_DEBUG-off still free.

---

## P13 — Shadertoy port check + final QA

Goal: the paste works, first try.

Tasks:
- [ ] Paste all six tabs into a real Shadertoy draft; wire channels (A→ch0 etc.);
      confirm compile + visual match against a harness capture at same iTime/iMouse;
      confirm ms/Mpx on Shadertoy is within ~20% of the harness number at the same
      canvas resolution.
- [ ] **Second-environment check**: run on at least one other machine/GPU/browser (or
      a strict validator) — the harness and Shadertoy share one driver stack locally,
      so same-driver undefined behavior (the class of bug the `out`-param audit
      targets) is structurally invisible to every earlier gate.
- [ ] Defaults sweep: DEBUG off, QUALITY=MED, astrophoto look; mouse-drag correct;
      resize safe.
- [ ] Regression sweep: every debug mode renders; NaN guard never fires.
- [ ] Header comment block per tab: what it is, controls, license/attribution note
      for reference data.
- [ ] Append a completion status table to `V2 Features.md` (F# → milestone → status);
      write `README.md` (what each file is, how to paste, the look knobs).

Exit criteria (project "done"): a person who knows the night sky, shown the Shadertoy
at astrophoto exposure, identifies the core region, Scutum, Cygnus, and the Great
Rift unprompted — and the recorded ms/Mpx holds on Shadertoy at matched resolution.

---

## 3. Risk register (where tuning could stall again → planned response)

| Risk | Mitigation |
|---|---|
| Map projection subtly wrong → all authoring poisoned | P0 orientation test pattern; P2 hold point: graticule-vs-gridded-panorama overlay check before any authoring |
| Landmark/rift data wrong (memory-seeded) | P3 tracing milestone: every row TRACED against the panorama before use; astronomy corrections already applied to the seed (visible peak = Large Sgr cloud, rift crosses ℓ=0, Coalsack/Cygnus fixed, LMC/SMC added) |
| Display transform changes late → all brightness gates re-open | Transform ported and FROZEN in P2; every gate judged through it (protocol rule 1) |
| Skeleton/landmarks/unresolved-stars double-count brightness | Ownership split decided at P3; P4–P8 judge Buffer C against its declared share; total gate at P9 |
| Undecidable gates → silent vibes-tuning | Every gate is a checklist of pointable blink-test features; geometry adjudicated in map mode only; perspective refs have recorded projections |
| Noise layers reintroduce "procedural fog" | Structure-is-data rule: noise only modulates existing structure within clamps; any new large shape must be an atlas entry |
| Coupling blows the perf budget (fbm in two buffers) | Cheap field variant (analytic tau, no fbm) evaluated once per pixel in Buffer B — a P9 design constraint, not a P12 retrofit |
| Same-driver GLSL UB ships invisibly | `out`-param audit + coding rule (P2); second-environment check (P13) |
| Perf regression sneaks in layer by layer | v1 baseline recorded at P0; per-milestone ms recorded at acceptance; buffer-toggle methodology documented |
| Shadertoy dialect/sampler surprise at the end | P0 pins GLSL version, RGBA32F, linear/clamp samplers, both float extensions; P0 self-hosting gate runs v1 unmodified (minus debug defines) |
