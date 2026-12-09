// ============================================================================
// COMMON — Milky Way v2
// P2 foundation: control panel, math/hash/fbm, color, camera, celestial
// rotation, galactic frame, galaxy field stubs, display transform (FROZEN),
// debug + map-mode helpers.
//
// Coding rules (P2, permanent):
//  - NEVER read a field of an `out` parameter — GLSL ES 3.00 leaves out-params
//    undefined at function entry (v1 relied on driver aliasing). Build a local
//    and return it, or use `inout`.
//  - Layer intensities are RATIOS vs the calibration anchor (section 3).
//  - Debug features live behind #if SHOW_DEBUG and must compile out to zero
//    cost when SHOW_DEBUG is 0.
// ============================================================================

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

// HARNESS_TUNING: the harness tuning panel overrides every guarded block below
// via live uniforms; pasted into Shadertoy these file values apply.
#ifndef HARNESS_TUNING
#define LOOK_EXPOSURE    1.25  // linear gain before tonemap. ~1.25 astrophoto
                               // (default) | ~0.35 enhanced naked-eye | ~0.12 strict
#define LOOK_SATURATION  1.0   // luminance-preserving; 1.0 = identity.
                               // Hook is wired now, tuned in P10.
#define LOOK_CORE_CLARITY 0.0  // 0 = visible sky (dust as observed) | 1 = IR-ish:
                               // core dust turns transparent + bulge shines through
                               // (cf. cobe-dirbe-bulge-nir.png) | >1 pushes further.
#endif

/*------------------------------------------
  2. DISPLAY TRANSFORM — FROZEN at P2
  (tuning protocol rule 1: every gate is judged through this chain;
  changing it re-opens every previously accepted gate)
--------------------------------------------*/

#define DISPLAY_GAMMA   2.2
#define DISPLAY_DITHER  1      // 1/255 hash dither pre-gamma (v1 behavior)

/*------------------------------------------
  3. CALIBRATION (F20)
  Anchor: surface brightness of the LARGE SAGITTARIUS STAR CLOUD = 1.0 in
  HDR units. Every layer's intensity is a ratio against it. Reference
  DISPLAY-space ratios (measured on the ESO panorama, V2 Landmark Atlas):
  center 0.94, Norma 0.80, Cygnus 0.51, sky floor 0.076 — always checked
  POST-tonemap on captures (protocol rule 8), never baked into linear HDR.
--------------------------------------------*/

#define CAL_ANCHOR_HDR  1.0    // HDR luminance of the anchor patch

/*------------------------------------------
  4. CAMERA
--------------------------------------------*/

#define CAMERA_START_POSITION     ORIGIN
#define CAMERA_START_TARGET       AXIS_FORWARD
#define CAMERA_START_UP           AXIS_UP

#define CAMERA_START_FOV_DEGREES  46.0  // matched to the core reference photo (18mm APS-C) for P4+ perspective gates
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
                                          // 0 during v2 authoring (stable view for
                                          // reference comparison) — restore ~0.005
                                          // at P13 defaults sweep.

/*------------------------------------------
  6. SKY — Buffer A (F16)
  HDR values sized so the sky floor lands near display ratio 0.076 of the
  anchor through the frozen transform (verified on captures, not derived).
--------------------------------------------*/

#define SKY_ZENITH_HDR        vec3(0.0005, 0.0009, 0.0019)  // deep-sky blue floor
#define SKY_HORIZON_HDR       vec3(0.0020, 0.0040, 0.0050)  // hazy teal near ground
#define SKY_AIRGLOW_HDR       vec3(0.0007, 0.0028, 0.0021)  // faint green emission band
// Sized so Buffer A alone sits just under the reference sky-floor display
// ratio (0.076 of anchor) — unresolved starlight (Buffer B, P9) adds the rest.
#define SKY_AIRGLOW_CENTER    0.15   // altitude fraction of the airglow band peak
#define SKY_AIRGLOW_TIGHTNESS 15.0   // gaussian tightness of the band

/*------------------------------------------
  7. GALAXY — frame + field (F3, F5..F9 land here)
  Frame is parameterized: artistic default now, real J2000 pluggable later.
--------------------------------------------*/

#define GALAXY_NORTH_DIR   AXIS_UP       // galactic plane normal (celestial space)
#define GALAXY_CENTER_DIR  AXIS_FORWARD  // toward galactic center (projected in-plane)

// Glow ceiling: the |b| latitude where the field is exactly zero (also the
// perf early-out). The field fades smoothly across GALAXY_LAT_FADE_DEG just
// below it, so the shortcut can never print an edge on screen.
#ifndef HARNESS_TUNING
#define GALAXY_MAX_ABS_LAT_DEG 35.0
#endif
#define GALAXY_MAX_ABS_LAT radians(GALAXY_MAX_ABS_LAT_DEG)

// Rendering guard, not a look control: a feature thinner than this (~one map
// pixel) cannot be drawn as shape — a peak-normalized profile would alias
// into a hard 1px line, and a size tapering through zero would end in a hard
// bright tip (user-reported on the thin disk). Anything below this size
// renders AT this size with proportionally less light, so tapers FADE out.
#define GALAXY_MIN_DRAW_DEG 0.15

/* --- Skeleton (F5) — THE GLOW STAGE (P4 rebuild, 2026-07-10) ---
   Stage 0 is ONLY the light the galaxy emits — no dust of any kind. It is
   the IR-comparable layer: shape-checked against the cobe-dirbe references
   (smooth falloff along the band, thin disk ridge, cuspy bulge). Brightness
   calibration against the visible panorama belongs to the dust stage
   (glow x dust = photo); the HDR peaks here are working defaults for the
   tuning panel, not fitted values.                                        */

#ifndef HARNESS_TUNING
#define GALAXY_DISK_PEAK_HDR   0.082  // thin-disk ridge HDR peak at lon 0
#define GALAXY_BULGE_PEAK_HDR  0.30   // bulge HDR peak (the nucleus blaze)
#endif

// Photo-fitted VISIBLE envelope every 30 deg of longitude (index 0 = lon 0,
// increasing lon), Catmull-Rom-interpolated + wrapped. NOT part of the P4
// glow: this is DATA for the dust stage, where deep dust will be derived so
// glow x dust lands on the photograph. Values inherited from the previous
// build; re-validated when dust is rebuilt.
const float GALAXY_LON_LUM[12] = float[12](
    1.00, 0.34, 0.29, 0.31, 0.115, 0.08, 0.045, 0.20, 0.36, 0.25, 0.70, 0.58);

/* Disk: ONE smooth emitted-light curve along the band (brightest toward the
   center, gentle decline to a floor at the anticenter) x sech^2 vertical
   profiles. sech^2 = sharp ridge with soft exponential shoulders, the
   physical profile of an edge-on sheet of stars (user-reviewed: gaussians
   read as "blurry gradient, not an object of light"). Every dip and bright
   patch that photographs show on top of this is dust or star clouds —
   later stages, in physical order.                                        */
#ifndef HARNESS_TUNING
#define GALAXY_THIN_ANTI_DIM        0.93  // ridge: how much it dims by the
                                          // anticenter (0 = uniform band; the
                                          // ON-switch for the along-band fade)
#define GALAXY_THIN_FALLOFF_DEG     60.0  // ridge: e-folding of that descent
#define GALAXY_THICK_ANTI_DIM       0.93  // halo: its own dimming amount ...
#define GALAXY_THICK_FALLOFF_DEG    60.0  // ... and its own falloff length
#define GALAXY_THIN_H_CORE_DEG      1.8   // thin-disk sech^2 scale height at the core
#define GALAXY_THIN_H_ANTI_DEG      4.0   // ... widening toward the anticenter
#define GALAXY_THIN_SHAPE           2.0   // vertical profile exponent, sech^p:
                                          // 2 = physical edge-on sheet; lower =
                                          // foggier wings, higher = harder ridge
#define GALAXY_DISK_HALF_LEN_DEG    180.0 // where the band ends, in degrees of
                                          // longitude from the core. 180 = no
                                          // end: the band wraps the whole sky
                                          // (reality, and the default look).
#define GALAXY_DISK_END_SOFT_DEG    15.0  // how far past the end the light takes
                                          // to fade (degrees along the band).
                                          // The end is one radial falloff in ALL
                                          // directions — with the local ridge
                                          // height it sets the corner radii of
                                          // the band's stadium shape.
#define GALAXY_THICK_H_CORE_DEG     8.7   // thick-disk sech^2 scale height at the
                                          // core ...
#define GALAXY_THICK_H_ANTI_DEG     8.7   // ... and at the anticenter (same
                                          // widening blend as the thin disk)
#define GALAXY_THICK_AMOUNT         0.20  // thick amplitude relative to thin
#define GALAXY_LAT_FADE_DEG         7.0   // width of the fade-to-zero band ending
                                          // at GALAXY_MAX_ABS_LAT (starts where
                                          // the field is already ~2 display steps)
#endif

/* Bulge + bar + nucleus as ONE body: a tilted, elongated central swelling.
   One distance metric — contours boxy near the middle (the IR bulge is
   boxy/peanut-shaped) relaxing to elliptical outward, so there are no seams
   between stacked pieces and no box edges printed at the rim (both were
   user-reported defects of the old four-piece bulge). One radial law — a
   cusp exp(-k * r^alpha) with alpha < 1: brightness keeps RISING into the
   center (a gaussian's flat top reads as "blurry glow"), rounded off only
   inside the nucleus radius so the central blaze has a finite size, with a
   gaussian outer term giving the cusp's slow tail a defined edge (untamed,
   it veiled the entire sky at ~10/255 — P7f finding).                      */
#ifndef HARNESS_TUNING
#define GALAXY_BULGE_R_LON_DEG      8.0   // bulge unit radius along the plane
#define GALAXY_BULGE_R_LAT_DEG      4.0   // ... across the plane (~2:1 flat, IR)
#define GALAXY_BULGE_TILT_DEG      -4.0   // bar hint: slight tilt vs the plane
#define GALAXY_BULGE_BOXINESS       2.6   // superellipse exponent near the middle
#define GALAXY_BULGE_BOX_RELAX_R    1.2   // contours fully elliptical past 2x this
#define GALAXY_BULGE_CUSP_K         2.4   // cusp steepness
#define GALAXY_BULGE_CUSP_ALPHA     0.35  // cusp shape (lower = pointier center)
#define GALAXY_BULGE_NUCLEUS_R0     0.1   // nucleus radius (bulge-radius units):
                                          // rounds the cusp tip into a finite blaze
#define GALAXY_BULGE_OUTER_R        3.0   // gaussian outer edge (bulge-radius units)
// Whole-layer gains (handles for the tuning panel; 1.0 = as authored)
#define GALAXY_LANDMARK_GAIN        1.0   // scales every landmark's luminance
#define GALAXY_RIFT_TAU_GAIN        1.0   // scales all rift/dark-feature depths
#define GALAXY_RIFT_WIDTH_GAIN      1.0   // scales all rift/dark-feature widths
#endif

/* --- Landmarks (F6), from the TRACED atlas table ---
   Two vec4s per landmark (portable across drivers; const struct arrays are not):
     A = (lon deg, lat deg, semiMajor deg, semiMinor deg)   [extents are 2-sigma]
     B = (cos PA, sin PA, luminance HDR, unused)            [PA precomputed - do
                                                             not rely on const-
                                                             folding sin()]
   Luminances seeded from atlas peak-minus-bg, refined by the render-measure
   loop. Order: largeSgr, m24, scutum, aquila, cygnus, carina, centaurus,
   norma, scoAra, auriga(broad patch @165 found in P4), lmc, smc, m31.       */

#define GALAXY_LANDMARK_COUNT 13
const vec4 GALAXY_LANDMARK_A[13] = vec4[13](
    vec4(  3.2, -3.1, 3.4, 2.7),   // Large Sagittarius star cloud (THE anchor)
    vec4( 13.0, -1.5, 2.0, 1.8),   // M24
    vec4( 23.9, -2.3, 2.8, 2.0),   // Scutum
    vec4( 40.3, -3.3, 7.4, 2.5),   // Aquila patches
    vec4( 68.1,  3.2, 7.1, 3.4),   // Cygnus cloud
    vec4(286.0,  0.3, 4.3, 2.4),   // Carina
    vec4(314.3, -0.7, 8.6, 2.8),   // Centaurus stretch
    vec4(328.5, -1.2, 4.2, 2.4),   // Norma
    vec4(345.7, -2.3, 5.5, 2.5),   // Scorpius/Ara
    vec4(165.0, -1.0, 8.0, 3.0),   // Auriga/Perseus-arm broad patch
    vec4(277.7,-31.6, 4.0, 3.8),   // LMC
    vec4(300.7,-42.8, 2.2, 1.9),   // SMC
    vec4(117.8,-23.3, 1.7, 0.8));  // M31
/* --- Great Rift + dark features (F7), from the TRACED atlas spine ---
   Spine: (unwrapped lon deg, lat deg, half-width deg, tau) per control point,
   interpolated along segments. Lon is unwrapped (354 -> -6 etc.) so the chain
   crosses lon=0 continuously. tau profile: s * exp(-(d/w)^2), max over segments.
   NOTE: extinction applies to the SKELETON only — landmark luminances were
   measured post-extinction from the photo (they are the bright windows). */

#define GALAXY_SPINE_COUNT 18
const vec4 GALAXY_SPINE[18] = vec4[18](
    vec4( 85.0,  2.5, 2.5, 1.0),   // Northern Coalsack / Cygnus start
    vec4( 80.0, -1.0, 2.5, 1.4),   // lane dives BELOW the Cygnus cloud (user-traced)
    vec4( 72.0, -2.0, 3.0, 1.7),
    vec4( 62.0, -2.2, 3.0, 1.7),
    vec4( 55.0,  0.5, 2.5, 1.2),
    vec4( 48.0,  1.5, 2.5, 1.2),
    vec4( 36.0,  2.5, 3.5, 1.5),   // Aquila
    vec4( 26.0,  4.0, 4.5, 1.8),   // widths raised after raw-panorama silhouette
    vec4( 16.0,  5.0, 6.0, 2.0),   // review: the core dark region is a broad
    vec4(  6.0,  3.5, 6.0, 2.2),   // wedge, not a narrow lane (p7b capture)
    vec4(  0.0,  2.5, 5.5, 2.2),   // the crossing that hides the geometric center
    vec4( -6.0,  1.5, 5.0, 2.0),
    vec4(-12.0,  2.0, 2.5, 1.0),   // southern extension (weaker, braided)
    vec4(-20.0,  0.0, 2.0, 0.8),
    vec4(-28.0,  2.5, 2.0, 0.8),
    vec4(-38.0,  2.5, 2.0, 0.8),
    vec4(-48.0, -1.0, 2.0, 0.9),
    vec4(-56.0, -1.8, 2.5, 1.2));  // merges toward the Coalsack

#define GALAXY_RIVER_COUNT 3      // rho Oph "Dark River" branch — broadened per
const vec4 GALAXY_RIVER[3] = vec4[3](   // the raw-panorama silhouette review
    vec4( 16.0,  5.0, 5.0, 0.8),
    vec4(  5.0,  9.0, 6.0, 0.8),
    vec4( -7.0, 17.0, 7.0, 0.7));

// Dark ellipses: A = (lon, lat, semiMaj deg, semiMin deg), B = (cosPA, sinPA, tau, 0)
#define GALAXY_DARK_COUNT 4
const vec4 GALAXY_DARK_A[4] = vec4[4](
    vec4(302.2, -1.8, 5.4, 3.7),   // Coalsack (bites into the band next to Crux)
    vec4(  0.0,  4.5, 2.5, 1.8),   // Pipe Nebula analog
    vec4(353.1, 16.9, 6.0, 5.6),   // rho Oph dark complex
    vec4( 27.0,  7.0, 8.0, 5.0));  // Serpens/Aquila dark wedge (silhouette review)
const vec4 GALAXY_DARK_B[4] = vec4[4](
    vec4( 0.7071, -0.7071, 1.5, 0.0),
    vec4( 1.0000,  0.0000, 1.0, 0.0),
    vec4( 0.8910, -0.4540, 0.8, 0.0),
    vec4( 0.9848,  0.1736, 0.9, 0.0));

// Luminances re-fit after the IR-driven bulge/bar rework (P7f): core-adjacent
// landmarks sit on a brighter legitimate pedestal now and carry less of their own.
const vec4 GALAXY_LANDMARK_B[13] = vec4[13](
    vec4( 0.9945, -0.1045, 0.0330, 0.0),
    vec4( 0.8572, -0.5150, 0.0068, 0.0),
    vec4( 0.1564, -0.9877, 0.0153, 0.0),
    vec4( 0.9998, -0.0175, 0.0096, 0.0),
    vec4( 0.9994, -0.0349, 0.0110, 0.0),
    vec4( 0.9205,  0.3907, 0.0157, 0.0),
    vec4( 0.9703, -0.2419, 0.0120, 0.0),
    vec4( 0.9397, -0.3420, 0.0172, 0.0),
    vec4( 0.9998,  0.0175, 0.0142, 0.0),
    vec4( 1.0000,  0.0000, 0.0088, 0.0),
    vec4( 0.2756,  0.9613, 0.0168, 0.0),
    vec4( 0.9613,  0.2756, 0.0042, 0.0),
    vec4( 0.7431,  0.6691, 0.0011, 0.0));

/* --- Dust texture (F8) — Buffer C / evalGalaxyFieldFull ONLY ---
   Noise textures the PLACED structure; it never invents structure (that is
   the atlas's job). Sampled on the galactic-frame unit sphere: seam-free,
   rigid under sky rotation. */

#ifndef HARNESS_TUNING
#define DUST_FREQ_BIG        10.0   // big shapes: ~5-6 deg features along the band
#define DUST_FREQ_SMALL      30.0   // raggedness: ~2 deg tearing
#define DUST_SMALL_MIX       0.35   // small-scale emphasis in the combined field
#define DUST_STRETCH_LAT     2.5    // filaments elongated ALONG the plane
#define DUST_WARP            0.10   // domain warp (kills straight-line artifacts)
#define DUST_MOD_DEPTH       0.55   // spine tau modulation: tau x [0.45 .. 1.55],
                                    // clamped by construction — rift never erased,
                                    // lanes never black-holed
// Freckling is TEXTURE, not net dimming: the skeleton was fitted to the visible
// reference which already contains the band's mean dust absorption. Strength and
// rarity kept low so the mean brightness drift stays within a few percent.
#define DUST_FRECKLE_TAU     0.32   // general plane-proximity dust (full band)
#define DUST_FRECKLE_H_DEG   4.0    // freckling confined near the plane
#define DUST_FRECKLE_CUT     0.66   // noise threshold: sparse dark patches
#endif
#define DUST_EXTINCTION_RGB  vec3(0.82, 1.00, 1.32)  // kB > kG > kR (real dust
                                    // reddening ratios): lane edges warm brown at
                                    // astrophoto exposure, gray at naked-eye

/*------------------------------------------
  8. DEBUG (trimmed enum; grows only when a step can't be verified without)
--------------------------------------------*/

#define SHOW_DEBUG            1

#define DEBUG_OFF             0
#define DEBUG_VIEW_RAY        1
#define DEBUG_GALACTIC_RING   2   // galactic equator + lon ticks + center marker
#define DEBUG_MAP_MODE        3   // galactic equirect map render (authoring view)

// DEBUG_MODE and GALAXY_STAGE are #ifndef-guarded so the harness can inject
// overrides ahead of this file; pasted into Shadertoy the defaults apply.
#ifndef DEBUG_MODE
#define DEBUG_MODE            DEBUG_OFF
#endif
#define DEBUG_MAP_GRATICULE   0   // draw 15-degree graticule in map mode
#ifndef GALAXY_STAGE
#define GALAXY_STAGE          3   // construction stage selector (harness overrides):
                                  // 0 = skeleton only (pre-extinction; the
                                  //     IR-comparable view, cf. cobe-dirbe refs)
                                  // 1 = + landmarks (P5)
                                  // 2 = + analytic rift, no texture (P6)
                                  // 3 = full: textured dust + reddening (P7)
#endif

#define ERROR_COLOR           MAGENTA

/*------------------------------------------
  9. PERFORMANCE (empty until P12: QUALITY tiers land here)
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

// Used from P9 (the v1 starfield being ported there depends on it).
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

// 3D value noise — used for dust texture sampled on the galactic-frame unit
// sphere: inherently seam-free in longitude and rigid under sky rotation.
float valueNoise3(vec3 p)
{
    vec3 i = floor(p);
    vec3 f = fract(p);
    vec3 u = f * f * (3.0 - 2.0 * f);
    float n000 = hash13(i);
    float n100 = hash13(i + vec3(1, 0, 0));
    float n010 = hash13(i + vec3(0, 1, 0));
    float n110 = hash13(i + vec3(1, 1, 0));
    float n001 = hash13(i + vec3(0, 0, 1));
    float n101 = hash13(i + vec3(1, 0, 1));
    float n011 = hash13(i + vec3(0, 1, 1));
    float n111 = hash13(i + vec3(1, 1, 1));
    return mix(mix(mix(n000, n100, u.x), mix(n010, n110, u.x), u.y),
               mix(mix(n001, n101, u.x), mix(n011, n111, u.x), u.y), u.z);
}

float fbm3(vec3 p, int octaves, float gain, float lacunarity)
{
    float total = 0.0;
    float amplitude = 1.0;
    float maxAmplitude = 0.0;
    for (int i = 0; i < 5; ++i)   // hard cap; octaves <= 5
    {
        if (i >= octaves) break;
        total        += valueNoise3(p) * amplitude;
        maxAmplitude += amplitude;
        p             = p * lacunarity + vec3(17.3, 9.1, 4.7);
        amplitude    *= gain;
    }
    return total / maxAmplitude;
}

/*--------------------------------------
          Color & Photometry
----------------------------------------*/

float luminance(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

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
// may tonemap, gamma, or dither.
// AMENDED P5 (2026-07-09): dither moved AFTER gamma. v1 dithered pre-gamma,
// which at true black amplifies +-1/255 through the gamma curve into a ~10/255
// black-level lift — a defect, not a look. Post-gamma dither is +-1 display
// LSB as intended. All prior brightness calibrations re-run after this change
// (protocol rule 1).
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
//               --- GALAXY FIELD (F5..F9 stubs) ---
// Two variants, one authoring source:
//   Full  -> Buffer C only (will gain fbm dust texture, mottling)
//   Cheap -> Buffer B star coupling (analytic only, NO fbm, evaluated once
//            per pixel direction) — perf constraint from the plan, in the
//            signature from day one.
//==================================================================

struct GalaxyField
{
    float skeletonLum;     // integrated starlight skeleton (HDR, anchor-relative)
    float landmarkLum;     // landmark star clouds (HDR, anchor-relative)
    float dustTau;         // extinction optical depth (unitless)
    float starDensityMult; // multiplier for star probability / unresolved light
};

GalaxyField emptyGalaxyField()
{
    GalaxyField f;
    f.skeletonLum     = 0.0;
    f.landmarkLum     = 0.0;
    f.dustTau         = 0.0;
    f.starDensityMult = 1.0;
    return f;
}

// Rift optical depth at pDeg = (wrapped lon deg, lat deg): max over the spine
// segments' gaussian profiles, plus the Dark River branch and dark ellipses.
float evalRiftTau(vec2 pDeg)
{
    // bounding gate: everything dark lives in lon [-66, 95] x |b| < 24
    if (pDeg.x > 95.0 || pDeg.x < -66.0 || abs(pDeg.y) > 24.0) return 0.0;

    float tau = 0.0;
    for (int i = 0; i < GALAXY_SPINE_COUNT - 1; i++)
    {
        vec4 A = GALAXY_SPINE[i];
        vec4 B = GALAXY_SPINE[i + 1];
        vec2 ab = B.xy - A.xy;
        float t = clamp(dot(pDeg - A.xy, ab) / dot(ab, ab), 0.0, 1.0);
        float d = length(pDeg - A.xy - ab * t);
        float w = mix(A.z, B.z, t) * GALAXY_RIFT_WIDTH_GAIN;
        float s = mix(A.w, B.w, t) * GALAXY_RIFT_TAU_GAIN;
        tau = max(tau, s * exp(-(d * d) / (w * w)));
    }
    for (int i = 0; i < GALAXY_RIVER_COUNT - 1; i++)
    {
        vec4 A = GALAXY_RIVER[i];
        vec4 B = GALAXY_RIVER[i + 1];
        vec2 ab = B.xy - A.xy;
        float t = clamp(dot(pDeg - A.xy, ab) / dot(ab, ab), 0.0, 1.0);
        float d = length(pDeg - A.xy - ab * t);
        float w = mix(A.z, B.z, t) * GALAXY_RIFT_WIDTH_GAIN;
        float s = mix(A.w, B.w, t) * GALAXY_RIFT_TAU_GAIN;
        tau = max(tau, s * exp(-(d * d) / (w * w)));
    }
    for (int i = 0; i < GALAXY_DARK_COUNT; i++)
    {
        vec4 A = GALAXY_DARK_A[i];
        vec4 B = GALAXY_DARK_B[i];
        float dl = mod(pDeg.x - A.x + 180.0, 360.0) - 180.0;
        float db = pDeg.y - A.y;
        if (abs(dl) > 3.0 * A.z || abs(db) > 3.0 * A.z) continue;
        float u = ( B.x * dl + B.y * db) / (A.z * GALAXY_RIFT_WIDTH_GAIN);
        float v = (-B.y * dl + B.x * db) / (A.w * GALAXY_RIFT_WIDTH_GAIN);
        float r2 = u * u + v * v;
        if (r2 < 9.0) tau = max(tau, GALAXY_RIFT_TAU_GAIN * B.z * exp(-2.0 * r2));
    }
    return tau;
}

// Smooth wrapped interpolation of the 12-point VISIBLE-envelope curve
// (GALAXY_LON_LUM — dust-stage data, not part of the P4 glow).
// Catmull-Rom (C1-continuous through the points): the first draft used
// per-segment smoothstep, whose zero slope at EVERY control point produced a
// 30-degree-periodic scalloping along the band ("sine wave on the disk",
// user-reported). max() guards spline overshoot below zero at the dim dip.
float galaxyLonCurve(float lonRad)
{
    float u = fract(lonRad / TAU + 1.0) * 12.0;   // wraps; index 0 at lon = 0
    int i1 = int(u) % 12;
    int i0 = (i1 + 11) % 12;
    int i2 = (i1 + 1) % 12;
    int i3 = (i1 + 2) % 12;
    float t = fract(u);
    float p0 = GALAXY_LON_LUM[i0], p1 = GALAXY_LON_LUM[i1];
    float p2 = GALAXY_LON_LUM[i2], p3 = GALAXY_LON_LUM[i3];
    float v = p1 + 0.5 * t * (p2 - p0
            + t * (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3
            + t * (3.0 * (p1 - p2) + p3 - p0)));
    return max(v, 0.0);
}

// The P4 glow's ONLY longitude law: the light the disk actually emits —
// brightest toward the center, one smooth decline to a floor at the
// anticenter. No photo-fitted dips, no soft-max hybrid: everything the
// visible band does on top of this smooth glow is dust (later stages).
// The thin and thick disks share the law's SHAPE but each has its own
// dimming amount and falloff length (full per-object control). dimAmt is
// the ON-switch: 0 = uniform band (falloff has nothing to shape then —
// the panel says so), 1 = fades to black at the anticenter.
float galaxyBandLon(float lonRad, float falloffDeg, float dimAmt)
{
    float aDeg = abs(degrees(wrapLonDistance(lonRad, 0.0)));
    return 1.0 - dimAmt * (1.0 - exp(-aDeg / max(falloffDeg, 1e-3)));
}
// The ridge's curve — also what the dormant dust stage derives against.
float galaxyDiskLon(float lonRad)
{
    return galaxyBandLon(lonRad, GALAXY_THIN_FALLOFF_DEG, GALAXY_THIN_ANTI_DIM);
}

GalaxyField evalGalaxyFieldCheap(vec2 lonLat)
{
    GalaxyField f = emptyGalaxyField();
    float lonDeg = degrees(lonLat.x);
    float bDegAll = degrees(lonLat.y);

    // Landmarks are evaluated everywhere (LMC/SMC/M31 live far off-band);
    // each is gated by a cheap bounding test before the rotated-ellipse math.
#if GALAXY_STAGE >= 1
    for (int i = 0; i < GALAXY_LANDMARK_COUNT; i++)
    {
        vec4 A = GALAXY_LANDMARK_A[i];
        float dl = mod(lonDeg - A.x + 180.0, 360.0) - 180.0;
        float db = bDegAll - A.y;
        float bound = 4.0 * A.z;                    // conservative: 4x major axis
        if (abs(dl) > bound || abs(db) > bound) continue;
        vec4 B = GALAXY_LANDMARK_B[i];
        float u = ( B.x * dl + B.y * db) / A.z;     // rotated, axis-normalized
        float v = (-B.y * dl + B.x * db) / A.w;
        float r2 = u * u + v * v;                   // extents are 2-sigma:
        if (r2 < 9.0) f.landmarkLum += GALAXY_LANDMARK_GAIN * B.z * exp(-2.0 * r2);
    }
#endif // GALAXY_STAGE >= 1

    // Skeleton |b| early-out: the band itself lives near the plane. latWindow
    // below fades the field smoothly to EXACTLY zero before this latitude, so
    // the shortcut is guaranteed invisible — the old hard cutoff printed
    // rectangle edges where the bulge halo was still a few display steps up.
    if (abs(lonLat.y) > GALAXY_MAX_ABS_LAT) return f;

    // Every division below is guarded with max(x, eps): the tuning panel has
    // no slider limits, and the "from scratch" baseline deliberately parks
    // sizes at ZERO — a zero size must render cleanly as "object absent",
    // never as a NaN (magenta) or a spec-undefined smoothstep.
    float bDeg = bDegAll;
    float gateDeg = GALAXY_MAX_ABS_LAT_DEG;
    float latWindow = 1.0 - smoothstep(gateDeg - max(GALAXY_LAT_FADE_DEG, 1e-3),
                                       gateDeg, abs(bDeg));

    // Disk: ONE smooth emitted-light curve along the band x (thin + thick)
    // sech^2 vertical profiles, peak-normalized. Thin disk widens toward the
    // anticenter.
    float anti = 0.5 - 0.5 * cos(lonLat.x);   // 0 at core, 1 at anticenter
    // THIN DISK: a 2D SHAPE, not a height-modulated line (user: "falloff in
    // all directions, like a rounded rectangle"). Its distance measure
    // combines |b| (in local ridge heights) with the longitude EXCESS past
    // the band's half-length (in end-softness units); the sech profile runs
    // over that distance — radial falloff, a stadium with round corners.
    // The band's end lives HERE and ONLY here (half-length + softness).
    // Height sliders shape THICKNESS only: negative heights act as zero —
    // a mid-band zero-crossing of the height is geometrically a pinch (the
    // "diamond tip" reported three times), so heights simply cannot end the
    // band anymore.
    float dlDeg = degrees(wrapLonDistance(lonLat.x, 0.0));
    float lonExcess = max(0.0, abs(dlDeg) - GALAXY_DISK_HALF_LEN_DEG)
                    / max(GALAXY_DISK_END_SOFT_DEG, 1e-3);
    float hThinRaw = mix(max(GALAXY_THIN_H_CORE_DEG, 0.0),
                         max(GALAXY_THIN_H_ANTI_DEG, 0.0), anti);
    float hThin = max(hThinRaw, GALAXY_MIN_DRAW_DEG);
    float dThin = sqrt(bDeg * bDeg / (hThin * hThin) + lonExcess * lonExcess);
    float eT = exp(-min(dThin, 20.0));
    float cT = 0.5 * (1.0 / eT + eT);
    float thin = pow(1.0 / cT, GALAXY_THIN_SHAPE)    // sech^p; p = 2 physical
               * saturate(hThinRaw / GALAXY_MIN_DRAW_DEG);
    // THICK DISK: wraps the WHOLE sky — no end term (user expectation, and
    // physically the faint halo doesn't stop where the bright ridge does).
    // Same core->anticenter height blend as the thin disk.
    float hKRaw = mix(max(GALAXY_THICK_H_CORE_DEG, 0.0),
                      max(GALAXY_THICK_H_ANTI_DEG, 0.0), anti);
    float hK = max(hKRaw, GALAXY_MIN_DRAW_DEG);
    float eK = exp(-min(abs(bDeg) / hK, 20.0));
    float cK = 0.5 * (1.0 / eK + eK);
    float thick = (1.0 / (cK * cK))
                * saturate(hKRaw / GALAXY_MIN_DRAW_DEG);
    float emitLon  = galaxyDiskLon(lonLat.x);  // the ridge's along-band glow
    float thickLon = galaxyBandLon(lonLat.x, GALAXY_THICK_FALLOFF_DEG,
                                   GALAXY_THICK_ANTI_DIM);
    float disk = (emitLon * thin + GALAXY_THICK_AMOUNT * thickLon * thick)
               / (1.0 + GALAXY_THICK_AMOUNT);

    // Bulge + bar + nucleus as ONE body (see the constants block for the
    // full design note): one tilted, elongated distance metric, boxy near
    // the middle relaxing to elliptical outward; one cusp radial law whose
    // tip is rounded inside the nucleus radius and whose tail is closed by
    // a gaussian outer edge.
    float tilt = radians(GALAXY_BULGE_TILT_DEG);   // dlDeg computed above
    float ctl = cos(tilt), stl = sin(tilt);
    vec2 q = vec2(( ctl * dlDeg + stl * bDeg) / max(GALAXY_BULGE_R_LON_DEG, GALAXY_MIN_DRAW_DEG),
                  (-stl * dlDeg + ctl * bDeg) / max(GALAXY_BULGE_R_LAT_DEG, GALAXY_MIN_DRAW_DEG));
    vec2 aq = abs(q);
    float rEll = length(q);
    float pB = max(GALAXY_BULGE_BOXINESS, 0.1);
    float rBox = pow(pow(aq.x, pB) + pow(aq.y, pB), 1.0 / pB);
    float rlx = max(GALAXY_BULGE_BOX_RELAX_R, 1e-3);
    float r = mix(rBox, rEll, smoothstep(rlx, 2.0 * rlx, rEll));
    // cusp with a rounded tip: rc >= R0 always, and subtracting the cusp's
    // own value at r = 0 keeps the profile peak-normalized (bulge(0) = 1)
    float r0 = GALAXY_BULGE_NUCLEUS_R0;
    float rc = sqrt(r * r + r0 * r0);
    float bulge = exp(-GALAXY_BULGE_CUSP_K * (pow(rc, GALAXY_BULGE_CUSP_ALPHA)
                                              - pow(r0, GALAXY_BULGE_CUSP_ALPHA))
                      - (r * r) / max(GALAXY_BULGE_OUTER_R * GALAXY_BULGE_OUTER_R, 1e-6))
                // sub-drawable bulge sizes fade out rather than alias (see
                // GALAXY_MIN_DRAW_DEG)
                * saturate(GALAXY_BULGE_R_LON_DEG / GALAXY_MIN_DRAW_DEG)
                * saturate(GALAXY_BULGE_R_LAT_DEG / GALAXY_MIN_DRAW_DEG);

    // Rift extinction + deep dust + core-clarity knob — DORMANT until the
    // dust stage (stage >= 2). Kept compiling behind the gate; the deep-dust
    // derivation will be re-derived when dust is rebuilt on the new glow.
    float tau = 0.0;
#if GALAXY_STAGE >= 2
    tau = evalRiftTau(vec2(lonDeg > 180.0 ? lonDeg - 360.0 : lonDeg, bDeg));
    // Deep dust: derived so glow x exp(-tau) lands on the photo-fitted
    // visible envelope (GALAXY_LON_LUM). max(0): the pure-emission glow can
    // sit below the visible fit at arm tangents; dust must never ADD light.
    float visLon = galaxyLonCurve(lonLat.x);
    tau += max(0.0, log(max(emitLon, 1e-4) / max(visLon, 1e-4)));
    float clarityW = LOOK_CORE_CLARITY
                   * exp(-(dlDeg * dlDeg) / (35.0 * 35.0) - (bDeg * bDeg) / (18.0 * 18.0));
    tau *= max(0.0, 1.0 - clarityW);
    bulge *= 1.0 + 0.5 * clarityW;
#endif

    disk  *= latWindow;
    bulge *= latWindow;
    f.skeletonLum = GALAXY_DISK_PEAK_HDR * disk + GALAXY_BULGE_PEAK_HDR * bulge;
    f.dustTau = tau;
    // Star coupling (consumed at the stars stage): density follows the light,
    // thins in dust.
    f.starDensityMult = (1.0 + 1.5 * (disk + bulge)) * mix(1.0, 0.3, saturate(tau));
    return f;
}

GalaxyField evalGalaxyFieldFull(vec2 lonLat)
{
    GalaxyField f = evalGalaxyFieldCheap(lonLat);
#if GALAXY_STAGE >= 3
    if (abs(lonLat.y) > GALAXY_MAX_ABS_LAT) return f;   // dust lives near the plane

    // Sample point on the galactic unit sphere, latitude-compressed so dust
    // filaments stretch along the band.
    float cb = cos(lonLat.y);
    vec3 sp = vec3(cb * cos(lonLat.x), cb * sin(lonLat.x),
                   sin(lonLat.y) * DUST_STRETCH_LAT);

    // small domain warp kills straight procedural seams
    vec3 wp = sp * DUST_FREQ_BIG;
    wp += DUST_WARP * (vec3(valueNoise3(sp * 4.1 + 11.0),
                            valueNoise3(sp * 4.1 + 47.0),
                            valueNoise3(sp * 4.1 + 83.0)) - 0.5) * DUST_FREQ_BIG;

    float nBig   = fbm3(wp, 4, 0.5, 2.0);
    float nSmall = fbm3(sp * DUST_FREQ_SMALL, 3, 0.5, 2.0);
    float n = mix(nBig, nSmall, DUST_SMALL_MIX);

    // 1) texture the analytic spine tau (bounded modulation: never erased,
    //    never black-holed)
    f.dustTau *= mix(1.0 - DUST_MOD_DEPTH, 1.0 + DUST_MOD_DEPTH, n);

    // 2) general plane-proximity freckling: the full-band dust mottling
    //    (Cepheus, Taurus, Vela ... every longitude, weaker than the rift)
    float bDeg = degrees(lonLat.y);
    float plane = exp(-(bDeg * bDeg) / (DUST_FRECKLE_H_DEG * DUST_FRECKLE_H_DEG));
    f.dustTau += DUST_FRECKLE_TAU * plane
               * smoothstep(DUST_FRECKLE_CUT, DUST_FRECKLE_CUT + 0.25, nSmall);
#endif // GALAXY_STAGE >= 3

    return f;
}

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

// Perspective verification overlay: galactic equator ring + 30-degree
// longitude ticks + red marker at the galactic center direction.
vec3 overlayGalacticRing(vec3 color, vec3 dirCelestial, GalaxyFrame gf)
{
    vec2 ll = galacticLonLat(gf, dirCelestial);
    float latDeg = degrees(ll.y);
    float lonDeg = degrees(ll.x);

    float ring = 1.0 - smoothstep(0.25, 0.6, abs(latDeg));
    float dTick = abs(mod(lonDeg + 15.0, 30.0) - 15.0);
    float tick = (1.0 - smoothstep(0.5, 1.0, dTick))
               * (1.0 - smoothstep(2.0, 3.5, abs(latDeg)));
    float cosToCenter = clamp(dot(dirCelestial, gf.axisU), -1.0, 1.0);
    float center = 1.0 - smoothstep(1.0, 2.0, degrees(acos(cosToCenter)));

    color = mix(color, vec3(0.2, 1.0, 0.5), ring * 0.75);
    color = mix(color, vec3(0.3, 0.6, 1.0), tick * 0.75);
    color = mix(color, vec3(1.0, 0.25, 0.25), center);
    return color;
}

#endif // SHOW_DEBUG
