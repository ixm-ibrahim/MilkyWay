// P5 · landmark star clouds — sliders + calibration graphs.
// The identity layer: the bright star clouds from the TRACED atlas
// (V2 Landmark Atlas.md), soft rotated ellipses ADDED onto the P4 glow.
// Geometry (position/extents/PA) is DATA — only weights + global edge
// knobs are sliders ("a patch won't match → its atlas row is wrong").
// P4 decision governs judging: the stack is pre-extinction until P6, so
// the render reads BRIGHTER than the photo everywhere — at P5 judge each
// cloud's SHAPE, POSITION and the CONTRAST staircase (peak − local bg),
// never absolute levels (P6's gate).
// Briefing captures (pre-code state): harness/captures/p5-briefing-*.png
(function () {
  'use strict';

  // P3 ownership split (same contract as P4): Buffer C owns 70% of the
  // blurred band's display brightness. Contrast targets are ref Δ × 0.70 —
  // the sky floor cancels in the peak−bg subtraction, so no floor term.
  const C_SHARE = 0.70;
  const C_FLOOR = 0.041;                 // used only by the along-band graph
  const cTarget = v => C_SHARE * Math.max(v - C_FLOOR, 0);

  // The TRACED atlas rows (V2 Landmark Atlas.md, P3 2026-07-09).
  // lon/lat deg; a/b = 2σ semi-axes deg; pa = CCW from +ℓ toward +b;
  // peak/bg = display luma /255 on the BLURRED panorama at trace time.
  // Order = the tuning walk: core → north side, core → south side, off-band.
  const LM = [
    { k: 'Sgr', name: 'Large Sagittarius cloud', lon: 3.2,   lat: -3.1,  a: 3.4, b: 2.7, pa: -6,  peak: 173, bg: 112, band: 1 },
    { k: 'M24', name: 'Small Sgr cloud (M24)',   lon: 13.0,  lat: -1.5,  a: 2.0, b: 1.8, pa: -31, peak: 105, bg: 81,  band: 1 },
    { k: 'Sct', name: 'Scutum cloud',            lon: 23.9,  lat: -2.3,  a: 2.8, b: 2.0, pa: -81, peak: 93,  bg: 51,  band: 1 },
    { k: 'Aql', name: 'Aquila patches',          lon: 40.3,  lat: -3.3,  a: 7.4, b: 2.5, pa: -1,  peak: 71,  bg: 40,  band: 1 },
    { k: 'Cyg', name: 'Cygnus cloud',            lon: 68.1,  lat: 3.2,   a: 7.1, b: 3.4, pa: -2,  peak: 71,  bg: 46,  band: 1 },
    { k: 'Sco', name: 'Scorpius/Ara patch',      lon: 345.7, lat: -2.3,  a: 5.5, b: 2.5, pa: 1,   peak: 122, bg: 78,  band: 1 },
    { k: 'Nor', name: 'Norma cloud',             lon: 328.5, lat: -1.2,  a: 4.2, b: 2.4, pa: -20, peak: 124, bg: 88,  band: 1 },
    { k: 'Cen', name: 'Centaurus stretch',       lon: 314.3, lat: -0.7,  a: 8.6, b: 2.8, pa: -14, peak: 99,  bg: 77,  band: 1 },
    { k: 'Car', name: 'Carina cloud',            lon: 286.0, lat: 0.3,   a: 4.3, b: 2.4, pa: 23,  peak: 110, bg: 74,  band: 1 },
    { k: 'LMC', name: 'Large Magellanic Cloud',  lon: 277.7, lat: -31.6, a: 4.0, b: 3.8, pa: 74,  peak: 61,  bg: 14,  band: 0 },
    { k: 'SMC', name: 'Small Magellanic Cloud',  lon: 300.7, lat: -42.8, a: 2.2, b: 1.9, pa: 16,  peak: 33,  bg: 12,  band: 0 },
    { k: 'M31', name: 'Andromeda galaxy',        lon: 117.8, lat: -23.3, a: 1.7, b: 0.8, pa: 42,  peak: 24,  bg: 16,  band: 0 },
  ];
  const atlasD = L => (L.peak - L.bg) / 255;   // the trace's additive contrast

  const val = (V, name, fb) => (V && isFinite(V[name])) ? V[name] : fb;

  // Reference mode (P4 convention): the ×0.70 target scaling is the gate
  // contract against the BLURRED visible panorama only.
  const refMode = () => {
    const src = (window.harness && window.harness.state && window.harness.state.refSrc) || '';
    return src.endsWith('eso-brunier-blur1p5deg.jpg') ? 'target' : 'shape';
  };

  // ---- estimators over the shared readback --------------------------------
  function patchMean(H, field, lon, lat, r) {
    let s = 0, n = 0;
    const step = Math.max(0.5, r / 2);
    for (let dl = -r; dl <= r + 1e-6; dl += step)
      for (let db = -r; db <= r + 1e-6; db += step) {
        s += H.fieldLuma(field, H.m.w, H.m.h, lon + dl, lat + db); n++;
      }
    return s / Math.max(1, n);
  }
  // THE landmark estimator, shared by the staircase and the cuts graph:
  // a longitude cut through the traced center (strip-averaged across the
  // minor axis), baseline = the line through the lowest point of each half
  // of the window (how the eye finds a bump's base; it tracks the band's
  // along-band slope and the glow's pre-dust level, both of which must NOT
  // count as landmark light). Δ = bump height above that baseline, searched
  // near the center only (|Δℓ| ≤ 0.35 window keeps a neighbor's bump out).
  // Same estimator on render AND reference — comparability over absolutes.
  // Known bias, by design: near the core the bulge is inside Sgr's window
  // in BOTH curves, so both "bumps" ride the same pedestal.
  function bumpFrom(off, arr, win) {
    if (!arr) return null;
    const v = Array.from(arr);
    const n = v.length;
    // base points = the minimum of each side, EXCLUDING the central quarter
    // (|Δℓ| < win/4): anchors always bracket the cloud at a distance, yet can
    // still find the narrow flanking dips beside a cloud that is only a
    // shoulder on a larger slope (Sco on the climb to the core, Cen rising
    // into Norma) — pure outer-third or half-min anchors both fail there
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
    // the bump lives BETWEEN its base points: searching outside them would
    // ride a window-edge flank (e.g. the core rising inside Sco's window)
    let pk = -1;
    for (let j = Math.min(iL, iR); j <= Math.max(iL, iR); j++)
      if (Math.abs(off[j]) <= 0.35 * win && (pk < 0 || carved[j] > carved[pk])) pk = j;
    const d = pk >= 0 ? carved[pk] : 0;
    // FWHM around that central peak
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
  // band-mean luma at one longitude (P4's instrument, reused)
  function bandMean(H, field, lonDeg) {
    let s = 0, n = 0;
    for (let b = -5; b <= 5; b += 1) { s += H.fieldLuma(field, H.m.w, H.m.h, lonDeg, b); n++; }
    return s / n;
  }
  const rankStr = vals =>
    vals.map((v, i) => [v, i]).sort((x, y) => y[0] - x[0]).map(x => LM[x[1]].k).join(' ');

  registerPhase({
    id: 5,
    title: 'P5 · landmark star clouds',
    blurb: 'the identity layer: bright star clouds from the traced atlas, added onto the P4 glow — judge shape/position/contrast ordering at P5; absolute brightness settles with P6\'s dust',
    sliders: [
      // -------- 0 · LAYER ---------------------------------------------------
      { name: 'P5_LAYER_GAIN', label: 'layer gain (view)', section: '0 · LAYER',
        min: 0, max: 4, step: 0.05, scratch: 1,
        tip: 'Per-layer exposure trim: multiplies ONLY the landmark light, before the shared master exposure. A viewing/comparison aid — judge gates at 1.0; at bake any non-1.0 gets folded into the weights.' },
      // -------- 1 · BIRTH + EDGE (global, shared by all twelve clouds) -----
      { name: 'P5_SIZE_SCALE', label: 'size scale', section: '1 · BIRTH + EDGE',
        min: 0, max: 3, step: 0.01, scratch: 0,
        tip: 'BIRTH: scales every traced ellipse\'s extents. Raise from 0 and all twelve clouds grow out of the band at their traced homes; 1.0 = the atlas trace. Tiny sizes fade out instead of aliasing (min-draw guard). Individual shapes that read wrong are DATA fixes — tell Claude, don\'t chase them here.' },
      { name: 'P5_EDGE_P', label: 'edge softness', section: '1 · BIRTH + EDGE',
        min: 0.5, max: 4, step: 0.05, scratch: 2,
        tip: 'Falloff exponent on every cloud: 2 = gaussian (the atlas moment fits\' implied profile). LOWER feathers the clouds into the glow — the fix if patches read as stuck-on stickers; higher hardens their edges. Watch the radial-law graph and a cloud\'s cut panel while moving it.' },
      // -------- 2 · CORE → NORTH (walking ℓ 0 → 68) ------------------------
      { name: 'P5_W_SGR', label: 'Large Sgr cloud', section: '2 · CORE → NORTH',
        min: 0, max: 0.4, step: 0.0005, scratch: 0.128,
        tip: 'THE brightest patch in the sky (ℓ3.2, b−3.1) — what photos call "the core". Must top the staircase by a clear margin. Its graph bar rides the pre-extinction bulge until P6 carves the rift — judge its bar RELATIVE to the others, and its shape on the map.' },
      { name: 'P5_W_M24', label: 'M24 small Sgr cloud', section: '2 · CORE → NORTH',
        min: 0, max: 0.15, step: 0.0005, scratch: 0.048,
        tip: 'The compact stepping-stone knot at (ℓ13, b−1.5) between the Large cloud and Scutum. Modest contrast — it sits on a bright stretch.' },
      { name: 'P5_W_SCT', label: 'Scutum cloud', section: '2 · CORE → NORTH',
        min: 0, max: 0.2, step: 0.0005, scratch: 0.059,
        tip: 'The "gem" cloud (ℓ23.9, b−2.3), uniquely elongated ACROSS the band. Ends the core → M24 → Scutum descending staircase the gate names. High contrast: the rift darkens everything around it (full effect arrives with P6).' },
      { name: 'P5_W_AQL', label: 'Aquila patches', section: '2 · CORE → NORTH',
        min: 0, max: 0.1, step: 0.0005, scratch: 0.029,
        tip: 'The long low ribbon (ℓ40.3, b−3.3) hugging the band below the rift — individually weak, but it keeps the band alive between Scutum and Cygnus.' },
      { name: 'P5_W_CYG', label: 'Cygnus cloud', section: '2 · CORE → NORTH',
        min: 0, max: 0.08, step: 0.0005, scratch: 0.019,
        tip: 'The northern anchor (ℓ68.1, b+3.2): a big cigar elongated ALONG the band, ABOVE the plane — the rift will run below it. Gate: elongated, never a round blob (check the perspective view too).' },
      // -------- 3 · CORE → SOUTH (walking ℓ 346 → 286) ---------------------
      { name: 'P5_W_SCO', label: 'Sco/Ara patch', section: '3 · CORE → SOUTH',
        min: 0, max: 0.25, step: 0.0005, scratch: 0.072,
        tip: 'The last step before the core on the south side (ℓ345.7, b−2.3). Note: the staircase instrument under-reads it on BOTH bars (along the band it is a shoulder, not a bump) — judge it by eye against the reference.' },
      { name: 'P5_W_NOR', label: 'Norma cloud', section: '3 · CORE → SOUTH',
        min: 0, max: 0.16, step: 0.0005, scratch: 0.051,
        tip: 'The strong fourth-quadrant step (ℓ328.5, b−1.2) — second-brightest in-band peak after Sgr. The Cen → Nor → Sco → core sequence must CLIMB (no dim-then-jump).' },
      { name: 'P5_W_CEN', label: 'Centaurus stretch', section: '3 · CORE → SOUTH',
        min: 0, max: 0.09, step: 0.0005, scratch: 0.026,
        tip: 'Not a knot — the long rising floor of the fourth quadrant (ℓ314.3, b−0.7). Low own-contrast by nature; the staircase under-reads it (shoulder, like Sco) — judge the stretch by eye.' },
      { name: 'P5_W_CAR', label: 'Carina cloud', section: '3 · CORE → SOUTH',
        min: 0, max: 0.1, step: 0.0005, scratch: 0.029,
        tip: 'The southern showpiece knot (ℓ286, b+0.3) ON the plane — where the southern band re-brightens after the anticenter.' },
      // -------- 4 · OFF-BAND (separate galaxies, 2-3 sub-ellipses each;
      //           addendum 2026-07-13 — P6's dust never touches these, so
      //           their brightness is judged HERE, against the photo) ------
      { name: 'P5_W_LMC_DISK', label: 'LMC disk', section: '4 · OFF-BAND',
        min: 0, max: 0.04, step: 0.0002, scratch: 0.022,
        tip: 'The LMC\'s wide diffuse envelope (~6°, patchy in the photo). The soft base the bar and knot sit in — set it so the outer glow matches, then shape the inside with the next two.' },
      { name: 'P5_W_LMC_BAR', label: 'LMC bar', section: '4 · OFF-BAND',
        min: 0, max: 0.04, step: 0.0002, scratch: 0.020,
        tip: 'The LMC\'s central bar — runs almost north-south in the galactic frame (PA +76). This is the structure that stops it reading as a blob; check the galaxy-cut panel: the bar is the broad bump.' },
      { name: 'P5_W_LMC_KNOT', label: 'LMC 30 Dor knot', section: '4 · OFF-BAND',
        min: 0, max: 0.05, step: 0.0002, scratch: 0.024,
        tip: 'The 30 Doradus (Tarantula) region on the bar\'s north end — the brightest single spot of the raw photo\'s LMC. Reads as a bright blobby edge on the bar.' },
      { name: 'P5_W_SMC_BODY', label: 'SMC body', section: '4 · OFF-BAND',
        min: 0, max: 0.02, step: 0.0002, scratch: 0.0104,
        tip: 'The SMC\'s elongated teardrop body (PA +37 from the raw trace). NOTE: the bright point 2.8° east in the photo is 47 Tucanae, a foreground globular — deliberately NOT part of this landmark (P9 star side).' },
      { name: 'P5_W_SMC_CORE', label: 'SMC bright end', section: '4 · OFF-BAND',
        min: 0, max: 0.016, step: 0.0002, scratch: 0.0083,
        tip: 'The SMC\'s brighter southwest end (toward the LMC) — makes the teardrop point the right way.' },
      { name: 'P5_W_M31_DISK', label: 'M31 spindle', section: '4 · OFF-BAND',
        min: 0, max: 0.01, step: 0.0001, scratch: 0.0059,
        tip: 'Andromeda\'s tilted disk (PA +42) — a thin faint streak, longer than the blurred trace suggested. Barely above the sky by design.' },
      { name: 'P5_W_M31_CORE', label: 'M31 core', section: '4 · OFF-BAND',
        min: 0, max: 0.016, step: 0.0001, scratch: 0.0108,
        tip: 'Andromeda\'s compact bright core — the dot that makes the streak read as a galaxy instead of a smudge.' },
    ],
    graphs: [
      // G1 — THE gate instrument: the contrast staircase.
      { id: 'lm-staircase', title: 'landmark contrast staircase (bump above local baseline)',
        type: 'custom', needsRender: true, w: 880, h: 260,
        tip: 'Each landmark\'s additive contrast Δ: a longitude cut through its traced center, baseline drawn through the local minima each side, bump height above it — the light P5 itself adds, immune to the pre-dust global brightness excess AND to the band\'s along-band slope. Cyan = render, orange = reference Δ × 0.70 (Buffer C share; floor and pedestal cancel in the subtraction). Gates: Large Sgr is the single tallest bar, and the render RANKS the clouds like the reference does. Before P5 code lands the cyan bars are the glow\'s own residual curvature (small) — the cyan-to-orange gap is exactly what P5 must add.',
        draw: (ctx, w, h, H) => {
          if (!H.m) { H.plotNote(ctx, w, h, 'landmark staircase', 'needs the panorama view'); return; }
          const mode = refMode();
          const rows = LM.map(L => {
            const m = lmMeasure(H, L);
            const rend = m.rend;
            const ref = (m.ref && mode === 'target')
              ? { peak: m.ref.peak, bg: m.ref.bg, d: m.ref.d * C_SHARE }
              : { peak: NaN, bg: NaN, d: atlasD(L) * C_SHARE };
            return { L, rend, ref };
          });
          const refLabel = (H.m.ref && mode === 'target') ? 'ref Δ×0.70 (measured)' : 'atlas Δ×0.70 (fallback — load eso-brunier-blur1p5deg.jpg)';
          // ---- draw
          ctx.fillStyle = '#0b0d11'; ctx.fillRect(0, 0, w, h);
          ctx.strokeStyle = '#232936'; ctx.strokeRect(0.5, 0.5, w - 1, h - 1);
          ctx.fillStyle = '#8a93a5'; ctx.font = '12px monospace';
          ctx.fillText('landmark contrast staircase (bump above local baseline) — cyan render / orange ' + refLabel, 8, 14);
          const x0 = 34, y0 = 46, yBase = h - 34;
          const mx = Math.max(0.02, ...rows.map(r => Math.max(r.rend.d, r.ref.d)));
          const gw = (w - x0 - 10) / LM.length;
          // zero line + scale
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
          // in-band / off-band divider
          const nBand = LM.filter(L => L.band).length;
          const dx = x0 + nBand * gw - gw * 0.02;
          ctx.strokeStyle = '#5f6a82'; ctx.setLineDash([3, 3]);
          ctx.beginPath(); ctx.moveTo(dx, y0 - 6); ctx.lineTo(dx, yBase); ctx.stroke();
          ctx.setLineDash([]);
          ctx.fillStyle = '#5f6a82'; ctx.font = '10px monospace';
          ctx.fillText('off-band →', dx + 4, y0 - 8);
          // gate readouts
          const rendVals = rows.map(r => r.rend.d), refVals = rows.map(r => r.ref.d);
          const sgrTop = rendVals.indexOf(Math.max(...rendVals)) === 0;
          const dark = Math.max(...rendVals) < 0.01;
          ctx.font = '11px monospace';
          ctx.fillStyle = dark ? '#b8837a' : (sgrTop ? '#7dd87d' : '#e08a7a');
          ctx.fillText(dark ? 'no landmark light yet (glow-only state)' :
            ('Sgr single brightest: ' + (sgrTop ? '✓' : '✗')), 8, 28);
          ctx.fillStyle = '#4fd8eb'; ctx.fillText('render rank  ' + rankStr(rendVals), 300, 28);
          ctx.fillStyle = '#ffab40'; ctx.fillText('target rank  ' + rankStr(refVals), 300, 40);
          H.GRAPH_DATA['lm-staircase'] = { mode, rows: rows.map(r => ({
            k: r.L.k, rendPeak: r.rend.peak, rendBg: r.rend.bg, rendD: r.rend.d,
            refPeak: r.ref.peak, refBg: r.ref.bg, refD: r.ref.d })) };
        } },

      // G2 — the along-band instrument with landmark ticks (P4's G1, grown).
      { id: 'lm-along-band', title: 'along-band brightness (|b|≤5° mean) + landmark homes',
        type: 'custom', needsRender: true, w: 880, h: 220,
        tip: 'Band brightness vs longitude with each in-band landmark\'s home longitude labeled. Orange in target mode = (ref−floor) × 0.70. PRE-DUST NOTE: until P6 lands, cyan legitimately rides ABOVE orange — judge the BUMPS (does a bump exist at each label, right width, right relative height), not the level.',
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
              modeLabel = 'GATE TARGET: orange = (ref−floor) × 0.70 — cyan rides above until P6';
            } else {
              const s = (rend[180] > 0.005 && refRaw[180] > 0.005) ? rend[180] / refRaw[180] : 1;
              ref = refRaw.map(v => v * s);
              modeLabel = `SHAPE mode: orange = ref × ${s.toFixed(2)} @core — NOT a brightness target`;
            }
          }
          const series = [{ x: xs, y: rend, color: '#4fd8eb' }];
          if (ref.length) series.push({ x: xs, y: ref, color: '#ffab40' });
          H.plotXY(ctx, w, h, 'along-band brightness (|b|≤5° mean) — render vs ref', series,
            { xLabel: 'ℓ from core (deg)', readout: modeLabel || 'load a reference' });
          ctx.font = '10px monospace';
          LM.filter(L => L.band).forEach((L, i) => {
            const l = ((L.lon + 180) % 360) - 180;
            const gx = 8 + (l + 180) / 360 * (w - 16);
            ctx.strokeStyle = '#5f6a82';
            ctx.beginPath(); ctx.moveTo(gx, h - 24); ctx.lineTo(gx, h - 30); ctx.stroke();
            ctx.fillStyle = '#8a93a5';
            ctx.fillText(L.k, gx - 9, h - 12 + (i % 2) * 10);   // staggered: labels crowd near the core
          });
          H.GRAPH_DATA['lm-along-band'] = { lon: xs, rend, ref: ref.length ? ref : null, mode };
        } },

      // G3 — per-cloud cuts along the band: position, width, feathering.
      { id: 'lm-cuts', title: 'cloud cuts along the band (baseline-subtracted, normalized)',
        type: 'custom', needsRender: true, w: 880, h: 330,
        tip: 'For each in-band cloud: a longitude cut through its traced center (strip-averaged across its minor axis), baseline through the local minima subtracted, normalized to its own bump — pure SHAPE: is the bump at the right ℓ (Δpk readout), the right width (FWHM render/ref), feathered like the photo\'s? Meaningful against a full-sky reference; the pre-dust level excess cancels in the baseline subtraction.',
        draw: (ctx, w, h, H) => {
          if (!H.m) { H.plotNote(ctx, w, h, 'cloud cuts', 'needs the panorama view'); return; }
          const IN = LM.filter(L => L.band);
          const cols = 3, rows = 3, pw = Math.floor(w / cols), ph = Math.floor((h - 14) / rows);
          ctx.fillStyle = '#0b0d11'; ctx.fillRect(0, 0, w, h);
          ctx.fillStyle = '#8a93a5'; ctx.font = '12px monospace';
          ctx.fillText('cloud cuts along the band — render cyan / ref orange (each bump normalized)', 8, 11);
          const data = {};
          IN.forEach((L, i) => {
            const x0 = (i % cols) * pw, y0 = 14 + Math.floor(i / cols) * ph;
            const m = lmMeasure(H, L);
            const draw = (b, color) => {
              if (!b) return null;
              const v = b.curve;
              let mx = 0; for (const q of v) mx = Math.max(mx, q);
              // below ~1 display step there is no bump — normalizing would
              // just amplify the dither into a jagged noise trace
              if (!(mx > 0.004)) return null;
              ctx.strokeStyle = color; ctx.lineWidth = 1.3; ctx.beginPath();
              for (let j = 0; j < m.off.length; j++) {
                const px = x0 + 4 + (m.off[j] + m.win) / (2 * m.win) * (pw - 8);
                const py = y0 + ph - 14 - (v[j] / mx) * (ph - 32);
                j ? ctx.lineTo(px, py) : ctx.moveTo(px, py);
              }
              ctx.stroke(); ctx.lineWidth = 1;
              return b;
            };
            ctx.strokeStyle = '#232936'; ctx.strokeRect(x0 + 0.5, y0 + 0.5, pw - 1, ph - 1);
            ctx.strokeStyle = '#31405f'; ctx.beginPath();
            ctx.moveTo(x0 + 4 + 0.5 * (pw - 8), y0 + 4); ctx.lineTo(x0 + 4 + 0.5 * (pw - 8), y0 + ph - 14);
            ctx.stroke();
            const fR = draw(m.rend, '#4fd8eb');
            const fF = draw(m.ref, '#ffab40');
            ctx.fillStyle = '#c7d0e0'; ctx.font = '10px monospace';
            ctx.fillText(`${L.k} (ℓ${L.lon} b${L.lat})`, x0 + 6, y0 + 12);
            ctx.fillText(`FWHM ${fR ? fR.fwhm.toFixed(1) : '—'}°/${fF ? fF.fwhm.toFixed(1) + '°' : '—'}` +
              `  Δpk ${fR ? fR.peakOff.toFixed(1) : '—'}°/${fF ? fF.peakOff.toFixed(1) + '°' : '—'}`,
              x0 + 6, y0 + 24);
            data[L.k] = { rendFWHM: fR && fR.fwhm, refFWHM: fF && fF.fwhm,
                          rendPeakOff: fR && fR.peakOff, refPeakOff: fF && fF.peakOff };
          });
          H.GRAPH_DATA['lm-cuts'] = data;
        } },

      // G4 — off-band objects + floor guard.
      { id: 'lm-offband', title: 'off-band objects (LMC/SMC/M31) + floor guard',
        type: 'custom', needsRender: true, w: 430, h: 250,
        tip: 'The three objects that are NOT part of the band — they must render at their traced off-band positions, unclipped by any band latitude window. Contrast Δ measured with the same ring estimator as the staircase; target = ref Δ × 0.70. Floor row = median of the six |b| 44–55° sky patches on the render: landmark tails must not lift it (their light is compact by construction).',
        draw: (ctx, w, h, H) => {
          ctx.fillStyle = '#0b0d11'; ctx.fillRect(0, 0, w, h);
          ctx.strokeStyle = '#232936'; ctx.strokeRect(0.5, 0.5, w - 1, h - 1);
          ctx.fillStyle = '#8a93a5'; ctx.font = '12px monospace';
          ctx.fillText('off-band objects + floor guard', 8, 14);
          const lines = [];
          if (H.m) {
            const mode = refMode();
            for (const L of LM.filter(L => !L.band)) {
              const m = lmMeasure(H, L);
              const tgt = (m.ref && mode === 'target')
                ? m.ref.d * C_SHARE : atlasD(L) * C_SHARE;
              const present = m.rend.d > 0.4 * tgt;
              lines.push([present ? '#7dd87d' : '#b8837a',
                `${L.k}  (ℓ${L.lon}, b${L.lat})  Δ ${m.rend.d.toFixed(3)} / target ${tgt.toFixed(3)}  ${present ? '✓' : '— absent'}`]);
            }
            const FLOOR_PATCHES = [[137, 47], [223, 44], [62, -48], [158, -52], [40, 55], [300, 50]];
            const fv = FLOOR_PATCHES.map(p => patchMean(H, H.m.rend, p[0], p[1], 2.5)).sort((a, b) => a - b);
            const floorR = 0.5 * (fv[2] + fv[3]);
            lines.push([floorR > 0.015 ? '#e08a7a' : '#7dd87d',
              `render floor (|b|44–55): ${floorR.toFixed(4)}  ${floorR > 0.015 ? '⚠ light leaking into the sky' : 'ok (≈0 wanted)'}`]);
            if (refMode() !== 'target') lines.push(['#b8837a', 'targets are atlas fallbacks — load eso-brunier-blur1p5deg.jpg']);
          } else lines.push(['#b8837a', 'needs the panorama view']);
          ctx.font = '11px monospace';
          lines.forEach((l, i) => { ctx.fillStyle = l[0]; ctx.fillText(l[1], 8, 36 + i * 18); });
        } },

      // G4b — off-band galaxies: cuts along each object's MAJOR AXIS
      // (their axes are tilted, so lon/lat profile cuts can't see them;
      // sampled point-by-point via fieldLuma). Added with the sub-structure
      // addendum: judge bar/spindle shape, knot position, core prominence.
      { id: 'lm-galaxy-cuts', title: 'galaxy major-axis cuts (floor-subtracted, normalized)',
        type: 'custom', needsRender: true, w: 880, h: 190,
        tip: 'A cut along each galaxy\'s major axis (LMC along its bar PA +74, SMC PA +37, M31 PA +42), sky floor subtracted, each curve normalized to its own peak. Cyan = render, orange = reference. Ticks mark the sub-components\' centers projected on the axis (LMC: disk/bar center + 30 Dor knot; SMC: body + bright end; M31: core). Judge: bump positions, the LMC knot shoulder, M31\'s narrow core spike on a low spindle.',
        draw: (ctx, w, h, H) => {
          if (!H.m) { H.plotNote(ctx, w, h, 'galaxy cuts', 'needs the panorama view'); return; }
          const GX = [
            { k: 'LMC', lon: 277.7, lat: -31.6, pa: 74, half: 7,
              subs: [[277.5, -31.4], [277.7, -31.7], [277.2, -30.3]] },
            { k: 'SMC', lon: 300.4, lat: -42.9, pa: 37, half: 4.5,
              subs: [[300.4, -42.9], [300.0, -43.4]] },
            { k: 'M31', lon: 117.8, lat: -23.3, pa: 42, half: 4,
              subs: [[117.8, -23.3]] },
          ];
          const cols = 3, pw = Math.floor(w / cols), ph = h - 14;
          ctx.fillStyle = '#0b0d11'; ctx.fillRect(0, 0, w, h);
          ctx.fillStyle = '#8a93a5'; ctx.font = '12px monospace';
          ctx.fillText('galaxy major-axis cuts — render cyan / ref orange (normalized)', 8, 11);
          const data = {};
          GX.forEach((G, gi) => {
            const x0 = gi * pw, y0 = 14;
            const ca = Math.cos(G.pa * Math.PI / 180), sa = Math.sin(G.pa * Math.PI / 180);
            const ts = [], rend = [], ref = [];
            for (let t = -G.half; t <= G.half + 1e-6; t += 0.15) {
              ts.push(t);
              const lon = G.lon + t * ca, lat = G.lat + t * sa;
              rend.push(H.fieldLuma(H.m.rend, H.m.w, H.m.h, lon, lat));
              if (H.m.ref) ref.push(H.fieldLuma(H.m.ref, H.m.w, H.m.h, lon, lat));
            }
            const draw = (v, color) => {
              if (!v.length) return null;
              const mn = Math.min(...v);
              const sub = v.map(q => q - mn);
              const mx = Math.max(...sub);
              if (!(mx > 0.004)) return null;
              ctx.strokeStyle = color; ctx.lineWidth = 1.3; ctx.beginPath();
              for (let j = 0; j < ts.length; j++) {
                const px = x0 + 4 + (ts[j] + G.half) / (2 * G.half) * (pw - 8);
                const py = y0 + ph - 16 - (sub[j] / mx) * (ph - 34);
                j ? ctx.lineTo(px, py) : ctx.moveTo(px, py);
              }
              ctx.stroke(); ctx.lineWidth = 1;
              let pk = 0; for (let j = 1; j < sub.length; j++) if (sub[j] > sub[pk]) pk = j;
              return { peakOff: ts[pk], peak: mx };
            };
            ctx.strokeStyle = '#232936'; ctx.strokeRect(x0 + 0.5, y0 + 0.5, pw - 1, ph - 1);
            // sub-component ticks projected on the axis
            ctx.strokeStyle = '#5f6a82';
            for (const s of G.subs) {
              const dl = ((s[0] - G.lon + 540) % 360) - 180, db = s[1] - G.lat;
              const t = dl * ca + db * sa;
              const px = x0 + 4 + (t + G.half) / (2 * G.half) * (pw - 8);
              ctx.beginPath(); ctx.moveTo(px, y0 + ph - 16); ctx.lineTo(px, y0 + ph - 10); ctx.stroke();
            }
            const fR = draw(rend, '#4fd8eb');
            const fF = H.m.ref ? draw(ref, '#ffab40') : null;
            ctx.fillStyle = '#c7d0e0'; ctx.font = '10px monospace';
            ctx.fillText(`${G.k} (axis PA +${G.pa}°)`, x0 + 6, y0 + 12);
            ctx.fillText(`Δpk ${fR ? fR.peakOff.toFixed(1) : '—'}°/${fF ? fF.peakOff.toFixed(1) + '°' : '—'}`, x0 + 6, y0 + 24);
            data[G.k] = { rendPeakOff: fR && fR.peakOff, refPeakOff: fF && fF.peakOff,
                          rendPeak: fR && fR.peak, refPeak: fF && fF.peak };
          });
          H.GRAPH_DATA['lm-galaxy-cuts'] = data;
        } },

      // G5 — the analytic edge law: instant feedback for the shape knobs.
      { id: 'lm-shape-law', title: 'landmark radial law (analytic)',
        type: 'custom', needsRender: false, w: 430, h: 200,
        tip: 'The falloff every landmark shares, drawn from the live sliders (r in traced-extent units: r = 1 is the 2σ edge). Gaussian exp(−2r²) at edge softness 2 (dashed gray = that physical default); lower = foggier feather into the glow, higher = harder-edged "sticker". The profile is lift-removed to hit exactly zero at r = 3 (the evaluation bound), so no printed rim at any softness.',
        draw: (ctx, w, h, H) => {
          const p = Math.max(0.3, val(H.V, 'P5_EDGE_P', 2));
          const s = Math.max(0, val(H.V, 'P5_SIZE_SCALE', 1));
          const E = q => Math.exp(-2 * Math.pow(3, q));
          const f = (r, q) => {
            if (r >= 3) return 0;
            const e = E(q);
            return (Math.exp(-2 * Math.pow(r, q)) - e) / (1 - e);
          };
          const xs = [], ys = [], gs = [];
          for (let r = 0; r <= 3.2; r += 0.02) {
            xs.push(r); ys.push(f(r, p)); gs.push(f(r, 2));
          }
          H.plotXY(ctx, w, h, 'landmark radial law (analytic)', [
            { x: xs, y: gs, color: '#55606f' },
            { x: xs, y: ys, color: '#4fd8eb' },
          ], { xLabel: 'r (traced 2σ extents; size scale stretches the ruler)',
               readout: `edge softness p=${p.toFixed(2)}  size scale ×${s.toFixed(2)}  (gray = gaussian p=2)` });
          H.GRAPH_DATA['lm-shape-law'] = { r: xs, f: ys };
        } },
    ],
  });
})();
