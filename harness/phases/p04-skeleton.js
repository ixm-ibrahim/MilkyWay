// P4 · galaxy skeleton — sliders + calibration graphs.
// The pre-extinction starlight glow: thick-disk halo (outermost envelope,
// tuned FIRST — user decision at briefing), thin-disk ridge, along-band
// control-point curve (data), bulge. Brightness target = the blurred
// panorama at Buffer C's declared 70% share (P3 split); shape prior =
// allsky-2mass.jpg (log-stretched: shapes only, never levels).
// Briefing captures (pre-code state): harness/captures/p4-briefing-*.png
(function () {
  'use strict';

  // P3 ownership split: Buffer C (diffuse glow) owns 70% of the blurred
  // band's display brightness; stars (P9) own the rest. Additionally the
  // reference's dark-sky FLOOR (0.041 — zodiacal light/airglow/unresolved
  // pedestal in the panorama) belongs to Buffer A's sky + P9's stars, never
  // to Buffer C: off the plane it is a third of the signal and un-subtracted
  // it over-drives the halo (found during the P4 seed fit). So every orange
  // target below is 0.70 × (reference − 0.041), clamped at 0.
  const C_SHARE = 0.70;
  const C_FLOOR = 0.041;
  const cTarget = v => C_SHARE * Math.max(v - C_FLOOR, 0);

  // Fallback from Common §3 when no reference is loaded (blurred panorama,
  // display space): anchor 0.608.
  const BLUR_ANCHOR = 0.608;

  // The 12 control-point home longitudes (one slider each, section 3).
  const LON_POINTS = [0, 30, 60, 90, 120, 150, 180, 210, 240, 270, 300, 330];

  // Live slider value with file-default fallback (graphs stay drawable even
  // if a constant is missing).
  const val = (V, name, fb) => (V && isFinite(V[name])) ? V[name] : fb;

  // Reference mode (2026-07-13): the ×0.70 share scaling is the GATE
  // CONTRACT against the blurred visible panorama and is meaningless for
  // any other loaded reference (the IR shape priors are log-stretched).
  // 'target' → orange = ref × 0.70;  'shape' → orange normalized to the
  // render (shape comparison only). Each graph names its mode.
  const refMode = () => {
    const src = (window.harness && window.harness.state && window.harness.state.refSrc) || '';
    return src.endsWith('eso-brunier-blur1p5deg.jpg') ? 'target' : 'shape';
  };

  // sech^p vertical profile — the model's law (peak-normalized).
  const sechP = (x, h, p) => {
    if (!(h > 1e-3)) return 0;
    const e = Math.exp(-Math.min(Math.abs(x) / h, 20));
    return Math.pow(2 * e / (1 + e * e), p);
  };

  // ---- small helpers over the shared readback -----------------------------
  // band-mean luma at one longitude: mean over |b| <= 5° (stable against the
  // ridge's small peak-b wander; monotone with the peak the atlas traced)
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
  const median = a => {
    const s = [...a].sort((x, y) => x - y), m = s.length >> 1;
    return s.length % 2 ? s[m] : 0.5 * (s[m - 1] + s[m]);
  };
  // FWHM of a sampled curve (deg offsets off[], values v[])
  function fwhmOf(off, v) {
    let pi = 0;
    for (let i = 1; i < v.length; i++) if (v[i] > v[pi]) pi = i;
    const half = v[pi] / 2;
    let lo = off[0], hi = off[off.length - 1];
    for (let i = pi; i > 0; i--)
      if (v[i - 1] < half) { lo = off[i - 1] + (off[i] - off[i - 1]) * (half - v[i - 1]) / (v[i] - v[i - 1]); break; }
    for (let i = pi; i < v.length - 1; i++)
      if (v[i + 1] < half) { hi = off[i] + (off[i + 1] - off[i]) * (v[i] - half) / (v[i] - v[i + 1]); break; }
    return { width: hi - lo, peakOff: off[pi], peak: v[pi] };
  }

  // Shared tip fragments
  const HUE_NOTE = '';
  const LON_TIP = who =>
    `Band brightness at ${who}, as a ratio of the core point. Watch the along-band graph: drag until cyan sits on orange at this slider's tick. At landmark homes leave cyan slightly UNDER orange — that patch's extra light arrives in P5.`;

  registerPhase({
    id: 4,
    title: 'P4 · galaxy skeleton',
    blurb: 'pre-extinction starlight glow (ACCEPTED 2026-07-13, authored to the IR shape): thick halo + thin ridge × along-band curve + bulge + nucleus — the visible envelope arrives via P6\'s derived dust',
    sliders: [
      // -------- 0 · LAYER (gain + latitude window) -------------------------
      { name: 'P4_LAYER_GAIN', label: 'layer gain (view)', section: '0 · LAYER',
        min: 0, max: 4, step: 0.05, scratch: 1,
        tip: 'Per-layer exposure trim: multiplies ONLY this layer\'s light, before the shared master exposure (P2 owns the camera). A viewing aid — e.g. boost the skeleton to compare against the log-bright IR reference without touching the physical brightness knobs. Judge gates at 1.0; at bake any non-1.0 gets folded into the real peaks.' },
      { name: 'GALAXY_MAX_ABS_LAT_DEG', label: 'window edge |b|', section: '0 · LAYER',
        min: 5, max: 90, step: 1, scratch: 90,
        tip: 'The skeleton is ZERO beyond this latitude — an invisible ceiling on everything below if set too tight. Scratch = 90 (nothing clipped); set it wide before tuning, pull it in at the end for perf (wider costs a little GPU — P12 tiers it).' },
      { name: 'GALAXY_LAT_FADE_DEG', label: 'window fade', section: '0 · LAYER',
        min: 0, max: 30, step: 0.5, scratch: 7,
        tip: 'Width of the fade-to-zero band ending at the window edge. Too narrow prints a soft horizontal edge where the field is still visibly above black; watch the core-cut graph\'s far wings.' },
      // -------- 1 · THICK HALO (outermost envelope — everything sits in it)
      { name: 'GALAXY_THICK_H_CORE_DEG', label: 'halo height @core', section: '1 · THICK HALO',
        min: 0, max: 20, step: 0.1, scratch: 0,
        tip: 'BIRTH: half-thickness (deg) of the faint wide envelope at the core. Raise from 0 and the halo lifts out of black. Watch the core-cut graph\'s wings. If the halo seems to hit a ceiling, the layer window (section 0) is clipping it — widen that.' },
      { name: 'GALAXY_THICK_PEAK_HDR', label: 'halo brightness', section: '1 · THICK HALO',
        min: 0, max: 0.05, step: 0.0005, scratch: 0.010,
        tip: 'The halo\'s HDR level on the plane at the core. Multiplicative — starts visible. The anchors graph\'s floor row warns if the halo leaks into the |b|>40 sky (that light belongs to the sky + P9 stars).' },
      { name: 'GALAXY_THICK_H_ANTI_DEG', label: 'halo height @anti', section: '1 · THICK HALO',
        min: 0, max: 20, step: 0.1, scratch: 0,
        tip: 'Half-thickness at the anticenter; the height blends smoothly core→anticenter. 0 pinches the halo away from the core. Ceiling feeling? See the layer window (section 0).' },
      { name: 'GALAXY_THICK_ANTI_DIM', label: 'halo anti dimming', section: '1 · THICK HALO',
        min: 0, max: 1, step: 0.01, scratch: 0,
        tip: 'ON-SWITCH for the halo\'s along-band fade: 0 = uniform ring around the whole sky, 1 = fades to black at the anticenter.' },
      { name: 'GALAXY_THICK_FALLOFF_DEG', label: 'halo fade length', section: '1 · THICK HALO',
        min: 0, max: 180, step: 1, scratch: 60,
        tip: 'E-folding length (deg of longitude) of that fade. No effect while the dimming above is 0.' },
      // -------- 2 · THIN DISK (the ridge — the band\'s spine) --------------
      { name: 'GALAXY_THIN_H_CORE_DEG', label: 'ridge height @core', section: '2 · THIN DISK',
        min: 0, max: 6, step: 0.05, scratch: 0,
        tip: 'BIRTH: the ridge\'s half-thickness (deg) at the core. Raise from 0 and the sharp spine appears inside the halo, wrapping the whole sky (the far-side thickness starts non-zero so no pinch appears). sech² profile: sharp crest, soft shoulders.' },
      { name: 'GALAXY_DISK_PEAK_HDR', label: 'ridge brightness', section: '2 · THIN DISK',
        min: 0, max: 0.2, step: 0.001, scratch: 0.055,
        tip: 'The ridge\'s HDR level at the core (the along-band curve is 1.0 there). Calibrate on the core-cut graph: cyan peak onto orange.' },
      { name: 'GALAXY_DISK_HALF_LEN_DEG', label: 'band length (half)', section: '2 · THIN DISK',
        min: 0, max: 180, step: 1, scratch: 180,
        tip: 'Where the ridge ENDS, in degrees of longitude each way from the core. 180 = no end: the band wraps the whole sky (reality — the real anticenter dimming comes from the curve section below). Pull under 180 and the ridge becomes a rounded-ended bar (stadium/pill); this knob owns the LENGTH — thickness sliders never end the band.' },
      { name: 'GALAXY_DISK_END_SOFT_DEG', label: 'end softness', section: '2 · THIN DISK',
        min: 1, max: 60, step: 0.5, scratch: 25,
        tip: 'How far past the end the light takes to fade (deg along the band). The end is one radial falloff in ALL directions — together with the local height it sets how round and how gradual the bar\'s ends are. No effect while band length sits at 180.' },
      { name: 'GALAXY_THIN_H_ANTI_DEG', label: 'ridge height @anti', section: '2 · THIN DISK',
        min: 0, max: 10, step: 0.05, scratch: 2,
        tip: 'Ridge half-thickness at the far (anticenter) side; blends smoothly from the core value. Scratch = 2 (NOT 0) so a newborn band wraps evenly — dragging this to 0 thins the far side away (it fades out, never pinches to a tip). Blurred ref: ~10° FWHM at core → ~16° at ℓ180.' },
      { name: 'GALAXY_THIN_SHAPE', label: 'crest hardness', section: '2 · THIN DISK',
        min: 0.5, max: 4, step: 0.05, scratch: 2,
        tip: 'sech exponent p on the whole stadium falloff: 2 = physical edge-on sheet. Lower = foggier wings and softer ends, higher = harder knife-edge crest. Compare shapes on the vertical-cuts graph (2MASS loaded = the IR truth).' },
      // -------- 3 · ALONG-BAND CURVE (12 points, ratios vs core) ----------
      { name: 'GALAXY_LON_000', label: '@0° core', section: '3 · ALONG-BAND CURVE',
        min: 0, max: 1.2, step: 0.005, scratch: 1,
        tip: 'The core point — the curve\'s reference, 1.0 by convention (ridge brightness carries the level). Values above 1 boost the core region beyond the ridge-brightness knob.' },
      { name: 'GALAXY_LON_030', label: '@30° Aquila', section: '3 · ALONG-BAND CURVE',
        min: 0, max: 1.2, step: 0.005, scratch: 1, tip: LON_TIP('ℓ30 (Aquila)') },
      { name: 'GALAXY_LON_060', label: '@60° Cygnus', section: '3 · ALONG-BAND CURVE',
        min: 0, max: 1.2, step: 0.005, scratch: 1, tip: LON_TIP('ℓ60 (Cygnus — a landmark home)') },
      { name: 'GALAXY_LON_090', label: '@90° Cepheus', section: '3 · ALONG-BAND CURVE',
        min: 0, max: 1.2, step: 0.005, scratch: 1, tip: LON_TIP('ℓ90 (Cepheus)') },
      { name: 'GALAXY_LON_120', label: '@120° Cassiopeia', section: '3 · ALONG-BAND CURVE',
        min: 0, max: 1.2, step: 0.005, scratch: 1, tip: LON_TIP('ℓ120 (Cassiopeia — the dim northern stretch begins)') },
      { name: 'GALAXY_LON_150', label: '@150° Perseus', section: '3 · ALONG-BAND CURVE',
        min: 0, max: 1.2, step: 0.005, scratch: 1, tip: LON_TIP('ℓ150 (Perseus — the true along-band minimum in the reference)') },
      { name: 'GALAXY_LON_180', label: '@180° anticenter', section: '3 · ALONG-BAND CURVE',
        min: 0, max: 1.2, step: 0.005, scratch: 1,
        tip: LON_TIP('ℓ180 (anticenter)') + ' Note: the reference has a seam artifact at exactly ℓ180 — trust the neighbors, not the notch.' },
      { name: 'GALAXY_LON_210', label: '@210° Monoceros', section: '3 · ALONG-BAND CURVE',
        min: 0, max: 1.2, step: 0.005, scratch: 1, tip: LON_TIP('ℓ210 (Monoceros)') },
      { name: 'GALAXY_LON_240', label: '@240° Puppis', section: '3 · ALONG-BAND CURVE',
        min: 0, max: 1.2, step: 0.005, scratch: 1, tip: LON_TIP('ℓ240 (Puppis)') },
      { name: 'GALAXY_LON_270', label: '@270° Vela', section: '3 · ALONG-BAND CURVE',
        min: 0, max: 1.2, step: 0.005, scratch: 1, tip: LON_TIP('ℓ270 (Vela — the southern brightening starts here)') },
      { name: 'GALAXY_LON_300', label: '@300° Crux', section: '3 · ALONG-BAND CURVE',
        min: 0, max: 1.2, step: 0.005, scratch: 1, tip: LON_TIP('ℓ300 (Crux/Carina side)') },
      { name: 'GALAXY_LON_330', label: '@330° Norma', section: '3 · ALONG-BAND CURVE',
        min: 0, max: 1.2, step: 0.005, scratch: 1,
        tip: LON_TIP('ℓ330 (Norma)') + ' This point carries the Centaurus→Norma→core rise — the fourth quadrant must climb, not dim-then-jump.' },
      // -------- 4 · BULGE (the central swelling) ---------------------------
      { name: 'GALAXY_BULGE_R_LON_DEG', label: 'bulge radius along', section: '4 · BULGE',
        min: 0, max: 20, step: 0.1, scratch: 0,
        tip: 'BIRTH: bulge radius along the plane (deg). Raise from 0 and the central swelling appears (its across-radius starts at the file default so this knob shows something immediately).' },
      { name: 'GALAXY_BULGE_R_LAT_DEG', label: 'bulge radius across', section: '4 · BULGE',
        min: 0, max: 12, step: 0.1, scratch: 4,
        tip: 'Bulge radius across the plane. IR truth is ~2:1 flat (along:across). Scratch = 4 (not 0) so the birth knob above works alone.' },
      { name: 'GALAXY_BULGE_PEAK_HDR', label: 'bulge brightness', section: '4 · BULGE',
        min: 0, max: 1, step: 0.005, scratch: 0.30,
        tip: 'HDR level of the central blaze. Multiplicative — starts visible. Calibrate on the core cut + anchor row.' },
      { name: 'GALAXY_BULGE_TILT_DEG', label: 'bar tilt', section: '4 · BULGE',
        min: -20, max: 20, step: 0.5, scratch: 0,
        tip: 'Slight tilt of the bulge vs the plane — the bar hint. The IR bulge leans a few degrees (negative = upper-left / lower-right on the map).' },
      { name: 'GALAXY_BULGE_BOXINESS', label: 'boxiness', section: '4 · BULGE',
        min: 1, max: 6, step: 0.05, scratch: 2,
        tip: 'Contour squareness near the middle: 2 = pure ellipse, higher = boxy/peanut (the IR bulge is boxy). Contours relax to elliptical outward regardless.' },
      { name: 'GALAXY_BULGE_BOX_RELAX_R', label: 'box relax radius', section: '4 · BULGE',
        min: 0, max: 3, step: 0.05, scratch: 1.2,
        tip: 'Where (in bulge radii) the boxy contours start relaxing to elliptical; fully elliptical past 2× this. No visible effect while boxiness is 2.' },
      { name: 'GALAXY_BULGE_OUTER_R', label: 'glow tail edge', section: '4 · BULGE',
        min: 0.5, max: 6, step: 0.05, scratch: 5,
        tip: 'Where (in bulge radii) the bulge\'s tail is closed by a gaussian edge. Scratch = wide open; pull it in until the bulge glow stops veiling the sky (watch the anchors graph floor row).' },
      // -------- 5 · NUCLEUS (the compact central blaze — independent) ------
      { name: 'GALAXY_NUC_R_DEG', label: 'nucleus radius', section: '5 · NUCLEUS',
        min: 0, max: 8, step: 0.05, scratch: 0,
        tip: 'BIRTH: radius (deg) of the compact central blaze — the "super bright core" is THIS object, added on top of the bulge. Raise from 0 and it lights up at (0,0). Fully independent: nothing here moves the bulge you tuned.' },
      { name: 'GALAXY_NUC_PEAK_HDR', label: 'nucleus brightness', section: '5 · NUCLEUS',
        min: 0, max: 1.5, step: 0.005, scratch: 0.3,
        tip: 'HDR level of the blaze\'s center. Multiplicative — starts visible. Watch the core-cut graph and the anchor row while setting it (the display transform compresses the top end, so big HDR moves read as small display moves up there).' },
      { name: 'GALAXY_NUC_FLAT', label: 'nucleus flatten', section: '5 · NUCLEUS',
        min: 0.2, max: 2, step: 0.01, scratch: 1,
        tip: 'Across/along axis ratio: 1 = round, below 1 squashes it toward the plane (the IR nuclear bulge is mildly flattened, ~0.7).' },
      { name: 'GALAXY_NUC_SHAPE', label: 'nucleus falloff', section: '5 · NUCLEUS',
        min: 0.5, max: 4, step: 0.05, scratch: 2,
        tip: 'Falloff exponent (sech^p, same family as the ridge): lower = foggier halo around the blaze, higher = tighter, harder blaze.' },
    ],
    graphs: [
      // G1 — THE longitude instrument (gate: falloff ordering, no
      // dim-then-jump in the fourth quadrant).
      { id: 'lon-ridge', title: 'along-band brightness (|b|≤5° mean) — (ref−floor) × 0.70',
        type: 'custom', needsRender: true, w: 880, h: 220,
        tip: 'Band brightness vs longitude, core at center (ℓ wraps ±180). Orange = blurred reference, floor-subtracted and scaled to Buffer C\'s 70% share — the tuning target. Ticks: the 12 control-point sliders\' home longitudes. Watch: smooth descent both ways from the core, southern (left) side staying brighter, no dip-then-jump near ℓ 300–350.',
        draw: (ctx, w, h, H) => {
          if (!H.m) { H.plotNote(ctx, w, h, 'along-band brightness', 'needs the panorama view'); return; }
          const mode = refMode();
          const xs = [], rend = [], refRaw = [];
          for (let l = -180; l <= 180; l += 1) {
            xs.push(l);
            rend.push(bandMean(H, H.m.rend, l));
            if (H.m.ref) refRaw.push(bandMean(H, H.m.ref, l));
          }
          // target mode = the gate contract; shape mode = orange scaled to
          // meet the render at the core, so point-by-point curve tuning is
          // meaningful against a log-stretched shape prior too
          let ref = [], modeLabel = '';
          if (refRaw.length) {
            if (mode === 'target') {
              ref = refRaw.map(cTarget);
              modeLabel = 'GATE TARGET: orange = (ref−floor) × 0.70';
            } else {
              const s = (rend[180] > 0.005 && refRaw[180] > 0.005) ? rend[180] / refRaw[180] : 1;
              ref = refRaw.map(v => v * s);
              modeLabel = `SHAPE mode: orange = ref × ${s.toFixed(2)}, matched @core — NOT a brightness target`;
            }
          }
          const series = [{ x: xs, y: rend, color: '#4fd8eb' }];
          if (ref.length) series.push({ x: xs, y: ref, color: '#ffab40' });
          H.plotXY(ctx, w, h, 'along-band brightness (|b|≤5° mean) — render vs ref', series,
            { xLabel: 'ℓ from core (deg; + = first/second quadrant)',
              readout: ref.length
                ? `${modeLabel}  |  rend/ref @+45 ${rend[225].toFixed(3)}/${ref[225].toFixed(3)}  @−45 ${rend[135].toFixed(3)}/${ref[135].toFixed(3)}  @180 ${rend[0].toFixed(3)}/${ref[0].toFixed(3)}`
                : 'load a reference (blurred panorama = gate target; allsky-2mass = shape)' });
          ctx.strokeStyle = '#5f6a82';
          for (const lp of LON_POINTS) {
            const l = ((lp + 180) % 360) - 180;
            const gx = 8 + (l + 180) / 360 * (w - 16);
            ctx.beginPath(); ctx.moveTo(gx, h - 24); ctx.lineTo(gx, h - 18); ctx.stroke();
          }
          H.GRAPH_DATA['lon-ridge'] = { lon: xs, rend, ref: ref.length ? ref : null, mode };
        } },

      // G2 — the vertical-shape instrument (gate: band thickness at
      // ℓ = 0/±45/±90/180 within ~1.5× of the blurred reference).
      { id: 'vert-cuts', title: 'vertical cuts (normalized) @ ℓ 0/±45/±90/180',
        type: 'custom', needsRender: true, w: 880, h: 250,
        tip: 'Band cross-sections at the six gate longitudes, each normalized to its own peak — SHAPE comparison only (amplitude lives in the anchors graph). Load the blurred panorama for the visible target, or allsky-2mass.jpg for the IR shape prior (log-stretched: compare shape, never level). Readout per panel: FWHM render / reference.',
        draw: (ctx, w, h, H) => {
          if (!H.m) { H.plotNote(ctx, w, h, 'vertical cuts', 'needs the panorama view'); return; }
          const CUTS = [0, 45, -45, 90, -90, 180];
          const cols = 3, rows = 2, pw = Math.floor(w / cols), ph = Math.floor((h - 14) / rows);
          ctx.fillStyle = '#0b0d11'; ctx.fillRect(0, 0, w, h);
          ctx.fillStyle = '#8a93a5'; ctx.font = '12px monospace';
          ctx.fillText('vertical cuts (normalized) @ ℓ 0/±45/±90/180 — render cyan / ref orange', 8, 11);
          const data = {};
          CUTS.forEach((L, i) => {
            const x0 = (i % cols) * pw, y0 = 14 + Math.floor(i / cols) * ph;
            const p = H.computeProfiles(H.m, { lonC: L, latC: 0, rangeL: 1, rangeB: 20, strip: 2 });
            const off = Array.from(p.vert.off);
            const draw = (v, color) => {
              let mx = 0; for (const q of v) mx = Math.max(mx, q);
              if (!(mx > 0)) return null;
              ctx.strokeStyle = color; ctx.lineWidth = 1.3; ctx.beginPath();
              for (let j = 0; j < off.length; j++) {
                const px = x0 + 4 + (off[j] + 20) / 40 * (pw - 8);
                const py = y0 + ph - 14 - (v[j] / mx) * (ph - 32);
                j ? ctx.lineTo(px, py) : ctx.moveTo(px, py);
              }
              ctx.stroke(); ctx.lineWidth = 1;
              return fwhmOf(off, Array.from(v));
            };
            ctx.strokeStyle = '#232936'; ctx.strokeRect(x0 + 0.5, y0 + 0.5, pw - 1, ph - 1);
            ctx.strokeStyle = '#31405f';
            ctx.beginPath();
            ctx.moveTo(x0 + 4 + 0.5 * (pw - 8), y0 + 4); ctx.lineTo(x0 + 4 + 0.5 * (pw - 8), y0 + ph - 14);
            ctx.stroke();
            // reference: floor-subtracted before normalizing — the pedestal
            // is sky/star light, and left in it fattens every ref FWHM
            const fR = draw(p.vert.rend, '#4fd8eb');
            const fF = p.vert.ref ? draw(Array.from(p.vert.ref).map(x => Math.max(x - C_FLOOR, 0)), '#ffab40') : null;
            ctx.fillStyle = '#c7d0e0'; ctx.font = '10px monospace';
            ctx.fillText(`ℓ ${L}°`, x0 + 6, y0 + 12);
            ctx.fillText(`FWHM ${fR ? fR.width.toFixed(1) : '—'}° / ${fF ? fF.width.toFixed(1) + '°' : '—'}`,
              x0 + 6, y0 + 24);
            data['l' + L] = { rendFWHM: fR && fR.width, refFWHM: fF && fF.width,
                              rendPeakB: fR && fR.peakOff, refPeakB: fF && fF.peakOff };
          });
          H.GRAPH_DATA['vert-cuts'] = data;
        } },

      // G3 — raw core cut: amplitude + wing shape in one place.
      { id: 'vert-core-raw', title: 'core cut @ℓ0, raw luma — (ref−floor) × 0.70',
        type: 'custom', needsRender: true, w: 430, h: 200,
        tip: 'Un-normalized vertical cut through the core: cyan must climb onto orange as the skeleton is tuned. Shows amplitude AND how the wings (thick halo) sit against the reference\'s shoulders.',
        draw: (ctx, w, h, H) => {
          if (!H.m) { H.plotNote(ctx, w, h, 'core cut', 'needs the panorama view'); return; }
          const mode = refMode();
          const p = H.computeProfiles(H.m, { lonC: 0, latC: 0, rangeL: 1, rangeB: 25, strip: 2 });
          const xs = Array.from(p.vert.off);
          const rendV = Array.from(p.vert.rend);
          let refV = null, modeLabel = '';
          if (p.vert.ref) {
            const raw = Array.from(p.vert.ref);
            if (mode === 'target') { refV = raw.map(cTarget); modeLabel = 'GATE TARGET ×0.70'; }
            else {
              const rp = Math.max(...rendV), fp = Math.max(...raw);
              const s = (rp > 0.005 && fp > 0.005) ? rp / fp : 1;
              refV = raw.map(v => v * s);
              modeLabel = `SHAPE mode ×${s.toFixed(2)} — not a brightness target`;
            }
          }
          const series = [{ x: xs, y: rendV, color: '#4fd8eb' }];
          if (refV) series.push({ x: xs, y: refV, color: '#ffab40' });
          H.plotXY(ctx, w, h, 'core cut @ℓ0, raw luma — render vs ref', series,
            { xLabel: 'b (deg)', readout: modeLabel });
          H.GRAPH_DATA['vert-core-raw'] = { off: xs, rend: rendV, ref: refV, mode };
        } },

      // G4 — the analytic vertical LAW: instant slider feedback in any view.
      { id: 'vertical-law', title: 'model vertical law @ℓ0 (analytic)',
        type: 'custom', needsRender: false, w: 430, h: 200,
        tip: 'The profile law drawn from the live slider values (HDR, pre-transform): thin-disk sech^p ridge (dim cyan), thick-disk halo (dim gray), bulge center value included in the sum (bright cyan), normalized to the sum\'s peak. sech² = sharp crest with soft exponential shoulders — the physical edge-on-sheet profile.',
        draw: (ctx, w, h, H) => {
          const V = H.V;
          const hT = val(V, 'GALAXY_THIN_H_CORE_DEG', 1.8);
          const pT = Math.max(val(V, 'GALAXY_THIN_SHAPE', 2.0), 0.1);
          const dP = val(V, 'GALAXY_DISK_PEAK_HDR', 0.055);
          const hK = val(V, 'GALAXY_THICK_H_CORE_DEG', 8.7);
          const kP = val(V, 'GALAXY_THICK_PEAK_HDR', 0.010);
          const xs = [], thin = [], thick = [], sum = [];
          for (let b = -20; b <= 20; b += 0.25) {
            xs.push(b);
            const t = dP * sechP(b, hT, pT), k = kP * sechP(b, hK, 2);
            thin.push(t); thick.push(k); sum.push(t + k);
          }
          H.plotXY(ctx, w, h, 'model vertical law @ℓ0 (analytic)', [
            { x: xs, y: thin, color: '#22606c' },
            { x: xs, y: thick, color: '#55606f' },
            { x: xs, y: sum, color: '#4fd8eb' },
          ], { xLabel: 'b (deg)',
               readout: `ridge ${dP} × sech^${pT}(b/${hT}°)   halo ${kP} × sech²(b/${hK}°)` });
          H.GRAPH_DATA['vertical-law'] = { b: xs, thin, thick, sum };
        } },

      // G5 — the amplitude instrument: anchors, floor leak, ordering gate.
      { id: 'anchors', title: 'skeleton anchors / ordering ((ref−floor) × 0.70)',
        type: 'custom', needsRender: true, w: 430, h: 250,
        tip: 'Live target table. Anchor = Large Sgr cloud patch — NOTE: its full value includes the cloud itself, which is a P5 landmark; the skeleton alone should sit near the "skel" target (the atlas bg level), and P5 adds the rest. Anticenter = ℓ165/180/195 average; floor = the six |b|44–55° patches (Buffer C must stay ~0 there — a lifted floor means a runaway halo/bulge tail, the v2 P7f defect). Ordering row = the P4 gate: core > Sgr/Sct > Cyg ≈ Car > Cas/Cep > anticenter, measured on the render.',
        draw: (ctx, w, h, H) => {
          ctx.fillStyle = '#0b0d11'; ctx.fillRect(0, 0, w, h);
          ctx.strokeStyle = '#232936'; ctx.strokeRect(0.5, 0.5, w - 1, h - 1);
          ctx.fillStyle = '#8a93a5'; ctx.font = '12px monospace';
          ctx.fillText('skeleton anchors / ordering ((ref−floor) × 0.70)', 8, 14);
          const lines = [];
          const FLOOR_PATCHES = [[137, 47], [223, 44], [62, -48], [158, -52], [40, 55], [300, 50]];
          // skeleton-only target at the anchor spot: the atlas bg level
          // (112/255 on the blurred map) — the cloud's peak−bg is P5's light
          const ANCHOR_SKEL_BG = 112 / 255;
          if (H.m) {
            const R = H.m.ref;
            if (R && refMode() !== 'target')
              lines.push(['#b8837a', '⚠ loaded ref is a SHAPE prior — the amplitude targets below use the']);
            if (R && refMode() !== 'target')
              lines.push(['#b8837a', '   §3 fallback numbers; load eso-brunier-blur1p5deg.jpg to calibrate']);
            const anchorT = (R && refMode() === 'target') ? cTarget(patchMean(H, R, 3.2, -3.1, 1.25)) : cTarget(BLUR_ANCHOR);
            const anchorSkelT = cTarget(ANCHOR_SKEL_BG);
            const antiT = (R && refMode() === 'target') ? cTarget((patchMean(H, R, 165, -1, 2) + patchMean(H, R, 180, -0.5, 2) + patchMean(H, R, 195, -2, 2)) / 3) : NaN;
            const anchorR = patchMean(H, H.m.rend, 3.2, -3.1, 1.25);
            const antiR = (patchMean(H, H.m.rend, 165, -1, 2) + patchMean(H, H.m.rend, 180, -0.5, 2) + patchMean(H, H.m.rend, 195, -2, 2)) / 3;
            const floorR = median(FLOOR_PATCHES.map(p => patchMean(H, H.m.rend, p[0], p[1], 2.5)));
            lines.push(['#ffab40', `target  anchor ${anchorT.toFixed(3)} (skel ${anchorSkelT.toFixed(3)})${R ? '' : ' (§3 fallback)'}   anti ${isFinite(antiT) ? antiT.toFixed(3) : '—'}`]);
            lines.push(['#4fd8eb', `render  anchor ${anchorR.toFixed(3)}   anticenter ${antiR.toFixed(3)}`]);
            lines.push([floorR > 0.015 ? '#e08a7a' : '#7dd87d',
              `render floor (|b|44–55): ${floorR.toFixed(4)}  ${floorR > 0.015 ? '⚠ halo/bulge leaking into the sky' : 'ok (≈0 wanted)'}`]);
            const ord = [['core', 0, -2.8], ['Sgr/Sct', 23.9, -2.3], ['Cygnus', 68.1, 3.2],
                         ['Carina', 286, 0.3], ['Cas/Cep', 115, -2.5], ['anticenter', 180, -0.5]];
            const vals = ord.map(o => patchMean(H, H.m.rend, o[1], o[2], 1.5));
            const rvals = (R && refMode() === 'target') ? ord.map(o => cTarget(patchMean(H, R, o[1], o[2], 1.5))) : null;
            // gate = the render RANKS these patches like the reference does
            // (the panorama itself has Carina > Cygnus, so a hardcoded
            // "Cyg ≈ Car" test would false-alarm against a perfect match)
            const rank = a => a.map((v, i) => [v, i]).sort((x, y) => y[0] - x[0]).map(x => x[1]).join(',');
            const ok = rvals ? rank(vals) === rank(rvals)
                             : vals[0] > vals[1] && vals[1] > vals[2] &&
                               Math.min(vals[2], vals[3]) > vals[4] && vals[4] > vals[5];
            lines.push(['#c7d0e0', 'ordering  ' + ord.map(o => o[0]).join(' > ')]);
            lines.push(['#4fd8eb', 'render    ' + vals.map(v => v.toFixed(2)).join('  ') + (vals[0] > 0.02 ? (ok ? '  ✓' : '  ✗') : '  (dark)')]);
            if (rvals) lines.push(['#ffab40', 'ref×0.70  ' + rvals.map(v => v.toFixed(2)).join('  ')]);
          } else lines.push(['#b8837a', 'needs the panorama view + a full-sky reference']);
          ctx.font = '11px monospace';
          lines.forEach((l, i) => { ctx.fillStyle = l[0]; ctx.fillText(l[1], 8, 34 + i * 17); });
        } },
    ],
  });
})();
