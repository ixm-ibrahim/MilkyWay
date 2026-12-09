// P6 · Great Rift dust field — sliders + calibration graphs.
// REBUILT 2026-07-13 (user decision): control field x noise realization.
// A measured control field (depth tables + traced anatomy, all DATA)
// says where dust lives and how much light it removes; anisotropic fbm
// REALIZES the shapes. The user tunes the noise character against the
// GAIA reference (shape standard); Claude re-levels the depth data
// against the photo after ("you shape, I re-level"). Contracts:
// extinction on the SKELETON ONLY; sky untouched; dust never adds
// light (Puppis deficit = real-emission patch); the analytic control
// field doubles as P9's cheap star-coupling variant.
(function () {
  'use strict';

  // P3 ownership split contract (P4/P5 precedent).
  const C_SHARE = 0.70;
  const C_FLOOR = 0.041;
  const cTarget = v => C_SHARE * Math.max(v - C_FLOOR, 0);

  const val = (V, name, fb) => (V && isFinite(V[name])) ? V[name] : fb;

  const refMode = () => {
    const src = (window.harness && window.harness.state && window.harness.state.refSrc) || '';
    return src.endsWith('eso-brunier-blur1p5deg.jpg') ? 'target' : 'shape';
  };

  // ---- P6 data mirrors (Common §8c; the cut-tick geometry — only lat/
  // width are read here, the 4th column is historical)
  const SPINE = [
    [85, 2.5, 2.5, 0.30], [80, -1, 2.5, 0.73], [72, -2, 3, 0.76],
    [62, -2.2, 3, 1.17], [55, 0.5, 2.5, 1.28], [48, 1.5, 2.5, 1.53],
    [36, 2.5, 3.5, 1.87], [26, 4, 4.5, 1.97], [16, 5, 6, 1.93],
    [6, 3.5, 6, 1.37], [0, 2.5, 5.5, 1.88], [-6, 1.5, 5, 1.62],
    [-12, 2, 2.5, 1.50], [-20, 0, 2, 1.30], [-28, 2.5, 2, 0.74],
    [-38, 2.5, 2, 1.02], [-48, -1, 2, 1.11], [-56, -1.8, 2.5, 0.36]];
  // Derived bright-envelope plane-tau target every 5 deg of longitude
  // (2026-07-13 derivation: inverse frozen transform at exposure 1.25,
  // tau = ln(skelHDR / max(targetHDR - landmarkHDR, 0)), dark features
  // masked at 1.6 widths, deficits excluded, wing term K2.59/h20/p2
  // subtracted). The l 180 sample rides the reference's seam notch.

  // landmark rows (P5 mirror — the staircase is re-registered here as the
  // post-dust re-trim instrument)
  const LM = [
    { k: 'Sgr', lon: 3.2,   lat: -3.1,  a: 3.4, b: 2.7, peak: 173, bg: 112, band: 1 },
    { k: 'M24', lon: 13.0,  lat: -1.5,  a: 2.0, b: 1.8, peak: 105, bg: 81,  band: 1 },
    { k: 'Sct', lon: 23.9,  lat: -2.3,  a: 2.8, b: 2.0, peak: 93,  bg: 51,  band: 1 },
    { k: 'Aql', lon: 40.3,  lat: -3.3,  a: 7.4, b: 2.5, peak: 71,  bg: 40,  band: 1 },
    { k: 'Cyg', lon: 68.1,  lat: 3.2,   a: 7.1, b: 3.4, peak: 71,  bg: 46,  band: 1 },
    { k: 'Sco', lon: 345.7, lat: -2.3,  a: 5.5, b: 2.5, peak: 122, bg: 78,  band: 1 },
    { k: 'Nor', lon: 328.5, lat: -1.2,  a: 4.2, b: 2.4, peak: 124, bg: 88,  band: 1 },
    { k: 'Cen', lon: 314.3, lat: -0.7,  a: 8.6, b: 2.8, peak: 99,  bg: 77,  band: 1 },
    { k: 'Car', lon: 286.0, lat: 0.3,   a: 4.3, b: 2.4, peak: 110, bg: 74,  band: 1 },
    { k: 'LMC', lon: 277.7, lat: -31.6, a: 4.0, b: 3.8, peak: 61,  bg: 14,  band: 0 },
    { k: 'SMC', lon: 300.7, lat: -42.8, a: 2.2, b: 1.9, peak: 33,  bg: 12,  band: 0 },
    { k: 'M31', lon: 117.8, lat: -23.3, a: 1.7, b: 0.8, peak: 24,  bg: 16,  band: 0 },
  ];
  const atlasD = L => (L.peak - L.bg) / 255;

  // ---- estimators (P5's, verbatim where shared) ---------------------------
  function bandMean(H, field, lonDeg) {
    let s = 0, n = 0;
    for (let b = -5; b <= 5; b += 1) { s += H.fieldLuma(field, H.m.w, H.m.h, lonDeg, b); n++; }
    return s / n;
  }
  function patchMean(H, field, lon, lat, r) {
    let s = 0, n = 0;
    const step = Math.max(0.5, r / 2);
    for (let dl = -r; dl <= r + 1e-6; dl += step)
      for (let db = -r; db <= r + 1e-6; db += step) {
        s += H.fieldLuma(field, H.m.w, H.m.h, lon + dl, lat + db); n++;
      }
    return s / Math.max(1, n);
  }
  // bump-above-local-baseline (P5's landmark estimator — see p05 for the
  // full rationale). Negate the curve to measure HOLES the same way.
  function bumpFrom(off, arr, win) {
    if (!arr) return null;
    const v = Array.from(arr);
    const n = v.length;
    let iL = -1, iR = -1;
    for (let j = 0; j < n; j++) {
      if (off[j] <= -0.25 * win && (iL < 0 || v[j] < v[iL])) iL = j;
      if (off[j] >=  0.25 * win && (iR < 0 || v[j] < v[iR])) iR = j;
    }
    if (iL < 0) iL = 0;
    if (iR < 0) iR = n - 1;
    const base = j => (iR === iL) ? v[iL]
      : v[iL] + (v[iR] - v[iL]) * (j - iL) / (iR - iL);
    const carved = v.map((q, j) => Math.max(0, q - base(j)));
    let pk = -1;
    for (let j = Math.min(iL, iR); j <= Math.max(iL, iR); j++)
      if (Math.abs(off[j]) <= 0.35 * win && (pk < 0 || carved[j] > carved[pk])) pk = j;
    const d = pk >= 0 ? carved[pk] : 0;
    const hv = d / 2;
    let lo = off[0], hi = off[n - 1];
    for (let j = pk; j > 0; j--)
      if (carved[j - 1] < hv) { lo = off[j - 1] + (off[j] - off[j - 1]) * (hv - carved[j - 1]) / (carved[j] - carved[j - 1]); break; }
    for (let j = pk; j < n - 1; j++)
      if (carved[j + 1] < hv) { hi = off[j] + (off[j + 1] - off[j]) * (carved[j] - hv) / (carved[j] - carved[j + 1]); break; }
    return { d, peak: pk >= 0 ? v[pk] : 0, bg: pk >= 0 ? base(pk) : 0,
             peakOff: pk >= 0 ? off[pk] : 0, fwhm: hi - lo, curve: carved };
  }
  function lmWindow(L) {
    return { win: Math.min(16, Math.max(6, 3.2 * L.a)),
             strip: Math.max(1, 0.7 * L.b) };
  }
  function lmMeasure(H, L) {
    const { win, strip } = lmWindow(L);
    const p = H.computeProfiles(H.m, { lonC: L.lon, latC: L.lat, rangeL: win, rangeB: 1, strip });
    const off = Array.from(p.horiz.off);
    return { off, win,
             rend: bumpFrom(off, p.horiz.rend, win),
             ref: p.horiz.ref ? bumpFrom(off, p.horiz.ref, win) : null };
  }
  const rankStr = vals =>
    vals.map((v, i) => [v, i]).sort((x, y) => y[0] - x[0]).map(x => LM[x[1]].k).join(' ');
  // hole = the same estimator on the negated curve (baseline through the
  // bright flanks, depth below it)
  function holeFrom(off, arr, win) {
    if (!arr) return null;
    const neg = Array.from(arr).map(v => -v);
    const b = bumpFrom(off, neg, win);
    return b ? { d: b.d, off: b.peakOff, fwhm: b.fwhm } : null;
  }

  // lane center/width at one unwrapped longitude (for the cut ticks)
  function laneAt(V, dl) {
    for (let i = 0; i < SPINE.length - 1; i++) {
      const [l0, b0, w0] = SPINE[i], [l1, b1, w1] = SPINE[i + 1];
      if (dl <= l0 && dl >= l1) {
        const t = (l0 - dl) / Math.max(l0 - l1, 1e-6);
        return { lat: b0 + (b1 - b0) * t,
                 w: w0 + (w1 - w0) * t };
      }
    }
    return null;
  }

  // Shared tip fragments
  const VEIL_TIP = who =>
    `Veil optical depth at ${who}. Tune on the veil-calibration graph: drag until cyan rides the orange dots (the measured gap). Raising it darkens the whole band around this longitude; the along-band gate graph shows the result against the photo target.`;

  // ---- per-void oval sliders (Gaia-fitted defaults live in Common;
  // scratch mirrors them — voids are placement data, not birth knobs).
  // Names/labels: V1..V11, each with lon / lat / semi-a / semi-b / rot.
  const VOID_SEED = [   // the user's hand-authored sky tiling
    [64.5, 23.75, 44.25, 39.5, 0, 'above Cygnus/Aquila'],
    [162, 26, 45.25, 38, 0, 'above the anticenter'],
    [127, -20.75, 29, 29, 0, 'below Cepheus/Cassiopeia'],
    [249, -41, 31, 29, 0, 'below Puppis/Vela'],
    [284, 13.5, 27.75, 24.75, 0, 'above Vela/Carina'],
    [327.5, 39.5, 25.5, 24.25, 0, 'high above Norma/Sco'],
    [20, -40, 19.75, 17.25, 0, 'below the core, deep south'],
    [327, -34.25, 23, 16.25, -103, 'below Norma'],
    [186.5, -30.25, 19, 13.75, 76, 'below the anticenter'],
    [68, -29.25, 20.5, 17.25, -44, 'below Cygnus'],
    [242.5, 28.75, 25.5, 12.25, 90, 'above Puppis'],
  ];
  // ---- density ovals: the dust BODY, user-authored (16 x 6 sliders;
  // seeded from the traced rift anatomy — tune vs the density debug view)
  const DENS_SEED = [
    [ 74.0, -0.8, 12.0, 3.0,  11, 1.6, 'Cygnus lane'],
    [ 49.0,  0.0, 14.0, 3.0, -10, 2.2, 'Aquila rails'],
    [ 26.0,  3.8, 11.0, 5.0,  -8, 2.6, 'Serpens wedge west'],
    [  5.0,  2.8, 12.0, 6.0,  -5, 2.6, 'core wedge + crossing'],
    [343.0,  1.0, 12.0, 4.0,   8, 1.8, 'southern lane'],
    [318.0, -0.5, 15.0, 3.5,   6, 1.6, 'Norma toward the Coalsack'],
    [  4.5, 11.0, 12.0, 4.0, -30, 1.1, 'Dark River'],
    [357.5, 13.0,  9.0, 6.0, -30, 1.4, 'Oph canopy mass'],
    [ 14.0, 20.0,  8.0, 3.0,  15, 1.0, 'Oph NE filament'],
    [116.0, 12.0, 20.0, 7.0,   0, 1.0, 'Cepheus canopy'],
    [133.0,  6.0, 10.0, 6.0,  15, 0.9, 'Cepheus bridge'],
    [172.0,-12.0, 13.0, 7.0,  10, 1.2, 'Taurus / anticenter'],
    [ 37.0,-16.0, 18.0, 5.0,   0, 0.9, 'Aquila-South band'],
    [300.0,-15.0,  8.0, 5.0, -20, 0.9, 'Chamaeleon / Musca'],
    [ 18.0, -9.0,  8.0, 4.0,   0, 0.8, 'below-the-middle dark'],
    [350.0,  0.0, 45.0, 7.0,   0, 1.2, 'inner-band bed (broad base)'],
  ];
  const densSliders = [];
  DENS_SEED.forEach((v, i) => {
    const k = i + 1, who = v[6];
    const sec = '2 · DENSITY OVALS (the dust itself)';
    densSliders.push(
      { name: 'P6_D' + k + '_TAU', label: 'D' + k + ' depth', section: sec,
        min: 0, max: 4, step: 0.02, scratch: v[5],
        tip: 'Density oval ' + k + ' (' + who + '): optical depth at its center — how much light this dust body removes (the noise then carves its actual shape). 0 removes the oval entirely.' },
      { name: 'P6_D' + k + '_LON', label: 'D' + k + ' lon', section: sec,
        min: 0, max: 360, step: 0.5, scratch: v[0],
        tip: 'Density oval ' + k + ' (' + who + '): center longitude.' },
      { name: 'P6_D' + k + '_LAT', label: 'D' + k + ' lat', section: sec,
        min: -40, max: 40, step: 0.25, scratch: v[1],
        tip: 'Density oval ' + k + ' (' + who + '): center latitude.' },
      { name: 'P6_D' + k + '_A', label: 'D' + k + ' semi-a', section: sec,
        min: 0.5, max: 50, step: 0.25, scratch: v[2],
        tip: 'Density oval ' + k + ' (' + who + '): semi-major axis (deg).' },
      { name: 'P6_D' + k + '_B', label: 'D' + k + ' semi-b', section: sec,
        min: 0.5, max: 30, step: 0.25, scratch: v[3],
        tip: 'Density oval ' + k + ' (' + who + '): semi-minor axis (deg).' },
      { name: 'P6_D' + k + '_ROT', label: 'D' + k + ' rot', section: sec,
        min: -90, max: 90, step: 1, scratch: v[4],
        tip: 'Density oval ' + k + ' (' + who + '): rotation (deg, CCW from +lon toward +lat).' });
  });

  const voidSliders = [];
  VOID_SEED.forEach((v, i) => {
    const k = i + 1, who = v[5];
    const sec = '1b · VOID OVALS (dust-free zones)';
    voidSliders.push(
      { name: 'P6_V' + k + '_LON', label: 'V' + k + ' lon', section: sec,
        min: 0, max: 360, step: 0.5, scratch: v[0],
        tip: 'Void ' + k + ' (' + who + '): center longitude. Voids mask the noise away — they are the bright clean rails/windows where the real sky shows no dust. Tune with the masks debug view (red ovals).' },
      { name: 'P6_V' + k + '_LAT', label: 'V' + k + ' lat', section: sec,
        min: -40, max: 40, step: 0.25, scratch: v[1],
        tip: 'Void ' + k + ' (' + who + '): center latitude.' },
      { name: 'P6_V' + k + '_A', label: 'V' + k + ' semi-a', section: sec,
        min: 0.5, max: 40, step: 0.25, scratch: v[2],
        tip: 'Void ' + k + ' (' + who + '): semi-major axis (deg).' },
      { name: 'P6_V' + k + '_B', label: 'V' + k + ' semi-b', section: sec,
        min: 0.5, max: 25, step: 0.25, scratch: v[3],
        tip: 'Void ' + k + ' (' + who + '): semi-minor axis (deg).' },
      { name: 'P6_V' + k + '_ROT', label: 'V' + k + ' rot', section: sec,
        min: -90, max: 90, step: 1, scratch: v[4],
        tip: 'Void ' + k + ' (' + who + '): rotation (deg, CCW from +lon toward +lat).' });
  });

  registerPhase({
    id: 6,
    title: 'P6 · Great Rift dust spine',
    blurb: 'foreground dust, REBUILT: a measured control field (depth + coverage, data) realized by anisotropic fbm — tune the noise character against the GAIA reference (shape standard); Claude re-levels vs the photo after',
    sectionTips: {
      '0 · MASTER': 'Whole-layer strength: the view gain (judge gates at 1) and the master depth on all dust.',
      '1 · ENVELOPE (where dust may live)': 'Your green lines: dust exists only between an upper and a lower latitude limit, with a soft shoulder. Debug view: P6 1 · envelope.',
      '1b · VOID OVALS (dust-free zones)': 'Your red circles: hand-placed zones where dust may NOT appear — 11 ovals, every parameter tunable. Debug view: P6 2 · void ovals.',
      '2 · DENSITY OVALS (the dust itself)': 'The dust bodies: hand-placed ovals saying where dust sits and how deep, before any texture. Debug view: P6 3 · density ovals.',
      '2b · DENSITY FROM NOISE (experiment)': 'Alternative dust body made of random blobs. The first slider blends: 0 = your ovals, 1 = pure noise body. Debug view: P6 4 · density from noise.',
      '3 · COVERAGE (solid vs scattered)': 'How filled-in the dust is: deep regions congeal toward one solid dark mass, thin regions break into scattered clouds.',
      '4 · CARVING (cloud shapes)': 'The noise that tears the smooth dust bodies into actual clouds and filaments: blob size, stretch along the band, edge tearing, filament warp, edge hardness. Debug view: P6 6 · carve noise.',
      '5 · SMALL DARK FEATURES (traced)': 'Precise traced dark spots kept as data — Coalsack, Pipe, ρ Oph (first knob) and the off-plane cloud ring (second knob). Debug view: P6 7 · small dark features.',
      '6 · PUPPIS GLOW PATCH (real light)': 'The one place the real sky outshines our glow model (ℓ238): dust cannot add light, so a measured emission patch does.',
      '7 · LOOK + DEBUG': 'Core clarity (an artistic IR-sky knob, 0 for all gates) plus the hidden debug-view selector — drive it from the topbar debug dropdown.',
    },
    sliders: [
      // -------- 0 · MASTER --------------------------------------------------
      { name: 'P6_LAYER_GAIN', label: 'layer gain (view)', section: '0 · MASTER',
        min: 0, max: 4, step: 0.05, scratch: 1,
        tip: 'Scales ALL of P6\'s optical depth — a viewing aid (deepen to inspect, lighten to peek under). Judge gates at 1.0.' },
      { name: 'P6_DEPTH', label: 'dust depth ×', section: '0 · MASTER',
        min: 0, max: 2.5, step: 0.01, scratch: 0,
        tip: 'BIRTH: master on the whole dust body (your density ovals + the traced accents). Raise from 0: the smooth body fades in; the tear section below gives it shape.' },
      // -------- 1 · ENVELOPE + 1b · VOIDS (the masks: where dust may live) ---
      { name: 'P6_ENV_TOP_DEG', label: 'rift upper limit', section: '1 · ENVELOPE (where dust may live)',
        min: 5, max: 90, step: 0.5, scratch: 90,
        tip: 'The rift\'s UPPER latitude limit (your green line): full dust below, shelving to zero at this latitude. Scratch 90 = no ceiling. Trace where Gaia\'s dark structures actually stop.' },
      { name: 'P6_ENV_BOT_DEG', label: 'rift lower limit', section: '1 · ENVELOPE (where dust may live)',
        min: 5, max: 90, step: 0.5, scratch: 90,
        tip: 'The rift\'s LOWER latitude limit (positive number = degrees south). Same behavior as the upper limit, mirrored.' },
      { name: 'P6_ENV_FADE_DEG', label: 'limit shoulder', section: '1 · ENVELOPE (where dust may live)',
        min: 0.5, max: 25, step: 0.5, scratch: 8,
        tip: 'Width of the 1→0 transition ending at each limit — a shelf then a shoulder, NOT a falloff from the plane. Narrow = hard ceiling; wide = gradual thinning.' },
      { name: 'P6_VOID_STR', label: 'void zones ×', section: '1b · VOID OVALS (dust-free zones)',
        min: 0, max: 1, step: 0.01, scratch: 0,
        tip: 'BIRTH: strength of the traced VOID zones — the regions you circled where the rift does NOT occur. They mask away dust the noise would otherwise scatter there (negative-space data, 12 zones). 1 = fully clean inside each zone.' },
      ...voidSliders,
      // -------- 2 · DENSITY OVALS + 2b · NOISE BODY (the dust itself) --------
      ...densSliders,
      { name: 'P6_DBODY_MIX', label: 'density from noise', section: '2b · DENSITY FROM NOISE (experiment)',
        min: 0, max: 1, step: 0.01, scratch: 0,
        tip: 'THE experiment knob: 0 = the dust body is your anchored density ovals; 1 = the body is pure noise (placement = seed luck — judge by eye); between = ovals with organic unevenness. Watch debug view P6 4 while dragging.' },
      { name: 'P6_DBODY_TAU', label: 'depth', section: '2b · DENSITY FROM NOISE (experiment)',
        min: 0, max: 4, step: 0.02, scratch: 2,
        tip: 'Peak optical depth of the noise-made dust bodies. Only matters once the mix is above 0.' },
      { name: 'P6_DBODY_SCALE_DEG', label: 'blob size (deg)', section: '2b · DENSITY FROM NOISE (experiment)',
        min: 5, max: 120, step: 1, scratch: 40,
        tip: 'Size of whole dust COMPLEXES (the carving section owns cloud-edge detail).' },
      { name: 'P6_DBODY_STRETCH', label: 'along-band stretch', section: '2b · DENSITY FROM NOISE (experiment)',
        min: 0.2, max: 6, step: 0.05, scratch: 1,
        tip: 'Anisotropy: above 1 elongates the bodies along the band (real dust complexes hug the plane); below 1 stretches them vertically.' },
      { name: 'P6_DBODY_SHIFT_LON', label: 'pattern shift lon', section: '2b · DENSITY FROM NOISE (experiment)',
        min: -180, max: 180, step: 0.5, scratch: 0,
        tip: 'Slides the whole pattern in longitude (seam-safe) — park a good blob where you want it.' },
      { name: 'P6_DBODY_SHIFT_LAT', label: 'pattern shift lat', section: '2b · DENSITY FROM NOISE (experiment)',
        min: -90, max: 90, step: 0.5, scratch: 0,
        tip: 'Slides/tilts the pattern in latitude.' },
      { name: 'P6_DBODY_SEED', label: 'pattern re-roll', section: '2b · DENSITY FROM NOISE (experiment)',
        min: 0, max: 100, step: 1, scratch: 0,
        tip: 'Each step jumps to a completely different pattern layout — the dice knob. Roll until the large shapes land usefully, then place precisely with the shift sliders.' },
      { name: 'P6_DBODY_WARP', label: 'blob warp', section: '2b · DENSITY FROM NOISE (experiment)',
        min: 0, max: 2, step: 0.02, scratch: 0,
        tip: 'Domain warp: bends and swirls the bodies so they stop reading as round noise blobs.' },
      { name: 'P6_DBODY_TH', label: 'threshold', section: '2b · DENSITY FROM NOISE (experiment)',
        min: 0.2, max: 0.8, step: 0.01, scratch: 0.5,
        tip: 'How much of the sky grows dust bodies: lower = complexes almost everywhere, higher = rare isolated ones.' },
      { name: 'P6_DBODY_SOFT', label: 'mask softness', section: '2b · DENSITY FROM NOISE (experiment)',
        min: 0.02, max: 0.5, step: 0.01, scratch: 0.18,
        tip: 'Softness of the body mask edge: low = hard-edged bodies, high = misty. Applies AFTER the noise (your "after" knob).' },
      // -------- 3 · COVERAGE ---------------------------------------------------
      { name: 'P6_COV_D0', label: 'depth→coverage', section: '3 · COVERAGE (solid vs scattered)',
        min: 0.2, max: 4, step: 0.05, scratch: 1.1,
        tip: 'How mean depth maps to filled-in-ness (cov = 1 − exp(−depth/this)). LOWER = deep regions saturate to solid dust sooner (rift reads as one dark mass); HIGHER = even the rift stays patchy. The anticenter stays sparse either way (little measured depth).' },
      { name: 'P6_COVERAGE', label: 'coverage ×', section: '3 · COVERAGE (solid vs scattered)',
        min: 0, max: 1.5, step: 0.01, scratch: 1,
        tip: 'Global multiplier on coverage: below 1 the dust breaks into scattered clouds everywhere; above 1 it closes up toward the smooth body. The single biggest "how much sky does the dust own" knob.' },
      // -------- 4 · CARVING (the noise that makes cloud shapes) ---------------
      { name: 'P6_NOISE_AMOUNT', label: 'carve amount', section: '4 · CARVING (cloud shapes)',
        min: 0, max: 1, step: 0.01, scratch: 0,
        tip: 'BIRTH of the shapes: 0 = smooth body, 1 = fully noise-carved dust. Load gaia-edr3-galactic-4k.png as the reference and raise this — the fog tears into clouds and lanes. The traced anatomy (rift wedge, Coalsack, river…) stays anchored underneath; the noise makes its edges.' },
      { name: 'P6_NOISE_SCALE_DEG', label: 'feature size (deg)', section: '4 · CARVING (cloud shapes)',
        min: 2, max: 30, step: 0.1, scratch: 9,
        tip: 'Size (degrees) of the big dark/bright blob pairs. Compare against Gaia\'s cloud sizes at the same map scale — too small reads as static, too big as continents.' },
      { name: 'P6_NOISE_STRETCH', label: 'along-band stretch', section: '4 · CARVING (cloud shapes)',
        min: 1, max: 6, step: 0.05, scratch: 1,
        tip: 'Elongates the features along the band (1 = round blobs). Real dust filaments run WITH the plane — Gaia shows strongly stretched strands; v2 shipped 2.5.' },
      { name: 'P6_NOISE_RAGGED', label: 'edge tearing', section: '4 · CARVING (cloud shapes)',
        min: 0, max: 1.2, step: 0.01, scratch: 0,
        tip: 'Small-scale octaves torn into the big shapes\' edges. 0 = smooth cloud outlines; raise until the lane edges shred like Gaia\'s. Too high = TV static (the P7-plan failure checklist).' },
      { name: 'P6_NOISE_WARP', label: 'filament warp', section: '4 · CARVING (cloud shapes)',
        min: 0, max: 2, step: 0.02, scratch: 0,
        tip: 'Domain warp: bends and swirls the filaments so they stop reading as straight noise stripes. A little goes far; watch for repeated-looking curls if pushed.' },
      { name: 'P6_EDGE_SOFT', label: 'edge softness', section: '4 · CARVING (cloud shapes)',
        min: 0.02, max: 0.6, step: 0.01, scratch: 0.5,
        tip: 'How soft the dust\'s mask edges are (in noise units). Low = hard-edged clouds with crisp holes; high = misty transitions. Gaia\'s lane edges are fairly hard; the glow photo\'s are softer.' },
      // -------- 5 · SMALL DARK FEATURES + 6 · PUPPIS + 7 · LOOK ---------------
      { name: 'P6_NOTCH_BOOST', label: 'dark notches ×', section: '5 · SMALL DARK FEATURES (traced)',
        min: 0, max: 2.5, step: 0.01, scratch: 1,
        tip: 'The three traced dark notches: Coalsack (bites the band at Crux), Pipe (above the crossing), ρ Oph complex (the river\'s end). Judge vs the RAW panorama / Gaia — the blurred photo smears them.' },
      { name: 'P6_CLOUDS_BOOST', label: 'cloud ring ×', section: '5 · SMALL DARK FEATURES (traced)',
        min: 0, max: 2.5, step: 0.01, scratch: 1,
        tip: 'The measured off-plane dark cloud complexes (Taurus, Cepheus canopy, Aquila-South, Chamaeleon, Orion, Vela, Lupus, Oph canopy, Perseus). In the glow they are subtle by measurement; Gaia shows them starkly (star counts — that contrast arrives at P9).' },
      { name: 'P6_PATCH_W', label: 'Puppis patch light', section: '6 · PUPPIS GLOW PATCH (real light)',
        min: 0, max: 0.05, step: 0.0002, scratch: 0,
        tip: 'BIRTH: real extra visible emission at ℓ238 (Gum region) where the IR-authored glow sits BELOW the photo — dust cannot add light, so this measured patch does. Default = the measured deficit peak.' },
      { name: 'LOOK_CORE_CLARITY', label: 'core clarity', section: '7 · LOOK + DEBUG',
        min: 0, max: 1.5, step: 0.01, scratch: 0,
        tip: 'The v2 look knob, ported pure: turns the dust transparent inside a core window (σ 35°×18°). 0 = photo truth (ALL gates judged at 0); 1 = IR-ish, the bulge/nucleus blaze through.' },
      { name: 'P6_SHOW_TAU', hidden: true, label: 'dust debug view', section: '7 · LOOK + DEBUG',
        min: 0, max: 10, step: 1, scratch: 0,
        tip: 'Hidden debug selector driven by the topbar debug dropdown: 1 heatmap / 2 dust white / 3 dust red / 4 control field (blended body) / 5 envelope / 6 voids / 7 density ovals (pre-blend) / 8 accents / 9 carve noise / 10 density from noise. Reset-all clears a stuck view.' },
    ],
    graphs: [
      // G1 — THE brightness gate (moved from P4 to P6's output): cyan ON orange.
      { id: 'p6-along-band', title: 'along-band brightness — GATE: cyan lands ON orange',
        type: 'custom', needsRender: true, w: 880, h: 220,
        tip: 'Band brightness vs longitude (|b|≤5° mean). Orange in target mode = (ref−floor) × 0.70 — since P4\'s design decision this gate belongs to THIS phase\'s output: with the veil+lanes at their derived values, cyan should sit on orange (it rode far above before P6). Readout: mean |gap| and the worst longitude. Bar at the bottom marks the spine\'s extent (ℓ85 → 304).',
        draw: (ctx, w, h, H) => {
          if (!H.m) { H.plotNote(ctx, w, h, 'along-band brightness', 'needs the panorama view'); return; }
          const mode = refMode();
          const xs = [], rend = [], refRaw = [];
          for (let l = -180; l <= 180; l += 1) {
            xs.push(l);
            rend.push(bandMean(H, H.m.rend, l));
            if (H.m.ref) refRaw.push(bandMean(H, H.m.ref, l));
          }
          let ref = [], modeLabel = '';
          if (refRaw.length) {
            if (mode === 'target') {
              ref = refRaw.map(cTarget);
              let s = 0, n = 0, worst = 0, worstL = 0;
              for (let i = 0; i < xs.length; i++) {
                const d = Math.abs(rend[i] - ref[i]);
                s += d; n++;
                if (d > worst) { worst = d; worstL = xs[i]; }
              }
              modeLabel = `GATE: mean |gap| ${(s / n).toFixed(3)}  worst ${worst.toFixed(3)} @ ℓ${((worstL + 360) % 360)}`;
            } else {
              const s = (rend[180] > 0.005 && refRaw[180] > 0.005) ? rend[180] / refRaw[180] : 1;
              ref = refRaw.map(v => v * s);
              modeLabel = `SHAPE mode: orange = ref × ${s.toFixed(2)} @core — NOT a brightness target`;
            }
          }
          const series = [{ x: xs, y: rend, color: '#4fd8eb' }];
          if (ref.length) series.push({ x: xs, y: ref, color: '#ffab40' });
          H.plotXY(ctx, w, h, 'along-band brightness (|b|≤5° mean) — render vs ref', series,
            { xLabel: 'ℓ from core (deg)', readout: modeLabel || 'load eso-brunier-blur1p5deg.jpg' });
          // spine extent bar (unwrapped 85 -> -56)
          const xOf = l => 8 + (((l + 540) % 360 - 180) + 180) / 360 * (w - 16);
          ctx.strokeStyle = '#7a5c8f'; ctx.lineWidth = 3;
          ctx.beginPath(); ctx.moveTo(xOf(-56), h - 27); ctx.lineTo(xOf(85), h - 27); ctx.stroke();
          ctx.lineWidth = 1; ctx.fillStyle = '#7a5c8f'; ctx.font = '9px monospace';
          ctx.fillText('rift spine', xOf(20), h - 31);
          H.GRAPH_DATA['p6-along-band'] = { lon: xs, rend, ref: ref.length ? ref : null, mode };
        } },

      // G2 — the veil calibration instrument (analytic, instant).
      // G2 — the carve law (analytic, instant): how noise becomes dust.
      { id: 'p6-carve-law', title: 'carve law: noise → dust (analytic)',
        type: 'custom', needsRender: false, w: 430, h: 220,
        tip: 'The transfer from noise value to realized dust, drawn from the live sliders for three regions: sparse (anticenter, cov≈0.25), mid (outer rift, cov≈0.6), deep (rift wedge, cov≈0.9). X = the noise field (big shapes + tearing), Y = dust as a multiple of the measured mean depth. Watch the threshold slide LEFT as coverage rises (more of the noise becomes dust) and the step soften with edge softness. Carve amount blends the whole curve toward flat 1.0 (the smooth body).',
        draw: (ctx, w, h, H) => {
          const amt  = Math.min(Math.max(val(H.V, 'P6_NOISE_AMOUNT', 1), 0), 1);
          const soft = Math.max(val(H.V, 'P6_EDGE_SOFT', 0.22), 0.01);
          const covx = Math.max(val(H.V, 'P6_COVERAGE', 1), 0);
          const sst = (a, b, x) => { const t = Math.min(Math.max((x - a) / (b - a), 0), 1); return t * t * (3 - 2 * t); };
          const series = [];
          const COVS = [[0.25, '#55606f'], [0.6, '#22606c'], [0.9, '#4fd8eb']];
          for (const [c0, color] of COVS) {
            const cov = Math.min(c0 * covx, 1);
            const th = 0.72 + (0.28 - 0.72) * cov;
            const xs = [], ys = [];
            for (let n = 0; n <= 1.0001; n += 0.01) {
              xs.push(n);
              const mask = sst(th - soft, th + soft, n);
              const carved = Math.min(mask / Math.max(cov, 0.15), 2.5);
              ys.push(1 * (1 - amt) + carved * amt);
            }
            series.push({ x: xs, y: ys, color });
          }
          H.plotXY(ctx, w, h, 'carve law: noise → dust (analytic)', series,
            { xLabel: 'noise value (gray sparse / dim mid / cyan deep region)',
              readout: `carve ${amt.toFixed(2)}  soft ${soft.toFixed(2)}  coverage ×${covx.toFixed(2)}` });
        } },

      { id: 'p6-rift-cuts', title: 'rift cross-sections (normalized) — lane tick from the trace',
        type: 'custom', needsRender: true, w: 880, h: 330,
        tip: 'Vertical cuts at twelve spine longitudes, each normalized to its own peak: does the band SPLIT (two rails through Aquila), is the dark lane at the traced latitude (orange tick + width bracket at the bottom), right width, right feather? Cyan = render, orange = reference. ℓ80–62: the lane must sit BELOW the Cygnus-side peak. ℓ312: the Coalsack side.',
        draw: (ctx, w, h, H) => {
          if (!H.m) { H.plotNote(ctx, w, h, 'rift cross-sections', 'needs the panorama view'); return; }
          const CUTS = [80, 72, 62, 48, 36, 26, 16, 6, 0, 354, 340, 312];
          const cols = 4, rows = 3, pw = Math.floor(w / cols), ph = Math.floor((h - 14) / rows);
          ctx.fillStyle = '#0b0d11'; ctx.fillRect(0, 0, w, h);
          ctx.fillStyle = '#8a93a5'; ctx.font = '12px monospace';
          ctx.fillText('rift cross-sections — render cyan / ref orange (normalized); tick = traced lane center ± width', 8, 11);
          const RANGE = 16;
          const data = {};
          CUTS.forEach((L, i) => {
            const x0 = (i % cols) * pw, y0 = 14 + Math.floor(i / cols) * ph;
            const p = H.computeProfiles(H.m, { lonC: L, latC: 0, rangeL: 1, rangeB: RANGE, strip: 1.5 });
            const off = Array.from(p.vert.off);
            const draw = (v, color) => {
              if (!v) return null;
              let mx = 0; for (const q of v) mx = Math.max(mx, q);
              if (!(mx > 0.004)) return null;
              ctx.strokeStyle = color; ctx.lineWidth = 1.3; ctx.beginPath();
              for (let j = 0; j < off.length; j++) {
                const px = x0 + 4 + (off[j] + RANGE) / (2 * RANGE) * (pw - 8);
                const py = y0 + ph - 16 - (v[j] / mx) * (ph - 34);
                j ? ctx.lineTo(px, py) : ctx.moveTo(px, py);
              }
              ctx.stroke(); ctx.lineWidth = 1;
              return mx;
            };
            ctx.strokeStyle = '#232936'; ctx.strokeRect(x0 + 0.5, y0 + 0.5, pw - 1, ph - 1);
            draw(Array.from(p.vert.rend), '#4fd8eb');
            if (p.vert.ref) draw(Array.from(p.vert.ref).map(x => Math.max(x - C_FLOOR, 0)), '#ffab40');
            // traced lane tick + width bracket
            const dl = ((L + 540) % 360) - 180;
            const lane = laneAt(H.V, dl);
            if (lane) {
              const px = b => x0 + 4 + (b + RANGE) / (2 * RANGE) * (pw - 8);
              ctx.strokeStyle = '#ffab40';
              ctx.beginPath(); ctx.moveTo(px(lane.lat), y0 + ph - 16); ctx.lineTo(px(lane.lat), y0 + ph - 6); ctx.stroke();
              ctx.strokeStyle = '#7a5c8f';
              ctx.beginPath(); ctx.moveTo(px(lane.lat - lane.w), y0 + ph - 9); ctx.lineTo(px(lane.lat + lane.w), y0 + ph - 9); ctx.stroke();
            }
            ctx.fillStyle = '#c7d0e0'; ctx.font = '10px monospace';
            ctx.fillText(`ℓ ${L}°${lane ? '  lane b ' + lane.lat.toFixed(1) + '°' : ''}`, x0 + 6, y0 + 12);
            data['l' + L] = { laneLat: lane && lane.lat, laneW: lane && lane.w };
          });
          H.GRAPH_DATA['p6-rift-cuts'] = data;
        } },

      // G4 — dark-feature depth meter.
      { id: 'p6-dark-depths', title: 'dark-feature depths (render vs blurred ref)',
        type: 'custom', needsRender: true, w: 430, h: 250,
        tip: 'Hole depths, same estimator on render and reference (baseline through the bright flanks, depth below it — the P5 bump estimator, inverted). CAVEAT: the 1.5°-blurred reference SMEARS the narrow holes (Coalsack, ρ Oph), so its depths under-read — match ORDER, then set final depth by eye against the RAW panorama. Crossing row = below-lane vs above-lane brightness ratio (the lane makes above-center darker; ref ratio is the target).',
        draw: (ctx, w, h, H) => {
          ctx.fillStyle = '#0b0d11'; ctx.fillRect(0, 0, w, h);
          ctx.strokeStyle = '#232936'; ctx.strokeRect(0.5, 0.5, w - 1, h - 1);
          ctx.fillStyle = '#8a93a5'; ctx.font = '12px monospace';
          ctx.fillText('dark-feature depths', 8, 14);
          const lines = [];
          if (H.m) {
            const holes = [
              { k: 'Coalsack', lon: 302.2, lat: -1.8, win: 24 },
              { k: 'Pipe',     lon: 0.0,   lat: 4.5,  win: 14 },
              { k: 'ρ Oph',    lon: 353.1, lat: 16.9, win: 24 },
            ];
            for (const F of holes) {
              const p = H.computeProfiles(H.m, { lonC: F.lon, latC: F.lat, rangeL: F.win / 2, rangeB: 1, strip: 2 });
              const off = Array.from(p.horiz.off);
              const hr = holeFrom(off, p.horiz.rend, F.win / 2 * 2);
              const hf = p.horiz.ref ? holeFrom(off, p.horiz.ref, F.win / 2 * 2) : null;
              const refD = hf ? hf.d * C_SHARE : NaN;
              lines.push(['#c7d0e0',
                `${F.k}  Δ ${hr ? hr.d.toFixed(3) : '—'} / ref×.70 ${isFinite(refD) ? refD.toFixed(3) : '—'}  (blur under-reads)`]);
            }
            // crossing asymmetry: below-lane (Sgr side) vs above-lane
            const below = patchMean(H, H.m.rend, 1.5, -3.0, 2);
            const above = patchMean(H, H.m.rend, 1.5, 3.5, 2);
            const rendAsym = above > 1e-4 ? below / above : Infinity;
            let refAsym = NaN;
            if (H.m.ref) {
              const b2 = cTarget(patchMean(H, H.m.ref, 1.5, -3.0, 2));
              const a2 = cTarget(patchMean(H, H.m.ref, 1.5, 3.5, 2));
              refAsym = a2 > 1e-4 ? b2 / a2 : Infinity;
            }
            lines.push([rendAsym > 1.15 ? '#7dd87d' : '#e08a7a',
              `crossing: below/above ${isFinite(rendAsym) ? rendAsym.toFixed(2) : '∞'} (ref ${isFinite(refAsym) ? refAsym.toFixed(2) : '—'}; >1 = peak sits under the lane)`]);
            if (refMode() !== 'target') lines.push(['#b8837a', 'load eso-brunier-blur1p5deg.jpg for targets']);
          } else lines.push(['#b8837a', 'needs the panorama view']);
          ctx.font = '11px monospace';
          lines.forEach((l, i) => { ctx.fillStyle = l[0]; ctx.fillText(l[1], 8, 36 + i * 18); });
          H.GRAPH_DATA['p6-dark-depths'] = { rows: lines.map(l => l[1]) };
        } },

      // G5 — core anatomy: displaced centroid + global peak location.
      { id: 'p6-core-anatomy', title: 'core anatomy: centroid + visible peak',
        type: 'custom', needsRender: true, w: 430, h: 250,
        tip: 'The two core gates. (1) Light centroid of the core window (|Δℓ|≤15°, |b|≤10°): authored symmetric at (0,0), the crossing must displace the RENDERED centroid to the atlas-observed (358.6, −2.8) — i.e. (−1.4, −2.8) in Δℓ. (2) The single brightest patch of the whole band must be the Large Sgr cloud at (3.2, −3.1), NOT the geometric center.',
        draw: (ctx, w, h, H) => {
          ctx.fillStyle = '#0b0d11'; ctx.fillRect(0, 0, w, h);
          ctx.strokeStyle = '#232936'; ctx.strokeRect(0.5, 0.5, w - 1, h - 1);
          ctx.fillStyle = '#8a93a5'; ctx.font = '12px monospace';
          ctx.fillText('core anatomy: centroid + visible peak', 8, 14);
          const lines = [];
          if (H.m) {
            const centroid = field => {
              let sw = 0, sl = 0, sb = 0;
              for (let dl = -15; dl <= 15; dl += 0.5)
                for (let b = -10; b <= 10; b += 0.5) {
                  const q = Math.max(H.fieldLuma(field, H.m.w, H.m.h, dl, b) - 0.10, 0);
                  sw += q; sl += q * dl; sb += q * b;
                }
              return sw > 0 ? [sl / sw, sb / sw] : [0, 0];
            };
            const cR = centroid(H.m.rend);
            lines.push(['#4fd8eb', `render centroid  Δℓ ${cR[0].toFixed(1)}°  b ${cR[1].toFixed(1)}°`]);
            if (H.m.ref) {
              const cF = centroid(H.m.ref);
              lines.push(['#ffab40', `ref centroid     Δℓ ${cF[0].toFixed(1)}°  b ${cF[1].toFixed(1)}°`]);
            }
            lines.push(['#8a93a5', 'atlas gate       Δℓ −1.4°  b −2.8°  (obs 358.6, −2.8)']);
            // global peak over the band (1° patch smoothing)
            let pk = [-999, 0, 0];
            for (let dl = -60; dl <= 60; dl += 1)
              for (let b = -8; b <= 8; b += 1) {
                const q = patchMean(H, H.m.rend, dl, b, 1);
                if (q > pk[0]) pk = [q, dl, b];
              }
            const dSgr = Math.hypot(pk[1] - 3.2, pk[2] - (-3.1));
            lines.push([dSgr <= 2.5 ? '#7dd87d' : '#e08a7a',
              `visible peak @ (ℓ${((pk[1] + 360) % 360).toFixed(0)}, b${pk[2].toFixed(0)})  ` +
              (dSgr <= 2.5 ? '✓ = Sgr cloud' : '✗ want Sgr cloud (3.2, −3.1)')]);
          } else lines.push(['#b8837a', 'needs the panorama view']);
          ctx.font = '11px monospace';
          lines.forEach((l, i) => { ctx.fillStyle = l[0]; ctx.fillText(l[1], 8, 40 + i * 20); });
          H.GRAPH_DATA['p6-core-anatomy'] = { rows: lines.map(l => l[1]) };
        } },

      // G6 — the landmark staircase, post-dust (the expected re-trim pass).
      { id: 'p6-staircase', title: 'landmark staircase after dust (re-trim with the P5 sliders)',
        type: 'custom', needsRender: true, w: 880, h: 260,
        tip: 'P5\'s contrast staircase re-run on the post-dust render (Δ = bump above the local baseline vs ref Δ × 0.70). With the crossing carved, Sgr\'s bar stops riding the pre-extinction bulge and the bars re-rank honestly — the EXPECTED weight re-trim happens now, with the P5 sliders in the box above. Gates: Sgr single tallest by a clear margin; render rank matches target rank. Sco/Cen still under-read (shoulders, not bumps — judge by eye).',
        draw: (ctx, w, h, H) => {
          if (!H.m) { H.plotNote(ctx, w, h, 'landmark staircase', 'needs the panorama view'); return; }
          const mode = refMode();
          const rows = LM.map(L => {
            const m = lmMeasure(H, L);
            const ref = (m.ref && mode === 'target')
              ? { d: m.ref.d * C_SHARE }
              : { d: atlasD(L) * C_SHARE };
            return { L, rend: m.rend, ref };
          });
          ctx.fillStyle = '#0b0d11'; ctx.fillRect(0, 0, w, h);
          ctx.strokeStyle = '#232936'; ctx.strokeRect(0.5, 0.5, w - 1, h - 1);
          ctx.fillStyle = '#8a93a5'; ctx.font = '12px monospace';
          ctx.fillText('landmark staircase after dust — cyan render / orange ref Δ×0.70', 8, 14);
          const x0 = 34, y0 = 46, yBase = h - 34;
          const mx = Math.max(0.02, ...rows.map(r => Math.max(r.rend.d, r.ref.d)));
          const gw = (w - x0 - 10) / LM.length;
          ctx.strokeStyle = '#31405f'; ctx.beginPath();
          ctx.moveTo(x0 - 4, yBase + 0.5); ctx.lineTo(w - 8, yBase + 0.5); ctx.stroke();
          ctx.fillStyle = '#5f6a82'; ctx.font = '10px monospace';
          ctx.fillText(mx.toFixed(3), 2, y0 + 8);
          ctx.fillText('0', 2, yBase + 3);
          rows.forEach((r, i) => {
            const gx = x0 + i * gw;
            const bh = v => Math.max(0, v) / mx * (yBase - y0);
            ctx.fillStyle = '#4fd8eb';
            ctx.fillRect(gx + gw * 0.16, yBase - bh(r.rend.d), gw * 0.30, bh(r.rend.d));
            ctx.fillStyle = '#ffab40';
            ctx.fillRect(gx + gw * 0.52, yBase - bh(r.ref.d), gw * 0.30, bh(r.ref.d));
            ctx.fillStyle = '#c7d0e0'; ctx.font = '11px monospace';
            ctx.fillText(r.L.k, gx + gw / 2 - 10, yBase + 14);
            ctx.fillStyle = '#5f6a82'; ctx.font = '9px monospace';
            ctx.fillText(r.rend.d.toFixed(3), gx + 2, yBase + 26);
          });
          const nBand = LM.filter(L => L.band).length;
          const dx = x0 + nBand * gw - gw * 0.02;
          ctx.strokeStyle = '#5f6a82'; ctx.setLineDash([3, 3]);
          ctx.beginPath(); ctx.moveTo(dx, y0 - 6); ctx.lineTo(dx, yBase); ctx.stroke();
          ctx.setLineDash([]);
          ctx.fillStyle = '#5f6a82'; ctx.font = '10px monospace';
          ctx.fillText('off-band →', dx + 4, y0 - 8);
          const rendVals = rows.map(r => r.rend.d), refVals = rows.map(r => r.ref.d);
          const sgrTop = rendVals.indexOf(Math.max(...rendVals)) === 0;
          ctx.font = '11px monospace';
          ctx.fillStyle = sgrTop ? '#7dd87d' : '#e08a7a';
          ctx.fillText('Sgr single brightest: ' + (sgrTop ? '✓' : '✗'), 8, 28);
          ctx.fillStyle = '#4fd8eb'; ctx.fillText('render rank  ' + rankStr(rendVals), 300, 28);
          ctx.fillStyle = '#ffab40'; ctx.fillText('target rank  ' + rankStr(refVals), 300, 40);
          H.GRAPH_DATA['p6-staircase'] = { rows: rows.map(r => ({ k: r.L.k, rendD: r.rend.d, refD: r.ref.d })) };
        } },
    ],
  });
})();
