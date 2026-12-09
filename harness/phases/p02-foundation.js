// P2 · foundation — sky background + airglow, frozen display transform,
// camera/galactic frame/map mode. Sliders in developmental order (birth
// knobs first); sky is tuned in the PERSPECTIVE view (debug dropdown "off")
// because map mode excludes the world-frame sky by design.
//
// Graph note: G1/G2 are analytic (live in any view). G3/G4's reference rows
// need the PANORAMA view (topbar checkbox) + a full-sky equirect reference;
// G4's render-side floor only becomes meaningful in P4 when Buffer C lights up.

// ---- JS mirror of the shader's sky + frozen display chain -----------------
// Parity with the GLSL is verified at build time via perspective-crop
// samples (see the phase record). Dither (±0.5/255) is omitted here.
(function () {
  'use strict';
  const LUMA = c => 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2];
  // level × luminance-normalized chroma (Common.glsl levelChroma)
  const levelChroma = (L, r, g, b) => {
    const l = Math.max(LUMA([r, g, b]), 1e-4);
    return [L * r / l, L * g / l, L * b / l];
  };
  // Buffer A evalSkyBackground for a given altitude (0 horizon .. 1 zenith)
  const skyHDR = (alt, V) => {
    const zen = levelChroma(V.SKY_ZENITH_L, V.SKY_ZENITH_R, V.SKY_ZENITH_G, V.SKY_ZENITH_B);
    const hor = levelChroma(V.SKY_HORIZON_L, V.SKY_HORIZON_R, V.SKY_HORIZON_G, V.SKY_HORIZON_B);
    const air = levelChroma(V.SKY_AIRGLOW_L, V.SKY_AIRGLOW_R, V.SKY_AIRGLOW_G, V.SKY_AIRGLOW_B);
    const a = Math.max(0, alt);
    const t = Math.pow(a, Math.max(V.SKY_GRADIENT_POW, 1e-3));
    const d = a - V.SKY_AIRGLOW_CENTER;
    const g = Math.exp(-d * d * Math.max(V.SKY_AIRGLOW_TIGHTNESS, 0));
    return [0, 1, 2].map(i => hor[i] * (1 - t) + zen[i] * t + air[i] * g);
  };
  // Common.glsl displayTransform (sans dither), returning display-space luma
  // with the same weights sampleMaps() uses on the canvas.
  const aces = x => Math.min(1, Math.max(0,
    (x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14)));
  const displayLuma = (rgb, V) =>
    LUMA(rgb.map(c => Math.pow(Math.max(aces(c * V.LOOK_EXPOSURE), 0), 1 / 2.2)));
  const predictedSkyLuma = (alt, V) => displayLuma(skyHDR(alt, V), V);

  const deg = r => r * 180 / Math.PI;
  const elevDeg = alt => deg(Math.asin(Math.min(1, Math.max(0, alt))));
  const fmt = (v, n) => Number(v).toFixed(n === undefined ? 4 : n);

  // Reference floor, measured on the P2 briefing captures (raw ESO panorama,
  // median of six patches at |b| 44–55°, display-space luma). See Common.glsl
  // section 3 for the full calibration table.
  const REF_FLOOR = 0.040;
  const REF_ANCHOR_PATCH = [3.2, -3.1];   // Large Sagittarius star cloud (ℓ, b)
  const REF_FLOOR_PATCHES = [[137, 47], [223, 44], [62, -48], [158, -52], [40, 55], [300, 50]];

  const patchMean = (H, field, lon, lat, r) => {
    let s = 0, n = 0;
    for (let dl = -r; dl <= r + 1e-6; dl += Math.max(0.5, r / 2))
      for (let db = -r; db <= r + 1e-6; db += Math.max(0.5, r / 2)) {
        s += H.fieldLuma(field, H.m.w, H.m.h, lon + dl, lat + db);
        n++;
      }
    return s / Math.max(1, n);
  };
  const median = a => {
    const s = [...a].sort((x, y) => x - y);
    const m = s.length >> 1;
    return s.length % 2 ? s[m] : 0.5 * (s[m - 1] + s[m]);
  };

  registerPhase({
    id: 2,
    title: 'P2 · foundation',
    blurb: 'empty night sky + frozen display transform — tune the sky in the perspective view (debug: off)',
    sliders: [
      // -------- 1 · SKY GRADIENT ------------------------------------------
      { name: 'SKY_ZENITH_L', label: 'zenith level', section: '1 · SKY GRADIENT',
        min: 0, max: 0.01, step: 0.0001, scratch: 0,
        tip: 'BIRTH: brightness of the sky overhead (HDR luminance). Raise from 0 and the sky lifts out of black. Watch the right (zenith) end of the sky-profile graph.' },
      { name: 'SKY_ZENITH_R', label: 'zenith red', section: '1 · SKY GRADIENT',
        min: 0, max: 1, step: 0.01, scratch: 1,
        tip: 'Hue only — brightness stays fixed (colors are luminance-normalized). All three at the same value = neutral gray; all three at 0 = no light.' },
      { name: 'SKY_ZENITH_G', label: 'zenith green', section: '1 · SKY GRADIENT',
        min: 0, max: 1, step: 0.01, scratch: 1,
        tip: 'Hue only — see zenith red.' },
      { name: 'SKY_ZENITH_B', label: 'zenith blue', section: '1 · SKY GRADIENT',
        min: 0, max: 1, step: 0.01, scratch: 1,
        tip: 'Hue only — see zenith red.' },
      { name: 'SKY_HORIZON_L', label: 'horizon level', section: '1 · SKY GRADIENT',
        min: 0, max: 0.01, step: 0.0001, scratch: 0,
        tip: 'BIRTH: brightness of the haze near the ground. Look toward the horizon (drag the view down) while raising it.' },
      { name: 'SKY_HORIZON_R', label: 'horizon red', section: '1 · SKY GRADIENT',
        min: 0, max: 1, step: 0.01, scratch: 1,
        tip: 'Hue only — brightness stays fixed.' },
      { name: 'SKY_HORIZON_G', label: 'horizon green', section: '1 · SKY GRADIENT',
        min: 0, max: 1, step: 0.01, scratch: 1,
        tip: 'Hue only — brightness stays fixed.' },
      { name: 'SKY_HORIZON_B', label: 'horizon blue', section: '1 · SKY GRADIENT',
        min: 0, max: 1, step: 0.01, scratch: 1,
        tip: 'Hue only — brightness stays fixed.' },
      { name: 'SKY_GRADIENT_POW', label: 'gradient shape', section: '1 · SKY GRADIENT',
        min: 0, max: 3, step: 0.05, scratch: 1,
        tip: 'How fast the horizon haze gives way to the dark overhead: 1 = even blend, below 1 = haze hugs the horizon, above 1 = haze climbs the sky. No effect if zenith and horizon match — set them apart first.' },
      // -------- 2 · AIRGLOW -----------------------------------------------
      { name: 'SKY_AIRGLOW_L', label: 'airglow level', section: '2 · AIRGLOW',
        min: 0, max: 0.01, step: 0.0001, scratch: 0,
        tip: 'BIRTH: brightness of the airglow emission. At first it washes the whole sky — the next slider gathers it into a band.' },
      { name: 'SKY_AIRGLOW_TIGHTNESS', label: 'band tightness', section: '2 · AIRGLOW',
        min: 0, max: 50, step: 0.5, scratch: 0,
        tip: '0 = the glow floods the whole sky (fully open); raise it to concentrate the glow into a band. The sky-profile graph readout shows the band width in degrees.' },
      { name: 'SKY_AIRGLOW_CENTER', label: 'band height', section: '2 · AIRGLOW',
        min: 0, max: 0.6, step: 0.01, scratch: 0,
        tip: 'Where the band peaks: 0 = at the horizon, 0.15 ≈ 8.6° up. Needs tightness above 0 to show.' },
      { name: 'SKY_AIRGLOW_R', label: 'airglow red', section: '2 · AIRGLOW',
        min: 0, max: 1, step: 0.01, scratch: 1,
        tip: 'Hue only — brightness stays fixed. Real airglow is greenish.' },
      { name: 'SKY_AIRGLOW_G', label: 'airglow green', section: '2 · AIRGLOW',
        min: 0, max: 1, step: 0.01, scratch: 1,
        tip: 'Hue only — brightness stays fixed.' },
      { name: 'SKY_AIRGLOW_B', label: 'airglow blue', section: '2 · AIRGLOW',
        min: 0, max: 1, step: 0.01, scratch: 1,
        tip: 'Hue only — brightness stays fixed.' },
      // -------- 3 · LOOK ---------------------------------------------------
      { name: 'LOOK_EXPOSURE', label: 'master exposure', section: '3 · LOOK',
        min: 0, max: 3, step: 0.05, scratch: 1.25,
        tip: 'Master gain, like camera ISO — scales EVERYTHING. Lives forever (user decision), but the value accepted at each gate is the calibration exposure: moving it later re-opens earlier brightness judgments. ~1.25 astrophoto, ~0.35 naked-eye. Scratch = default so the floor match above never gets silently re-scaled.' },
    ],
    graphs: [
      { id: 'display-response', title: 'display response: screen luma vs HDR in', type: 'curve',
        domain: [0, 2.5], samples: 200, xLabel: 'HDR luminance in',
        fn: (x, V) => displayLuma([x, x, x], V),
        refFn: x => Math.min(x, 1),
        tip: 'The frozen lens: exposure → ACES rolloff → gamma. Orange = identity (what the pre-P2 stub did). Only the exposure slider moves it.' },
      { id: 'sky-altitude-profile', title: 'sky profile: predicted screen luma vs altitude', type: 'custom',
        tip: 'THE sky-tuning instrument (analytic — works in any view). Cyan: predicted display brightness from horizon (left) to zenith (right), through the live transform. Orange: the reference dark-sky floor 0.040 measured on the ESO panorama. Readout: zenith/horizon floors + airglow band position/width in degrees.',
        draw: (ctx, w, h, H) => {
          const V = H.V;
          const N = 160;
          const xs = new Array(N), ys = new Array(N);
          for (let i = 0; i < N; i++) {
            xs[i] = i / (N - 1);
            ys[i] = predictedSkyLuma(xs[i], V);
          }
          const series = [{ x: xs, y: ys, color: '#4fd8eb' },
                          { x: [0, 1], y: [REF_FLOOR, REF_FLOOR], color: '#ffab40' }];
          let air = 'airglow off';
          const T = Math.max(V.SKY_AIRGLOW_TIGHTNESS, 0);
          if (V.SKY_AIRGLOW_L > 0 && T > 0) {
            const c = V.SKY_AIRGLOW_CENTER;
            const hw = Math.sqrt(Math.LN2 / T);          // half-width at half max, altitude units
            const fwhm = elevDeg(Math.min(1, c + hw)) - elevDeg(Math.max(0, c - hw));
            air = `airglow peak ~${fmt(elevDeg(c), 1)}° up, width ~${fmt(fwhm, 1)}°`;
          }
          H.plotXY(ctx, w, h, 'sky profile: predicted screen luma vs altitude', series, {
            xLabel: 'altitude (0 = horizon, 1 = zenith)',
            readout: `zenith ${fmt(predictedSkyLuma(1, V))}  horizon ${fmt(predictedSkyLuma(0, V))}` +
                     `  floor tgt ${fmt(REF_FLOOR, 3)}  |  ${air}`,
          });
        } },
      { id: 'map-histogram', title: 'map luma distribution: render vs reference', type: 'histogram',
        bins: 48, logY: true,
        tip: 'Whole-map brightness distribution, render (cyan) vs loaded reference (orange). PANORAMA view + a full-sky reference only. All P2 render pixels sit in the bottom bin (Buffer C is dark until P4; true black dithers to ~0.25/255).' },
      { id: 'floor-anchor', title: 'floor / anchor calibration', type: 'custom', needsRender: true,
        tip: 'The calibration numbers as a live instrument. Reference rows need the PANORAMA view + a full-sky equirect reference; the predicted Buffer A rows are analytic and always live. Render floor is galaxy-only — meaningful from P4. The reference floor includes unresolved starlight, which Buffer B adds in P9 — Buffer A is only part of it.',
        draw: (ctx, w, h, H) => {
          const V = H.V;
          ctx.fillStyle = '#0b0d11'; ctx.fillRect(0, 0, w, h);
          ctx.strokeStyle = '#232936'; ctx.strokeRect(0.5, 0.5, w - 1, h - 1);
          ctx.fillStyle = '#8a93a5'; ctx.font = '12px monospace';
          ctx.fillText('floor / anchor calibration', 8, 14);
          const lines = [];
          const predZen = predictedSkyLuma(1, V), predHor = predictedSkyLuma(0, V);
          lines.push(['#4fd8eb', `predicted Buffer A floor:  zenith ${fmt(predZen)}   horizon ${fmt(predHor)}`]);
          lines.push(['#ffab40', `reference dark-sky floor ${fmt(REF_FLOOR, 3)} (raw ESO median, |b| 44-55°)`]);
          lines.push(['#c7d0e0', `predicted zenith / ref floor = ${fmt(predZen / REF_FLOOR, 3)}`]);
          const inMapMode = (typeof DBG === 'undefined') || DBG === '3';
          if (H.m && H.m.ref && inMapMode) {
            const anchor = patchMean(H, H.m.ref, REF_ANCHOR_PATCH[0], REF_ANCHOR_PATCH[1], 1.5);
            const refFloor = median(REF_FLOOR_PATCHES.map(p => patchMean(H, H.m.ref, p[0], p[1], 4)));
            const rendFloor = median(REF_FLOOR_PATCHES.map(p => patchMean(H, H.m.rend, p[0], p[1], 4)));
            lines.push(['#ffab40', `loaded ref:  anchor ${fmt(anchor, 3)}   floor ${fmt(refFloor)}   floor/anchor ${fmt(refFloor / Math.max(anchor, 1e-6), 3)}`]);
            lines.push(['#4fd8eb', `render floor (galaxy only — live from P4): ${fmt(rendFloor)}`]);
          } else {
            lines.push(['#b8837a', inMapMode ? 'load a full-sky reference for the reference rows'
                                             : 'reference rows need the panorama view (checkbox)']);
          }
          ctx.font = '11px monospace';
          lines.forEach((l, i) => { ctx.fillStyle = l[0]; ctx.fillText(l[1], 8, 34 + i * 16); });
        } },
    ],
  });
})();
