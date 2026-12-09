// ============================================================================
// Milky Way v3 — Common (shared by every Shadertoy tab)
// ============================================================================
// P2 foundation (2026-07-11): control panel, math/hash/fbm, color, camera,
// celestial rotation, galactic frame, display transform (FROZEN), debug +
// map-mode helpers. Ported deliberately from v2 (validated there, incl. the
// post-gamma dither amendment). NO galaxy field code lives here — P4 owns it.
//
// CONVENTIONS every phase must follow (details in harness/phases/README.md):
//
// 1. Every tunable constant is guarded so the harness tuning panel can
//    override it with a live uniform while the Shadertoy paste still works:
//        #ifndef HARNESS_TUNING
//        #define NAME value        // unit — one-line meaning
//        #endif
//    One guard block per constant. The matching slider is declared in that
//    phase's file under harness/phases/.
//
// 2. Phase gating: code for phase N is wrapped in
//        #if GALAXY_PHASE >= N
//    so the harness phase dropdown can rewind the shader to any build stage.
//    P2 is the rewind floor: below 2 the tab files fall back to black stubs.
//
// 3. Never read a field of an `out` parameter (GLSL ES 3.00 UB) — use
//    `inout` or return-by-value.
//
// 4. Layer intensities are RATIOS vs the calibration anchor (section 3).
//
// 5. Debug features live behind #if SHOW_DEBUG and must compile out to zero
//    cost when SHOW_DEBUG is 0.
// ============================================================================

#ifndef GALAXY_PHASE
#define GALAXY_PHASE 99            // paste default: everything built so far
#endif

//==================================================================
//                        --- CONSTANTS ---
//==================================================================

const float PI      = 3.14159265358979323846;
const float TAU     = 6.28318530717958647692;
const float HALF_PI = 1.57079632679489661923;

const float EPSILON_4  = 1e-4;
const float EPSILON_12 = 1e-12;

const vec3 ORIGIN       = vec3(0.0);
const vec3 AXIS_FORWARD = vec3(0.0, 0.0, -1.0);
const vec3 AXIS_UP      = vec3(0.0, 1.0, 0.0);
const vec3 AXIS_RIGHT   = vec3(1.0, 0.0, 0.0);

const float MAX_ABS_PITCH = HALF_PI - EPSILON_4;

const vec3 BLACK   = vec3(0.0);              // stub buffers render this
const vec3 MAGENTA = vec3(1.0, 0.0, 1.0);    // ERROR_COLOR (NaN guard)

//==================================================================
//                    --- MAIN CONTROL PANEL ---
//==================================================================

/*------------------------------------------
  1. LOOK — the master knobs (F10)
--------------------------------------------*/

// LOOK_EXPOSURE stays a LIVE slider permanently (user decision, P2 approval
// 2026-07-11). The value accepted at each phase gate is the calibration
// exposure — moving it afterwards re-opens every earlier brightness gate.
#ifndef HARNESS_TUNING
#define LOOK_EXPOSURE    1.25  // linear gain before tonemap, like camera ISO.
                               // ~1.25 astrophoto | ~0.35 enhanced naked-eye
#endif

#define LOOK_SATURATION  1.0   // luminance-preserving hook; 1.0 = identity.
                               // FROZEN until P10 fills it (then it gets its
                               // slider; the hook is wired now so the frozen
                               // chain's shape never changes).

/*------------------------------------------
  2. DISPLAY TRANSFORM — FROZEN at P2
  (tuning protocol rule 1: every gate is judged through this chain;
  changing anything here re-opens every previously accepted gate)
--------------------------------------------*/

#define DISPLAY_GAMMA   2.2    // sRGB display standard — locked
#define DISPLAY_DITHER  1      // ±0.5 display LSB (1/255 peak-to-peak) hash
                               // dither applied AFTER gamma — locked ON.
                               // (v2 amendment: pre-gamma dither lifted true
                               // black to ~10/255 through the gamma curve.)

/*------------------------------------------
  3. CALIBRATION (F20)
  Anchor: surface brightness of the LARGE SAGITTARIUS STAR CLOUD (ℓ 3.2°,
  b −3.1°) = 1.0 in HDR units. Every layer's intensity is a ratio against
  it. Reference DISPLAY-space numbers, re-measured 2026-07-11 on the P2
  briefing captures (patch means, 0..1 luma):
    raw ESO panorama:  anchor 0.670 | dark-sky floor 0.040 (median of six
                       patches at |b| 44–55°) | floor/anchor 0.060
    blurred panorama:  anchor 0.608 | floor 0.041 | floor/anchor 0.067
  (v2 had recorded floor/anchor 0.076 on a different patch set.)
  Always measured POST-tonemap on captures (protocol rule 8), never baked
  into linear HDR.
--------------------------------------------*/

#define CAL_ANCHOR_HDR  1.0    // HDR luminance of the anchor patch

/*------------------------------------------
  4. CAMERA
--------------------------------------------*/

#define CAMERA_START_POSITION     ORIGIN
#define CAMERA_START_TARGET       AXIS_FORWARD
#define CAMERA_START_UP           AXIS_UP

#define CAMERA_START_FOV_DEGREES  46.0  // matched to the core reference photo
                                        // (18mm APS-C) for P4+ perspective gates
#define CAMERA_MIN_FOV_DEGREES    10.0
#define CAMERA_MAX_FOV_DEGREES    120.0

#define CAMERA_MOUSE_YAW_RANGE    180.0  // degrees of yaw across full mouse drag
#define CAMERA_MOUSE_PITCH_RANGE  87.0   // degrees of pitch

/*------------------------------------------
  5. CELESTIAL SPHERE (rigid sky rotation)
--------------------------------------------*/

#define CELESTIAL_SPHERE_LATITUDE  40.0   // observer latitude, degrees
#define CELESTIAL_SPHERE_AZIMUTH   30.0   // where "north" points, degrees
#define CELESTIAL_SPHERE_SPEED     0.0    // radians per second of sky rotation.
                                          // 0 during authoring (stable view for
                                          // reference comparison) — restore
                                          // ~0.005 at the P13 defaults sweep.

/*------------------------------------------
  6. SKY — Buffer A (P2)
  Each component is level × chroma. The chroma triple is LUMINANCE-
  NORMALIZED in the shader, so R/G/B change hue only — the level knob owns
  brightness outright and reads directly against the display-luma targets
  in section 3. Defaults are v2's validated colors re-expressed exactly.
--------------------------------------------*/

#ifndef HARNESS_TUNING
#define SKY_ZENITH_L          0.00089 // HDR luminance of the overhead sky floor
#endif
#ifndef HARNESS_TUNING
#define SKY_ZENITH_R          0.26    // zenith chroma, red (hue only)
#endif
#ifndef HARNESS_TUNING
#define SKY_ZENITH_G          0.47    // zenith chroma, green (hue only)
#endif
#ifndef HARNESS_TUNING
#define SKY_ZENITH_B          1.0     // zenith chroma, blue (hue only)
#endif
#ifndef HARNESS_TUNING
#define SKY_HORIZON_L         0.00365 // HDR luminance of the horizon haze
#endif
#ifndef HARNESS_TUNING
#define SKY_HORIZON_R         0.40    // horizon chroma, red (hue only)
#endif
#ifndef HARNESS_TUNING
#define SKY_HORIZON_G         0.80    // horizon chroma, green (hue only)
#endif
#ifndef HARNESS_TUNING
#define SKY_HORIZON_B         1.0     // horizon chroma, blue (hue only)
#endif
#ifndef HARNESS_TUNING
#define SKY_GRADIENT_POW      0.4     // altitude blend curve: 1 = linear,
                                      // <1 = zenith color takes over low
                                      // (haze hugs the horizon)
#endif
#ifndef HARNESS_TUNING
#define SKY_AIRGLOW_L         0.0023  // HDR luminance of the airglow band peak
#endif
#ifndef HARNESS_TUNING
#define SKY_AIRGLOW_TIGHTNESS 15.0    // gaussian tightness; 0 = floods the
                                      // whole sky, larger = narrower band
#endif
#ifndef HARNESS_TUNING
#define SKY_AIRGLOW_CENTER    0.15    // altitude fraction of the band peak
                                      // (sin of elevation; 0.15 ≈ 8.6° up)
#endif
#ifndef HARNESS_TUNING
#define SKY_AIRGLOW_R         0.25    // airglow chroma, red (hue only)
#endif
#ifndef HARNESS_TUNING
#define SKY_AIRGLOW_G         1.0     // airglow chroma, green (hue only)
#endif
#ifndef HARNESS_TUNING
#define SKY_AIRGLOW_B         0.75    // airglow chroma, blue (hue only)
#endif

/*------------------------------------------
  7. GALAXY FRAME (F3) — the frame only; field code arrives with P4.
  Parameterized: artistic default now, real J2000 pluggable later.
--------------------------------------------*/

#define GALAXY_NORTH_DIR   AXIS_UP       // galactic plane normal (celestial space)
#define GALAXY_CENTER_DIR  AXIS_FORWARD  // toward galactic center (projected in-plane)

/*------------------------------------------
  8. GALAXY SKELETON — Buffer C (P4) — ACCEPTED 2026-07-13
  The pre-extinction starlight glow: the combined light of the unresolved
  stellar disk + bulge + nucleus, BEFORE any dust. Neutral color until
  P10. DESIGN DECISION (user, 2026-07-13, matching the v2 rebuild
  lesson): this layer is authored to the near-IR TRUTH (2MASS shape —
  what the galaxy actually emits), NOT to the visible photo. The visible
  band's along-band structure (southern brightening, dim northern
  stretch, hidden nucleus) is dust + landmarks and arrives in P5/P6 —
  P6 derives its broad extinction from the measured gap between this
  glow and the blurred panorama (glow >= visible envelope over 97.5% of
  the band at acceptance; dust only ever REMOVES light). The 70%-share
  photo targets (section 3 anchors) therefore gate the P6 OUTPUT, not
  this layer alone.
  Tuning order = declaration order in harness/phases/p04-skeleton.js:
  layer gain/window -> thick halo (outermost) -> thin ridge ->
  along-band curve -> bulge -> nucleus.
  Defaults = the user's ACCEPTED tune (snapshot shape-test-2-claude,
  baked 2026-07-13; earlier visible-envelope seed fit retired).
--------------------------------------------*/

// Layer toggle (harness topbar "layers" row; README §Layer toggles).
// Shadertoy-paste default: layer on.
#ifndef PHASE_ENABLE_4
#define PHASE_ENABLE_4 1
#endif

// Per-layer exposure trim (2026-07-13, user request): multiplies ONLY this
// layer's light, BEFORE the shared master exposure (P2 owns the camera).
// A viewing/comparison aid — judge gates at 1.0; at bake any non-1.0
// value is folded into the real brightness knobs, so shipped = 1.0.
#ifndef HARNESS_TUNING
#define P4_LAYER_GAIN 1.0
#endif

// Layer window — the skeleton's latitude extent. Promoted to sliders
// 2026-07-12 (user hit it as an invisible ceiling on the halo height:
// anything past the window edge is clipped). Also the field's early-out,
// so wider = slightly more GPU (P12 tiers it).
#ifndef HARNESS_TUNING
#define GALAXY_MAX_ABS_LAT_DEG 52.0  // window edge: field is zero beyond |b| (deg)
#endif
#ifndef HARNESS_TUNING
#define GALAXY_LAT_FADE_DEG     7.0  // width of the fade-to-zero band ending
                                     // at the edge (kills hard rectangle edges)
#endif
// A feature thinner than ~one map pixel cannot be drawn as shape — it
// renders AT this size with proportionally less light, so tapers FADE out
// instead of aliasing into a hard 1px line / bright tip (v2 lesson).
#define GALAXY_MIN_DRAW_DEG 0.15

/* --- thick-disk halo: the faint wide envelope the whole band sits in.
   sech^2 vertical profile, own along-band dimming law. Must never lift
   the |b| > 40 sky floor (that light belongs to Buffer A + P9 stars). */
#ifndef HARNESS_TUNING
#define GALAXY_THICK_H_CORE_DEG  16.7   // halo sech^2 half-thickness at the core (deg)
#endif
#ifndef HARNESS_TUNING
#define GALAXY_THICK_PEAK_HDR    0.029  // halo HDR peak on the plane at lon 0
#endif
#ifndef HARNESS_TUNING
#define GALAXY_THICK_H_ANTI_DEG  11.6   // ... and at the anticenter
#endif
#ifndef HARNESS_TUNING
#define GALAXY_THICK_ANTI_DIM    0.43   // how much the halo dims by the
                                        // anticenter (0 = uniform; on-switch)
#endif
#ifndef HARNESS_TUNING
#define GALAXY_THICK_FALLOFF_DEG 27.8   // e-folding length of that dimming
                                        // (inert while ANTI_DIM is 0)
#endif

/* --- thin-disk ridge: the sharp bright spine along b = 0. sech^p =
   sharp crest with soft exponential shoulders (edge-on sheet of stars);
   a gaussian's flat top reads as "blurry gradient, not an object".
   The ridge is a 2-D STADIUM shape (re-ported from v2 2026-07-12 after
   the pointed-lemon defect resurfaced in user tuning): its falloff
   distance combines |b| (in local ridge heights) with the longitude
   EXCESS past the band's half-length (in end-softness units), so ends
   are rounded and fade radially. Heights shape THICKNESS only — a
   height reaching zero fades the ridge out (min-draw guard), it can
   never pinch it into a bright tip; the band's END lives in the
   half-length + end-softness knobs and ONLY there. */
#ifndef HARNESS_TUNING
#define GALAXY_THIN_H_CORE_DEG   3.43   // ridge sech^p half-thickness at the core (deg)
#endif
#ifndef HARNESS_TUNING
#define GALAXY_DISK_PEAK_HDR     0.121  // ridge HDR peak at lon 0 (curve = 1 there)
#endif
#ifndef HARNESS_TUNING
#define GALAXY_THIN_H_ANTI_DEG   2.49   // ... at the anticenter (accepted tune
                                        // narrows outward, per the IR shape)
#endif
#ifndef HARNESS_TUNING
#define GALAXY_DISK_HALF_LEN_DEG 50.3   // where the ridge's bright bar ends, in
                                        // degrees of longitude each way from
                                        // the core (180 = no end / full wrap);
                                        // accepted: the IR band's bright bar
#endif
#ifndef HARNESS_TUNING
#define GALAXY_DISK_END_SOFT_DEG 20.0   // how far past the end the light takes
                                        // to fade (deg along the band); with
                                        // the local height it sets the corner
                                        // radius of the stadium's rounded ends
#endif
#ifndef HARNESS_TUNING
#define GALAXY_THIN_SHAPE        1.3    // sech exponent p on the combined
                                        // distance: 2 = physical sheet; lower =
                                        // foggier, higher = harder crest/ends
#endif

/* --- along-band brightness curve: 12 control points every 30 deg of
   longitude, wrapped Catmull-Rom, ratios vs the core point; applies to
   the thin ridge only (the halo has its own dimming law above).
   ACCEPTED values are authored to the IR shape (near-uniform along the
   bright bar — the pre-extinction disk really is that even). The
   visible band's along-band structure (southern brightening, dim
   northern stretch) is dust and arrives via P6's derived extinction —
   do NOT re-fit these points to the photo (that double-books the dust;
   the retired 2026-07-12 seed fit did exactly that). */
#ifndef HARNESS_TUNING
#define GALAXY_LON_000 0.624   // @0 core
#endif
#ifndef HARNESS_TUNING
#define GALAXY_LON_030 1.00    // @30 Aquila
#endif
#ifndef HARNESS_TUNING
#define GALAXY_LON_060 0.637   // @60 Cygnus
#endif
#ifndef HARNESS_TUNING
#define GALAXY_LON_090 1.26    // @90 Cepheus
#endif
#ifndef HARNESS_TUNING
#define GALAXY_LON_120 1.00    // @120 Cassiopeia
#endif
#ifndef HARNESS_TUNING
#define GALAXY_LON_150 1.00    // @150 Perseus
#endif
#ifndef HARNESS_TUNING
#define GALAXY_LON_180 1.00    // @180 anticenter
#endif
#ifndef HARNESS_TUNING
#define GALAXY_LON_210 1.00    // @210 Monoceros
#endif
#ifndef HARNESS_TUNING
#define GALAXY_LON_240 1.00    // @240 Puppis
#endif
#ifndef HARNESS_TUNING
#define GALAXY_LON_270 0.842   // @270 Vela
#endif
#ifndef HARNESS_TUNING
#define GALAXY_LON_300 0.85    // @300 Crux
#endif
#ifndef HARNESS_TUNING
#define GALAXY_LON_330 1.00    // @330 Norma
#endif

/* --- bulge + bar as ONE body (v2-validated shape): a tilted, elongated
   central swelling. One distance metric — boxy contours near the middle
   (the IR bulge is boxy) relaxing to elliptical outward — so no seams,
   no printed box edges. Radial law: a gaussian falloff (the accepted
   tune is a soft swelling; the old cusp machinery was removed at bake
   2026-07-13 — it was inert at the accepted values, and the compact
   central climb is the NUCLEUS component's job now). Authored symmetric
   at (0,0), pre-extinction: P6's rift crossing carves the observed
   displaced centroid. */
#ifndef HARNESS_TUNING
#define GALAXY_BULGE_R_LON_DEG  2.07   // bulge unit radius along the plane (deg)
#endif
#ifndef HARNESS_TUNING
#define GALAXY_BULGE_R_LAT_DEG  1.0    // ... across the plane (~2:1 flat, IR)
#endif
#ifndef HARNESS_TUNING
#define GALAXY_BULGE_PEAK_HDR   0.13   // bulge HDR peak
#endif
#ifndef HARNESS_TUNING
#define GALAXY_BULGE_TILT_DEG  -2.0    // bar hint: slight tilt vs the plane
#endif
#ifndef HARNESS_TUNING
#define GALAXY_BULGE_BOXINESS   2.6    // superellipse exponent near the middle
                                       // (2 = pure ellipse)
#endif
#ifndef HARNESS_TUNING
#define GALAXY_BULGE_BOX_RELAX_R 1.2   // contours fully elliptical past 2x this
#endif
#ifndef HARNESS_TUNING
#define GALAXY_BULGE_OUTER_R    7.15   // gaussian falloff radius (bulge-radius
                                       // units) — the bulge's radial law, and
                                       // the sky-veil guard (v2 P7f lesson)
#endif

/* --- nucleus: the compact central blaze — its OWN additive component
   (split out 2026-07-13: the bulge's cusp coupled the center's brightness
   to the whole bulge's radial law, so the bright center could not be
   tuned without reshaping an already-tuned bulge). Physically real: the
   Galaxy has a distinct nuclear bulge/star cluster sitting on top of the
   big bulge (visible as the compact white core in
   cobe-dirbe-bulge-nir.png). Independent radius, flatness, brightness,
   falloff — touching these never moves the bulge. */
#ifndef HARNESS_TUNING
#define GALAXY_NUC_R_DEG        1.49   // nucleus radius (deg) along the plane
#endif
#ifndef HARNESS_TUNING
#define GALAXY_NUC_PEAK_HDR     0.559  // nucleus HDR peak (adds on the bulge;
                                       // bright — this is the IR blaze, and
                                       // P6's dust hides most of it in visible)
#endif
#ifndef HARNESS_TUNING
#define GALAXY_NUC_FLAT         0.767  // across/along axis ratio (1 = round)
#endif
#ifndef HARNESS_TUNING
#define GALAXY_NUC_SHAPE        0.65   // falloff exponent (sech^p): lower =
                                       // foggier, higher = tighter blaze
#endif

/*------------------------------------------
  8b. LANDMARK STAR CLOUDS — Buffer C (P5) — ACCEPTED 2026-07-13
  (accepted look = these file defaults, the calibrated seeds; the user
  kept them unchanged — judged pre-dust for placement/elongation/ordering,
  amplitudes settle at P6 per the P4 decision.)
  The identity layer: the discrete bright star clouds that make the band
  recognizable as THE Milky Way, from the TRACED atlas
  (V2 Landmark Atlas.md) — soft rotated ellipses in map space, ADDED onto
  the P4 glow. Geometry (position/extents/PA) is DATA and lives in the
  const arrays below ("a patch won't match → its atlas row is wrong —
  data, not knobs"); only the per-cloud weights and the global size/edge
  knobs are tunable. Off-band objects (LMC/SMC/M31) are separate galaxies:
  the landmark field is evaluated over the WHOLE sky, independent of the
  skeleton's latitude window. P9's stars sample this same field.
  Weights are the cloud's own light ABOVE its local band background
  (atlas peak − bg). Defaults = calibrated seeds (2026-07-13): atlas
  contrast × 0.70 Buffer-C share, pushed through the INVERSE frozen
  display transform on each cloud's measured pre-dust pedestal. Judged at
  P5 for shape/position/contrast-ordering only; absolute levels settle at
  P6 (pre-extinction stack reads bright until the dust lands), where a
  weight re-trim pass is EXPECTED. P6 note: extinction applies to the
  skeleton only — these weights are photo-measured, i.e. already
  post-extinction (v2 precedent).
  Tuning order = declaration order in harness/phases/p05-landmarks.js:
  layer gain -> size scale (birth) + edge softness -> weights walking
  core→north (Sgr M24 Sct Aql Cyg), core→south (Sco Nor Cen Car),
  off-band (LMC SMC M31).
--------------------------------------------*/

// Layer toggle (harness topbar "layers" row; README §Layer toggles).
// Shadertoy-paste default: layer on.
#ifndef PHASE_ENABLE_5
#define PHASE_ENABLE_5 1
#endif

// Per-layer exposure trim (P4 convention): multiplies ONLY this layer's
// light. A viewing aid — judge gates at 1.0; non-1.0 folded into the
// weights at bake, so shipped = 1.0.
#ifndef HARNESS_TUNING
#define P5_LAYER_GAIN 1.0
#endif

/* --- global shape (shared by all twelve clouds) --- */
#ifndef HARNESS_TUNING
#define P5_SIZE_SCALE 1.0     // scales every traced ellipse's extents;
                              // 1.0 = the atlas trace, 0 = layer absent
#endif
#ifndef HARNESS_TUNING
#define P5_EDGE_P     2.0     // falloff exponent: exp(-2 r^p), r in traced
                              // extents. 2 = gaussian (the moment fits'
                              // implied profile; v2-validated). Lower =
                              // foggier feather into the glow, higher =
                              // harder-edged "sticker".
#endif

/* --- per-cloud weights: HDR added at the cloud's center (additive on
   the glow, anchor-relative). Comments: traced contrast (peak−bg)/255. --- */
#ifndef HARNESS_TUNING
#define P5_W_SGR 0.0401        // Large Sagittarius cloud (P6 re-trim: all in-band
                              // weights re-seeded on the post-dust
                              // staircase, 2026-07-13 — the settlement
                              // the P4/P5 handoffs deferred to P6) — Δ 61/255, THE
                              // brightest patch in the sky (staircase #1)
#endif
#ifndef HARNESS_TUNING
#define P5_W_M24 0.0101        // M24 small Sgr cloud — Δ 24/255
#endif
#ifndef HARNESS_TUNING
#define P5_W_SCT 0.022        // Scutum cloud — Δ 42/255
#endif
#ifndef HARNESS_TUNING
#define P5_W_AQL 0.012        // Aquila patches — Δ 31/255
#endif
#ifndef HARNESS_TUNING
#define P5_W_CYG 0.017        // Cygnus cloud — Δ 25/255
#endif
#ifndef HARNESS_TUNING
#define P5_W_SCO 0.0072        // Scorpius/Ara patch — Δ 44/255
#endif
#ifndef HARNESS_TUNING
#define P5_W_NOR 0.0329        // Norma cloud — Δ 36/255
#endif
#ifndef HARNESS_TUNING
#define P5_W_CEN 0.0104        // Centaurus stretch — Δ 22/255
#endif
#ifndef HARNESS_TUNING
#define P5_W_CAR 0.029        // Carina cloud — Δ 36/255
#endif
/* --- off-band sub-structure (addendum 2026-07-13, user-requested after
   acceptance): single ellipses read as structureless white blobs — each
   galaxy now carries its REAL internal shape as 2-3 sub-ellipses (same
   mechanism, const geometry re-traced from the RAW panorama at 0.06°/px;
   in-band placement untouched). Because these sit off-band, P6's dust
   never touches them: P5 is their FINAL brightness gate — weights
   calibrated so each object's blurred contrast matches the photo ×0.70
   share at LOOK_EXPOSURE 1.25. Trace note: the bright point 2.8° east of
   the SMC is 47 Tucanae, a FOREGROUND globular cluster — excluded here
   (P9 star side); it had biased the atlas moment fit's PA/centroid. --- */
#ifndef HARNESS_TUNING
#define P5_W_LMC_DISK 0.022   // LMC diffuse disk/envelope (~6°, patchy)
#endif
#ifndef HARNESS_TUNING
#define P5_W_LMC_BAR  0.020   // LMC central bar — runs almost N-S in
                              // galactic frame (PA +76; the blurred trace's
                              // +74 was really this bar's orientation)
#endif
#ifndef HARNESS_TUNING
#define P5_W_LMC_KNOT 0.024   // 30 Doradus / Tarantula knot on the bar's
                              // north end — the raw photo's brightest spot
#endif
#ifndef HARNESS_TUNING
#define P5_W_SMC_BODY 0.0104  // SMC elongated body (PA +37 raw; the atlas
                              // +16 was dragged flat by 47 Tuc)
#endif
#ifndef HARNESS_TUNING
#define P5_W_SMC_CORE 0.0083  // SMC bright SW end (toward the LMC)
#endif
#ifndef HARNESS_TUNING
#define P5_W_M31_DISK 0.0059  // M31 tilted spindle (PA +42, atlas eye-trace;
                              // raw shows it longer/thinner than the blur)
#endif
#ifndef HARNESS_TUNING
#define P5_W_M31_CORE 0.0108  // M31 compact bright core
#endif

/*------------------------------------------
  8c. GREAT RIFT + DUST FIELD — Buffer C (P6, REBUILT 2026-07-13)
  The foreground dust: the only layer that REMOVES light. Rebuilt from
  the ground up at user decision after the grid reviews — the analytic-
  shapes model could not read as torn dust. Architecture is now
  CONTROL FIELD x NOISE REALIZATION:
   - a low-frequency control field (measured DATA: the depth tables of
     the tau-needed derivation + the traced anatomy as local depth
     boosts) says WHERE dust lives and HOW MUCH light it removes on
     average;
   - multi-scale anisotropic fbm REALIZES the shapes: every edge,
     filament and hole is noise-made; COVERAGE (derived from depth)
     sets how filled-in each region is (rift ~solid, anticenter
     sparse).
  The user tunes the noise CHARACTER against the Gaia map (the shape
  standard); Claude re-levels the depth data against the photo after
  (the "you shape, I re-level" loop). Contracts unchanged: extinction
  on the SKELETON ONLY (the P5 landmarks are photo-measured bright
  windows, added after it), Buffer A sky/airglow untouchable, dust
  never ADDS light. The analytic control field doubles as the cheap
  no-noise variant for P9's star-density coupling (evalDustTauCheap).
--------------------------------------------*/

#ifndef P6_COMPILE_CHEAP
#define P6_COMPILE_CHEAP 0  // P9 enables evalDustTauCheap (dead weight
                            // in every pass until then)
#endif

/* --- 0 · layer --- */
#ifndef HARNESS_TUNING
#define P6_LAYER_GAIN 1.0  // view aid: scales ALL of P6's optical
                           // depth; judge gates at 1.0
#endif

/* --- 1 · dust body (the measured control field) --- */
#ifndef HARNESS_TUNING
#define P6_DEPTH 1.0       // BIRTH: master on the measured depth field.
                           // Raise from 0: the smooth dust body fades
                           // in at the derived photo levels
#endif

/* --- 2 · the tear (noise realization) --- */
#ifndef HARNESS_TUNING
#define P6_NOISE_AMOUNT 1.0    // BIRTH: 0 = smooth body only, 1 = fully
                               // noise-carved dust
#endif
#ifndef HARNESS_TUNING
#define P6_NOISE_SCALE_DEG 9.0 // feature size (deg): one dark+bright
                               // blob pair of the BIG shapes
#endif
#ifndef HARNESS_TUNING
#define P6_NOISE_STRETCH 2.5   // along-band elongation of the features
#endif
#ifndef HARNESS_TUNING
#define P6_NOISE_RAGGED 0.35   // small-octave amount: edge tearing
#endif
#ifndef HARNESS_TUNING
#define P6_NOISE_WARP 0.5      // domain warp: bends filaments so they
                               // stop looking like straight noise
#endif
#ifndef HARNESS_TUNING
#define P6_EDGE_SOFT 0.22      // mask softness (noise units): lower =
                               // harder-edged clouds
#endif

/* --- 3 · coverage --- */
#ifndef HARNESS_TUNING
#define P6_COV_D0 1.1      // depth->coverage constant, cov=1-exp(-D/D0):
                           // deep rift ~solid, thin quadrants ~sparse
#endif
#ifndef HARNESS_TUNING
#define P6_COVERAGE 1.0    // global coverage x on top of the above
#endif

/* --- 3b · band envelope + voids (user design) --- */
#ifndef HARNESS_TUNING
#define P6_ENV_TOP_DEG 55.0  // the rift upper latitude limit (deg)
#endif
#ifndef HARNESS_TUNING
#define P6_ENV_BOT_DEG 65.0  // the rift lower latitude limit (deg,
                             // positive number = south extent)
#endif
#ifndef HARNESS_TUNING
#define P6_ENV_FADE_DEG 31.0  // shoulder width of the 1 -> 0 transition
#endif
#ifndef HARNESS_TUNING
#define P6_VOID_STR 0.85     // strength of the traced void zones
#endif


/* --- 1b · DENSITY ovals (the dust body — user-authored, like the
   voids but positive, with a depth each; seeded from the traced
   rift anatomy). --- */
#ifndef HARNESS_TUNING
#define P6_D1_LON 74
#endif
#ifndef HARNESS_TUNING
#define P6_D1_LAT -0.8
#endif
#ifndef HARNESS_TUNING
#define P6_D1_A 12
#endif
#ifndef HARNESS_TUNING
#define P6_D1_B 3
#endif
#ifndef HARNESS_TUNING
#define P6_D1_ROT 11
#endif
#ifndef HARNESS_TUNING
#define P6_D1_TAU 1.6
#endif
#ifndef HARNESS_TUNING
#define P6_D2_LON 49
#endif
#ifndef HARNESS_TUNING
#define P6_D2_LAT 0
#endif
#ifndef HARNESS_TUNING
#define P6_D2_A 14
#endif
#ifndef HARNESS_TUNING
#define P6_D2_B 3
#endif
#ifndef HARNESS_TUNING
#define P6_D2_ROT -10
#endif
#ifndef HARNESS_TUNING
#define P6_D2_TAU 2.2
#endif
#ifndef HARNESS_TUNING
#define P6_D3_LON 26
#endif
#ifndef HARNESS_TUNING
#define P6_D3_LAT 3.8
#endif
#ifndef HARNESS_TUNING
#define P6_D3_A 11
#endif
#ifndef HARNESS_TUNING
#define P6_D3_B 5
#endif
#ifndef HARNESS_TUNING
#define P6_D3_ROT -8
#endif
#ifndef HARNESS_TUNING
#define P6_D3_TAU 2.6
#endif
#ifndef HARNESS_TUNING
#define P6_D4_LON 5
#endif
#ifndef HARNESS_TUNING
#define P6_D4_LAT 2.8
#endif
#ifndef HARNESS_TUNING
#define P6_D4_A 12
#endif
#ifndef HARNESS_TUNING
#define P6_D4_B 6
#endif
#ifndef HARNESS_TUNING
#define P6_D4_ROT -5
#endif
#ifndef HARNESS_TUNING
#define P6_D4_TAU 2.6
#endif
#ifndef HARNESS_TUNING
#define P6_D5_LON 343
#endif
#ifndef HARNESS_TUNING
#define P6_D5_LAT 1
#endif
#ifndef HARNESS_TUNING
#define P6_D5_A 12
#endif
#ifndef HARNESS_TUNING
#define P6_D5_B 4
#endif
#ifndef HARNESS_TUNING
#define P6_D5_ROT 8
#endif
#ifndef HARNESS_TUNING
#define P6_D5_TAU 1.8
#endif
#ifndef HARNESS_TUNING
#define P6_D6_LON 318
#endif
#ifndef HARNESS_TUNING
#define P6_D6_LAT -0.5
#endif
#ifndef HARNESS_TUNING
#define P6_D6_A 15
#endif
#ifndef HARNESS_TUNING
#define P6_D6_B 3.5
#endif
#ifndef HARNESS_TUNING
#define P6_D6_ROT 6
#endif
#ifndef HARNESS_TUNING
#define P6_D6_TAU 1.6
#endif
#ifndef HARNESS_TUNING
#define P6_D7_LON 4.5
#endif
#ifndef HARNESS_TUNING
#define P6_D7_LAT 11
#endif
#ifndef HARNESS_TUNING
#define P6_D7_A 12
#endif
#ifndef HARNESS_TUNING
#define P6_D7_B 4
#endif
#ifndef HARNESS_TUNING
#define P6_D7_ROT -30
#endif
#ifndef HARNESS_TUNING
#define P6_D7_TAU 1.1
#endif
#ifndef HARNESS_TUNING
#define P6_D8_LON 357.5
#endif
#ifndef HARNESS_TUNING
#define P6_D8_LAT 13
#endif
#ifndef HARNESS_TUNING
#define P6_D8_A 9
#endif
#ifndef HARNESS_TUNING
#define P6_D8_B 6
#endif
#ifndef HARNESS_TUNING
#define P6_D8_ROT -30
#endif
#ifndef HARNESS_TUNING
#define P6_D8_TAU 1.4
#endif
#ifndef HARNESS_TUNING
#define P6_D9_LON 14
#endif
#ifndef HARNESS_TUNING
#define P6_D9_LAT 20
#endif
#ifndef HARNESS_TUNING
#define P6_D9_A 8
#endif
#ifndef HARNESS_TUNING
#define P6_D9_B 3
#endif
#ifndef HARNESS_TUNING
#define P6_D9_ROT 15
#endif
#ifndef HARNESS_TUNING
#define P6_D9_TAU 1
#endif
#ifndef HARNESS_TUNING
#define P6_D10_LON 116
#endif
#ifndef HARNESS_TUNING
#define P6_D10_LAT 12
#endif
#ifndef HARNESS_TUNING
#define P6_D10_A 20
#endif
#ifndef HARNESS_TUNING
#define P6_D10_B 7
#endif
#ifndef HARNESS_TUNING
#define P6_D10_ROT 0
#endif
#ifndef HARNESS_TUNING
#define P6_D10_TAU 1
#endif
#ifndef HARNESS_TUNING
#define P6_D11_LON 133
#endif
#ifndef HARNESS_TUNING
#define P6_D11_LAT 6
#endif
#ifndef HARNESS_TUNING
#define P6_D11_A 10
#endif
#ifndef HARNESS_TUNING
#define P6_D11_B 6
#endif
#ifndef HARNESS_TUNING
#define P6_D11_ROT 15
#endif
#ifndef HARNESS_TUNING
#define P6_D11_TAU 0.9
#endif
#ifndef HARNESS_TUNING
#define P6_D12_LON 172
#endif
#ifndef HARNESS_TUNING
#define P6_D12_LAT -12
#endif
#ifndef HARNESS_TUNING
#define P6_D12_A 13
#endif
#ifndef HARNESS_TUNING
#define P6_D12_B 7
#endif
#ifndef HARNESS_TUNING
#define P6_D12_ROT 10
#endif
#ifndef HARNESS_TUNING
#define P6_D12_TAU 1.2
#endif
#ifndef HARNESS_TUNING
#define P6_D13_LON 37
#endif
#ifndef HARNESS_TUNING
#define P6_D13_LAT -16
#endif
#ifndef HARNESS_TUNING
#define P6_D13_A 18
#endif
#ifndef HARNESS_TUNING
#define P6_D13_B 5
#endif
#ifndef HARNESS_TUNING
#define P6_D13_ROT 0
#endif
#ifndef HARNESS_TUNING
#define P6_D13_TAU 0.9
#endif
#ifndef HARNESS_TUNING
#define P6_D14_LON 300
#endif
#ifndef HARNESS_TUNING
#define P6_D14_LAT -15
#endif
#ifndef HARNESS_TUNING
#define P6_D14_A 8
#endif
#ifndef HARNESS_TUNING
#define P6_D14_B 5
#endif
#ifndef HARNESS_TUNING
#define P6_D14_ROT -20
#endif
#ifndef HARNESS_TUNING
#define P6_D14_TAU 0.9
#endif
#ifndef HARNESS_TUNING
#define P6_D15_LON 18
#endif
#ifndef HARNESS_TUNING
#define P6_D15_LAT -9
#endif
#ifndef HARNESS_TUNING
#define P6_D15_A 8
#endif
#ifndef HARNESS_TUNING
#define P6_D15_B 4
#endif
#ifndef HARNESS_TUNING
#define P6_D15_ROT 0
#endif
#ifndef HARNESS_TUNING
#define P6_D15_TAU 0.8
#endif
#ifndef HARNESS_TUNING
#define P6_D16_LON 350
#endif
#ifndef HARNESS_TUNING
#define P6_D16_LAT 0
#endif
#ifndef HARNESS_TUNING
#define P6_D16_A 45
#endif
#ifndef HARNESS_TUNING
#define P6_D16_B 7
#endif
#ifndef HARNESS_TUNING
#define P6_D16_ROT 0
#endif
#ifndef HARNESS_TUNING
#define P6_D16_TAU 1.2
#endif

/* --- 1c · DENSITY FROM NOISE (experiment, user proposal 2026-07-14):
   a LOW-frequency noise density blendable against the ovals. 0 = pure
   ovals (anchored), 1 = pure noise (placement = seed luck — the v1
   failure mode; kept as a live experiment so the trade is judgeable
   by eye, not by argument). Between = ovals with organic unevenness. --- */
#ifndef HARNESS_TUNING
#define P6_DBODY_MIX 0.0       // 0 = ovals | 1 = noise density
#endif
#ifndef HARNESS_TUNING
#define P6_DBODY_TAU 2.0       // noise-density peak depth
#endif
#ifndef HARNESS_TUNING
#define P6_DBODY_SCALE_DEG 40.0 // blob scale of the density noise (deg)
#endif
#ifndef HARNESS_TUNING
#define P6_DBODY_TH 0.5        // threshold: higher = rarer dust bodies
#endif
#ifndef HARNESS_TUNING
#define P6_DBODY_SHIFT_LON 0.0 // slide the pattern in longitude (deg)
#endif
#ifndef HARNESS_TUNING
#define P6_DBODY_SHIFT_LAT 0.0 // slide/tilt the pattern in latitude (deg)
#endif
#ifndef HARNESS_TUNING
#define P6_DBODY_SEED 0.0      // pattern re-roll: each step = new layout
#endif
#ifndef HARNESS_TUNING
#define P6_DBODY_STRETCH 1.0   // elongate features along the band
#endif
#ifndef HARNESS_TUNING
#define P6_DBODY_WARP 0.0      // bend/swirl the blobs
#endif
#ifndef HARNESS_TUNING
#define P6_DBODY_SOFT 0.18     // mask edge softness (was hardcoded)
#endif
/* --- 5 · VOID ovals: the USER'S hand-authored tiling (2026-07-14) of
   the no-dust sky around the band. LESSON: "where the rift is not" is
   ONE connected region, not discrete blobs — segmentation cannot find
   these ovals because they are brush strokes, not features; the human
   authors them (reference overlay: gaia-void-regions-manual.png,
   v1-v7 drawn there exactly; v8+ refined further in the sliders).
   Every parameter is a slider. --- */
#ifndef HARNESS_TUNING
#define P6_V1_LON 64.5
#endif
#ifndef HARNESS_TUNING
#define P6_V1_LAT 23.75
#endif
#ifndef HARNESS_TUNING
#define P6_V1_A 44.25
#endif
#ifndef HARNESS_TUNING
#define P6_V1_B 39.5
#endif
#ifndef HARNESS_TUNING
#define P6_V1_ROT 0
#endif
#ifndef HARNESS_TUNING
#define P6_V2_LON 162
#endif
#ifndef HARNESS_TUNING
#define P6_V2_LAT 26
#endif
#ifndef HARNESS_TUNING
#define P6_V2_A 45.25
#endif
#ifndef HARNESS_TUNING
#define P6_V2_B 38
#endif
#ifndef HARNESS_TUNING
#define P6_V2_ROT 0
#endif
#ifndef HARNESS_TUNING
#define P6_V3_LON 127
#endif
#ifndef HARNESS_TUNING
#define P6_V3_LAT -20.75
#endif
#ifndef HARNESS_TUNING
#define P6_V3_A 29
#endif
#ifndef HARNESS_TUNING
#define P6_V3_B 29
#endif
#ifndef HARNESS_TUNING
#define P6_V3_ROT 0
#endif
#ifndef HARNESS_TUNING
#define P6_V4_LON 249
#endif
#ifndef HARNESS_TUNING
#define P6_V4_LAT -41
#endif
#ifndef HARNESS_TUNING
#define P6_V4_A 31
#endif
#ifndef HARNESS_TUNING
#define P6_V4_B 29
#endif
#ifndef HARNESS_TUNING
#define P6_V4_ROT 0
#endif
#ifndef HARNESS_TUNING
#define P6_V5_LON 284
#endif
#ifndef HARNESS_TUNING
#define P6_V5_LAT 13.5
#endif
#ifndef HARNESS_TUNING
#define P6_V5_A 27.75
#endif
#ifndef HARNESS_TUNING
#define P6_V5_B 24.75
#endif
#ifndef HARNESS_TUNING
#define P6_V5_ROT 0
#endif
#ifndef HARNESS_TUNING
#define P6_V6_LON 327.5
#endif
#ifndef HARNESS_TUNING
#define P6_V6_LAT 39.5
#endif
#ifndef HARNESS_TUNING
#define P6_V6_A 25.5
#endif
#ifndef HARNESS_TUNING
#define P6_V6_B 24.25
#endif
#ifndef HARNESS_TUNING
#define P6_V6_ROT 0
#endif
#ifndef HARNESS_TUNING
#define P6_V7_LON 20
#endif
#ifndef HARNESS_TUNING
#define P6_V7_LAT -40
#endif
#ifndef HARNESS_TUNING
#define P6_V7_A 19.75
#endif
#ifndef HARNESS_TUNING
#define P6_V7_B 17.25
#endif
#ifndef HARNESS_TUNING
#define P6_V7_ROT 0
#endif
#ifndef HARNESS_TUNING
#define P6_V8_LON 327
#endif
#ifndef HARNESS_TUNING
#define P6_V8_LAT -34.25
#endif
#ifndef HARNESS_TUNING
#define P6_V8_A 23
#endif
#ifndef HARNESS_TUNING
#define P6_V8_B 16.25
#endif
#ifndef HARNESS_TUNING
#define P6_V8_ROT -103
#endif
#ifndef HARNESS_TUNING
#define P6_V9_LON 186.5
#endif
#ifndef HARNESS_TUNING
#define P6_V9_LAT -30.25
#endif
#ifndef HARNESS_TUNING
#define P6_V9_A 19
#endif
#ifndef HARNESS_TUNING
#define P6_V9_B 13.75
#endif
#ifndef HARNESS_TUNING
#define P6_V9_ROT 76
#endif
#ifndef HARNESS_TUNING
#define P6_V10_LON 68
#endif
#ifndef HARNESS_TUNING
#define P6_V10_LAT -29.25
#endif
#ifndef HARNESS_TUNING
#define P6_V10_A 20.5
#endif
#ifndef HARNESS_TUNING
#define P6_V10_B 17.25
#endif
#ifndef HARNESS_TUNING
#define P6_V10_ROT -44
#endif
#ifndef HARNESS_TUNING
#define P6_V11_LON 242.5
#endif
#ifndef HARNESS_TUNING
#define P6_V11_LAT 28.75
#endif
#ifndef HARNESS_TUNING
#define P6_V11_A 25.5
#endif
#ifndef HARNESS_TUNING
#define P6_V11_B 12.25
#endif
#ifndef HARNESS_TUNING
#define P6_V11_ROT 90
#endif

/* --- 4 · anatomy emphasis (the traced feature groups) --- */
#ifndef HARNESS_TUNING
#define P6_NOTCH_BOOST 1.0   // Coalsack / Pipe / rho Oph x
#endif
#ifndef HARNESS_TUNING
#define P6_CLOUDS_BOOST 1.0  // dark-cloud ring x
#endif

/* --- 5 · Puppis glow patch: measured EMISSION, not dust (the one
   place the IR-authored glow sits BELOW the photo, l 238 — the P4
   handoff item). Geometry = the deficit's moment fit; added after the
   extinction like a landmark. --- */
#ifndef HARNESS_TUNING
#define P6_PATCH_W 0.0122
#endif

/* --- 6 · look + debug --- */
#ifndef HARNESS_TUNING
#define LOOK_CORE_CLARITY 0.0  // v2 knob, ported PURE (no bulge boost):
                               // dust turns transparent in a core
                               // window; 0 = photo truth (all gates)
#endif
#ifndef HARNESS_TUNING
#define P6_SHOW_TAU 0.0    // 0 off | 1 tau heatmap | 2 dust on white |
                           // 3 removed light in red (panorama only)
#endif

/*------------------------------------------
  9. DEBUG (trimmed enum; grows only when a step can't be verified without)
--------------------------------------------*/

#define SHOW_DEBUG            1

#define DEBUG_OFF             0
#define DEBUG_VIEW_RAY        1
// 2 retired: galactic-ring overlay — P2 verification scaffold (frame
// alignment/rigidity gates), removed after P2 acceptance at user request.
#define DEBUG_MAP_MODE        3   // galactic equirect map render — the
                                  // harness "panorama" checkbox drives this

// DEBUG_MODE is #ifndef-guarded so the harness debug dropdown can inject an
// override ahead of this file; pasted into Shadertoy the default applies.
#ifndef DEBUG_MODE
#define DEBUG_MODE            DEBUG_OFF
#endif
#define DEBUG_MAP_GRATICULE   0   // 15° graticule in map mode. Ships 0; flip
                                  // to 1 ONLY for projection checks — its
                                  // lines contaminate every histogram/patch
                                  // measurement taken while it is on.

#define ERROR_COLOR           MAGENTA

/*------------------------------------------
  10. PERFORMANCE (empty until P12: QUALITY tiers land here)
--------------------------------------------*/

//==================================================================
//                    --- UTILITY FUNCTIONS ---
//==================================================================

float saturate(float x) { return clamp(x, 0.0, 1.0); }
vec3  saturate3(vec3 v) { return clamp(v, vec3(0.0), vec3(1.0)); }

bool isNan(vec3 v) { return (v.x != v.x) || (v.y != v.y) || (v.z != v.z); }
bool isBadNumber(vec3 v)
{
    if (isNan(v)) return true;
    if (any(greaterThan(abs(v), vec3(1e20)))) return true;
    return false;
}

vec3 safeNormalize(vec3 v, vec3 fallback)
{
    float len2 = dot(v, v);
    if (len2 < EPSILON_12) return fallback;
    return v * inversesqrt(len2);
}

float clampPitch(float pitch) { return clamp(pitch, -MAX_ABS_PITCH, MAX_ABS_PITCH); }

vec3 rotateAroundAxis(vec3 v, vec3 axis, float angle)
{
    axis = normalize(axis);
    float s = sin(angle);
    float c = cos(angle);
    return v * c + cross(axis, v) * s + axis * dot(axis, v) * (1.0 - c);
}

vec4 toFrag(float v) { return vec4(vec3(v), 1.0); }
vec4 toFrag(vec3 c)  { return vec4(c, 1.0); }

/*--------------------------------------
             Randomization
----------------------------------------*/

float hash12(vec2 p2)
{
    vec3 p3 = fract(vec3(p2.xyx) * .1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

// Used from P9 (the starfield being ported there depends on it).
vec3 hash33(vec3 p3)
{
    p3 = fract(p3 * vec3(.1031, .1030, .0973));
    p3 += dot(p3, p3.yxz + 33.33);
    return fract((p3.xxy + p3.yxx) * p3.zyx);
}

float hash13(vec3 p3)
{
    p3 = fract(p3 * .1031);
    p3 += dot(p3, p3.zyx + 31.32);
    return fract((p3.x + p3.y) * p3.z);
}

// 3D GRADIENT noise (Perlin-style), quintic fade. Upgraded from value
// noise (P6 finding, round 2): value noise puts extrema AT lattice
// corners, so coarse sampling (the density body at 1-3 cells per sky)
// exposed the grid as hard axis-aligned arcs no fade curve can hide.
// Gradient noise's extrema live INSIDE cells — no grid to see.
// Output remapped to ~[0,1] (fbm3's range contract).
float gradNoise3(vec3 p)
{
    vec3 i = floor(p);
    vec3 f = fract(p);
    vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    float n000 = dot(hash33(i)                  - 0.5, f);
    float n100 = dot(hash33(i + vec3(1, 0, 0))  - 0.5, f - vec3(1, 0, 0));
    float n010 = dot(hash33(i + vec3(0, 1, 0))  - 0.5, f - vec3(0, 1, 0));
    float n110 = dot(hash33(i + vec3(1, 1, 0))  - 0.5, f - vec3(1, 1, 0));
    float n001 = dot(hash33(i + vec3(0, 0, 1))  - 0.5, f - vec3(0, 0, 1));
    float n101 = dot(hash33(i + vec3(1, 0, 1))  - 0.5, f - vec3(1, 0, 1));
    float n011 = dot(hash33(i + vec3(0, 1, 1))  - 0.5, f - vec3(0, 1, 1));
    float n111 = dot(hash33(i + vec3(1, 1, 1))  - 0.5, f - vec3(1, 1, 1));
    float g = mix(mix(mix(n000, n100, u.x), mix(n010, n110, u.x), u.y),
                  mix(mix(n001, n101, u.x), mix(n011, n111, u.x), u.y), u.z);
    return clamp(g * 1.9 + 0.5, 0.0, 1.0);
}

float fbm3(vec3 p, int octaves, float gain, float lacunarity)
{
    float total = 0.0;
    float amplitude = 1.0;
    float maxAmplitude = 0.0;
    // fixed rotation between octaves: no two octaves share lattice
    // axes, killing residual grid alignment (part of the same fix as
    // the gradient-noise upgrade)
    const mat3 FBM_ROT = mat3( 0.00,  0.80,  0.60,
                              -0.80,  0.36, -0.48,
                              -0.60, -0.48,  0.64);
    for (int i = 0; i < 5; ++i)   // hard cap; octaves <= 5
    {
        if (i >= octaves) break;
        total        += gradNoise3(p) * amplitude;
        maxAmplitude += amplitude;
        p             = FBM_ROT * (p * lacunarity) + vec3(17.3, 9.1, 4.7);
        amplitude    *= gain;
    }
    return total / maxAmplitude;
}

/*--------------------------------------
          Color & Photometry
----------------------------------------*/

float luminance(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

// level × luminance-normalized chroma: L is the color's display-relevant
// luminance; the chroma triple only picks the hue (scaling all three
// together changes nothing; all-zero chroma = no light).
vec3 levelChroma(float L, vec3 chroma)
{
    return L * chroma / max(luminance(chroma), EPSILON_4);
}

// Astronomical magnitude -> linear energy (5 mag = 100x). Used from P9.
float magnitudeToRadiance(float mag) { return pow(10.0, -0.4 * mag); }

// Blackbody temperature (Kelvin) -> normalized RGB. Used from P9.
vec3 blackbodyToColor(float kelvin)
{
    float t = kelvin / 100.0;
    vec3 color = vec3(255.0);
    if (t > 66.0)
    {
        color.r = 329.698727446 * pow(t - 60.0, -0.1332047592);
        color.g = 288.1221695283 * pow(t - 60.0, -0.0755148492);
    }
    else
    {
        color.g = 99.4708025861 * log(t) - 161.1195681661;
        color.b = (t <= 19.0) ? 0.0 : 138.5177312231 * log(t - 10.0) - 305.0447927307;
    }
    return saturate3(color / 255.0);
}

//==================================================================
//              --- DISPLAY TRANSFORM (FROZEN, P2) ---
//==================================================================

vec3 acesTonemap(vec3 x)
{
    // Fitted ACES curve, per-channel, scene-linear in / display-linear out.
    const float a = 2.51, b = 0.03, c = 2.43, d = 0.59, e = 0.14;
    return saturate3((x * (a * x + b)) / (x * (c * x + d) + e));
}

// Luminance-preserving saturation hook (identity at 1.0; tuned in P10).
vec3 applySaturationHook(vec3 c, float sat)
{
    return mix(vec3(luminance(c)), c, sat);
}

// The one path from HDR to the screen. Buffer D calls this; nothing else
// may tonemap, gamma, or dither. Dither is AFTER gamma (v2 amendment,
// 2026-07-09): pre-gamma dither at true black amplified ±1/255 through the
// gamma curve into a ~10/255 black-level lift — a defect, not a look.
vec3 displayTransform(vec3 hdr, vec2 fragCoord)
{
    vec3 c = hdr * LOOK_EXPOSURE;
    c = applySaturationHook(c, LOOK_SATURATION);
    c = acesTonemap(c);
    vec3 display = pow(max(c, vec3(0.0)), vec3(1.0 / DISPLAY_GAMMA));
#if DISPLAY_DITHER
    display += vec3(hash12(fragCoord + vec2(17.0, 59.0)) - 0.5) / 255.0;
    display = saturate3(display);
#endif
    return display;
}

//==================================================================
//                        --- CAMERA ---
//==================================================================

struct Camera
{
    vec3  position;
    vec3  forward;       // look direction
    vec3  up;
    float fovY;          // vertical field of view, radians
    vec3  rayDirection;  // world-space ray for this pixel
    float pixelScale;    // radians covered by one pixel (PSF stability)
    vec2  uv;            // [0,1] screen coords
    vec2  normalizedUV;  // centered, aspect-corrected
};

vec2 squareAspectRatio(vec2 uv, vec3 iResolution)
{
    if (iResolution.x > iResolution.y)      uv.x *= iResolution.x / iResolution.y;
    else if (iResolution.y > iResolution.x) uv.y *= iResolution.y / iResolution.x;
    return uv;
}

vec2 getUV(vec2 fragCoord, vec3 iResolution) { return fragCoord / iResolution.xy; }

vec2 getNormalizedUV(vec2 uv, vec3 iResolution)
{
    return squareAspectRatio(uv * 2.0 - 1.0, iResolution);
}

mat3 getCameraBasis(vec3 forward, vec3 up)
{
    vec3 f = normalize(forward);
    vec3 r = normalize(cross(f, up));
    vec3 u = cross(r, f);
    return mat3(r, u, f); // columns: right, up, forward
}

mat3 applyMousePan(mat3 basis, vec4 iMouse, vec3 iResolution)
{
    // Shadertoy: iMouse.xy == (0,0) until first click -> keep camera unchanged.
    if (iMouse.x <= 0.0 && iMouse.y <= 0.0) return basis;

    vec2 m = (iMouse.xy / iResolution.xy - 0.5) * 2.0; // [-1,1]
    float yaw   = m.x * radians(CAMERA_MOUSE_YAW_RANGE);
    float pitch = clampPitch(-m.y * radians(CAMERA_MOUSE_PITCH_RANGE));

    vec3 right   = normalize(basis[0]);
    vec3 up      = normalize(basis[1]);
    vec3 forward = normalize(basis[2]);

    forward = rotateAroundAxis(forward, AXIS_UP, yaw);
    right   = rotateAroundAxis(right,   AXIS_UP, yaw);
    forward = rotateAroundAxis(forward, right, pitch);

    forward = normalize(forward);
    right   = normalize(cross(forward, up));
    up      = normalize(cross(right, forward));
    return mat3(right, up, forward);
}

vec3 getRay(Camera camera, vec3 iResolution, vec4 iMouse)
{
    vec2 screenPlane = camera.normalizedUV * tan(camera.fovY * 0.5);
    mat3 basis = getCameraBasis(camera.forward, camera.up);
    basis = applyMousePan(basis, iMouse, iResolution);
    return normalize(basis * normalize(vec3(screenPlane, 1.0)));
}

float getPixelAngularScale(float fovY, float resY) { return fovY / resY; }

Camera initCamera(vec2 fragCoord, vec3 iResolution, vec4 iMouse)
{
    Camera camera;
    camera.position     = CAMERA_START_POSITION;
    camera.forward      = CAMERA_START_TARGET;
    camera.up           = CAMERA_START_UP;
    camera.fovY         = clamp(radians(CAMERA_START_FOV_DEGREES),
                                radians(CAMERA_MIN_FOV_DEGREES),
                                radians(CAMERA_MAX_FOV_DEGREES));
    camera.uv           = getUV(fragCoord, iResolution);
    camera.normalizedUV = getNormalizedUV(camera.uv, iResolution);
    camera.rayDirection = getRay(camera, iResolution, iMouse);
    camera.pixelScale   = getPixelAngularScale(camera.fovY, iResolution.y);
    return camera;
}

//==================================================================
//                  --- CELESTIAL SPHERE ---
//==================================================================

struct CelestialSphere
{
    vec3  rotationAxis;
    float rotationValue;
    vec3  rotatedRay;   // camera ray expressed in the celestial frame
};

vec3 getCelestialRotationAxis(float latitudeDeg, float azimuthDeg)
{
    vec3 north = normalize(vec3(0.0, 0.0, -1.0));
    vec3 east  = normalize(cross(AXIS_UP, north));
    float az = radians(azimuthDeg);
    vec3 northRot = normalize(north * cos(az) + east * sin(az));
    float lat = radians(clamp(latitudeDeg, -90.0, 90.0));
    return normalize(AXIS_UP * sin(lat) + northRot * cos(lat));
}

CelestialSphere initCelestialSphere(Camera camera, float time)
{
    CelestialSphere cs;
    cs.rotationValue = time * CELESTIAL_SPHERE_SPEED;
    cs.rotationAxis  = getCelestialRotationAxis(CELESTIAL_SPHERE_LATITUDE,
                                                CELESTIAL_SPHERE_AZIMUTH);
    // negative: the sky moves opposite to the observer's rotation
    cs.rotatedRay = rotateAroundAxis(camera.rayDirection, cs.rotationAxis,
                                     -cs.rotationValue);
    return cs;
}

//==================================================================
//                   --- GALACTIC FRAME (F3) ---
//==================================================================

struct GalaxyFrame
{
    vec3 north;  // galactic plane normal (celestial space)
    vec3 axisU;  // in-plane, toward galactic center: lon = 0
    vec3 axisV;  // in-plane, completes right-handed basis: lon = +90 deg
};

GalaxyFrame initGalaxyFrame()
{
    GalaxyFrame f;
    f.north = safeNormalize(GALAXY_NORTH_DIR, AXIS_UP);
    vec3 center = safeNormalize(GALAXY_CENTER_DIR, AXIS_FORWARD);
    vec3 centerInPlane = center - f.north * dot(center, f.north);
    f.axisU = safeNormalize(centerInPlane, AXIS_FORWARD);
    f.axisV = safeNormalize(cross(f.north, f.axisU), AXIS_RIGHT);
    return f;
}

// direction (celestial frame, unit) -> (lon, lat) in RADIANS.
// lon in [-PI, PI] (atan is seam-safe: continuous everywhere except the
// single wrap at ±PI, handled by consumers via wrapped distances).
vec2 galacticLonLat(GalaxyFrame f, vec3 dirCelestial)
{
    float sinLat = clamp(dot(dirCelestial, f.north), -1.0, 1.0);
    float lon = atan(dot(dirCelestial, f.axisV), dot(dirCelestial, f.axisU));
    return vec2(lon, asin(sinLat));
}

// (lon, lat) radians -> unit direction (celestial frame). Inverse of above.
vec3 galacticDir(GalaxyFrame f, vec2 lonLat)
{
    float cl = cos(lonLat.y);
    return normalize(cl * cos(lonLat.x) * f.axisU
                   + cl * sin(lonLat.x) * f.axisV
                   + sin(lonLat.y) * f.north);
}

// Shortest angular distance between two longitudes (radians, seam-safe).
float wrapLonDistance(float a, float b)
{
    return mod(a - b + PI, TAU) - PI;
}

//==================================================================
//               --- GALAXY SKELETON FIELD (P4) ---
//==================================================================

#if GALAXY_PHASE >= 4

// sech(x)^p, numerically safe for any x. sech = 2e^-|x| / (1 + e^-2|x|).
float sechPow(float x, float p)
{
    float e = exp(-min(abs(x), 20.0));
    return pow(2.0 * e / (1.0 + e * e), p);
}

// The halo's along-band dimming: one smooth decline from the core to a
// floor at the anticenter. dimAmt is the on-switch (0 = uniform band).
float galaxyBandLon(float lonRad, float falloffDeg, float dimAmt)
{
    float aDeg = abs(degrees(wrapLonDistance(lonRad, 0.0)));
    return 1.0 - dimAmt * (1.0 - exp(-aDeg / max(falloffDeg, 1e-3)));
}

// The ridge's along-band curve: 12 tunable control points every 30 deg
// (they are uniforms under the harness, so no const array — a select
// chain instead), wrapped Catmull-Rom so the interpolation is seamless
// across lon = 180 and passes through every point smoothly.
float galaxyLonPoint(int i)
{
    // callers pass i in [-1, 13]; +12 keeps % operands non-negative
    // (GLSL ES 3.00 leaves % undefined for negative operands — found at
    // the P6 review; same fix as dustVeilPoint, behavior unchanged on
    // every real driver)
    i = (i + 12) % 12;
    if (i ==  0) return GALAXY_LON_000;
    if (i ==  1) return GALAXY_LON_030;
    if (i ==  2) return GALAXY_LON_060;
    if (i ==  3) return GALAXY_LON_090;
    if (i ==  4) return GALAXY_LON_120;
    if (i ==  5) return GALAXY_LON_150;
    if (i ==  6) return GALAXY_LON_180;
    if (i ==  7) return GALAXY_LON_210;
    if (i ==  8) return GALAXY_LON_240;
    if (i ==  9) return GALAXY_LON_270;
    if (i == 10) return GALAXY_LON_300;
    return GALAXY_LON_330;
}

float galaxyLonCurve(float lonRad)
{
    float u = fract(lonRad / TAU + 1.0) * 12.0;  // segment index; 0 at lon 0
    int   i = int(u);
    float t = fract(u);
    float p0 = galaxyLonPoint(i - 1), p1 = galaxyLonPoint(i);
    float p2 = galaxyLonPoint(i + 1), p3 = galaxyLonPoint(i + 2);
    float v = p1 + 0.5 * t * (p2 - p0
            + t * (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3
            + t * (3.0 * (p1 - p2) + p3 - p0)));
    return max(v, 0.0);   // Catmull-Rom can undershoot between low points
}

// The skeleton's luminance (HDR, anchor-relative) at one galactic
// coordinate: thick halo + thin ridge x along-band curve + bulge.
// Every division is guarded: the panel never clamps slider values and the
// from-scratch baseline parks sizes at ZERO — a zero size must render as
// "object absent", never as NaN magenta.
float evalGalaxySkeleton(vec2 lonLat)
{
    float bDeg = degrees(lonLat.y);
    // early-out: latWindow fades the field smoothly to EXACTLY zero before
    // this latitude, so the shortcut is guaranteed invisible. Fade guarded
    // > 0: a zero/negative slider drag must not hand smoothstep equal or
    // reversed edges (spec-undefined).
    if (abs(bDeg) > GALAXY_MAX_ABS_LAT_DEG) return 0.0;
    float latWindow = 1.0 - smoothstep(GALAXY_MAX_ABS_LAT_DEG - max(GALAXY_LAT_FADE_DEG, 1e-3),
                                       GALAXY_MAX_ABS_LAT_DEG, abs(bDeg));

    float anti = 0.5 - 0.5 * cos(lonLat.x);   // 0 at the core, 1 at the anticenter

    // THICK HALO — the outermost envelope (tuned first)
    float hKRaw = mix(max(GALAXY_THICK_H_CORE_DEG, 0.0),
                      max(GALAXY_THICK_H_ANTI_DEG, 0.0), anti);
    float hK = max(hKRaw, GALAXY_MIN_DRAW_DEG);
    float thick = sechPow(bDeg / hK, 2.0)
                * saturate(hKRaw / GALAXY_MIN_DRAW_DEG)    // sub-drawable: fade, don't alias
                * galaxyBandLon(lonLat.x, GALAXY_THICK_FALLOFF_DEG,
                                clamp(GALAXY_THICK_ANTI_DIM, 0.0, 1.0));

    // THIN RIDGE x the along-band control-point curve — a 2-D stadium:
    // one radial distance made of |b| (in local heights) and the longitude
    // excess past the half-length (in end-softness units). Rounded, fading
    // ends; heights cannot pinch the band into a bright tip (see the
    // constants block note).
    float dlDeg = degrees(wrapLonDistance(lonLat.x, 0.0));
    float lonExcess = max(0.0, abs(dlDeg) - GALAXY_DISK_HALF_LEN_DEG)
                    / max(GALAXY_DISK_END_SOFT_DEG, 1e-3);
    float hTRaw = mix(max(GALAXY_THIN_H_CORE_DEG, 0.0),
                      max(GALAXY_THIN_H_ANTI_DEG, 0.0), anti);
    float hT = max(hTRaw, GALAXY_MIN_DRAW_DEG);
    float dThin = sqrt(bDeg * bDeg / (hT * hT) + lonExcess * lonExcess);
    float thin = sechPow(dThin, max(GALAXY_THIN_SHAPE, 0.1))
               * saturate(hTRaw / GALAXY_MIN_DRAW_DEG)
               * galaxyLonCurve(lonLat.x);

    // BULGE — one body: tilted boxy-to-elliptical distance metric with a
    // gaussian radial falloff (peak-normalized: bulge(0) = 1). The old cusp
    // machinery was removed at the P4 bake (inert in the accepted tune);
    // the compact central climb is the NUCLEUS component below.
    float tilt = radians(GALAXY_BULGE_TILT_DEG);
    float ctl = cos(tilt), stl = sin(tilt);
    vec2 q = vec2(( ctl * dlDeg + stl * bDeg) / max(GALAXY_BULGE_R_LON_DEG, GALAXY_MIN_DRAW_DEG),
                  (-stl * dlDeg + ctl * bDeg) / max(GALAXY_BULGE_R_LAT_DEG, GALAXY_MIN_DRAW_DEG));
    vec2 aq = abs(q);
    float rEll = length(q);
    float pB = max(GALAXY_BULGE_BOXINESS, 0.1);
    float rBox = pow(pow(aq.x, pB) + pow(aq.y, pB), 1.0 / pB);
    float rlx = max(GALAXY_BULGE_BOX_RELAX_R, 1e-3);
    float r = mix(rBox, rEll, smoothstep(rlx, 2.0 * rlx, rEll));
    float bulge = exp(-(r * r) / max(GALAXY_BULGE_OUTER_R * GALAXY_BULGE_OUTER_R, 1e-6))
                * saturate(GALAXY_BULGE_R_LON_DEG / GALAXY_MIN_DRAW_DEG)
                * saturate(GALAXY_BULGE_R_LAT_DEG / GALAXY_MIN_DRAW_DEG);

    // NUCLEUS — the compact central blaze, additive ON TOP of the bulge
    // and fully independent of it (own radius/flatness/brightness/falloff)
    float fN = clamp(GALAXY_NUC_FLAT, 1e-2, 10.0);
    float rN = length(vec2(dlDeg, bDeg / fN))
             / max(GALAXY_NUC_R_DEG, GALAXY_MIN_DRAW_DEG);
    float nuc = sechPow(rN, max(GALAXY_NUC_SHAPE, 0.1))
              * saturate(GALAXY_NUC_R_DEG / GALAXY_MIN_DRAW_DEG);

    // P4_LAYER_GAIN: per-layer exposure trim (view aid; shipped value 1.0)
    return max(P4_LAYER_GAIN, 0.0) * latWindow
         * (GALAXY_THICK_PEAK_HDR * thick
          + GALAXY_DISK_PEAK_HDR  * thin
          + GALAXY_BULGE_PEAK_HDR * bulge
          + GALAXY_NUC_PEAK_HDR   * nuc);
}

#endif // GALAXY_PHASE >= 4

//==================================================================
//             --- GALAXY LANDMARK STAR CLOUDS (P5) ---
//==================================================================

#if GALAXY_PHASE >= 5

// Traced geometry (V2 Landmark Atlas.md — map-space ellipses, the same
// convention the atlas was traced in). Two const arrays (portable across
// drivers; const struct arrays are not):
//   A = (lon deg, lat deg, semiMajor deg, semiMinor deg)   [extents are 2σ]
//   R = (cos PA, sin PA) precomputed — never rely on const-folding sin()
// Order = the tuning walk: core→north, core→south, off-band. Rows 9-15:
// the off-band galaxies' internal structure (addendum 2026-07-13), traced
// from the RAW panorama — the plan's ≤16-entry budget, met exactly.
#define GALAXY_LM_COUNT 16
const vec4 GALAXY_LM_A[16] = vec4[16](
    vec4(  3.2,  -3.1, 3.4,  2.7),   // Large Sagittarius cloud (THE anchor)
    vec4( 13.0,  -1.5, 2.0,  1.8),   // M24 small Sgr cloud
    vec4( 23.9,  -2.3, 2.8,  2.0),   // Scutum cloud
    vec4( 40.3,  -3.3, 7.4,  2.5),   // Aquila patches
    vec4( 68.1,   3.2, 7.1,  3.4),   // Cygnus cloud
    vec4(345.7,  -2.3, 5.5,  2.5),   // Scorpius/Ara patch
    vec4(328.5,  -1.2, 4.2,  2.4),   // Norma cloud
    vec4(314.3,  -0.7, 8.6,  2.8),   // Centaurus stretch
    vec4(286.0,   0.3, 4.3,  2.4),   // Carina cloud
    vec4(277.5, -31.4, 3.0,  2.5),   // LMC disk/envelope
    vec4(277.7, -31.7, 1.6,  0.55),  // LMC bar
    vec4(277.2, -30.3, 0.55, 0.45),  // LMC 30 Doradus knot
    vec4(300.4, -42.9, 1.6,  0.8),   // SMC body
    vec4(300.0, -43.4, 0.65, 0.5),   // SMC bright SW end
    vec4(117.8, -23.3, 1.9,  0.45),  // M31 spindle
    vec4(117.8, -23.3, 0.45, 0.3));  // M31 core
const vec2 GALAXY_LM_ROT[16] = vec2[16](
    vec2(0.9945, -0.1045),          // PA  -6
    vec2(0.8572, -0.5150),          // PA -31
    vec2(0.1564, -0.9877),          // PA -81 (elongated ACROSS the band)
    vec2(0.9998, -0.0175),          // PA  -1
    vec2(0.9994, -0.0349),          // PA  -2
    vec2(0.9998,  0.0175),          // PA  +1
    vec2(0.9397, -0.3420),          // PA -20
    vec2(0.9703, -0.2419),          // PA -14
    vec2(0.9205,  0.3907),          // PA +23
    vec2(0.3420,  0.9397),          // PA +70 LMC disk
    vec2(0.2419,  0.9703),          // PA +76 LMC bar (nearly N-S)
    vec2(1.0000,  0.0000),          // PA   0 30 Dor knot (round-ish)
    vec2(0.7986,  0.6018),          // PA +37 SMC body
    vec2(0.7986,  0.6018),          // PA +37 SMC bright end
    vec2(0.7431,  0.6691),          // PA +42 M31 spindle
    vec2(0.7431,  0.6691));         // PA +42 M31 core

// Weights are harness uniforms, so no const array — a select chain
// instead (P4's lon-point precedent).
float galaxyLandmarkWeight(int i)
{
    if (i ==  0) return P5_W_SGR;
    if (i ==  1) return P5_W_M24;
    if (i ==  2) return P5_W_SCT;
    if (i ==  3) return P5_W_AQL;
    if (i ==  4) return P5_W_CYG;
    if (i ==  5) return P5_W_SCO;
    if (i ==  6) return P5_W_NOR;
    if (i ==  7) return P5_W_CEN;
    if (i ==  8) return P5_W_CAR;
    if (i ==  9) return P5_W_LMC_DISK;
    if (i == 10) return P5_W_LMC_BAR;
    if (i == 11) return P5_W_LMC_KNOT;
    if (i == 12) return P5_W_SMC_BODY;
    if (i == 13) return P5_W_SMC_CORE;
    if (i == 14) return P5_W_M31_DISK;
    return P5_W_M31_CORE;
}

// The landmark layer's luminance (HDR, anchor-relative) at one galactic
// coordinate: the sum of twelve soft rotated ellipses. Falloff
// exp(-2 r^p) with the r = 3 value subtracted and renormalized, so every
// cloud reaches EXACTLY zero at 3× its traced extents — the bounding
// early-out is guaranteed invisible and no rim prints at any softness.
float evalGalaxyLandmarks(vec2 lonLat)
{
    float scale = max(P5_SIZE_SCALE, 0.0);
    if (scale <= 0.0) return 0.0;              // birth knob: 0 = layer absent
    float lonDeg = degrees(lonLat.x);
    float latDeg = degrees(lonLat.y);
    float p    = max(P5_EDGE_P, 0.3);
    float lift = exp(-2.0 * pow(3.0, p));
    float norm = 1.0 / (1.0 - lift);
    float sum = 0.0;
    for (int i = 0; i < GALAXY_LM_COUNT; i++)
    {
        vec4 A = GALAXY_LM_A[i];
        float dl = mod(lonDeg - A.x + 180.0, 360.0) - 180.0;   // seam-safe
        float db = latDeg - A.y;
        float bound = 3.0 * A.z * scale;
        if (abs(dl) > bound || abs(db) > bound) continue;
        vec2 R = GALAXY_LM_ROT[i];
        // rotated, axis-normalized: r = 1 is the traced 2σ edge. Guarded
        // sizes: a sub-drawable ellipse renders AT min size with
        // proportionally less light (fade, don't alias — v2 lesson).
        float u = ( R.x * dl + R.y * db) / max(A.z * scale, GALAXY_MIN_DRAW_DEG);
        float v = (-R.y * dl + R.x * db) / max(A.w * scale, GALAXY_MIN_DRAW_DEG);
        float r = length(vec2(u, v));
        if (r >= 3.0) continue;
        float drawFade = saturate(A.w * scale / GALAXY_MIN_DRAW_DEG);
        sum += galaxyLandmarkWeight(i) * drawFade
             * (exp(-2.0 * pow(max(r, 1e-6), p)) - lift) * norm;
    }
    return max(P5_LAYER_GAIN, 0.0) * sum;
}

#endif // GALAXY_PHASE >= 5

//==================================================================
//            --- GREAT RIFT + DUST FIELD (P6) ---
//==================================================================

#if GALAXY_PHASE >= 6

// (measured depth tables + spline curves RETIRED 2026-07-14: the
// user chose hand-tunable DENSITY OVALS as the dust body — same
// mechanism as the void ovals, with a depth per oval. The old
// derivation numbers live in git history if ever needed.)

// ---- traced ACCENTS (V2 Landmark Atlas + re-traces): the small
// precise dark features that stay DATA (the rift's body is now the
// user's density ovals). Rows 0-2 x P6_NOTCH_BOOST, 3-8 x
// P6_CLOUDS_BOOST.
#define RIFT_DARK_COUNT 9
const vec4 RIFT_DARK_A[9] = vec4[9](   // (lon, lat, semiMaj, semiMin)
    vec4(302.2, -1.8, 5.4, 3.7),   // Coalsack
    vec4(  0.0,  4.5, 2.5, 1.8),   // Pipe
    vec4(353.1, 16.9, 6.0, 5.6),   // rho Oph dark complex
    vec4(337.2,  6.0, 3.9, 2.6),   // Lupus
    vec4(281.5, 11.3, 7.2, 3.3),   // Vela sheet
    vec4(230.9,-17.8,11.0, 5.0),   // Orion complex
    vec4(154.1,-22.0, 2.2, 1.8),   // Perseus
    vec4(345.0,  9.0, 6.0, 3.0),   // upper Norma/Lupus streamers
    vec4(224.0, -3.0, 6.0, 2.5));  // Canis Major dark
const vec2 RIFT_DARK_ROT[9] = vec2[9](
    vec2(0.7071, -0.7071), vec2(1.0, 0.0), vec2(0.8910, -0.4540),
    vec2(0.9925, -0.1219), vec2(0.8480, 0.5299), vec2(0.9205, -0.3907),
    vec2(0.9998, 0.0175), vec2(0.8660, 0.5000), vec2(1.0, 0.0));
const float RIFT_DARK_D[9] = float[9](
    1.20, 1.20, 1.30, 0.90, 0.90, 0.80, 0.90, 0.90, 0.50);

// accent boost (ellipses only — the chains retired with the curves)
float riftFeatureBoost(float dlDeg, float bDeg)
{
    float f = 0.0;
    for (int i = 0; i < RIFT_DARK_COUNT; i++)
    {
        vec4 A = RIFT_DARK_A[i];
        vec2 R = RIFT_DARK_ROT[i];
        float dl = mod(dlDeg - A.x + 540.0, 360.0) - 180.0;
        float db = bDeg - A.y;
        if (abs(dl) > 3.0 * A.z
            || abs(db) > 3.0 * (abs(R.y) * A.z + A.w)) continue;
        float u = ( R.x * dl + R.y * db) / A.z;
        float v = (-R.y * dl + R.x * db) / A.w;
        float r2 = u * u + v * v;
        if (r2 >= 9.0) continue;
        float g = (i < 3) ? max(P6_NOTCH_BOOST, 0.0)
                          : max(P6_CLOUDS_BOOST, 0.0);
        f = max(f, RIFT_DARK_D[i] * g * (exp(-2.0 * r2) - exp(-18.0)));
    }
    return f;
}

// ---- DENSITY OVALS: the dust body, hand-tunable (user decision
// 2026-07-14 — same mechanism as the voids, plus a depth per oval).
// Seeded along the traced rift path so tuning starts from the real
// anatomy. max-combined: overlapping ovals chain smoothly.
vec4 riftDensGeom(int i)
{
    if (i == 0) return vec4(P6_D1_LON, P6_D1_LAT, P6_D1_A, P6_D1_B);
    if (i == 1) return vec4(P6_D2_LON, P6_D2_LAT, P6_D2_A, P6_D2_B);
    if (i == 2) return vec4(P6_D3_LON, P6_D3_LAT, P6_D3_A, P6_D3_B);
    if (i == 3) return vec4(P6_D4_LON, P6_D4_LAT, P6_D4_A, P6_D4_B);
    if (i == 4) return vec4(P6_D5_LON, P6_D5_LAT, P6_D5_A, P6_D5_B);
    if (i == 5) return vec4(P6_D6_LON, P6_D6_LAT, P6_D6_A, P6_D6_B);
    if (i == 6) return vec4(P6_D7_LON, P6_D7_LAT, P6_D7_A, P6_D7_B);
    if (i == 7) return vec4(P6_D8_LON, P6_D8_LAT, P6_D8_A, P6_D8_B);
    if (i == 8) return vec4(P6_D9_LON, P6_D9_LAT, P6_D9_A, P6_D9_B);
    if (i == 9) return vec4(P6_D10_LON, P6_D10_LAT, P6_D10_A, P6_D10_B);
    if (i == 10) return vec4(P6_D11_LON, P6_D11_LAT, P6_D11_A, P6_D11_B);
    if (i == 11) return vec4(P6_D12_LON, P6_D12_LAT, P6_D12_A, P6_D12_B);
    if (i == 12) return vec4(P6_D13_LON, P6_D13_LAT, P6_D13_A, P6_D13_B);
    if (i == 13) return vec4(P6_D14_LON, P6_D14_LAT, P6_D14_A, P6_D14_B);
    if (i == 14) return vec4(P6_D15_LON, P6_D15_LAT, P6_D15_A, P6_D15_B);
    return vec4(P6_D16_LON, P6_D16_LAT, P6_D16_A, P6_D16_B);
}

float riftDensRotDeg(int i)
{
    if (i == 0) return P6_D1_ROT;
    if (i == 1) return P6_D2_ROT;
    if (i == 2) return P6_D3_ROT;
    if (i == 3) return P6_D4_ROT;
    if (i == 4) return P6_D5_ROT;
    if (i == 5) return P6_D6_ROT;
    if (i == 6) return P6_D7_ROT;
    if (i == 7) return P6_D8_ROT;
    if (i == 8) return P6_D9_ROT;
    if (i == 9) return P6_D10_ROT;
    if (i == 10) return P6_D11_ROT;
    if (i == 11) return P6_D12_ROT;
    if (i == 12) return P6_D13_ROT;
    if (i == 13) return P6_D14_ROT;
    if (i == 14) return P6_D15_ROT;
    return P6_D16_ROT;
}

float riftDensTau(int i)
{
    if (i == 0) return max(P6_D1_TAU, 0.0);
    if (i == 1) return max(P6_D2_TAU, 0.0);
    if (i == 2) return max(P6_D3_TAU, 0.0);
    if (i == 3) return max(P6_D4_TAU, 0.0);
    if (i == 4) return max(P6_D5_TAU, 0.0);
    if (i == 5) return max(P6_D6_TAU, 0.0);
    if (i == 6) return max(P6_D7_TAU, 0.0);
    if (i == 7) return max(P6_D8_TAU, 0.0);
    if (i == 8) return max(P6_D9_TAU, 0.0);
    if (i == 9) return max(P6_D10_TAU, 0.0);
    if (i == 10) return max(P6_D11_TAU, 0.0);
    if (i == 11) return max(P6_D12_TAU, 0.0);
    if (i == 12) return max(P6_D13_TAU, 0.0);
    if (i == 13) return max(P6_D14_TAU, 0.0);
    if (i == 14) return max(P6_D15_TAU, 0.0);
    return max(P6_D16_TAU, 0.0);
}

float riftDensityField(float dlDeg, float bDeg)
{
    float m = 0.0;
    for (int i = 0; i < 16; i++)
    {
        vec4 A = riftDensGeom(i);
        float dl = mod(dlDeg - A.x + 540.0, 360.0) - 180.0;
        float db = bDeg - A.y;
        if (abs(dl) > 2.2 * max(A.z, A.w) || abs(db) > 2.2 * max(A.z, A.w)) continue;
        float rr = radians(riftDensRotDeg(i));
        float cr = cos(rr), sr = sin(rr);
        float u = ( cr * dl + sr * db) / max(A.z, 0.2);
        float v = (-sr * dl + cr * db) / max(A.w, 0.2);
        float r2 = u * u + v * v;
        if (r2 < 4.84) m = max(m, riftDensTau(i) * exp(-1.5 * r2));
    }
    return m;
}

// the noise-made density body ALONE (the P6_DBODY experiment component;
// split out so its debug view and the blend share one evaluation)
float riftNoiseBodyTau(vec2 lonLat, float bDeg)
{
    // deliberately UNBOUNDED in latitude (user ruling): the envelope
    // and void ovals are the only confinement, applied by the callers.
    // Pattern controls: lon/lat shifts ROTATE the sample direction
    // (seam-safe pattern slide), the seed jumps to a fresh lattice
    // neighborhood (a re-roll), stretch flattens the polar axis so
    // features elongate along the band, warp bends the blobs.
    float lonS = lonLat.x + radians(P6_DBODY_SHIFT_LON);
    float cb = cos(lonLat.y);
    vec3 dir = vec3(cb * cos(lonS), cb * sin(lonS), sin(lonLat.y));
    float ta = radians(P6_DBODY_SHIFT_LAT);
    float ct = cos(ta), st = sin(ta);
    dir = vec3(dir.x, ct * dir.y - st * dir.z, st * dir.y + ct * dir.z);
    dir.z *= max(P6_DBODY_STRETCH, 0.05);
    vec3 q = dir * (60.0 / max(P6_DBODY_SCALE_DEG, 2.0))
           + vec3(5.7, 21.3, 9.1)
           + max(P6_DBODY_SEED, 0.0) * vec3(13.1, 7.7, 23.9);
    if (P6_DBODY_WARP > 0.001)
    {
        float w1 = fbm3(q * 0.37 + vec3(11.3,  3.9, 27.1), 2, 0.5, 2.0) - 0.5;
        float w2 = fbm3(q * 0.37 + vec3(29.5, 17.1,  5.3), 2, 0.5, 2.0) - 0.5;
        q += max(P6_DBODY_WARP, 0.0) * 3.0 * vec3(w1, w2, 0.5 * (w1 - w2));
    }
    float n = fbm3(q, 3, 0.55, 2.1);
    float soft = max(P6_DBODY_SOFT, 0.01);
    float m2 = smoothstep(P6_DBODY_TH - soft, P6_DBODY_TH + soft, n);
    return max(P6_DBODY_TAU, 0.0) * m2;
}

// the dust BODY: density ovals, blendable toward the noise density
// (P6_DBODY_MIX experiment — ovals stay the anchored default; the
// control-field debug view shows the blended result).
float riftDensityBody(vec2 lonLat, float dlDeg, float bDeg)
{
    float d = riftDensityField(dlDeg, bDeg);
    float mixk = clamp(P6_DBODY_MIX, 0.0, 1.0);
    if (mixk > 0.001) d = mix(d, riftNoiseBodyTau(lonLat, bDeg), mixk);
    return d;
}

// BAND ENVELOPE (user design 2026-07-14): the rift lives between two
// latitude limits — full strength inside, transitioning to zero near
// the drawn lines (a shelf + shoulder, NOT a falloff from the center).
float riftBandEnvelope(float bDeg)
{
    float f = max(P6_ENV_FADE_DEG, 0.1);
    return (1.0 - smoothstep(P6_ENV_TOP_DEG - f, P6_ENV_TOP_DEG, bDeg))
         * smoothstep(-P6_ENV_BOT_DEG, -P6_ENV_BOT_DEG + f, bDeg);
}

// VOID zones (user-drawn on the Gaia map, 2026-07-14): regions where
// the rift does NOT occur — they mask away band dust the noise would
// otherwise scatter there. Negative-space DATA, one strength knob.
#define RIFT_VOID_COUNT 11

// per-void params live in sliders (flat if-chains, D3D-friendly)
vec4 riftVoidGeom(int i)
{
    if (i == 0) return vec4(P6_V1_LON, P6_V1_LAT, P6_V1_A, P6_V1_B);
    if (i == 1) return vec4(P6_V2_LON, P6_V2_LAT, P6_V2_A, P6_V2_B);
    if (i == 2) return vec4(P6_V3_LON, P6_V3_LAT, P6_V3_A, P6_V3_B);
    if (i == 3) return vec4(P6_V4_LON, P6_V4_LAT, P6_V4_A, P6_V4_B);
    if (i == 4) return vec4(P6_V5_LON, P6_V5_LAT, P6_V5_A, P6_V5_B);
    if (i == 5) return vec4(P6_V6_LON, P6_V6_LAT, P6_V6_A, P6_V6_B);
    if (i == 6) return vec4(P6_V7_LON, P6_V7_LAT, P6_V7_A, P6_V7_B);
    if (i == 7) return vec4(P6_V8_LON, P6_V8_LAT, P6_V8_A, P6_V8_B);
    if (i == 8) return vec4(P6_V9_LON, P6_V9_LAT, P6_V9_A, P6_V9_B);
    if (i == 9) return vec4(P6_V10_LON, P6_V10_LAT, P6_V10_A, P6_V10_B);
    return vec4(P6_V11_LON, P6_V11_LAT, P6_V11_A, P6_V11_B);
}

float riftVoidRotDeg(int i)
{
    if (i == 0) return P6_V1_ROT;
    if (i == 1) return P6_V2_ROT;
    if (i == 2) return P6_V3_ROT;
    if (i == 3) return P6_V4_ROT;
    if (i == 4) return P6_V5_ROT;
    if (i == 5) return P6_V6_ROT;
    if (i == 6) return P6_V7_ROT;
    if (i == 7) return P6_V8_ROT;
    if (i == 8) return P6_V9_ROT;
    if (i == 9) return P6_V10_ROT;
    return P6_V11_ROT;
}

float riftVoidMul(float dlDeg, float bDeg)
{
    float m = 1.0;
    float k = clamp(P6_VOID_STR, 0.0, 1.0);
    for (int i = 0; i < RIFT_VOID_COUNT; i++)
    {
        vec4 A = riftVoidGeom(i);
        float dl = mod(dlDeg - A.x + 540.0, 360.0) - 180.0;
        float db = bDeg - A.y;
        if (abs(dl) > 2.2 * max(A.z, A.w) || abs(db) > 2.2 * max(A.z, A.w)) continue;
        float rr = radians(riftVoidRotDeg(i));
        float cr = cos(rr), sr = sin(rr);
        float u = ( cr * dl + sr * db) / max(A.z, 0.2);
        float v = (-sr * dl + cr * db) / max(A.w, 0.2);
        float r2 = u * u + v * v;
        if (r2 < 4.84) m *= 1.0 - k * exp(-1.5 * r2);
    }
    return m;
}

// core clarity (v2 look knob, pure): dust -> transparent in a gaussian
// core window (sigma 35 x 18 deg)
float riftClarityMul(float dlDeg, float bDeg)
{
    float cw = clamp(LOOK_CORE_CLARITY, 0.0, 4.0)
             * exp(-(dlDeg * dlDeg) / 1225.0 - (bDeg * bDeg) / 324.0);
    return max(0.0, 1.0 - cw);
}

// (riftBandSmooth retired: the density ovals ARE the band body)

// WING: the off-plane trim. NEVER carved — it is mostly the IR-vs-
// visible population correction plus the Gould-belt average, not
// literal cloud cover; texturing it mottled the entire sky (user
// finding on the white debug view).
float riftWingTau(vec2 lonLat, float bDeg)
{
    return 3.2 * (1.0 - sechPow(bDeg / 14.0, 1.5));
}

#if P6_COMPILE_CHEAP  // P9 flips this on (star-density coupling)
// ---- the ANALYTIC control field: measured mean optical depth — the
// cheap no-noise dust for P9's star-density coupling (evaluated once
// per pixel direction there — must stay cheap; NO noise here).
// NOTE for P9: star-count extinction is much harsher than glow
// extinction (Gaia's black lane vs the photo's subtle one) — the star
// pass should AMPLIFY this tau in its density mapping, not use it 1:1.
float evalDustTauCheap(vec2 lonLat)
{
    float bDeg  = degrees(lonLat.y);
    float dlDeg = degrees(wrapLonDistance(lonLat.x, 0.0));
    return max(P6_LAYER_GAIN, 0.0) * riftClarityMul(dlDeg, bDeg)
         * max(P6_DEPTH, 0.0)
         * ((riftDensityBody(lonLat, dlDeg, bDeg) + riftFeatureBoost(dlDeg, bDeg))
              * riftBandEnvelope(bDeg) * riftVoidMul(dlDeg, bDeg)
            + riftWingTau(lonLat, bDeg));
}
#endif

// The raw noise field: big shapes + small tearing, stretched along the
// band and domain-warped, sampled seam-free on the galactic unit
// sphere. Exposed for the debug views.
float riftNoiseField(vec2 lonLat)
{
    float cb = cos(lonLat.y);
    vec3 dir = vec3(cb * cos(lonLat.x), cb * sin(lonLat.x),
                    sin(lonLat.y) * max(P6_NOISE_STRETCH, 0.05));
    vec3 q = dir * (60.0 / max(P6_NOISE_SCALE_DEG, 0.5));
    // domain warp: two cheap fbm scalars bend the filaments
    float w1 = fbm3(q * 0.37 + vec3(31.7,  7.3, 19.1), 2, 0.5, 2.0) - 0.5;
    float w2 = fbm3(q * 0.37 + vec3( 3.1, 41.9, 11.7), 2, 0.5, 2.0) - 0.5;
    q += max(P6_NOISE_WARP, 0.0) * 3.0 * vec3(w1, w2, 0.5 * (w1 - w2));
    return fbm3(q, 4, 0.55, 2.1)
         + max(P6_NOISE_RAGGED, 0.0)
         * (fbm3(q * 4.3 + vec3(7.7, 3.3, 1.1), 3, 0.5, 2.2) - 0.5);
}

// Coverage: how filled-in the dust is — from the (masked) mean depth,
// plus the traced-feature solidity kicker (Gaia finding: the streamers
// are near-continuous, not sparse). Exposed for the debug views.
float riftCoverageAt(float D, float fb)
{
    return clamp(max(P6_COVERAGE, 0.0)
               * (1.0 - exp(-D / max(P6_COV_D0, 0.05)))
               + 0.35 * min(fb, 1.0), 0.0, 1.0);
}

// ---- the FULL field: noise realizes the shapes (Buffer C only).
// ONE shared evaluation (struct) — the render path and every debug view
// read the same instance, so the heavy data loops are instantiated once
// per call site (separate per-view calls blew up the D3D unroll budget).
struct RiftField
{
    float tau;      // final optical depth (all knobs applied)
    float wingTau;  // the wing's share of tau (same knobs) — debug use
    float body;     // band smooth depth (veil + lane), raw
    float fb;       // traced-anatomy boost, raw
    float env;      // band envelope mask (user green lines)
    float vm;       // void-zone multiplier (user red circles)
    float cov;      // coverage after masks
};

RiftField riftEval(vec2 lonLat)
{
    RiftField F;
    float bDeg  = degrees(lonLat.y);
    float dlDeg = degrees(wrapLonDistance(lonLat.x, 0.0));
    F.body = riftDensityBody(lonLat, dlDeg, bDeg);
    F.fb   = riftFeatureBoost(dlDeg, bDeg);
    F.env  = riftBandEnvelope(bDeg);
    F.vm   = riftVoidMul(dlDeg, bDeg);
    float D    = max(P6_DEPTH, 0.0) * (F.body + F.fb) * F.env * F.vm;
    float wing = max(P6_DEPTH, 0.0) * riftWingTau(lonLat, bDeg);
    F.cov = riftCoverageAt(D, F.fb);

    float amt = clamp(P6_NOISE_AMOUNT, 0.0, 1.0);
    if (amt > 0.001 && D > 0.001)
    {
        float n    = riftNoiseField(lonLat);
        float th   = mix(0.72, 0.28, F.cov);
        float soft = max(P6_EDGE_SOFT, 0.01);
        float mask = smoothstep(th - soft, th + soft, n);
        float carved = min(mask / max(F.cov, 0.15), 2.5);
        // nucleus guard: a SMALL window over the crossing keeps a tau
        // floor so no lucky noise hole ever reopens the view of the
        // true center (peak gate: the visible maximum is the Sgr cloud)
        float guard = exp(-dlDeg * dlDeg / 100.0
                          - (bDeg - 1.5) * (bDeg - 1.5) / 20.0);
        carved = max(carved, guard);
        D *= mix(1.0, carved, amt);
    }

    float k   = max(P6_LAYER_GAIN, 0.0) * riftClarityMul(dlDeg, bDeg);
    F.wingTau = k * wing;
    F.tau     = k * (D + wing);
    return F;
}

float evalDustTau(vec2 lonLat) { return riftEval(lonLat).tau; }

// Puppis/Vela glow patch: real extra visible emission (Gum region),
// photo-measured; added AFTER the extinction, like the landmarks.
float evalPuppisPatch(vec2 lonLat)
{
    float w = max(P6_PATCH_W, 0.0);
    if (w <= 0.0) return 0.0;
    float dl = mod(degrees(lonLat.x) - 237.8 + 540.0, 360.0) - 180.0;
    float db = degrees(lonLat.y) - 0.5;
    float u = dl / 24.3;
    float v = db / 8.4;
    float r2 = u * u + v * v;
    if (r2 >= 9.0) return 0.0;
    const float LIFT = exp(-18.0);
    return w * (exp(-2.0 * r2) - LIFT) / (1.0 - LIFT);
}

#endif // GALAXY_PHASE >= 6

//==================================================================
//               --- MAP MODE + DEBUG HELPERS ---
//==================================================================

// Map mode: fragCoord -> (lon, lat) radians, matching the reference panorama
// convention exactly (validated in P1): equirect, center (0,0), lon increasing
// LEFTward, lat up. gl_FragCoord origin is bottom-left, so top row = lat +90.
vec2 mapLonLatFromFrag(vec2 fragCoord, vec3 iResolution)
{
    vec2 uv = fragCoord / iResolution.xy;
    return vec2((0.5 - uv.x) * TAU, (uv.y - 0.5) * PI);
}

#if SHOW_DEBUG

// 15-degree graticule for map mode. Grid green, zero lines magenta —
// deliberately different hues from the reference grid's blue/red so any
// misalignment shows as separated colored lines in the overlay.
vec4 mapGraticule(vec2 lonLat, vec3 iResolution)
{
    vec2 deg = degrees(lonLat);
    float widthDeg = 1.5 * (360.0 / iResolution.x); // ~1.5 px in longitude terms
    float dl = abs(mod(deg.x + 7.5, 15.0) - 7.5);
    float db = abs(mod(deg.y + 7.5, 15.0) - 7.5);
    float grid = max(step(dl, widthDeg), step(db, widthDeg));
    float zero = max(step(abs(deg.x), widthDeg * 1.7), step(abs(deg.y), widthDeg * 1.7));
    vec3 color = mix(vec3(0.2, 0.9, 0.4), vec3(1.0, 0.2, 0.9), zero);
    return vec4(color, max(grid * 0.7, zero * 0.95));
}

#endif // SHOW_DEBUG
