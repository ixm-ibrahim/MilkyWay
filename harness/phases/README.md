# harness/phases/ — per-phase tuning definitions

One `.js` file per development phase, **owned by that phase's chat**. Files
load in filename order (name them `pNN-<slug>.js`), each calling
`registerPhase({...})` exactly once. Editing a phase file live-reloads the
harness page automatically.

The harness shows: one collapsible slider box per phase (phases ≤ the one
selected in the *phase* dropdown), and the graphs of the selected phase.
The dropdown also injects `#define GALAXY_PHASE <id>` before `Common.glsl`,
so the shader can be rewound to any build stage — gate phase-N shader code
with `#if GALAXY_PHASE >= N`.

## Layer toggles (added post-P2, 2026-07-12)

The topbar **layers** row shows one checkbox per CONTENT phase (`id > 2`;
P2 — sky + display transform — is the lens everything is judged through and
stays pinned on). Unchecking phase N reloads with `?off=N[,M…]` and the
harness injects `#define PHASE_ENABLE_N 0`. This is independent of the phase
dropdown: the dropdown rewinds the build cumulatively, a layer checkbox
hides exactly one phase's contribution, in both views.

Convention for every content phase (P4+), on top of the `GALAXY_PHASE` gate:

```glsl
#ifndef PHASE_ENABLE_4
#define PHASE_ENABLE_4 1     // Shadertoy-paste default: layer on
#endif
...
#if GALAXY_PHASE >= 4 && PHASE_ENABLE_4
    // this phase's render contribution
#endif
```

A disabled phase's slider box is hidden (its uniforms are compiled out —
dead sliders don't get a box). Physical couplings are allowed to show
through honestly: e.g. rift extinction (P6) with the skeleton (P4) hidden
just darkens nothing.

## Schema

```js
registerPhase({
  id: 4,                      // the plan's P-number; ordering + GALAXY_PHASE value
  title: 'P4 · galaxy skeleton',
  blurb: 'one line, optional — hover tooltip on the phase box + graphs header',
  sliders: [ /* see below */ ],
  graphs:  [ /* see below */ ],
});
```

### Sliders

```js
{ name: 'GALAXY_THIN_H_CORE_DEG',   // the #define in Common.glsl (see guard rule)
  label: 'ridge height @core',      // short UI label
  section: '1 · THIN DISK',         // optional sub-header within the phase box
  min: 0, max: 6, step: 0.1,        // track range — values are NEVER clamped to it
  scratch: 0,                       // from-scratch baseline (see ordering rules)
  tip: 'hover tooltip — say what it does and what to watch while moving it' }
```

**Guard rule** — every slider's constant in `Common.glsl` must be wrapped so
the panel can override it as a live uniform while the Shadertoy paste still
works, ONE constant per block:

```glsl
#ifndef HARNESS_TUNING
#define GALAXY_THIN_H_CORE_DEG 1.8   // deg — thin-disk half-thickness at the core
#endif
```

**Ordering rules (the user's tuning contract):**

1. Slider order = declaration order = **developmental order**. The user tunes
   top to bottom; a slider must have a visible effect the moment it is
   reached, and must never depend on a slider that comes later.
2. `scratch` is the **from-scratch baseline** per slider: sizes/extents start
   0 (the section's first slider *births* the object), brightnesses start
   visible (they're multiplicative — 0 would block everything downstream),
   masks/windows start fully open. If nothing changes when a slider is first
   touched from the scratch state, the ordering (or the scratch value) is
   wrong.
3. Renaming a `#define` orphans the user's saved value for it
   (localStorage `mw3-tune` is keyed by name). Batch renames and always give
   the user explicit migration steps.

### Graphs

Graphs are the phase's **calibration instruments** — they show what is
currently there, live while sliders move (throttled ~100 ms, one shared
pixel readback). Render = cyan, reference = orange.

```js
// analytic curve of the live slider values — no render needed
{ id: 'thin-falloff', title: 'thin-disk vertical profile', type: 'curve',
  domain: [-20, 20], samples: 200, xLabel: 'b (deg)', logY: false,
  fn:    (x, V) => Math.pow(1 / Math.cosh(x / Math.max(1e-3, V.GALAXY_THIN_H_CORE_DEG)), 2),
  refFn: (x, V) => /* optional target curve, drawn orange */ }

// display-luma distribution over a sky region, render vs loaded reference
{ id: 'band-hist', title: 'band luma distribution', type: 'histogram',
  region: [-60, 60, -15, 15],   // [lonMin, lonMax, latMin, latMax] deg; omit = whole map
  bins: 48, logY: true }

// one strip-averaged cut through the rendered map (vs reference)
{ id: 'vert-cut', title: 'vertical cut at core', type: 'profile',
  axis: 'vertical',             // or 'horizontal'
  lon: 0, lat: 0,               // cut center (deg)
  range: 25,                    // ± extent along the cut (deg)
  strip: 2,                     // ± averaged across the cut (deg)
  norm: true, logY: false }

// full control — draw(ctx, w, h, helpers); set needsRender if it reads pixels
{ id: 'anything', title: '...', type: 'custom', needsRender: true,
  draw: (ctx, w, h, H) => { /* H = {V, m, fieldLuma, plotXY, plotNote,
                               computeProfiles, computeHistogram, GRAPH_DATA} */ } }
```

Optional on any graph: `w`, `h` (canvas size, default 430×190), `tip`.

Notes:
- `histogram`/`profile` sample the RENDERED CANVAS — geometrically meaningful
  in map mode (dbg=3, the root default) against a full-sky equirect
  reference. Values are display-space luma (post everything), 0..1.
- All graphs of the selected phase bake into one PNG via the pane's
  **capture graphs** button or `window.harness.captureGraphs(name)`.

## Programmatic access (calibration loops, briefings)

```js
window.harness.phases()          // [{id, title, sliders:[names], graphs:[ids]}]
window.harness.getTune(name)     // current slider value
window.harness.setTune(name, v)  // move a slider programmatically (UI + record sync)
window.harness.updateGraphs()    // force a redraw, returns nothing
window.harness.graphData(id)     // last computed numbers for one graph
window.harness.captureGraphs(n)  // bake the phase's graphs to harness/captures/<n>.png
```

`p00-selftest.js` demonstrates every graph type against the stub shader and
is DELETED by the first real phase chat.
